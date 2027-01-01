import Foundation
import Funpon
import KeyboardShortcuts
import SwiftUI
import Testing
@testable import Tatami

/// funpon の決まりに合わせた動き。
@MainActor
struct FunponAdoptionTests {
    // MARK: - 検索欄と重なるキー（funpon #24）

    @Test func カーソルが検索欄の末尾にあるときだけ右矢印をパネルで使う() {
        let query = "mi"
        #expect(PickerState.caretIsAtEnd(of: "", selection: nil))
        #expect(PickerState.caretIsAtEnd(of: query, selection: nil), "位置がわからないときは、末尾として扱う")
        #expect(PickerState.caretIsAtEnd(of: query, selection: TextSelection(insertionPoint: query.endIndex)))
        #expect(!PickerState.caretIsAtEnd(of: query, selection: TextSelection(insertionPoint: query.startIndex)))
        #expect(!PickerState.caretIsAtEnd(of: query, selection: TextSelection(insertionPoint: query.index(after: query.startIndex))))
        // 文字を選んでいるあいだの → は、選択を外す動きなので検索欄に任せる
        #expect(!PickerState.caretIsAtEnd(of: query, selection: TextSelection(range: query.startIndex..<query.endIndex)))
    }

    // MARK: - まとまりの見出し（funpon #35）

    @Test func お気に入りとそれ以外の両方があるときだけ見出しを出す() {
        #expect(PickerState.sectionTitles(isFavorite: [true, true, false], query: "") == [0: "お気に入り", 2: "すべての区画"])
        #expect(PickerState.sectionTitles(isFavorite: [false, false], query: "") == [:])
        #expect(PickerState.sectionTitles(isFavorite: [true, true], query: "") == [:])
        #expect(PickerState.sectionTitles(isFavorite: [], query: "") == [:])
    }

    @Test func 検索中は見出しを出さない() {
        #expect(PickerState.sectionTitles(isFavorite: [true, false], query: "右") == [:])
    }

    // MARK: - HUD の文言（funpon #31、#41）

    @Test func 利用者が付けた名前は鉤括弧で囲む() {
        #expect(HUDText.quoted("作業") == "「作業」")
    }

    @Test func 英字で終わるアプリの名前のあとだけ空白を入れる() {
        #expect(HUDText.subject("Safari") == "Safari ")
        #expect(HUDText.subject("Microsoft Teams") == "Microsoft Teams ")
        #expect(HUDText.subject("メモ") == "メモ")
        #expect(HUDText.subject("") == "")
    }

    @Test func 理由は一件ずつ改行し二件を超えるぶんは件数にする() {
        #expect(HUDText.lines(result: "結果", reasons: [], maxReasons: 2) == "結果")
        #expect(HUDText.lines(result: "結果", reasons: ["a", "b"], maxReasons: 2) == "結果\na\nb")
        #expect(HUDText.lines(result: "結果", reasons: ["a", "b", "c", "d"], maxReasons: 2) == "結果\na\nb\nほか 2 件")
    }

    // MARK: - グローバルなショートカットが何もできなかったとき（funpon #39）

    @Test func 何もできなかった理由を決める() {
        #expect(ShortcutBlock.forSnap(isBusy: false, isActive: false) == nil)
        #expect(ShortcutBlock.forSnap(isBusy: true, isActive: false) == .busy)
        #expect(ShortcutBlock.forSnap(isBusy: false, isActive: true) == .ownWindowIsFront)
        #expect(ShortcutBlock.forSnap(isBusy: true, isActive: true) == .busy)
    }

    @Test func 理由の文言は何が起きたかと次にすることを書く() {
        for block in [ShortcutBlock.busy, .ownWindowIsFront] {
            let lines = block.hudMessage.split(separator: "\n")
            #expect(lines.count == 2)
            #expect(!block.hudMessage.contains("。"), "1 行が 1 文なので「。」を付けない")
        }
        // 適用中の断りは、キーでもジェスチャーでも出るので、キーの言い方をしない
        #expect(ShortcutBlock.busy.hudMessage == "セットを適用しているので、実行できません\n適用が終わってから、もう一度実行してください")
    }

    // MARK: - オフのコマンドに残るキー（funpon #29）

    @Test func オフのコマンドに残るキーは文言を分けて断る() {
        let shortcut = KeyboardShortcuts.Shortcut(.v, modifiers: [.control, .option])
        let current: (KeyboardShortcuts.Name) -> KeyboardShortcuts.Shortcut? = {
            $0 == SnapCommand.maximize.shortcutName ? shortcut : nil
        }
        let title = SnapCommand.maximize.title

        let off = ShortcutCatalog.validate(
            shortcut, for: SnapCommand.topHalf.shortcutName, sets: [], isEnabled: { $0 != .maximize }, current: current
        )
        #expect(off == .disallow(reason: "このショートカットは、オフにしている「\(title)」に残っています。「\(title)」のキーを消してから入れてください。"))

        let on = ShortcutCatalog.validate(
            shortcut, for: SnapCommand.topHalf.shortcutName, sets: [], isEnabled: { _ in true }, current: current
        )
        #expect(on == .disallow(reason: "このショートカットは「\(title)」で使っています。別のキーを選んでください。"))
    }

    @Test func オフの行でキーを記録したらオンにする() {
        #expect(CommandRow.turnsOn(afterRecording: true, isOn: false))
        #expect(!CommandRow.turnsOn(afterRecording: true, isOn: true))
        #expect(!CommandRow.turnsOn(afterRecording: false, isOn: false), "× で消したときは、オフのまま")
    }

    // MARK: - 初めての起動（funpon #40）

    @Test func 初めての起動で一回だけ設定を開く() throws {
        let suite = "tatami.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(FirstLaunch.consume(defaults: defaults))
        #expect(!FirstLaunch.consume(defaults: defaults))
    }

    @Test func すでに使っている利用者には開かない() throws {
        for key in [PickerTab.defaultsKey, TextSize.pickerDefaultsKey, LayoutSetStore.key, FavoriteRegions.key, CommandSettings.key(for: .maximize)] {
            let suite = "tatami.tests.\(UUID().uuidString)"
            let defaults = try #require(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            defaults.set("x", forKey: key)
            #expect(!FirstLaunch.consume(defaults: defaults), "\(key) が保存されていれば、すでに使っている")
        }
    }

    // MARK: - 権限タブの文言（funpon #38）

    @Test func 権限タブは項目名と今の状態を書く() {
        #expect(PermissionsText.trusted == "アクセシビリティ権限: 許可済み")
        #expect(PermissionsText.untrusted == "アクセシビリティ権限: 未許可")
        #expect(PermissionsText.rearranges(isOn: true).hasSuffix(": オン"))
        #expect(PermissionsText.rearranges(isOn: false).hasSuffix(": オフ"))
        #expect(PermissionsText.switchesSpace(isOn: true).hasSuffix(": オン"))
        #expect(PermissionsText.desktopShortcuts(.allEnabled) == "「デスクトップ N へ切り替え」のショートカット: オン")
        #expect(PermissionsText.desktopShortcuts(.missing([2, 3])) == "「デスクトップ 2、3 へ切り替え」のショートカット: オフ")
        #expect(PermissionsText.desktopShortcuts(.notUsed).hasSuffix("使うセットがないので不要"))
    }

    // MARK: - 選択の読み上げ（funpon #36）

    @Test func 行の見出しを読み上げに使う() {
        #expect(PickerItem.set(LayoutSet(name: "作業")).title == "作業")
        #expect(PickerItem.region(.leftHalf).title == SnapAction.leftHalf.title)
    }
}
