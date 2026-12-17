import AppKit
import SwiftUI
import Testing

@testable import Glassblade

@MainActor @Suite
struct ImageTests {
    static func pasteScreenshot(into draft: Draft) throws {
        let bitmap = try #require(
            NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: 640, pixelsHigh: 320,
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        let pointer = try #require(bitmap.bitmapData)
        memset(pointer, 255, bitmap.bytesPerRow * bitmap.pixelsHigh)
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let editor = PasteEditor(frame: .zero)
        editor.onImage = draft.attach
        board.setString("ordinary text", forType: .string)
        #expect(!editor.pasteImage(from: board))
        board.clearContents()
        let tiff = try #require(bitmap.tiffRepresentation)
        board.setData(tiff, forType: .tiff)
        #expect(editor.pasteImage(from: board))
    }

    @Test func nativeEditorLaysOutAndUpdatesDraft() throws {
        _ = NSApplication.shared
        let draft = Draft()
        var sent: [String] = []
        let bar = DraftBar(
            room: nil, text: Binding(get: { draft.text }, set: { draft.text = $0 }),
            send: { sent.append(draft.text) }, canSend: true, liveDraft: draft)
        let host = NSHostingView(rootView: bar)
        host.frame = NSRect(x: 0, y: 0, width: 350, height: 72)
        host.layoutSubtreeIfNeeded()
        func findEditor(_ view: NSView) -> PasteEditor? {
            if let editor = view as? PasteEditor { return editor }
            for child in view.subviews {
                if let editor = findEditor(child) { return editor }
            }
            return nil
        }
        let editor = try #require(findEditor(host))
        #expect(editor.bounds.width > 100)
        #expect(editor.bounds.height >= 15)
        editor.insertText("draft", replacementRange: NSRange(location: 0, length: 0))
        #expect(draft.text == "draft")

        func pressReturn(_ modifiers: NSEvent.ModifierFlags = [], repeatKey: Bool = false, key: UInt16 = 36)
            throws
        {
            let event = try #require(
                NSEvent.keyEvent(
                    with: .keyDown, location: .zero, modifierFlags: modifiers, timestamp: 0,
                    windowNumber: 0, context: nil, characters: "\r", charactersIgnoringModifiers: "\r",
                    isARepeat: repeatKey, keyCode: key))
            editor.keyDown(with: event)
        }
        editor.setSelectedRange(NSRange(location: 2, length: 1))
        try pressReturn(.shift)
        #expect(draft.text == "dr\nft")
        #expect(sent.isEmpty)
        try pressReturn()
        try pressReturn(repeatKey: true)
        #expect(sent == ["dr\nft"])
        try pressReturn(.numericPad, key: 76)
        #expect(sent.count == 2)
        host.rootView = DraftBar(
            room: nil, text: bar.$text, send: { sent.append(draft.text) }, canSend: false, liveDraft: draft)
        host.layoutSubtreeIfNeeded()
        try pressReturn()
        #expect(sent.count == 2)
        #expect(draft.text == "dr\nft")
    }

    @Test func pickedFileKeepsOriginalBytesAndStaysWithItsRoom() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".txt")
        let bytes = Data("original".utf8)
        try bytes.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let workspace = Workspace(rooms: SampleConversations.rooms())
        let draft = workspace.draft(for: "a")
        draft.attach(file: url)
        #expect(!draft.canSend && !draft.canAttach)
        for _ in 0..<100 where draft.preparing { try await Task.sleep(for: .milliseconds(20)) }
        try Data("changed".utf8).write(to: url)
        let attachment = try #require(draft.attachment)
        #expect(attachment.data == bytes)
        #expect(attachment.filename == url.lastPathComponent)
        #expect(attachment.thumbnail == nil)
        #expect(draft.canSend && !draft.canAttach)
        #expect(workspace.draft(for: "b").attachment == nil)
        draft.text = "caption"
        draft.removeAttachment()
        #expect(draft.canAttach && draft.text == "caption")
    }

    @Test func rejectsEmptyOversizedAndNonRegularFiles() async throws {
        let folder = FileManager.default.temporaryDirectory
        let url = folder.appendingPathComponent(UUID().uuidString)
        try Data().write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        let draft = Draft()
        draft.text = "keep"
        for invalid in [folder, url] {
            draft.attach(file: invalid)
            for _ in 0..<100 where draft.preparing { try await Task.sleep(for: .milliseconds(20)) }
            #expect(draft.attachmentError == .invalidFile && draft.canAttach)
        }
        let handle = try FileHandle(forWritingTo: url)
        try handle.truncate(atOffset: UInt64(DraftAttachment.byteLimit + 1))
        try handle.close()
        draft.attach(file: url)
        for _ in 0..<100 where draft.preparing { try await Task.sleep(for: .milliseconds(20)) }
        #expect(draft.attachmentError == .attachmentLimit && draft.attachment == nil)
        #expect(draft.text == "keep")
    }

    @Test func screenshotStaysWithDraftUntilRemoved() async throws {
        let workspace = Workspace(rooms: SampleConversations.rooms())
        let draft = workspace.draft(for: "a")
        try Self.pasteScreenshot(into: draft)
        #expect(!draft.canSend)
        for _ in 0..<100 where draft.preparing { try await Task.sleep(for: .milliseconds(20)) }
        let image = try #require(draft.attachment)
        #expect(image.data.starts(with: [137, 80, 78, 71, 13, 10, 26, 10]))
        #expect(image.thumbnail?.width == 280 && image.thumbnail?.height == 140)
        #expect(draft.canSend)
        #expect(workspace.draft(for: "b").attachment == nil)
        draft.removeAttachment()
        #expect(!draft.canSend)

        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        try image.data.write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        draft.attach(file: url)
        for _ in 0..<100 where draft.preparing { try await Task.sleep(for: .milliseconds(20)) }
        let selected = try #require(draft.attachment)
        #expect(selected.filename == url.lastPathComponent)
        #expect(selected.data == image.data)
        #expect(selected.thumbnail?.width == 280)
    }

    @Test func invalidImageDoesNotReplaceText() async throws {
        let draft = Draft()
        draft.text = "draft"
        draft.attach(Data([1, 2, 3]))
        for _ in 0..<100 where draft.preparing { try await Task.sleep(for: .milliseconds(20)) }
        #expect(draft.attachment == nil)
        #expect(draft.attachmentError == .invalidImage)
        #expect(draft.text == "draft")
    }

    @Test func imageAndUndecryptableEventsStayDistinct() throws {
        func message(_ kind: String) throws -> Message {
            let payload =
                #"{"id":"id","author":{"id":"a","name":"A"},"date":0,"text":"","mine":false,"content":"\#(kind)","delivery":"sent","filename":"photo.png"}"#
            return try JSONDecoder().decode(Message.self, from: Data(payload.utf8))
        }
        let image = try message("image")
        #expect(image.picture == .image)
        #expect(image.text.isEmpty)
        #expect(try message("sticker").picture == .sticker)
        #expect(try message("attachment").text == "photo.png")
        #expect(try message("undecryptable").picture == nil)
    }
}
