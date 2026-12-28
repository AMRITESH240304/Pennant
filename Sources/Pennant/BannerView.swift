import SwiftUI

enum Layout {
    static let tabHeight: CGFloat = 34
    static let foldedWidth: CGFloat = 8  // ends before a window's red close button
    static let corner: CGFloat = 6
    static let openCorner: CGFloat = 12
    static let openWidth: CGFloat = 230
    static let peekWidth: CGFloat = 150
    static let titleWidth: CGFloat = 130  // leaves room for the buttons, and for the arrow to click and drag
    static let bodyHeight: CGFloat = 270
    static let tip: CGFloat = 44
    static let shadow: CGFloat = 14  // room for the shadow on the inner side and below

    static let folded = CGSize(width: foldedWidth + shadow, height: tabHeight + shadow)
    static let peek = CGSize(width: peekWidth + shadow, height: folded.height)
    static let open = CGSize(width: openWidth + shadow, height: tabHeight + bodyHeight + shadow)
}

let palette: [(name: String, color: Color)] = [
    ("Yellow", Color(red: 0.96, green: 0.90, blue: 0.45)),
    ("Coral", Color(red: 1.00, green: 0.56, blue: 0.43)),
    ("Blue", Color(red: 0.70, green: 0.86, blue: 0.95)),
    ("Pink", Color(red: 0.96, green: 0.65, blue: 0.80)),
    ("Green", Color(red: 0.71, green: 0.88, blue: 0.62)),
]

private let ink = Color(white: 0.12)
private let handwriting = Font.custom("Noteworthy-Bold", size: 15)

/// The banner's body: straight on the screen-edge side, rounded where the inner side meets the point.
struct Pennant: Shape {
    let edge: Edge

    func path(in r: CGRect) -> Path {
        let outer = edge == .left ? r.minX : r.maxX
        let inner = edge == .left ? r.maxX : r.minX
        let shoulder = r.maxY - Layout.tip
        let point = CGPoint(x: r.midX, y: r.maxY)
        return Path { p in
            p.move(to: CGPoint(x: outer, y: r.minY))
            p.addLine(to: CGPoint(x: inner, y: r.minY))
            p.addArc(tangent1End: CGPoint(x: inner, y: shoulder), tangent2End: point, radius: Layout.openCorner)
            p.addLine(to: point)
            p.addLine(to: CGPoint(x: outer, y: shoulder))
            p.closeSubpath()
        }
    }
}

enum Field { case title, text }

struct NoteView: View {
    let store: NoteStore
    let controller: PanelController
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var focus: Field?

    var body: some View {
        if let note = store.note(controller.id) {
            Banner(
                progress: note.isOpen ? 1 : 0, peek: controller.isPeeking ? 1 : 0, note: note, reduceMotion: reduceMotion,
                title: binding(\.title), text: binding(\.text),
                strokes: binding(\.strokes), isDrawing: Bindable(controller).isDrawing, focus: $focus,
                controller: controller
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity,
                   alignment: note.edge == .left ? .topLeading : .topTrailing)
            .environment(\.colorScheme, .light)
            .onChange(of: note.isOpen) { controller.isDrawing = false }
        }
    }

    private func binding<Value>(_ field: WritableKeyPath<Note, Value>) -> Binding<Value> {
        Binding(
            get: { (store.note(controller.id) ?? Note())[keyPath: field] },
            set: { new in store.update(controller.id) { $0[keyPath: field] = new } })
    }
}

private struct NoteButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(.iconOnly)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(ink.opacity(configuration.isPressed ? 1 : isEnabled ? 0.65 : 0.25))
            .frame(width: 22, height: Layout.tabHeight)
            .contentShape(Rectangle())
    }
}

/// Draws the note at any stage: progress 0 is folded, 1 is fully open.
struct Banner: View, Animatable {
    var progress: Double
    var peek: Double  // 1 while the folded strip is slid out to show the title
    let note: Note
    let reduceMotion: Bool
    @Binding var title: String
    @Binding var text: String
    @Binding var strokes: [[CGPoint]]
    @Binding var isDrawing: Bool
    var focus: FocusState<Field?>.Binding
    let controller: PanelController

    var animatableData: AnimatablePair<Double, Double> {
        get { .init(progress, peek) }
        set { (progress, peek) = (newValue.first, newValue.second) }
    }

    private var paper: Color { palette[min(max(note.color, 0), palette.count - 1)].color }
    private var isEditable: Bool { progress == 1 && note.isOpen }
    private var width: CGFloat {
        Layout.foldedWidth + max(
            (Layout.openWidth - Layout.foldedWidth) * progress, (Layout.peekWidth - Layout.foldedWidth) * peek)
    }

    var body: some View {
        VStack(spacing: 0) {
            tab
                .overlay(alignment: .leading) { if isEditable { titleField.transition(.identity) } }
                .overlay(alignment: .trailing) { if isEditable { drawingButtons.transition(.identity) } }
            if isEditable {
                page { editor }.transition(.identity)  // swap with the strips, never fade over them
            } else if progress > 0 {
                if reduceMotion {
                    page { staticText }.opacity(progress).transition(.identity)
                } else {
                    foldedStrips.transition(.identity)
                }
            }
        }
        .shadow(color: .black.opacity(0.35), radius: 5, y: 3)
    }

    /// Flat on the screen-edge side, rounded on the inner side. The inner bottom corner
    /// squares off early in the unfold to meet the banner.
    private var tabShape: some Shape {
        let top = Layout.corner + (Layout.openCorner - Layout.corner) * progress
        let bottom = Layout.corner * max(0, 1 - progress * 4)
        let left = note.edge == .left
        return UnevenRoundedRectangle(
            topLeadingRadius: left ? 0 : top, bottomLeadingRadius: left ? 0 : bottom,
            bottomTrailingRadius: left ? bottom : 0, topTrailingRadius: left ? top : 0,
            style: .continuous)
    }

    private var tab: some View {
        HStack(spacing: 0) {
            Text(progress == 0 ? note.displayTitle : title.isEmpty ? "Title" : title)
                .font(handwriting)
                .foregroundStyle(ink.opacity(progress > 0 && title.isEmpty ? 0.4 : 1))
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
            .frame(width: width, alignment: .leading)
            .clipped()
            .background {
                ZStack(alignment: .top) {
                    paper
                    Color.black.opacity(0.10)
                    // The lighter lip where the paper folds over the top.
                    Color.white.opacity(0.35).frame(height: 6)
                }
            }
            .clipShape(tabShape)
            .compositingGroup()  // keeps the shadow off the text
            .contentShape(Rectangle())
            .onHover { controller.hover($0) }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in controller.dragMoved() }
                    .onEnded { _ in controller.dragEnded() }
            )
            .contextMenu {
                Picker("Colour", selection: Binding(
                    get: { note.color }, set: { controller.setColor($0) })
                ) {
                    ForEach(palette.indices, id: \.self) { Text(palette[$0].name).tag($0) }
                }
                Divider()
                Button("Delete Note", role: .destructive) { controller.delete() }
            }
            .accessibilityElement()
            .accessibilityLabel(note.displayTitle)
            .accessibilityValue(note.isOpen ? "Unfolded" : "Folded")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { controller.toggle() }
            .accessibilityAction(named: "Delete Note") { controller.delete() }
    }

    private var titleField: some View {
        TextField("Title", text: $title, prompt: Text("Title").foregroundStyle(ink.opacity(0.4)))
            .textFieldStyle(.plain)
            .font(handwriting)
            .foregroundStyle(ink)
            .focused(focus, equals: .title)
            .onSubmit { focus.wrappedValue = .text }
            .frame(width: Layout.titleWidth)
            .padding(.leading, 12)
    }

    private var drawingButtons: some View {
        HStack(spacing: 2) {
            if isDrawing {
                Button("Undo last stroke", systemImage: "arrow.uturn.backward") { strokes.removeLast() }
                    .disabled(strokes.isEmpty)
            }
            Button(isDrawing ? "Stop drawing" : "Draw", systemImage: isDrawing ? "pencil.circle.fill" : "pencil") {
                isDrawing.toggle()
                focus.wrappedValue = isDrawing ? nil : .text
            }
        }
        .buttonStyle(NoteButtonStyle())
        .padding(.trailing, 28)  // clear of the fold arrow
    }

    private var editor: some View {
        TextEditor(text: $text)
            .scrollContentBackground(.hidden)
            .scrollIndicators(.never)
            .focused(focus, equals: .text)
            .accessibilityLabel("Note text")
            // Focus set before the text view joins the window is dropped, so wait one pass.
            .onAppear {
                DispatchQueue.main.async { focus.wrappedValue = title.isEmpty && text.isEmpty ? .title : .text }
            }
    }

    private var staticText: some View {
        // 5pt matches the inset TextEditor gives its text, so the swap is invisible.
        Text(text).padding(.horizontal, 5)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func page(@ViewBuilder _ content: () -> some View) -> some View {
        content()
            .font(handwriting)
            .foregroundStyle(ink)
            .padding(.init(top: 10, leading: 8, bottom: Layout.tip, trailing: 8))
            .frame(width: Layout.openWidth, height: Layout.bodyHeight, alignment: .topLeading)
            .frame(width: width, alignment: .leading)
            .background(paper)
            .overlay(alignment: .topLeading) { drawing.frame(width: width, alignment: .leading).clipped() }
            .clipShape(Pennant(edge: note.edge))
    }

    private var drawing: some View {
        Path { path in
            for stroke in strokes where !stroke.isEmpty {
                path.addLines(stroke + [stroke[stroke.count - 1]])  // the repeat makes a single tap a dot
            }
        }
        .stroke(ink, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
        .frame(width: Layout.openWidth, height: Layout.bodyHeight)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { drag in
                    if drag.translation == .zero || strokes.isEmpty {
                        strokes.append([drag.location])
                    } else {
                        strokes[strokes.count - 1].append(drag.location)
                    }
                }
        )
        .allowsHitTesting(isDrawing && isEditable)
        .accessibilityHidden(true)
    }

    private var foldedStrips: some View {
        let count = 4
        let height = Layout.bodyHeight / CGFloat(count)
        let angle = (1 - progress) * .pi / 2
        let squash = max(cos(angle), 0.001)
        return VStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { i in
                page { staticText }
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
