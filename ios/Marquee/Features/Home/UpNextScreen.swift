import SwiftUI

enum HomeRoute: Hashable { case upNext }

/// Every show on the go, sorted three ways.
struct UpNextScreen: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppRouter.self) private var router
    @AppStorage("upnext.sort") private var sort = UpNextSort.recent
    let model: UpNextModel

    var body: some View {
        let today = Date()
        let rows = sort.apply(model.items)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Up next").houseText(.title).foregroundStyle(theme.ink).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Text("\(rows.count)").houseText(.section).foregroundStyle(theme.muted).monospacedDigit()
                }
                .padding(.horizontal, 20)
                if rows.isEmpty {
                    EmptyState("Nothing on the go.", button: "Find a show") { router.open(.search) }
                } else {
                    sorts
                    ForEach(rows) { item in
                        UpNextRow(item: item, model: model, today: today, wide: false).padding(.horizontal, 20)
                    }
                }
            }
            .padding(.bottom, 80)
            .animation(reduceMotion ? MarqueeMotion.reduced : MarqueeMotion.glide, value: rows.map(\.id))
        }
        .background(theme.ground)
        .toolbarTitleDisplayMode(.inline)
        .undoBar(model)
        .asksWho(model)
    }

    private var sorts: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(UpNextSort.allCases, id: \.self) { item in
                    HouseChip(item.rawValue, on: item == sort) { sort = item }
                }
            }
            .padding(.horizontal, 20)
        }
        .scrollIndicators(.hidden)
        .padding(.vertical, 12)
    }
}
