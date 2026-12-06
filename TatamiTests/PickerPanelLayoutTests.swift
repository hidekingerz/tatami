import CoreGraphics
import Testing
@testable import Tatami

@MainActor
struct PickerPanelLayoutTests {
    @Test func 大の大きさは基準の1点2倍() {
        #expect(PickerPanel.size(for: .large) == CGSize(width: 672, height: 528))
    }

    @Test func 標準の大きさは基準のまま() {
        #expect(PickerPanel.size(for: .standard) == PickerPanel.baseSize)
    }

    @Test func 主画面では中央より1割上() {
        let origin = PickerPanel.origin(for: CGSize(width: 560, height: 440), in: CGRect(x: 0, y: 0, width: 1000, height: 800))
        #expect(origin == CGPoint(x: 220, y: 260))
    }

    @Test func 左にある副画面でもその画面の中に出る() {
        let visible = CGRect(x: -1440, y: 100, width: 1440, height: 900)
        let size = CGSize(width: 560, height: 440)
        let origin = PickerPanel.origin(for: size, in: visible)
        #expect(origin == CGPoint(x: -1000, y: 420))
        #expect(visible.contains(CGRect(origin: origin, size: size)))
    }
}
