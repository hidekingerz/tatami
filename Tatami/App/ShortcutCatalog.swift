// Tatami/App/ShortcutCatalog.swift
import KeyboardShortcuts

/// 設定に出すグローバルなショートカットの欄の一覧と、欄どうしの重複の確認（fuda と同じ形）。
@MainActor
enum ShortcutCatalog {
    struct Entry {
        let name: KeyboardShortcuts.Name
        /// 設定の欄の名前。重複を断る文言にも使う。
        let label: String
        /// オン・オフを切り替えられるコマンドの欄なら、そのコマンド。
        var command: SnapCommand?
    }

    /// コマンドのオン・オフ。記録欄はどのタブにもあるので、AppModel が起動時に 1 つ渡しておく。
    /// nil のあいだは、どのコマンドもオンとして扱う。
    static weak var commandSettings: CommandSettings?

    static let picker = Entry(name: ShortcutRegistrar.pickerName, label: "ピッカーを開く")

    static var commands: [Entry] {
        SnapCommand.allCases.map { Entry(name: $0.shortcutName, label: $0.title, command: $0) }
    }

    /// 設定に出す欄のすべて。セットは増減するので、その時点の一覧を渡す。
    static func all(sets: [LayoutSet]) -> [Entry] {
        [picker] + commands + sets.map { Entry(name: $0.shortcutName, label: $0.name) }
    }

    /// name の欄に shortcut を入れてよいか。ほかの欄で使っていれば、その欄の名前を添えて断る。
    ///
    /// 同じキーを 2 つの欄に入れると、1 回押すだけで両方の動作が続けて走る（ホットキーはキーの組み合わせ単位で
    /// 登録され、同じキーを持つ名前のハンドラは全部呼ばれる）。KeyboardShortcuts は、システムやメインメニューとの
    /// 重複は確かめるが、アプリ内の欄どうしは確かめない。
    ///
    /// オフにしたコマンドに残っているキーも断る。通すと、オンに戻したときに重複ができる。
    /// そのときは文言を分け、キーを消せば使えることを知らせる（オフのコマンドに「使っています」と書くと、
    /// 利用者が見ている状態と合わない。funpon の「設定ウインドウのタブ」）。
    /// すでに重複して入っているものには触らない（新しく入れるときだけ確かめる）。
    ///
    /// - Parameter isEnabled: コマンドがオンか。省くと `commandSettings` に聞く。
    static func validate(
        _ shortcut: KeyboardShortcuts.Shortcut,
        for name: KeyboardShortcuts.Name,
        sets: [LayoutSet],
        isEnabled: (SnapCommand) -> Bool = { ShortcutCatalog.commandSettings?.isEnabled($0) ?? true },
        current: (KeyboardShortcuts.Name) -> KeyboardShortcuts.Shortcut? = { KeyboardShortcuts.getShortcut(for: $0) }
    ) -> KeyboardShortcuts.ValidationResult {
        guard let conflict = all(sets: sets).first(where: { $0.name != name && current($0.name) == shortcut }) else {
            return .allow
        }
        if let command = conflict.command, !isEnabled(command) {
            return .disallow(reason: "このショートカットは、オフにしている「\(conflict.label)」に残っています。「\(conflict.label)」のキーを消してから入れてください。")
        }
        return .disallow(reason: "このショートカットは「\(conflict.label)」で使っています。別のキーを選んでください。")
    }
}
