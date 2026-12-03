import SwiftUI
import Charts

// MARK: History (PRD R15, R16, R24)

struct HistoryView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var before: UUID?
    @State private var after: UUID?
    @State private var confirmDelete = false

    var body: some View {
        NavigationStack {
            List {
                if model.records.isEmpty {
                    ContentUnavailableView("No checks yet", systemImage: "clock",
                                           description: Text("Each time you tap Check my drawing, the result is saved here so you can watch yourself improve."))
                } else {
                    if model.records.count >= 2 {
                        Section { trend } header: { Text("Match score over time") } footer: { Text(trendNote) }
                        Section("Before and after") { compare }
                    }
                    Section("Checks") {
                        ForEach(model.records.reversed()) { r in HistoryRow(record: r) }
                            .onDelete { idx in
                                let list = Array(model.records.reversed())
                                for i in idx { model.deleteRecord(list[i].id) }
                            }
                    }
                    Section {
                        Button("Delete all history", role: .destructive) { confirmDelete = true }
                    } footer: {
                        Text("History is saved only on this iPad. Deleting it removes every saved photo and score.")
                    }
                }
            }
            .navigationTitle("My progress")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .confirmationDialog("Delete all history?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete \(model.records.count) checks", role: .destructive) { model.deleteAllHistory() }
            } message: {
                Text("This can't be undone.")
            }
            .onAppear {
                before = before ?? model.records.first?.id
                after = after ?? model.records.last?.id
            }
        }
    }

    private var trend: some View {
        let rs = Array(model.records.enumerated())
        return Chart(rs, id: \.element.id) { i, r in
            LineMark(x: .value("Check", Double(i + 1)), y: .value("Match %", r.match * 100))
                .foregroundStyle(Palette.rose)
            PointMark(x: .value("Check", Double(i + 1)), y: .value("Match %", r.match * 100))
                .foregroundStyle(r.example ? Palette.ochre : Palette.rose)
        }
        .chartYScale(domain: 0...100)
        .chartXScale(domain: 0.7...(Double(max(2, rs.count)) + 0.3))
        .chartXAxis { AxisMarks(values: Array(1...max(1, rs.count))) }
        .chartXAxisLabel("Check number")
        .chartYAxisLabel("% of shading that matched")
        .frame(height: 220)
        .padding(.vertical, 8)
        .accessibilityLabel(trendNote)
    }

    private var trendNote: String {
        guard let f = model.records.first, let l = model.records.last else { return "" }
        let d = Int(((l.match - f.match) * 100).rounded())
        let word = d > 0 ? "up \(d) points" : d < 0 ? "down \(-d) points" : "unchanged"
        return "From your first check to your latest, the match score is \(word). Yellow points are checks on the example drawing."
    }

    private var compare: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 16) {
                compareSide(title: "Before", selection: $before)
                compareSide(title: "After", selection: $after)
            }
            if let b = model.records.first(where: { $0.id == before }), let a = model.records.first(where: { $0.id == after }) {
                let d = Int(((a.match - b.match) * 100).rounded())
                Text(d >= 0 ? "Match score up \(d) points." : "Match score down \(-d) points. Look at what changed between the two.")
                    .font(.subheadline.weight(.semibold))
            }
        }
        .padding(.vertical, 6)
    }

    private func compareSide(title: String, selection: Binding<UUID?>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker(title, selection: selection) {
                ForEach(model.records) { r in
                    Text("\(r.date.formatted(date: .abbreviated, time: .shortened)) · \(Int((r.match * 100).rounded()))%").tag(Optional(r.id))
                }
            }
            if let id = selection.wrappedValue, let img = HistoryStore.image(id, .drawing) {
                Image(uiImage: img).resizable().scaledToFit().modifier(Framed())
                    .accessibilityLabel("\(title) drawing")
            }
        }
        .frame(maxWidth: .infinity)
    }
}

struct HistoryRow: View {
    let record: CheckRecord
    var body: some View {
        HStack(spacing: 14) {
            if let img = HistoryStore.image(record.id, .drawing) {
                Image(uiImage: img).resizable().scaledToFill().frame(width: 96, height: 72).clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 6))
            }
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text("\(Int((record.match * 100).rounded()))% match").font(.headline).monospacedDigit()
                    if record.example {
                        Text("EXAMPLE").font(.caption2.monospaced()).padding(.horizontal, 6).padding(.vertical, 1)
                            .background(Palette.ochreSoft, in: Capsule()).foregroundStyle(Palette.ink)
                    }
                }
                Text(record.date.formatted(date: .abbreviated, time: .shortened)).font(.caption).foregroundStyle(.secondary)
                Text("One thing: \(record.focus)").font(.subheadline)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: Purchase (PRD R22, R23) — prototype stand-in, no real payment

struct PaywallView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 20) {
                Text("You've used your \(Prefs.freeChecks) free checks").font(.title.weight(.semibold))
                Text("Unlock Squint once and keep checking your drawings for as long as you like.").font(.title3).foregroundStyle(.secondary)
                VStack(alignment: .leading, spacing: 10) {
                    Label("Unlimited checks and history", systemImage: "checkmark")
                    Label("AI coach notes, up to a monthly limit", systemImage: "checkmark")
                    Label("No subscription, no account", systemImage: "checkmark")
                    Label("Checks on the example stay free", systemImage: "checkmark")
                }.font(.body)
                Spacer()
                Button { model.unlockPrototype() } label: {
                    Text("Unlock for \(Prefs.price), one time").frame(maxWidth: .infinity)
                }.buttonStyle(.borderedProminent).controlSize(.large)
                Button("Restore purchase") { }.frame(maxWidth: .infinity).disabled(true)
                Text("Prototype: tapping Unlock does not charge anything. The real app will use an App Store in-app purchase.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            .padding(28)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Not now") { dismiss() } } }
        }
    }
}

// MARK: AI consent (PRD R20, C12, C13)

struct ConsentView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Before Claude looks at your drawing").font(.title.weight(.semibold))
                    Text("Coach notes are optional. Everything else in Squint works on this iPad without them.")
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 12) {
                        Label { Text("**What is sent:** your reference photo, the straightened photo of your drawing, the feedback map, and the app's measurements.") } icon: { Image(systemName: "photo.on.rectangle") }
                        Label { Text("**Where it goes:** Anthropic's Claude API, over an encrypted connection, only when you tap Ask Claude.") } icon: { Image(systemName: "lock") }
                        Label { Text("**What it's for:** writing your coach notes. Squint never uses your drawings to train AI.") } icon: { Image(systemName: "hand.raised") }
                        Label { Text("**Your choice:** you can turn this off any time in Settings.") } icon: { Image(systemName: "gearshape") }
                    }
                    .padding(16)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 12))
                    Button {
                        model.setConsent(true)
                        dismiss()
                        model.askClaude()
                    } label: { Text("Agree and get coach notes").frame(maxWidth: .infinity) }
                        .buttonStyle(.borderedProminent).controlSize(.large)
                    Button("Not now") { dismiss() }.frame(maxWidth: .infinity)
                }
                .padding(28)
            }
        }
    }
}

// MARK: First-run guide (PRD R25)

struct GuideView: View {
    @EnvironmentObject var model: AppModel
    @State private var page = 0

    private struct Page { let title: String; let text: String; let image: UIImage? }

    var body: some View {
        let pages = [
            Page(title: "1. Pick a photo to draw from",
                 text: "Squint simplifies it into a few shades of grey and shows where the light comes from, so you know where the shadows go.",
                 image: model.refDisplay),
            Page(title: "2. Draw it, then snap a photo",
                 text: "Use any pencil and paper. Take a photo of your drawing and Squint lines it up with the original.",
                 image: model.photoDisplay),
            Page(title: "3. See what to fix",
                 text: "Blue lines mean shade darker there; orange boxes mean it got too dark. You'll see what's working first, then one thing to practise tonight.",
                 image: model.feedbackDisplay)
        ]
        VStack(spacing: 20) {
            HStack {
                Text("Welcome to Squint").font(.headline).foregroundStyle(.secondary)
                Spacer()
                Button("Skip") { model.finishGuide(runExample: false) }
            }
            TabView(selection: $page) {
                ForEach(0..<pages.count, id: \.self) { i in
                    VStack(spacing: 18) {
                        if let img = pages[i].image {
                            Image(uiImage: img).resizable().scaledToFit().frame(maxHeight: 300).modifier(Framed())
                        }
                        Text(pages[i].title).font(.title2.weight(.semibold)).multilineTextAlignment(.center)
                        Text(pages[i].text).font(.body).foregroundStyle(.secondary).multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 8)
                    .tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .always))
            if page < pages.count - 1 {
                Button { withAnimation { page += 1 } } label: { Text("Next").frame(maxWidth: .infinity) }
                    .buttonStyle(.bordered).controlSize(.large)
            } else {
                Button { model.finishGuide(runExample: true) } label: { Text("Try a check on the example").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent).controlSize(.large)
            }
        }
        .padding(28)
    }
}
