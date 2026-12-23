import SwiftUI

/// Services and decade. The button says how many titles you'd get before you commit.
struct BrowseFiltersSheet: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.dismiss) private var dismiss
    @State var query: BrowseQuery
    /// The services saved on Search, offered in one tap.
    let mine: Set<Int>
    let apply: (BrowseQuery) -> Void
    @State private var count: Int?

    private static let decades = [2020, 2010, 2000, 1990, 1980, 1970, 1960]

    private var button: String {
        guard let count else { return "Show titles" }
        return count == 0 ? "Nothing fits" : "Show \(count.formatted()) \(query.kind == .movie ? (count == 1 ? "film" : "films") : (count == 1 ? "show" : "shows"))"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Filters").houseText(.heading).foregroundStyle(theme.ink).accessibilityAddTraits(.isHeader)
                    Spacer()
                    if !query.providerIds.isEmpty || query.years != nil {
                        Button("Clear") {
                            query.providerIds = []
                            query.years = nil
                        }
                        .houseText(.row)
                        .foregroundStyle(theme.fill)
                        .frame(minHeight: 44)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 20)
                HStack {
                    ShelfHeader(title: "Services")
                    Spacer()
                    if !mine.isEmpty, query.providerIds != mine {
                        Button("Use mine") { query.providerIds = mine }
                            .houseText(.row).foregroundStyle(theme.fill).frame(minHeight: 44).padding(.trailing, 20).padding(.top, 16)
                    }
                }
                ServicePicker(chosen: query.providerIds, back: theme.soft) { query.providerIds = $0 }.padding(.horizontal, 20)
                Text("Where to watch comes from JustWatch.").houseText(.small).foregroundStyle(theme.muted).padding(.horizontal, 20).padding(.top, 10)
                ShelfHeader(title: "Decade")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 8)], alignment: .leading, spacing: 8) {
                    ForEach(Self.decades, id: \.self) { start in
                        let on = query.years?.lowerBound == start
                        Button {
                            Haptics.tick()
                            query.years = on ? nil : start...(start + 9)
                        } label: {
                            Text("\(String(start))s")
                                .houseText(.caption)
                                .foregroundStyle(on ? theme.onFill : theme.ink)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(on ? theme.fill : theme.soft, in: Capsule())
                        }
                        .buttonStyle(PressablePosterStyle())
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 20)
            }
            .padding(.bottom, 24)
        }
        .safeAreaInset(edge: .bottom) {
            Button(button) {
                apply(query)
                dismiss()
            }
            .buttonStyle(HousePillStyle(wide: true))
            .disabled(count == 0)
            .contentTransition(.numericText())
            .animation(MarqueeMotion.reduced, value: count)
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .background(theme.ground)
        }
        .background(theme.ground)
        .presentationDetents([.fraction(0.72), .large])
        .presentationBackground(theme.ground)
        .task(id: query) {
            count = nil
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled, let page = try? await TMDBService.titles(query.request), !Task.isCancelled else { return }
            count = page.total_results
        }
    }
}
