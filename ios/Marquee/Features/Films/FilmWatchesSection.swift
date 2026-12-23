import SwiftUI

/// "You've seen it twice": every dated watch, newest first. Tap one to change it.
struct FilmWatches: View {
    @Environment(\.marqueeTheme) private var theme
    let count: Int
    let plays: [FilmPlay]
    let edit: (FilmPlay) -> Void
    @State private var all = false
    private let short = 4

    var body: some View {
        if let title = FilmPageLogic.seenTitle(count) {
            VStack(alignment: .leading, spacing: 4) {
                SectionKicker(text: title)
                ForEach(all ? plays : Array(plays.prefix(short))) { play in
                    row(play)
                }
                if plays.count > short, !all {
                    Button("Show all \(plays.count)") { withAnimation(MarqueeMotion.settle) { all = true } }
                        .buttonStyle(HousePillStyle(kind: .soft))
                        .padding(.top, 10)
                }
            }
            .animation(MarqueeMotion.settle, value: plays)
        }
    }

    private func row(_ play: FilmPlay) -> some View {
        Button { edit(play) } label: {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Self.day(play.date)).houseText(.row).foregroundStyle(theme.ink)
                    Text(play.noteText ?? (play.isRewatch == true ? "Add a note" : "First time"))
                        .houseText(.caption)
                        .foregroundStyle(theme.muted)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if play.stars > 0 {
                    SeatRow(rating: play.stars)
                } else {
                    Text("Rate it").houseText(.row).foregroundStyle(theme.fill)
                }
            }
            .padding(.vertical, 10)
            .overlay(alignment: .bottom) { Rectangle().fill(theme.line).frame(height: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens what you logged")
    }

    /// The day where you are, not where the server is.
    static func day(_ date: Date?) -> String {
        guard let date else { return "Before Marquee" }
        if Calendar.current.isDateInToday(date) { return "Today" }
        if Calendar.current.isDateInYesterday(date) { return "Yesterday" }
        return date.formatted(.dateTime.day().month(.wide).year())
    }
}
