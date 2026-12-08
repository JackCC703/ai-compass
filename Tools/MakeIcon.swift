// Renders the AI Compass app icon into an .icns.
//
//   swiftc -O Tools/MakeIcon.swift -o /tmp/makeicon && /tmp/makeicon
//
// Four status dots in a cross, one per TaskStatus colour the island already uses:
// orange (needs input) up top where attention lands, green (running) right,
// grey (completed) settled at the bottom, red (failed) set aside on the left.
// Each size is drawn from the geometry rather than downscaled, so the 16 px
// copy keeps its gaps crisp instead of smearing into a blob.

import CoreGraphics
import AppKit

// The app's own palette (Sources/AICompass/Core/Models.swift), softened.
let rawOrange = NSColor(srgbRed: 0xFF/255, green: 0x9F/255, blue: 0x0A/255, alpha: 1)
let rawGreen  = NSColor(srgbRed: 0x30/255, green: 0xD1/255, blue: 0x58/255, alpha: 1)
let rawGray   = NSColor(srgbRed: 0x8E/255, green: 0x8E/255, blue: 0x93/255, alpha: 1)
let rawRed    = NSColor(srgbRed: 0xFF/255, green: 0x45/255, blue: 0x3A/255, alpha: 1)

/// Icon tint: 0 = the status palette verbatim, 1 = fully pastel.
/// The island itself stays at full saturation; only the icon eases off.
let tint: CGFloat = 0.33

func hsl(_ c: NSColor) -> (h: CGFloat, s: CGFloat, l: CGFloat) {
    let rgb = c.usingColorSpace(.sRGB) ?? c
    let r = rgb.redComponent, g = rgb.greenComponent, b = rgb.blueComponent
    let mx = max(r, g, b), mn = min(r, g, b)
    let l = (mx + mn) / 2
    guard mx > mn else { return (0, 0, l) }
    let d = mx - mn
    let s = l > 0.5 ? d / (2 - mx - mn) : d / (mx + mn)
    var h: CGFloat
    switch mx {
    case r:  h = (g - b) / d + (g < b ? 6 : 0)
    case g:  h = (b - r) / d + 2
    default: h = (r - g) / d + 4
    }
    return (h / 6, s, l)
}

func fromHSL(_ h: CGFloat, _ s: CGFloat, _ l: CGFloat) -> NSColor {
    func channel(_ p: CGFloat, _ q: CGFloat, _ t0: CGFloat) -> CGFloat {
        var t = t0
        if t < 0 { t += 1 }
        if t > 1 { t -= 1 }
        if t < 1.0 / 6 { return p + (q - p) * 6 * t }
        if t < 0.5 { return q }
        if t < 2.0 / 3 { return p + (q - p) * (2.0 / 3 - t) * 6 }
        return p
    }
    let q = l < 0.5 ? l * (1 + s) : l + s - l * s
    let p = 2 * l - q
    return NSColor(srgbRed: channel(p, q, h + 1.0 / 3),
                   green: channel(p, q, h),
                   blue: channel(p, q, h - 1.0 / 3), alpha: 1)
}

/// Pull saturation down and lightness up together — dimming alone just greys the
/// colour out, which loses the status meaning the dots are carrying.
func soften(_ c: NSColor, _ t: CGFloat) -> NSColor {
    let (h, s, l) = hsl(c)
    return fromHSL(h, s * (1 - 0.42 * t), l + (0.84 - l) * 0.42 * t)
}

let orange = soften(rawOrange, tint)
let green  = soften(rawGreen, tint)
let gray   = soften(rawGray, tint)
let red    = soften(rawRed, tint)

let paper  = NSColor(srgbRed: 0.996, green: 0.996, blue: 0.998, alpha: 1)
let paperBottom = NSColor(srgbRed: 0.957, green: 0.957, blue: 0.965, alpha: 1)

/// Dots sit at `arm` from centre; `radius` and `arm` are fractions of the squircle side.
let dotRadius: CGFloat = 0.105
let dotArm: CGFloat = 0.275

func render(px: Int) -> CGImage {
    let side = CGFloat(px)
    let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    ctx.setShouldAntialias(true)

    // macOS icon grid: the artwork occupies ~80 % of the canvas, centred.
    let inset = side * 0.0977
    let shape = CGRect(x: inset, y: inset, width: side - inset * 2, height: side - inset * 2)
    let radius = shape.width * 0.2237
    let squircle = CGPath(roundedRect: shape, cornerWidth: radius, cornerHeight: radius, transform: nil)

    // Soft contact shadow, as Apple's own icons carry. A pale icon needs a touch
    // more of it or it dissolves into a light desktop.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -side * 0.010),
                  blur: side * 0.040,
                  color: NSColor(white: 0, alpha: 0.42).cgColor)
    ctx.addPath(squircle)
    ctx.setFillColor(paperBottom.cgColor)
    ctx.fillPath()
    ctx.restoreGState()

    // A barely-there vertical gradient keeps the face from reading as flat paper.
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let gradient = CGGradient(colorsSpace: space,
                              colors: [paper.cgColor, paperBottom.cgColor] as CFArray,
                              locations: [0, 1])!
    ctx.drawLinearGradient(gradient,
                           start: CGPoint(x: 0, y: shape.maxY),
                           end: CGPoint(x: 0, y: shape.minY),
                           options: [])
    ctx.restoreGState()

    // Hairline rim: on white this is the whole silhouette, so it carries the edge.
    ctx.addPath(squircle)
    ctx.setStrokeColor(NSColor(white: 0, alpha: 0.11).cgColor)
    ctx.setLineWidth(max(1, side * 0.004))
    ctx.strokePath()

    // Clockwise from the top. Core Graphics has y up, so +90° is straight up.
    let dots: [(NSColor, CGFloat)] = [(orange, 90), (green, 0), (gray, -90), (red, 180)]
    for (color, degrees) in dots {
        let a = degrees * .pi / 180
        let cx = shape.midX + dotArm * shape.width * cos(a)
        let cy = shape.midY + dotArm * shape.width * sin(a)
        let r = dotRadius * shape.width
        let rect = CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)
        ctx.addPath(CGPath(ellipseIn: rect, transform: nil))
        ctx.setFillColor(color.cgColor)
        ctx.fillPath()
    }

    return ctx.makeImage()!
}

func png(_ image: CGImage) -> Data {
    NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
}

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let iconset = root.appendingPathComponent("build/AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try! FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

// (logical points, 1x file, 2x file)
let entries: [(Int, String, String)] = [
    (16, "icon_16x16.png", "icon_16x16@2x.png"),
    (32, "icon_32x32.png", "icon_32x32@2x.png"),
    (128, "icon_128x128.png", "icon_128x128@2x.png"),
    (256, "icon_256x256.png", "icon_256x256@2x.png"),
    (512, "icon_512x512.png", "icon_512x512@2x.png"),
]
for (points, oneX, twoX) in entries {
    try! png(render(px: points)).write(to: iconset.appendingPathComponent(oneX))
    try! png(render(px: points * 2)).write(to: iconset.appendingPathComponent(twoX))
}

let icns = root.appendingPathComponent("assets/AppIcon.icns")
try! FileManager.default.createDirectory(at: icns.deletingLastPathComponent(),
                                         withIntermediateDirectories: true)
let convert = Process()
convert.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
convert.arguments = ["-c", "icns", iconset.path, "-o", icns.path]
try! convert.run()
convert.waitUntilExit()
print(convert.terminationStatus == 0 ? "icns -> \(icns.path)" : "iconutil failed")
