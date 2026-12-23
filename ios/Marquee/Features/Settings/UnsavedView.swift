import SwiftUI

/// Changes the server wouldn't take. They stay here until they save or you let them go.
struct UnsavedView: View {
    @Environment(\.marqueeTheme) private var theme
    @State private var items: [OutboxItem] = []
    @State private var loaded = false
    @State private var trying = false
    @State private var letting: OutboxItem?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                if items.isEmpty {
                    Text(loaded ? "Everything is in your diary." : " ").houseText(.body).foregroundStyle(theme.muted)
                } else {
                    Text("These are safe on your phone, but the server hasn't taken them.").houseText(.body).foregroundStyle(theme.muted)
                    VStack(spacing: 0) {
                        ForEach(items) { item in
                            if item.id != items.first?.id { theme.line.frame(height: 1).padding(.leading, 16) }
                            row(item)
                        }
                    }
                    .background(theme.soft, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                    Button { Task { await tryAgain() } } label: {
                        Text(trying ? "Trying" : "Try again")
                    }
                    .buttonStyle(HousePillStyle(wide: true))
                    .disabled(trying)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 40)
        }
        .background(theme.ground)
        .navigationTitle("Not saved yet")
        .navigationBarTitleDisplayMode(.large)
        .task { await reload() }
        .alert("Let this one go?", isPresented: Binding { letting != nil } set: { if !$0 { letting = nil } }, presenting: letting) { item in
            Button("Let it go", role: .destructive) {
                Task {
                    await Outbox.shared.discard(item.id)
                    Haptics.seat()
                    await reload()
                }
            }
            Button("Keep it", role: .cancel) {}
        } message: { item in
            Text("\(item.name) won't be added to your diary.")
        }
    }

    private func row(_ item: OutboxItem) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).houseText(.row).foregroundStyle(theme.ink)
                Text(item.trouble).houseText(.caption).foregroundStyle(theme.muted)
            }
            Spacer(minLength: 0)
            Button { letting = item } label: {
                Image(systemName: "xmark").font(.subheadline.weight(.bold)).foregroundStyle(theme.ink)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(PressablePosterStyle())
            .accessibilityLabel("Let \(item.name) go")
        }
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .padding(.vertical, 10)
    }

    private func reload() async {
        items = await Outbox.shared.unsaved
        loaded = true
    }

    private func tryAgain() async {
        trying = true
        await Outbox.shared.retry()
        await reload()
        trying = false
        if items.isEmpty { Haptics.thud() } else { Haptics.error() }
    }
}

private extension OutboxItem {
    var name: String { title.prefix(1).uppercased() + title.dropFirst() }

    var trouble: String {
        let day = at.formatted(.dateTime.day().month(.wide))
        return if case .refused(let why) = aside { "\(day). \(why)" } else { "\(day). The server had a problem." }
    }
}
