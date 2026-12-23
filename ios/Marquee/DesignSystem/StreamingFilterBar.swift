import SwiftUI

/// JustWatch-style WatchBar: icon tiles, not finicky text capsules.
struct StreamingFilterBar: View {
    @Environment(\.marqueeTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var selected: Set<Int>
    var showLabels: Bool = false

    private let iconSize: CGFloat = 40

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                anyServiceButton
                ForEach(StreamingProviderOption.allCases) { option in
                    providerButton(option)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 2)
        }
        .accessibilityElement(children: .contain)
    }

    private var anyServiceButton: some View {
        let isOn = selected.isEmpty
        return Button {
            selected.removeAll()
            Haptics.light()
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(isOn ? theme.olive : theme.surfaceElevated)
                    Image(systemName: "square.grid.2x2.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(isOn ? theme.onAccent : theme.olive)
                }
                .frame(width: iconSize, height: iconSize)
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(isOn ? theme.olive : theme.border, lineWidth: isOn ? 2 : 1)
                }
                .shadow(color: isOn ? theme.olive.opacity(0.22) : .clear, radius: 6, y: 2)

                if showLabels {
                    Text("All")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(isOn ? theme.ink : theme.inkMuted)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Any service")
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .animation(reduceMotion ? nil : MarqueeMotion.micro, value: isOn)
    }

    private func providerButton(_ option: StreamingProviderOption) -> some View {
        let isOn = selected.contains(option.rawValue)
        return Button {
            if isOn {
                selected.remove(option.rawValue)
            } else {
                selected.insert(option.rawValue)
            }
            Haptics.light()
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    CachedAsyncImage(
                        url: AppConfig.posterURL(path: option.logoPath, size: "w92"),
                        contentMode: .fill
                    )
                    .frame(width: iconSize, height: iconSize)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .opacity(isOn || selected.isEmpty ? 1 : 0.42)
                    .saturation(isOn || selected.isEmpty ? 1 : 0.35)

                    if isOn {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(theme.olive, lineWidth: 2.5)
                        VStack {
                            HStack {
                                Spacer(minLength: 0)
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 14))
                                    .symbolRenderingMode(.palette)
                                    .foregroundStyle(theme.ground, theme.olive)
                                    .offset(x: 4, y: -4)
                            }
                            Spacer(minLength: 0)
                        }
                    } else {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(theme.border.opacity(0.7), lineWidth: 1)
                    }
                }
                .frame(width: iconSize, height: iconSize)
                .shadow(color: isOn ? theme.olive.opacity(0.2) : .clear, radius: 6, y: 2)
                .scaleEffect(isOn ? 1.04 : 1)

                if showLabels {
                    Text(option.title)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(isOn ? theme.ink : theme.inkMuted)
                        .lineLimit(1)
                        .frame(width: iconSize + 8)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(option.title)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .animation(reduceMotion ? nil : MarqueeMotion.micro, value: isOn)
        .animation(reduceMotion ? nil : MarqueeMotion.micro, value: selected.isEmpty)
    }
}
