import CGlassblade
import Darwin
import Foundation
import ImageIO
import UniformTypeIdentifiers

struct DraftAttachment: Sendable {
    static let byteLimit = 24 * 1024 * 1024
    let id = UUID()
    let filename: String
    let data: Data
    let thumbnail: CGImage?

    // Snapshot the selected file so later edits cannot change what gets sent.
    init(file url: URL) throws {
        guard url.isFileURL else { throw BridgeFailure.invalidFile }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        // Inspect the open descriptor. Picker URLs can carry stale metadata.
        let descriptor = url.withUnsafeFileSystemRepresentation { path in
            guard let path else { return Int32(-1) }
            return Darwin.open(path, O_RDONLY | O_CLOEXEC | O_NONBLOCK | O_NOFOLLOW)
        }
        guard descriptor >= 0 else { throw BridgeFailure.invalidFile }
        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? file.close() }
        var info = stat()
        guard fstat(descriptor, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_size > 0 else {
            throw BridgeFailure.invalidFile
        }
        guard info.st_size <= Self.byteLimit else { throw BridgeFailure.attachmentLimit }
        let size = Int(info.st_size)
        guard let bytes = try file.read(upToCount: size + 1), bytes.count == size else {
            throw BridgeFailure.invalidFile
        }
        filename = url.lastPathComponent
        data = bytes
        if UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) == true,
            let source = CGImageSourceCreateWithData(bytes as CFData, nil)
        {
            thumbnail = try? Self.render(source, side: 280)
        } else {
            thumbnail = nil
        }
    }

    // Do not forward clipboard metadata or alternate screenshot representations.
    init(paste data: Data) throws {
        guard data.count <= 96 * 1024 * 1024 else { throw BridgeFailure.attachmentLimit }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
            let width = info[kCGImagePropertyPixelWidth] as? Int,
            let height = info[kCGImagePropertyPixelHeight] as? Int,
            width > 0, height > 0
        else { throw BridgeFailure.invalidImage }
        guard width <= 8192, height <= 8192, width * height <= 16 * 1024 * 1024 else {
            throw BridgeFailure.attachmentLimit
        }
        let bytes = NSMutableData()
        guard let output = CGImageDestinationCreateWithData(bytes, UTType.png.identifier as CFString, 1, nil)
        else { throw BridgeFailure.invalidImage }
        CGImageDestinationAddImage(output, try Self.render(source, side: max(width, height)), nil)
        guard CGImageDestinationFinalize(output) else { throw BridgeFailure.invalidImage }
        guard bytes.length <= Self.byteLimit else { throw BridgeFailure.attachmentLimit }
        filename = "Screenshot.png"
        self.data = bytes as Data
        thumbnail = try Self.render(source, side: 280)
    }

    private static func render(_ source: CGImageSource, side: Int) throws -> CGImage {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: side,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { throw BridgeFailure.invalidImage }
        return image
    }
}

enum PreviewFailure: Error {
    case unavailable, limit, corrupt

    var title: String {
        switch self {
        case .unavailable: "Couldn’t load image"
        case .limit: "Image is too large"
        case .corrupt: "Unreadable image"
        }
    }
}

// The operation owns the only read. Rust synchronizes cancellation and retains
// the PNG until the last reference to this request is released.
final class ImageRequest: @unchecked Sendable {
    private static let workers: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "dev.glassblade.images"
        queue.maxConcurrentOperationCount = 3
        queue.qualityOfService = .userInitiated
        return queue
    }()
    private let handle = gb_preview_new()
    deinit { gb_preview_free(handle) }

    func read(_ bridge: MatrixBridge, epoch: UInt64, generation: UInt64, id: String, large: Bool) async throws
        -> CGImage
    {
        try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { continuation in
                Self.workers.addOperation { [self] in
                    guard let handle else {
                        continuation.resume(throwing: PreviewFailure.unavailable)
                        return
                    }
                    let result = bridge.readImage(handle, epoch, generation, id, large)
                    guard result.status == 0, let bytes = result.bytes else {
                        let failure: PreviewFailure =
                            switch result.status {
                            case 2: .limit
                            case 3: .corrupt
                            default: .unavailable
                            }
                        continuation.resume(throwing: failure)
                        return
                    }
                    let data = withExtendedLifetime(self) { Data(bytes: bytes, count: result.len) }
                    guard let source = CGImageSourceCreateWithData(data as CFData, nil),
                        let image = CGImageSourceCreateImageAtIndex(
                            source, 0,
                            [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
                    else {
                        continuation.resume(throwing: PreviewFailure.corrupt)
                        return
                    }
                    continuation.resume(returning: image)
                }
            }
        } onCancel: {
            if let handle = self.handle { gb_preview_cancel(handle) }
        }
    }
}
