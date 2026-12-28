import SwiftUI

struct SwatchesView: View {
    let selected: Int
    let onPick: (Int) -> Void

    var body: some View {
        HStack(spacing: 7) {
            ForEach(Palette.colors.indices, id: \.self) { i in
                Button { onPick(i) } label: {
                    Circle().fill(Palette.colors[i].color)
                        .overlay {
                            Circle().strokeBorder(
                                Color(nsColor: Theme.ink).opacity(i == selected ? 0.9 : 0.25), lineWidth: i == selected ? 2 : 1)
                        }
                        .frame(width: 18, height: 18)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Palette.colors[i].name)
                .accessibilityAddTraits(i == selected ? .isSelected : [])
            }
        }
        .padding(8)
        .background(.white.opacity(0.9), in: Capsule())
        .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
        .padding(.top, 6)
    }
}
