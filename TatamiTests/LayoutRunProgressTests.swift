import Testing
@testable import Tatami

struct LayoutRunProgressTests {
    func progress(done: Int, total: Int, movesDesktops: Bool = false) -> LayoutRunProgress {
        LayoutRunProgress(set: LayoutSet(name: "連絡"), done: done, total: total, movesDesktops: movesDesktops)
    }

    @Test func 一行だけなら数は出さない() {
        #expect(progress(done: 0, total: 1).message == "連絡 を適用中…")
    }

    @Test func 複数行なら何行目かとescで止められることを出す() {
        #expect(progress(done: 1, total: 3).message == "連絡 を適用中…（2 / 3） ・ esc で中止")
    }

    @Test func 最後の行を運んだあとは総数で止める() {
        #expect(progress(done: 3, total: 3).message == "連絡 を適用中…（3 / 3） ・ esc で中止")
    }

    @Test func デスクトップを移すならマウスに触らないよう頼む() {
        #expect(progress(done: 0, total: 2, movesDesktops: true).message == "連絡 を適用中…（1 / 2） ・ マウスを動かさずにお待ちください ・ esc で中止")
    }

    @Test func 一行だけならescの案内は出さない() {
        #expect(progress(done: 0, total: 1, movesDesktops: true).message == "連絡 を適用中… ・ マウスを動かさずにお待ちください")
    }
}
