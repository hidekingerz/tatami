import KeyboardShortcuts
import Testing
@testable import Tatami

/// 設定で、同じショートカットを 2 つの欄に入れられないこと。
/// 入れられると、1 回押すだけで両方の動作が続けて走る。
@MainActor
struct ShortcutCatalogTests {
    private let shortcut = KeyboardShortcuts.Shortcut(.v, modifiers: [.control, .option])
    private let other = KeyboardShortcuts.Shortcut(.s, modifiers: [.control, .option])
    private let set = LayoutSet(name: "作業", rows: [])

    /// 保存済みのショートカットの代わり。実際の設定（UserDefaults）には触らない。
    private func stored(_ pairs: [KeyboardShortcuts.Name: KeyboardShortcuts.Shortcut]) -> (KeyboardShortcuts.Name) -> KeyboardShortcuts.Shortcut? {
        { pairs[$0] }
    }

    private let refusedByPicker = KeyboardShortcuts.ValidationResult
        .disallow(reason: "このショートカットは「ピッカーを開く」で使っています。別のキーを選んでください。")

    @Test func ほかのコマンドで使っていれば断る() {
        let result = ShortcutCatalog.validate(
            shortcut, for: SnapCommand.topHalf.shortcutName, sets: [],
            current: stored([SnapCommand.maximize.shortcutName: shortcut])
        )
        #expect(result == .disallow(reason: "このショートカットは「\(SnapCommand.maximize.title)」で使っています。別のキーを選んでください。"))
    }

    @Test func ピッカーを開くキーと同じなら断る() {
        let result = ShortcutCatalog.validate(
            shortcut, for: SnapCommand.topHalf.shortcutName, sets: [],
            current: stored([ShortcutRegistrar.pickerName: shortcut])
        )
        #expect(result == refusedByPicker)
    }

    @Test func セットで使っていれば断る() {
        let result = ShortcutCatalog.validate(
            shortcut, for: ShortcutRegistrar.pickerName, sets: [set],
            current: stored([set.shortcutName: shortcut])
        )
        #expect(result == .disallow(reason: "このショートカットは「作業」で使っています。別のキーを選んでください。"))
    }

    @Test func セットの欄でもほかの欄との重複を断る() {
        let result = ShortcutCatalog.validate(
            shortcut, for: set.shortcutName, sets: [set],
            current: stored([ShortcutRegistrar.pickerName: shortcut])
        )
        #expect(result == refusedByPicker)
    }

    @Test func 同じ欄への入れ直しは通す() {
        let result = ShortcutCatalog.validate(
            shortcut, for: ShortcutRegistrar.pickerName, sets: [set],
            current: stored([ShortcutRegistrar.pickerName: shortcut])
        )
        #expect(result == .allow)
    }

    @Test func どの欄でも使っていなければ通す() {
        let result = ShortcutCatalog.validate(
            other, for: SnapCommand.topHalf.shortcutName, sets: [set],
            current: stored([ShortcutRegistrar.pickerName: shortcut, set.shortcutName: shortcut])
        )
        #expect(result == .allow)
    }

    /// 設定に出す欄がすべて一覧に入っている。入っていない欄とは重複を確かめられない。
    @Test func 一覧は全部の欄を含む() {
        let names = ShortcutCatalog.all(sets: [set]).map(\.name)
        #expect(names.count == 1 + SnapCommand.allCases.count + 1)
        #expect(Set(names).count == names.count)
        #expect(names.contains(ShortcutRegistrar.pickerName))
        #expect(names.contains(set.shortcutName))
        for command in SnapCommand.allCases {
            #expect(names.contains(command.shortcutName), "\(command.title)")
        }
    }
}
