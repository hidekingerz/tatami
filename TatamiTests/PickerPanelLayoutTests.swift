import CoreGraphics
import Foundation
import Funpon
import Testing
@testable import Tatami

/// 位置と倍率の式は funpon の FloatingPanel が持つ。ここでは tatami の大きさと、保存した文字サイズからの通しを確かめる。
@MainActor
final class PickerPanelLayoutTests {
    let suiteName = "dev.hidekingerz.tatamiTests.PickerPanelLayout.\(UUID().uuidString)"
    let defaults: UserDefaults
    init() { defaults = UserDefaults(suiteName: suiteName)! }
    deinit { UserDefaults.standard.removePersistentDomain(forName: suiteName) }

    @Test func 標準の大きさは560かける440() {
        #expect(PickerPanel.baseSize == CGSize(width: 560, height: 440))
    }

    @Test func 保存した特大から大きさを決める() {
        defaults.set("extraLarge", forKey: "picker.textSize")
        #expect(PickerPanel.currentSize(defaults) == CGSize(width: 784, height: 616))
    }

    @Test func 未設定なら大の大きさ() {
        #expect(PickerPanel.currentSize(defaults) == CGSize(width: 672, height: 528))
    }
}
