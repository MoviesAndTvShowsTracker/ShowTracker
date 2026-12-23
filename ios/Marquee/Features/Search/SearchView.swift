import SwiftUI

/// What else is there? Discovery until you type, then results.
struct SearchView: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppRouter.self) private var router
    @State private var model = SearchModel()
    @State private var editing = false
    @State private var type = LibraryType.all
    @State private var viewed = RecentlyViewed.load()
    @State private var recent = UserDefaults.standard.stringArray(forKey: Self.recentKey) ?? []

    private static let recentKey = "recentSearches"

    private var typed: Bool { !model.words.isEmpty }
    private var active: Bool { editing || typed }

    var body: some View {
        VStack(spacing: 0) {
            if !active {
                Text("Search")
                    .houseText(.title)
                    .foregroundStyle(theme.ink)
                    .accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                    .padding(.top, 8)
                    .transition(.opacity)
            }
            HStack(spacing: 14) {
                HouseField(prompt: "Films, shows and people", text: $model.query, editing: $editing)
                if active {
                    Button("Cancel") {
                        model.query = ""
                        editing = false
                    }
                    .houseText(.row)
                    .foregroundStyle(theme.fill)
                    .frame(minHeight: 44)
                    .fixedSize()
                    .transition(.move(edge: .trailing).combined(with: .opacity))
                }
            }
            .padding(.vertical, 8)
            content
        }
        .padding(.horizontal, 20)
        .background(theme.ground)
        .toolbarVisibility(.hidden, for: .navigationBar)
        .animation(reduceMotion ? MarqueeMotion.reduced : MarqueeMotion.settle, value: active)
        .task(id: model.query) { await model.search() }
        .task { await LibraryStore.shared.refresh() }
        .onChange(of: router.toTop[.search]) { editing = true }
        // Settings can clear both of these.
        .onAppear {
            viewed = RecentlyViewed.load()
            recent = UserDefaults.standard.stringArray(forKey: Self.recentKey) ?? []
        }
    }

    /// Discovery stays underneath, so Cancel brings you back to where you were.
    private var content: some View {
        let covered = typed || (editing && !recent.isEmpty)
        return ZStack(alignment: .top) {
            DiscoverView(type: $type, viewed: $viewed)
                .opacity(covered ? 0 : 1)
                .allowsHitTesting(!covered)
                .accessibilityHidden(covered)
            if typed {
                SearchResultsView(model: model, onOpen: remember)
            } else if covered {
                recents
            }
        }
        // Posters fade out under the field instead of being cut off.
        .overlay(alignment: .top) {
            LinearGradient(colors: [theme.ground, theme.ground.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 14).allowsHitTesting(false)
        }
        .padding(.horizontal, -20)
    }

    private var recents: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Recent searches").houseText(.section).foregroundStyle(theme.ink).accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button("Clear") { keepRecent([]) }
                        .houseText(.row)
                        .foregroundStyle(theme.fill)
                        .frame(minHeight: 44)
                        .accessibilityLabel("Clear recent searches")
                }
                ForEach(recent, id: \.self) { words in
                    Button { model.query = words } label: {
                        Text(words)
                            .houseText(.row)
                            .foregroundStyle(theme.ink)
                            .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
        }
        .scrollDismissesKeyboard(.immediately)
    }

    /// Words are kept once they led somewhere, not on every pause.
    private func remember(_ item: MediaItem) {
        keepRecent(Array(([model.words] + recent.filter { $0 != model.words }).prefix(8)))
        guard !item.isPerson else { return }
        let entry = RecentlyViewed(id: item.id, kind: item.kind == .tv ? "tv" : "movie", title: item.displayTitle, poster: item.poster_path)
        viewed = Array(([entry] + viewed.filter { $0 != entry }).prefix(12))
        RecentlyViewed.save(viewed)
    }

    private func keepRecent(_ words: [String]) {
        recent = words
        UserDefaults.standard.set(words, forKey: Self.recentKey)
    }
}
