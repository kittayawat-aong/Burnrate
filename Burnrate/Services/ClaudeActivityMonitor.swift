import CoreServices
import Foundation

/// Notices when Claude Code is working by watching its transcript folder,
/// which it writes to with every reply. Only the fact that something changed
/// is used, never the contents.
final class ClaudeActivityMonitor {
    private let folder: URL
    private let onActivity: () -> Void
    private var stream: FSEventStreamRef?

    /// Groups the many writes of one reply into a single callback.
    private static let latency: CFTimeInterval = 2

    init(
        folder: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/projects"),
        onActivity: @escaping () -> Void
    ) {
        self.folder = folder
        self.onActivity = onActivity
    }

    func start() {
        // Already watching.
        guard stream == nil else { return }

        // The stream holds an unretained pointer, so stop() must run before
        // this object goes away. AppDelegate keeps it for the app's lifetime.
        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil,
            release: nil,
            copyDescription: nil
        )
        let callback: FSEventStreamCallback = { _, info, _, _, _, _ in
            guard let info else { return }
            // Delivered on the main queue, set below.
            MainActor.assumeIsolated {
                Unmanaged<ClaudeActivityMonitor>.fromOpaque(info).takeUnretainedValue().onActivity()
            }
        }
        guard let stream = FSEventStreamCreate(
            nil,
            callback,
            &context,
            [folder.path] as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            Self.latency,
            FSEventStreamCreateFlags(kFSEventStreamCreateFlagNone)
        ) else {
            LogService.shared.log(.error, .polling, "Could not watch \(folder.path), so usage only updates on the regular interval")
            return
        }
        FSEventStreamSetDispatchQueue(stream, .main)
        FSEventStreamStart(stream)
        self.stream = stream
    }

    func stop() {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
        self.stream = nil
    }
}
