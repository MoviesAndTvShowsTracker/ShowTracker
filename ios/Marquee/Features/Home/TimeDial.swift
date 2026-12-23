import SwiftUI

/// How long have you got? Slide it, or tap anywhere along it.
struct TimeDial: View {
    @Binding var minutes: Int

    var body: some View {
        HouseDial(value: $minutes, range: TonightPicker.range, step: TonightPicker.step, label: "Time you have", spoken: TonightPicker.label)
    }
}

#Preview {
    @Previewable @State var minutes = 60
    TimeDial(minutes: $minutes).padding().marqueeTheme()
}
