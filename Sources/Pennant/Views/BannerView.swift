import SwiftUI

/// Draws the note at any stage: progress 0 is folded, 1 is fully open.
struct BannerView: View, Animatable {
    var progress: Double
    var peek: Double  // 1 while the folded strip is slid out to show the title
    let note: Note
    let reduceMotion: Bool
    @Bindable var model: NoteViewModel
    var titleFocus: FocusState<Bool>.Binding

    var animatableData: AnimatablePair<Double, Double> {
        get { .init(progress, peek) }
        set { (progress, peek) = (newValue.first, newValue.second) }
    }

    private var ink: Color { Color(nsColor: Theme.ink) }
    private var paper: Color { Palette.color(note.color) }
    private var isEditable: Bool { progress == 1 && note.isOpen }
    private var width: CGFloat {
        let folded = note.edge == .top ? Layout.tabHeight : Layout.foldedWidth
        return folded + max((Layout.openWidth - folded) * progress, (Layout.peekWidth - folded) * peek)
    }
    private var tabHeight: CGFloat {
        guard note.edge == .top else { return Layout.tabHeight }
        return Layout.foldedWidth + (Layout.tabHeight - Layout.foldedWidth) * max(progress, peek)
    }

    var body: some View {
        VStack(spacing: 0) {
            tab
                .overlay(alignment: .leading) { if isEditable { titleField.transition(.identity) } }
                .overlay(alignment: .trailing) { if isEditable { buttons.transition(.identity) } }
            if isEditable {
                page { editor }
                    .overlay(alignment: .top) { if model.isPickingColor { SwatchesView(selected: note.color, onPick: model.pickColor) } }
                    .transition(.identity)  // swap with the strips, never fade over them
            } else if progress > 0 {
                if reduceMotion {
                    page { picture }.opacity(progress).transition(.identity)
                } else {
                    foldedStrips.transition(.identity)
                }
            }
        }
        .shadow(color: .black.opacity(0.35), radius: 5, y: 3)
    }

    /// Flat where it touches the screen edge, rounded on the free side. The bottom corners
    /// square off early in the unfold to meet the banner.
    private var tabShape: some Shape {
        let top = Layout.corner + (Layout.openCorner - Layout.corner) * progress
        let bottom = Layout.corner * max(0, 1 - progress * 4)
        let edge = note.edge
        return UnevenRoundedRectangle(
            topLeadingRadius: edge == .right ? top : 0, bottomLeadingRadius: edge == .left ? 0 : bottom,
            bottomTrailingRadius: edge == .right ? 0 : bottom, topTrailingRadius: edge == .left ? top : 0,
            style: .continuous)
    }

    private var tab: some View {
        HStack(spacing: 0) {
            Text(progress == 0 ? note.displayTitle : note.title.isEmpty ? "Title" : note.title)
                .font(Theme.title)
                .foregroundStyle(ink.opacity(progress > 0 && note.title.isEmpty ? 0.4 : 1))
                .lineLimit(1)
                .opacity(isEditable ? 0 : 1)  // the text field takes over
                .frame(width: Layout.titleWidth, alignment: .leading)
            Spacer(minLength: 0)
            Image(systemName: "chevron.up")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(ink.opacity(0.6))
        }
            .padding(.horizontal, 12)
            // Laid out at full width and cropped, so the text doesn't reflow while unfolding.
            .frame(width: Layout.openWidth, height: Layout.tabHeight, alignment: .leading)
            .opacity(max(progress, peek))
            .frame(width: width, height: tabHeight, alignment: .leading)
            .clipped()
            .background {
                ZStack(alignment: .top) {
                    paper
                    Color.black.opacity(0.10)
                    // The lighter lip where the paper folds over the top.
                    Color.white.opacity(0.35).frame(height: tabHeight * 6 / Layout.tabHeight)
                }
            }
            .clipShape(tabShape)
            .compositingGroup()  // keeps the shadow off the text
            .contentShape(Rectangle())
            .onHover { model.hover($0) }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in model.dragMoved() }
                    .onEnded { _ in model.dragEnded() }
            )
            .contextMenu {
                Picker("Colour", selection: Binding(
                    get: { note.color }, set: { model.pickColor($0) })
                ) {
                    ForEach(Palette.colors.indices, id: \.self) { Text(Palette.colors[$0].name).tag($0) }
                }
                Divider()
                Button("Delete Note", role: .destructive) { model.delete() }
            }
            .accessibilityElement()
            .accessibilityLabel(note.displayTitle)
            .accessibilityValue(note.isOpen ? "Unfolded" : "Folded")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { model.toggle() }
            .accessibilityAction(named: "Delete Note") { model.delete() }
    }

    private var titleField: some View {
        TextField("Title", text: $model.title, prompt: Text("Title").foregroundStyle(ink.opacity(0.4)))
            .textFieldStyle(.plain)
            .font(Theme.title)
            .foregroundStyle(ink)
            .focused(titleFocus)
            .onSubmit { model.focusText() }
            .frame(width: Layout.titleWidth)
            .padding(.leading, 12)
    }

    private var buttons: some View {
        HStack(spacing: 0) {
            if model.isDrawing {
                Button("Undo last stroke", systemImage: "arrow.uturn.backward") { model.undoStroke() }
                    .disabled(note.strokes.isEmpty)
            }
            Button(model.isDrawing ? "Stop drawing" : "Draw", systemImage: model.isDrawing ? "pencil.circle.fill" : "pencil") {
                model.setDrawing(!model.isDrawing)
            }
            Button("Colour", systemImage: "paintpalette") { model.isPickingColor.toggle() }
        }
        .buttonStyle(NoteButtonStyle())
        .padding(.trailing, 28)  // clear of the fold arrow
    }

    private var editor: some View {
        LiveEditor(text: $model.text) { model.window?.textView = $0 }
            // Focus set before the note is on screen is dropped, so wait one pass.
            .onAppear { DispatchQueue.main.async { if note.isEmpty { titleFocus.wrappedValue = true } } }
    }

    private var picture: some View {
        Image(nsImage: NotePicture.of(note.text)).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func page(@ViewBuilder _ content: () -> some View) -> some View {
        content()
            .foregroundStyle(ink)
            .padding(.init(top: Layout.margin.height, leading: Layout.margin.width, bottom: Layout.tip, trailing: Layout.margin.width))
            .frame(width: Layout.openWidth, height: Layout.bodyHeight, alignment: .topLeading)
            .frame(width: width, alignment: .leading)
            .background(paper)
            .overlay(alignment: .topLeading) { drawing }
            .clipShape(PennantShape(edge: note.edge))
    }

    private var drawing: some View {
        DrawingView(strokes: note.strokes, isActive: model.isDrawing && isEditable) {
            model.draw(to: $0, isNewStroke: $1)
        }
        .frame(width: width, alignment: .leading)
        .clipped()
    }

    private var foldedStrips: some View {
        let height = Layout.bodyHeight / CGFloat(Layout.strips)
        let angle = (1 - progress) * .pi / 2
        let squash = max(cos(angle), 0.001)
        return VStack(spacing: 0) {
            ForEach(0..<Layout.strips, id: \.self) { i in
                page { picture }
                    .offset(y: -CGFloat(i) * height)
                    .frame(height: height, alignment: .top)
                    .clipped()
                    .colorMultiply(Color(white: 1 - sin(angle) * (i.isMultiple(of: 2) ? 0.45 : 0.15)))
                    .scaleEffect(y: squash, anchor: .top)
                    .frame(height: height * squash, alignment: .top)
            }
        }
        .accessibilityHidden(true)
    }
}
