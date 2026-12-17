import Foundation

enum SampleConversations {
    static func rooms(now: Date = .now) -> [Room] {
        let me = Person(id: "me", name: "You")
        let maya = Person(id: "maya", name: "Maya Chen")
        let leo = Person(id: "leo", name: "Leo Park")
        let sam = Person(id: "sam", name: "Sam Rivera")
        let ines = Person(id: "ines", name: "Inés Torres")
        let theo = Person(id: "theo", name: "Theo Brooks")

        func room(
            _ id: String, _ name: String, _ topic: String, kind: Room.Kind,
            people: [Person], lines: [(Int, Person, String)]
        ) -> Room {
            let messages = lines.map { minutes, author, text in
                Message(
                    id: "\(id)-\(minutes)", author: author,
                    date: now.addingTimeInterval(-60 * Double(minutes)),
                    text: text, isMine: author.id == me.id
                )
            }
            return Room(
                id: id, name: name, topic: topic, kind: kind, members: people + [me],
                messages: messages
            )
        }

        return [
            room(
                "general", "General", "Day-to-day design talk",
                kind: .group(space: "Design Team", symbol: "number"), people: [maya, leo, sam, ines, theo],
                lines: [
                    (1515, maya, "How are the new icons coming along?"),
                    (1502, me, "I’ve got a first pass ready for review."),
                    (1490, sam, "Let’s go through them together tomorrow."),
                    (87, leo, "I put the latest sketches in Critique."),
                    (79, maya, "Can we try the smaller icons in the sidebar?"),
                    (72, me, "I’ll try that this afternoon. Anything else before Thursday’s review?"),
                    (
                        65, sam,
                        "Release notes for 2.4 are in Announcements. Please take a look before Friday."
                    ),
                    (32, maya, "How’s the new sign-in screen looking?"),
                    (28, leo, "I tightened up the spacing."),
                    (27, leo, "The button now lines up with the text fields."),
                    (14, maya, "Much better. Let’s keep that version."),
                    (9, me, "Great, I’ll check the icons first thing tomorrow."),
                    (6, sam, "What time are we meeting?"),
                    (2, leo, "Standup moved to 10. See you then!"),
                ]
            ),
            room(
                "maya", maya.name, "Direct message", kind: .direct(maya), people: [maya],
                lines: [
                    (68, me, "Did you find your camera?"),
                    (24, maya, "It was in the bike basket the whole time."),
                    (12, maya, "I’ll bring it Saturday 📷"),
                ]
            ),
            room(
                "critique", "Critique", "Prints, sketches and works in progress",
                kind: .group(space: "Design Team", symbol: "paintpalette.fill"), people: [ines, maya],
                lines: [
                    (145, ines, "The first proofs are here!"),
                    (134, me, "How did the ink look on the textured paper?"),
                    (115, ines, "A little softer. I like it."),
                    (44, maya, "I’ll stop by the studio after lunch."),
                ]
            ),
            room(
                "ines", ines.name, "Direct message", kind: .direct(ines), people: [ines],
                lines: [
                    (350, ines, "Are you going to the book fair?"),
                    (275, me, "Yes! Sunday afternoon."),
                    (182, ines, "Let’s meet by the entrance."),
                ]
            ),
            room(
                "announcements", "Announcements", "Team updates and releases",
                kind: .group(space: "Design Team", symbol: "megaphone.fill"), people: [theo, sam],
                lines: [
                    (1820, theo, "We’re on track for Friday."),
                    (1480, sam, "Release notes for 2.4 are ready to review."),
                ]
            ),
            room(
                "theo", theo.name, "Direct message", kind: .direct(theo), people: [theo],
                lines: [
                    (2190, me, "Thanks for lending me the headphones."),
                    (1990, theo, "Anytime!"),
                ]
            ),
            room(
                "research", "Research", "Interviews and usability studies",
                kind: .group(space: "Design Team", symbol: "magnifyingglass"), people: [sam, ines], lines: []
            ),
        ]
    }
}
