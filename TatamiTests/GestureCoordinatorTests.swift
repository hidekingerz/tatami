import AppKit
import Funpon
import FunponGesture
import Testing
@testable import Tatami

@MainActor
final class GestureCoordinatorTests {
    let suiteName = "dev.hidekingerz.tatamiTests.GestureCoordinator.\(UUID().uuidString)"
    let monitor = FakeGestureMonitor()
    let store: GestureStore
    let settings: GestureSettings
    let layoutSets: LayoutSetStore
    let hud = HUD()
    var trusted = false
    var snapped: [(SnapCommand, CGPoint)] = []
    var appliedSets: [LayoutSet] = []
    var pickerOpens = 0
    /// アクションを呼ばれた時点で、HUD が出ていたか。
    var hudWasVisibleAtSnap: Bool?
    private(set) var coordinator: GestureCoordinator!

    init() {
        let defaults = UserDefaults(suiteName: suiteName)!
        store = GestureStore(defaults: defaults)
        settings = GestureSettings(defaults: defaults)
        layoutSets = LayoutSetStore(defaults: defaults)
        coordinator = GestureCoordinator(
            monitor: monitor, store: store, settings: settings, layoutSets: layoutSets, hud: hud,
            isTrusted: { [unowned self] in trusted },
            actions: GestureCoordinator.Actions(
                snap: { [unowned self] in
                    hudWasVisibleAtSnap = hudIsVisible
                    snapped.append(($0, $1))
                },
                applySet: { [unowned self] in appliedSets.append($0) },
                openPicker: { [unowned self] in pickerOpens += 1 }
            )
        )
    }

    deinit { UserDefaults.standard.removePersistentDomain(forName: suiteName) }

    private func startRunning() {
        settings.isEnabled = true
        trusted = true
        coordinator.refresh()
    }

    private func perform(_ directions: GestureDirection...) throws {
        let gesture = try #require(Gesture(directions))
        monitor.onGesture?(GestureEvent(gesture: gesture, start: CGPoint(x: 10, y: 20), end: CGPoint(x: -50, y: 20)))
    }

    /// hud のパネル。HUD は窓を外に見せないので、中身から探す。
    private var hudIsVisible: Bool {
        let panel = Mirror(reflecting: hud).children.first { $0.label == "panel" }?.value as? NSPanel
        return panel?.isVisible ?? false
    }

    // MARK: - 監視を始める、止める

    @Test func オンで権限があるときだけ始める() {
        settings.isEnabled = false; trusted = true; coordinator.refresh()
        #expect(monitor.startCalls.isEmpty)
        settings.isEnabled = true; trusted = false; coordinator.refresh()
        #expect(monitor.startCalls.isEmpty)
        trusted = true; coordinator.refresh()
        #expect(monitor.startCalls.count == 1 && monitor.startCalls[0].0 == .rightButton)
    }

    @Test func 権限が外れたら止める() {
        startRunning()
        trusted = false
        coordinator.refresh()
        #expect(monitor.stopCount == 1)
        #expect(!monitor.isRunning)
    }

    @Test func オフにしたら止め_オンに戻したら始める() {
        startRunning()
        settings.isEnabled = false
        coordinator.refresh()
        #expect(monitor.stopCount == 1)
        settings.isEnabled = true
        coordinator.refresh()
        #expect(monitor.startCalls.count == 2)
        #expect(monitor.isRunning)
    }

    @Test func きっかけや除外が変わったら始め直す() {
        startRunning()
        settings.trigger = .control
        settings.exclude("org.blender")
        coordinator.refresh()
        #expect(monitor.startCalls.count == 2)
        #expect(monitor.startCalls.last?.0 == .control)
        #expect(monitor.startCalls.last?.1 == ["org.blender"])
    }

    @Test func 長押しの時間を監視へ渡し_変わったら始め直す() {
        startRunning()
        settings.holdDelay = .milliseconds(600)
        coordinator.refresh()
        coordinator.refresh()
        #expect(monitor.holdDelays == [.milliseconds(300), .milliseconds(600)])
    }

    /// 始め直すと、途中の動きが捨てられる。
    @Test func 何も変わっていなければ始め直さない() {
        startRunning()
        coordinator.refresh()
        coordinator.refresh()
        #expect(monitor.startCalls.count == 1)
        #expect(monitor.stopCount == 0)
    }

    @Test func tapを作れなければ知らせる() {
        monitor.startError = .tapUnavailable
        startRunning()
        #expect(coordinator.tapUnavailable)

        monitor.startError = nil
        coordinator.refresh()
        #expect(!coordinator.tapUnavailable, "設定が同じでも、動いていなければ試し直す")
        #expect(monitor.isRunning)
    }

    /// 許可の値は変わらなくても、読み直しのたびに始め直しを試す。
    @Test func 権限を読み直すたびに止まっている監視を試し直す() {
        let permission = FakePermission()
        let status = TrustStatus(permission: permission)
        status.onRead = { [unowned self] in coordinator.refresh() }
        monitor.startError = .tapUnavailable
        startRunning()
        #expect(coordinator.tapUnavailable)

        monitor.startError = nil
        status.refresh()
        #expect(monitor.isRunning)
        #expect(!coordinator.tapUnavailable)

        status.refresh()
        #expect(monitor.startCalls.count == 2, "動いていれば何もしない")
    }

    @Test func 動かす条件を満たさなくなったらtapの知らせを下ろす() {
        monitor.startError = .tapUnavailable
        startRunning()
        settings.isEnabled = false
        coordinator.refresh()
        #expect(!coordinator.tapUnavailable)
    }

    @Test func 権限が外れて監視が死んだら止まったままにする() {
        startRunning()
        trusted = false
        monitor.die()
        #expect(monitor.startCalls.count == 1)
        #expect(!monitor.isRunning)
    }

    /// 権限の読み直しが遅れて、まだ許可ありに見えている。1 回試して諦め、繰り返さない。
    @Test func 監視が死んで始め直せなければ一回で諦める() {
        startRunning()
        monitor.startError = .tapUnavailable
        monitor.die()
        #expect(monitor.startCalls.count == 2)
        #expect(coordinator.tapUnavailable)
    }

    @Test func 止める理由はそのまま監視へ渡す() {
        coordinator.pause(GestureCoordinator.applyingSet)
        coordinator.resume(GestureCoordinator.applyingSet)
        #expect(monitor.pauseCalls == ["applyingSet"] && monitor.resumeCalls == ["applyingSet"])
    }

    // MARK: - アクション

    @Test func コマンドは押した位置で実行する() throws {
        store.add(GestureBinding(gesture: Gesture([.left]), action: .command(.cycleLeft)))
        try perform(.left)
        #expect(snapped.count == 1 && snapped[0].0 == .cycleLeft && snapped[0].1 == CGPoint(x: 10, y: 20))
    }

    @Test func 一致しない動きは何もしない() throws {
        try perform(.left)
        #expect(snapped.isEmpty)
        #expect(appliedSets.isEmpty)
        #expect(pickerOpens == 0)
    }

    @Test func セットとピッカーはそのまま呼ぶ() throws {
        let set = LayoutSet(name: "作業")
        layoutSets.add(set)
        store.add(GestureBinding(gesture: Gesture([.up]), action: .layoutSet(set.id)))
        store.add(GestureBinding(gesture: Gesture([.down]), action: .picker))
        try perform(.up)
        #expect(appliedSets == [set])
        #expect(pickerOpens == 0)
        try perform(.down)
        #expect(pickerOpens == 1)
        #expect(appliedSets == [set])
        #expect(snapped.isEmpty)
    }

    @Test func 消されたセットを指す動きは何もしない() throws {
        store.add(GestureBinding(gesture: Gesture([.up]), action: .layoutSet(UUID())))
        try perform(.up)
        #expect(appliedSets.isEmpty)
    }

    // MARK: - 途中の HUD

    @Test func 途中の文言は割り当てがあるときだけアクションの名前を付ける() {
        store.add(GestureBinding(gesture: Gesture([.down, .right]), action: .command(.cycleRight)))
        store.add(GestureBinding(gesture: Gesture([.up]), action: .layoutSet(UUID())))
        #expect(coordinator.progressText(for: [.down]) == "↓")
        #expect(coordinator.progressText(for: [.down, .right]) == "↓→ \(SnapCommand.cycleRight.title)")
        #expect(coordinator.progressText(for: [.up]) == "↑", "消されたセットの名前は出せない")
    }

    @Test func 途中の表示はアクションの前に消す() throws {
        store.add(GestureBinding(gesture: Gesture([.left]), action: .command(.cycleLeft)))
        monitor.onProgress?([.left])
        #expect(hudIsVisible)
        try perform(.left)
        #expect(hudWasVisibleAtSnap == false)
    }

    @Test func 終わったら途中の表示を消す() {
        monitor.onProgress?([.left])
        #expect(hudIsVisible)
        monitor.onEnded?()
        #expect(!hudIsVisible)
    }

    @Test func あとから出たほかの表示は消さない() {
        monitor.onProgress?([.left])
        hud.show("ほかの知らせ", style: .success)
        monitor.onEnded?()
        #expect(hudIsVisible)
        hud.hide()
    }
}
