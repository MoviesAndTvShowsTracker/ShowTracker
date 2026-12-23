import SwiftUI

enum AppTab: String {
    case home, library, diary, search, you
}

/// A title's page, pushed by value so a link can put it on any tab.
enum TitleRoute: Hashable {
    case show(Int), film(Int)
}

/// Which tab is showing and what is open on each.
@MainActor
@Observable
final class AppRouter {
    /// Shared so an alert tapped before the first screen exists still lands.
    static let shared = AppRouter()

    var tab = UITestingFixtures.startTab.map { AppTab(rawValue: ["stats", "badges"].contains($0) ? "you" : $0) ?? .home } ?? .home
    var paths: [AppTab: NavigationPath] = [:]
    /// The list a link asked Library for.
    var libraryList: LibraryList?
    /// Diary shows Notes instead of the calendar.
    var diaryNotes = false
    /// You opens Stats as soon as it can.
    var stats = false
    /// The code from an invite link, kept until there's a screen to answer it on.
    var invite: String?
    /// Goes up by one each time a tab should scroll to its top.
    private(set) var toTop: [AppTab: Int] = [:]

    func open(_ link: DeepLink) {
        switch link {
        case .home: show(.home)
        case .library(let list):
            libraryList = list
            show(.library)
        case .diary: show(.diary)
        case .search: show(.search)
        case .you: show(.you)
        case .stats:
            stats = true
            show(.you)
        case .with(let code): invite = code
        case .show(let id): show(.library, NavigationPath([TitleRoute.show(id)]))
        case .film(let id): show(.library, NavigationPath([TitleRoute.film(id)]))
        }
    }

    /// The tab you're on, tapped again: back to its first screen, then up to the top.
    func reselect(_ tab: AppTab) {
        if paths[tab, default: NavigationPath()].isEmpty {
            toTop[tab, default: 0] += 1
        } else {
            paths[tab] = NavigationPath()
        }
    }

    /// The next account starts at Home with nothing open.
    func reset() {
        tab = .home
        paths = [:]
        libraryList = nil
        diaryNotes = false
        stats = false
        invite = nil
    }

    private func show(_ tab: AppTab, _ path: NavigationPath = NavigationPath()) {
        paths[tab] = path
        self.tab = tab
    }
}

extension View {
    /// Scrolls to the top when this tab is tapped again.
    func scrollsToTop(on tab: AppTab) -> some View {
        modifier(ScrollToTop(tab: tab))
    }

    func titleDestinations() -> some View {
        navigationDestination(for: TitleRoute.self) { route in
            switch route {
            case .show(let id): TVDetailView(tvId: id)
            case .film(let id): MovieDetailView(movieId: id)
            }
        }
    }
}

private struct ScrollToTop: ViewModifier {
    @Environment(AppRouter.self) private var router: AppRouter?
    @State private var position = ScrollPosition()
    let tab: AppTab

    func body(content: Content) -> some View {
        content
            .scrollPosition($position)
            .onChange(of: router?.toTop[tab]) {
                withAnimation(MarqueeMotion.glide) { position.scrollTo(edge: .top) }
            }
    }
}
