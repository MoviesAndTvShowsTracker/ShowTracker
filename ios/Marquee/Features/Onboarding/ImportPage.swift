import SwiftUI

/// A page in the room's colours with its buttons at the bottom. At the largest text sizes the
/// buttons come after the words instead, so they never cover them.
struct ImportPage<Content: View, Buttons: View>: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @ViewBuilder let content: Content
    @ViewBuilder let buttons: Buttons

    var body: some View {
        let colours = RoomColours.of(scheme)
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                content
                if typeSize.isAccessibilitySize { VStack(spacing: 4) { buttons } }
            }
            .frame(maxWidth: 520, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !typeSize.isAccessibilitySize {
                VStack(spacing: 4) { buttons }
                    .frame(maxWidth: 520)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity)
                    .background(colours.ground)
            }
        }
        .foregroundStyle(colours.ink)
        .background(colours.ground.ignoresSafeArea())
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
    }
}
