import SwiftUI
import PhotosUI

/// Feedback meanings only: ultramarine = shade darker, burnt orange = too dark.
let squintBlue = Color(uiColor: .squintBlue)
let squintOrange = Color(uiColor: .squintOrange)

// MARK: Palette (art-studio sketchbook: cream paper, paint-tube step colours)

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

enum Palette {
    private static func dyn(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
    static let paper = dyn(0xF4ECDD, 0x1E1915)
    static let paper2 = dyn(0xEADFCB, 0x29221C)
    static let surface = dyn(0xFFFBF3, 0x2A231D)
    static let ink = dyn(0x2A221C, 0xF2E9DA)
    static let muted = dyn(0x6A5C4E, 0xBDAE99)
    static let onColor = dyn(0xFFFBF3, 0x1E1915)
    static let sage = dyn(0x52704A, 0xA3C292), sageSoft = dyn(0xE3EAD8, 0x2C3527)
    static let ochreDeep = dyn(0x8A5D08, 0x9A6A12)
    static let ochre = dyn(0xC28A1E, 0xE4B452), ochreSoft = dyn(0xF7E7C2, 0x3B3019), ochreInk = dyn(0x7A5306, 0xE4B452)
    static let rose = dyn(0xA3466B, 0xE790B2), roseSoft = dyn(0xF6E1E8, 0x3B2531)
    static let ultraSoft = dyn(0xE1E6F6, 0x232B46), siennaSoft = dyn(0xF8E0D2, 0x40271B)
    static let sienna = dyn(0xBD5226, 0xF09466), ultra = dyn(0x3550A8, 0x97ACF0)

    struct Step { let color: Color; let soft: Color; let onColor: Color; let title: String; let sub: String }
    static let steps = [
        Step(color: sage, soft: sageSoft, onColor: onColor, title: "Pick a photo", sub: "to draw from"),
        Step(color: ochre, soft: ochreSoft, onColor: dyn(0x2A1E05, 0x1E1915), title: "Draw & snap", sub: "a photo of your drawing"),
        Step(color: rose, soft: roseSoft, onColor: onColor, title: "See what to fix", sub: "darker here, lighter there")
    ]
}

extension Font {
    static func serif(_ size: CGFloat) -> Font { .system(size: size, weight: .regular, design: .serif) }
}

@main
struct SquintApp: App {
    var body: some Scene {
        WindowGroup { ContentView() }
    }
}

struct ContentView: View {
    @StateObject private var model = AppModel()

    var body: some View {
        let st = Palette.steps[model.step]
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Color.clear.frame(height: 0).id("top")
                        Text("Learn to shade with a pencil. Draw from a photo, snap your drawing, and see exactly where to go darker or lighter.")
                            .font(.title3).foregroundStyle(Palette.muted)
                            .frame(maxWidth: 620, alignment: .leading)
                            .padding(.bottom, 22)
                        StepTabs()
                        Group {
                            switch model.step {
                            case 0: ReferenceSection()
                            case 1: DrawingSection()
                            default: FeedbackSection()
                            }
                        }
                        .padding(.horizontal, 28).padding(.top, 26).padding(.bottom, 30)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Palette.surface, in: UnevenRoundedRectangle(bottomLeadingRadius: 22, bottomTrailingRadius: 22))
                        .shadow(color: .brown.opacity(0.18), radius: 16, y: 8)
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 16)
                    .frame(maxWidth: 1200)
                    .frame(maxWidth: .infinity)
                }
                .background(Palette.paper)
                .onChange(of: model.scrollRequest) { _, r in
                    withAnimation { proxy.scrollTo(r.id, anchor: .top) }
                }
            }
            .navigationTitle("Squint")
            .toolbarBackground(Palette.paper, for: .navigationBar)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button { model.showHistory = true } label: { Label("My progress", systemImage: "clock.arrow.circlepath").labelStyle(.titleAndIcon) }
                    Button { model.showGuide = true } label: { Label("How it works", systemImage: "questionmark.circle").labelStyle(.titleAndIcon) }
                    Button { model.showSettings = true } label: { Label("Settings", systemImage: "gearshape") }
                }
            }
            .sheet(isPresented: $model.showSettings) { SettingsView().environmentObject(model) }
            .sheet(isPresented: $model.showHistory) { HistoryView().environmentObject(model) }
            .sheet(isPresented: $model.showPaywall) { PaywallView().environmentObject(model) }
            .sheet(isPresented: $model.showConsent) { ConsentView().environmentObject(model) }
            .sheet(isPresented: $model.showGuide) { GuideView().environmentObject(model).interactiveDismissDisabled() }
        }
        .tint(st.color)
        .environmentObject(model)
        .task { model.loadExamplesIfNeeded() }
    }
}

// MARK: Step tabs (sketchbook index tabs)

struct StepTabs: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<3, id: \.self) { i in
                let s = Palette.steps[i], on = model.step == i
                Button { withAnimation(.easeOut(duration: 0.2)) { model.step = i } } label: {
                    HStack(spacing: 12) {
                        Text("\(i + 1)").font(.serif(19))
                            .frame(width: 36, height: 36)
                            .foregroundStyle(on ? s.onColor : s.color)
                            .background(on ? s.color : Palette.surface, in: Circle())
                            .overlay(Circle().stroke(s.color, lineWidth: 2))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(s.title).font(.headline)
                            Text(s.sub).font(.footnote).foregroundStyle(Palette.muted)
                        }
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(on ? Palette.ink : Palette.muted)
                    .padding(.horizontal, 16).padding(.vertical, 14)
                    .frame(maxWidth: .infinity)
                    .background(on ? Palette.surface : Palette.paper2,
                                in: UnevenRoundedRectangle(topLeadingRadius: 16, topTrailingRadius: 16))
                    .overlay(alignment: .top) {
                        UnevenRoundedRectangle(topLeadingRadius: 16, topTrailingRadius: 16)
                            .fill(on ? s.color : .clear).frame(height: 5)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Step \(i + 1): \(s.title)")
                .accessibilityAddTraits(on ? [.isSelected, .isButton] : .isButton)
            }
        }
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
            HStack(alignment: .top, spacing: 32) {
                left.frame(maxWidth: .infinity)
                right.frame(width: 380)
            }
        } else {
            VStack(alignment: .leading, spacing: 22) { left; right }
        }
    }
}

struct StepIntro: View {
    let title: String
    let detail: String
    var example = false
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(title).font(.serif(32))
                if example {
                    Text("Example").font(.caption.weight(.semibold))
                        .padding(.horizontal, 10).padding(.vertical, 3)
                        .background(Palette.paper2, in: Capsule())
                }
            }
            Text(detail).font(.title3).foregroundStyle(Palette.muted).frame(maxWidth: 640, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.bottom, 22)
    }
}

struct FieldLabel: View {
    let text: String
    var body: some View { Text(text).font(.subheadline.weight(.bold)) }
}

struct Framed: ViewModifier {
    func body(content: Content) -> some View {
        content.clipShape(RoundedRectangle(cornerRadius: 14))
    }
}

struct BigButton: ButtonStyle {
    let bg: Color
    let fg: Color
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 56)
            .foregroundStyle(fg)
            .background(bg.opacity(configuration.isPressed ? 0.85 : 1), in: RoundedRectangle(cornerRadius: 14))
    }
}

struct Panel: ViewModifier {
    let color: Color
    var pad: CGFloat = 16
    func body(content: Content) -> some View {
        content.padding(pad).frame(maxWidth: .infinity, alignment: .leading)
            .background(color, in: RoundedRectangle(cornerRadius: 16))
    }
}

struct MoreDisclosure<C: View>: View {
    let title: String
    @ViewBuilder let content: () -> C
    @State private var open = false
    var body: some View {
        DisclosureGroup(isExpanded: $open) {
            VStack(alignment: .leading, spacing: 16) { content() }.padding(.top, 10)
        } label: {
            Text(title).font(.headline).foregroundStyle(Palette.ink)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(Palette.paper, in: RoundedRectangle(cornerRadius: 14))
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
        .controlSize(.large)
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
        VStack(alignment: .leading, spacing: 0) {
            StepIntro(title: "Pick a photo to draw from",
                      detail: "Squint turns your photo into a few simple shades of grey, so you can see the big shapes of light and shadow before you start. (Artists do this by squinting, hence the name.)",
                      example: model.refIsExample)
            StepLayout {
                VStack(alignment: .leading, spacing: 10) {
                    if let img = model.refDisplay {
                        Image(uiImage: img).resizable().interpolation(.medium).scaledToFit().modifier(Framed())
                            .accessibilityLabel("Your photo, shown as \(model.refView.rawValue.lowercased())")
                    } else {
                        ProgressView().frame(maxWidth: .infinity, minHeight: 300)
                    }
                    Text("The yellow dot and arrow show where the light comes from.").font(.subheadline).foregroundStyle(Palette.muted)
                }
            } right: {
                VStack(alignment: .leading, spacing: 18) {
                    ImageSourceButtons(photosTitle: "Choose a photo") { model.setRef($0, example: false) }
                    Button("Use the example face") { model.useExampleRef() }.buttonStyle(.bordered).controlSize(.large)
                    LightCallout()
                    VStack(alignment: .leading, spacing: 8) {
                        FieldLabel(text: "The shades in this photo, light to dark")
                        ToneLegend()
                        Text("Pencil letters: **H** pencils are hard and light, **B** pencils are soft and dark. Bigger numbers go further. Any pencil works to start.")
                            .font(.footnote).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
                    }
                    MoreDisclosure(title: "Change how the map looks") {
                        VStack(alignment: .leading, spacing: 8) {
                            FieldLabel(text: "Show")
                            Picker("Show", selection: $model.refView) {
                                ForEach(AppModel.RefView.allCases, id: \.self) { Text($0.rawValue) }
                            }.pickerStyle(.segmented)
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            FieldLabel(text: "Number of shades")
                            Picker("Number of shades", selection: $model.tones) {
                                Text("3, easiest").tag(3); Text("4").tag(4); Text("5").tag(5)
                            }.pickerStyle(.segmented)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            FieldLabel(text: "Detail")
                            Slider(value: $model.squint, in: 0...10, step: 1).accessibilityLabel("Detail")
                            HStack { Text("More detail"); Spacer(); Text("Bigger, simpler shapes") }
                                .font(.footnote).foregroundStyle(Palette.muted)
                        }
                    }
                    Button { model.scroll(to: "drawing") } label: { Label("Next: draw it on paper", systemImage: "arrow.right") }
                        .buttonStyle(BigButton(bg: Palette.sage, fg: Palette.onColor))
                }
            }
        }
    }
}

struct LightCallout: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "sun.max.fill").font(.title3)
                .foregroundStyle(Color(uiColor: UIColor(hex: 0x5A3D00)))
                .frame(width: 40, height: 40).background(Color(uiColor: UIColor(hex: 0xF3C34A)), in: Circle())
            Group {
                if let l = model.light {
                    Text("**The light comes from \(l.word).** So shadows fall on the opposite side.")
                } else {
                    Text("**Can't tell where the light comes from.** A photo lit by one lamp or window works best.")
                }
            }
            .font(.subheadline).fixedSize(horizontal: false, vertical: true)
        }
        .modifier(Panel(color: Palette.ochreSoft, pad: 14))
    }
}

struct ToneLegend: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        let tones = Tones.list(model.tones)
        VStack(spacing: 4) {
            ForEach(Array(tones.enumerated()), id: \.offset) { i, t in
                HStack(spacing: 12) {
                    let g = Double(VP.toneGrey(i, model.tones)) / 255
                    RoundedRectangle(cornerRadius: 7).fill(Color(white: g))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(.black.opacity(0.12)))
                        .frame(width: 34, height: 26)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(t.name).font(.body.weight(.semibold))
                        Text(t.hint).font(.footnote).foregroundStyle(Palette.muted)
                    }
                    Spacer()
                    Text(i < model.refArea.count ? "\(Int((model.refArea[i] * 100).rounded()))% of photo" : "–")
                        .font(.footnote).monospacedDigit().foregroundStyle(Palette.muted)
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

// MARK: Step 2

struct DrawingSection: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            StepIntro(title: "Draw it on paper, then take a photo",
                      detail: "Use any pencil and paper. When you've finished shading, photograph your drawing so Squint can compare it with the photo from step 1.",
                      example: model.drawIsExample)
            StepLayout {
                VStack(alignment: .leading, spacing: 10) {
                    CornerEditor()
                    Label("Drag the white circles onto the four corners of your paper.", systemImage: "hand.draw")
                        .font(.subheadline).foregroundStyle(Palette.muted)
                }
            } right: {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 14) {
                        HowToRow(n: 1, title: "Draw the photo from step 1", text: "Focus on light and shadow, not perfect outlines.")
                        HowToRow(n: 2, title: "Take a photo from straight above", text: "In even light, with no shadow from your iPad or hand.")
                        HowToRow(n: 3, title: "Line up the corners", text: "Squint finds the paper for you. Fix it by dragging if needed.")
                    }
                    ImageSourceButtons(photosTitle: "Choose a photo") { model.setPhoto($0, example: false) }
                        .tint(Palette.ochreDeep)
                    Button("Use the example drawing") { model.useExamplePhoto() }.buttonStyle(.bordered).controlSize(.large).tint(Palette.ochreDeep)
                    if let p = model.warpProblem { Text(p).font(.footnote).foregroundStyle(Palette.sienna) }
                    MoreDisclosure(title: "Corners look wrong?") {
                        HStack {
                            Button("Find the paper again") { model.findPaperEdges() }.buttonStyle(.bordered)
                            Button("Reset corners") { model.resetCorners() }.buttonStyle(.bordered)
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Button { model.checkTapped() } label: { Label("Check my drawing", systemImage: "checkmark") }
                            .buttonStyle(BigButton(bg: Palette.ochre, fg: Palette.steps[1].onColor))
                        Text(checkNote).font(.footnote).foregroundStyle(Palette.muted)
                    }
                    Button { model.scroll(to: "reference") } label: { Label("Back to the photo", systemImage: "arrow.left") }
                        .buttonStyle(.borderless).foregroundStyle(Palette.ink)
                }
            }
        }
    }
}

struct HowToRow: View {
    let n: Int
    let title: String
    let text: String
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(n)").font(.serif(15)).frame(width: 30, height: 30).background(Palette.ochreSoft, in: Circle())
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.body.weight(.semibold))
                Text(text).font(.subheadline).foregroundStyle(Palette.muted).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

extension DrawingSection {
    var checkNote: String {
        if model.drawIsExample { return "Checks on the example are always free." }
        if model.unlocked { return "Unlocked. Every check is saved to My progress on this iPad." }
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
        VStack(alignment: .leading, spacing: 0) {
            StepIntro(title: "See what to fix",
                      detail: "Squint laid your drawing over the photo and compared the shading, area by area. Start with the pink card: one thing to practise tonight.")
            StepLayout {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        KeyChip(text: "Shade darker here", bg: Palette.ultraSoft) {
                            Hatch().stroke(squintBlue, lineWidth: 2)
                                .overlay(RoundedRectangle(cornerRadius: 5).stroke(squintBlue, lineWidth: 2))
                        }
                        KeyChip(text: "Too dark, lighten here", bg: Palette.siennaSoft) {
                            RoundedRectangle(cornerRadius: 5).fill(squintOrange.opacity(0.25))
                                .overlay(RoundedRectangle(cornerRadius: 5).stroke(squintOrange, lineWidth: 2.5))
                        }
                    }
                    if let img = model.feedbackDisplay {
                        Image(uiImage: img).resizable().interpolation(.medium).scaledToFit().modifier(Framed())
                            .accessibilityLabel(feedbackA11y)
                    } else {
                        ProgressView().frame(maxWidth: .infinity, minHeight: 300)
                    }
                    Picker("What the picture shows", selection: $model.fbView) {
                        ForEach(AppModel.FBView.allCases, id: \.self) { Text($0.rawValue) }
                    }.pickerStyle(.segmented)
                }
            } right: {
                VStack(alignment: .leading, spacing: 18) {
                    if !model.photoProblems.isEmpty && !model.showFeedbackAnyway {
                        PhotoWarning()
                    } else if let c = model.comparison {
                        if !model.photoProblems.isEmpty {
                            Label("This photo may give less accurate feedback.", systemImage: "exclamationmark.triangle")
                                .font(.footnote).foregroundStyle(Palette.sienna)
                        }
                        ScoreCard(c: c, tones: Tones.list(model.tones))
                        WorkingCard(text: c.working)
                        FocusCard(note: c.focus)
                        DrillCard(heading: "Warm-up", drill: c.drill)
                        if c.notes.count > 1 {
                            MoreDisclosure(title: c.notes.count == 2 ? "1 more thing to look at" : "\(c.notes.count - 1) more things to look at") {
                                ForEach(c.notes.dropFirst()) { NoteCard(title: $0.title, place: $0.place, bodyText: $0.body) }
                            }
                        }
                        SavedLine()
                    }
                    ClaudePanel()
                    Button { model.scroll(to: "drawing") } label: { Label("Try again with a new photo", systemImage: "camera") }
                        .buttonStyle(.bordered).controlSize(.large)
                }
            }
        }
    }
}

extension FeedbackSection {
    var feedbackA11y: String {
        guard let c = model.comparison else { return "Feedback picture" }
        let st = c.stats
        return "Feedback picture. \(Int((st.match * 100).rounded())) percent of your shading matches. \(Int((st.tooLight * 100).rounded())) percent should be darker, shown with blue lines. \(Int((st.tooDark * 100).rounded())) percent is too dark, shown with orange boxes."
    }
}

struct Hatch: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        var x = -r.height
        while x < r.width { p.move(to: CGPoint(x: r.minX + x, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX + x + r.height, y: r.minY)); x += 5 }
        return p
    }
}

struct KeyChip<S: View>: View {
    let text: String
    let bg: Color
    @ViewBuilder let swatch: () -> S
    var body: some View {
        HStack(spacing: 10) {
            swatch().frame(width: 22, height: 22).clipShape(RoundedRectangle(cornerRadius: 5))
            Text(text).font(.subheadline.weight(.semibold))
        }
        .padding(.leading, 10).padding(.trailing, 14).padding(.vertical, 8)
        .background(bg, in: Capsule())
    }
}

struct PhotoWarning: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Let's retake that photo first").font(.title3.weight(.bold))
            Text("Feedback from this photo could be wrong, because:").font(.subheadline)
            ForEach(model.photoProblems, id: \.self) { p in
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Palette.sienna)
                    Text(p).fixedSize(horizontal: false, vertical: true)
                }.font(.subheadline)
            }
            HStack {
                Button { model.scroll(to: "drawing") } label: { Label("Retake photo", systemImage: "camera") }.buttonStyle(.borderedProminent)
                Button("Show feedback anyway") { model.showFeedbackAnyway = true }.buttonStyle(.bordered)
            }
            .padding(.top, 4)
        }
        .modifier(Panel(color: Palette.siennaSoft, pad: 18))
    }
}

struct ScoreCard: View {
    let c: Comparison
    let tones: [Tone]
    var body: some View {
        let st = c.stats
        let m = Int((st.match * 100).rounded()), l = Int((st.tooLight * 100).rounded()), d = max(0, 100 - m - l)
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("\(m)%").font(.serif(46)).monospacedDigit()
                Text("of your shading matches the photo").font(.headline)
            }
            GeometryReader { g in
                HStack(spacing: 0) {
                    Palette.sage.frame(width: g.size.width * CGFloat(m) / 100)
                    Palette.ultra.frame(width: g.size.width * CGFloat(l) / 100)
                    Palette.sienna.frame(width: g.size.width * CGFloat(d) / 100)
                }
            }
            .frame(height: 16).background(Palette.paper2).clipShape(Capsule())
            HStack(spacing: 16) {
                dot(Palette.sage, "Matches", m); dot(Palette.ultra, "Too light", l); dot(Palette.sienna, "Too dark", d)
            }
            .font(.footnote).foregroundStyle(Palette.muted)
            if st.darkest < tones.count, st.refDarkest < tones.count {
                Text(st.darkest < st.refDarkest
                     ? "Your darkest shade: \(tones[st.darkest].name.lowercased()). The photo goes down to \(tones[st.refDarkest].name.lowercased())."
                     : "You reached the photo's darkest shade (\(tones[st.refDarkest].name.lowercased())).")
                    .font(.footnote).foregroundStyle(Palette.muted)
            }
        }
        .modifier(Panel(color: Palette.paper, pad: 18))
        .accessibilityElement(children: .combine)
    }
    private func dot(_ c: Color, _ t: String, _ v: Int) -> some View {
        HStack(spacing: 6) { Circle().fill(c).frame(width: 10, height: 10); Text(t); Text("\(v)%").bold().foregroundStyle(Palette.ink).monospacedDigit() }
    }
}

struct WorkingCard: View {
    let text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("What's working", systemImage: "star").font(.subheadline.weight(.bold)).foregroundStyle(Palette.sage)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .modifier(Panel(color: Palette.sageSoft))
        .accessibilityElement(children: .combine)
    }
}

struct FocusCard: View {
    let note: Note
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Tonight's one thing", systemImage: "pencil").font(.subheadline.weight(.bold)).foregroundStyle(Palette.rose)
            Text(note.title).font(.serif(24))
            Text(note.body).fixedSize(horizontal: false, vertical: true)
        }
        .modifier(Panel(color: Palette.roseSoft, pad: 20))
        .accessibilityElement(children: .combine)
    }
}

struct SavedLine: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        if model.lastSavedID != nil {
            HStack {
                Label("Saved to My progress on this iPad", systemImage: "checkmark.circle").font(.footnote).foregroundStyle(Palette.muted)
                Spacer()
                Button("See my progress") { model.showHistory = true }.font(.footnote.weight(.semibold))
            }
        }
    }
}

struct NoteCard: View {
    let title: String
    let place: String?
    let bodyText: String
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.body.weight(.bold))
            if let place, !place.isEmpty { Text(place).font(.footnote).foregroundStyle(Palette.muted) }
            Text(bodyText).font(.subheadline).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct DrillCard: View {
    let heading: String
    let drill: Drill
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(heading): \(drill.name)").font(.headline)
            Text("\(drill.minutes) minutes").font(.footnote.weight(.semibold)).foregroundStyle(Palette.ochreInk)
            ForEach(Array(drill.steps.enumerated()), id: \.offset) { i, s in
                HStack(alignment: .top, spacing: 6) {
                    Text("\(i + 1).").monospacedDigit()
                    Text(s).fixedSize(horizontal: false, vertical: true)
                }.font(.subheadline)
            }
        }
        .modifier(Panel(color: Palette.ochreSoft))
    }
}

struct ClaudePanel: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Want a second opinion?").font(.serif(21))
            if !model.hasAPIKey {
                Text("Claude can look at both photos and write coaching notes in plain words. Add your Anthropic API key in Settings to turn this on.")
                    .font(.subheadline).foregroundStyle(Palette.muted)
                Button("Open Settings") { model.showSettings = true }.buttonStyle(.bordered)
            } else {
                switch model.aiState {
                case .idle:
                    Text("Optional. Claude looks at both photos and writes notes in plain words. You'll be asked before anything is sent.")
                        .font(.subheadline).foregroundStyle(Palette.muted)
                    Button { model.askClaude() } label: { Label("Ask Claude for notes", systemImage: "sparkles") }
                        .buttonStyle(.borderedProminent)
                case .loading:
                    HStack(spacing: 12) {
                        ProgressView()
                        Text("Claude is looking at your drawing…").font(.subheadline)
                        Spacer()
                        Button("Stop") { model.cancelClaude() }.buttonStyle(.bordered)
                    }
                case .failed(let msg):
                    Text(msg).font(.subheadline).foregroundStyle(Palette.sienna)
                    Button("Try again") { model.askClaude() }.buttonStyle(.bordered)
                case .done(let r):
                    Text(r.working).font(.subheadline).modifier(Panel(color: Palette.sageSoft, pad: 12))
                    ForEach(Array(r.notes.enumerated()), id: \.offset) { _, n in
                        NoteCard(title: n.title, place: n.where, bodyText: n.fix)
                    }
                    DrillCard(heading: "Claude's warm-up", drill: Drill(name: r.drill.name, minutes: r.drill.minutes, steps: r.drill.steps))
                    Button("Ask again") { model.askClaude() }.buttonStyle(.bordered)
                }
            }
            Text("Your photos stay on this iPad. They are only sent to Claude when you ask for notes, and are never used to train AI.")
                .font(.caption).foregroundStyle(Palette.muted)
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Palette.paper2, style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])))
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
