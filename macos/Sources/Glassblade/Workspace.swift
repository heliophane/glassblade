import CoreGraphics
import Foundation
import Observation

// Swift presentation values, scoped to one account.
struct Person: Identifiable, Hashable, Decodable {
    let id: String
    let name: String

    var initials: String {
        name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined()
    }
}

struct Message: Identifiable {
    let id: String
    let author: Person
    let date: Date
    let text: String
    let isMine: Bool
    var delivery: Delivery = .sent
    var isMembership = false
    var picture: Picture?
    enum Picture { case image, sticker }
    var filename: String?

    enum Delivery: String, Decodable { case sent, queued, failed }

    func follows(_ previous: Message?, calendar: Calendar = .current) -> Bool {
        guard let previous, !isMembership, !previous.isMembership, author.id == previous.author.id,
            calendar.isDate(date, inSameDayAs: previous.date)
        else { return false }
        return (0...300).contains(date.timeIntervalSince(previous.date))
    }
}

extension Message: Decodable {
    private enum Keys: CodingKey { case id, author, date, text, mine, content, delivery, filename }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: Keys.self)
        id = try values.decode(String.self, forKey: .id)
        author = try values.decode(Person.self, forKey: .author)
        date = Date(timeIntervalSince1970: try values.decode(Double.self, forKey: .date) / 1000)
        isMine = try values.decode(Bool.self, forKey: .mine)
        delivery = try values.decode(Delivery.self, forKey: .delivery)
        filename = try values.decodeIfPresent(String.self, forKey: .filename)
        let body = try values.decode(String.self, forKey: .text)
        switch try values.decode(String.self, forKey: .content) {
        case "text": text = body
        case "image":
            picture = .image
            text = body
        case "sticker":
            picture = .sticker
            text = body
        case "redacted": text = "Message removed"
        case "undecryptable": text = "Unable to decrypt this message on this device."
        case "membership":
            isMembership = true
            text = "Membership changed"
        case "poll": text = "Poll"
        case "attachment":
            let name = filename ?? "Attachment"
            text = body.isEmpty ? name : name + "\n" + body
        default: text = body.isEmpty ? (filename ?? "Attachment") : body
        }
    }
}

struct Room: Identifiable {
    let id: String
    let name: String
    let topic: String

    enum Kind {
        case group(space: String?, symbol: String)
        case direct(Person)
    }

    let kind: Kind
    var members: [Person]
    var messages: [Message]
    var unread: UInt64 = 0
    var encrypted: Bool? = nil
    var latest: Preview? = nil

    struct Preview: Decodable {
        let author, text, kind: String
        var summary: String {
            switch kind {
            case "image": "Photo"
            case "sticker": "Sticker"
            case "file": text.isEmpty ? "File" : text
            default: text
            }
        }
        let mine: Bool
        let date: UInt64
    }

    var lastActivity: Date? {
        if let latest { return Date(timeIntervalSince1970: Double(latest.date) / 1000) }
        return messages.last?.date
    }

    var isDirect: Bool {
        if case .direct = kind { return true }
        return false
    }

    var spaceName: String? {
        if case .group(let name, _) = kind { return name }
        return nil
    }

    var preview: String {
        let text: String
        let author: String
        if let latest {
            if latest.mine { return "You: \(latest.summary)" }
            text = latest.summary
            author = latest.author
        } else if let last = messages.last {
            if last.isMine { return "You: \(last.text)" }
            text = last.text
            author = last.author.name
        } else {
            if encrypted == nil { return "No messages yet" }
            return topic.isEmpty ? (isDirect ? "Direct message" : "Room") : topic
        }
        if isDirect { return text }
        return "\(author.split(separator: " ").first ?? ""): \(text)"
    }

    func matches(_ query: String) -> Bool {
        query.isEmpty || name.localizedStandardContains(query)
            || topic.localizedStandardContains(query)
    }
}

enum Destination: Hashable {
    case newMessage
    case room(Room.ID)
}

enum ConversationFilter: String, CaseIterable {
    case all = "All Conversations"
    case favorites = "Favorites"
    case rooms = "Rooms"
    case direct = "Direct Messages"
}

@MainActor @Observable
final class Workspace {
    private(set) var rooms: [Room]
    let bridge: MatrixBridge?
    let epoch: UInt64
    let user: String
    var isLive: Bool { bridge != nil }
    private(set) var sync = SyncStatus.connecting
    private(set) var timeline: TimelineUpdate?
    private(set) var generation: UInt64 = 0
    private(set) var limited = false
    var failure: BridgeFailure?
    private var request: UInt64 = 0
    @ObservationIgnored private var pending: [UInt64: (Draft, String, UUID?)] = [:]

    var selection: Destination? {
        didSet {
            guard oldValue != selection, let bridge else { return }
            generation &+= 1
            timeline = nil
            let id = selectedRoom?.id ?? ""
            if !bridge.select(epoch, generation, id) { failure = .unavailable }
        }
    }
    var query = ""
    var filter = ConversationFilter.all
    private(set) var favorites: Set<Room.ID> = []
    @ObservationIgnored private var previousSelection: Destination?
    @ObservationIgnored private var drafts: [Room.ID: Draft] = [:]

    init(rooms: [Room], bridge: MatrixBridge? = nil, epoch: UInt64 = 0, user: String = "") {
        self.bridge = bridge
        self.epoch = epoch
        self.user = user
        // Offline sample order only. Live conversation ordering belongs to Rust.
        self.rooms = rooms
        selection = rooms.first.map { .room($0.id) }
    }

    var selectedRoom: Room? {
        guard case .room(let id) = selection else { return nil }
        guard var room = rooms.first(where: { $0.id == id }) else { return nil }
        if let timeline, timeline.room == id {
            room.messages = timeline.messages
            room.members = timeline.members
        }
        return room
    }

    var results: [Room] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return rooms.filter { room in
            guard room.matches(term) else { return false }
            switch filter {
            case .all: return true
            case .favorites: return favorites.contains(room.id)
            case .rooms: return !room.isDirect
            case .direct: return room.isDirect
            }
        }
    }

    struct RoomSection: Identifiable {
        let id: ConversationFilter
        var rooms: [Room]
    }

    var roomSections: [RoomSection] {
        var grouped: [ConversationFilter: [Room]] = [:]
        for room in results {
            let section: ConversationFilter
            if filter != .all {
                section = filter
            } else if favorites.contains(room.id) {
                section = .favorites
            } else {
                section = room.isDirect ? .direct : .rooms
            }
            grouped[section, default: []].append(room)
        }
        return ConversationFilter.allCases.compactMap { section in
            grouped[section].map { RoomSection(id: section, rooms: $0) }
        }
    }

    func toggleFavorite(_ id: Room.ID) {
        if let bridge {
            request &+= 1
            if !bridge.favorite(epoch, request, id, !favorites.contains(id)) { failure = .favorite }
        } else if !favorites.insert(id).inserted {
            favorites.remove(id)
        }
    }

    func apply(_ update: RoomListUpdate) {
        guard update.epoch == epoch else { return }
        rooms = update.rooms
        favorites = update.favorites
        limited = update.limited
        sync = update.status
        if selection != .newMessage && selectedRoom == nil {
            selection = rooms.first.map { .room($0.id) }
        }
    }

    func apply(_ update: TimelineUpdate) {
        guard update.epoch == epoch, update.generation == generation,
            selection == .room(update.room)
        else { return }
        timeline = update
    }

    func send(in id: Room.ID) {
        guard let bridge, selection == .room(id), timeline?.status == .ready else { return }
        let draft = draft(for: id)
        guard draft.canSend else { return }
        request &+= 1
        let ticket = request
        let caption = draft.text
        draft.sending = true
        pending[ticket] = (draft, caption, draft.attachment?.id)
        if let attachment = draft.attachment {
            Task { [weak self, epoch, generation] in
                if !(await bridge.sendAttachment(epoch, generation, ticket, caption, attachment)) {
                    self?.finish(epoch, ticket, .attachmentUpload)
                }
            }
        } else if !bridge.send(epoch, generation, ticket, caption) {
            finish(epoch, ticket, .queue)
        }
    }

    func finish(_ account: UInt64, _ ticket: UInt64, _ error: BridgeFailure?) {
        guard account == epoch else { return }
        if let (draft, submitted, attachmentID) = pending.removeValue(forKey: ticket) {
            draft.sending = false
            if error == nil {
                if draft.text == submitted { draft.text = "" }
                if draft.attachment?.id == attachmentID { draft.removeAttachment() }
            }
        }
        if let error { failure = error }
    }

    func loadImage(_ message: Message, large: Bool = false) async throws -> CGImage {
        guard let bridge, message.picture != nil, let expected = timeline?.generation,
            expected == generation,
            timeline?.messages.contains(where: { $0.id == message.id && $0.picture == message.picture })
                == true
        else { throw CancellationError() }
        let result = try await ImageRequest().read(
            bridge, epoch: epoch, generation: generation, id: message.id, large: large)
        try Task.checkCancellation()
        guard generation == expected,
            timeline?.messages.contains(where: { $0.id == message.id && $0.picture == message.picture })
                == true
        else { throw CancellationError() }
        return result
    }

    func focusComposer(in id: Room.ID) {
        guard isLive else { return }
        draft(for: id).wantsFocus = true
    }

    func openFirstResult() {
        guard let first = roomSections.first?.rooms.first else { return }
        selection = .room(first.id)
        focusComposer(in: first.id)
        query = ""
    }

    func newMessage() {
        if selection != .newMessage { previousSelection = selection }
        selection = .newMessage
    }

    func cancelNewMessage() {
        guard selection == .newMessage else { return }
        selection = previousSelection
    }

    func chooseRecipient(_ room: Room) {
        query = ""
        filter = .all
        selection = .room(room.id)
        focusComposer(in: room.id)
    }

    // Each editor and sidebar row observes only its own draft.
    func draft(for id: Room.ID) -> Draft {
        if let draft = drafts[id] { return draft }
        let draft = Draft()
        drafts[id] = draft
        return draft
    }
}

@MainActor @Observable
final class Draft {
    var text = ""
    var wantsFocus = false
    var sending = false
    private(set) var attachment: DraftAttachment?
    private(set) var preparing = false
    var attachmentError: BridgeFailure?

    var canAttach: Bool { !sending && !preparing && attachment == nil }

    var canSend: Bool {
        !sending && !preparing
            && (attachment != nil || !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    func attach(_ data: Data) {
        prepare { try DraftAttachment(paste: data) }
    }

    func attach(file: URL) {
        prepare { try DraftAttachment(file: file) }
    }

    private func prepare(_ load: @escaping @Sendable () throws -> DraftAttachment) {
        guard canAttach else { return }
        attachmentError = nil
        preparing = true
        Task { [weak self] in
            defer { self?.preparing = false }
            do {
                let value = try await Task.detached(priority: .userInitiated, operation: load).value
                self?.attachment = value
            } catch {
                self?.attachmentError = error as? BridgeFailure ?? .invalidFile
            }
        }
    }

    func removeAttachment() {
        guard !sending else { return }
        attachment = nil
        attachmentError = nil
    }
}
