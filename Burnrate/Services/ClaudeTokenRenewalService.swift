import Foundation

enum ClaudeTokenRenewalError: Error, LocalizedError {
    case cliNotFound
    case failed(status: Int32)

    var errorDescription: String? {
        switch self {
        case .cliNotFound: return "Claude Code CLI not found"
        case .failed(let status): return "Claude Code CLI exited with status \(status)"
        }
    }
}

/// Renews Claude Code's expired access token by asking the CLI to make one
/// tiny request. The CLI refreshes and stores its own token as part of that,
/// so Burnrate never touches the single-use refresh token (which would force
/// the CLI to log in again). Each call uses a very small amount of quota.
enum ClaudeTokenRenewalService {
    private static let timeoutSeconds: TimeInterval = 90

    /// Returns once the CLI has completed its request.
    static func renew() async throws {
        guard let executable = findExecutable() else { throw ClaudeTokenRenewalError.cliNotFound }

        let process = Process()
        process.executableURL = executable
        process.arguments = [
            "-p", "Reply with: ok",
            "--model", "haiku",
            "--tools", "",
            "--strict-mcp-config",
            "--no-session-persistence"
        ]
        // A neutral directory, so no project's CLAUDE.md or settings load.
        process.currentDirectoryURL = FileManager.default.temporaryDirectory
        // GUI apps get a minimal PATH; npm installs of the CLI need `node`.
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = "/opt/homebrew/bin:/usr/local/bin:" + (environment["PATH"] ?? "/usr/bin:/bin")
        process.environment = environment
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice

        let status: Int32 = try await withCheckedThrowingContinuation { continuation in
            process.terminationHandler = { @Sendable finished in
                continuation.resume(returning: finished.terminationStatus)
            }
            do {
                try process.run()
            } catch {
                process.terminationHandler = nil
                continuation.resume(throwing: error)
                return
            }
            // A hung CLI is killed; the termination handler then resumes.
            DispatchQueue.global().asyncAfter(deadline: .now() + timeoutSeconds) { @Sendable in
                if process.isRunning { process.terminate() }
            }
        }

        guard status == 0 else { throw ClaudeTokenRenewalError.failed(status: status) }
    }

    private static func findExecutable() -> URL? {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let candidates = [
            "/opt/homebrew/bin/claude",
            "/usr/local/bin/claude",
            "\(home)/.local/bin/claude",
            "\(home)/.claude/local/claude"
        ]
        return candidates
            .first { FileManager.default.isExecutableFile(atPath: $0) }
            .map { URL(fileURLWithPath: $0) }
    }
}
