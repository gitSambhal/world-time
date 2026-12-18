import SwiftUI
import AppKit
import Carbon.HIToolbox
import Combine

struct City: Identifiable, Hashable {
    let id: String, name: String, short: String
    let key: String   // lowercase text for search, built once
    init(id: String, name: String, short: String) {
        self.id = id; self.name = name; self.short = short
        key = (name + "|" + short + "|" + id.replacingOccurrences(of: "_", with: " ")).lowercased()
    }
}

let appAuthor = "Suhail Akhtar"
let appName = "Suhail Akhtar's World Time"
let appSite = URL(string: "https://github.com/gitSambhal/world-time")!

let allCities: [City] = [
    ("Asia/Kolkata","India","IST"),("Asia/Singapore","Singapore","SGT"),("Asia/Jakarta","Jakarta","WIB"),
    ("Asia/Dubai","Dubai (UAE)","GST"),("Australia/Sydney","Sydney","AEDT"),("Australia/Melbourne","Melbourne","AEDT"),
    ("Australia/Brisbane","Brisbane","AEST"),("Australia/Perth","Perth","AWST"),("Australia/Adelaide","Adelaide","ACDT"),
    ("Asia/Kuala_Lumpur","Kuala Lumpur","MYT"),("Asia/Manila","Manila","PHT"),("Asia/Bangkok","Bangkok","ICT"),
    ("Asia/Ho_Chi_Minh","Ho Chi Minh","ICT"),("Asia/Hong_Kong","Hong Kong","HKT"),("Asia/Tokyo","Tokyo","JST"),
    ("Asia/Seoul","Seoul","KST"),("Asia/Shanghai","Shanghai","CST"),("Asia/Karachi","Karachi","PKT"),
    ("Asia/Dhaka","Dhaka","BST"),("Asia/Colombo","Colombo","SLST"),("Asia/Riyadh","Riyadh","AST"),
    ("Europe/Istanbul","Istanbul","TRT"),("Africa/Cairo","Cairo","EET"),("Europe/London","London","UK"),
    ("Europe/Berlin","Berlin","CET"),("Europe/Stockholm","Stockholm","CET"),("Pacific/Auckland","Auckland","NZT"),
    ("America/New_York","New York","ET"),("America/Chicago","Chicago","CT"),("America/Los_Angeles","San Francisco","PT"),
    ("America/Sao_Paulo","São Paulo","BRT"),("UTC","UTC","UTC")
].map { City(id: $0.0, name: $0.1, short: $0.2) }

let cityByID: [String: City] = Dictionary(uniqueKeysWithValues: allCities.map { ($0.id, $0) })

func cityFor(_ id: String) -> City {
    if let c = cityByID[id] { return c }
    let name = (id.split(separator: "/").last.map(String.init) ?? id).replacingOccurrences(of: "_", with: " ")
    return City(id: id, name: name, short: TimeZone(identifier: id)?.abbreviation() ?? "")
}

/// Built on first use, so the app start does not pay for it.
let pickableCities: [City] = allCities + TimeZone.knownTimeZoneIdentifiers
    .filter { id in cityByID[id] == nil && id.contains("/") && !id.hasPrefix("Etc/") }
    .map { cityFor($0) }.sorted { $0.name < $1.name }

/// One Calendar and one TimeZone per zone id. Both are costly to create.
enum Zones {
    private static var cals: [String: Calendar] = [:]
    private static var zones: [String: TimeZone] = [:]
    static func tz(_ id: String) -> TimeZone {
        if let z = zones[id] { return z }
        let z = TimeZone(identifier: id) ?? .current
        zones[id] = z
        return z
    }
    static func cal(_ tz: TimeZone) -> Calendar {
        if let c = cals[tz.identifier] { return c }
        var c = Calendar(identifier: .gregorian); c.timeZone = tz
        cals[tz.identifier] = c
        return c
    }
    static let utc: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }()
}

/// One DateFormatter per zone and pattern.
enum Formats {
    private static var cache: [String: DateFormatter] = [:]
    static func get(_ tz: TimeZone, _ pattern: String) -> DateFormatter {
        let k = tz.identifier + "|" + pattern
        if let f = cache[k] { return f }
        let f = DateFormatter(); f.timeZone = tz; f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = pattern
        cache[k] = f
        return f
    }
}

func applyAppearance(_ mode: String) {
    NSApplication.shared.appearance = mode == "light" ? NSAppearance(named: .aqua) : mode == "dark" ? NSAppearance(named: .darkAqua) : nil
}

final class Store: ObservableObject {
    static let shared = Store()
    let d = UserDefaults.standard
    @Published var mainID: String { didSet { d.set(mainID, forKey: "main"); planned = nil } }
    @Published var targetIDs: [String] { didSet { d.set(targetIDs, forKey: "targets") } }
    @Published var h12: Bool { didSet { d.set(h12, forKey: "h12") } }
    @Published var showInBar: Bool { didSet { d.set(showInBar, forKey: "showInBar") } }
    @Published var appearance: String { didSet { d.set(appearance, forKey: "appearance"); applyAppearance(appearance) } }
    @Published var planned: Int? = nil   // minutes of day in the main zone
    var now = Date()                  // refreshed once a minute
    @Published var minuteStamp = 0    // changes once a minute, so the widget and Dock redraw once a minute
    init() {
        mainID = d.string(forKey: "main") ?? "Asia/Kolkata"
        targetIDs = d.stringArray(forKey: "targets") ?? ["Asia/Singapore", "Asia/Jakarta", "Asia/Dubai", "Australia/Sydney"]
        h12 = d.object(forKey: "h12") as? Bool ?? true
        showInBar = d.object(forKey: "showInBar") as? Bool ?? false
        appearance = d.string(forKey: "appearance") ?? "auto"
        applyAppearance(appearance)
        minuteStamp = Int(Date().timeIntervalSince1970 / 60)
        scheduleMinuteTimer()
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.tick(); self?.scheduleMinuteTimer()
        }
    }

    private var minuteTimer: Timer?
    private func tick() {
        now = Date()
        let m = Int(now.timeIntervalSince1970 / 60)
        if m != minuteStamp { minuteStamp = m }
    }
    /// Fires at the start of each minute. No wake-up happens in between.
    private func scheduleMinuteTimer() {
        minuteTimer?.invalidate()
        let next = Date(timeIntervalSince1970: (floor(Date().timeIntervalSince1970 / 60) + 1) * 60 + 0.05)
        let t = Timer(fire: next, interval: 60, repeats: true) { [weak self] _ in self?.tick() }
        t.tolerance = 1
        RunLoop.main.add(t, forMode: .common)
        minuteTimer = t
    }

    var mainTZ: TimeZone { Zones.tz(mainID) }
    var cal: Calendar { Zones.cal(mainTZ) }

    var instant: Date {
        guard let p = planned else { return now }
        var c = cal.dateComponents([.year, .month, .day], from: now)
        c.hour = p / 60; c.minute = p % 60; c.second = 0
        return cal.date(from: c) ?? now
    }
    var iconCache: (String, NSImage)?
    @MainActor func menuIcon() -> NSImage {
        let d = instant, key = Int(d.timeIntervalSince1970 / 60)
        let text = showInBar ? menuTitle : ""
        let dark = UserDefaults.standard.string(forKey: "AppleInterfaceStyle") == "Dark"
        let sig = "\(key)|\(text)|\(dark)|\(mainID)"
        if let c = iconCache, c.0 == sig { return c.1 }
        let view = HStack(spacing: 4) {
            AppClockIcon(h: fracHour(mainTZ, d), label: nil, zone: "").frame(width: 128, height: 128).scaleEffect(22.0 / 128.0).frame(width: 22, height: 22)
            if !text.isEmpty { Text(text).font(.system(size: 13, weight: .medium)).monospacedDigit().foregroundColor(dark ? .white : .black).fixedSize() }
        }
        let r = ImageRenderer(content: view); r.scale = 2
        let img = r.nsImage ?? NSImage(systemSymbolName: "clock", accessibilityDescription: nil)!
        img.isTemplate = false
        iconCache = (sig, img)
        return img
    }
    func nudge(_ delta: Int) { planned = min(max(sliderMinutes + delta, 0), 1425) }
    var sliderMinutes: Int {
        if let p = planned { return p }
        let c = cal.dateComponents([.hour, .minute], from: now)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    func time(_ date: Date, _ tz: TimeZone) -> String {
        Formats.get(tz, h12 ? "h:mm a" : "HH:mm").string(from: date)
    }
    func diff(_ tz: TimeZone, _ date: Date) -> String {
        let m = (tz.secondsFromGMT(for: date) - mainTZ.secondsFromGMT(for: date)) / 60
        if m == 0 { return "same time" }
        let a = abs(m), h = a / 60, r = a % 60
        let t = (h > 0 ? "\(h)h" : "") + (r > 0 ? (h > 0 ? " " : "") + "\(r)m" : "")
        return t + (m > 0 ? " ahead" : " behind")
    }
    func shortDiff(_ tz: TimeZone, _ date: Date) -> String {
        let m = (tz.secondsFromGMT(for: date) - mainTZ.secondsFromGMT(for: date)) / 60
        if m == 0 { return "same" }
        let a = abs(m), h = a / 60, r = a % 60
        return (m > 0 ? "+" : "-") + "\(h)h" + (r > 0 ? " \(r)m" : "")
    }
    func relativeText() -> String? {
        guard planned != nil else { return nil }
        let m = Int((instant.timeIntervalSince(now) / 60).rounded()), a = abs(m)
        if a < 1 { return "now" }
        let t = (a / 60 > 0 ? "\(a / 60)h" : "") + (a % 60 > 0 ? (a / 60 > 0 ? " " : "") + "\(a % 60)m" : "")
        return m > 0 ? "in " + t : t + " ago"
    }
    func dayDelta(_ tz: TimeZone, _ date: Date) -> Int {
        let da = cal.dateComponents([.year, .month, .day], from: date)
        let db = Zones.cal(tz).dateComponents([.year, .month, .day], from: date)
        guard let x = Zones.utc.date(from: da), let y = Zones.utc.date(from: db) else { return 0 }
        return Zones.utc.dateComponents([.day], from: x, to: y).day ?? 0
    }
    func hour(_ tz: TimeZone, _ date: Date) -> Int {
        Zones.cal(tz).component(.hour, from: date)
    }
    var menuTitle: String {
        let d = instant
        var s = "\(cityFor(mainID).short) \(time(d, mainTZ))"
        if let first = targetIDs.first, let tz = TimeZone(identifier: first) {
            s += " · \(cityFor(first).short) \(time(d, tz))"
        }
        return s
    }
}

// MARK: - Sky helpers
func rgb(_ v: UInt32) -> (Double, Double, Double) {
    (Double((v >> 16) & 255) / 255, Double((v >> 8) & 255) / 255, Double(v & 255) / 255)
}
let skyKeys: [(Double, UInt32, UInt32)] = [
    (0, 0x0f0c29, 0x302b63), (4.5, 0x1a1450, 0x3d3596), (6, 0x7b4397, 0xff8f6b), (8, 0x1e88f5, 0x7fd0ff),
    (12, 0x1478f0, 0x6fd0ff), (16.5, 0x2a82f0, 0x8fd0ff), (18.5, 0xb24592, 0xff8c42), (19.6, 0x5b2a9a, 0xf0585f),
    (21, 0x2a1f6b, 0x14103f), (24, 0x0f0c29, 0x302b63)
]

func sky(_ h: Double) -> [Color] {
    let h = min(max(h, 0), 23.999)
    var i = 0
    while i < skyKeys.count - 2 && h >= skyKeys[i + 1].0 { i += 1 }
    let a = skyKeys[i], b = skyKeys[i + 1]
    let t = (h - a.0) / (b.0 - a.0)
    func mix(_ x: UInt32, _ y: UInt32) -> Color {
        let p = rgb(x), q = rgb(y)
        return Color(red: p.0 + (q.0 - p.0) * t, green: p.1 + (q.1 - p.1) * t, blue: p.2 + (q.2 - p.2) * t)
    }
    return [mix(a.1, b.1), mix(a.2, b.2)]
}
func nightFactor(_ h: Double) -> Double {
    if h < 4.5 || h >= 21 { return 1 }
    if h < 6.5 { return 1 - (h - 4.5) / 2 }
    if h < 18.5 { return 0 }
    return (h - 18.5) / 2.5
}
func fracHour(_ tz: TimeZone, _ date: Date) -> Double {
    let p = Zones.cal(tz).dateComponents([.hour, .minute], from: date)
    return Double(p.hour ?? 0) + Double(p.minute ?? 0) / 60
}

struct Stars: View {
    let night: Double
    static let pts: [(CGFloat, CGFloat, CGFloat)] = [
        (0.08, 0.2, 2), (0.2, 0.7, 1.5), (0.33, 0.3, 2), (0.45, 0.75, 1.5), (0.52, 0.18, 1.5), (0.63, 0.6, 2),
        (0.72, 0.25, 1.5), (0.8, 0.8, 1.5), (0.9, 0.35, 2), (0.95, 0.7, 1.5), (0.27, 0.12, 1.2), (0.58, 0.42, 1.2)
    ]
    var body: some View {
        GeometryReader { g in
            ForEach(0..<Stars.pts.count, id: \.self) { i in
                let p = Stars.pts[i]
                Circle().fill(.white).frame(width: p.2, height: p.2)
                    .position(x: p.0 * g.size.width, y: p.1 * g.size.height)
                    .opacity(night * 0.85)
            }
        }
    }
}

struct Clouds: View {
    let day: Double
    var body: some View {
        GeometryReader { g in
            Image(systemName: "cloud.fill").font(.system(size: 34)).foregroundStyle(.white.opacity(0.5 * day))
                .position(x: g.size.width * 0.55, y: g.size.height * 0.3)
            Image(systemName: "cloud.fill").font(.system(size: 22)).foregroundStyle(.white.opacity(0.4 * day))
                .position(x: g.size.width * 0.78, y: g.size.height * 0.75)
        }
    }
}

struct SkyIcon: View {
    let h: Double
    let size: CGFloat
    var spec: (String, Color) {
        if h >= 5 && h < 7 { return ("sunrise.fill", Color(red: 1.0, green: 0.62, blue: 0.26)) }
        if h >= 7 && h < 17.5 { return ("sun.max.fill", Color(red: 1.0, green: 0.85, blue: 0.20)) }
        if h >= 17.5 && h < 19.5 { return ("sunset.fill", Color(red: 1.0, green: 0.62, blue: 0.26)) }
        return ("moon.stars.fill", Color(white: 0.95))
    }
    var body: some View {
        Image(systemName: spec.0).font(.system(size: size))
            .foregroundStyle(spec.1)
            .shadow(color: spec.1.opacity(0.9), radius: size * 0.45)
    }
}

struct SkyCard<C: View>: View {
    let h: Double
    let height: CGFloat
    var width: CGFloat = 312
    @ViewBuilder var content: () -> C
    @Environment(\.colorScheme) private var scheme
    @State private var tilt = CGSize.zero
    @State private var hover = false
    var body: some View {
        let colors = sky(h), shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        ZStack {
            LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
            Stars(night: nightFactor(h))
            Clouds(day: 1 - nightFactor(h))
            LinearGradient(colors: [.white.opacity(0.18), .clear], startPoint: .top, endPoint: .center)
            content().padding(.horizontal, 12)
        }
        .frame(height: height)
        .clipShape(shape)
        .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.6), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
        .shadow(color: scheme == .light ? Color.black.opacity(hover ? 0.22 : 0.15) : colors[1].opacity(0.6), radius: hover ? 12 : 7, x: 0, y: hover ? 8 : 4)
        .rotation3DEffect(.degrees(Double(-tilt.height) * 9), axis: (1, 0, 0), perspective: 0.7)
        .rotation3DEffect(.degrees(Double(tilt.width) * 11), axis: (0, 1, 0), perspective: 0.7)
        .scaleEffect(hover ? 1.02 : 1)
        .animation(.easeOut(duration: 0.15), value: tilt)
        .animation(.easeOut(duration: 0.15), value: hover)
        .onContinuousHover { phase in
            switch phase {
            case .active(let p): hover = true; tilt = CGSize(width: p.x / width - 0.5, height: p.y / height - 0.5)
            case .ended: hover = false; tilt = .zero
            }
        }
    }
}

struct DayStrip: View {
    @ObservedObject var s: Store
    static let stops: [Gradient.Stop] = (0...48).map { i in .init(color: sky(Double(i) / 2)[0], location: Double(i) / 48) }
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, f = Double(s.sliderMinutes) / 1440
            ZStack(alignment: .leading) {
                Capsule().fill(LinearGradient(stops: DayStrip.stops, startPoint: .leading, endPoint: .trailing))
                    .frame(height: 12)
                    .overlay(Capsule().strokeBorder(.white.opacity(0.25), lineWidth: 1))
                Circle().fill(.white).frame(width: 22, height: 22)
                    .overlay(Circle().fill(LinearGradient(colors: [.white, Color(white: 0.82)], startPoint: .top, endPoint: .bottom)).padding(2))
                    .shadow(color: .black.opacity(0.4), radius: 4, y: 2)
                    .offset(x: min(max(f * w - 11, 0), w - 22))
            }
            .frame(height: 22)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                let m = Int((min(max(v.location.x / w, 0), 1) * 1440 / 15).rounded()) * 15
                s.planned = min(m, 1425)
            })
        }
        .frame(height: 22)
    }
}

struct CityCard: View {
    @ObservedObject var s: Store
    let id: String
    @State private var hover = false
    var body: some View {
        let tz = Zones.tz(id)
        let d = s.instant, c = cityFor(id), h = fracHour(tz, d), hr = s.hour(tz, d), dd = s.dayDelta(tz, d)
        let work = hr >= 9 && hr < 18
        SkyCard(h: h, height: 88, width: 151) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    SkyIcon(h: h, size: 13)
                    Text(c.name).font(.system(size: 13, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                    Circle().fill(work ? Color(hex: 0x34d058) : Color.white.opacity(0.35)).frame(width: 6, height: 6).opacity(hover ? 0 : 1)
                }
                Text(s.time(d, tz)).font(.system(size: 24, weight: .bold, design: .rounded).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.7)
                HStack(spacing: 4) {
                    Text("\(c.short) · \(s.shortDiff(tz, d))").font(.system(size: 10)).opacity(0.85).lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                    if dd != 0 {
                        Text(dd > 0 ? "+1d" : "-1d").font(.system(size: 9, weight: .bold))
                            .padding(.horizontal, 5).padding(.vertical, 1).background(Capsule().fill(.white.opacity(0.25)))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(.white).shadow(color: .black.opacity(0.35), radius: 2, y: 1)
        }
        .overlay(alignment: .topTrailing) {
            Button { s.targetIDs.removeAll { $0 == id } } label: {
                Image(systemName: "xmark").font(.system(size: 7, weight: .heavy)).foregroundStyle(.white)
                    .frame(width: 16, height: 16)
                    .background(Circle().fill(Color.black.opacity(0.45)))
                    .overlay(Circle().strokeBorder(.white.opacity(0.5), lineWidth: 1))
                    .contentShape(Circle())
            }
            .buttonStyle(.plain).help("Remove city")
            .opacity(hover ? 1 : 0).padding(8)
        }
        .onHover { hover = $0 }
    }
}

struct AppearanceSeg: View {
    @Binding var mode: String
    let opts: [(String, String)] = [("auto", "circle.lefthalf.filled"), ("light", "sun.max.fill"), ("dark", "moon.fill")]
    var body: some View {
        HStack(spacing: 0) {
            ForEach(opts, id: \.0) { o in
                Image(systemName: o.1).font(.system(size: 12, weight: .semibold))
                    .frame(width: 36, height: 26)
                    .foregroundStyle(mode == o.0 ? Color.white : Color.secondary)
                    .background(Capsule().fill(mode == o.0 ? Color.accentColor : .clear))
                    .contentShape(Capsule())
                    .onTapGesture { withAnimation(.easeOut(duration: 0.15)) { mode = o.0 } }
                    .help(o.0.capitalized)
            }
        }
        .padding(2).background(Capsule().fill(Color.primary.opacity(0.08)))
        .overlay(Capsule().strokeBorder(Color.primary.opacity(0.12), lineWidth: 1))
    }
}

struct PillStyle: ButtonStyle {
    var prominent = false
    func makeBody(configuration: Configuration) -> some View { PillBody(configuration: configuration, prominent: prominent) }
    struct PillBody: View {
        let configuration: Configuration
        let prominent: Bool
        @State private var hover = false
        var body: some View {
            configuration.label
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(prominent ? Color.white : Color.primary)
                .padding(.vertical, 6).padding(.horizontal, 12)
                .background(Capsule().fill(prominent ? Color.accentColor : Color.primary.opacity(configuration.isPressed ? 0.2 : hover ? 0.14 : 0.08)))
                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.12), lineWidth: 1))
                .onHover { hover = $0 }
        }
    }
}

struct Seg: View {
    @Binding var h12: Bool
    var body: some View {
        HStack(spacing: 0) {
            ForEach([true, false], id: \.self) { v in
                Text(v ? "12h" : "24h").font(.system(size: 12, weight: .semibold))
                    .frame(width: 44, height: 26)
                    .foregroundStyle(h12 == v ? Color.white : Color.secondary)
                    .background(Capsule().fill(h12 == v ? Color.accentColor : .clear))
                    .contentShape(Capsule())
                    .onTapGesture { withAnimation(.easeOut(duration: 0.15)) { h12 = v } }
            }
        }
        .padding(2).background(Capsule().fill(Color.primary.opacity(0.08)))
        .overlay(Capsule().strokeBorder(Color.primary.opacity(0.12), lineWidth: 1))
    }
}

struct AppClockIcon: View {
    let h: Double        // fractional hour incl. minutes
    let label: String?   // nil = menu bar variant (bigger face, no digits)
    let zone: String
    func hand(_ fs: CGFloat, _ len: CGFloat, _ w: CGFloat, _ angle: Double, _ color: Color = Color(red: 0.09, green: 0.10, blue: 0.28)) -> some View {
        ZStack { Capsule().fill(color).frame(width: w, height: len).offset(y: -len / 2) }
            .frame(width: fs, height: fs).rotationEffect(.degrees(angle))
    }
    var body: some View {
        let c = sky(h), S: CGFloat = 104, fs: CGFloat = label == nil ? 82 : 60
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let navy = Color(red: 0.09, green: 0.10, blue: 0.28)
        ZStack {
            ZStack {
                LinearGradient(colors: c, startPoint: .top, endPoint: .bottom)
                Stars(night: nightFactor(h))
                Clouds(day: 1 - nightFactor(h))
                VStack(spacing: 3) {
                    ZStack {
                        Circle().fill(LinearGradient(colors: [.white, Color(white: 0.86)], startPoint: .top, endPoint: .bottom))
                        Circle().strokeBorder(LinearGradient(colors: [.white, Color(white: 0.62)], startPoint: .top, endPoint: .bottom), lineWidth: label == nil ? 4 : 2.5)
                        ForEach(0..<12, id: \.self) { i in
                            Capsule().fill(navy).frame(width: i % 3 == 0 ? 3 : 1.6, height: i % 3 == 0 ? fs * 0.1 : fs * 0.06)
                                .offset(y: -(fs / 2 - fs * 0.12)).rotationEffect(.degrees(Double(i) * 30))
                        }
                        hand(fs, fs * 0.27, label == nil ? 5 : 3.4, h.truncatingRemainder(dividingBy: 12) * 30)
                        hand(fs, fs * 0.39, label == nil ? 4 : 2.6, (h - floor(h)) * 360)
                        Circle().fill(Color(red: 1.0, green: 0.62, blue: 0.26)).frame(width: label == nil ? 10 : 6, height: label == nil ? 10 : 6)
                    }
                    .frame(width: fs, height: fs)
                    .shadow(color: .black.opacity(0.4), radius: 4, y: 3)
                    if let label {
                        Text(label).font(.system(size: 18, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.white).shadow(color: .black.opacity(0.45), radius: 2, y: 1)
                        Text(zone).font(.system(size: 9, weight: .semibold)).foregroundStyle(.white.opacity(0.85)).offset(y: -2)
                    }
                }
                .offset(y: label == nil ? 0 : 2)
                LinearGradient(colors: [.white.opacity(0.25), .clear], startPoint: .top, endPoint: .init(x: 0.5, y: 0.4))
            }
            .frame(width: S, height: S)
            .clipShape(shape)
            .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.65), .white.opacity(0.08)], startPoint: .top, endPoint: .bottom), lineWidth: 1.5))
            .shadow(color: .black.opacity(0.35), radius: 4, y: 3)
        }
        .frame(width: 128, height: 128)
    }
}

extension Color {
    init(hex v: UInt32) {
        let c = rgb(v)
        self.init(red: c.0, green: c.1, blue: c.2)
    }
}

struct PulseDot: View {
    var body: some View {
        ZStack {
            Circle().fill(Color(hex: 0x34d058).opacity(0.3)).frame(width: 12, height: 12)
            Circle().fill(Color(hex: 0x34d058)).frame(width: 6, height: 6)
        }
        .frame(width: 14, height: 14)
    }
}

struct LivePill: View {
    var body: some View {
        HStack(spacing: 4) {
            PulseDot()
            Text("LIVE").font(.system(size: 10, weight: .heavy)).tracking(0.8)
        }
        .padding(.vertical, 3).padding(.leading, 6).padding(.trailing, 9)
        .background(Capsule().fill(Color.black.opacity(0.22)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.28), lineWidth: 1))
    }
}

enum Pick { case main, add }

struct PickerView: View {
    @ObservedObject var s: Store
    let mode: Pick
    let done: () -> Void
    @State private var query = ""
    @FocusState private var focused: Bool

    var results: [City] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let base = pickableCities.filter { mode == .main ? true : (!s.targetIDs.contains($0.id) && $0.id != s.mainID) }
        if q.isEmpty { return Array(base.prefix(60)) }
        return base.filter { $0.key.contains(q) }
    }
    func offsetText(_ c: City) -> String {
        let m = (TimeZone(identifier: c.id)?.secondsFromGMT(for: Date()) ?? 0) / 60
        let a = abs(m)
        return "UTC" + (m < 0 ? "-" : "+") + "\(a / 60)" + (a % 60 != 0 ? ":" + String(format: "%02d", a % 60) : "")
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button { done() } label: { Image(systemName: "chevron.left") }.buttonStyle(PillStyle())
                Text(mode == .main ? "Set main timezone" : "Add a city").font(.system(size: 13, weight: .semibold))
                Spacer()
            }
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search city, code or region", text: $query)
                    .textFieldStyle(.plain).focused($focused)
                    .onSubmit { if let c = results.first { pick(c) } }
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain).foregroundStyle(.secondary)
                }
            }
            .padding(8).background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.06)))
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(results) { c in
                        Button { pick(c) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(c.name).font(.system(size: 13, weight: .medium))
                                    Text(c.id.replacingOccurrences(of: "_", with: " ")).font(.system(size: 10)).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(offsetText(c)).font(.system(size: 11).monospacedDigit()).foregroundStyle(.secondary)
                                if mode == .main && c.id == s.mainID { Image(systemName: "checkmark").foregroundStyle(Color.accentColor) }
                            }
                            .padding(.vertical, 5).padding(.horizontal, 8).contentShape(Rectangle())
                        }
                        .buttonStyle(HoverRow())
                    }
                    if results.isEmpty { Text("No match").foregroundStyle(.secondary).padding(.top, 20) }
                }
            }
            .frame(height: 300)
        }
        .onAppear { focused = true }
    }
    func pick(_ c: City) {
        if mode == .main { s.mainID = c.id } else { s.targetIDs.append(c.id) }
        done()
    }
}

struct HoverRow: ButtonStyle {
    @State private var hover = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(configuration.isPressed ? 0.14 : hover ? 0.08 : 0)))
            .onHover { hover = $0 }
    }
}

struct PopoverView: View {
    @ObservedObject var s = Store.shared
    @Environment(\.colorScheme) private var scheme
    @State private var picking: Pick? = nil
    var body: some View {
        Group {
            if let p = picking {
                PickerView(s: s, mode: p) { picking = nil }
            } else { mainBody }
        }
        .padding(14).frame(width: 340)
        .background {
            if scheme == .light {
                LinearGradient(colors: [Color(hex: 0xfafbfd), Color(hex: 0xeceff6)], startPoint: .top, endPoint: .bottom)
            }
        }
    }
    var mainBody: some View {
        let d = s.instant, main = cityFor(s.mainID), mh = fracHour(s.mainTZ, d)
        let df = Formats.get(s.mainTZ, "EEE, d MMM")
        return VStack(alignment: .leading, spacing: 14) {
            SkyCard(h: mh, height: 108) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Button { picking = .main } label: {
                            HStack(spacing: 4) {
                                Text("\(main.name) · \(main.short)").font(.system(size: 12, weight: .semibold))
                                Image(systemName: "chevron.up.chevron.down").font(.system(size: 8))
                            }
                            .padding(.vertical, 4).padding(.horizontal, 9)
                            .background(Capsule().fill(.white.opacity(0.22)))
                        }.buttonStyle(.plain)
                        Spacer()
                        if s.planned != nil {
                            Button { withAnimation(.easeOut(duration: 0.2)) { s.planned = nil } } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "arrow.counterclockwise").font(.system(size: 9, weight: .heavy))
                                    Text("Back to live")
                                }
                                .font(.system(size: 11, weight: .bold)).foregroundStyle(Color(hex: 0x14213d))
                                .padding(.vertical, 5).padding(.horizontal, 10)
                                .background(Capsule().fill(Color.white.opacity(0.95)).shadow(color: .black.opacity(0.2), radius: 3, y: 1))
                            }.buttonStyle(.plain).help("Return to the current time")
                        } else {
                            LivePill()
                        }
                    }
                    HStack(alignment: .center) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(s.time(d, s.mainTZ)).font(.system(size: 42, weight: .bold, design: .rounded).monospacedDigit())
                            Text(df.string(from: d) + (s.relativeText().map { " · " + $0 } ?? "")).font(.system(size: 12)).opacity(0.85)
                        }
                        Spacer()
                        SkyIcon(h: mh, size: 40)
                    }
                }
                .foregroundStyle(.white).shadow(color: .black.opacity(0.35), radius: 2, y: 1)
            }
            VStack(spacing: 4) {
                DayStrip(s: s)
                HStack { ForEach(["12 AM", "6 AM", "12 PM", "6 PM", "12 AM"], id: \.self) { Text($0).frame(maxWidth: .infinity) } }
                    .font(.system(size: 9)).foregroundStyle(.secondary)
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                ForEach(s.targetIDs, id: \.self) { CityCard(s: s, id: $0) }
            }
            .animation(.easeInOut(duration: 0.2), value: s.targetIDs)
            HStack {
                Button { picking = .add } label: { Label("Add city", systemImage: "plus") }.buttonStyle(PillStyle())
                Spacer()
                Seg(h12: $s.h12)
            }
            HStack {
                AppearanceSeg(mode: $s.appearance)
                Spacer()
                Toggle("Time in menu bar", isOn: $s.showInBar).toggleStyle(.switch).controlSize(.mini).font(.system(size: 12))
            }
            HStack {
                Text("← → time · ⇧ hour · ⌃⌥T open").font(.system(size: 10)).foregroundStyle(.secondary)
                Spacer()
                Button("About") { showAbout() }.buttonStyle(.plain).foregroundStyle(.secondary).font(.system(size: 11))
                Button("Quit") { NSApp.terminate(nil) }.buttonStyle(.plain).foregroundStyle(.secondary).font(.system(size: 11))
            }
            Button { NSWorkspace.shared.open(appSite) } label: {
                HStack(spacing: 4) {
                    Text("Suhail Akhtar's").fontWeight(.semibold)
                    Text("World Time").foregroundStyle(.secondary)
                }
                .font(.system(size: 10)).frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain).help("Open the project page")
        }
    }
}

func showAbout() {
    let credits = NSMutableAttributedString(
        string: "A small menu bar clock for other timezones.\n",
        attributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: NSColor.labelColor])
    credits.append(NSAttributedString(string: "github.com/gitSambhal/world-time",
        attributes: [.font: NSFont.systemFont(ofSize: 11), .link: appSite]))
    NSApp.activate(ignoringOtherApps: true)
    NSApp.orderFrontStandardAboutPanel(options: [
        .applicationName: appName,
        .credits: credits,
        NSApplication.AboutPanelOptionKey(rawValue: "Copyright"): "© 2026 \(appAuthor). MIT License."
    ])
}

func findStatusButton(_ v: NSView?) -> NSStatusBarButton? {
    guard let v = v else { return nil }
    if let b = v as? NSStatusBarButton { return b }
    for sub in v.subviews { if let b = findStatusButton(sub) { return b } }
    return nil
}

func disableWindowAnimations() {
    for w in NSApp.windows where !w.className.contains("StatusBar") { w.animationBehavior = .none }
}

func toggleWidget() {
    disableWindowAnimations()
    for w in NSApp.windows { if let b = findStatusButton(w.contentView) { b.performClick(nil); NSApp.activate(ignoringOtherApps: true); return } }
}

var hotKeyRef: EventHotKeyRef?
func registerHotKey() {
    var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
    InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in
        DispatchQueue.main.async { toggleWidget() }
        return noErr
    }, 1, &spec, nil, nil)
    let id = EventHotKeyID(signature: OSType(0x57544D45), id: 1)
    RegisterEventHotKey(UInt32(kVK_ANSI_T), UInt32(controlKey | optionKey), id, GetApplicationEventTarget(), 0, &hotKeyRef)
}

var lastWidgetHide = Date.distantPast
func widgetIsOpen() -> Bool {
    NSApp.windows.contains { $0.isVisible && $0.frame.width > 250 && !$0.className.contains("StatusBar") }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    var dockHost: NSHostingView<AppClockIcon>?
    var dockSub: AnyCancellable?
    func dockView(_ d: Date) -> AppClockIcon {
        let st = Store.shared, tz = st.mainTZ
        return AppClockIcon(h: fracHour(tz, d), label: st.time(d, tz) as String?, zone: cityFor(st.mainID).short)
    }
    func setupDock() {
        let host = NSHostingView(rootView: dockView(Date()))
        host.frame = NSRect(x: 0, y: 0, width: 128, height: 128)
        NSApp.dockTile.contentView = host
        NSApp.dockTile.display()
        dockHost = host
        let st = Store.shared
        dockSub = Publishers.Merge3(st.$minuteStamp.map { _ in () }, st.$mainID.map { _ in () }, st.$h12.map { _ in () })
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self = self, let host = self.dockHost else { return }
                host.rootView = self.dockView(Date())
                NSApp.dockTile.display()
            }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            if widgetIsOpen() { toggleWidget() }
            else if Date().timeIntervalSince(lastWidgetHide) > 0.6 { toggleWidget() }
        }
        return false
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        registerHotKey()
        setupDock()
        disableWindowAnimations()
        NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: nil, queue: .main) { note in
            (note.object as? NSWindow).map { if !$0.className.contains("StatusBar") { $0.animationBehavior = .none } }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { disableWindowAnimations() }
        for n in [NSWindow.didResignKeyNotification, NSWindow.willCloseNotification] {
            NotificationCenter.default.addObserver(forName: n, object: nil, queue: .main) { note in
                if let w = note.object as? NSWindow, w.frame.width > 250, !w.className.contains("StatusBar") { lastWidgetHide = Date() }
            }
        }
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            if NSApp.keyWindow?.firstResponder is NSTextView { return e }
            let step = e.modifierFlags.contains(.shift) ? 60 : 15
            switch e.keyCode {
            case 123: Store.shared.nudge(-step); return nil
            case 124: Store.shared.nudge(step); return nil
            default: return e
            }
        }
    }
    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let s = Store.shared, d = s.instant
        let m = NSMenu(); m.autoenablesItems = false
        func add(_ cols: [String]) {
            let i = NSMenuItem(title: cols[0] + "\t" + cols.dropFirst().filter { !$0.isEmpty }.joined(separator: "\u{2003}"), action: #selector(noop), keyEquivalent: "")
            i.target = self; i.isEnabled = true
            m.addItem(i)
        }
        add([s.time(d, s.mainTZ), cityFor(s.mainID).name, "main"])
        m.addItem(.separator())
        for id in s.targetIDs {
            guard let tz = TimeZone(identifier: id) else { continue }
            let dd = s.dayDelta(tz, d)
            add([s.time(d, tz), cityFor(id).name, s.diff(tz, d) + (dd != 0 ? (dd > 0 ? " · +1 day" : " · -1 day") : "")])
        }
        m.addItem(.separator())
        let about = NSMenuItem(title: "About " + appName, action: #selector(about), keyEquivalent: "")
        about.target = self
        m.addItem(about)
        return m
    }
    @objc func about() { showAbout() }
    @objc func noop() {}
}

@main
struct WorldTimeApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @ObservedObject var s = Store.shared
    var body: some Scene {
        MenuBarExtra { PopoverView() } label: {
            Image(nsImage: s.menuIcon())
        }
            .menuBarExtraStyle(.window)
    }
}
