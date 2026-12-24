import SwiftUI
import UniformTypeIdentifiers

/// Your history arriving from another app. The room is the progress bar.
struct ImportView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var model = ImportModel.shared
    @State var path: [ImportSource] = []
    @State private var choosing = false
    @State private var canLeave = false
    @State private var showsMissing = false

    var body: some View {
        ZStack {
            if kind == .idle {
                ImportStart(path: $path, choose: { choosing = true }, close: { dismiss() }).transition(.opacity)
            } else {
                room.transition(.opacity)
            }
        }
        .background(RoomColours.of(scheme).ground.ignoresSafeArea())
        .animation(reduceMotion ? MarqueeMotion.reduced : MarqueeMotion.settle, value: kind)
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.zip, .commaSeparatedText, .json], allowsMultipleSelection: true) { result in
            if case .success(let files) = result, !files.isEmpty { Task { await model.start(files: files) } }
        }
        .task { await model.resume(); await model.join() }
        .task(id: model.isRunning) {
            canLeave = false
            guard model.isRunning else { return }
            async let watching: Void = model.follow()
            try? await Task.sleep(for: .seconds(5))
            canLeave = true
            await watching
        }
        .onChange(of: kind) { _, now in
            if now == .done { Haptics.fullHouse() }
            if now == .failed { Haptics.error() }
        }
        .sheet(isPresented: $showsMissing) { MissingTitles(titles: missing) }
    }

    private var room: some View {
        VStack(spacing: 0) {
            Color.clear.overlay(alignment: .bottom) {
                AuditoriumView(lit: model.lit).padding(.horizontal, -34).frame(maxWidth: 560)
            }
            .frame(minHeight: 150)
            VStack(spacing: 10) {
                // The same height in every state, so the room never jumps.
                VStack(spacing: 10) { words }.frame(minHeight: 112, alignment: .top)
                buttons.padding(.top, 14)
            }
            .frame(maxWidth: 440)
            .padding(.horizontal, 24)
            .padding(.top, 26)
            .padding(.bottom, 10)
        }
        .foregroundStyle(RoomColours.of(scheme).ink)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .frame(maxWidth: .infinity)
    }

    private enum Kind { case idle, running, done, failed }

    private var kind: Kind {
        switch model.state {
        case .idle: .idle
        case .uploading, .working: .running
        case .done: .done
        case .failed: .failed
        }
    }

    private var missing: [String] {
        if case .done(let summary) = model.state { summary.unmatched ?? [] } else { [] }
    }

    @ViewBuilder
    private var words: some View {
        switch model.state {
        case .idle:
            EmptyView()
        case .uploading:
            title("Sending your file")
            line("Keep Marquee open for this part.")
        case .working(_, _, let titles):
            title(titles > 0 ? "\(titles.formatted()) \(titles == 1 ? "title" : "titles")" : "Finding your seats")
                .monospacedDigit()
                .contentTransition(reduceMotion ? .opacity : .numericText(value: Double(titles)))
                .animation(MarqueeMotion.reduced, value: titles)
            line(canLeave ? "You can leave. We'll keep going." : "A big library takes a few minutes.")
        case .done(let summary):
            title("Full house")
            facts(summary)
            if let cut = summary.shortened, cut > 0 {
                Text(cut == 1 ? "One long review was cut to 500 characters." : "\(cut.formatted()) long reviews were cut to 500 characters.")
                    .houseText(.caption).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
        case .failed(let problem):
            title("That didn't work")
            line(problem)
        }
    }

    private func title(_ text: String) -> some View {
        Text(text).houseText(.display).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.6).accessibilityAddTraits(.isHeader)
    }

    private func line(_ text: String) -> some View {
        Text(text).houseText(.body).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).frame(maxWidth: 320)
    }

    private func facts(_ summary: ImportJob.Summary) -> some View {
        HStack(alignment: .top, spacing: 8) {
            fact(summary.titles.formatted(), summary.titles == 1 ? "title" : "titles")
            fact((summary.minutes / 60).formatted(), summary.minutes / 60 == 1 ? "hour" : "hours")
            if let year = summary.earliestYear { fact(String(year), "first year") }
        }
        .padding(.top, 4)
    }

    private func fact(_ value: String, _ name: String) -> some View {
        VStack(spacing: 0) {
            Text(value).houseText(.heading).monospacedDigit()
            Text(name).houseText(.caption)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var buttons: some View {
        switch kind {
        case .idle, .failed:
            Button("Choose the file again") { choosing = true }.buttonStyle(HousePillStyle(wide: true))
            link("Not now") { model.dismiss(); dismiss() }
        case .running:
            Button("Go to Home", action: goHome).buttonStyle(HousePillStyle(wide: true)).opacity(canLeave ? 1 : 0).disabled(!canLeave)
            // Holds the other states' second line, so the room never jumps.
            Color.clear.frame(height: 48)
        case .done:
            Button("Go to Home") { model.dismiss(); goHome() }.buttonStyle(HousePillStyle(wide: true))
            if missing.isEmpty { Color.clear.frame(height: 48) } else {
                link("\(missing.count.formatted()) we couldn't match") { showsMissing = true }
            }
        }
    }

    private func link(_ text: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(text).houseText(.row).frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle()) }
            .buttonStyle(PressableRowStyle())
    }

    private func goHome() {
        // An import is an answer to "what are you in the middle of?"
        if StarterModel.shared.isOpen { StarterModel.shared.skip() }
        AppRouter.shared.tab = .home
        dismiss()
    }
}

/// Titles in the file that we couldn't place. Listed, never hidden.
private struct MissingTitles: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    let titles: [String]

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    Text("These have no match in the film and TV database we use. You can look for them in Search under another name.")
                        .houseText(.body).foregroundStyle(theme.muted).padding(.bottom, 12)
                    ForEach(Array(titles.enumerated()), id: \.offset) { _, title in
                        Text(title).houseText(.row).foregroundStyle(theme.ink)
                            .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                            .overlay(alignment: .bottom) { Rectangle().fill(theme.line).frame(height: 1) }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
            }
            .background(theme.ground)
            .navigationTitle("Not matched")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
    }
}
