import CoreGraphics
import Funpon
import FunponGesture
import Observation

/// `GestureMonitor` の、ここで使う口。テストで差し替える。
@MainActor
protocol GestureMonitoring: AnyObject {
    var onProgress: (@MainActor ([GestureDirection]) -> Void)? { get set }
    var onGesture: (@MainActor (GestureEvent) -> Void)? { get set }
    var onEnded: (@MainActor () -> Void)? { get set }
    var onStopped: (@MainActor () -> Void)? { get set }
    var isRunning: Bool { get }
    func start(
        trigger: GestureTrigger, excludedBundleIDs: Set<String>, holdDelay: Duration
    ) throws(GestureMonitor.StartError)
    func stop()
    func pause(_ reason: GesturePauseReason)
    func resume(_ reason: GesturePauseReason)
}

extension GestureMonitor: GestureMonitoring {}

/// マウスの動きの監視と、割り当てたアクションをつなぐ。監視を動かすかどうかもここで決める。
///
/// 監視は動いているあいだ右ボタンを預かるので、設定がオンで権限があるときだけ動かす。
@MainActor
@Observable
final class GestureCoordinator {
    /// セットの適用中。合成したマウス操作を、動きとして読まない。
    static let applyingSet: GesturePauseReason = "applyingSet"
    /// 設定で動きを記録中。
    static let recording: GesturePauseReason = "recording"

    /// 動きから呼ぶ処理。
    struct Actions {
        /// 点（AX 座標）の下の窓にコマンドを当てる。
        var snap: @MainActor (SnapCommand, CGPoint) -> Void
        var applySet: @MainActor (LayoutSet) -> Void
        var openPicker: @MainActor () -> Void
    }

    /// 監視を始めたときの条件。変わったかを比べる。
    private struct Configuration: Equatable {
        let trigger: GestureTrigger
        let excludedBundleIDs: Set<String>
        let holdDelay: Duration
    }

    @ObservationIgnored private let monitor: any GestureMonitoring
    @ObservationIgnored private let store: GestureStore
    @ObservationIgnored private let settings: GestureSettings
    @ObservationIgnored private let layoutSets: LayoutSetStore
    @ObservationIgnored private let hud: HUD
    @ObservationIgnored private let isTrusted: @MainActor () -> Bool
    @ObservationIgnored private let actions: Actions

    /// 最後に始めたときの条件。
    @ObservationIgnored private var started: Configuration?
    /// 自分が出した途中の表示。ほかの知らせを消さないよう、消すのはこれだけ。
    @ObservationIgnored private var progress: HUD.Presentation?

    /// tap を作れなかった。設定タブが注意書きを出す。動かす条件を満たさないあいだは false。
    private(set) var tapUnavailable = false

    init(
        monitor: any GestureMonitoring,
        store: GestureStore,
        settings: GestureSettings,
        layoutSets: LayoutSetStore,
        hud: HUD,
        isTrusted: @escaping @MainActor () -> Bool,
        actions: Actions
    ) {
        self.monitor = monitor
        self.store = store
        self.settings = settings
        self.layoutSets = layoutSets
        self.hud = hud
        self.isTrusted = isTrusted
        self.actions = actions

        monitor.onProgress = { [weak self] in self?.showProgress($0) }
        monitor.onGesture = { [weak self] in self?.perform($0) }
        monitor.onEnded = { [weak self] in self?.hideProgress() }
        // 権限が外れていれば、止まったままになる。始められなければ start が投げて終わるので、繰り返さない。
        monitor.onStopped = { [weak self] in self?.refresh() }
    }

    /// 設定と権限に合わせて、監視を始めるか止めるかを決め直す。設定が変わったとき、権限が変わったときに呼ぶ。
    /// 始め直すと途中の動きが捨てられるので、動いていて条件も同じなら何もしない。
    func refresh() {
        guard settings.isEnabled, isTrusted() else {
            if monitor.isRunning { monitor.stop() }
            tapUnavailable = false
            return
        }
        let wanted = Configuration(
            trigger: settings.trigger, excludedBundleIDs: Set(settings.excludedApps), holdDelay: settings.holdDelay)
        guard !monitor.isRunning || started != wanted else { return }
        started = wanted
        do {
            try monitor.start(
                trigger: wanted.trigger, excludedBundleIDs: wanted.excludedBundleIDs, holdDelay: wanted.holdDelay)
            tapUnavailable = false
        } catch {
            tapUnavailable = true
        }
    }

    func pause(_ reason: GesturePauseReason) {
        monitor.pause(reason)
    }

    func resume(_ reason: GesturePauseReason) {
        monitor.resume(reason)
    }

    /// 途中の HUD の文言。ここで終えたら実行するアクションがあれば、その名前を付ける。
    func progressText(for directions: [GestureDirection]) -> String {
        let sets = layoutSets.sets
        let action = Gesture(directions).flatMap { store.action(for: $0, sets: sets) }
        return GestureText.progress(directions, actionName: action?.label(sets: sets))
    }

    private func showProgress(_ directions: [GestureDirection]) {
        progress = hud.showProgress(progressText(for: directions))
    }

    private func hideProgress() {
        guard let progress else { return }
        hud.hide(progress)
        self.progress = nil
    }

    /// 割り当てのない動きは、何もせず黙る。
    private func perform(_ event: GestureEvent) {
        // アクションが出す HUD を消さないよう、先に消す。
        hideProgress()
        switch store.action(for: event.gesture, sets: layoutSets.sets) {
        case .command(let command):
            actions.snap(command, event.start)
        case .layoutSet(let id):
            if let set = layoutSets.set(id: id) { actions.applySet(set) }
        case .picker:
            actions.openPicker()
        case nil:
            break
        }
    }
}
