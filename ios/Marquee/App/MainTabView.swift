import SwiftUI

struct MainTabView: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(AppRouter.self) private var router
    @Namespace private var posterNamespace

    init() {
        // The system tab bar has no SwiftUI way to set its label font.
        if let font = UIFont(name: HouseText.small.fontName(bold: false), size: 11) {
            UITabBarItem.appearance().setTitleTextAttributes([.font: font], for: .normal)
        }
    }

    var body: some View {
        #if DEBUG || PERF
        if UITestingFixtures.startTab == "wall" { WallLab() } else { tabs }
        #else
        tabs
        #endif
    }

    private var tabs: some View {
        TabView(selection: selection) {
            Tab("Home", systemImage: "house.fill", value: .home) {
                stack(.home) { HomeView() }
            }
            Tab("Library", systemImage: "square.grid.2x2.fill", value: .library) {
                stack(.library) {
                    TVLibraryView(initialTab: router.libraryList == .paused ? .stopped : .watching)
                        .id(router.libraryList)
                }
            }
            Tab("Diary", systemImage: "calendar", value: .diary) {
                stack(.diary) { DiaryActivityView() }
            }
            Tab("Search", systemImage: "magnifyingglass", value: .search) {
                stack(.search) { SearchView(focusToken: router.toTop[.search, default: 0]) }
            }
            Tab("You", systemImage: "person.fill", value: .you) {
                stack(.you) { ProfileView() }
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .tint(theme.fill)
        .environment(\.marqueePosterNamespace, posterNamespace)
        .onAppear {
            Haptics.prepare()
            // Don't prompt for push on every lobby open — sync only if already authorized.
            PushRegistration.syncIfAuthorized()
        }
        // Poster badges and long-press menus everywhere read these; keep them current.
        // Cheap when nothing changed (304 / skipped while fresh).
        .task(id: router.tab) {
            async let films: Void = FilmDiaryIndex.shared.refresh()
            async let shows: Void = TVDiaryIndex.shared.refresh()
            _ = await (films, shows)
        }
    }

    private func stack(_ tab: AppTab, @ViewBuilder root: () -> some View) -> some View {
        let path = Binding(
            get: { router.paths[tab] ?? NavigationPath() },
            set: { router.paths[tab] = $0 }
        )
        return NavigationStack(path: path) {
            root().titleDestinations()
        }
    }

    private var selection: Binding<AppTab> {
        Binding(
            get: { router.tab },
            set: { newValue in
                if newValue == router.tab { router.reselect(newValue) } else { router.tab = newValue }
            }
        )
    }
}
