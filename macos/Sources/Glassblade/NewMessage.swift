import SwiftUI

struct NewMessage: View {
    let workspace: Workspace
    @ViewState private var recipient = ""
    @FocusState private var enteringRecipient: Bool

    var body: some View {
        let term = recipient.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = term.isEmpty ? [] : workspace.rooms.filter { $0.name.localizedStandardContains(term) }
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Text("To:").foregroundStyle(.secondary)
                TextField("Recipient", text: $recipient, prompt: Text(""))
                    .textFieldStyle(.plain)
                    .focused($enteringRecipient)
                    .onSubmit {
                        if let room = matches.first { workspace.chooseRecipient(room) }
                    }
                Menu {
                    ForEach(workspace.rooms) { room in
                        Button(room.name) { workspace.chooseRecipient(room) }
                    }
                } label: {
                    Label("Choose a Conversation", systemImage: "plus.circle.fill")
                        .labelStyle(.iconOnly)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Choose a conversation")
            }
            .padding(.horizontal, 12)
            .frame(height: 32)
            .glassEffect()
            .padding(.horizontal, 10)
            .padding(.vertical, 6)

            if !term.isEmpty {
                List(matches) { room in
                    Button {
                        workspace.chooseRecipient(room)
                    } label: {
                        HStack(spacing: 10) {
                            Avatar(room: room, size: 32)
                            Text(room.name).fontWeight(.medium)
                            Spacer()
                            Text(room.topic).foregroundStyle(.secondary)
                        }
                        .contentShape(Rectangle())
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                }
                .listStyle(.inset)
                .overlay {
                    if matches.isEmpty { ContentUnavailableView.search(text: term) }
                }
            }
            Spacer(minLength: 0)
            GlassEffectContainer(spacing: 4) {
                DraftBar(room: nil, text: .constant(""))
                    .disabled(true)
                    .padding(10)
            }
        }
        .navigationTitle("New Message")
        .navigationSubtitle(workspace.isLive ? "Choose a joined conversation" : "Offline Preview")
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { workspace.cancelNewMessage() }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .onAppear { enteringRecipient = true }
    }
}
