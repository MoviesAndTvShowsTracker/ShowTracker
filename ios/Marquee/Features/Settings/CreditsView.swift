import SwiftUI

/// Who we have to thank. TMDB's terms ask for their logo and these words.
struct CreditsView: View {
    @Environment(\.marqueeTheme) private var theme

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                VStack(alignment: .leading, spacing: 12) {
                    Link(destination: AppConfig.tmdbAttributionURL) {
                        Image("TMDBLogo").resizable().scaledToFit().frame(height: 18).accessibilityLabel("TMDB")
                    }
                    words("Titles, pictures and episode dates come from TMDB. Marquee uses the TMDB API but is not endorsed or certified by TMDB.")
                }
                VStack(alignment: .leading, spacing: 8) {
                    heading("JustWatch")
                    words("Where to watch comes from JustWatch, through TMDB.")
                }
                VStack(alignment: .leading, spacing: 8) {
                    heading("Figtree")
                    words(Self.licence)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 40)
        }
        .background(theme.ground)
        .navigationTitle("Credits")
        .navigationBarTitleDisplayMode(.large)
    }

    private func heading(_ text: String) -> some View {
        Text(text).houseText(.section).foregroundStyle(theme.ink).accessibilityAddTraits(.isHeader)
    }

    private func words(_ text: String) -> some View {
        Text(text).houseText(.caption).foregroundStyle(theme.muted).fixedSize(horizontal: false, vertical: true)
    }

    private static let licence = Bundle.main.url(forResource: "OFL", withExtension: "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) }
        // The file breaks its lines at 80 letters; a phone breaks its own.
        .map { $0.split(separator: "\n\n").map { $0.split(separator: "\n").filter { !$0.hasPrefix("---") }.joined(separator: " ") }.joined(separator: "\n\n") }
        ?? "Our typeface, under the SIL Open Font License 1.1."
}
