import SwiftUI

struct BadgesView: View {
    let stats: DashboardStats?

    var body: some View {
        ScrollView { BadgeCabinet(badges: BadgeCatalog.badges(from: stats)).padding(20) }
    }
}
