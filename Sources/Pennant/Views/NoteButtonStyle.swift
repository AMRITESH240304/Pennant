import SwiftUI

struct NoteButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(.iconOnly)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Color(nsColor: Theme.ink).opacity(configuration.isPressed ? 1 : isEnabled ? 0.65 : 0.25))
            .frame(width: 22, height: Layout.tabHeight)
            .contentShape(Rectangle())
    }
}
