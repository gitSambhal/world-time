import SwiftUI
import AppKit

struct IconView: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 185, style: .continuous)
        ZStack {
            ZStack {
                LinearGradient(colors: [Color(red: 0.04, green: 0.06, blue: 0.19), Color(red: 0.17, green: 0.13, blue: 0.38), Color(red: 0.48, green: 0.29, blue: 0.60), Color(red: 0.91, green: 0.50, blue: 0.24)], startPoint: .top, endPoint: .bottom)
                ForEach(0..<22, id: \.self) { i in
                    let x = CGFloat((i * 137) % 100) / 100 * 700 + 60, y = CGFloat((i * 71) % 100) / 100 * 330 + 40
                    Circle().fill(.white).frame(width: i % 3 == 0 ? 7 : 4).position(x: x, y: y).opacity(0.85)
                }
                Image(systemName: "sun.max.fill").font(.system(size: 190)).foregroundStyle(Color.yellow)
                    .shadow(color: .orange, radius: 60).position(x: 640, y: 650)
                Image(systemName: "moon.stars.fill").font(.system(size: 150)).foregroundStyle(Color(white: 0.96))
                    .shadow(color: .white.opacity(0.7), radius: 40).position(x: 190, y: 190)
                // clock
                ZStack {
                    Circle().fill(LinearGradient(colors: [Color(white: 1), Color(white: 0.80)], startPoint: .top, endPoint: .bottom))
                    Circle().strokeBorder(LinearGradient(colors: [.white, Color(white: 0.55)], startPoint: .top, endPoint: .bottom), lineWidth: 18)
                    ForEach(0..<12, id: \.self) { i in
                        Capsule().fill(Color(red: 0.10, green: 0.12, blue: 0.30)).frame(width: i % 3 == 0 ? 12 : 7, height: i % 3 == 0 ? 36 : 24)
                            .offset(y: -190).rotationEffect(.degrees(Double(i) * 30))
                    }
                    Capsule().fill(Color(red: 0.10, green: 0.12, blue: 0.30)).frame(width: 22, height: 130).offset(y: -65).rotationEffect(.degrees(305))
                    Capsule().fill(Color(red: 0.10, green: 0.12, blue: 0.30)).frame(width: 16, height: 190).offset(y: -95).rotationEffect(.degrees(60))
                    Circle().fill(Color.orange).frame(width: 40, height: 40).overlay(Circle().strokeBorder(.white, lineWidth: 4))
                    Ellipse().fill(LinearGradient(colors: [.white.opacity(0.85), .clear], startPoint: .top, endPoint: .bottom))
                        .frame(width: 330, height: 150).offset(y: -170)
                }
                .frame(width: 480, height: 480)
                .clipShape(Circle())
                .shadow(color: .black.opacity(0.45), radius: 30, x: 0, y: 24)
                .position(x: 412, y: 430)
                LinearGradient(colors: [.white.opacity(0.28), .clear], startPoint: .top, endPoint: .init(x: 0.5, y: 0.45))
            }
            .frame(width: 824, height: 824)
            .clipShape(shape)
            .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.6), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom), lineWidth: 4))
            .shadow(color: .black.opacity(0.4), radius: 24, x: 0, y: 14)
        }
        .frame(width: 1024, height: 1024)
    }
}

@MainActor func run() {
    _ = NSApplication.shared
    let r = ImageRenderer(content: IconView())
    r.scale = 1
    guard let img = r.nsImage, let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
          let png = rep.representation(using: .png, properties: [:]) else { print("render failed"); exit(1) }
    try! png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
    print("ok \(rep.pixelsWide)x\(rep.pixelsHigh)")
}
MainActor.assumeIsolated { run() }
