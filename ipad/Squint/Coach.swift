import UIKit

struct Tone {
    let name: String
    let grade: String
    var hint: String = ""
}

enum Tones {
    static func list(_ n: Int) -> [Tone] {
        switch n {
        case 3: return [Tone(name: "Light", grade: "2H", hint: "Bare paper or a 2H pencil"),
                        Tone(name: "Middle grey", grade: "HB", hint: "HB pencil"),
                        Tone(name: "Dark", grade: "4B", hint: "4B pencil")]
        case 4: return [Tone(name: "White", grade: "paper", hint: "Leave the paper bare"),
                        Tone(name: "Light grey", grade: "2H", hint: "2H pencil, light touch"),
                        Tone(name: "Middle grey", grade: "HB", hint: "HB pencil"),
                        Tone(name: "Dark", grade: "4B", hint: "4B pencil")]
        default: return [Tone(name: "White", grade: "paper", hint: "Leave the paper bare"),
                         Tone(name: "Light grey", grade: "2H", hint: "2H pencil, light touch"),
                         Tone(name: "Middle grey", grade: "HB", hint: "HB pencil"),
                         Tone(name: "Dark grey", grade: "2B", hint: "2B pencil"),
                         Tone(name: "Darkest", grade: "6B", hint: "6B pencil, in layers")]
        }
    }
}

struct Note: Identifiable {
    let id = UUID()
    let title: String
    let body: String
    var place: String? = nil
}

struct Drill {
    let name: String
    let minutes: Int
    let steps: [String]
}

struct Cell {
    let rect: CGRect
    let darker: Bool
}

struct Stats {
    let match: Float
    let tooLight: Float
    let tooDark: Float
    let perTone: [(share: Float, mean: Float)]
    let regions: [(light: Int, dark: Int)]
    let darkest: Int
    let refDarkest: Int
}

struct Comparison {
    let levels: [UInt8]
    let cells: [Cell]
    let stats: Stats
    /// One specific thing that works, always shown before any fix (PRD R11).
    let working: String
    /// Up to 3 fixes, most important first.
    let notes: [Note]
    /// Tonight's one thing to practise (PRD R12).
    let focus: Note
    let drill: Drill
}

enum Coach {
    static let drills: [String: Drill] = [
        "scale": Drill(name: "Five-step value scale", minutes: 10, steps: [
            "Draw a row of five boxes, each about 2 cm wide.",
            "Leave the first box bare paper. Fill the last box as dark as your 6B allows, in layers.",
            "Fill the middle three so each step looks evenly darker than the one before.",
            "Squint. If two boxes look the same, adjust one of them."]),
        "lights": Drill(name: "Shade around a highlight", minutes: 10, steps: [
            "Draw a circle and mark a small highlight shape near the top left.",
            "Shade the whole circle with light HB strokes, going around the highlight, not over it.",
            "Add a second layer on the side away from the light.",
            "Use a kneaded eraser to clean the highlight back to bare paper."]),
        "sphere": Drill(name: "Three-shade face", minutes: 15, steps: [
            "Draw an egg shape for the head and an arrow showing light from the upper left.",
            "Block in only three shades: bare paper for the lit side, one middle grey, and one dark for the shadow side.",
            "Add the shadows that the nose, brow and chin throw on the side away from the light.",
            "Check it with Squint again and see if your score goes up."
        ])
    ]

    static let regionNames = ["top left", "top", "top right", "left side", "middle", "right side",
                              "bottom left", "bottom", "bottom right"]

    static func compare(refLevels: [UInt8], refArea: [Float], warpGray: [Float],
                        w: Int, h: Int, n: Int, squint: Int) -> Comparison {
        let r = max(2, Int((Float(max(squint, 2)) * Float(max(w, h)) / 360).rounded()))
        let b = VP.blur(warpGray, w, h, r)
        let paper = VP.percentile(b, 0.97), p1 = VP.percentile(b, 0.01)
        let lv = VP.quantize(b, lo: min(p1, paper * 0.3), hi: paper, n: n)
        let N = w * h
        var dd = [Int8](repeating: 0, count: N)
        var same = 0, light = 0, dark = 0
        var pc = [Int](repeating: 0, count: n), ps = [Int](repeating: 0, count: n)
        var regL = [Int](repeating: 0, count: 9), regD = [Int](repeating: 0, count: 9)
        var drawCount = [Float](repeating: 0, count: n)
        for y in 0..<h {
            for x in 0..<w {
                let i = y * w + x
                let dv = Int(lv[i]) - Int(refLevels[i])
                dd[i] = Int8(dv)
                drawCount[Int(lv[i])] += 1
                if dv == 0 { same += 1 } else if dv < 0 { light += 1 } else { dark += 1 }
                pc[Int(refLevels[i])] += 1
                ps[Int(refLevels[i])] += dv
                let ri = min(2, 3 * y / h) * 3 + min(2, 3 * x / w)
                if dv < 0 { regL[ri] += 1 } else if dv > 0 { regD[ri] += 1 }
            }
        }
        func darkestOf(_ cnt: [Float]) -> Int {
            for l in stride(from: n - 1, through: 0, by: -1) where cnt[l] / Float(N) >= 0.005 { return l }
            return 0
        }
        let cs = max(8, Int((Double(w) / 20).rounded()))
        var cells: [Cell] = []
        for cy in stride(from: 0, to: h, by: cs) {
            for cx in stride(from: 0, to: w, by: cs) {
                var s = 0, c = 0
                for y in cy..<min(h, cy + cs) { for x in cx..<min(w, cx + cs) { s += Int(dd[y * w + x]); c += 1 } }
                let m = Double(s) / Double(c)
                let rect = CGRect(x: cx, y: cy, width: min(cs, w - cx), height: min(cs, h - cy))
                if m <= -0.6 { cells.append(Cell(rect: rect, darker: true)) } else if m >= 0.6 { cells.append(Cell(rect: rect, darker: false)) }
            }
        }
        let stats = Stats(match: Float(same) / Float(N), tooLight: Float(light) / Float(N), tooDark: Float(dark) / Float(N),
                          perTone: (0..<n).map { (share: Float(pc[$0]) / Float(N), mean: pc[$0] > 0 ? Float(ps[$0]) / Float(pc[$0]) : 0) },
                          regions: (0..<9).map { (light: regL[$0], dark: regD[$0]) },
                          darkest: darkestOf(drawCount), refDarkest: darkestOf(refArea.map { $0 * Float(N) }))
        let (notes, drillKey) = measuredNotes(stats, n: n)
        let focus = notes.first ?? Note(title: "Refine the edges between shades",
                                        body: "Your shades already match. Tonight, look at where one shade meets the next: is the edge sharp or soft in the photo?")
        return Comparison(levels: lv, cells: cells, stats: stats, working: workingNote(stats, n: n),
                          notes: notes, focus: focus, drill: drills[drillKey]!)
    }

    /// Finds one specific, true thing that is working (never generic praise).
    static func workingNote(_ st: Stats, n: Int) -> String {
        let T = Tones.list(n)
        let pct = Int((st.match * 100).rounded())
        if st.match >= 0.7 {
            return "About \(pct)% of your drawing sits in the same shade as the photo, so your big light and shadow shapes are working."
        }
        var best = -1
        var bestErr: Float = 9
        for (l, p) in st.perTone.enumerated() where p.share > 0.05 && abs(p.mean) < bestErr {
            bestErr = abs(p.mean)
            best = l
        }
        if best >= 0 && bestErr < 0.35 {
            return "Your \(T[best].name.lowercased()) areas closely match the photo. Keep handling them the same way."
        }
        if st.darkest >= st.refDarkest && st.refDarkest > 0 {
            return "You reached the photo's darkest shade (\(T[st.refDarkest].name.lowercased())), which many beginners hold back on."
        }
        if st.tooDark < 0.05 {
            return "You kept your lights clean: almost nothing in the drawing is darker than it should be."
        }
        return "\(pct)% of the drawing already matches the photo's shades, a solid base to build on."
    }

    static func measuredNotes(_ st: Stats, n: Int) -> ([Note], String) {
        let T = Tones.list(n)
        var notes: [Note] = []
        var drill = "sphere"
        if st.darkest < st.refDarkest {
            notes.append(Note(title: "Push your darkest darks",
                              body: "Your darkest marks only reach \(T[st.darkest].name). The photo goes down to \(T[st.refDarkest].name). Switch to a \(T[st.refDarkest].grade) pencil and build it up in two or three layers instead of pressing hard once."))
            drill = "scale"
        }
        var lightShadows: [String] = []
        for (l, p) in st.perTone.enumerated() where l >= n / 2 && p.share > 0.02 && p.mean <= -0.5 {
            lightShadows.append("\(T[l].name) areas came out as \(T[max(0, Int((Float(l) + p.mean).rounded()))].name)")
        }
        if !lightShadows.isEmpty {
            notes.append(Note(title: "Your shadows are too light",
                              body: lightShadows.joined(separator: "; ") + ". Squint at the photo and match how dark those shapes look, not how dark feels safe."))
        }
        var burned: [String] = []
        for (l, p) in st.perTone.enumerated() where l <= 1 && p.share > 0.02 && p.mean >= 0.5 { burned.append(T[l].name) }
        if !burned.isEmpty {
            notes.append(Note(title: "Protect your lights",
                              body: "Areas that should be \(burned.joined(separator: " and ")) have graphite on them. Leave them as bare paper, or lift tone back out with a kneaded eraser."))
            if drill == "sphere" { drill = "lights" }
        }
        var bi = 0, bv = -1
        for (i, r) in st.regions.enumerated() where r.light + r.dark > bv { bv = r.light + r.dark; bi = i }
        if bv > 0 && notes.count < 3 {
            let way = st.regions[bi].light >= st.regions[bi].dark ? "too light" : "too dark"
            notes.append(Note(title: "Look again at the \(regionNames[bi])",
                              body: "That part of the drawing has the biggest difference from the photo. Most of it is \(way)."))
        }
        return (Array(notes.prefix(3)), drill)
    }

    static func feedbackImage(warp: RGBAImage, cells: [Cell]) -> UIImage {
        let base = warp.uiImage
        let W = CGFloat(warp.width), H = CGFloat(warp.height)
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        return UIGraphicsImageRenderer(size: CGSize(width: W, height: H), format: fmt).image { r in
            let ctx = r.cgContext
            base.draw(at: .zero)
            ctx.setLineWidth(max(1.2, W / 400))
            for c in cells {
                ctx.saveGState()
                ctx.clip(to: c.rect)
                if c.darker {
                    ctx.setFillColor(UIColor.squintBlue.withAlphaComponent(0.14).cgColor)
                    ctx.fill(c.rect)
                    ctx.setStrokeColor(UIColor.squintBlue.withAlphaComponent(0.85).cgColor)
                    let sp = max(5, W / 90)
                    var t = -c.rect.height
                    while t < c.rect.width {
                        ctx.move(to: CGPoint(x: c.rect.minX + t, y: c.rect.maxY))
                        ctx.addLine(to: CGPoint(x: c.rect.minX + t + c.rect.height, y: c.rect.minY))
                        t += sp
                    }
                    ctx.strokePath()
                } else {
                    ctx.setFillColor(UIColor.squintOrange.withAlphaComponent(0.22).cgColor)
                    ctx.fill(c.rect)
                }
                ctx.restoreGState()
            }
            ctx.setStrokeColor(UIColor.squintOrange.cgColor)
            ctx.setLineWidth(max(1.5, W / 300))
            for c in cells where !c.darker { ctx.stroke(c.rect.insetBy(dx: 0.5, dy: 0.5)) }
        }
    }
}
