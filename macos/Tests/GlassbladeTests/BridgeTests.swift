import AppKit
import Foundation
import Testing

@testable import Glassblade

@MainActor @Suite(.serialized)
struct BridgeTests {
    @Test func cancelsStartupAndIgnoresLateEvents() async {
        let session = MatrixSession()
        session.start(profile: .passwordFixture)
        session.stop()
        session.stop()
        await Task.yield()
        #expect(session.stopped)
        #expect(session.workspace == nil)
        #expect(session.failure == nil)
    }

    @Test func staleSnapshotsCannotReplaceSelection() throws {
        let workspace = Workspace(rooms: SampleConversations.rooms(), epoch: 7)
        workspace.selection = .room("maya")
        func update(_ epoch: UInt64, _ generation: UInt64, _ id: String) -> TimelineUpdate {
            TimelineUpdate(
                epoch: epoch, generation: generation, room: id, status: .ready,
                messages: [], members: [], limited: false)
        }
        workspace.apply(update(6, 0, "maya"))
        workspace.apply(update(7, 1, "maya"))
        workspace.apply(update(7, 0, "general"))
        #expect(workspace.timeline == nil)
        workspace.apply(update(7, 0, "maya"))
        #expect(workspace.timeline?.room == "maya")
    }

    @Test func decodesBrowserOnlyServer() throws {
        let payload =
            #"{"kind":"server","server":{"homeserver":"https://example.org/","password":false,"oauth":true,"sso":true}}"#
        let event = try JSONDecoder().decode(BridgeEvent.self, from: Data(payload.utf8))
        guard case .server(let options) = event else { throw Check.unexpectedSession }
        #expect(options.supports(.sso))
        #expect(options.supports(.oauth))
        #expect(!options.password)
    }

    @Test(
        .enabled(if: ProcessInfo.processInfo.environment["GLASSBLADE_BROWSER_INTEGRATION"] == "1"),
        arguments: [BrowserMethod.sso, .oauth])
    func isolatedBrowserLogin(_ method: BrowserMethod) async throws {
        let sso = method == .sso
        let profile: MatrixProfile = sso ? .ssoFixture : .oauthFixture
        let server = sso ? "https://127.0.0.1:20448/" : "https://127.0.0.1:19448/"
        var count = 0
        var driver: Task<Bool, Never>?
        let session = MatrixSession { url in
            count += 1
            if count == 1 { return false }
            if count == 2 { return true }
            driver = Task.detached { Self.driveFixture(url, sso: sso) }
            return true
        }
        defer { session.stop() }
        session.start(profile: profile)
        try await wait(session) { !session.busy }
        guard session.workspace == nil else { throw Check.unexpectedSession }
        session.discover(server)
        try await wait(session) { session.resolvedServer != nil }
        guard session.resolvedServer?.supports(method) == true else { throw BridgeFailure.unsupported }

        session.beginBrowser(method)
        try await wait(session, allowBrowserFailure: true) { !session.busy }
        #expect(session.failure == .browser)
        #expect(count == 1)
        session.beginBrowser(method)
        try await wait(session) { session.browserPhase == .waiting }
        session.cancelBrowser()
        try await wait(session) { !session.busy }
        #expect(session.workspace == nil)
        #expect(session.failure == nil)

        session.beginBrowser(method)
        try await wait(session) { driver != nil }
        guard await driver?.value == true else {
            session.cancelBrowser()
            try await wait(session) { !session.busy }
            throw BridgeFailure.browser
        }
        try await wait(session) { session.workspace != nil }
        let user = try #require(session.workspace?.user)
        #expect(user.hasSuffix(sso ? ":sso.twayblade.test" : ":oauth.twayblade.test"))
        session.stop()
        session.start(profile: profile)
        try await wait(session) { session.workspace?.user == user }
        session.logout()
        try await wait(session) { session.workspace == nil && !session.busy }
        #expect(session.failure == nil)
    }

    // Only the loopback fixture is allowed. Send sensitive input via stdin.
    private nonisolated static func driveFixture(_ url: URL, sso: Bool) -> Bool {
        guard url.scheme == "https", url.host == "127.0.0.1",
            url.port == (sso ? 20448 : 19449)
        else { return false }
        let driver = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../../tests/integration/oauth-browser.py")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["python3", driver.path]
        let pipe = Pipe()
        process.standardInput = pipe
        process.standardOutput = FileHandle.nullDevice
        do {
            let input = try JSONSerialization.data(withJSONObject: [
                "url": url.absoluteString, "sso": sso,
                "username": "gb"
                    + UUID().uuidString.lowercased().replacingOccurrences(of: "-", with: "").prefix(16),
                "password": UUID().uuidString,
            ])
            try process.run()
            try pipe.fileHandleForWriting.write(contentsOf: input)
            try pipe.fileHandleForWriting.close()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            if process.isRunning { process.terminate() }
            return false
        }
    }

    private struct Fixture: Decodable {
        let scenarioAliceUsername: String
        let scenarioAlicePassword: String
    }

    private enum Check: Error { case timedOut, unexpectedSession, sendFailed }

    private func wait(_ session: MatrixSession, allowBrowserFailure: Bool = false, until ready: () -> Bool)
        async throws
    {
        let end = ContinuousClock.now + .seconds(45)
        while !ready() {
            if let error = session.failure ?? session.workspace?.failure,
                !(allowBrowserFailure && error == .browser)
            {
                throw error
            }
            if ContinuousClock.now > end { throw Check.timedOut }
            try await Task.sleep(for: .milliseconds(50))
        }
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["GLASSBLADE_INTEGRATION"] == "1"))
    func isolatedMatrixRoundTrip() async throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../../test-data/local/integration/fixture.json")
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let fixture = try decoder.decode(Fixture.self, from: Data(contentsOf: url))
        let session = MatrixSession()
        defer { session.stop() }
        session.start(profile: .passwordFixture)
        try await wait(session) { !session.busy }
        guard session.workspace == nil else { throw Check.unexpectedSession }
        session.discover("http://127.0.0.1:18448/")
        try await wait(session) { !session.busy }
        #expect(session.failure == .discovery)
        #expect(session.resolvedServer == nil)
        session.discover("https://127.0.0.1:18448/")
        try await wait(session) { session.resolvedServer != nil }
        session.login(fixture.scenarioAliceUsername, password: fixture.scenarioAlicePassword)
        try await wait(session) { session.workspace?.rooms.count == 3 }
        let body = UUID().uuidString
        let first: String
        do {
            first = try await checkRooms(session, body: body)
        } catch {
            session.logout()
            for _ in 0..<100 where session.busy { try await Task.sleep(for: .milliseconds(50)) }
            throw error
        }
        session.stop()
        session.start(profile: .passwordFixture)
        try await wait(session) { session.workspace?.rooms.count == 3 }
        let restored = try #require(session.workspace)
        try await wait(session) { restored.favorites.contains(first) }
        restored.selection = .room(first)
        try await wait(session) { restored.timeline?.messages.contains(where: { $0.text == body }) == true }
        try await wait(session) {
            restored.timeline?.messages.contains(where: { $0.picture == .image }) == true
        }
        let photo = try #require(restored.timeline?.messages.first(where: { $0.picture == .image }))
        let full = try await restored.loadImage(photo, large: true)
        #expect(full.width == 640 && full.height == 320)
        session.logout()
        try await wait(session) { session.workspace == nil && !session.busy }
        if let error = session.failure { throw error }
        session.stop()
        session.start(profile: .passwordFixture)
        try await wait(session) { !session.busy }
        #expect(session.workspace == nil)
        #expect(session.failure == nil)
    }

    private func checkRooms(_ session: MatrixSession, body: String) async throws -> String {
        let workspace = try #require(session.workspace)
        let first = try #require(workspace.rooms.first(where: { $0.name == "First" })?.id)
        let second = try #require(workspace.rooms.first(where: { $0.name == "Second" })?.id)
        let incoming = try #require(workspace.rooms.first(where: { $0.name == "Incoming" })?.id)
        workspace.selection = .room(incoming)
        try await wait(session) {
            workspace.timeline?.messages.contains { !$0.isMine && $0.picture == .image } == true
        }
        let received = try #require(workspace.timeline?.messages.first(where: { $0.picture == .image }))
        #expect(received.text.isEmpty)
        let receivedPreview = try await workspace.loadImage(received)
        #expect(receivedPreview.width > 0 && receivedPreview.height > 0)
        let receivedFull = try await workspace.loadImage(received, large: true)
        #expect(receivedFull.width == 320 && receivedFull.height == 240)
        for _ in 0..<12 {
            workspace.selection = .room(second)
            workspace.selection = .room(first)
        }
        try await wait(session) {
            workspace.timeline?.room == first && workspace.timeline?.status == .ready
                && workspace.selectedRoom?.encrypted == true
        }
        workspace.toggleFavorite(first)
        try await wait(session) { workspace.favorites.contains(first) }
        workspace.draft(for: first).text = body
        workspace.send(in: first)
        try await wait(session) {
            workspace.draft(for: first).text.isEmpty
                && workspace.timeline?.messages.contains { $0.text == body && $0.delivery == .sent } == true
        }
        let draft = workspace.draft(for: first)
        try ImageTests.pasteScreenshot(into: draft)
        try await wait(session) { !draft.preparing }
        guard draft.attachment != nil else { throw Check.sendFailed }
        let caption = UUID().uuidString
        draft.text = caption
        workspace.send(in: first)
        draft.text = "next draft"
        try await wait(session) {
            draft.attachment == nil
                && workspace.timeline?.messages.contains {
                    $0.picture == .image && $0.text == caption && $0.delivery == .sent
                } == true
        }
        #expect(draft.text == "next draft")
        let photo = try #require(workspace.timeline?.messages.first(where: { $0.picture == .image }))
        let small = try await workspace.loadImage(photo)
        #expect(small.width == 512 && small.height == 256)
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".txt")
        try Data("GB-FILE! local fixture".utf8).write(to: file)
        defer { try? FileManager.default.removeItem(at: file) }
        draft.attach(file: file)
        try await wait(session) { !draft.preparing }
        guard draft.attachment?.filename == file.lastPathComponent else { throw Check.sendFailed }
        let fileCaption = UUID().uuidString
        draft.text = fileCaption
        workspace.send(in: first)
        try await wait(session) {
            draft.attachment == nil && draft.text.isEmpty
                && workspace.timeline?.messages.contains {
                    $0.filename == file.lastPathComponent && $0.picture == nil
                        && $0.text.contains(fileCaption) && $0.delivery == .sent
                } == true
        }
        let oldGeneration = workspace.generation
        workspace.selection = .room(second)
        try await wait(session) { workspace.timeline?.room == second && workspace.timeline?.status == .ready }
        if let bridge = workspace.bridge {
            await #expect(throws: PreviewFailure.self) {
                _ = try await ImageRequest().read(
                    bridge, epoch: workspace.epoch, generation: oldGeneration,
                    id: photo.id, large: false)
            }
        }
        if workspace.timeline?.messages.contains(where: { $0.text == body || $0.picture != nil }) == true {
            throw Check.sendFailed
        }
        return first
    }
}
