import Foundation
import Testing

@testable import Glassblade

@MainActor
struct WorkspaceTests {
    @Test func emptyWorkspace() {
        let workspace = Workspace(rooms: [])
        workspace.openFirstResult()
        #expect(workspace.selectedRoom == nil)
        #expect(workspace.results.isEmpty)
    }

    @Test func searchByNameAndTopic() {
        let workspace = Workspace(rooms: SampleConversations.rooms())
        workspace.query = "  Ines  "
        #expect(workspace.results.map(\.name) == ["Inés Torres"])
        workspace.query = "USABILITY studies"
        #expect(workspace.results.map(\.name) == ["Research"])
        workspace.openFirstResult()
        #expect(workspace.selectedRoom?.name == "Research")
        #expect(workspace.query.isEmpty)
        #expect(workspace.results.count == workspace.rooms.count)
    }

    @Test func noMatchPreservesSelectionAndQuery() {
        let workspace = Workspace(rooms: SampleConversations.rooms())
        let initial = workspace.selection
        workspace.query = "nothing here"
        workspace.openFirstResult()
        #expect(workspace.selection == initial)
        #expect(workspace.query == "nothing here")
    }

    @Test func draftsSurviveSwitchingBetweenIdenticallyNamedRooms() {
        let rooms = ["a", "b"].map {
            Room(
                id: $0, name: "Club", topic: "", kind: .group(space: "Design Team", symbol: "leaf"),
                members: [], messages: [])
        }
        let workspace = Workspace(rooms: rooms)
        workspace.draft(for: "a").text = "First"
        workspace.selection = .room("b")
        #expect(workspace.selectedRoom?.id == "b")
        #expect(workspace.draft(for: "b").text.isEmpty)
        workspace.draft(for: "b").text = "Second"
        workspace.draft(for: "a").text = "Late edit"
        #expect(workspace.draft(for: "b").text == "Second")
        workspace.selection = .room("a")
        #expect(workspace.draft(for: "a").text == "Late edit")
        workspace.draft(for: "a").text = ""
        #expect(workspace.draft(for: "a").text.isEmpty)
        #expect(Workspace(rooms: rooms).draft(for: "b").text.isEmpty)
    }

    @Test func sampleIdentityIsIndependentOfLaunchTime() {
        let rooms = SampleConversations.rooms(now: .distantPast)
        let later = SampleConversations.rooms(now: .now)
        let ids = rooms.flatMap(\.messages).map(\.id)
        #expect(Set(ids).count == ids.count)
        #expect(ids == later.flatMap(\.messages).map(\.id))
        #expect(Set(rooms.map(\.id)).count == rooms.count)
    }

    @Test func filtersCombineWithSearchAndFavorites() {
        let workspace = Workspace(rooms: SampleConversations.rooms())
        workspace.filter = .rooms
        #expect(workspace.results.map(\.name) == ["General", "Critique", "Announcements", "Research"])
        workspace.filter = .direct
        #expect(workspace.results.map(\.id) == ["maya", "ines", "theo"])
        workspace.toggleFavorite("maya")
        workspace.toggleFavorite("general")
        workspace.filter = .favorites
        #expect(workspace.results.map(\.id) == ["general", "maya"])
        workspace.query = "Maya"
        #expect(workspace.results.map(\.id) == ["maya"])
        workspace.toggleFavorite("maya")
        #expect(workspace.results.isEmpty)
    }

    @Test func homeSectionsKeepFavoritesUniqueAndSearchFollowsVisibleOrder() {
        let workspace = Workspace(rooms: SampleConversations.rooms())
        workspace.toggleFavorite("critique")
        workspace.toggleFavorite("ines")
        let sections = workspace.roomSections
        #expect(sections.map(\.id) == [.favorites, .rooms, .direct])
        #expect(sections.first?.rooms.map(\.id) == ["critique", "ines"])
        let ids = sections.flatMap(\.rooms).map(\.id)
        #expect(ids.count == workspace.rooms.count)
        #expect(Set(ids) == Set(workspace.rooms.map(\.id)))
        workspace.openFirstResult()
        #expect(workspace.selection == .room("critique"))
        workspace.filter = .direct
        #expect(workspace.roomSections.map(\.id) == [.direct])
        #expect(workspace.roomSections.first?.rooms.map(\.id) == ["maya", "ines", "theo"])
    }

    @Test func composingPreservesExistingDraftAndCancelRestoresSelection() {
        let workspace = Workspace(rooms: SampleConversations.rooms())
        let previous = workspace.selection
        workspace.draft(for: "maya").text = "Unfinished"
        workspace.filter = .rooms
        workspace.query = "general"
        workspace.newMessage()
        workspace.newMessage()
        #expect(workspace.selectedRoom == nil)
        workspace.cancelNewMessage()
        #expect(workspace.selection == previous)
        #expect(workspace.query == "general")
        workspace.newMessage()
        workspace.chooseRecipient(workspace.rooms[1])
        #expect(workspace.selectedRoom?.id == "maya")
        #expect(workspace.draft(for: "maya").text == "Unfinished")
        #expect(workspace.query.isEmpty)
        #expect(workspace.filter == .all)
    }

    @Test func groupPreviewIncludesSenderButDirectPreviewDoesNot() {
        let rooms = SampleConversations.rooms()
        #expect(rooms[0].preview.hasPrefix("Leo: "))
        #expect(rooms[1].preview == rooms[1].messages.last?.text)
        #expect(rooms.last?.preview == "No messages yet")
    }

    @Test func bubbleGroupingUsesAuthorIdentityAndTime() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        func message(_ id: String, _ seconds: TimeInterval) -> Message {
            Message(
                id: "\(id)-\(seconds)", author: Person(id: id, name: "Same Name"),
                date: Date(timeIntervalSince1970: seconds), text: "", isMine: false)
        }
        let first = message("a", 0)
        #expect(!first.follows(nil))
        #expect(message("a", 300).follows(first, calendar: calendar))
        #expect(!message("a", 301).follows(first, calendar: calendar))
        #expect(!message("b", 10).follows(first, calendar: calendar))
        #expect(!first.follows(message("a", -1), calendar: calendar))
    }
}
