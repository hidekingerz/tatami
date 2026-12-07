import Testing
@testable import Tatami

struct SnapFailureMessageTests {
    @Test func 権限がなければ許可を促す() {
        #expect(SnapFailure.notTrusted.hudMessage == "アクセシビリティの許可がないので、ウィンドウを動かせません")
    }

    @Test func 対象がなければそう伝える() {
        #expect(SnapFailure.noTargetWindow.hudMessage == "対象のウィンドウがありません")
    }

    @Test func そのほかは動かせなかったと伝える() {
        #expect(SnapFailure.noScreen.hudMessage == "ウィンドウを動かせませんでした。もう一度試してください。")
    }
}
