import UIKit

/// An 8-bit RGBA bitmap, rows top to bottom.
struct RGBAImage {
    let width: Int
    let height: Int
    var pixels: [UInt8]

    init(width: Int, height: Int, pixels: [UInt8]) {
        self.width = width
        self.height = height
        self.pixels = pixels
    }

    /// Flattens a UIImage (respecting its orientation) and scales it so its longest side is at most `maxSide`.
    init?(uiImage: UIImage, maxSide: CGFloat) {
        let size = uiImage.size
        guard size.width > 0, size.height > 0 else { return nil }
        let k = min(1, maxSide / max(size.width, size.height))
        let w = max(1, Int((size.width * k).rounded()))
        let h = max(1, Int((size.height * k).rounded()))
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        fmt.opaque = true
        let flat = UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: fmt).image { _ in
            uiImage.draw(in: CGRect(x: 0, y: 0, width: w, height: h))
        }
        guard let cg = flat.cgImage else { return nil }
        self.init(cgImage: cg)
    }

    init?(cgImage cg: CGImage) {
        let w = cg.width, h = cg.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        let ok: Bool = px.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard ok else { return nil }
        self.init(width: w, height: h, pixels: px)
    }

    var cgImage: CGImage? {
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                       bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    var uiImage: UIImage { cgImage.map { UIImage(cgImage: $0) } ?? UIImage() }

    func gray() -> [Float] {
        var g = [Float](repeating: 0, count: width * height)
        for i in 0..<(width * height) {
            let j = i * 4
            g[i] = (0.299 * Float(pixels[j]) + 0.587 * Float(pixels[j + 1]) + 0.114 * Float(pixels[j + 2])) / 255
        }
        return g
    }
}

struct LightDir {
    let dx: CGFloat
    let dy: CGFloat
    let word: String
}

/// Value-map processing: blur ("squint"), group into tones, find edges, light direction, paper corners, perspective warp.
enum VP {
    static let blue: (UInt8, UInt8, UInt8) = (42, 130, 188)

    static func blur(_ src: [Float], _ w: Int, _ h: Int, _ r: Int) -> [Float] {
        if r < 1 { return src }
        var a = src
        let k = Float(2 * r + 1)
        for _ in 0..<2 {
            var b = [Float](repeating: 0, count: w * h)
            for y in 0..<h {
                let row = y * w
                var acc: Float = 0
                for x in -r...r { acc += a[row + min(w - 1, max(0, x))] }
                for x in 0..<w {
                    b[row + x] = acc / k
                    acc += a[row + min(w - 1, x + r + 1)] - a[row + max(0, x - r)]
                }
            }
            var c = [Float](repeating: 0, count: w * h)
            for x in 0..<w {
                var acc: Float = 0
                for y in -r...r { acc += b[min(h - 1, max(0, y)) * w + x] }
                for y in 0..<h {
                    c[y * w + x] = acc / k
                    acc += b[min(h - 1, y + r + 1) * w + x] - b[max(0, y - r) * w + x]
                }
            }
            a = c
        }
        return a
    }

    static func percentile(_ a: [Float], _ p: Float) -> Float {
        let step = max(1, a.count / 40000)
        var s: [Float] = []
        s.reserveCapacity(a.count / step + 1)
        var i = 0
        while i < a.count { s.append(a[i]); i += step }
        s.sort()
        let idx = min(s.count - 1, max(0, Int(p * Float(s.count - 1))))
        return s[idx]
    }

    /// Tone index per pixel: 0 = lightest, n-1 = darkest.
    static func quantize(_ b: [Float], lo: Float, hi: Float, n: Int) -> [UInt8] {
        let span = max(0.04, hi - lo)
        var out = [UInt8](repeating: 0, count: b.count)
        for i in 0..<b.count {
            var t = (b[i] - lo) / span
            t = t < 0 ? 0 : (t > 0.9999 ? 0.9999 : t)
            out[i] = UInt8(n - 1 - Int(t * Float(n)))
        }
        return out
    }

    static func toneGrey(_ i: Int, _ n: Int) -> UInt8 {
        UInt8((246.0 - Double(i) / Double(max(1, n - 1)) * 212.0).rounded())
    }

    static func markEdges(_ px: inout [UInt8], _ lv: [UInt8], _ w: Int, _ h: Int) {
        guard w > 1, h > 1 else { return }
        for y in 0..<(h - 1) {
            for x in 0..<(w - 1) {
                let i = y * w + x
                if lv[i] != lv[i + 1] || lv[i] != lv[i + w] {
                    let j = i * 4
                    px[j] = blue.0; px[j + 1] = blue.1; px[j + 2] = blue.2; px[j + 3] = 255
                }
            }
        }
    }

    static func paintLevels(_ lv: [UInt8], _ w: Int, _ h: Int, _ n: Int, edges: Bool) -> RGBAImage {
        var px = [UInt8](repeating: 255, count: w * h * 4)
        for i in 0..<lv.count {
            let g = toneGrey(Int(lv[i]), n), j = i * 4
            px[j] = g; px[j + 1] = g; px[j + 2] = g
        }
        if edges { markEdges(&px, lv, w, h) }
        return RGBAImage(width: w, height: h, pixels: px)
    }

    struct RefAnalysis {
        let levels: [UInt8]
        let area: [Float]
        let light: LightDir?
    }

    static func analyze(gray: [Float], w: Int, h: Int, n: Int, squint: Int) -> RefAnalysis {
        let r = Int((Float(squint) * Float(max(w, h)) / 360).rounded())
        let b = blur(gray, w, h, r)
        let lv = quantize(b, lo: percentile(b, 0.02), hi: percentile(b, 0.98), n: n)
        var area = [Float](repeating: 0, count: n)
        var lx = 0.0, ly = 0.0, lc = 0.0, dx0 = 0.0, dy0 = 0.0, dc = 0.0
        for y in 0..<h {
            for x in 0..<w {
                let l = Int(lv[y * w + x])
                area[l] += 1
                if l == 0 { lx += Double(x); ly += Double(y); lc += 1 }
                if l == n - 1 { dx0 += Double(x); dy0 += Double(y); dc += 1 }
            }
        }
        area = area.map { $0 / Float(w * h) }
        var light: LightDir?
        if lc > 0, dc > 0 {
            let vx = lx / lc - dx0 / dc, vy = ly / lc - dy0 / dc, len = hypot(vx, vy)
            if len > Double(min(w, h)) * 0.05 {
                let ang = atan2(vy, vx)
                let sec = ((Int((ang / (Double.pi / 4)).rounded()) % 8) + 8) % 8
                let words = ["the right", "the lower right", "below", "the lower left",
                             "the left", "the upper left", "above", "the upper right"]
                light = LightDir(dx: vx / len, dy: vy / len, word: words[sec])
            }
        }
        return RefAnalysis(levels: lv, area: area, light: light)
    }

    // MARK: Paper detection

    static func insetQuad(_ w: Int, _ h: Int) -> [CGPoint] {
        let mx = CGFloat(w) * 0.04, my = CGFloat(h) * 0.04
        return [CGPoint(x: mx, y: my), CGPoint(x: CGFloat(w) - mx, y: my),
                CGPoint(x: CGFloat(w) - mx, y: CGFloat(h) - my), CGPoint(x: mx, y: CGFloat(h) - my)]
    }

    /// Finds a bright sheet of paper on a darker surface. Returns corners TL, TR, BR, BL in pixel coordinates.
    static func detectPaper(_ p: RGBAImage) -> [CGPoint] {
        let step = max(1, Int((Double(p.width) / 220).rounded()))
        let gw = p.width / step, gh = p.height / step
        var g = [Int](repeating: 0, count: gw * gh)
        var hist = [Int](repeating: 0, count: 256)
        for y in 0..<gh {
            for x in 0..<gw {
                let j = ((y * step) * p.width + x * step) * 4
                let v = Int(0.299 * Double(p.pixels[j]) + 0.587 * Double(p.pixels[j + 1]) + 0.114 * Double(p.pixels[j + 2]))
                g[y * gw + x] = v
                hist[min(255, v)] += 1
            }
        }
        let N = gw * gh
        var sum = 0.0
        for i in 0..<256 { sum += Double(i * hist[i]) }
        var sB = 0.0, wB = 0.0, best = 0.0, thr = 128
        for t in 0..<256 {
            wB += Double(hist[t])
            if wB == 0 { continue }
            let wF = Double(N) - wB
            if wF == 0 { break }
            sB += Double(t * hist[t])
            let mB = sB / wB, mF = (sum - sB) / wF, v = wB * wF * (mB - mF) * (mB - mF)
            if v > best { best = v; thr = t }
        }
        var cnt = 0
        var tl = (0, 0, Int.max), tr = (0, 0, Int.min), br = (0, 0, Int.min), bl = (0, 0, Int.max)
        for y in 0..<gh {
            for x in 0..<gw where g[y * gw + x] > thr {
                cnt += 1
                let s = x + y, d = x - y
                if s < tl.2 { tl = (x, y, s) }
                if s > br.2 { br = (x, y, s) }
                if d > tr.2 { tr = (x, y, d) }
                if d < bl.2 { bl = (x, y, d) }
            }
        }
        let frac = Double(cnt) / Double(max(1, N))
        if frac < 0.1 || frac > 0.93 { return insetQuad(p.width, p.height) }
        return [tl, tr, br, bl].map {
            CGPoint(x: CGFloat($0.0 * step + step / 2), y: CGFloat($0.1 * step + step / 2))
        }
    }

    // MARK: Perspective warp

    private static func solve(_ Ain: [[Double]], _ bin: [Double]) -> [Double] {
        var A = Ain, b = bin
        let n = b.count
        for i in 0..<n {
            var m = i
            for r in (i + 1)..<n where abs(A[r][i]) > abs(A[m][i]) { m = r }
            A.swapAt(i, m); b.swapAt(i, m)
            for r in (i + 1)..<n {
                let f = A[r][i] / A[i][i]
                for c in i..<n { A[r][c] -= f * A[i][c] }
                b[r] -= f * b[i]
            }
        }
        var x = [Double](repeating: 0, count: n)
        for i in stride(from: n - 1, through: 0, by: -1) {
            var s = b[i]
            for c in (i + 1)..<n { s -= A[i][c] * x[c] }
            x[i] = s / A[i][i]
        }
        return x
    }

    static func homography(_ src: [CGPoint], _ dst: [CGPoint]) -> [Double] {
        var A: [[Double]] = [], b: [Double] = []
        for i in 0..<4 {
            let x = Double(src[i].x), y = Double(src[i].y), u = Double(dst[i].x), v = Double(dst[i].y)
            A.append([x, y, 1, 0, 0, 0, -u * x, -u * y]); b.append(u)
            A.append([0, 0, 0, x, y, 1, -v * x, -v * y]); b.append(v)
        }
        return solve(A, b) + [1]
    }

    /// Straightens the area inside `quad` of `photo` into a W x H image.
    static func warp(_ photo: RGBAImage, quad: [CGPoint], W: Int, H: Int) -> RGBAImage? {
        let rect = [CGPoint(x: 0, y: 0), CGPoint(x: W, y: 0), CGPoint(x: W, y: H), CGPoint(x: 0, y: H)]
        let h = homography(rect, quad)
        guard h.allSatisfy({ $0.isFinite }) else { return nil }
        let pw = photo.width, ph = photo.height, sd = photo.pixels
        var d = [UInt8](repeating: 255, count: W * H * 4)
        for y in 0..<H {
            for x in 0..<W {
                let X = Double(x) + 0.5, Y = Double(y) + 0.5
                let z = h[6] * X + h[7] * Y + 1
                let u = (h[0] * X + h[1] * Y + h[2]) / z - 0.5
                let v = (h[3] * X + h[4] * Y + h[5]) / z - 0.5
                let x0 = max(0, min(pw - 2, Int(floor(u)))), y0 = max(0, min(ph - 2, Int(floor(v))))
                let fx = min(1, max(0, u - Double(x0))), fy = min(1, max(0, v - Double(y0)))
                let j = (y * W + x) * 4
                for ch in 0..<3 {
                    let a = Double(sd[(y0 * pw + x0) * 4 + ch]), b = Double(sd[(y0 * pw + x0 + 1) * 4 + ch])
                    let c = Double(sd[((y0 + 1) * pw + x0) * 4 + ch]), e = Double(sd[((y0 + 1) * pw + x0 + 1) * 4 + ch])
                    d[j + ch] = UInt8(max(0, min(255, (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + e * fx) * fy)))
                }
            }
        }
        return RGBAImage(width: W, height: H, pixels: d)
    }

    // MARK: Overlays

    static func withArrow(_ base: RGBAImage, light: LightDir?) -> UIImage {
        let img = base.uiImage
        guard let L = light else { return img }
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        let w = CGFloat(base.width), h = CGFloat(base.height)
        return UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: fmt).image { r in
            img.draw(at: .zero)
            let ctx = r.cgContext, m = min(w, h), cx = w / 2, cy = h / 2
            let s = CGPoint(x: cx + L.dx * m * 0.44, y: cy + L.dy * m * 0.44)
            let e = CGPoint(x: cx + L.dx * m * 0.22, y: cy + L.dy * m * 0.22)
            let ang = atan2(e.y - s.y, e.x - s.x), hl = m * 0.04
            let path = UIBezierPath()
            path.move(to: s); path.addLine(to: e)
            path.move(to: e); path.addLine(to: CGPoint(x: e.x - hl * cos(ang - 0.5), y: e.y - hl * sin(ang - 0.5)))
            path.move(to: e); path.addLine(to: CGPoint(x: e.x - hl * cos(ang + 0.5), y: e.y - hl * sin(ang + 0.5)))
            path.lineCapStyle = .round
            path.lineWidth = m * 0.016; UIColor.white.withAlphaComponent(0.9).setStroke(); path.stroke()
            path.lineWidth = m * 0.008; UIColor.squintBlue.setStroke(); path.stroke()
            let sun = UIBezierPath(arcCenter: s, radius: m * 0.025, startAngle: 0, endAngle: .pi * 2, clockwise: true)
            UIColor(red: 1, green: 0.83, blue: 0.36, alpha: 1).setFill(); sun.fill()
            sun.lineWidth = m * 0.006; UIColor.squintBlue.setStroke(); sun.stroke()
            _ = ctx
        }
    }
}

extension UIColor {
    static let squintBlue = UIColor(red: 53 / 255, green: 80 / 255, blue: 168 / 255, alpha: 1)   // ultramarine: shade darker
    static let squintOrange = UIColor(red: 200 / 255, green: 84 / 255, blue: 36 / 255, alpha: 1)  // burnt orange: too dark
}
