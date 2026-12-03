import UIKit

// MARK: Photo quality (PRD R14, C8)

/// Checks a drawing photo before any feedback is shown, so bad photos don't produce wrong advice.
enum PhotoCheck {
    struct Measures {
        let fill: Double        // share of the photo the paper covers
        let paper: Float        // brightness of bare paper, 0...1
        let evenness: Float     // darkest / brightest paper region, 1 = perfectly even
        let sharpness: Float    // strong-edge contrast relative to the drawing's tone range
    }

    static func measure(photo: RGBAImage, quad: [CGPoint], warpGray g: [Float], w: Int, h: Int) -> Measures {
        // Paper area as a share of the photo (shoelace formula).
        var a = 0.0
        for i in 0..<quad.count {
            let p = quad[i], q = quad[(i + 1) % quad.count]
            a += Double(p.x * q.y - q.x * p.y)
        }
        let fill = abs(a) / 2 / Double(photo.width * photo.height)

        let paper = VP.percentile(g, 0.97)

        // Paper brightness in each of 3x3 regions: a shadow across the page shows up as one dim region.
        var regionPaper: [Float] = []
        for ry in 0..<3 {
            for rx in 0..<3 {
                var vals: [Float] = []
                vals.reserveCapacity(w * h / 9)
                for y in (ry * h / 3)..<((ry + 1) * h / 3) {
                    for x in (rx * w / 3)..<((rx + 1) * w / 3) { vals.append(g[y * w + x]) }
                }
                regionPaper.append(VP.percentile(vals, 0.9))
            }
        }
        let evenness = (regionPaper.min() ?? 1) / max(0.001, regionPaper.max() ?? 1)

        // Sharpness: how steep the strongest edges are, relative to the drawing's tone range.
        var grads: [Float] = []
        grads.reserveCapacity(w * h / 4)
        for y in stride(from: 0, to: h - 1, by: 2) {
            for x in stride(from: 0, to: w - 1, by: 2) {
                let i = y * w + x
                grads.append(abs(g[i + 1] - g[i]) + abs(g[i + w] - g[i]))
            }
        }
        let range = max(0.05, paper - VP.percentile(g, 0.01))
        let sharpness = VP.percentile(grads, 0.99) / range
        return Measures(fill: fill, paper: paper, evenness: evenness, sharpness: sharpness)
    }

    /// Plain-language problems, each with what to do about it. Empty = the photo is fine.
    static func problems(_ m: Measures) -> [String] {
        var out: [String] = []
        if m.fill < 0.12 {
            out.append("The drawing fills only a small part of the photo. Move closer so the paper fills most of the frame, or drag the corners onto the paper.")
        }
        if m.paper < 0.42 {
            out.append("The photo is too dark to judge your tones. Move near a window or lamp and try again.")
        }
        if m.evenness < 0.72 {
            out.append("Part of the page is in shadow, so it would look darker than you drew it. Shoot in even light, with no shadow from your iPad or hand.")
        }
        if m.sharpness < 0.12 {
            out.append("The photo looks blurry. Hold the iPad still and tap to focus on the paper.")
        }
        return out
    }
}

// MARK: History (PRD R15, R16, R24)

struct CheckRecord: Codable, Identifiable, Hashable {
    let id: UUID
    let date: Date
    let match: Double
    let tooLight: Double
    let tooDark: Double
    let tones: Int
    let working: String
    let focus: String
    let example: Bool
}

/// Saves each check on this iPad only: three JPEGs plus one index file. Nothing is uploaded.
enum HistoryStore {
    enum Kind: String { case reference, drawing, feedback }

    private static var dir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("Checks", isDirectory: true)
    }
    private static var index: URL { dir.appendingPathComponent("index.json") }

    static func load() -> [CheckRecord] {
        guard let d = try? Data(contentsOf: index) else { return [] }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return (try? dec.decode([CheckRecord].self, from: d)) ?? []
    }

    private static func write(_ records: [CheckRecord]) {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? enc.encode(records).write(to: index, options: .atomic)
    }

    static func add(_ r: CheckRecord, images: [Kind: Data], to records: [CheckRecord]) -> [CheckRecord] {
        let folder = dir.appendingPathComponent(r.id.uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (k, d) in images { try? d.write(to: folder.appendingPathComponent(k.rawValue + ".jpg"), options: .atomic) }
        let next = records + [r]
        write(next)
        return next
    }

    static func image(_ id: UUID, _ kind: Kind) -> UIImage? {
        UIImage(contentsOfFile: dir.appendingPathComponent(id.uuidString).appendingPathComponent(kind.rawValue + ".jpg").path)
    }

    static func delete(_ id: UUID, from records: [CheckRecord]) -> [CheckRecord] {
        try? FileManager.default.removeItem(at: dir.appendingPathComponent(id.uuidString))
        let next = records.filter { $0.id != id }
        write(next)
        return next
    }

    static func deleteAll() {
        try? FileManager.default.removeItem(at: dir)
    }
}

// MARK: Settings kept on the device

enum Prefs {
    /// Free checks on the user's own drawings before the one-time purchase (PRD R22; number to test).
    static let freeChecks = 5
    static let price = "$9.99"

    private static let d = UserDefaults.standard
    static var guideSeen: Bool { get { d.bool(forKey: "guideSeen") } set { d.set(newValue, forKey: "guideSeen") } }
    static var aiConsent: Bool { get { d.bool(forKey: "aiConsent") } set { d.set(newValue, forKey: "aiConsent") } }
    static var checksUsed: Int { get { d.integer(forKey: "checksUsed") } set { d.set(newValue, forKey: "checksUsed") } }
    static var unlocked: Bool { get { d.bool(forKey: "unlocked") } set { d.set(newValue, forKey: "unlocked") } }
}
