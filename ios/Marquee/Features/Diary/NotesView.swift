import SwiftUI

/// Everything you've written, newest first.
struct NotesView: View {
    @Environment(\.marqueeTheme) private var theme
    let segments: HouseSegments<Bool>
    @State private var query = ""
    @State private var notes: [DiaryNoteEntry] = ResponseCache.load([DiaryNoteEntry].self, key: cacheKey, maxAge: .infinity) ?? []
    @State private var loading = true
    @State private var error: String?

    private static let cacheKey = "notes"

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("Your notes").houseText(.title).foregroundStyle(theme.ink).accessibilityAddTraits(.isHeader)
                Spacer()
                if query.isEmpty, !notes.isEmpty {
                    Text(notes.count.formatted()).houseText(.section).foregroundStyle(theme.muted).accessibilityLabel("\(notes.count) notes")
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .frame(minHeight: 52)
            segments.padding(.horizontal, 20).padding(.vertical, 8)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if !notes.isEmpty || !query.isEmpty {
                        HouseField(prompt: "Search what you wrote", text: $query).padding(.horizontal, 20)
                    }
                    content
                }
                .padding(.bottom, 32)
            }
            .scrollDismissesKeyboard(.immediately)
            .scrollsToTop(on: .diary)
            .refreshable { await load() }
        }
        .task(id: query) {
            // Wait for typing to pause before searching.
            if !query.isEmpty { try? await Task.sleep(for: .milliseconds(300)) }
            guard !Task.isCancelled else { return }
            await load()
        }
    }

    @ViewBuilder
    private var content: some View {
        switch ScreenState.resolve(hasData: !notes.isEmpty, loading: loading, waited: 0, error: error) {
        case .waiting:
            VStack(alignment: .leading, spacing: 20) {
                ForEach(0..<4, id: \.self) { _ in
                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(theme.soft).frame(height: 96)
                }
                SlowServerLine()
            }
            .padding(20)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Loading")
        case .failed(let message):
            ErrorStateView(message: message) { Task { await load() } }
        case .ready where notes.isEmpty:
            if query.isEmpty {
                EmptyState("Write a line next time you log something.")
            } else {
                Text("No note says that. Try one word from it.").houseText(.body).foregroundStyle(theme.muted).padding(20)
            }
        case .ready, .stale:
            if error != nil { StaleLine(text: "Couldn't refresh. Pull to try again.").padding(.top, 12) }
            ForEach(notes) { NoteRow(note: $0) }
        }
    }

    private func load() async {
        if UITestingFixtures.isEnabled { loading = false; return }
        do {
            let found = try await DiaryService.notes(query: query)
            guard !Task.isCancelled else { return }
            notes = found
            error = nil
            if query.isEmpty { ResponseCache.store(found, key: Self.cacheKey) }
        } catch is CancellationError {
            return
        } catch {
            if Task.isCancelled { return }
            self.error = error.localizedDescription
        }
        loading = false
    }
}

private struct NoteRow: View {
    @Environment(\.marqueeTheme) private var theme
    let note: DiaryNoteEntry

    var body: some View {
        if let id = Int(note.mediaId) {
            NavigationLink(value: note.isFilm ? TitleRoute.film(id) : .show(id)) { label }
                .buttonStyle(PressableRowStyle())
        } else {
            label
        }
    }

    private var label: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(note.note)
                .houseText(.heading)
                .foregroundStyle(theme.ink)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 14) {
                CachedAsyncImage(url: AppConfig.posterURL(path: note.posterPath, size: "w154"))
                    .frame(width: 44, height: 66)
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(note.title).houseText(.row).foregroundStyle(theme.ink)
                    if let line = note.subtitle, !line.isEmpty { Text(line).houseText(.caption).foregroundStyle(theme.muted) }
                    if let date = note.date { Text(day(date)).houseText(.caption).foregroundStyle(theme.muted) }
                }
                .lineLimit(1)
                Spacer(minLength: 0)
                if note.stars > 0 { SeatRow(rating: note.stars) }
            }
        }
        .padding(.vertical, 18)
        .overlay(alignment: .bottom) { theme.line.frame(height: 1) }
        .padding(.horizontal, 20)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func day(_ date: Date) -> String {
        let thisYear = Calendar.current.isDate(date, equalTo: .now, toGranularity: .year)
        return date.formatted(thisYear ? .dateTime.day().month(.wide) : .dateTime.day().month(.wide).year())
    }
}
