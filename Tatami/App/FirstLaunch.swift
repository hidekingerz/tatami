// Tatami/App/FirstLaunch.swift
import Foundation
import Funpon

/// 初めての起動かどうか。初めての起動では、設定ウインドウを 1 回開く（funpon の「初めての起動」）。
///
/// tatami は Dock に出ないので、起動しても窓が出ない。メニューバーのアイコンに気づかないと、次にすることがわからない。
/// ピッカーを開くキーには既定の値がないので、キーを割り当てるタブを開く。
@MainActor
enum FirstLaunch {
    /// 起動したことがあるかを覚えておくキー。
    static let launchedKey = "hasLaunchedBefore"

    /// 初めての起動なら true を返し、起動したことを保存する。2 回目からは false。
    ///
    /// このキーを入れる前から使っている利用者には開かない。ほかの設定が 1 つでも保存されていれば、
    /// 初めての起動ではないとみなす。
    static func consume(defaults: UserDefaults) -> Bool {
        guard !defaults.bool(forKey: launchedKey) else { return false }
        defaults.set(true, forKey: launchedKey)
        return !knownKeys.contains { defaults.object(forKey: $0) != nil }
    }

    /// tatami が保存する設定のキー。どれかがあれば、すでに使っている。
    static var knownKeys: [String] {
        [PickerTab.defaultsKey, TextSize.pickerDefaultsKey, LayoutSetStore.key, FavoriteRegions.key]
            + SnapCommand.allCases.map(CommandSettings.key(for:))
    }
}
