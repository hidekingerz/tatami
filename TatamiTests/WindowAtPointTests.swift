import CoreGraphics
import Testing
@testable import Tatami

/// 点の下の窓の持ち主を、窓の一覧（手前から順）から選ぶ。
struct WindowAtPointTests {
    func entry(pid: pid_t, layer: Int = 0, _ bounds: CGRect) -> [String: Any] {
        [
            kCGWindowOwnerPID as String: pid,
            kCGWindowLayer as String: layer,
            kCGWindowBounds as String: bounds.dictionaryRepresentation,
        ]
    }

    func pick(_ windows: [[String: Any]], _ point: CGPoint) -> pid_t? {
        AccessibilityWindowService.ownerPID(in: windows, at: point)
    }

    @Test func 重なっていれば手前の窓の持ち主() {
        let windows = [
            entry(pid: 10, CGRect(x: 0, y: 0, width: 500, height: 500)),
            entry(pid: 20, CGRect(x: 0, y: 0, width: 800, height: 800)),
        ]
        #expect(pick(windows, CGPoint(x: 100, y: 100)) == 10)
        #expect(pick(windows, CGPoint(x: 600, y: 600)) == 20)
    }

    @Test func レイヤー0でない窓は飛ばす() {
        let bounds = CGRect(x: 0, y: 0, width: 500, height: 500)
        let windows = [
            entry(pid: 10, layer: 25, bounds),
            entry(pid: 20, layer: -1, bounds),
            entry(pid: 30, bounds),
        ]
        #expect(pick(windows, CGPoint(x: 100, y: 100)) == 30)
    }

    @Test func どの窓にも入らない点はnil() {
        let windows = [entry(pid: 10, CGRect(x: 0, y: 0, width: 500, height: 500))]
        #expect(pick(windows, CGPoint(x: 900, y: 100)) == nil)
        #expect(pick([], .zero) == nil)
    }

    @Test func 主画面の左や上の画面の負の座標でも選べる() {
        let windows = [
            entry(pid: 10, CGRect(x: 0, y: 0, width: 500, height: 500)),
            entry(pid: 20, CGRect(x: -1920, y: -200, width: 800, height: 600)),
            entry(pid: 30, CGRect(x: 100, y: -1080, width: 800, height: 600)),
        ]
        #expect(pick(windows, CGPoint(x: -1500, y: -100)) == 20)
        #expect(pick(windows, CGPoint(x: 300, y: -800)) == 30)
    }
}
