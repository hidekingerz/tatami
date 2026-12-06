import CoreGraphics
import Funpon
import Testing
@testable import Tatami

/// 位置と倍率の式は funpon の FloatingPanel が持つ。ここでは tatami の標準の大きさだけを確かめる。
@MainActor
struct PickerPanelLayoutTests {
    @Test func 標準の大きさは560かける440() {
        #expect(PickerPanel.baseSize == CGSize(width: 560, height: 440))
    }

    @Test func 特大の大きさ() {
        #expect(FloatingPanel.size(base: PickerPanel.baseSize, scale: TextSize.extraLarge.scale) == CGSize(width: 784, height: 616))
    }

    @Test func ピッカーはFloatingPanel() {
        #expect((PickerPanel.self as AnyClass).isSubclass(of: FloatingPanel.self))
    }
}
