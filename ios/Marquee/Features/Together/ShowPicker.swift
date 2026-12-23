import SwiftUI

/// Switches for the shows you could share. A long list starts short and can be searched.
struct ShowPicker: View {
    @Environment(\.marqueeTheme) private var theme
    let shows: [PairShow]
    @Binding var chosen: Set<String>
    let detail: (PairShow) -> String
    @State private var search = ""

    private static let few = 12

    var body: some View {
        let found = Self.find(search, in: shows)
        VStack(alignment: .leading, spacing: 0) {
            if shows.count > Self.few {
                HouseTextField(title: "Find a show", text: $search).padding(.bottom, 10)
            }
            if found.isEmpty {
                Text("No show by that name in your diary.").houseText(.body).foregroundStyle(theme.muted).padding(.vertical, 14)
            }
            ForEach(found) { show in
                ShareRow(show: show, detail: detail(show), on: Binding { chosen.contains(show.tvId) } set: { on in
                    if on { chosen.insert(show.tvId) } else { chosen.remove(show.tvId) }
                })
            }
        }
        // The sheet keeps its height while you type.
        .frame(minHeight: shows.count > Self.few ? 520 : 0, alignment: .top)
        .padding(.top, 14)
    }

    static func find(_ search: String, in shows: [PairShow]) -> [PairShow] {
        let words = search.trimmingCharacters(in: .whitespaces)
        return Array((words.isEmpty ? shows : shows.filter { $0.title.localizedStandardContains(words) }).prefix(few))
    }
}
