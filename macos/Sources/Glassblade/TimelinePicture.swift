import SwiftUI

struct TimelinePicture: View {
    let message: Message
    let workspace: Workspace
    let sticker: Bool
    @ViewState private var image: CGImage?
    @ViewState private var failure: PreviewFailure?
    @ViewState private var retry = 0
    @ViewState private var expanded = false

    var body: some View {
        ZStack {
            if let image {
                let scale = min(1, (sticker ? 145 : 280) / CGFloat(max(image.width, image.height)))
                let picture = Image(decorative: image, scale: 1)
                    .resizable()
                    .frame(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
                    .clipShape(.rect(cornerRadius: sticker ? 0 : 16))
                if sticker {
                    picture.accessibilityLabel(message.text.isEmpty ? "Sticker" : message.text)
                } else {
                    Button {
                        expanded = true
                    } label: {
                        picture
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Open image, \(message.filename ?? "Photo")")
                    .help("Open image")
                    .sheet(isPresented: $expanded) {
                        ImageViewer(message: message, workspace: workspace, preview: image)
                    }
                }
            } else if message.delivery == .sent {
                VStack(spacing: 8) {
                    if let failure {
                        Image(systemName: "photo.badge.exclamationmark").font(.title2)
                        Text(failure.title).foregroundStyle(.secondary)
                        Button("Try Again") { retry += 1 }
                    } else {
                        ProgressView().controlSize(.small).accessibilityLabel("Loading image")
                    }
                }
                .frame(width: 200, height: 134)
                .background(.quaternary, in: .rect(cornerRadius: 16))
            } else {
                Label(message.filename ?? "Image", systemImage: "photo")
            }
        }
        .task(id: retry) {
            guard message.delivery == .sent, image == nil else { return }
            failure = nil
            do {
                image = try await workspace.loadImage(message)
            } catch is CancellationError {
                return
            } catch {
                if !Task.isCancelled { failure = error as? PreviewFailure ?? .unavailable }
            }
        }
        .onDisappear { image = nil }
    }
}

private struct ImageViewer: View {
    let message: Message
    let workspace: Workspace
    let preview: CGImage
    @Environment(\.dismiss) private var dismiss
    @ViewState private var image: CGImage?
    @ViewState private var failure: PreviewFailure?
    @ViewState private var zoomed = false

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Text(message.filename ?? "Image").font(.headline).lineLimit(1)
                Spacer()
                if let failure {
                    Text(failure.title).foregroundStyle(.secondary)
                } else if image == nil {
                    ProgressView().controlSize(.small)
                }
                Button(zoomed ? "Fit" : "Actual Size") { zoomed.toggle() }
                    .disabled(image == nil)
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            if zoomed, let image {
                ScrollView([.horizontal, .vertical]) {
                    Image(decorative: image, scale: 1)
                }
            } else {
                Image(decorative: image ?? preview, scale: 1)
                    .resizable().scaledToFit().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding()
        .frame(minWidth: 480, idealWidth: 760, minHeight: 320, idealHeight: 540)
        .task {
            do {
                image = try await workspace.loadImage(message, large: true)
            } catch {
                if !Task.isCancelled { failure = error as? PreviewFailure ?? .unavailable }
            }
        }
    }
}
