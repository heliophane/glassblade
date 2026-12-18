import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct Conversation: View {
    let room: Room
    @Bindable var draft: Draft
    let workspace: Workspace
    @ViewState private var position = ScrollPosition(edge: .bottom)
    @ViewState private var showsJump = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                if workspace.timeline?.limited == true {
                    Text("Showing the latest 300 messages").font(.caption).foregroundStyle(.secondary)
                }
                ForEach(room.messages.enumerated(), id: \.element.id) { index, message in
                    let previous = index > 0 ? room.messages[index - 1] : nil
                    let next = index + 1 < room.messages.count ? room.messages[index + 1] : nil
                    MessageRow(
                        message: message, previous: previous, workspace: workspace,
                        endsGroup: next?.follows(message) != true, isDirect: room.isDirect)
                }
            }
            .scrollTargetLayout()
            .frame(maxWidth: 820)
            .padding(.horizontal, 18)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity)
        }
        .clipped()
        .scrollPosition($position)
        .defaultScrollAnchor(.bottom, for: .initialOffset)
        .onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.contentSize.height - geometry.visibleRect.maxY > 100
        } action: { _, awayFromBottom in
            showsJump = awayFromBottom
        }
        .onChange(of: room.messages.last?.id) {
            if !showsJump { position.scrollTo(edge: .bottom) }
        }
        .overlay {
            if room.messages.isEmpty {
                switch workspace.isLive ? workspace.timeline?.status ?? .loading : .ready {
                case .loading: ProgressView("Opening conversation…")
                case .retrying: ProgressView("Reconnecting…")
                case .failed, .unavailable:
                    ContentUnavailableView("Conversation Unavailable", systemImage: "exclamationmark.bubble")
                case .ready:
                    ContentUnavailableView("No Messages Yet", systemImage: "bubble.left.and.bubble.right")
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            GlassEffectContainer(spacing: 4) {
                DraftBar(
                    room: room, text: $draft.text,
                    send: workspace.isLive ? { workspace.send(in: room.id) } : nil,
                    canSend: workspace.timeline?.status == .ready && draft.canSend,
                    liveDraft: workspace.isLive ? draft : nil
                )
                .padding(10)
                .overlay(alignment: .topTrailing) {
                    if showsJump {
                        Button {
                            withAnimation(reduceMotion ? nil : .snappy) {
                                position.scrollTo(edge: .bottom)
                            }
                        } label: {
                            Label("Jump to Latest", systemImage: "arrow.down")
                                .labelStyle(.iconOnly)
                        }
                        .buttonStyle(.glass)
                        .buttonBorderShape(.circle)
                        .controlSize(.large)
                        .help("Jump to latest message")
                        .padding(.trailing, 10)
                        .offset(y: -40)
                    }
                }
            }
        }
    }
}

private struct MessageRow: View {
    let message: Message
    let previous: Message?
    let workspace: Workspace
    let endsGroup: Bool
    let isDirect: Bool
    @Environment(\.outgoingBubbleColor) private var outgoingBubbleColor
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    private var startsDay: Bool {
        guard let previous else { return true }
        return !Calendar.current.isDate(message.date, inSameDayAs: previous.date)
    }

    var body: some View {
        let continuation = message.follows(previous)
        VStack(spacing: 0) {
            if startsDay || message.date.timeIntervalSince(previous?.date ?? message.date) > 3600 {
                HStack(spacing: 4) {
                    Text(message.date, format: .dateTime.weekday(.wide).month(.abbreviated).day())
                        .fontWeight(.medium)
                    Text(message.date, style: .time)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
                .padding(.vertical, 10)
            }
            if message.isMembership {
                Text(message.text)
                    .font(.callout).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, isDirect ? 12 : 48).padding(.vertical, 6)
            } else {
                HStack(alignment: .top, spacing: 8) {
                    if message.isMine {
                        Spacer(minLength: 60)
                    } else if !isDirect {
                        Avatar(person: message.author, size: 28)
                            .opacity(continuation ? 0 : 1)
                    }
                    VStack(alignment: message.isMine ? .trailing : .leading, spacing: 3) {
                        if !message.isMine && !isDirect && !continuation {
                            Text(message.author.name)
                                .font(.callout.weight(.semibold))
                                .foregroundStyle(Avatar.tint(for: message.author.id))
                                .padding(.leading, 12)
                        }
                        if let kind = message.picture {
                            TimelinePicture(message: message, workspace: workspace, sticker: kind == .sticker)
                                .id(message.delivery)
                        }
                        if message.picture == nil || (message.picture == .image && !message.text.isEmpty) {
                            Text(message.text)
                                .font(.body)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                                .foregroundStyle(message.isMine ? Color.white : Color.primary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 9)
                                .background {
                                    UnevenRoundedRectangle(
                                        topLeadingRadius: continuation ? 5 : 16,
                                        bottomLeadingRadius: endsGroup ? 16 : 5,
                                        bottomTrailingRadius: 16, topTrailingRadius: 16
                                    )
                                    .fill(
                                        message.isMine
                                            ? outgoingBubbleColor.fill(
                                                for: colorScheme, contrast: colorSchemeContrast)
                                            : Color(nsColor: .quaternaryLabelColor)
                                    )
                                    .scaleEffect(x: message.isMine ? -1 : 1)
                                }
                                .help(message.date.formatted(date: .abbreviated, time: .shortened))
                        }
                        if message.isMine && message.delivery != .sent {
                            Text(message.delivery == .failed ? "Not sent" : "Queued")
                                .font(.caption)
                                .foregroundStyle(message.delivery == .failed ? Color.red : Color.secondary)
                        }
                    }
                    if !message.isMine { Spacer(minLength: 44) }
                }
                .padding(.top, continuation ? 2 : 9)
                .accessibilityElement(children: message.picture == nil ? .combine : .contain)
                .accessibilityLabel("\(message.author.name), \(message.date, style: .time), \(message.text)")
            }
        }
    }
}

struct DraftBar: View {
    let room: Room?
    @Binding var text: String
    var send: (() -> Void)? = nil
    var canSend = false
    var liveDraft: Draft?
    @ViewState private var choosingFile = false
    @ViewState private var focusRequest = 0
    @FocusState private var editing: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let draft = liveDraft {
                if let attachment = draft.attachment {
                    HStack(spacing: 10) {
                        if let thumbnail = attachment.thumbnail {
                            Image(decorative: thumbnail, scale: 2)
                                .resizable().scaledToFit().frame(maxWidth: 140, maxHeight: 86)
                                .clipShape(.rect(cornerRadius: 10))
                        } else {
                            Image(systemName: "doc.fill").font(.title).foregroundStyle(.secondary)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(attachment.filename).lineLimit(1).truncationMode(.middle)
                            Text(
                                ByteCountFormatter.string(
                                    fromByteCount: Int64(attachment.data.count), countStyle: .file)
                            )
                            .font(.caption).foregroundStyle(.secondary)
                        }
                        if draft.sending {
                            ProgressView().controlSize(.small)
                        } else {
                            Button(
                                "Remove Attachment", systemImage: "xmark.circle.fill",
                                action: draft.removeAttachment
                            )
                            .labelStyle(.iconOnly).buttonStyle(.plain).help("Remove attachment")
                        }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("Attachment ready to send")
                    .padding(.leading, 40)
                } else if draft.preparing {
                    ProgressView("Preparing attachment…").controlSize(.small)
                } else if let error = draft.attachmentError {
                    HStack {
                        Text(error.description).font(.callout)
                        Button("Dismiss") { draft.attachmentError = nil }
                    }
                }
            }
            controls
        }
        .task(id: liveDraft?.wantsFocus) {
            guard let draft = liveDraft, draft.wantsFocus else { return }
            // Let the list finish processing its click before moving focus.
            await Task.yield()
            guard !Task.isCancelled else { return }
            draft.wantsFocus = false
            focusEditor()
        }
    }

    private func focusEditor() {
        if liveDraft != nil { focusRequest += 1 } else { editing = true }
    }

    private var prompt: String {
        guard let room else { return "Message" }
        return "Message " + (room.isDirect ? "" : "#") + room.name
    }

    private var controls: some View {
        HStack(alignment: .bottom, spacing: 4) {
            Menu {
                if let draft = liveDraft {
                    Button("Attach File…", systemImage: "paperclip") {
                        choosingFile = true
                    }
                    .disabled(!draft.canAttach)
                    Button("Paste Image", systemImage: "photo.on.rectangle") {
                        if let data = PasteEditor.image(from: .general) {
                            draft.attach(data)
                        } else {
                            draft.attachmentError = .invalidImage
                        }
                        focusEditor()
                    }
                    .disabled(!draft.canAttach)
                }
                if let last = room?.messages.last {
                    Button("Quote Last Message", systemImage: "text.quote") {
                        text += (text.isEmpty ? "" : "\n") + "> " + last.text + "\n"
                        focusEditor()
                    }
                }
                Button("Copy Draft", systemImage: "doc.on.doc") {
                    let pasteboard = NSPasteboard.general
                    pasteboard.clearContents()
                    pasteboard.setString(text, forType: .string)
                }
                .disabled(text.isEmpty)
            } label: {
                Label("Draft Actions", systemImage: "plus.circle")
                    .labelStyle(.iconOnly)
                    .frame(width: 30, height: 30)
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .frame(width: 30, height: 30)
            .padding(.vertical, 5)
            .help("Attachments and draft actions")
            .fileImporter(isPresented: $choosingFile, allowedContentTypes: [.data]) { result in
                guard let draft = liveDraft else { return }
                switch result {
                case .success(let url): draft.attach(file: url)
                case .failure(let error):
                    if (error as? CocoaError)?.code != .userCancelled { draft.attachmentError = .invalidFile }
                }
                focusEditor()
            }

            Group {
                if let draft = liveDraft {
                    ZStack(alignment: .leading) {
                        if text.isEmpty {
                            Text(draft.attachment == nil ? prompt : "Add a caption…").lineLimit(1)
                                .padding(.horizontal, 4)
                                .foregroundStyle(.tertiary).allowsHitTesting(false).accessibilityHidden(true)
                        }
                        MessageEditor(
                            text: $text, focusRequest: focusRequest,
                            send: {
                                if canSend { send?() }
                            }
                        ) { data in
                            if !draft.canAttach {
                                NSSound.beep()
                            } else {
                                draft.attach(data)
                            }
                        }
                    }
                } else {
                    TextField(
                        room == nil ? "" : prompt,
                        text: $text, axis: .vertical
                    )
                    .textFieldStyle(.plain)
                    .focused($editing)
                    .lineLimit(1...5)
                    .accessibilityLabel("Message draft")
                    .accessibilityHint(
                        send == nil
                            ? "Drafts are kept until you quit. Sending is unavailable in this preview."
                            : "Press Command Return to send."
                    )
                    .padding(.horizontal, 4)
                    .padding(.vertical, 12)
                    .contentShape(.rect)
                    .onTapGesture { editing = true }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 40)

            if let draft = liveDraft {
                Button {
                    choosingFile = true
                } label: {
                    Label("Attach File…", systemImage: "paperclip")
                        .labelStyle(.iconOnly).frame(width: 30, height: 30).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .padding(.vertical, 5)
                .disabled(!draft.canAttach).help("Attach file")
            }
            Button {
                focusEditor()
                DispatchQueue.main.async { NSApp.orderFrontCharacterPalette(nil) }
            } label: {
                Label("Emoji & Symbols", systemImage: "face.smiling")
                    .labelStyle(.iconOnly)
                    .frame(width: 30, height: 30)
            }
            .buttonStyle(.plain)
            .padding(.vertical, 5)
            .help("Emoji & Symbols")
            Button {
                send?()
            } label: {
                Label("Send", systemImage: canSend ? "paperplane.fill" : "paperplane")
                    .labelStyle(.iconOnly)
                    .foregroundStyle(canSend ? Color.accentColor : Color.secondary)
                    .frame(width: 30, height: 30)
                    .contentShape(.rect)
            }
            .keyboardShortcut(.return, modifiers: .command)
            .buttonStyle(.plain)
            .disabled(!canSend || send == nil)
            .padding(.vertical, 5)
            .help("Send message (Return)")
        }
        .padding(.horizontal, 6)
        .glassEffect(.regular, in: .rect(cornerRadius: 13))
    }
}

extension Color {
    /// Default fill for the current user's message bubbles (#249E5C).
    static let outgoingBubble = BubbleColor.green.fill()
}
