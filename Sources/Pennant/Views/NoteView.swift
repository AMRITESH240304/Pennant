import SwiftUI

/// Follows the note and animates its banner between folded, peeking and open.
struct NoteView: View {
    let model: NoteViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isTitleFocused: Bool

    var body: some View {
        if let note = model.note {
            BannerView(
                progress: note.isOpen ? 1 : 0, peek: model.isPeeking ? 1 : 0, note: note, reduceMotion: reduceMotion,
                house: model.house,
                model: model, titleFocus: $isTitleFocused
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity,
                   alignment: note.edge == .left ? .topLeading : note.edge == .right ? .topTrailing : .top)
            .environment(\.colorScheme, model.house?.isDark == true ? .dark : .light)
        }
    }
}
