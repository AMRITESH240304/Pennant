import SwiftUI

/// Draws the note at any stage: progress 0 is folded, 1 is fully open.
struct BannerView: View, Animatable {
    var progress: Double
    var peek: Double  // 1 while the folded strip is slid out to show the title
    let note: Note
    let reduceMotion: Bool
    let house: House?
    @Bindable var model: NoteViewModel
    var titleFocus: FocusState<Bool>.Binding

    var animatableData: AnimatablePair<Double, Double> {
        get { .init(progress, peek) }
        set { (progress, peek) = (newValue.first, newValue.second) }
    }

    private var ink: Color { Color(nsColor: Theme.ink) }
    private var paper: Color { house.map { Color(nsColor: $0.color) } ?? Palette.color(note.color) }
    private var bodyHeight: CGFloat { Layout.body(isHouse: house != nil) }
    private var unroll: Unroll { Unroll(progress, height: bodyHeight) }
    private var isEditable: Bool { progress == 1 && note.isOpen }
    private var width: CGFloat {
        let folded = note.edge == .top ? Layout.tabHeight : Layout.foldedWidth
        let start = folded + (Layout.peekWidth - folded) * peek
        return start + (Layout.openWidth - start) * unroll.slide
    }
    private var tabHeight: CGFloat {
        guard note.edge == .top else { return Layout.tabHeight }
        return Layout.foldedWidth + (Layout.tabHeight - Layout.foldedWidth) * max(unroll.slide, peek)
    }

    var body: some View {
        VStack(spacing: 0) {
            tab
                .overlay(alignment: .leading) { if isEditable { titleField.transition(.identity) } }
                .overlay(alignment: .trailing) { if isEditable { buttons.transition(.identity) } }
            if isEditable {
                page { editor }
                    .overlay(alignment: .top) { if model.isPickingColor { SwatchesView(color: house == nil ? note.color : nil, house: note.house, onPick: model.pickColor, onPickHouse: model.pickHouse) } }
                    .transition(.identity)  // swap with the rolling cloth, never fade over them
            } else if progress > 0 {
                if reduceMotion {
                    page { picture }.opacity(progress).transition(.identity)
                } else {
                    rollingCloth.transition(.identity)
                }
            }
        }
        .shadow(color: .black.opacity(0.35), radius: 5, y: 3)
    }

    /// Flat where it touches the screen edge, rounded on the free side. The bottom corners
    /// square off early in the unfold to meet the banner.
    private var tabShape: some Shape {
        let top = Layout.corner + (Layout.openCorner - Layout.corner) * unroll.slide
        let bottom = Layout.corner * (1 - unroll.slide)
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
                .transaction { $0.animation = nil }  // at once, not faded
                .frame(width: Layout.titleWidth, alignment: .leading)
            Spacer(minLength: 0)
            Image(systemName: "chevron.up")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(ink.opacity(0.6))
        }
            .padding(.horizontal, 12)
            // Laid out at full width and cropped, so the text doesn't reflow while unfolding.
            .frame(width: Layout.openWidth, height: Layout.tabHeight, alignment: .leading)
            .opacity(max(unroll.slide, peek))
            .frame(width: width, height: tabHeight, alignment: .leading)
            .clipped()
            .background {
                ZStack(alignment: .top) {
                    cloth(below: 0)
                    (house?.isDark == true ? Color.white : .black).opacity(0.10)
                    // The lighter lip where the paper folds over the top.
                    Color.white.opacity(house?.isDark == true ? 0.2 : 0.35).frame(height: tabHeight * 6 / Layout.tabHeight)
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
                    get: { house == nil ? note.color : -1 }, set: { model.pickColor($0) })
                ) {
                    ForEach(Palette.colors.indices, id: \.self) { Text(Palette.colors[$0].name).tag($0) }
                }
                if !HouseStore.shared.names.isEmpty {
                    Picker("House", selection: Binding(
                        get: { house == nil ? "" : note.house ?? "" }, set: { model.pickHouse($0) })
                    ) {
                        ForEach(HouseStore.shared.names, id: \.self) { Text(HouseStore.title($0)).tag($0) }
                    }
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
        LiveEditor(text: $model.text, isHouse: house != nil) { model.window?.textView = $0 }
            // Focus set before the note is on screen is dropped, so wait one pass.
            .onAppear { DispatchQueue.main.async { if note.isEmpty { titleFocus.wrappedValue = true } } }
    }

    private var picture: some View {
        Image(nsImage: NotePicture.of(note.text, isHouse: house != nil, isDark: house?.isDark == true)).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func page(@ViewBuilder _ content: () -> some View) -> some View {
        content()
            .foregroundStyle(ink)
            .padding(.init(top: Layout.margin.height, leading: Layout.margin.width, bottom: Layout.tip(isHouse: house != nil), trailing: Layout.margin.width))
            .frame(width: Layout.openWidth, height: bodyHeight, alignment: .topLeading)
            .frame(width: width, alignment: .leading)
            .background(alignment: .topLeading) { cloth(below: Layout.tabHeight) }
            .overlay(alignment: .topLeading) { drawing }
            .modifier(BannerCut(house: house, edge: note.edge))
    }

    /// The paper, or a house's picture from `below` points down.
    @ViewBuilder private func cloth(below top: CGFloat) -> some View {
        if let house {
            // Laid over nothing, so the picture's size never affects the layout.
            Color.clear.overlay(alignment: .topLeading) { Image(nsImage: house.image).offset(y: -top) }
                .clipped()
                .allowsHitTesting(false)  // clipping hides the rest of the picture but still catches clicks there
        } else {
            paper
        }
    }

    private var drawing: some View {
        DrawingView(strokes: note.strokes, isActive: model.isDrawing && isEditable, height: bodyHeight) {
            model.draw(to: $0, isNewStroke: $1)
        }
        .frame(width: width, alignment: .leading)
        .clipped()
    }

    /// The banner on its way down or up: flat cloth above, the rest wound in a roll below it.
    private var rollingCloth: some View {
        let roll = unroll
        return page { picture }
            .mask(alignment: .top) { Rectangle().frame(height: roll.length) }
            .overlay(alignment: .top) {
                RoundedRectangle(cornerRadius: roll.radius * 0.5, style: .continuous)
                    .fill(paper)
                    .overlay {
                        // The same cloth curling round: it starts in the banner's own colour, so there
                        // is no line where they meet, and only turns a little darker underneath.
                        LinearGradient(
                            stops: [
                                .init(color: .white.opacity(0), location: 0), .init(color: .white.opacity(house?.isDark == true ? 0.07 : 0.22), location: 0.35),
                                .init(color: .black.opacity(0), location: 0.6), .init(color: .black.opacity(0.13), location: 1),
                            ], startPoint: .top, endPoint: .bottom
                        )
                        .clipShape(RoundedRectangle(cornerRadius: roll.radius * 0.5, style: .continuous))
                    }
                    .frame(width: width, height: roll.radius * 2)
                    .offset(y: roll.length - roll.radius)
            }
            .modifier(BannerCut(house: house, edge: note.edge))  // the roll narrows with the banner's point
            .compositingGroup()  // one shadow around both, none between them
            .scaleEffect(y: 1 - 0.03 * roll.tug, anchor: .top)
            .accessibilityHidden(true)
    }
}
