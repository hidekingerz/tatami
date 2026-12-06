import AppKit
import Foundation
import Testing
@testable import Tatami

@MainActor
struct SettingsPaneTests {
    @Test func タブは一般ショートカットセット権限の順() {
        #expect(SettingsPane.allCases.map(\.label) == ["一般", "ショートカット", "セット", "権限"])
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

    @Test func 高さを変えても上端は動かない() {
        let current = NSRect(x: 100, y: 400, width: 420, height: 337)
        let grown = SettingsTabViewController.frame(resizing: current, contentHeightDelta: 164)
        #expect(grown.maxY == current.maxY)
        #expect(grown.height == 501)
        #expect(grown.minX == current.minX)
        #expect(grown.width == current.width)

        let shrunk = SettingsTabViewController.frame(resizing: grown, contentHeightDelta: -264)
        #expect(shrunk.maxY == current.maxY)
        #expect(shrunk.height == 237)
    }
}
