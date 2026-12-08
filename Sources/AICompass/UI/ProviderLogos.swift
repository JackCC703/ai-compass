import SwiftUI

// MARK: - Brand marks
//
// SF Symbols ships no brand glyphs, and the nearest look-alikes (`asterisk`,
// `circle.hexagongrid.fill`) read as the wrong product once they sit side by
// side in a row. Both marks below are the official artwork, carried as the
// original SVG path data and parsed at launch — vector at every size, no
// raster assets in the bundle.

/// Claude's sunburst (official artwork, 24×24 viewBox).
struct ClaudeMark: Shape {
    private static let d = "M4.709 15.955l4.72-2.647.08-.23-.08-.128H9.2l-.79-.048-2.698-.073-2.339-.097-2.266-.122-.571-.121L0 11.784l.055-.352.48-.321.686.06 1.52.103 2.278.158 1.652.097 2.449.255h.389l.055-.157-.134-.098-.103-.097-2.358-1.596-2.552-1.688-1.336-.972-.724-.491-.364-.462-.158-1.008.656-.722.881.06.225.061.893.686 1.908 1.476 2.491 1.833.365.304.145-.103.019-.073-.164-.274-1.355-2.446-1.446-2.49-.644-1.032-.17-.619a2.97 2.97 0 01-.104-.729L6.283.134 6.696 0l.996.134.42.364.62 1.414 1.002 2.229 1.555 3.03.456.898.243.832.091.255h.158V9.01l.128-1.706.237-2.095.23-2.695.08-.76.376-.91.747-.492.584.28.48.685-.067.444-.286 1.851-.559 2.903-.364 1.942h.212l.243-.242.985-1.306 1.652-2.064.73-.82.85-.904.547-.431h1.033l.76 1.129-.34 1.166-1.064 1.347-.881 1.142-1.264 1.7-.79 1.36.073.11.188-.02 2.856-.606 1.543-.28 1.841-.315.833.388.091.395-.328.807-1.969.486-2.309.462-3.439.813-.042.03.049.061 1.549.146.662.036h1.622l3.02.225.79.522.474.638-.079.485-1.215.62-1.64-.389-3.829-.91-1.312-.329h-.182v.11l1.093 1.068 2.006 1.81 2.509 2.33.127.578-.322.455-.34-.049-2.205-1.657-.851-.747-1.926-1.62h-.128v.17l.444.649 2.345 3.521.122 1.08-.17.353-.608.213-.668-.122-1.374-1.925-1.415-2.167-1.143-1.943-.14.08-.674 7.254-.316.37-.729.28-.607-.461-.322-.747.322-1.476.389-1.924.315-1.53.286-1.9.17-.632-.012-.042-.14.018-1.434 1.967-2.18 2.945-1.726 1.845-.414.164-.717-.37.067-.662.401-.589 2.388-3.036 1.44-1.882.93-1.086-.006-.158h-.055L4.132 18.56l-1.13.146-.487-.456.061-.746.231-.243 1.908-1.312-.006.006z"

    private static let base = SVGPath.parse(d)

    func path(in rect: CGRect) -> Path {
        Self.base.fitted(into: rect)
    }
}

/// OpenAI's blossom / hexagonal knot (official artwork, 716×716 viewBox).
struct OpenAIMark: Shape {

    private static let d = "M508.749 317.399C516.777 287.314 508.991 253.884 485.389 230.282C461.788 206.681 428.36 198.895 398.273 206.923C376.231 184.928 343.39 174.956 311.148 183.596C278.906 192.234 255.45 217.292 247.36 247.361C217.291 255.451 192.233 278.91 183.595 311.149C174.957 343.391 184.927 376.232 206.924 398.274C198.896 428.359 206.683 461.789 230.284 485.391C253.885 508.992 287.313 516.779 317.401 508.75C339.442 530.745 372.286 540.717 404.525 532.079C436.767 523.441 460.223 498.384 468.313 468.315C498.383 460.224 523.44 436.766 532.078 404.526C540.716 372.285 530.747 339.443 508.749 317.402V317.399ZM470.899 244.776C486.892 260.77 493.488 282.601 490.687 303.412L415.577 260.046C412.411 258.218 408.509 258.218 405.345 260.046L317.401 310.82V277.526C317.401 275.191 318.652 273.005 320.676 271.837L387.644 233.174C414.178 218.353 448.346 222.223 470.901 244.776H470.899ZM357.837 311.144L398.275 334.491V381.185L357.837 404.532L317.398 381.185V334.491L357.837 311.144ZM264.776 269.693C265.207 239.305 285.644 211.649 316.453 203.393C338.3 197.54 360.505 202.744 377.127 215.573L302.014 258.937C298.848 260.764 296.898 264.144 296.898 267.798V369.346L268.065 352.699C266.043 351.531 264.776 349.353 264.776 347.017V269.691V269.693ZM203.391 316.454C209.244 294.608 224.854 277.978 244.276 269.999V356.73C244.276 360.384 246.226 363.763 249.392 365.591L337.337 416.365L308.503 433.013C306.481 434.181 303.961 434.188 301.939 433.02L234.971 394.357C208.868 378.789 195.138 347.261 203.391 316.454ZM244.775 470.9C228.781 454.906 222.186 433.075 224.986 412.264L300.096 455.63C303.263 457.457 307.164 457.457 310.328 455.63L398.273 404.856V438.149C398.273 440.485 397.022 442.671 394.997 443.839L328.029 482.502C301.495 497.322 267.327 493.452 244.772 470.9H244.775ZM450.897 445.982C450.466 476.371 430.029 504.027 399.22 512.283C377.373 518.136 355.168 512.932 338.547 500.102L413.659 456.738C416.826 454.911 418.775 451.532 418.775 447.877V346.329L447.609 362.977C449.631 364.145 450.897 366.323 450.897 368.659V445.985V445.982ZM512.282 399.221C506.429 421.068 490.819 437.697 471.397 445.676V358.946C471.397 355.292 469.448 351.912 466.281 350.085L378.336 299.311L407.17 282.663C409.192 281.495 411.712 281.487 413.734 282.655L480.702 321.318C506.805 336.887 520.536 368.415 512.282 399.221Z"

    private static let base = SVGPath.parse(d)

    func path(in rect: CGRect) -> Path {
        Self.base.fitted(into: rect)
    }
}

// MARK: - Placing a fixed-viewBox path in a view's rect

private extension Path {
    /// Fit the path's own bounds into `rect`, centred, aspect-preserving.
    ///
    /// Scaling by the SVG viewBox would be wrong: the OpenAI artwork sits inside
    /// a 716 pt viewBox with generous margins, so it would draw at half size next
    /// to Claude's, which fills its box edge to edge. The ink bounds are the only
    /// fair common denominator between the two marks.
    func fitted(into rect: CGRect) -> Path {
        let ink = boundingRect
        guard ink.width > 0, ink.height > 0 else { return self }
        let scale = min(rect.width / ink.width, rect.height / ink.height)
        let dx = rect.midX - ink.midX * scale
        let dy = rect.midY - ink.midY * scale
        return applying(CGAffineTransform(translationX: dx, y: dy).scaledBy(x: scale, y: scale))
    }
}

// MARK: - Minimal SVG path-data parser
//
// Covers what brand artwork actually uses: absolute and relative M/L/H/V/C/S/Q/T/A/Z,
// implicit repeated commands, and arc flags written without separators ("0 01-…").
// Anything unrecognised stops the parse rather than looping.
enum SVGPath {

    static func parse(_ d: String) -> Path {
        var scanner = Scanner(Array(d))
        var path = Path()
        var cmd: Character = "M"
        var current = CGPoint.zero
        var subpathStart = CGPoint.zero
        var lastCubicControl: CGPoint?
        var lastQuadControl: CGPoint?

        func point(_ x: CGFloat, _ y: CGFloat, relative: Bool) -> CGPoint {
            relative ? CGPoint(x: current.x + x, y: current.y + y) : CGPoint(x: x, y: y)
        }

        while !scanner.atEnd() {
            if let c = scanner.command() { cmd = c }
            let relative = cmd.isLowercase

            switch Character(cmd.lowercased()) {
            case "m":
                guard let x = scanner.number(), let y = scanner.number() else { return path }
                let p = point(x, y, relative: relative)
                path.move(to: p)
                current = p
                subpathStart = p
                cmd = relative ? "l" : "L"
                lastCubicControl = nil
                lastQuadControl = nil

            case "l":
                guard let x = scanner.number(), let y = scanner.number() else { return path }
                let p = point(x, y, relative: relative)
                path.addLine(to: p)
                current = p
                lastCubicControl = nil
                lastQuadControl = nil

            case "h":
                guard let x = scanner.number() else { return path }
                current = CGPoint(x: relative ? current.x + x : x, y: current.y)
                path.addLine(to: current)
                lastCubicControl = nil
                lastQuadControl = nil

            case "v":
                guard let y = scanner.number() else { return path }
                current = CGPoint(x: current.x, y: relative ? current.y + y : y)
                path.addLine(to: current)
                lastCubicControl = nil
                lastQuadControl = nil

            case "c":
                guard let x1 = scanner.number(), let y1 = scanner.number(),
                      let x2 = scanner.number(), let y2 = scanner.number(),
                      let x = scanner.number(), let y = scanner.number() else { return path }
                let c1 = point(x1, y1, relative: relative)
                let c2 = point(x2, y2, relative: relative)
                let end = point(x, y, relative: relative)
                path.addCurve(to: end, control1: c1, control2: c2)
                current = end
                lastCubicControl = c2
                lastQuadControl = nil

            case "s":
                guard let x2 = scanner.number(), let y2 = scanner.number(),
                      let x = scanner.number(), let y = scanner.number() else { return path }
                let c1 = lastCubicControl.map { CGPoint(x: 2 * current.x - $0.x, y: 2 * current.y - $0.y) } ?? current
                let c2 = point(x2, y2, relative: relative)
                let end = point(x, y, relative: relative)
                path.addCurve(to: end, control1: c1, control2: c2)
                current = end
                lastCubicControl = c2
                lastQuadControl = nil

            case "q":
                guard let x1 = scanner.number(), let y1 = scanner.number(),
                      let x = scanner.number(), let y = scanner.number() else { return path }
                let c1 = point(x1, y1, relative: relative)
                let end = point(x, y, relative: relative)
                path.addQuadCurve(to: end, control: c1)
                current = end
                lastQuadControl = c1
                lastCubicControl = nil

            case "t":
                guard let x = scanner.number(), let y = scanner.number() else { return path }
                let c1 = lastQuadControl.map { CGPoint(x: 2 * current.x - $0.x, y: 2 * current.y - $0.y) } ?? current
                let end = point(x, y, relative: relative)
                path.addQuadCurve(to: end, control: c1)
                current = end
                lastQuadControl = c1
                lastCubicControl = nil

            case "a":
                guard let rx = scanner.number(), let ry = scanner.number(),
                      let rotation = scanner.number(),
                      let largeArc = scanner.flag(), let sweep = scanner.flag(),
                      let x = scanner.number(), let y = scanner.number() else { return path }
                let end = point(x, y, relative: relative)
                appendArc(to: &path, from: current, end: end,
                          rx: rx, ry: ry, rotationDegrees: rotation,
                          largeArc: largeArc, sweep: sweep)
                current = end
                lastCubicControl = nil
                lastQuadControl = nil

            case "z":
                path.closeSubpath()
                current = subpathStart
                lastCubicControl = nil
                lastQuadControl = nil
                cmd = "M"

            default:
                return path
            }
        }
        return path
    }

    /// Endpoint → centre parameterisation, split into ≤90° cubic segments.
    private static func appendArc(to path: inout Path,
                                  from start: CGPoint, end: CGPoint,
                                  rx rxIn: CGFloat, ry ryIn: CGFloat,
                                  rotationDegrees: CGFloat,
                                  largeArc: Bool, sweep: Bool) {
        var rx = abs(rxIn), ry = abs(ryIn)
        if rx == 0 || ry == 0 || (start.x == end.x && start.y == end.y) {
            path.addLine(to: end)
            return
        }

        let phi = rotationDegrees * .pi / 180
        let cosPhi = cos(phi), sinPhi = sin(phi)
        let dx = (start.x - end.x) / 2, dy = (start.y - end.y) / 2
        let x1p = cosPhi * dx + sinPhi * dy
        let y1p = -sinPhi * dx + cosPhi * dy

        // Grow the radii if they are too small to span the endpoints.
        let lambda = (x1p * x1p) / (rx * rx) + (y1p * y1p) / (ry * ry)
        if lambda > 1 {
            let k = sqrt(lambda)
            rx *= k
            ry *= k
        }

        let sign: CGFloat = (largeArc != sweep) ? 1 : -1
        let numerator = max(0, rx * rx * ry * ry - rx * rx * y1p * y1p - ry * ry * x1p * x1p)
        let denominator = rx * rx * y1p * y1p + ry * ry * x1p * x1p
        let coefficient = sign * sqrt(denominator == 0 ? 0 : numerator / denominator)
        let cxp = coefficient * (rx * y1p / ry)
        let cyp = coefficient * (-ry * x1p / rx)
        let cx = cosPhi * cxp - sinPhi * cyp + (start.x + end.x) / 2
        let cy = sinPhi * cxp + cosPhi * cyp + (start.y + end.y) / 2

        func angle(_ ux: CGFloat, _ uy: CGFloat) -> CGFloat { atan2(uy, ux) }
        let theta1 = angle((x1p - cxp) / rx, (y1p - cyp) / ry)
        let theta2 = angle((-x1p - cxp) / rx, (-y1p - cyp) / ry)
        var delta = theta2 - theta1
        if sweep && delta < 0 { delta += 2 * .pi }
        if !sweep && delta > 0 { delta -= 2 * .pi }

        let segments = max(1, Int((abs(delta) / (.pi / 2)).rounded(.up)))
        let step = delta / CGFloat(segments)
        let alpha = 4.0 / 3.0 * tan(step / 4)

        func curvePoint(_ t: CGFloat) -> CGPoint {
            let ct = cos(t), st = sin(t)
            return CGPoint(x: cx + cosPhi * rx * ct - sinPhi * ry * st,
                           y: cy + sinPhi * rx * ct + cosPhi * ry * st)
        }
        func tangent(_ t: CGFloat) -> CGPoint {
            let ct = cos(t), st = sin(t)
            return CGPoint(x: -cosPhi * rx * st - sinPhi * ry * ct,
                           y: -sinPhi * rx * st + cosPhi * ry * ct)
        }

        var t0 = theta1
        var previous = start
        for _ in 0..<segments {
            let t1 = t0 + step
            let p1 = curvePoint(t1)
            let d0 = tangent(t0), d1 = tangent(t1)
            let c1 = CGPoint(x: previous.x + alpha * d0.x, y: previous.y + alpha * d0.y)
            let c2 = CGPoint(x: p1.x - alpha * d1.x, y: p1.y - alpha * d1.y)
            path.addCurve(to: p1, control1: c1, control2: c2)
            previous = p1
            t0 = t1
        }
    }

    // MARK: Tokenising

    private struct Scanner {
        private let characters: [Character]
        private var index = 0

        init(_ characters: [Character]) { self.characters = characters }

        mutating func atEnd() -> Bool { skipSeparators(); return index >= characters.count }

        mutating func command() -> Character? {
            skipSeparators()
            guard index < characters.count, characters[index].isLetter else { return nil }
            let ch = characters[index]
            index += 1
            return ch
        }

        mutating func number() -> CGFloat? {
            skipSeparators()
            var text = ""
            if index < characters.count, characters[index] == "+" || characters[index] == "-" {
                text.append(characters[index])
                index += 1
            }
            var seenDot = false
            while index < characters.count {
                let ch = characters[index]
                if ch.isNumber {
                    text.append(ch)
                    index += 1
                } else if ch == ".", !seenDot {
                    seenDot = true
                    text.append(ch)
                    index += 1
                } else if ch == "e" || ch == "E" {
                    text.append(ch)
                    index += 1
                    if index < characters.count, characters[index] == "+" || characters[index] == "-" {
                        text.append(characters[index])
                        index += 1
                    }
                } else {
                    break
                }
            }
            return Double(text).map { CGFloat($0) }
        }

        /// Arc flags may be written as a run of digits without separators ("0 01-…").
        mutating func flag() -> Bool? {
            skipSeparators()
            guard index < characters.count else { return nil }
            switch characters[index] {
            case "0": index += 1; return false
            case "1": index += 1; return true
            default:  return nil
            }
        }

        private mutating func skipSeparators() {
            while index < characters.count {
                let ch = characters[index]
                guard ch == " " || ch == "," || ch == "\n" || ch == "\r" || ch == "\t" else { return }
                index += 1
            }
        }
    }
}
