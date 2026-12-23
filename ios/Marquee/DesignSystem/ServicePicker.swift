import SwiftUI

/// Streaming services, any number of them.
struct ServicePicker: View {
    @Environment(\.marqueeTheme) private var theme
    let chosen: Set<Int>
    let back: Color
    let onChange: (Set<Int>) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 132), spacing: 8)], spacing: 8) {
            ForEach(StreamingProviderOption.allCases) { service in
                let on = chosen.contains(service.rawValue)
                Button {
                    Haptics.tick()
                    onChange(chosen.symmetricDifference([service.rawValue]))
                } label: {
                    HStack(spacing: 10) {
                        CachedAsyncImage(url: AppConfig.posterURL(path: service.logoPath, size: "w92"))
                            .frame(width: 28, height: 28)
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        Text(service.title).houseText(.caption).foregroundStyle(theme.ink).lineLimit(1).minimumScaleFactor(0.8)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 10)
                    .frame(minHeight: 48)
                    .background(back, in: Capsule())
                    .overlay { if on { Capsule().strokeBorder(theme.seat, lineWidth: 2.5) } }
                    .contentShape(Capsule())
                }
                .buttonStyle(PressablePosterStyle())
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}
