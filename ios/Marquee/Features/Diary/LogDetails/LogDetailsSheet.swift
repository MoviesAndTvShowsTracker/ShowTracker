import SwiftUI

/// The one sheet for rating, dating and writing about something you watched.
struct LogDetailsSheet: View {
    enum Mode {
        case new, edit
        /// A whole show: just the seats.
        case rate
    }

    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dismiss) private var dismiss

    let subject: LogDetailsSubject
    let mode: Mode
    let start: LogDetailsDraft
    let showsRating: Bool
    let again: (() -> Void)?
    let remove: (() -> Void)?
    let onSave: (LogDetailsDraft) async throws -> Void
    /// Back after a save that failed, with everything still typed.
    private let failed: Bool

    @State private var draft: LogDetailsDraft
    @State private var pickedDate: Date
    @State private var stars: Double
    @State private var calendarOpen: Bool
    @State private var detent: PresentationDetent
    @State private var height: CGFloat = 640
    @State private var asking: Question?
    @FocusState private var noteFocused: Bool

    private enum Question { case leave, remove }

    init(
        subject: LogDetailsSubject,
        mode: Mode,
        initial: LogDetailsDraft = LogDetailsDraft(),
        typed: LogDetailsDraft? = nil,
        showsRating: Bool,
        calendarOpen: Bool = false,
        again: (() -> Void)? = nil,
        remove: (() -> Void)? = nil,
        onSave: @escaping (LogDetailsDraft) async throws -> Void
    ) {
        self.subject = subject
        self.mode = mode
        self.start = initial
        self.showsRating = showsRating
        self.again = again
        self.remove = remove
        self.onSave = onSave
        failed = typed != nil
        let draft = typed ?? initial
        _draft = State(initialValue: draft)
        _stars = State(initialValue: draft.rating ?? 0)
        _calendarOpen = State(initialValue: calendarOpen)
        _detent = State(initialValue: calendarOpen ? .large : .height(640))
        _pickedDate = State(initialValue: draft.day.date())
    }

    private var motion: Animation { reduceMotion ? MarqueeMotion.reduced : MarqueeMotion.settle }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    if showsRating { SeatFan(rating: $stars).padding(.horizontal, 8) }
                    if mode != .rate {
                        day
                        DiaryNoteField(note: $draft.note, focused: $noteFocused)
                    }
                    if failed {
                        Label("That didn't save. Check your connection and have another go.", systemImage: "exclamationmark.circle.fill")
                            .houseText(.caption)
                            .foregroundStyle(theme.ink)
                    }
                    Button(mode == .rate ? "Save" : "Save to diary", action: save)
                        .buttonStyle(HousePillStyle(kind: .fill, wide: true))
                        .disabled(mode == .rate && stars == (start.rating ?? 0))
                        .id("save")
                    if again != nil || remove != nil { extras }
                }
                .padding(.horizontal, 20)
                .padding(.top, 26)
                .padding(.bottom, 10)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tall in
                    guard detent != .large else { return }
                    height = tall
                    detent = .height(tall)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .clipShape(.rect(topLeadingRadius: 36, topTrailingRadius: 36, style: .continuous))
            .scrollDismissesKeyboard(.interactively)
            .presentationDetents([.height(height), .large], selection: $detent)
            .presentationDragIndicator(.visible)
            .presentationBackground(theme.ground)
            .interactiveDismissDisabled(draft.hasNewWriting(since: start))
            .onChange(of: calendarOpen) { _, open in if open { withAnimation(motion) { detent = .large } } }
            .onChange(of: noteFocused) { _, focused in if focused { withAnimation(motion) { detent = .large } } }
            // Keep the note and Save above the keyboard, once it's up and as the note grows.
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in showSave(proxy) }
            .onChange(of: draft.note) { if noteFocused { showSave(proxy) } }
        }
        .onChange(of: draft.day) { _, day in
            if case .custom(let date) = day, !Calendar.current.isDate(date, inSameDayAs: pickedDate) { pickedDate = date }
        }
        .onChange(of: pickedDate) { _, date in draft.day = WatchDay.from(date) }
        .onChange(of: stars) { _, value in draft.rating = value > 0 ? value : nil }
        .alert(asking == .remove ? "Remove this watch?" : "Keep writing?", isPresented: Binding { asking != nil } set: { if !$0 { asking = nil } }, presenting: asking) { question in
            switch question {
            case .leave:
                Button("Keep writing", role: .cancel) {}
                Button("Throw it away", role: .destructive) { dismiss() }
            case .remove:
                Button("Keep it", role: .cancel) {}
                Button("Remove", role: .destructive) {
                    dismiss()
                    remove?()
                }
            }
        } message: { question in
            Text(question == .leave ? "Your note isn't saved yet." : "Its date, rating and note go too.")
        }
    }

    // MARK: - Parts

    private var header: some View {
        HStack(spacing: 14) {
            CachedAsyncImage(url: AppConfig.posterURL(path: subject.posterPath, size: "w185"))
                .frame(width: 44, height: 66)
                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(subject.title).houseText(.section).foregroundStyle(theme.ink).lineLimit(2)
                if let subtitle = subject.subtitle, !subtitle.isEmpty {
                    Text(subtitle).houseText(.caption).foregroundStyle(theme.muted).lineLimit(2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            Button { draft.hasNewWriting(since: start) ? asking = .leave : dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(theme.ink)
                    .frame(width: 44, height: 44)
                    .background(theme.soft, in: Circle())
            }
            .buttonStyle(PressablePosterStyle())
            .accessibilityLabel("Close")
        }
    }

    private var day: some View {
        VStack(alignment: .leading, spacing: 10) {
            WatchDayPills(day: $draft.day, calendarOpen: $calendarOpen)
            if calendarOpen {
                DatePicker("Day watched", selection: $pickedDate, in: ...Date.now, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                    .tint(theme.fill)
                    .padding(8)
                    .background(theme.soft, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .transition(.opacity)
            }
        }
        .animation(motion, value: calendarOpen)
    }

    private var extras: some View {
        HStack(spacing: 10) {
            if let again {
                Button("Watch again") {
                    dismiss()
                    again()
                }
            }
            if remove != nil { Button("Remove") { asking = .remove } }
        }
        .buttonStyle(HousePillStyle(kind: .soft, wide: true))
        .lineLimit(1)
        .minimumScaleFactor(0.8)
    }

    private func showSave(_ proxy: ScrollViewProxy) {
        withAnimation(motion) { proxy.scrollTo("save", anchor: .bottom) }
    }

    // MARK: - Saving

    /// Closes at once. If the save fails, the sheet comes back with everything still typed.
    private func save() {
        var final = draft
        final.note = DiaryNote.trimmed(final.note)
        Haptics.thud()
        dismiss()
        Task {
            do {
                try await onSave(final)
            } catch {
                Haptics.error()
                LogSheetHost.shared.current = LogSheetHost.Shown(sheet: LogDetailsSheet(
                    subject: subject, mode: mode, initial: start, typed: final, showsRating: showsRating,
                    again: again, remove: remove, onSave: onSave
                ))
            }
        }
    }
}

/// The log sheet when no page of its own shows it: from a poster's menu, or back after a failed save.
@MainActor
@Observable
final class LogSheetHost {
    struct Shown: Identifiable {
        let id = UUID()
        let sheet: LogDetailsSheet
    }

    static let shared = LogSheetHost()
    var current: Shown?
}
