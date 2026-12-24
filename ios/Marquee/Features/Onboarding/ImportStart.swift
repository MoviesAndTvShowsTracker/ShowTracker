import SwiftUI

/// "Where is it now?" The room waits, empty, over the apps you could be coming from.
struct ImportStart: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Binding var path: [ImportSource]
    let choose: () -> Void
    let close: () -> Void

    var body: some View {
        NavigationStack(path: $path) {
            ImportPage {
                VStack(alignment: .leading, spacing: 0) {
                    if !typeSize.isAccessibilitySize {
                        // Seen from the front: the back rows run off the top of the screen.
                        Color.clear.frame(height: 172).overlay(alignment: .bottom) {
                            AuditoriumView(lit: 0).padding(.horizontal, -54).fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.bottom, 24)
                    }
                    Text("Bring your history").houseText(.title).accessibilityAddTraits(.isHeader)
                    Text("Where is it now?").houseText(.body).padding(.top, 6).padding(.bottom, 8)
                    ForEach(ImportSource.allCases) { source in
                        if source != ImportSource.allCases.first { RoomColours.of(scheme).ink.opacity(0.16).frame(height: 1) }
                        NavigationLink(value: source) { ImportSourceRow(source: source) }.buttonStyle(PressableRowStyle())
                    }
                }
            } buttons: {
                Button("I already have the file", action: choose).buttonStyle(HousePillStyle(wide: true))
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark", action: close) } }
            .navigationDestination(for: ImportSource.self) { ImportSteps(source: $0, choose: choose) }
        }
        .tint(RoomColours.of(scheme).ink)
    }
}

private struct ImportSourceRow: View {
    let source: ImportSource

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(source.name).houseText(.section)
                Text(source.brings).houseText(.caption)
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.forward").font(.footnote.weight(.bold)).accessibilityHidden(true)
        }
        .padding(.vertical, 11)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
