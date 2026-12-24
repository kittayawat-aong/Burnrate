import Foundation

/// A version such as 1.0.16, compared number by number so 1.0.10 is newer than 1.0.9.
struct AppVersion: Comparable, CustomStringConvertible {
    private let parts: [Int]

    /// Accepts "1.0.16" and tags like "v1.0.16". Nil for anything else.
    init?(_ text: String) {
        let digits = text.hasPrefix("v") ? String(text.dropFirst()) : text
        let numbers = digits.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
        guard !numbers.isEmpty, !numbers.contains(nil) else { return nil }
        parts = numbers.compactMap { $0 }
    }

    /// The running app's version.
    static var current: AppVersion? {
        let text = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
        return text.flatMap { AppVersion($0) }
    }

    var description: String { parts.map(String.init).joined(separator: ".") }

    /// Missing parts count as 0, so 1.1 equals 1.1.0.
    private func part(_ index: Int) -> Int {
        index < parts.count ? parts[index] : 0
    }

    static func < (lhs: AppVersion, rhs: AppVersion) -> Bool {
        for index in 0..<max(lhs.parts.count, rhs.parts.count) where lhs.part(index) != rhs.part(index) {
            return lhs.part(index) < rhs.part(index)
        }
        return false
    }

    static func == (lhs: AppVersion, rhs: AppVersion) -> Bool {
        !(lhs < rhs) && !(rhs < lhs)
    }
}

/// A published Burnrate release.
struct AppRelease {
    let version: AppVersion
    /// The release page, with its notes.
    let page: URL
}
