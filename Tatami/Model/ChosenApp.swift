import Foundation

/// 設定の「ほかのアプリを選ぶ…」で選んだアプリ。行に入れる bundle identifier と表示名を持つ。
struct ChosenApp: Equatable, Sendable {
    let bundleIdentifier: String
    let name: String

    /// url がアプリのバンドルでない、または bundle identifier を持たなければ nil。
    init?(url: URL, fileManager: FileManager = .default) {
        guard let identifier = Bundle(url: url)?.bundleIdentifier, !identifier.isEmpty else { return nil }
        bundleIdentifier = identifier
        name = Self.displayName(at: url, fileManager: fileManager)
    }

    /// Finder に出る名前から、末尾の「.app」を除いたもの。
    static func displayName(at url: URL, fileManager: FileManager = .default) -> String {
        let name = fileManager.displayName(atPath: url.path)
        return name.hasSuffix(".app") ? String(name.dropLast(".app".count)) : name
    }
}
