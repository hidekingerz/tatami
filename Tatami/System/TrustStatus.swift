// Tatami/System/TrustStatus.swift
import AppKit
import Observation

/// メニューに出す Accessibility 権限の状態。OS に問い合わせた結果を持ち、変化に追いつく。
///
/// 追いつく経路は 3 つある。
/// - 未許可のあいだのポーリング（`TrustPoller`）。許可されたら止まる。
/// - TCC の分散通知。ただし届いた時点では TCC がまだ古い判定を返すことがある。
/// - メニューを開いたとき。許可済みのあいだはポーリングが止まっているので、取り消しはここで拾う。
///
/// スナップ時の判定は SnapEngine が毎回 OS に問い合わせるので、この値には依存しない。
@MainActor
@Observable
final class TrustStatus {
    private(set) var isTrusted: Bool

    @ObservationIgnored private let permission: any PermissionChecking
    @ObservationIgnored private let pollInterval: Duration
    @ObservationIgnored private var poller: TrustPoller?

    init(permission: any PermissionChecking, pollInterval: Duration = .seconds(1)) {
        self.permission = permission
        self.pollInterval = pollInterval
        isTrusted = permission.isTrusted

        // アクセシビリティ権限が変わると TCC がこの分散通知を投げる。ただし通知が届いた時点では
        // TCC がまだ古い判定を返すことがあるため、未許可の間はポーリングが本命。
        DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name("com.apple.accessibility.api"), object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }

        // メニューを開いたら読み直す（funpon の決まり）。メニューが出る前に状態を変えたいので、
        // Task に載せず通知の中でその場で読む。右クリックメニューなどでも届くが、軽い問い合わせなので絞らない。
        NotificationCenter.default.addObserver(
            forName: NSMenu.didBeginTrackingNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.refresh() }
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
