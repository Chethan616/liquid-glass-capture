import SwiftUI
import UIKit

/// Backgrounds are generated pixel by pixel at the screen's native resolution so
/// another renderer can reproduce them exactly. Coordinates are device pixels,
/// origin top-left. `s` is the screen scale (pixels per point).
///
/// Definitions (also written into every frames JSON):
///   white      255,255,255
///   black      0,0,0
///   grey       128,128,128
///   checker    8 pt squares; square (0,0) at the top-left is white:
///              white when (floor(x/(8s)) + floor(y/(8s))) is even, else black
///   stripes    vertical stripes 1 pt wide: black when floor(x/s) is even, else white
///   hstripes   horizontal stripes 1 pt tall: black when floor(y/s) is even, else white
///   split      black when x < w/2, else white
///   colorbars  8 vertical bars of width w/8: white, yellow, cyan, green, magenta, red, blue, black
///   gradient   r = round(255*x/(w-1)), g = round(255*y/(h-1)), b = 255 - r
enum Backgrounds {
    static let all = ["white", "black", "grey", "checker", "stripes", "hstripes", "split", "colorbars", "gradient"]

    static let definitions: [String: String] = [
        "white": "rgb(255,255,255) everywhere",
        "black": "rgb(0,0,0) everywhere",
        "grey": "rgb(128,128,128) everywhere",
        "checker": "8pt squares; white when (floor(x/(8*s)) + floor(y/(8*s))) % 2 == 0 else black; x,y device pixels from top-left",
        "stripes": "vertical 1pt stripes; black when floor(x/s) % 2 == 0 else white",
        "hstripes": "horizontal 1pt stripes; black when floor(y/s) % 2 == 0 else white",
        "split": "black when x < w/2 else white (w = width in pixels)",
        "colorbars": "8 vertical bars, bar = floor(x*8/w): white, yellow, cyan, green, magenta, red, blue, black (all 0/255)",
        "gradient": "r = round(255*x/(w-1)), g = round(255*y/(h-1)), b = 255 - r",
        "posenc": "position code: r = round(255*tri(x/(96*s))), g = round(255*tri(y/(96*s))), b = round(255*x/(w-1)); tri(t) = 1 - |2*(t - floor(t)) - 1|",
    ]

    static func definition(_ name: String) -> String {
        if let d = definitions[name] { return d }
        if name.hasPrefix("g") { return "uniform grey rgb(\(name.dropFirst()),\(name.dropFirst()),\(name.dropFirst()))" }
        if name.hasPrefix("c") { return "uniform colour #\(name.dropFirst())" }
        return ""
    }

    static func pixel(_ name: String, _ x: Int, _ y: Int, _ w: Int, _ h: Int, _ s: Int) -> (UInt8, UInt8, UInt8) {
        switch name {
        case "white": return (255, 255, 255)
        case "black": return (0, 0, 0)
        case "grey": return (128, 128, 128)
        case "checker":
            let v: UInt8 = ((x / (8 * s)) + (y / (8 * s))) % 2 == 0 ? 255 : 0
            return (v, v, v)
        case "stripes":
            let v: UInt8 = (x / s) % 2 == 0 ? 0 : 255
            return (v, v, v)
        case "hstripes":
            let v: UInt8 = (y / s) % 2 == 0 ? 0 : 255
            return (v, v, v)
        case "split":
            let v: UInt8 = x < w / 2 ? 0 : 255
            return (v, v, v)
        case "colorbars":
            let bars: [(UInt8, UInt8, UInt8)] = [
                (255, 255, 255), (255, 255, 0), (0, 255, 255), (0, 255, 0),
                (255, 0, 255), (255, 0, 0), (0, 0, 255), (0, 0, 0),
            ]
            return bars[min(7, x * 8 / w)]
        case "posenc":
            func tri(_ t: Double) -> Double { 1 - abs(2 * (t - t.rounded(.down)) - 1) }
            let r = UInt8((255 * tri(Double(x) / Double(96 * s))).rounded())
            let g = UInt8((255 * tri(Double(y) / Double(96 * s))).rounded())
            let b = UInt8((255.0 * Double(x) / Double(max(1, w - 1))).rounded())
            return (r, g, b)
        case "gradient":
            let r = UInt8((255.0 * Double(x) / Double(max(1, w - 1))).rounded())
            let g = UInt8((255.0 * Double(y) / Double(max(1, h - 1))).rounded())
            return (r, g, 255 - r)
        default:
            // "g<level>": uniform grey of that 0-255 level, e.g. g64.
            // "c<RRGGBB>": uniform colour, e.g. cff0000.
            if name.hasPrefix("g"), let v = Int(name.dropFirst()), (0...255).contains(v) {
                return (UInt8(v), UInt8(v), UInt8(v))
            }
            if name.hasPrefix("c"), name.count == 7, let v = Int(name.dropFirst(), radix: 16) {
                return (UInt8((v >> 16) & 255), UInt8((v >> 8) & 255), UInt8(v & 255))
            }
            return (255, 0, 255)
        }
    }

    nonisolated(unsafe) static var cache: [String: CGImage] = [:]

    static func image(_ name: String, width w: Int, height h: Int, scale s: Int) -> CGImage? {
        let key = "\(name)-\(w)x\(h)@\(s)"
        if let c = cache[key] { return c }
        let made = makeImage(name, width: w, height: h, scale: s)
        cache[key] = made
        return made
    }

    static func makeImage(_ name: String, width w: Int, height h: Int, scale s: Int) -> CGImage? {
        var data = [UInt8](repeating: 255, count: w * h * 4)
        for y in 0..<h {
            for x in 0..<w {
                let (r, g, b) = pixel(name, x, y, w, h, s)
                let i = (y * w + x) * 4
                data[i] = r; data[i + 1] = g; data[i + 2] = b; data[i + 3] = 255
            }
        }
        guard let cs = CGColorSpace(name: CGColorSpace.sRGB),
              let provider = CGDataProvider(data: Data(data) as CFData) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                       space: cs, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }
}

/// Full-screen background drawn one image pixel per device pixel.
struct BackgroundView: View {
    let name: String
    var body: some View {
        let screen = UIScreen.main
        let s = Int(screen.scale.rounded())
        let w = Int((screen.bounds.width * screen.scale).rounded())
        let h = Int((screen.bounds.height * screen.scale).rounded())
        Group {
            if let cg = Backgrounds.image(name, width: w, height: h, scale: s) {
                Image(decorative: cg, scale: screen.scale)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: screen.bounds.width, height: screen.bounds.height)
            } else {
                Color.pink
            }
        }
        .frame(width: screen.bounds.width, height: screen.bounds.height)
    }
}
