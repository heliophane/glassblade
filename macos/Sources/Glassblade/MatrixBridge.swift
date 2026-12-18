import CGlassblade
import Foundation

enum BridgeFailure: String, Decodable, Error {
    case storage, locked, denied, restore, discovery, unsupported, browser, cancelled, timeout, login, logout
    case revoked, queue, favorite, stale, unavailable, attachmentLimit, attachmentUpload, invalidFile,
        invalidImage
    case securityUnavailable, securitySetup, securityRecovery, securityVerification,
        securityNoSignedSession

    var description: String {
        switch self {
        case .storage: "Glassblade couldn’t open secure storage. Check Keychain access and disk space."
        case .locked: "Another copy of Glassblade is using this account store."
        case .denied: "Keychain access was denied. Unlock your keychain and try again."
        case .restore: "Glassblade couldn’t restore the saved account."
        case .discovery: "Couldn’t reach a compatible HTTPS Matrix server. Check the address."
        case .unsupported: "This server doesn’t offer a supported sign-in method."
        case .browser: "Browser sign-in couldn’t be completed. Try again or choose another method."
        case .cancelled: "Browser sign-in was cancelled."
        case .timeout: "Browser sign-in expired. Start again to open a new sign-in page."
        case .login: "Sign-in failed. Check your username, password and server."
        case .logout: "Sign-out failed. Check your connection and try again."
        case .revoked: "Your session has expired. Account recovery isn’t available in this build."
        case .attachmentLimit: "This attachment is too large. Choose a smaller file or image."
        case .attachmentUpload: "Couldn’t queue the attachment. Your draft is still available."
        case .invalidFile: "Couldn’t read this file. Choose a nonempty file you can open."
        case .invalidImage: "Couldn’t read this image. Try another screenshot."
        case .queue: "Couldn’t queue the message. Your draft is still available."
        case .favorite: "Couldn’t update favorites. Try again."
        case .stale: "The conversation changed. Your draft was kept."
        case .unavailable: "The Matrix service is unavailable. Try again."
        case .securityUnavailable:
            "Security information could not be loaded. Check your connection and try again."
        case .securitySetup:
            "Secure backup could not be set up. Verify this session before trying again."
        case .securityRecovery:
            "Recovery failed. Check your recovery key or passphrase and connection."
        case .securityVerification:
            "Verification could not be completed. Try starting again on both devices."
        case .securityNoSignedSession:
            "None of your other sessions can approve this one. Use your recovery key instead."
        }
    }
}

enum SyncStatus: String, Decodable {
    case connecting, syncing, connected, offline, failed, stopped

    var title: String {
        switch self {
        case .connecting: "Connecting…"
        case .syncing: "Syncing…"
        case .connected: "Connected"
        case .offline: "Offline"
        case .failed, .stopped: "Sync stopped"
        }
    }
}

enum TimelineStatus: String, Decodable {
    case loading, retrying, ready, failed, unavailable
}

struct RoomListUpdate: Decodable {
    let epoch: UInt64
    let status: SyncStatus
    let rooms: [Room]
    let favorites: Set<String>
    let limited: Bool

    private struct Summary: Decodable {
        let id, name, topic: String
        let direct, favorite, encrypted: Bool
        let unread: UInt64
        let preview: Room.Preview?
    }

    private enum Keys: CodingKey { case epoch, status, rooms, limited }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: Keys.self)
        epoch = try values.decode(UInt64.self, forKey: .epoch)
        status = try values.decode(SyncStatus.self, forKey: .status)
        limited = try values.decode(Bool.self, forKey: .limited)
        let summaries = try values.decode([Summary].self, forKey: .rooms)
        favorites = Set(summaries.filter(\.favorite).map(\.id))
        rooms = summaries.map { row in
            let person = Person(id: row.id, name: row.name)
            return Room(
                id: row.id, name: row.name, topic: row.topic,
                kind: row.direct ? .direct(person) : .group(space: nil, symbol: "number"),
                members: [], messages: [], unread: row.unread, encrypted: row.encrypted, latest: row.preview)
        }
    }
}

struct TimelineUpdate: Decodable {
    let epoch, generation: UInt64
    let room: String
    let status: TimelineStatus
    let messages: [Message]
    let members: [Person]
    let limited: Bool
}

struct SecurityDevice: Identifiable, Decodable, Equatable, Sendable {
    let id: String
    let name: String?
    let verified: Bool
    let signed: Bool
    let current: Bool

    var displayName: String {
        if let name, !name.isEmpty { return name }
        return id
    }
}

struct VerificationEmoji: Decodable, Equatable, Sendable {
    let symbol: String
    let description: String
}

enum VerificationPhase: String, Decodable, Equatable, Sendable {
    case requested, waiting, emojis, confirmed, done, cancelled
}

struct SecurityVerification: Decodable, Equatable, Sendable {
    let flow: String
    let otherUser: String
    let isSelf: Bool
    let incoming: Bool
    let phase: VerificationPhase
    let emojis: [VerificationEmoji]
}

struct SecurityUpdate: Decodable, Equatable, Sendable {
    let epoch: UInt64
    let ready: Bool
    let failed: Bool
    let hasIdentity: Bool
    let verified: Bool
    let backupExists: Bool
    let recoveryEnabled: Bool
    let devices: [SecurityDevice]
    let limited: Bool
    let verification: SecurityVerification?

    var hasOtherSignedDevice: Bool {
        devices.contains { !$0.current && $0.signed }
    }

    var hasIncomingRequest: Bool {
        verification?.incoming == true && verification?.phase == .requested
    }

    var verificationInProgress: Bool {
        guard let verification else { return false }
        return verification.phase != .done && verification.phase != .cancelled
    }

    var canSetupBackup: Bool {
        ready && !backupExists && (!hasIdentity || verified)
    }

    static func initial(epoch: UInt64) -> SecurityUpdate {
        SecurityUpdate(
            epoch: epoch, ready: false, failed: false, hasIdentity: false, verified: false,
            backupExists: false, recoveryEnabled: false, devices: [], limited: false,
            verification: nil)
    }

    static func previewSample() -> SecurityUpdate {
        SecurityUpdate(
            epoch: 0, ready: true, failed: false, hasIdentity: true, verified: false,
            backupExists: true, recoveryEnabled: false,
            devices: [
                SecurityDevice(
                    id: "PREVIEWMAC", name: "MacBook Pro (Preview)", verified: false,
                    signed: false, current: true),
                SecurityDevice(
                    id: "PREVIEWPHONE", name: "iPhone (Preview)", verified: true, signed: true,
                    current: false),
            ],
            limited: false, verification: nil)
    }
}

enum MatrixProfile: UInt8 {
    case glassblade = 0
    case passwordFixture, ssoFixture, oauthFixture
}

enum BrowserMethod { case sso, oauth }

struct LoginOptions: Decodable {
    let homeserver: String
    let password, sso, oauth: Bool

    func supports(_ method: BrowserMethod) -> Bool {
        method == .sso ? sso : oauth
    }
}

enum BridgeEvent: Decodable {
    case signedOut
    case error(BridgeFailure)
    case server(LoginOptions)
    case openBrowser(URL)
    case signedIn(UInt64, String)
    case rooms(RoomListUpdate)
    case timeline(TimelineUpdate)
    case security(SecurityUpdate)
    case recoveryKey(UInt64, UInt64, String)
    case result(UInt64, UInt64, BridgeFailure?)

    private enum Keys: CodingKey { case kind, epoch, server, user, request, error, url, key }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: Keys.self)
        switch try values.decode(String.self, forKey: .kind) {
        case "signedOut": self = .signedOut
        case "error": self = .error(try values.decode(BridgeFailure.self, forKey: .error))
        case "server": self = .server(try values.decode(LoginOptions.self, forKey: .server))
        case "openBrowser": self = .openBrowser(try values.decode(URL.self, forKey: .url))
        case "signedIn":
            self = .signedIn(
                try values.decode(UInt64.self, forKey: .epoch),
                try values.decode(String.self, forKey: .user))
        case "rooms": self = .rooms(try RoomListUpdate(from: decoder))
        case "timeline": self = .timeline(try TimelineUpdate(from: decoder))
        case "security": self = .security(try SecurityUpdate(from: decoder))
        case "recoveryKey":
            self = .recoveryKey(
                try values.decode(UInt64.self, forKey: .epoch),
                try values.decode(UInt64.self, forKey: .request),
                try values.decode(String.self, forKey: .key))
        case "result":
            self = .result(
                try values.decode(UInt64.self, forKey: .epoch),
                try values.decode(UInt64.self, forKey: .request),
                try values.decodeIfPresent(BridgeFailure.self, forKey: .error))
        default: throw BridgeFailure.unavailable
        }
    }
}

// Rust synchronizes commands and stop. One serial reader owns blocking waits and decoding.
// Each queued read retains the client, so deinit always runs after the final FFI call.
final class MatrixBridge: @unchecked Sendable {
    private let pointer: OpaquePointer
    private let reader = DispatchQueue(label: "dev.glassblade.matrix.updates", qos: .userInitiated)

    init?(profile: MatrixProfile) {
        guard let pointer = gb_open(profile.rawValue) else { return nil }
        self.pointer = pointer
    }

    func next() async throws -> BridgeEvent? {
        try await withCheckedThrowingContinuation { continuation in
            reader.async { [self] in
                guard let value = gb_next(pointer) else {
                    continuation.resume(returning: nil)
                    return
                }
                defer { gb_string_free(value) }
                do {
                    let data = Data(bytesNoCopy: value, count: strlen(value), deallocator: .none)
                    let event = try JSONDecoder().decode(BridgeEvent.self, from: data)
                    continuation.resume(returning: event)
                } catch {
                    continuation.resume(throwing: BridgeFailure.unavailable)
                }
            }
        }
    }

    func stop() { gb_stop(pointer) }

    deinit {
        gb_stop(pointer)
        let address = UInt(bitPattern: pointer)
        reader.async { gb_free(OpaquePointer(bitPattern: address)) }
    }

    func discover(_ server: String) -> Bool {
        !server.utf8.contains(0) && gb_discover(pointer, server)
    }

    func beginBrowser(_ method: BrowserMethod) -> Bool {
        switch method {
        case .sso: gb_sso(pointer)
        case .oauth: gb_oauth(pointer)
        }
    }

    func cancelBrowser() -> Bool { gb_cancel_browser(pointer) }

    func login(_ user: String, _ password: String) -> Bool {
        !user.utf8.contains(0) && !password.utf8.contains(0) && gb_login(pointer, user, password)
    }

    func select(_ epoch: UInt64, _ generation: UInt64, _ room: String) -> Bool {
        gb_select(pointer, epoch, generation, room)
    }

    func send(_ epoch: UInt64, _ generation: UInt64, _ request: UInt64, _ body: String) -> Bool {
        !body.utf8.contains(0) && gb_send(pointer, epoch, generation, request, body)
    }

    func sendAttachment(
        _ epoch: UInt64, _ generation: UInt64, _ request: UInt64, _ caption: String,
        _ attachment: DraftAttachment
    )
        async -> Bool
    {
        await Task.detached(priority: .userInitiated) { [self] in
            guard !caption.utf8.contains(0), !attachment.filename.utf8.contains(0) else { return false }
            return attachment.data.withUnsafeBytes { buffer in
                gb_send_attachment(
                    pointer, epoch, generation, request, attachment.filename, caption,
                    buffer.bindMemory(to: UInt8.self).baseAddress, buffer.count)
            }
        }.value
    }

    // Only the preview reader may borrow this buffer. The client and request
    // are retained by its operation until decoding finishes.
    func readImage(
        _ handle: OpaquePointer, _ epoch: UInt64, _ generation: UInt64, _ id: String, _ large: Bool
    ) -> GBImageData {
        gb_preview_read(pointer, handle, epoch, generation, id, large)
    }

    func favorite(_ epoch: UInt64, _ request: UInt64, _ room: String, _ value: Bool) -> Bool {
        gb_favorite(pointer, epoch, request, room, value)
    }

    func refreshSecurity(_ epoch: UInt64, _ request: UInt64) -> Bool {
        gb_security_refresh(pointer, epoch, request)
    }

    func verifySelf(_ epoch: UInt64, _ request: UInt64) -> Bool {
        gb_security_verify_self(pointer, epoch, request)
    }

    func verifyDevice(_ epoch: UInt64, _ request: UInt64, _ device: String) -> Bool {
        !device.utf8.contains(0) && gb_security_verify_device(pointer, epoch, request, device)
    }

    func acceptVerification(_ epoch: UInt64, _ request: UInt64) -> Bool {
        gb_security_accept(pointer, epoch, request)
    }

    func confirmVerification(_ epoch: UInt64, _ request: UInt64) -> Bool {
        gb_security_confirm(pointer, epoch, request)
    }

    func cancelVerification(_ epoch: UInt64, _ request: UInt64, mismatch: Bool) -> Bool {
        gb_security_cancel(pointer, epoch, request, mismatch)
    }

    func recoverSecurity(_ epoch: UInt64, _ request: UInt64, _ key: String) -> Bool {
        !key.utf8.contains(0) && gb_security_recover(pointer, epoch, request, key)
    }

    func setupBackup(_ epoch: UInt64, _ request: UInt64) -> Bool {
        gb_security_setup_backup(pointer, epoch, request)
    }

    func logout(_ epoch: UInt64) -> Bool { gb_logout(pointer, epoch) }
}
