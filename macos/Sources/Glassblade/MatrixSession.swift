import AppKit
import Foundation
import Observation

@MainActor @Observable
final class MatrixSession {
    private(set) var workspace: Workspace?
    enum BrowserPhase { case starting, waiting, cancelling }
    private(set) var browserPhase: BrowserPhase?
    private(set) var resolvedServer: LoginOptions?
    private let openBrowser: @MainActor (URL) -> Bool
    private(set) var busy = true
    private(set) var failure: BridgeFailure?
    private(set) var stopped = false
    @ObservationIgnored private var client: MatrixBridge?
    @ObservationIgnored private var pump: Task<Void, Never>?
    @ObservationIgnored private var retiring: Task<Void, Never>?
    @ObservationIgnored private var version = 0

    init(
        preview: Bool = false,
        openBrowser: @escaping @MainActor (URL) -> Bool = { NSWorkspace.shared.open($0) }
    ) {
        self.openBrowser = openBrowser
        if preview {
            workspace = Workspace(rooms: SampleConversations.rooms())
            busy = false
        }
    }

    func start(profile: MatrixProfile = .glassblade) {
        guard pump == nil, workspace == nil else { return }
        busy = true
        stopped = false
        failure = nil
        resolvedServer = nil
        version += 1
        let token = version
        // Wait for the previous reader to release the profile lock before restoring.
        let previous = retiring
        retiring = nil
        pump = Task { [weak self] in
            await previous?.value
            guard self?.version == token else { return }
            let opened = await Task.detached { MatrixBridge(profile: profile) }.value
            guard self?.version == token else {
                opened?.stop()
                return
            }
            guard let opened else {
                self?.ended()
                return
            }
            self?.client = opened
            defer { opened.stop() }
            do {
                while let event = try await opened.next() {
                    guard self?.version == token else { return }
                    self?.receive(event, from: opened)
                }
            } catch {
                // Never surface decoder payloads, SDK diagnostics or credentials.
            }
            if self?.version == token { self?.ended() }
        }
    }

    func stop() {
        version += 1
        client?.stop()
        if let pump {
            pump.cancel()
            retiring = pump
        }
        pump = nil
        client = nil
        workspace?.acknowledgeRecoveryKey()
        workspace = nil
        busy = false
        browserPhase = nil
        stopped = true
    }

    private func ended() {
        stop()
        if failure == nil { failure = .unavailable }
    }

    func discover(_ server: String) {
        guard !busy else { return }
        failure = nil
        busy = client?.discover(server) == true
        if !busy { failure = .discovery }
    }

    func changeServer() {
        guard !busy else { return }
        resolvedServer = nil
        failure = nil
    }

    func login(_ user: String, password: String) {
        guard !busy, resolvedServer?.password == true else { return }
        failure = nil
        busy = client?.login(user, password) == true
        if !busy { failure = .login }
    }

    func beginBrowser(_ method: BrowserMethod) {
        guard !busy, resolvedServer?.supports(method) == true else { return }
        failure = nil
        busy = client?.beginBrowser(method) == true
        if busy { browserPhase = .starting } else { failure = .browser }
    }

    func cancelBrowser() {
        guard browserPhase == .starting || browserPhase == .waiting else { return }
        if client?.cancelBrowser() == true {
            browserPhase = .cancelling
        } else {
            failure = .unavailable
            stop()
        }
    }

    func logout() {
        guard let workspace, !busy else { return }
        workspace.acknowledgeRecoveryKey()
        busy = client?.logout(workspace.epoch) == true
        if !busy { workspace.failure = .logout }
    }

    private func receive(_ event: BridgeEvent, from bridge: MatrixBridge) {
        switch event {
        case .signedOut:
            workspace?.acknowledgeRecoveryKey()
            workspace = nil
            resolvedServer = nil
            failure = nil
            busy = false
        case .server(let server):
            resolvedServer = server
            busy = false
        case .openBrowser(let url):
            guard browserPhase == .starting else { return }
            guard url.scheme == "https", url.host != nil, url.user == nil, url.password == nil,
                openBrowser(url)
            else {
                failure = .browser
                cancelBrowser()
                return
            }
            browserPhase = .waiting
        case .signedIn(let epoch, let user):
            browserPhase = nil
            failure = nil
            resolvedServer = nil
            workspace = Workspace(rooms: [], bridge: bridge, epoch: epoch, user: user)
            busy = false
        case .error(let error):
            if let workspace { workspace.failure = error }
            if error != .cancelled {
                failure = browserPhase != nil && error == .login ? .browser : error
            }
            browserPhase = nil
            busy = false
        case .rooms(let rooms): workspace?.apply(rooms)
        case .timeline(let timeline): workspace?.apply(timeline)
        case .security(let security): workspace?.apply(security)
        case .recoveryKey(let epoch, let ticket, let key):
            workspace?.applyRecoveryKey(epoch, ticket, key)
        case .result(let epoch, let ticket, let error): workspace?.finish(epoch, ticket, error)
        }
    }
}
