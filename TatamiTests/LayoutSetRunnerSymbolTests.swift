import Testing
@testable import Tatami

@MainActor
struct LayoutSetRunnerSymbolTests {
    let a = LayoutRow(bundleIdentifier: "a", appName: "A", action: .leftHalf)
    let b = LayoutRow(bundleIdentifier: "b", appName: "B", action: .rightHalf)

    func result(placed: [LayoutRow], skipped: [LayoutRow] = [], skippedDesktopMoves: Bool = false) -> LayoutRunResult {
        LayoutRunResult(
            set: LayoutSet(name: "s", rows: [a, b]),
            placed: placed,
            skipped: skipped.map { SkippedRow(row: $0, reason: .appNotRunning) },
            failed: [],
            skippedDesktopMoves: skippedDesktopMoves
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

    @Test func デスクトップの移動を飛ばしたら全件配置でも注意() {
        #expect(result(placed: [a, b], skippedDesktopMoves: true).symbolName == "exclamationmark.triangle")
    }
}
