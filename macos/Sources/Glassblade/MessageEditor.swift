import AppKit
import SwiftUI
import UniformTypeIdentifiers

// Use the responder chain for both Edit > Paste and Command-V. Ordinary
// text, selection, input methods and undo stay with NSTextView.
final class PasteEditor: NSTextView {
    private static let types: [NSPasteboard.PasteboardType] = [
        .png, .tiff, NSPasteboard.PasteboardType(UTType.jpeg.identifier),
    ]
    var onImage: ((Data) -> Void)?
    var onSend: (() -> Void)?

    override func keyDown(with event: NSEvent) {
        let modifiers = event.modifierFlags.intersection([.shift, .option, .command, .control])
        // Let the input method commit marked text before interpreting Return as Send.
        guard let onSend, !hasMarkedText(), event.keyCode == 36 || event.keyCode == 76,
            modifiers.isEmpty || modifiers == .shift
        else {
            super.keyDown(with: event)
            return
        }
        if modifiers == .shift {
            insertNewline(nil)
        } else if !event.isARepeat {
            onSend()
        }
    }

    static func image(from pasteboard: NSPasteboard) -> Data? {
        guard let type = pasteboard.availableType(from: types) else { return nil }
        return pasteboard.data(forType: type)
    }

    override func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(paste(_:)), onImage != nil,
            NSPasteboard.general.availableType(from: Self.types) != nil
        {
            return true
        }
        return super.validateUserInterfaceItem(item)
    }

    func pasteImage(from board: NSPasteboard) -> Bool {
        guard let onImage, let data = Self.image(from: board) else { return false }
        onImage(data)
        return true
    }

    override func paste(_ sender: Any?) {
        if !pasteImage(from: .general) { super.paste(sender) }
    }
}

// AppKit can return the clip view for an empty text document. Route only
// that background to the editor, preserving native scrollbar hit testing.
private final class DraftScrollView: NSScrollView {
    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit === contentView ? documentView : hit
    }
}

struct MessageEditor: NSViewRepresentable {
    @Binding var text: String
    let focusRequest: Int
    let send: () -> Void
    let attach: (Data) -> Void

    @MainActor final class Coordinator: NSObject, NSTextViewDelegate {
        var binding: Binding<String>
        var focusRequest: Int
        init(_ editor: MessageEditor) {
            binding = editor.$text
            focusRequest = editor.focusRequest
        }

        func textDidChange(_ notification: Notification) {
            if let editor = notification.object as? NSTextView { binding.wrappedValue = editor.string }
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = DraftScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.scrollerStyle = .overlay
        let editor = PasteEditor(frame: NSRect(x: 0, y: 0, width: 1, height: 18))
        // Keep the entire composer height inside the text view so clicks in
        // the space above and below the baseline also move keyboard focus.
        editor.textContainerInset = NSSize(width: 4, height: 12)
        editor.minSize = NSSize(width: 0, height: 40)
        editor.maxSize = NSSize(
            width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        editor.isRichText = false
        editor.drawsBackground = false
        editor.allowsUndo = true
        editor.isVerticallyResizable = true
        editor.isHorizontallyResizable = false
        editor.autoresizingMask = [.width]
        editor.textContainer?.widthTracksTextView = true
        editor.textContainer?.lineFragmentPadding = 0
        editor.font = .preferredFont(forTextStyle: .body)
        editor.textColor = .labelColor
        editor.insertionPointColor = .labelColor
        editor.setAccessibilityLabel("Message draft")
        editor.setAccessibilityHelp(
            "Paste a screenshot or type a message. Return sends. Shift-Return adds a new line.")
        editor.delegate = context.coordinator
        scroll.documentView = editor
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let editor = scroll.documentView as? PasteEditor else { return }
        context.coordinator.binding = $text
        editor.onSend = send
        editor.onImage = attach
        if editor.string != text && !editor.hasMarkedText() {
            editor.string = text
            editor.undoManager?.removeAllActions(withTarget: editor)
        }
        if context.coordinator.focusRequest != focusRequest {
            context.coordinator.focusRequest = focusRequest
            editor.window?.makeFirstResponder(editor)
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSScrollView, context: Context) -> CGSize? {
        guard let width = proposal.width, width > 0, width.isFinite,
            let editor = nsView.documentView as? PasteEditor,
            let layout = editor.layoutManager, let container = editor.textContainer
        else { return nil }
        container.containerSize = NSSize(
            width: max(1, width - 2 * editor.textContainerInset.width), height: .greatestFiniteMagnitude)
        layout.ensureLayout(for: container)
        let height = max(layout.usedRect(for: container).height, layout.extraLineFragmentRect.maxY)
        let line = ceil(layout.defaultLineHeight(for: editor.font ?? .systemFont(ofSize: 13)))
        return CGSize(
            width: width,
            height: min(5 * line, max(line, ceil(height))) + 2 * editor.textContainerInset.height)
    }
}
