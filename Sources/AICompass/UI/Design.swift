import SwiftUI
import AppKit

// MARK: - Design tokens

enum T {
    // A tight, quiet scale. Nothing in this app should shout.
    static let radiusIsland: CGFloat = 26
    static let radiusCard: CGFloat = 14
    static let radiusPill: CGFloat = 999

    static let gap: CGFloat = 12
    static let pad: CGFloat = 16

    static func title(_ size: CGFloat = 13, _ weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .default)
    }
    static func mono(_ size: CGFloat = 11) -> Font {
        .system(size: size, weight: .medium, design: .monospaced)
    }

    /// Foreground that adapts to the glass behind it.
    static let primary = Color.primary
    static let secondary = Color.primary.opacity(0.62)
    static let tertiary = Color.primary.opacity(0.38)
}

/// The island's glass: a dark, deep surface that stays legible on any wallpaper.
/// A real Dynamic Island is always dark — following the system appearance would make
/// it wash out on light desktops, which is exactly what makes homegrown versions look
/// cheap. So we pin the island to a dark palette and lean on depth, not translucency,
/// for the "floating" read.
struct IslandBackground: ViewModifier {
    var expanded: Bool
    var radius: CGFloat
    /// Fused with the camera notch: pure black, no translucent material.
    /// Corners stay rounded — a rounded shape reads as deliberate hardware,
    /// square ones just read as a clipped rectangle.
    var fused: Bool = false
    /// Square top corners are only right when the glass runs into the screen edge.
    var squareTop: Bool = false

    private var shape: UnevenRoundedRectangle {
        // Fused with the notch, the top edge runs into the bezel: square top corners
        // read as "this grew out of the hardware". Rounded ones leave two little
        // wedges of wallpaper above the shoulders, which is what looked off.
        UnevenRoundedRectangle(
            topLeadingRadius: squareTop ? 0 : radius,
            bottomLeadingRadius: radius,
            bottomTrailingRadius: radius,
            topTrailingRadius: squareTop ? 0 : radius,
            style: .continuous)
    }

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    // Base: near-black glass, slightly lifted so it reads as material.
                    shape
                        .fill(fused ? Color.black : Color(white: 0.085))

                    // A hint of the desktop showing through — enough to feel native,
                    // not enough to hurt text contrast.
                    shape
                        .fill(.ultraThinMaterial)
                        .opacity(fused ? 0 : 0.30)
                        .blendMode(.plusLighter)
                        .mask(shape)

                    // Top sheen: the single detail that sells "glass".
                    shape
                        .fill(
                            LinearGradient(
                                colors: [Color.white.opacity(fused ? 0.03 : 0.10), .clear,
                                         Color.black.opacity(0.18)],
                                startPoint: .top, endPoint: .bottom)
                        )
                        .blendMode(.overlay)

                    // Hairline rim.
                    shape
                        .strokeBorder(
                            LinearGradient(
                                colors: [Color.white.opacity(fused ? 0 : 0.26), Color.white.opacity(0.05)],
                                startPoint: .top, endPoint: .bottom),
                            lineWidth: 0.7
                        )
                }
            }
            .compositingGroup()
            .environment(\.colorScheme, .dark)
    }
}

extension View {
    func islandGlass(expanded: Bool, fused: Bool = ScreenMetrics.hasNotch) -> some View {
        // Fused: a gentler bottom curve than the floating capsule, otherwise the
        // silhouette fights the notch's own corners right next to it.
        let r: CGFloat = expanded ? 24 : (fused ? 13 : 19)
        // Both states run into the physical top edge, so square top corners are
        // correct there: a rounded corner at the screen edge would show wallpaper
        // through it and read as a floating card rather than an island.
        return modifier(IslandBackground(expanded: expanded, radius: r,
                                         fused: fused, squareTop: fused))
    }
}

// MARK: - Menu bar mark

/// The app icon's four-dot cross, reduced to a template image: the menu bar
/// tints it for light and dark desktops, so it carries no colour of its own.
/// The dots get more air than in the icon — at 18 pt a tight cluster smears.
enum MenuBarMark {
    /// Built as a concrete bitmap rather than `NSImage(size:flipped:drawingHandler:)`:
    /// a deferred-drawing image leaves the status item unable to measure itself, and
    /// the item is laid out at the screen origin instead of in the status bar.
    static func image(size: CGFloat = 18) -> NSImage {
        let scale: CGFloat = 2
        let pixels = Int(size * scale)
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                   bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                   isPlanar: false, colorSpaceName: .deviceRGB,
                                   bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = NSSize(width: size, height: size)

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSColor.black.setFill()
        let arm = size * 0.29
        let radius = size * 0.135
        for degrees in stride(from: 0, to: 360, by: 90) {
            let angle = CGFloat(degrees) * .pi / 180
            let center = CGPoint(x: size / 2 + arm * cos(angle),
                                 y: size / 2 + arm * sin(angle))
            NSBezierPath(ovalIn: NSRect(x: center.x - radius, y: center.y - radius,
                                        width: radius * 2, height: radius * 2)).fill()
        }
        NSGraphicsContext.restoreGraphicsState()

        let image = NSImage(size: NSSize(width: size, height: size))
        image.addRepresentation(rep)
        image.isTemplate = true
        return image
    }
}

// MARK: - Status dot

struct StatusDot: View {
    let status: TaskStatus
    var pulsing: Bool = false

    @State private var phase: CGFloat = 0

    var body: some View {
        ZStack {
            if pulsing && status == .running {
                Circle()
                    .fill(status.color.opacity(0.28))
                    .frame(width: 14, height: 14)
                    .scaleEffect(CGFloat(1) + phase * CGFloat(0.55))
                    .opacity(Double(1) - Double(phase) * 0.8)            }
            Circle()
                .fill(status.color)
                .frame(width: 6.5, height: 6.5)
                .overlay(
                    Circle().strokeBorder(Color.black.opacity(0.18), lineWidth: 0.5)
                )
        }
        .frame(width: 14, height: 14)
        .onAppear {
            guard pulsing && status == .running else { return }
            withAnimation(.easeOut(duration: 1.8).repeatForever(autoreverses: false)) {
                phase = 1
            }
        }
    }
}

// MARK: - Provider glyph

struct ProviderGlyph: View {
    let provider: AIProvider
    var size: CGFloat = 15

    var body: some View {
        Group {
            switch provider {
            // Brand marks have no SF Symbol; a stand-in always reads as the wrong
            // product. Codex is OpenAI's too, so it carries the same blossom — the
            // accent colour is what tells the two rows apart.
            case .claudeCode:
                ClaudeMark().fill(provider.accent)
            case .codex, .chatGPT:
                OpenAIMark().fill(provider.accent)
            default:
                Image(systemName: provider.glyph)
                    .font(.system(size: size * 0.72, weight: .semibold))
                    .foregroundStyle(provider.accent)
            }
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Small controls

struct IconButton: View {
    let symbol: String
    var help: String = ""
    var tint: Color = .primary.opacity(0.75)
    let action: () -> Void

    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(hover ? .primary : tint)
                .frame(width: 22, height: 22)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color.white.opacity(hover ? 0.12 : 0))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help(help)
    }
}

/// A quiet pill used for counts and filters.
struct CountPill: View {
    let text: String
    var color: Color = .secondary
    var filled: Bool = false

    var body: some View {
        Text(text)
            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(filled ? Color.black.opacity(0.85) : color)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(
                Capsule()
                    .fill(filled ? color : color.opacity(0.16))
                    .overlay(
                        Capsule().strokeBorder(color.opacity(filled ? 0 : 0.22), lineWidth: 0.6)
                    )
            )
    }
}
