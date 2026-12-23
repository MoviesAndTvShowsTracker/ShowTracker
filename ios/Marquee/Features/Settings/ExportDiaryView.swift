import SwiftUI

/// Settings → Export your diary: pick a format, prepare the file, share or save it.
struct ExportDiaryView: View {
    @Environment(\.marqueeTheme) private var theme

    private enum Phase: Equatable {
        case idle
        case preparing
        case ready(URL, bytes: Int)
        case failed(String)
    }

    @State private var format: DiaryExportFormat = .csv
    @State private var phase: Phase = .idle

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Every film and episode you've logged, with your dates, ratings and notes. It's made fresh each time and stays on your phone until you share it.")
                    .houseText(.body)
                    .foregroundStyle(theme.muted)
                VStack(spacing: 10) { ForEach(DiaryExportFormat.allCases) { choice($0) } }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 30)
        }
        .safeAreaInset(edge: .bottom) { action.padding(.horizontal, 20).padding(.vertical, 12) }
        .background(theme.ground)
        .navigationTitle("Export")
        .navigationBarTitleDisplayMode(.large)
        .onChange(of: format) { reset() }
        .onDisappear(perform: reset)
        .animation(MarqueeMotion.reduced, value: phase)
    }

    private func choice(_ option: DiaryExportFormat) -> some View {
        let on = option == format
        return Button {
            Haptics.tick()
            format = option
        } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(option.title).houseText(.row).foregroundStyle(theme.ink)
                    Text(option.detail).houseText(.caption).foregroundStyle(theme.muted)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                SeatView(fill: on ? 1 : 0).frame(width: 22)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
            .background(on ? theme.tint : theme.soft, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableRowStyle())
        .disabled(phase == .preparing)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder
    private var action: some View {
        VStack(spacing: 10) {
            switch phase {
            case .ready(let url, let bytes):
                Text("\(url.lastPathComponent), \(DiaryExportFormat.sizeText(bytes: bytes))").houseText(.caption).foregroundStyle(theme.muted)
                ShareLink(item: url) { Text("Share or save it") }.buttonStyle(HousePillStyle(wide: true))
            case .failed(let message):
                Text(message).houseText(.caption).foregroundStyle(theme.ink).multilineTextAlignment(.center)
                Button("Try again") { Task { await prepare() } }.buttonStyle(HousePillStyle(wide: true))
            case .idle, .preparing:
                Button { Task { await prepare() } } label: {
                    ZStack {
                        Text("Make the file").opacity(phase == .preparing ? 0 : 1)
                        if phase == .preparing { ProgressView().tint(theme.onFill) }
                    }
                }
                .buttonStyle(HousePillStyle(wide: true))
                .disabled(phase == .preparing)
            }
        }
    }

    private func prepare() async {
        phase = .preparing
        do {
            let file = try await DiaryService.exportDiary(format)
            phase = .ready(file.url, bytes: file.bytes)
            Haptics.seat()
        } catch {
            phase = .failed("Couldn't prepare your export. \(error.localizedDescription)")
        }
    }

    private func reset() {
        if case .ready(let url, _) = phase { try? FileManager.default.removeItem(at: url) }
        phase = .idle
    }
}
