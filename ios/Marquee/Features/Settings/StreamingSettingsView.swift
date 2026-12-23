import SwiftUI

/// What you pay for, and where you are.
struct StreamingSettingsView: View {
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.marqueeTheme) private var theme

    private static let regions = ["US", "CA", "GB", "AU", "IN", "DE", "FR", "BR", "JP", "KR", "MX", "AE"]

    var body: some View {
        @Bindable var preferences = preferences
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Pick what you pay for. Search and film pages show these first.").houseText(.body).foregroundStyle(theme.muted)
                    ServicePicker(chosen: preferences.preferredProviderIds, back: theme.soft) { preferences.preferredProviderIds = $0 }
                }
                SettingsGroup(title: "Where you are") {
                    Menu {
                        Picker("Region", selection: $preferences.watchRegionCode) {
                            Text("Same as phone").tag(String?.none)
                            ForEach(Self.regions, id: \.self) { Text(WatchProviderService.regionDisplayName($0)).tag(String?.some($0)) }
                        }
                    } label: {
                        SettingsRow("Region", "globe", value: WatchProviderService.regionDisplayName(preferences.resolvedWatchRegion))
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 40)
        }
        .background(theme.ground)
        .navigationTitle("Services")
        .navigationBarTitleDisplayMode(.large)
    }
}
