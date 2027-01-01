import AppKit
import Testing
@testable import Tatami

/// メニューに出す権限の状態が、今の状態に追いつくか。
/// メニューを開いた通知はすべての TrustStatus に届くので、テストを並べて走らせない。
@MainActor
@Suite(.serialized)
struct TrustStatusTests {
    @Test func 最初は今の状態() {
        let permission = FakePermission()
        #expect(TrustStatus(permission: permission).isTrusted)
        permission.isTrusted = false
        #expect(!TrustStatus(permission: permission).isTrusted)
    }

    @Test func 読み直すまでは前の状態のまま() {
        let permission = FakePermission()
        let status = TrustStatus(permission: permission)
        permission.isTrusted = false
        #expect(status.isTrusted)
        status.refresh()
        #expect(!status.isTrusted)
    }

    /// メニューが出る前に（通知の中で）読み直す。
    @Test func メニューを開いたらその場で読み直す() {
        let permission = FakePermission()
        let status = TrustStatus(permission: permission)
        permission.isTrusted = false
        NotificationCenter.default.post(name: NSMenu.didBeginTrackingNotification, object: NSMenu())
        #expect(!status.isTrusted)
    }

    /// 通知は変更が反映される少し前に届く。すぐ読むと変更前の判定をつかむので、待ってから読む。
    @Test func 権限が変わった通知のあとは少し待ってから読み直す() async throws {
        let permission = FakePermission()
        let status = TrustStatus(permission: permission, settleDelay: .milliseconds(60))
        permission.isTrusted = false
        status.permissionDidChange()
        // 同じメインアクターの上で続けて見るので、待っている Task はまだ走っていない。
        #expect(status.isTrusted, "通知の直後はまだ読まない")
        try await Task.sleep(for: .milliseconds(300))
        #expect(!status.isTrusted)
    }

    /// 取り消しを見つけたらポーリングを始め、再び許可されたら通知を待たずに追いつく。
    @Test func 取り消されたあと再び許可されたら追いつく() async throws {
        let permission = FakePermission()
        let status = TrustStatus(permission: permission, pollInterval: .milliseconds(5))
        permission.isTrusted = false
        status.refresh()
        #expect(!status.isTrusted)

        permission.isTrusted = true
        try await Task.sleep(for: .milliseconds(100))
        #expect(status.isTrusted)
    }

    /// 1 回で見張りが切れず、変わるたびに、変わったあとの値で呼ぶ。
    @Test func 変わるたびに知らせる() async throws {
        let permission = FakePermission()
        let status = TrustStatus(permission: permission, pollInterval: .seconds(60))
        var seen: [Bool] = []
        status.onEachChange { [unowned status] in seen.append(status.isTrusted) }

        for trusted in [false, true, false] {
            permission.isTrusted = trusted
            status.refresh()
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(seen == [false, true, false])
    }
}
