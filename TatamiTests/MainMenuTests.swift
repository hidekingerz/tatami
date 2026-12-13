import AppKit
import Testing
@testable import Tatami

/// SwiftUI が入れる標準のメインメニューから、終了や非表示の項目を外してあるか。
/// メインメニューは画面に出ないので、残っていると、ピッカーや設定を開いたままの ⌘Q や ⌘H で
/// 何が起きたか分からないまま tatami が終了したり隠れたりする。
@MainActor
struct MainMenuTests {
    private func mainMenuItems() throws -> [NSMenuItem] {
        func flatten(_ menu: NSMenu) -> [NSMenuItem] {
            menu.items.flatMap { [$0] + ($0.submenu.map(flatten) ?? []) }
        }
        return flatten(try #require(NSApp.mainMenu))
    }

    @Test func 終了と非表示としまうはメインメニューにない() throws {
        let removed: Set<Selector> = [
            #selector(NSApplication.terminate(_:)),
            #selector(NSApplication.hide(_:)),
            #selector(NSApplication.hideOtherApplications(_:)),
            #selector(NSWindow.performMiniaturize(_:)),
        ]
        let found = try mainMenuItems().filter { $0.action.map(removed.contains) ?? false }
        #expect(found.map(\.title) == [])
    }

    /// ピッカーや設定ウィンドウがキーを受けているあいだ、⌘, で設定を開けるようにしてある。
    @Test func 設定はコマンドカンマでメインメニューにある() throws {
        let settings = try mainMenuItems().first { $0.keyEquivalent == "," }
        #expect(settings?.title == "設定…")
        #expect(settings?.keyEquivalentModifierMask == .command)
    }

    @Test func 編集メニューにペーストが残る() throws {
        let paste = try mainMenuItems().first { $0.action == #selector(NSText.paste(_:)) }
        #expect(paste?.keyEquivalent == "v")
    }
}
