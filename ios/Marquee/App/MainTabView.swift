import SwiftUI

struct MainTabView: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(AppRouter.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var posterNamespace
    private let starter = StarterModel.shared

    init() {
        // The system tab bar has no SwiftUI way to set its label font.
        if let font = UIFont(name: HouseText.small.fontName(bold: false), size: 11) {
            UITabBarItem.appearance().setTitleTextAttributes([.font: font], for: .normal)
        }
    }

    var body: some View {
        #if DEBUG || PERF
        if UITestingFixtures.startTab == "wall" { WallLab() } else if UITestingFixtures.startTab == "import" { ImportView(model: UITestingFixtures.importModel) } else if UITestingFixtures.startTab == "bring" { ImportView(model: UITestingFixtures.importStart, path: [UITestingFixtures.importFrom].compactMap(\.self)) } else { house }
        #else
        house
        #endif
    }

    /// Day one sits over the tabs. When it's done the lights go down and Home is already there.
    private var house: some View {
        ZStack {
            tabs.accessibilityHidden(starter.isOpen)
            if starter.isOpen {
                StarterFlow(model: starter)
                    .transition(reduceMotion ? .opacity : .asymmetric(insertion: .opacity, removal: .opacity.combined(with: .scale(scale: 1.06))))
                    .zIndex(1)
            }
        }
        .animation(reduceMotion ? MarqueeMotion.reduced : MarqueeMotion.lights, value: starter.isOpen)
        // An invite waits until day one is out of the way.
        .sheet(item: Binding { starter.isOpen ? nil : router.invite.map(OpenInvite.init) } set: { if $0 == nil { router.invite = nil } }) {
            AcceptSheet(code: $0.id)
        }
        .task {
            if UITestingFixtures.startTab == "starter" { starter.open() } else if !UITestingFixtures.isEnabled { starter.resume() }
        }
    }

    private var tabs: some View {
        TabView(selection: selection) {
            Tab("Home", systemImage: "house.fill", value: .home) {
                stack(.home) { HomeView() }
            }
            Tab("Library", systemImage: "square.grid.2x2.fill", value: .library) {
                stack(.library) {
                    LibraryView(list: router.libraryList)
                        .id(router.libraryList)
                }
            }
            Tab("Diary", systemImage: "calendar", value: .diary) {
                stack(.diary) { DiaryView() }
            }
            Tab("Search", systemImage: "magnifyingglass", value: .search) {
                stack(.search) { SearchView() }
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
            async let pair: Void = PairStore.shared.refreshIfStale()
            await LibraryStore.shared.refresh()
            await pair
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

/// An invite link someone tapped, by its code.
private struct OpenInvite: Identifiable { let id: String }
