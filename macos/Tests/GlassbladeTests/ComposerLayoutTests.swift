import AppKit
import SwiftUI
import Testing

@testable import Glassblade

@MainActor @Suite
struct ComposerLayoutTests {
    @Test(arguments: [350, 700], ["", "A test draft"])
    func singleLineControlsAlign(width: Int, text: String) throws {
        _ = NSApplication.shared
        let draft = Draft()
        draft.text = text
        let bar = DraftBar(
            room: nil, text: Binding(get: { draft.text }, set: { draft.text = $0 }),
            send: {}, canSend: draft.canSend, liveDraft: draft)
        let host = NSHostingView(rootView: GlassEffectContainer(spacing: 4) { bar.padding(10) })
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: width, height: 76),
            styleMask: .borderless, backing: .buffered, defer: false)
        window.contentView = host
        defer { window.contentView = nil }
        host.layoutSubtreeIfNeeded()

        // The glass, focus ring and keyboard proxy can share the same frame.
        var buttons = Set<CGFloat>()
        var editor: NSRect?
        func measure(_ view: NSView) {
            let frame = view.convert(view.bounds, to: host)
            if frame.size == NSSize(width: 30, height: 30) {
                buttons.insert(frame.midX)
                #expect(frame.midY == host.bounds.midY)
            }
            if view is PasteEditor { editor = frame }
            for child in view.subviews { measure(child) }
        }
        measure(host)
        let field = try #require(editor)
        #expect(field.midY == host.bounds.midY)
        #expect(field.height >= 40)
        for offset in [-17.0, 0, 17] {
            let point = NSPoint(x: field.midX, y: field.midY + offset)
            #expect(host.hitTest(host.convert(point, to: host.superview)) is PasteEditor)
        }
        #expect(buttons.filter { $0 < field.minX }.count == 1)
        #expect(buttons.filter { $0 > field.maxX }.count == 3)
    }

    @Test func roomFocusRoutesTypingToDraft() async throws {
        _ = NSApplication.shared
        let draft = Draft()
        let bar = DraftBar(
            room: nil, text: Binding(get: { draft.text }, set: { draft.text = $0 }),
            send: {}, liveDraft: draft)
        let host = NSHostingView(rootView: bar)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 70),
            styleMask: .titled, backing: .buffered, defer: false)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        let list = NSTableView(frame: NSRect(x: 0, y: 0, width: 80, height: 30))
        list.addTableColumn(NSTableColumn(identifier: .init("rooms")))
        host.addSubview(list)
        #expect(window.makeFirstResponder(list))
        #expect(window.firstResponder === list)
        draft.wantsFocus = true
        for _ in 0..<50 where !(window.firstResponder is PasteEditor) {
            try await Task.sleep(for: .milliseconds(10))
            host.layoutSubtreeIfNeeded()
        }
        let editor = try #require(window.firstResponder as? PasteEditor)
        let phrase = "new glassblade screenshot"
        for letter in phrase {
            let key = try #require(
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                    windowNumber: window.windowNumber, context: nil, characters: String(letter),
                    charactersIgnoringModifiers: String(letter), isARepeat: false,
                    keyCode: letter == "n" ? 45 : 0))
            window.sendEvent(key)
        }
        #expect(draft.text == phrase)
        #expect(window.firstResponder === editor)
        #expect(!draft.wantsFocus)
    }
}
