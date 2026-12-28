import SwiftUI

/// Puts the live text view in a SwiftUI view.
struct LiveEditor: NSViewRepresentable {
    @Binding var text: String
    let isHouse: Bool
    let onCreate: (LiveTextView) -> Void

    final class Coordinator: NSObject, NSTextViewDelegate {
        var text: Binding<String>
        init(_ text: Binding<String>) { self.text = text }

        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? LiveTextView else { return }
            text.wrappedValue = view.string
            view.restyle()
        }
        func textViewDidChangeSelection(_ notification: Notification) {
            // While typing, the text changes first and is styled in textDidChange.
            guard let view = notification.object as? LiveTextView, view.string == text.wrappedValue else { return }
            view.restyle()
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator($text) }

    func makeNSView(context: Context) -> NSScrollView {
        let view = LiveTextView(width: Layout.textWidth)
        view.string = text
        view.delegate = context.coordinator
        view.restyle()
        onCreate(view)
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = false
        scroll.verticalScrollElasticity = .automatic
        scroll.documentView = view
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        context.coordinator.text = $text
        guard let view = scroll.documentView as? LiveTextView else { return }
        view.appearance = NSAppearance(named: context.environment.colorScheme == .dark ? .darkAqua : .aqua)
        view.minSize = Layout.textSize(isHouse: isHouse)
        view.sizeToFit()
        guard view.string != text, !view.hasMarkedText() else { return }
        view.string = text
        view.restyle()
    }
}
