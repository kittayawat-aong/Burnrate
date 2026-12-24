import Alamofire
import Foundation

enum UpdateError: Error, LocalizedError {
    case network(String)
    case server(Int)
    case invalidResponse
    case installerMissing
    case installFailed(String)

    var errorDescription: String? {
        switch self {
        case .network(let message): return "Could not reach GitHub. \(message)"
        case .server(403), .server(429): return "GitHub is limiting requests. Try again in an hour."
        case .server(let code): return "GitHub returned an error (\(code))."
        case .invalidResponse: return "Could not read the latest release."
        case .installerMissing: return "This copy of Burnrate has no installer."
        case .installFailed(let message): return message
        }
    }
}

/// Finds the latest release on GitHub, and installs it with the same
/// install.sh people run by hand, bundled in the app.
enum UpdateService {
    /// How this copy of the app can be updated.
    enum Method {
        case inApp
        case homebrew
        /// Somewhere Burnrate can't replace itself.
        case manual
    }

    static let homebrewCommand = "brew update && brew upgrade --cask burnrate"

    private static let endpoint = "https://api.github.com/repos/kittayawat-aong/Burnrate/releases/latest"
    private static let caskrooms = ["/opt/homebrew/Caskroom/burnrate", "/usr/local/Caskroom/burnrate"]

    // MARK: - Check

    static func fetchLatest() async throws -> AppRelease {
        let headers: HTTPHeaders = [.accept("application/vnd.github+json")]
        let response = await AF.request(endpoint, headers: headers) { $0.timeoutInterval = 20 }
            .serializingData()
            .response

        guard let http = response.response else {
            throw UpdateError.network(response.error?.localizedDescription ?? "Unknown network error.")
        }
        guard http.statusCode == 200 else { throw UpdateError.server(http.statusCode) }
        guard let release = parse(response.data ?? Data()) else { throw UpdateError.invalidResponse }
        return release
    }

    static func parse(_ data: Data) -> AppRelease? {
        guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let tag = root["tag_name"] as? String,
              let version = AppVersion(tag),
              let page = (root["html_url"] as? String).flatMap({ URL(string: $0) }),
              page.scheme == "https" else { return nil }
        return AppRelease(version: version, page: page)
    }

    // MARK: - Install

    static func method(appURL: URL = Bundle.main.bundleURL) -> Method {
        let folder = appURL.deletingLastPathComponent().path
        let isManagedByHomebrew = folder == "/Applications"
            && caskrooms.contains { FileManager.default.fileExists(atPath: $0) }
        if isManagedByHomebrew { return .homebrew }

        // macOS runs quarantined apps from a hidden read-only copy.
        let isTranslocated = appURL.path.contains("/AppTranslocation/")
        let canReplace = appURL.lastPathComponent == "Burnrate.app"
            && FileManager.default.isWritableFile(atPath: folder)
        return !isTranslocated && canReplace ? .inApp : .manual
    }

    /// Runs the installer, which quits this app and opens the new one. It
    /// returns only when nothing had to be replaced, and throws on failure.
    static func install(appURL: URL = Bundle.main.bundleURL) async throws {
        guard let bundledScript = Bundle.main.url(forResource: "install", withExtension: "sh") else {
            throw UpdateError.installerMissing
        }

        // Run a copy, because the bundle is replaced while the script runs.
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("burnrate-update-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let script = folder.appendingPathComponent("install.sh")
        let output = folder.appendingPathComponent("output.txt")
        try FileManager.default.copyItem(at: bundledScript, to: script)
        try Data().write(to: output)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [script.path]
        process.currentDirectoryURL = FileManager.default.temporaryDirectory
        process.environment = ProcessInfo.processInfo.environment.merging(
            ["BURNRATE_DIR": appURL.deletingLastPathComponent().path],
            uniquingKeysWith: { _, new in new }
        )
        // A file, not a pipe: the script keeps writing after this app has quit.
        let outputHandle = try FileHandle(forWritingTo: output)
        defer { try? outputHandle.close() }
        process.standardOutput = outputHandle
        process.standardError = outputHandle

        let status = try await run(process)
        let text = (try? String(contentsOf: output, encoding: .utf8)) ?? ""
        LogService.shared.log(status == 0 ? .info : .error, .update, "Installer finished with status \(status)\n\(text)")
        guard status == 0 else { throw UpdateError.installFailed(errorLine(in: text)) }
    }

    private static func run(_ process: Process) async throws -> Int32 {
        try await withCheckedThrowingContinuation { continuation in
            process.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
            do {
                try process.run()
            } catch {
                process.terminationHandler = nil
                continuation.resume(throwing: error)
            }
        }
    }

    /// The script reports problems as "Error: …".
    private static func errorLine(in output: String) -> String {
        let prefix = "Error: "
        let line = output.split(separator: "\n").last { $0.hasPrefix(prefix) }
        return line.map { String($0.dropFirst(prefix.count)) } ?? "The update did not finish."
    }
}
