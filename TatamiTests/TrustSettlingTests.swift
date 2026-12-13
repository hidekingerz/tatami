import Testing
@testable import Tatami

/// 権限が変わった通知の直後は読まない。読むと、変更前の答えをつかんで持ち続けてしまう。
struct TrustSettlingTests {
    private let start = ContinuousClock.now

    @Test func 通知がなければ毎回読む() {
        var settling = TrustSettling()
        var answer = true
        #expect(settling.value(now: start) { answer })
        answer = false
        #expect(!settling.value(now: start + .seconds(1)) { answer })
    }

    @Test func 通知の直後は読まずに前の値を返す() {
        var settling = TrustSettling()
        var reads = 0
        #expect(settling.value(now: start) { reads += 1; return true })
        settling.permissionChanged(now: start + .seconds(1))
        // 取り消された直後。ここで読むと古い答え（許可）をつかむので、読まない。
        #expect(settling.value(now: start + .seconds(1) + .milliseconds(10)) { reads += 1; return false })
        #expect(reads == 1)
    }

    @Test func 通知から時間がたてば読み直す() {
        var settling = TrustSettling()
        #expect(settling.value(now: start) { true })
        settling.permissionChanged(now: start + .seconds(1))
        let later = start + .seconds(1) + TrustSettling.window
        #expect(!settling.value(now: later) { false })
        // 読み直した値を覚える。
        settling.permissionChanged(now: later + .seconds(1))
        #expect(!settling.value(now: later + .seconds(1)) { true })
    }

    @Test func まだ読んでいなければ通知の直後でも読む() {
        var settling = TrustSettling()
        settling.permissionChanged(now: start)
        #expect(settling.value(now: start) { true })
    }
}
