// Tatami/System/TrustStatus.swift
import AppKit
import Observation

/// メニューに出す Accessibility 権限の状態。OS に問い合わせた結果を持ち、変化に追いつく。
///
/// 追いつく経路は 3 つある。
/// - 未許可のあいだのポーリング（`TrustPoller`）。許可されたら止まる。
/// - TCC の分散通知。届いた直後は古い判定が返るので、少し待ってから読む（`TrustSettling`）。
/// - メニューを開いたとき。許可済みのあいだはポーリングが止まっているので、取り消しはここで拾う。
///
/// スナップ時の判定は SnapEngine が毎回 OS に問い合わせるので、この値には依存しない。
@MainActor
@Observable
final class TrustStatus {
    private(set) var isTrusted: Bool

    @ObservationIgnored private let permission: any PermissionChecking
    @ObservationIgnored private let pollInterval: Duration
    @ObservationIgnored private let settleDelay: Duration
    @ObservationIgnored private var poller: TrustPoller?

    /// - Parameter settleDelay: 分散通知のあと、読み直すまでの待ち時間。`PermissionGate` が読むのを控える
    ///   あいだ（`TrustSettling.window`）より少し長くする。
    init(
        permission: any PermissionChecking,
        pollInterval: Duration = .seconds(1),
        settleDelay: Duration = TrustSettling.window + .milliseconds(100)
    ) {
        self.permission = permission
        self.pollInterval = pollInterval
        self.settleDelay = settleDelay
        isTrusted = permission.isTrusted

        // アクセシビリティ権限が変わると TCC がこの分散通知を投げる。
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.accessibility.api"), object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.permissionDidChange() }
        }

        // メニューを開いたら読み直す（funpon の決まり）。メニューが出る前に状態を変えたいので、
        // Task に載せず通知の中でその場で読む。右クリックメニューなどでも届くが、軽い問い合わせなので絞らない。
        NotificationCenter.default.addObserver(
            forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
        }
    }

    /// 権限が変わった通知が届いた。すぐには読まない。通知は変更が反映される少し前に届くので、
    /// すぐ読むと変更前の判定をつかみ、それが次の通知まで残る。
    func permissionDidChange() {
        Task { [weak self, settleDelay] in
            try? await Task.sleep(for: settleDelay)
            self?.refresh()
        }
    }

    /// 権限状態を OS から読み直す。取り消されていたら、再び許可されるまでのポーリングを始める。
    func refresh() {
        let trusted = permission.isTrusted
        if trusted != isTrusted {
            isTrusted = trusted
        }
        if !trusted, poller == nil {
            watchUntilGranted()
        }
    }

    /// `isTrusted` が変わるたびに、変わったあとで action を呼ぶ。この TrustStatus があるあいだ続く。
    func onEachChange(_ action: @escaping @MainActor () -> Void) {
        withObservationTracking {
            _ = isTrusted
        } onChange: { [weak self] in
            // ここは値が変わる直前に 1 回だけ呼ばれる。変わったあとで知らせ、見張り直す。
            Task { @MainActor in
                guard let self else { return }
                action()
                self.onEachChange(action)
            }
        }
    }

    /// 許可されるまで一定間隔で権限を読み直す。許可を検知したら状態を更新して止まる。
    func watchUntilGranted() {
        let poller = TrustPoller(permission: permission, interval: pollInterval) { [weak self] in
            self?.poller = nil
            self?.refresh()
        }
        self.poller = poller
        poller.start()
    }
}
