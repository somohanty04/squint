import SwiftUI

@MainActor
final class AppModel: ObservableObject {
    enum RefView: String, CaseIterable { case map = "Shades", trace = "Outlines", photo = "Original" }
    enum FBView: String, CaseIterable { case feedback = "What to fix", yours = "Your shades", ref = "Photo's shades" }
    enum AIState {
        case idle, loading
        case done(ClaudeCoach.Reply)
        case failed(String)
    }

    @Published var tones = 5 { didSet { if tones != oldValue { analyzeRef() } } }
    @Published var squint: Double = 4 { didSet { if squint != oldValue { analyzeRef() } } }
    @Published var refView: RefView = .map { didSet { renderRef() } }
    @Published var fbView: FBView = .feedback { didSet { renderFeedback() } }

    @Published private(set) var refDisplay: UIImage?
    @Published private(set) var refIsExample = true
    @Published private(set) var refArea: [Float] = []
    @Published private(set) var light: LightDir?

    @Published private(set) var photoDisplay: UIImage?
    @Published private(set) var photoSize: CGSize = .zero
    @Published var quad: [CGPoint] = []
    @Published private(set) var drawIsExample = true
    @Published private(set) var warpProblem: String?

    @Published private(set) var comparison: Comparison?
    @Published private(set) var feedbackDisplay: UIImage?

    @Published private(set) var aiState: AIState = .idle
    @Published private(set) var hasAPIKey = KeyStore.load() != nil
    @Published var showSettings = false

    // Photo quality (R14)
    @Published private(set) var photoProblems: [String] = []
    @Published var showFeedbackAnyway = false

    // History (R15, R16, R24)
    @Published private(set) var records: [CheckRecord] = HistoryStore.load()
    @Published private(set) var lastSavedID: UUID?
    @Published var showHistory = false

    // Purchase (R22, R23), consent (R20), first-run guide (R25)
    @Published private(set) var unlocked = Prefs.unlocked
    @Published private(set) var checksUsed = Prefs.checksUsed
    @Published var showPaywall = false
    @Published var showConsent = false
    @Published private(set) var aiConsent = Prefs.aiConsent
    @Published var showGuide = !Prefs.guideSeen
    struct ScrollRequest: Equatable { var id = ""; var tick = 0 }
    @Published private(set) var scrollRequest = ScrollRequest()
    /// Which step tab is on screen (0 pick a photo, 1 draw & snap, 2 see what to fix). Only one step shows at a time.
    @Published var step = 0
    func scroll(to id: String) {
        step = id == "drawing" ? 1 : id == "feedback" ? 2 : 0
        scrollRequest = ScrollRequest(id: "top", tick: scrollRequest.tick + 1)
    }

    private var ref: RGBAImage?
    private var refGray: [Float] = []
    private var refLevels: [UInt8] = []
    private var photo: RGBAImage?
    private var warp: RGBAImage?
    private var warpGray: [Float] = []
    private var refTask: Task<Void, Never>?
    private var cmpTask: Task<Void, Never>?
    private var aiTask: Task<Void, Never>?
    private var pendingSave = false

    private var loadingExamples = false

    /// Builds the example images off the main thread so the app responds right away at launch.
    func loadExamplesIfNeeded() {
        guard ref == nil, !loadingExamples else { return }
        loadingExamples = true
        Task {
            let (r, p) = await Task.detached(priority: .userInitiated) { (Examples.reference(), Examples.drawingPhoto()) }.value
            setRef(r, example: true)
            setPhoto(p, example: true)
            loadingExamples = false
        }
    }

    // MARK: Step 1

    func useExampleRef() {
        Task {
            let img = await Task.detached(priority: .userInitiated) { Examples.reference() }.value
            setRef(img, example: true)
        }
    }

    func setRef(_ img: UIImage, example: Bool) {
        guard let r = RGBAImage(uiImage: img, maxSide: 640) else { return }
        ref = r
        refGray = r.gray()
        refIsExample = example
        analyzeRef(rewarp: true)
    }

    func analyzeRef(rewarp: Bool = false) {
        guard let r = ref else { return }
        let gray = refGray, n = tones, sq = Int(squint)
        refTask?.cancel()
        refTask = Task {
            let res = await Task.detached(priority: .userInitiated) {
                VP.analyze(gray: gray, w: r.width, h: r.height, n: n, squint: sq)
            }.value
            guard !Task.isCancelled else { return }
            refLevels = res.levels
            refArea = res.area
            light = res.light
            renderRef()
            if rewarp { runWarp() } else if warp != nil { runCompare() }
        }
    }

    private func renderRef() {
        guard let r = ref, refLevels.count == r.width * r.height else { return }
        switch refView {
        case .photo:
            refDisplay = r.uiImage
        case .map:
            refDisplay = VP.withArrow(VP.paintLevels(refLevels, r.width, r.height, tones, edges: true), light: light)
        case .trace:
            var copy = r
            VP.markEdges(&copy.pixels, refLevels, r.width, r.height)
            refDisplay = VP.withArrow(copy, light: light)
        }
    }

    // MARK: Step 2

    func useExamplePhoto() {
        Task {
            let img = await Task.detached(priority: .userInitiated) { Examples.drawingPhoto() }.value
            setPhoto(img, example: true)
        }
    }

    func setPhoto(_ img: UIImage, example: Bool) {
        guard let p = RGBAImage(uiImage: img, maxSide: 1000) else { return }
        photo = p
        photoDisplay = p.uiImage
        photoSize = CGSize(width: p.width, height: p.height)
        drawIsExample = example
        showFeedbackAnyway = false
        quad = VP.detectPaper(p)
        runWarp()
    }

    func moveCorner(_ i: Int, to pt: CGPoint) {
        guard quad.indices.contains(i) else { return }
        quad[i] = CGPoint(x: min(photoSize.width, max(0, pt.x)), y: min(photoSize.height, max(0, pt.y)))
    }

    func findPaperEdges() {
        guard let p = photo else { return }
        quad = VP.detectPaper(p)
        runWarp()
    }

    func resetCorners() {
        guard let p = photo else { return }
        quad = VP.insetQuad(p.width, p.height)
        runWarp()
    }

    func runWarp() {
        guard let r = ref, let p = photo, quad.count == 4, !refLevels.isEmpty else { return }
        let q = quad
        cmpTask?.cancel()
        cmpTask = Task {
            let out = await Task.detached(priority: .userInitiated) { VP.warp(p, quad: q, W: r.width, H: r.height) }.value
            guard !Task.isCancelled else { return }
            guard let w = out else {
                warpProblem = "The corners cross over each other. Drag them back into a box shape."
                return
            }
            warpProblem = nil
            warp = w
            warpGray = w.gray()
            runCompare()
        }
    }

    // MARK: Step 3

    func runCompare() {
        guard let r = ref, let w = warp, refLevels.count == r.width * r.height, warpGray.count == refLevels.count else { return }
        let lv = refLevels, area = refArea, g = warpGray, n = tones, sq = Int(squint)
        let p = photo, q = quad
        Task {
            let (c, problems) = await Task.detached(priority: .userInitiated) { () -> (Comparison, [String]) in
                let c = Coach.compare(refLevels: lv, refArea: area, warpGray: g, w: r.width, h: r.height, n: n, squint: sq)
                guard let p, q.count == 4 else { return (c, []) }
                let m = PhotoCheck.measure(photo: p, quad: q, warpGray: g, w: r.width, h: r.height)
                #if DEBUG
                NSLog("PhotoCheck fill=\(m.fill) paper=\(m.paper) evenness=\(m.evenness) sharpness=\(m.sharpness)")
                #endif
                return (c, PhotoCheck.problems(m))
            }.value
            guard n == tones, w.pixels.count == warp?.pixels.count else { return }
            comparison = c
            photoProblems = problems
            renderFeedback()
            if case .loading = aiState {} else { aiState = .idle }
            if pendingSave {
                pendingSave = false
                saveCheck(c, ref: r, warp: w)
            }
        }
    }

    private func renderFeedback() {
        guard let r = ref, let w = warp, let c = comparison, c.levels.count == r.width * r.height else { return }
        switch fbView {
        case .feedback: feedbackDisplay = Coach.feedbackImage(warp: w, cells: c.cells)
        case .yours: feedbackDisplay = VP.paintLevels(c.levels, r.width, r.height, tones, edges: true).uiImage
        case .ref: feedbackDisplay = VP.paintLevels(refLevels, r.width, r.height, tones, edges: true).uiImage
        }
    }

    // MARK: Checks, history and purchase

    var freeChecksLeft: Int { max(0, Prefs.freeChecks - checksUsed) }
    var needsPurchase: Bool { !unlocked && !drawIsExample && freeChecksLeft == 0 }

    /// The "Check my values" button. Checks on the built-in example are always free.
    func checkTapped() {
        if needsPurchase {
            showPaywall = true
            return
        }
        if !drawIsExample && !unlocked {
            checksUsed += 1
            Prefs.checksUsed = checksUsed
        }
        showFeedbackAnyway = false
        pendingSave = true
        runWarp()
        scroll(to: "feedback")
    }

    private func saveCheck(_ c: Comparison, ref: RGBAImage, warp: RGBAImage) {
        let rec = CheckRecord(id: UUID(), date: Date(), match: Double(c.stats.match), tooLight: Double(c.stats.tooLight),
                              tooDark: Double(c.stats.tooDark), tones: tones, working: c.working, focus: c.focus.title,
                              example: drawIsExample)
        let fb = Coach.feedbackImage(warp: warp, cells: c.cells)
        let refImg = ref.uiImage, warpImg = warp.uiImage, current = records
        Task {
            let next = await Task.detached(priority: .utility) {
                HistoryStore.add(rec, images: [
                    .reference: refImg.jpegData(compressionQuality: 0.8) ?? Data(),
                    .drawing: warpImg.jpegData(compressionQuality: 0.8) ?? Data(),
                    .feedback: fb.jpegData(compressionQuality: 0.8) ?? Data()
                ], to: current)
            }.value
            records = next
            lastSavedID = rec.id
        }
    }

    func deleteRecord(_ id: UUID) { records = HistoryStore.delete(id, from: records) }

    func deleteAllHistory() {
        HistoryStore.deleteAll()
        records = []
        lastSavedID = nil
    }

    /// Prototype stand-in for the App Store purchase: no money changes hands.
    func unlockPrototype() {
        unlocked = true
        Prefs.unlocked = true
        showPaywall = false
    }

    func resetPurchaseForTesting() {
        unlocked = false
        checksUsed = 0
        Prefs.unlocked = false
        Prefs.checksUsed = 0
    }

    func finishGuide(runExample: Bool) {
        Prefs.guideSeen = true
        showGuide = false
        if runExample {
            if !refIsExample { useExampleRef() }
            if !drawIsExample { useExamplePhoto() }
            checkTapped()
        }
    }

    func setConsent(_ on: Bool) {
        aiConsent = on
        Prefs.aiConsent = on
    }

    // MARK: Claude

    func refreshKeyState() { hasAPIKey = KeyStore.load() != nil }

    func askClaude() {
        guard aiConsent else {
            showConsent = true
            return
        }
        guard let key = KeyStore.load(), let r = ref, let w = warp, let c = comparison else { return }
        let jpegs = [r.uiImage.jpegData(compressionQuality: 0.85), w.uiImage.jpegData(compressionQuality: 0.85),
                     Coach.feedbackImage(warp: w, cells: c.cells).jpegData(compressionQuality: 0.85)].compactMap { $0 }
        let prompt = buildPrompt(c)
        aiState = .loading
        aiTask = Task {
            do {
                let reply = try await ClaudeCoach.request(apiKey: key, jpegs: jpegs, prompt: prompt)
                aiState = .done(reply)
            } catch is CancellationError {
                aiState = .idle
            } catch {
                aiState = .failed(error.localizedDescription)
            }
        }
    }

    func cancelClaude() {
        aiTask?.cancel()
        aiState = .idle
    }

    private func buildPrompt(_ c: Comparison) -> String {
        let T = Tones.list(tones), st = c.stats
        let per = st.perTone.enumerated().map { l, p in
            "- \(T[l].name) (\(T[l].grade)): \(Int((p.share * 100).rounded()))% of reference area; student average \(String(format: "%+.2f", p.mean)) tones (negative = drawn too light)"
        }.joined(separator: "\n")
        return """
        You are a patient drawing teacher giving feedback on a beginner's pencil value (shading) study.
        Image 1 is the reference photo. Image 2 is a photo of the student's drawing, straightened and cropped to the same framing. Image 3 is the app's feedback map: blue hatching = should be darker, orange boxes = should be lighter.

        The app measured, using \(tones) tones from light to dark (\(T.map(\.name).joined(separator: ", "))):
        - tones that match: \(Int((st.match * 100).rounded()))%
        - area drawn too light: \(Int((st.tooLight * 100).rounded()))%, too dark: \(Int((st.tooDark * 100).rounded()))%
        - darkest tone the student reached: \(T[st.darkest].name); reference reaches \(T[st.refDarkest].name)
        - light comes from: \(light?.word ?? "unclear")
        \(per)

        Write feedback a beginner can act on today. Say WHERE in the drawing (for example "the shadow side of the face" or "under the nose"), not grid positions. Name a pencil grade or technique in each fix. In "working", name one thing that genuinely works, in one sentence. No generic praise, and explain any art term you use. If the photo is too blurry or badly cropped to judge, say so in "working" and give notes on photographing instead.
        Give 2 or 3 notes, each title at most 8 words and each fix 1-2 sentences. The drill has 3-4 short steps.
        """
    }
}
