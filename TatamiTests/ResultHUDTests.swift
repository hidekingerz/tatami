import CoreGraphics
import Testing
@testable import Tatami

@MainActor
struct ResultHUDTests {
    let a = LayoutRow(bundleIdentifier: "a", appName: "A", action: .leftHalf)
    let b = LayoutRow(bundleIdentifier: "b", appName: "B", action: .rightHalf)

    func result(placed: [LayoutRow], skipped: [LayoutRow] = []) -> LayoutRunResult {
        LayoutRunResult(
            set: LayoutSet(name: "s", rows: [a, b]),
            placed: placed,
            skipped: skipped.map { SkippedRow(row: $0, reason: .appNotRunning) },
            failed: [],
            skippedDesktopMoves: false
        )
    }

    @Test func 全件配置ならチェック() {
        #expect(result(placed: [a, b]).symbolName == "checkmark.circle")
    }

    @Test func 一部だけ配置なら注意() {
        #expect(result(placed: [a], skipped: [b]).symbolName == "exclamationmark.triangle")
    }

    @Test func 一件も配置できなければバツ() {
        #expect(result(placed: [], skipped: [a, b]).symbolName == "xmark.circle")
    }

    @Test func 配置する行がなければバツ() {
        let empty = LayoutRunResult(set: LayoutSet(name: "s"), placed: [], skipped: [], failed: [], skippedDesktopMoves: false)
        #expect(empty.symbolName == "xmark.circle")
    }

    @Test func HUDは可視領域の下から2割() {
        let origin = ResultHUD.origin(for: CGSize(width: 300, height: 60), in: CGRect(x: 0, y: 0, width: 1000, height: 800))
        #expect(origin == CGPoint(x: 350, y: 160))
    }

    @Test func 副画面でもその画面の中に出る() {
        let visible = CGRect(x: -1440, y: 100, width: 1440, height: 900)
        let size = CGSize(width: 300, height: 60)
        let origin = ResultHUD.origin(for: size, in: visible)
        #expect(visible.contains(CGRect(origin: origin, size: size)))
        #expect(origin == CGPoint(x: -870, y: 280))
    }
}
