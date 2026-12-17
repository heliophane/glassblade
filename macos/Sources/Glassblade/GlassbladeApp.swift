import SwiftUI

#if !arch(arm64) || !os(macOS)
    #error("Glassblade requires an Apple silicon Mac.")
#endif

// Use the property wrapper on both SDKs. Standalone Command Line Tools
// ship SwiftUI.State but can omit the SwiftUI macro plugin.
typealias ViewState<Value> = SwiftUI.State<Value>

@main
struct GlassbladeApp: App {
    // Keep drafts alive when the last window closes, until the app quits.
    @ViewState private var session = MatrixSession(preview: CommandLine.arguments.contains("--preview"))

    @ViewState private var searchRequest = false

    var body: some Scene {
        Window("Glassblade", id: "conversations") {
            Group {
                if let workspace = session.workspace {
                    ConversationWindow(
                        workspace: workspace, searchRequest: searchRequest, logout: session.logout
                    )
                    .id(workspace.epoch)
                    .disabled(session.busy)
                    .overlay { if session.busy { ProgressView("Signing out…") } }
                } else {
                    SignIn(session: session)
                }
            }
            .frame(minWidth: 680, minHeight: 440)
            .task { session.start() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) {
                _ in
                session.stop()
            }
        }
        .defaultSize(width: 1000, height: 680)
        .commands {
            SidebarCommands()
            CommandGroup(after: .textEditing) {
                Button("Find a Conversation…") { searchRequest.toggle() }
                    .keyboardShortcut("k")
                    .disabled(session.workspace == nil)
            }
        }
    }
}

private struct ConversationWindow: View {
    @Bindable var workspace: Workspace
    let searchRequest: Bool
    let logout: () -> Void
    @ViewState private var columns = NavigationSplitViewVisibility.all
    @FocusState private var searching: Bool
    @ViewState private var showsInfo = false

    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            Sidebar(workspace: workspace, logout: logout)
                .navigationTitle("Glassblade")
                .navigationSubtitle(workspace.isLive ? workspace.sync.title : "Offline Preview")
                .navigationSplitViewColumnWidth(min: 278, ideal: 304, max: 390)
        } detail: {
            Group {
                if workspace.selection == .newMessage {
                    NewMessage(workspace: workspace)
                } else if let room = workspace.selectedRoom {
                    VStack(spacing: 0) {
                        RoomHeader(room: room, workspace: workspace, showsInfo: $showsInfo)
                        Divider()
                        Conversation(room: room, draft: workspace.draft(for: room.id), workspace: workspace)
                            .id(room.id)
                    }
                    .inspector(isPresented: $showsInfo) { ConversationInfo(room: room) }
                } else if workspace.isLive && workspace.rooms.isEmpty {
                    if workspace.sync == .connecting || workspace.sync == .syncing {
                        ProgressView(workspace.sync.title)
                    } else {
                        ContentUnavailableView(
                            workspace.sync == .connected ? "No Joined Conversations" : workspace.sync.title,
                            systemImage: "bubble.left.and.bubble.right")
                    }
                } else {
                    ContentUnavailableView(
                        "Select a Conversation", systemImage: "bubble.left.and.bubble.right")
                }
            }
            .frame(minWidth: 370, maxWidth: .infinity, maxHeight: .infinity)
        }
        .searchable(text: $workspace.query, placement: .toolbar, prompt: "Search conversations")
        .searchFocused($searching)
        .onSubmit(of: .search) {
            workspace.openFirstResult()
            searching = false
        }
        .alert(
            "Glassblade",
            isPresented: Binding(
                get: { workspace.failure != nil }, set: { if !$0 { workspace.failure = nil } }
            )
        ) {
            Button("OK") { workspace.failure = nil }
        } message: {
            Text(workspace.failure?.description ?? "")
        }
        .onChange(of: searchRequest) {
            columns = .all
            searching = true
        }
    }
}

private struct RoomHeader: View {
    let room: Room
    let workspace: Workspace
    @Binding var showsInfo: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: room.isDirect ? "person" : "number").foregroundStyle(.secondary)
            Text(room.name).font(.title3.bold()).lineLimit(1).layoutPriority(1)
            FavoriteButton(room: room, workspace: workspace)
                .labelStyle(.iconOnly)
                .foregroundStyle(workspace.favorites.contains(room.id) ? Color.orange : Color.secondary)
            if !room.isDirect {
                Divider().frame(height: 18)
                if !room.members.isEmpty {
                    Label(
                        room.members.count == 256 ? "256+" : room.members.count.formatted(),
                        systemImage: "person.2"
                    )
                    .fixedSize().foregroundStyle(.secondary)
                    .help("People shown in conversation info")
                }
                Text(room.topic).lineLimit(1).foregroundStyle(.secondary).help(room.topic)
            }
            Spacer(minLength: 0)
            if room.encrypted == true {
                Image(systemName: "lock").foregroundStyle(.secondary)
                    .accessibilityLabel("End-to-end encrypted")
            }
            Button("Conversation Info", systemImage: "sidebar.right") { showsInfo.toggle() }
                .labelStyle(.iconOnly).keyboardShortcut("i").help("Conversation info")
        }
        .buttonStyle(.plain)
        .labelStyle(.titleAndIcon)
        .padding(.horizontal, 16).frame(height: 48)
    }
}
