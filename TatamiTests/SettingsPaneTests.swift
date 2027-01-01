import Foundation
import Testing
@testable import Tatami

@MainActor
struct SettingsPaneTests {
    @Test func タブは一般ショートカットジェスチャーセット権限の順() {
        #expect(SettingsPane.allCases.map(\.label) == ["一般", "ショートカット", "ジェスチャー", "セット", "権限"])
    }

    @Test func 区画の編集はショートカットタブ() {
        #expect(SettingsRoute.shortcuts(category: .thirds).pane == .shortcuts)
    }

    @Test func セットの編集はセットタブ() {
        #expect(SettingsRoute.layoutSet(id: UUID()).pane == .layoutSets)
        #expect(SettingsRoute.layoutSet(id: nil).pane == .layoutSets)
    }

    @Test func タブを直接指定() {
        #expect(SettingsRoute.pane(.permissions).pane == .permissions)
    }

    @Test func 行き先をナビゲーションに預ける() {
        let navigation = SettingsNavigation()
        let id = UUID()
        navigation.receive(.layoutSet(id: id))
        #expect(navigation.pendingSetID == id)
        #expect(navigation.pendingCategory == nil)
        navigation.receive(.shortcuts(category: .sixths))
        #expect(navigation.pendingCategory == .sixths)
    }

    @Test func ルートがなければ前回のタブ() {
        #expect(SettingsPane.tabIndex(for: nil) == nil)
    }

    @Test func ルートの行き先のタブ番号() {
        #expect(SettingsPane.tabIndex(for: .pane(.general)) == 0)
        #expect(SettingsPane.tabIndex(for: .shortcuts(category: .halves)) == 1)
        #expect(SettingsPane.tabIndex(for: .pane(.gestures)) == 2)
        #expect(SettingsPane.tabIndex(for: .layoutSet(id: nil)) == 3)
        #expect(SettingsPane.tabIndex(for: .pane(.permissions)) == 4)
    }
}
