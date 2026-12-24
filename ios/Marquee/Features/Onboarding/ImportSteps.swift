import SwiftUI

/// How to get your file out of one app, and what comes with it.
struct ImportSteps: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.openURL) private var openURL
    let source: ImportSource
    let choose: () -> Void
    /// They've been to the website, so the file comes next.
    @State private var visited = false

    var body: some View {
        ImportPage {
            Text("From \(source.name)").houseText(.title).accessibilityAddTraits(.isHeader)
            ForEach(Array(source.steps.enumerated()), id: \.offset) { n, step in
                HStack(alignment: .firstTextBaseline, spacing: 16) {
                    Text((n + 1).formatted()).houseText(.heading).monospacedDigit().frame(minWidth: 20, alignment: .leading)
                    Text(step).houseText(.body).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
            Text(source.note)
                .houseText(.caption)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .top) { RoomColours.of(scheme).ink.opacity(0.16).frame(height: 1) }
        } buttons: {
            if let page = source.page, !visited {
                Button("Open \(source.name)") { open(page) }.buttonStyle(HousePillStyle(wide: true)).accessibilityHint("Opens the website")
                second("I already have the file", action: choose)
            } else {
                Button("Choose the file", action: choose).buttonStyle(HousePillStyle(wide: true))
                if let page = source.page { second("Open \(source.name) again") { open(page) } }
            }
        }
    }

    private func open(_ page: URL) {
        openURL(page)
        visited = true
    }

    private func second(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).houseText(.row).multilineTextAlignment(.center).frame(maxWidth: .infinity, minHeight: 48).contentShape(Rectangle())
        }
        .buttonStyle(PressableRowStyle())
    }
}
