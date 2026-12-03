import UIKit

/// Built-in example images, generated in code: a ball on a table lit from the upper left,
/// and a beginner's pencil drawing of it photographed at a slight angle on a desk.
enum Examples {
    private static func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let t = min(1, max(0, (x - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }

    private struct Sample { let v: Double; let diff: Double?; let a: Double }

    private static func scene(_ x: Double, _ y: Double) -> Sample {
        let cx = 300.0, cy = 205.0, R = 115.0, horizon = 255.0
        var bg: Double
        if y < horizon {
            bg = 0.80 - 0.12 * (y / horizon) + 0.07 * (1 - x / 600)
        } else {
            bg = 0.70 + 0.10 * ((y - horizon) / 195) - 0.04 * (x / 600)
            let ex = (x - (cx + 80)) / 155, ey = (y - 318) / 36
            bg *= 0.38 + 0.62 * smooth(0.25, 1.05, ex * ex + ey * ey)
            let ox = (x - (cx + 5)) / 70, oy = (y - 319) / 10
            bg *= 0.55 + 0.45 * smooth(0, 1, ox * ox + oy * oy)
        }
        let dx = (x - cx) / R, dy = (y - cy) / R, rr = dx * dx + dy * dy
        if rr >= 1.02 { return Sample(v: bg, diff: nil, a: 0) }
        let L = (-0.55, -0.62, 0.56), nz = sqrt(max(0, 1 - rr))
        let diff = max(0, dx * L.0 + dy * L.1 + nz * L.2)
        let refl = max(0, dy) * 0.13 * (1 - diff)
        let v = 0.09 + 0.80 * diff + refl + pow(diff, 40) * 0.08
        let a = min(1, max(0, (1 - sqrt(rr)) * R + 0.5))
        return Sample(v: v * a + bg * (1 - a), diff: diff, a: a)
    }

    static func reference() -> UIImage {
        let w = 600, h = 450
        var px = [UInt8](repeating: 255, count: w * h * 4)
        for y in 0..<h {
            for x in 0..<w {
                let v = min(1, scene(Double(x), Double(y)).v) + Double.random(in: -0.0075...0.0075)
                let j = (y * w + x) * 4
                px[j] = UInt8(max(0, min(255, v * 262)))
                px[j + 1] = UInt8(max(0, min(255, v * 252)))
                px[j + 2] = UInt8(max(0, min(255, v * 238)))
            }
        }
        return RGBAImage(width: w, height: h, pixels: px).uiImage
    }

    static func drawingPhoto() -> UIImage {
        let pw = 560, ph = 420, s = 600.0 / Double(pw)
        var px = [UInt8](repeating: 255, count: pw * ph * 4)
        for y in 0..<ph {
            for x in 0..<pw {
                let X = Double(x) * s, Y = Double(y) * s, sc = scene(X, Y)
                var dark = 0.0
                let hatch = 0.55 + 0.45 * sin(Double(x + y) * 0.95)
                if let d = sc.diff, sc.a > 0.5 {
                    dark = 0.40 * pow(1 - d, 1.15) * (0.7 + 0.3 * hatch)
                } else if Y > 255 {
                    let ex = (X - 370) / 120, ey = (Y - 322) / 26
                    dark = 0.13 * (1 - smooth(0.3, 1, ex * ex + ey * ey)) * (0.6 + 0.4 * hatch)
                }
                let r = hypot(X - 300, Y - 205)
                if abs(r - 115) < 1.3 { dark = max(dark, 0.42) }
                if abs(Y - 255) < 1 && r > 118 { dark = max(dark, 0.30) }
                let paper = 0.94 + Double.random(in: -0.015...0.015), v = paper * (1 - dark)
                let j = (y * pw + x) * 4
                px[j] = UInt8(min(255, v * 255)); px[j + 1] = UInt8(min(255, v * 252)); px[j + 2] = UInt8(min(255, v * 246))
            }
        }
        let paperImg = RGBAImage(width: pw, height: ph, pixels: px).uiImage
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        fmt.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: 900, height: 675), format: fmt).image { r in
            let ctx = r.cgContext
            UIColor(red: 108 / 255, green: 94 / 255, blue: 80 / 255, alpha: 1).setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 900, height: 675))
            for _ in 0..<120 {
                UIColor(red: CGFloat.random(in: 60...100) / 255, green: CGFloat.random(in: 50...80) / 255,
                        blue: 40 / 255, alpha: 0.08).setFill()
                ctx.fill(CGRect(x: 0, y: CGFloat.random(in: 0...675), width: 900, height: CGFloat.random(in: 1...4)))
            }
            ctx.saveGState()
            ctx.translateBy(x: 452, y: 342)
            ctx.rotate(by: -0.06)
            ctx.setShadow(offset: CGSize(width: 0, height: 6), blur: 20, color: UIColor.black.withAlphaComponent(0.35).cgColor)
            paperImg.draw(in: CGRect(x: -pw / 2, y: -ph / 2, width: pw, height: ph))
            ctx.restoreGState()
            let colors = [UIColor.white.withAlphaComponent(0.05).cgColor, UIColor.black.withAlphaComponent(0.12).cgColor] as CFArray
            if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                ctx.drawLinearGradient(g, start: .zero, end: CGPoint(x: 900, y: 675), options: [])
            }
        }
    }
}
