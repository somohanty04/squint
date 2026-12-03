import SwiftUI
import PhotosUI

let squintBlue = Color(uiColor: .squintBlue)
let squintOrange = Color(uiColor: .squintOrange)

@main
struct SquintApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

struct ContentView: View {
    @StateObject private var model = AppModel()

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 36) {
                        Text("A value coach for pencil drawing. See where the lights and shadows go, then check a photo of your drawing against the reference.")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                        ReferenceSection()
                        Divider()
                        DrawingSection().id("drawing")
                        Divider()
                        FeedbackSection().id("feedback")
                    }
                    .padding(.horizontal, 28)
                    .padding(.vertical, 20)
                    .frame(maxWidth: 1200)
                    .frame(maxWidth: .infinity)
                }
                .onChange(of: model.scrollRequest) { _, r in
                    withAnimation { proxy.scrollTo(r.id, anchor: .top) }
                }
            }
            .navigationTitle("Squint")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { model.showHistory = true } label: { Label("History", systemImage: "clock.arrow.circlepath") }
                    Button { model.showSettings = true } label: { Label("Settings", systemImage: "gearshape") }
                }
            }
            .sheet(isPresented: $model.showSettings) { SettingsView().environmentObject(model) }
            .sheet(isPresented: $model.showHistory) { HistoryView().environmentObject(model) }
            .sheet(isPresented: $model.showPaywall) { PaywallView().environmentObject(model) }
            .sheet(isPresented: $model.showConsent) { ConsentView().environmentObject(model) }
            .sheet(isPresented: $model.showGuide) { GuideView().environmentObject(model).interactiveDismissDisabled() }
        }
        .tint(squintBlue)
        .environmentObject(model)
        .task { model.loadExamplesIfNeeded() }
    }
}

// MARK: Layout helpers

struct StepLayout<L: View, R: View>: View {
    @Environment(\.horizontalSizeClass) private var hs
    let left: L
    let right: R
    init(@ViewBuilder left: () -> L, @ViewBuilder right: () -> R) {
        self.left = left()
        self.right = right()
    }
    var body: some View {
        if hs == .regular {
            HStack(alignment: .top, spacing: 28) {
                left.frame(maxWidth: .infinity)
                right.frame(width: 360)
            }
        } else {
            VStack(alignment: .leading, spacing: 20) { left; right }
        }
    }
}

struct StepHeader: View {
    let number: Int
    let title: String
    let detail: String
    var example = false
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("STEP \(number)").font(.caption.monospaced()).foregroundStyle(squintBlue)
                Text(title).font(.title2.weight(.semibold))
                if example {
                    Text("EXAMPLE").font(.caption2.monospaced())
                        .padding(.horizontal, 8).padding(.vertical, 2)
                        .background(squintBlue.opacity(0.12), in: Capsule())
                        .foregroundStyle(squintBlue)
                }
            }
            Text(detail).foregroundStyle(.secondary)
        }
    }
}

struct FieldLabel: View {
    let text: String
    var body: some View {
        Text(text.uppercased()).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
    }
}

struct Framed: ViewModifier {
    func body(content: Content) -> some View {
        content
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color(.separator)))
    }
}

/// Photos library picker plus (when the device has one) the camera.
struct ImageSourceButtons: View {
    let photosTitle: String
    let onImage: (UIImage) -> Void
    @State private var item: PhotosPickerItem?
    @State private var showCamera = false

    var body: some View {
        HStack {
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button { showCamera = true } label: { Label("Camera", systemImage: "camera") }
                    .buttonStyle(.borderedProminent)
            }
            PhotosPicker(selection: $item, matching: .images) { Label(photosTitle, systemImage: "photo") }
                .buttonStyle(.borderedProminent)
        }
        .onChange(of: item) { _, newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                    onImage(img)
                }
                item = nil
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { img in onImage(img) }.ignoresSafeArea()
        }
    }
}

struct CameraPicker: UIViewControllerRepresentable {
    let onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let p = UIImagePickerController()
        p.sourceType = .camera
        p.delegate = context.coordinator
        return p
    }
    func updateUIViewController(_ vc: UIImagePickerController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ p: CameraPicker) { parent = p }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage { parent.onImage(img) }
            parent.dismiss()
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
    }
}

// MARK: Step 1

struct ReferenceSection: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            StepHeader(number: 1, title: "Reference and value map",
                       detail: "Pick a photo to draw from. The value map groups it into a few tones so you can see the big shapes of light and shadow, the way artists squint at a subject.",
                       example: model.refIsExample)
            StepLayout {
                Group {
                    if let img = model.refDisplay {
                        Image(uiImage: img).resizable().interpolation(.medium).scaledToFit().modifier(Framed())
                            .accessibilityLabel("Reference shown as \(model.refView.rawValue.lowercased())")
                    } else {
                        ProgressView().frame(maxWidth: .infinity, minHeight: 300)
                    }
                }
            } right: {
                VStack(alignment: .leading, spacing: 18) {
                    ImageSourceButtons(photosTitle: "Choose photo") { model.setRef($0, example: false) }
                    Button("Use example") { model.useExampleRef() }.buttonStyle(.bordered)
                    VStack(alignment: .leading, spacing: 8) {
                        FieldLabel(text: "Show")
                        Picker("Show", selection: $model.refView) {
                            ForEach(AppModel.RefView.allCases, id: \.self) { Text($0.rawValue) }
                        }.pickerStyle(.segmented)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        FieldLabel(text: "Tones")
                        Picker("Tones", selection: $model.tones) {
                            ForEach([3, 4, 5], id: \.self) { Text("\($0)") }
                        }.pickerStyle(.segmented)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        FieldLabel(text: "Squint")
                        Slider(value: $model.squint, in: 0...10, step: 1)
                        Text("More squint hides detail so only the big tone shapes stay.").font(.footnote).foregroundStyle(.secondary)
                    }
                    LightCallout()
                    ToneLegend()
                }
            }
        }
    }
}

struct LightCallout: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        Group {
            if let l = model.light {
                Text("**Light comes from \(l.word).** Shadows fall on the opposite side. The yellow dot and arrow show the direction.")
            } else {
                Text("**Light direction is unclear.** Try a photo with one strong light, like a lamp or a window.")
            }
        }
        .font(.subheadline)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(squintBlue.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
    }
}

struct ToneLegend: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        let tones = Tones.list(model.tones)
        VStack(spacing: 0) {
            ForEach(Array(tones.enumerated()), id: \.offset) { i, t in
                HStack(spacing: 12) {
                    let g = Double(VP.toneGrey(i, model.tones)) / 255
                    RoundedRectangle(cornerRadius: 4).fill(Color(white: g))
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(Color(.separator)))
                        .frame(width: 28, height: 20)
                    Text(t.name)
                    Spacer()
                    Text(t.grade).font(.caption.monospaced()).foregroundStyle(.secondary)
                    Text(i < model.refArea.count ? "\(Int((model.refArea[i] * 100).rounded()))%" : "–")
                        .font(.caption.monospaced()).monospacedDigit().frame(width: 40, alignment: .trailing)
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                if i < tones.count - 1 { Divider() }
            }
        }
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
    }
}

// MARK: Step 2

struct DrawingSection: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            StepHeader(number: 2, title: "Photo of your drawing",
                       detail: "Draw on paper, then take a photo. Drag the four blue corners so they frame the same area as the reference. The app straightens the photo before comparing.",
                       example: model.drawIsExample)
            StepLayout {
                CornerEditor()
            } right: {
                VStack(alignment: .leading, spacing: 16) {
                    ImageSourceButtons(photosTitle: "Choose photo") { model.setPhoto($0, example: false) }
                    Button("Use example") { model.useExamplePhoto() }.buttonStyle(.bordered)
                    HStack {
                        Button("Find paper edges") { model.findPaperEdges() }.buttonStyle(.bordered)
                        Button("Reset corners") { model.resetCorners() }.buttonStyle(.bordered)
                    }
                    if let p = model.warpProblem { Text(p).font(.footnote).foregroundStyle(squintOrange) }
                    Text("Shoot from straight above in even light, with no shadow from your iPad across the page. Frame the drawing the same way as the reference.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button { model.checkTapped() } label: { Label("Check my values", systemImage: "checkmark.circle") }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                    Text(checkNote).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}

extension DrawingSection {
    var checkNote: String {
        if model.drawIsExample { return "Checks on the example are always free." }
        if model.unlocked { return "Unlocked. Every check is saved to History on this iPad." }
        let n = model.freeChecksLeft
        return n == 0 ? "Free checks used. Unlock once for \(Prefs.price), no subscription."
                      : "\(n) free check\(n == 1 ? "" : "s") left, then one \(Prefs.price) purchase. No subscription."
    }
}

struct CornerEditor: View {
    @EnvironmentObject var model: AppModel
    private let names = ["Top left", "Top right", "Bottom right", "Bottom left"]

    var body: some View {
        if let img = model.photoDisplay, model.photoSize.width > 0 {
            Image(uiImage: img).resizable().aspectRatio(contentMode: .fit)
                .overlay {
                    GeometryReader { geo in
                        let s = geo.size.width / model.photoSize.width
                        let pts = model.quad.map { CGPoint(x: $0.x * s, y: $0.y * s) }
                        ZStack {
                            Canvas { ctx, size in
                                guard pts.count == 4 else { return }
                                let quad = Path { p in p.addLines(pts); p.closeSubpath() }
                                var veil = Path(CGRect(origin: .zero, size: size))
                                veil.addPath(quad)
                                ctx.fill(veil, with: .color(.black.opacity(0.5)), style: FillStyle(eoFill: true))
                                func lerp(_ a: CGPoint, _ b: CGPoint, _ t: CGFloat) -> CGPoint {
                                    CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)
                                }
                                var grid = Path()
                                for t in [1.0 / 3, 2.0 / 3] {
                                    grid.move(to: lerp(pts[0], pts[1], t)); grid.addLine(to: lerp(pts[3], pts[2], t))
                                    grid.move(to: lerp(pts[0], pts[3], t)); grid.addLine(to: lerp(pts[1], pts[2], t))
                                }
                                ctx.stroke(grid, with: .color(squintBlue.opacity(0.6)), lineWidth: 1)
                                ctx.stroke(quad, with: .color(squintBlue), lineWidth: 3)
                            }
                            ForEach(0..<pts.count, id: \.self) { i in
                                Circle().fill(.white)
                                    .overlay(Circle().stroke(squintBlue, lineWidth: 3))
                                    .frame(width: 28, height: 28)
                                    .frame(width: 60, height: 60)
                                    .contentShape(Circle())
                                    .position(pts[i])
                                    .gesture(
                                        DragGesture(minimumDistance: 0, coordinateSpace: .named("editor"))
                                            .onChanged { v in model.moveCorner(i, to: CGPoint(x: v.location.x / s, y: v.location.y / s)) }
                                            .onEnded { _ in model.runWarp() }
                                    )
                                    .accessibilityLabel("\(names[i]) corner")
                            }
                        }
                        .coordinateSpace(.named("editor"))
                    }
                }
                .modifier(Framed())
        } else {
            ProgressView().frame(maxWidth: .infinity, minHeight: 300)
        }
    }
}

// MARK: Step 3

struct FeedbackSection: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            StepHeader(number: 3, title: "Feedback",
                       detail: "Blue hatching marks areas to make darker. Orange marks areas to keep lighter.")
            StepLayout {
                VStack(alignment: .leading, spacing: 12) {
                    if let img = model.feedbackDisplay {
                        Image(uiImage: img).resizable().interpolation(.medium).scaledToFit().modifier(Framed())
                            .accessibilityLabel(feedbackA11y)
                    } else {
                        ProgressView().frame(maxWidth: .infinity, minHeight: 300)
                    }
                    Picker("View", selection: $model.fbView) {
                        ForEach(AppModel.FBView.allCases, id: \.self) { Text($0.rawValue) }
                    }.pickerStyle(.segmented)
                    HStack(spacing: 18) {
                        Label { Text("Go darker") } icon: {
                            RoundedRectangle(cornerRadius: 3).fill(squintBlue.opacity(0.3)).overlay(RoundedRectangle(cornerRadius: 3).stroke(squintBlue)).frame(width: 14, height: 14)
                        }
                        Label { Text("Keep lighter") } icon: {
                            RoundedRectangle(cornerRadius: 3).fill(squintOrange.opacity(0.2)).overlay(RoundedRectangle(cornerRadius: 3).stroke(squintOrange, lineWidth: 2)).frame(width: 14, height: 14)
                        }
                    }.font(.footnote).foregroundStyle(.secondary)
                }
            } right: {
                VStack(alignment: .leading, spacing: 18) {
                    if !model.photoProblems.isEmpty && !model.showFeedbackAnyway {
                        PhotoWarning()
                    } else if let c = model.comparison {
                        if !model.photoProblems.isEmpty {
                            Label("This photo may give less accurate feedback.", systemImage: "exclamationmark.triangle")
                                .font(.footnote).foregroundStyle(squintOrange)
                        }
                        WorkingCard(text: c.working)
                        FocusCard(note: c.focus)
                        StatsGrid(c: c, tones: Tones.list(model.tones))
                        if c.notes.count > 1 {
                            VStack(alignment: .leading, spacing: 8) {
                                FieldLabel(text: "Also worth a look")
                                ForEach(c.notes.dropFirst()) { NoteCard(title: $0.title, place: $0.place, bodyText: $0.body) }
                            }
                        }
                        DrillCard(heading: "Today's drill", drill: c.drill)
                        SavedLine()
                        Divider()
                        ClaudePanel()
                    }
                }
            }
        }
    }
}

extension FeedbackSection {
    var feedbackA11y: String {
        guard let c = model.comparison else { return "Feedback map" }
        let st = c.stats
        return "Feedback map. \(Int((st.match * 100).rounded())) percent of values match. \(Int((st.tooLight * 100).rounded())) percent should be darker, shown with blue hatching. \(Int((st.tooDark * 100).rounded())) percent should be lighter, shown with orange outlined boxes."
    }
}

struct PhotoWarning: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Retake the photo for accurate feedback", systemImage: "camera.badge.ellipsis")
                .font(.headline)
            ForEach(model.photoProblems, id: \.self) { p in
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(squintOrange)
                    Text(p).fixedSize(horizontal: false, vertical: true)
                }.font(.subheadline)
            }
            HStack {
                Button("Retake in step 2") { model.scroll(to: "drawing") }.buttonStyle(.borderedProminent)
                Button("Show feedback anyway") { model.showFeedbackAnyway = true }.buttonStyle(.bordered)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(squintOrange.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(squintOrange.opacity(0.6)))
    }
}

struct WorkingCard: View {
    let text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("What's working", systemImage: "hand.thumbsup").font(.subheadline.weight(.semibold)).foregroundStyle(.green)
            Text(text).font(.subheadline).fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.green.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
        .overlay(alignment: .leading) { Rectangle().fill(.green).frame(width: 3) }
        .accessibilityElement(children: .combine)
    }
}

struct FocusCard: View {
    let note: Note
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("TONIGHT'S ONE THING").font(.caption.weight(.bold)).foregroundStyle(squintBlue)
            Text(note.title).font(.title3.weight(.semibold))
            Text(note.body).font(.subheadline).fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(squintBlue.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(squintBlue, lineWidth: 2))
        .accessibilityElement(children: .combine)
    }
}

struct SavedLine: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        if model.lastSavedID != nil {
            HStack {
                Label("Saved to History on this iPad", systemImage: "checkmark.circle").font(.footnote).foregroundStyle(.secondary)
                Spacer()
                Button("See progress") { model.showHistory = true }.font(.footnote)
            }
        }
    }
}

struct StatsGrid: View {
    let c: Comparison
    let tones: [Tone]
    var body: some View {
        let st = c.stats
        let darkest = st.darkest < tones.count ? tones[st.darkest].name : "–"
        let refDarkest = st.refDarkest < tones.count ? tones[st.refDarkest].name : "–"
        let items: [(String, String)] = [
            ("\(Int((st.match * 100).rounded()))%", "Values that match"),
            ("\(Int((st.tooLight * 100).rounded()))%", "Area too light"),
            ("\(Int((st.tooDark * 100).rounded()))%", "Area too dark"),
            (darkest, "Darkest tone you reached (reference: \(refDarkest))")
        ]
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 1), GridItem(.flexible(), spacing: 1)], spacing: 1) {
            ForEach(items, id: \.1) { v, k in
                VStack(alignment: .leading, spacing: 2) {
                    Text(v).font(.title2.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                    Text(k).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .frame(maxWidth: .infinity, minHeight: 74, alignment: .topLeading)
                .background(Color(.systemBackground))
            }
        }
        .background(Color(.separator))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color(.separator)))
    }
}

struct NoteCard: View {
    let title: String
    let place: String?
    let bodyText: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.subheadline.weight(.semibold))
            if let place, !place.isEmpty { Text(place).font(.caption.monospaced()).foregroundStyle(.secondary) }
            Text(bodyText).font(.subheadline).fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
    }
}

struct DrillCard: View {
    let heading: String
    let drill: Drill
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(heading): \(drill.name)").font(.subheadline.weight(.semibold))
            Text("\(drill.minutes) minutes").font(.caption.monospaced()).foregroundStyle(squintBlue)
            ForEach(Array(drill.steps.enumerated()), id: \.offset) { i, s in
                HStack(alignment: .top, spacing: 6) {
                    Text("\(i + 1).").monospacedDigit()
                    Text(s).fixedSize(horizontal: false, vertical: true)
                }.font(.subheadline)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(squintBlue, style: StrokeStyle(lineWidth: 1, dash: [5, 4])))
    }
}

struct ClaudePanel: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Coach notes from Claude").font(.title3.weight(.semibold))
            if !model.hasAPIKey {
                Text("Claude looks at both photos and the measurements and writes notes in plain words. Add your Anthropic API key in Settings to turn this on.")
                    .font(.subheadline).foregroundStyle(.secondary)
                Button("Open Settings") { model.showSettings = true }.buttonStyle(.bordered)
            } else {
                switch model.aiState {
                case .idle:
                    Text("Optional. Claude looks at both photos and the measurements and writes notes in plain words. You'll be asked before anything is sent.")
                        .font(.subheadline).foregroundStyle(.secondary)
                    Button { model.askClaude() } label: { Label("Ask Claude for coach notes", systemImage: "sparkles") }
                        .buttonStyle(.borderedProminent)
                case .loading:
                    HStack(spacing: 12) {
                        ProgressView()
                        Text("Claude is looking at your drawing…").font(.subheadline)
                        Spacer()
                        Button("Stop") { model.cancelClaude() }.buttonStyle(.bordered)
                    }
                case .failed(let msg):
                    Text(msg).font(.subheadline).foregroundStyle(squintOrange)
                    Button("Try again") { model.askClaude() }.buttonStyle(.bordered)
                case .done(let r):
                    Text(r.working).font(.subheadline)
                        .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                        .overlay(alignment: .leading) { Rectangle().fill(.green).frame(width: 3) }
                    ForEach(Array(r.notes.enumerated()), id: \.offset) { _, n in
                        NoteCard(title: n.title, place: n.where, bodyText: n.fix)
                    }
                    DrillCard(heading: "Claude's drill", drill: Drill(name: r.drill.name, minutes: r.drill.minutes, steps: r.drill.steps))
                    Button("Ask again") { model.askClaude() }.buttonStyle(.bordered)
                }
            }
            Text("Your photos stay on this iPad. They are only sent to Claude when you ask for coach notes, and are never used to train AI.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

// MARK: Settings

struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var key = ""
    @State private var saved = KeyStore.load() != nil

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField("Anthropic API key", text: $key)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("Save key") {
                        KeyStore.save(key.trimmingCharacters(in: .whitespacesAndNewlines))
                        key = ""
                        saved = true
                        model.refreshKeyState()
                    }
                    .disabled(key.trimmingCharacters(in: .whitespaces).isEmpty)
                    if saved {
                        Button("Remove saved key", role: .destructive) {
                            KeyStore.delete()
                            saved = false
                            model.refreshKeyState()
                        }
                    }
                } header: {
                    Text("Claude coach notes")
                } footer: {
                    Text(saved ? "A key is saved in this iPad's Keychain." : "Create a key at console.anthropic.com. It is stored in this iPad's Keychain and only sent to Anthropic.")
                }
                Section {
                    Toggle("Allow sending photos to Claude", isOn: Binding(get: { model.aiConsent }, set: { model.setConsent($0) }))
                } footer: {
                    Text("Only used when you tap Ask Claude. Squint never uses your drawings to train AI.")
                }
                Section("Your data") {
                    Button("Delete all history", role: .destructive) { model.deleteAllHistory() }
                        .disabled(model.records.isEmpty)
                }
                Section {
                    Button("Show the welcome guide again") {
                        dismiss()
                        model.showGuide = true
                    }
                    Button("Reset free checks and purchase") { model.resetPurchaseForTesting() }
                } header: {
                    Text("Prototype testing")
                } footer: {
                    Text(model.unlocked ? "Unlocked (prototype, no charge)." : "\(model.freeChecksLeft) of \(Prefs.freeChecks) free checks left.")
                }
            }
            .navigationTitle("Settings")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
