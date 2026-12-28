import SwiftUI

struct SwatchesView: View {
    let color: Int?  // nil while a house is showing
    let house: String?
    let onPick: (Int) -> Void
    let onPickHouse: (String) -> Void

    var body: some View {
        VStack(spacing: 9) {
            HStack(spacing: 7) {
                ForEach(Palette.colors.indices, id: \.self) { i in
                    swatch(Palette.colors[i].name, isSelected: i == color, Circle(), size: 18) { onPick(i) } label: {
                        Palette.colors[i].color
                    }
                }
            }
            if !HouseStore.shared.names.isEmpty {
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(32), spacing: 8), count: 5), spacing: 8) {
                    ForEach(HouseStore.shared.names, id: \.self) { name in
                        swatch(
                            HouseStore.title(name), isSelected: color == nil && name == house,
                            RoundedRectangle(cornerRadius: 5, style: .continuous), size: 32
                        ) { onPickHouse(name) } label: {
                            Image(nsImage: HouseStore.shared.emblem(name) ?? NSImage()).resizable()
                        }
                    }
                }
            }
        }
        .padding(8)
        .background(.white.opacity(0.9), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
        .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
        .padding(.top, 6)
        .environment(\.colorScheme, .light)
    }

    private func swatch(
        _ name: String, isSelected: Bool, _ shape: some InsettableShape, size: CGFloat, action: @escaping () -> Void,
        @ViewBuilder label: () -> some View
    ) -> some View {
        Button(action: action) {
            label()
                .frame(width: size, height: size)
                .clipShape(shape)
                .overlay {
                    shape.strokeBorder(Color(nsColor: Theme.ink).opacity(isSelected ? 0.9 : 0.25), lineWidth: isSelected ? 2 : 1)
                }
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .help(name)
        .accessibilityLabel(name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
