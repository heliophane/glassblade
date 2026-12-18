import SwiftUI

extension ConversationFilter {
    fileprivate var title: String { self == .all ? "Home" : rawValue }
    fileprivate var icon: String {
        switch self {
        case .all: "house"
        case .favorites: "star"
        case .rooms: "number"
        case .direct: "bubble.left.and.bubble.right"
        }
    }
}

struct Sidebar: View {
    @Bindable var workspace: Workspace
    let logout: () -> Void
    let openSettings: (SettingsTab?) -> Void

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 9) {
                ForEach(ConversationFilter.allCases, id: \.self) { filter in
                    let active = workspace.filter == filter
                    Button {
                        workspace.filter = filter
                    } label: {
                        Label(filter.title, systemImage: filter.icon)
                            .labelStyle(.iconOnly).font(.title3)
                            .frame(width: 36, height: 36)
                            .background(
                                active ? Color.accentColor.opacity(0.18) : .clear,
                                in: .rect(cornerRadius: 10)
                            )
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .help(filter.title)
                    .accessibilityAddTraits(active ? .isSelected : [])
                    .overlay(alignment: .leading) {
                        if active {
                            Capsule().fill(.primary).frame(width: 3, height: 18).offset(x: -8)
                        }
                    }
                }
                Spacer()
                Button {
                    openSettings(nil)
                } label: {
                    Label("Settings", systemImage: "gearshape")
                        .labelStyle(.iconOnly).font(.title3)
                        .frame(width: 36, height: 36)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .help("Settings (⌘,)")
                .accessibilityLabel("Settings")
            }
            .padding(.vertical, 8)
            .frame(width: 54)
            .background(.primary.opacity(0.045))
            Divider()
            VStack(spacing: 0) {
                HStack {
                    Text(workspace.filter.title).font(.title3.bold()).lineLimit(1)
                    Spacer()
                    Button("New Message", systemImage: "plus") { workspace.newMessage() }
                        .labelStyle(.iconOnly).buttonStyle(.plain)
                        .keyboardShortcut("n").help("New message")
                }
                .padding(.horizontal, 14).frame(height: 48)
                roomList
                if workspace.isLive {
                    Divider()
                    if workspace.limited { Text("Showing the first 2,048 conversations").font(.caption) }
                    AccountMenu(workspace: workspace, logout: logout, openSettings: openSettings)
                }
            }
        }
    }

    private var roomList: some View {
        let sections = workspace.roomSections
        let composing = workspace.selection == .newMessage
        return List(selection: $workspace.selection) {
            if composing {
                Label("New Message", systemImage: "square.and.pencil")
                    .frame(height: 36).tag(Destination.newMessage)
            }
            ForEach(sections) { section in
                Section {
                    ForEach(section.rooms) { room in
                        RoomRow(room: room, draft: workspace.draft(for: room.id))
                            .contentShape(.rect)
                            .simultaneousGesture(
                                TapGesture().onEnded {
                                    workspace.focusComposer(in: room.id)
                                }
                            )
                            .tag(Destination.room(room.id))
                            .contextMenu { FavoriteButton(room: room, workspace: workspace) }
                    }
                } header: {
                    if workspace.filter == .all { Text(section.id.title) }
                }
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        .overlay {
            if sections.isEmpty && !composing && !workspace.rooms.isEmpty {
                Text(workspace.query.isEmpty ? "No conversations here" : "No matches")
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct FavoriteButton: View {
    let room: Room
    let workspace: Workspace

    var body: some View {
        let favorite = workspace.favorites.contains(room.id)
        Button {
            workspace.toggleFavorite(room.id)
        } label: {
            Label(
                favorite ? "Remove from Favorites" : "Add to Favorites",
                systemImage: favorite ? "star.fill" : "star")
        }
        .help(favorite ? "Remove from favorites" : "Add to favorites")
    }
}

private struct RoomRow: View {
    let room: Room
    let draft: Draft
    var body: some View {
        HStack(spacing: 10) {
            Avatar(room: room, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(room.name).fontWeight(room.unread > 0 ? .bold : .medium)
                Group {
                    if draft.text.isEmpty && draft.attachment == nil && !draft.preparing {
                        Text(room.preview)
                    } else {
                        Label("Draft", systemImage: "pencil")
                    }
                }
                .font(.callout).foregroundStyle(.secondary)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            if room.unread > 0 {
                Text(room.unread, format: .number)
                    .font(.caption.bold()).foregroundStyle(.white)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Color.accentColor, in: .capsule)
                    .fixedSize().accessibilityLabel("\(room.unread) unread")
            }
        }
        .frame(height: 40)
        .accessibilityElement(children: .combine)
    }
}

struct Avatar: View {
    private let symbol: String?
    private let initials: String
    private let color: Color
    private let size: CGFloat

    init(room: Room, size: CGFloat) {
        switch room.kind {
        case .group:
            symbol = room.encrypted == true ? "lock" : "number"
            initials = ""
            color = Self.tint(for: room.id)
        case .direct(let person):
            symbol = nil
            initials = person.initials
            color = Self.tint(for: person.id)
        }
        self.size = size
    }

    init(person: Person, size: CGFloat) {
        symbol = nil
        initials = person.initials
        color = Self.tint(for: person.id)
        self.size = size
    }

    static func tint(for id: String) -> Color {
        let colors: [Color] = [.indigo, .purple, .blue, .teal, .brown, .orange, .green]
        return colors[id.utf8.reduce(0) { ($0 + Int($1)) % colors.count }]
    }

    var body: some View {
        ZStack {
            if let symbol {
                RoundedRectangle(cornerRadius: size * 0.26).fill(color.opacity(0.16))
                Image(systemName: symbol).font(.system(size: size * 0.46, weight: .medium))
                    .foregroundStyle(color)
            } else {
                Circle().fill(color)
                Circle().fill(.black.opacity(0.18))
                Text(initials).font(.system(size: size * 0.38, weight: .semibold))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct ConversationInfo: View {
    let room: Room

    var body: some View {
        List {
            VStack(spacing: 8) {
                Avatar(room: room, size: 64)
                Text(room.name).font(.title3.bold())
                Text(room.topic).foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.vertical)
            Section("People") {
                ForEach(room.members) { person in
                    HStack {
                        Avatar(person: person, size: 28)
                        Text(person.name)
                    }
                }
            }
            if let encrypted = room.encrypted {
                if encrypted {
                    Label("End-to-end encrypted", systemImage: "lock.fill")
                } else {
                    Label("Encryption not confirmed", systemImage: "lock.open")
                }
            } else {
                Section("Offline Preview") {
                    Text("These are sample conversations. Drafts disappear when you quit.")
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .listStyle(.inset)
        .scrollContentBackground(.hidden)
        .inspectorColumnWidth(min: 220, ideal: 260, max: 340)
    }
}
