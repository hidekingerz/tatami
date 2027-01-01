// Tatami/App/AppModel.swift
import AppKit
import Funpon
import FunponGesture
import Observation
import SwiftUI

/// アプリ全体で 1 つだけ持つ依存の束。
///
/// 初期化ではエンジンを組み立てて権限変化の通知を購読するだけにし、
/// 権限要求、ショートカット登録、権限のポーリングといった外部への副作用は `start()` で行う。
@MainActor
@Observable
final class AppModel {
    @ObservationIgnored let permission = PermissionGate()
    /// メニュー表示用の権限状態。通知、ポーリング、メニューを開いたときに読み直す。
    @ObservationIgnored let trust: TrustStatus
    @ObservationIgnored let engine: SnapEngine
    @ObservationIgnored let settings = CommandSettings()
    /// メニューは store 自身を観測するので、ここでは観測対象にしない。
    @ObservationIgnored let layoutSets = LayoutSetStore()
    /// ピッカーの文字サイズの倍率を、HUD の文言とアイコンにも掛ける（funpon の「文字サイズ」）。
    @ObservationIgnored let hud = HUD(textScale: { TextSize.current(key: TextSize.pickerDefaultsKey).scale })
    /// ⌘Z での戻し方を知らせている HUD。ピッカーを閉じたら取り消せないので、閉じるときに消す。
    @ObservationIgnored private var undoNotice: HUD.Presentation?
    @ObservationIgnored let runner: LayoutSetRunner
    /// 設定画面の「いまの配置を保存」が使う。
    @ObservationIgnored let capture: LayoutCapture
    /// runner に渡したものと同じインスタンス。設定画面の警告が読む。
    @ObservationIgnored let dockPreferences: any DockPreferencesReading
    @ObservationIgnored let missionControl: any MissionControlShortcutReading
    /// ピッカー。初めて開くときに作る。
    @ObservationIgnored private var picker: PickerPanel?
    @ObservationIgnored let favorites = FavoriteRegions()
    @ObservationIgnored private let inputSource: any InputSourceSwitching = CarbonInputSourceSwitcher()
    /// 設定画面のタブへの指示（ピッカーの ⌘E で開くカテゴリやセット）。
    @ObservationIgnored let navigation = SettingsNavigation()
    /// 設定ウィンドウ。初めて開くときに作る。
    @ObservationIgnored private var settingsWindow: SettingsWindowController?
    @ObservationIgnored let gestureStore = GestureStore()
    @ObservationIgnored let gestureSettings = GestureSettings()
    /// ここで作るだけで、始めるのは `gestures`。動いているあいだ、右ボタンを預かる。
    @ObservationIgnored private let gestureMonitor = GestureMonitor()
    /// マウスの動き。アクションが self を呼ぶので、init のあと、初めて使うときに作る。
    @ObservationIgnored private(set) lazy var gestures = GestureCoordinator(
        monitor: gestureMonitor,
        store: gestureStore,
        settings: gestureSettings,
        layoutSets: layoutSets,
        hud: hud,
        isTrusted: { [trust] in trust.isTrusted },
        actions: GestureCoordinator.Actions(
            snap: { [weak self] command, point in self?.perform(command, atPoint: point) },
            applySet: { [weak self] set in self?.apply(set) },
            openPicker: { [weak self] in self?.openPicker() }
        )
    )

    init() {
        // 全プロパティの初期化前は self を捕捉できないので、クロージャにはローカル定数だけを渡す。
        let permission = self.permission
        let hud = self.hud
        let windowService = AccessibilityWindowService()
        let screens = NSScreenProvider()
        let enumerator = AccessibilityWindowEnumerator()
        let dockPreferences = DockPreferences()
        let missionControl = MissionControlShortcuts()
        let engine = SnapEngine(
            windowService: windowService,
            screens: screens,
            permission: permission,
            onFailure: { failure in
                // ショートカットでもピッカーでも、何もできなかったら理由を HUD で出す。ビープだけで済ませない
                // （funpon の「失敗の知らせ方」）。同じ失敗は、どこから実行しても同じ文言になる。
                hud.show(failure.hudMessage, style: .failure)
            }
        )
        self.engine = engine
        self.dockPreferences = dockPreferences
        self.missionControl = missionControl
        capture = LayoutCapture(enumerator: enumerator, screens: screens)
        runner = LayoutSetRunner(
            enumerator: enumerator,
            windowService: windowService,
            placer: WindowPlacer(windowService: windowService, screens: screens),
            spaceMover: CGEventSpaceMover(
                shortcuts: missionControl, enumerator: enumerator, windowService: windowService
            ),
            dockPreferences: dockPreferences,
            permission: permission,
            onStarted: { set in hud.showProgress("\(HUDText.quoted(set.name))を適用中…") },
            // 何行目かと、デスクトップを移すならマウスに触らないことを知らせる。
            onProgress: { progress in hud.showProgress(progress.message) },
            onFinished: { result in
                // セットが窓を動かしたので、直前のスナップの記憶はもう当てにならない。
                engine.clearMemory()
                hud.show(result.summary, symbolName: result.symbolName)
            }
        )
        trust = TrustStatus(permission: permission)
        // 設定の記録欄が、オフにしたコマンドに残っているキーを見分けるのに使う
        ShortcutCatalog.commandSettings = settings

        // `NSApp.terminate` はウィンドウを閉じないので、ピッカーが開いたままだと `dismiss` が走らず
        // 入力ソースが ABC のまま残る。終了時に閉じて元に戻す。
        NotificationCenter.default.addObserver(
            forName: NSApplication.willTerminateNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.closePicker() }
        }
    }

    /// 権限要求とショートカット登録を行う。テストホストとして起動されたときは何もしない
    /// （`xcodebuild test` のたびに権限プロンプトが出たり、グローバルなホットキーを奪ったりしないように）。
    func start() {
        guard ProcessInfo.processInfo.environment["XCTestBundlePath"] == nil else { return }
        permission.requestAccess()
        let onBlocked: @MainActor (ShortcutBlock) -> Void = { [hud] block in
            hud.show(block.hudMessage, style: .failure)
        }
        ShortcutRegistrar.register(
            engine: engine, settings: settings, isBusy: { [runner] in runner.isRunning }, onBlocked: onBlocked
        )
        ShortcutRegistrar.registerLayoutSets(
            store: layoutSets,
            isBusy: { [runner] in runner.isRunning },
            onBlocked: onBlocked,
            onPicker: { [weak self] in self?.openPicker() },
            onApply: { [weak self] in self?.apply($0) }
        )
        trust.watchUntilGranted()

        gestureSettings.onChange = { [weak self] in self?.gestures.refresh() }
        // 許可の値が変わらない読み直しでも呼ぶ。始められなかった監視を、ここで試し直す。
        trust.onRead = { [weak self] in self?.gestures.refresh() }
        gestures.refresh()

        // 初めての起動では、設定ウインドウを 1 回開く。ピッカーを開くキーは一般タブで割り当てる。
        if FirstLaunch.consume(defaults: .standard) {
            openSettings(.pane(.general))
        }
    }

    /// レイアウトセットを適用する。実行中や権限なしで適用できなかったら、理由を HUD で出す。
    /// ピッカーが開いていると tatami が前面に残り、合成マウス操作を邪魔するので先に閉じる。
    func apply(_ set: LayoutSet) {
        closePicker()
        let runner = self.runner
        let hud = self.hud
        let permission = self.permission
        let gestures = self.gestures
        Task {
            // 合成したマウス操作を動きとして読まないよう、適用中は監視を止める。
            // 止める理由は数を数えないので、ほかのセットを適用しているあいだに来て断られる回は触らない。
            // 触ると、断られた時点で、まだ続いている適用の分まで解いてしまう。
            let pausesGestures = !runner.isRunning
            if pausesGestures { gestures.pause(GestureCoordinator.applyingSet) }
            defer { if pausesGestures { gestures.resume(GestureCoordinator.applyingSet) } }
            // 適用中だけ esc を拾い、残りの行を止める。tatami が前面でないときはグローバル、前面なら自前の監視が受ける。
            let escape = EscapeMonitor { runner.cancel() }
            defer { escape.stop() }
            if await !runner.apply(set) {
                // runner が断るのは、権限がないときか、ほかのセットを適用しているとき
                let message = permission.isTrusted ? ShortcutBlock.busy.hudMessage : SnapFailure.notTrusted.hudMessage
                hud.show(message, style: .failure)
            }
        }
    }

    /// ピッカーを開く。出ていれば閉じる。
    func openPicker() {
        let picker = self.picker ?? PickerPanel(
            store: layoutSets,
            favorites: favorites,
            settings: settings,
            inputSource: inputSource,
            onApply: { [weak self] set in self?.apply(set) },
            onApplyRegion: { [weak self] action in self?.apply(action) },
            onEdit: { [weak self] set in self?.openSettings(for: set) },
            onEditRegion: { [weak self] category in self?.openSettings(for: category) },
            onDeleted: { [weak self] set in
                self?.undoNotice = self?.hud.show(set.deletedMessage, symbolName: "trash")
            },
            // 記憶を消し、戻し方を知らせた HUD を消すだけにする。パネルの再入ガードは、ここで何も開いたり
            // アクティブにしたりしない前提。
            onDismiss: { [weak self] in
                self?.engine.forgetRememberedWindow()
                self?.hideUndoNotice()
            }
        )
        self.picker = picker
        // これから開くときだけ、動かす対象を記憶する（PickerPanel.show() が tatami をアクティブにする前に）。
        // tatami 自身が前面なら、前面アプリの窓は tatami の窓なので記憶しない。
        if !picker.isVisible {
            let frontmost = NSWorkspace.shared.frontmostApplication
            if frontmost == NSRunningApplication.current {
                engine.forgetRememberedWindow()
            } else {
                engine.rememberFocusedWindow()
            }
            // 区画のタブで、どのウィンドウに効くかを先に出す。
            picker.setRegionTarget(appName: engine.rememberedWindow == nil ? nil : frontmost?.localizedName)
        }
        picker.toggle()
    }

    /// ピッカーで選んだ区画を、ピッカーを開く前に前面にあった窓へ当てる。
    /// 記憶は `closePicker()`（dismiss → onDismiss）で消えるので、閉じる前に適用する。
    /// 失敗したときの HUD は engine の `onFailure` が出す。
    func apply(_ action: SnapAction) {
        guard !runner.isRunning else {
            closePicker()
            hud.show(ShortcutBlock.busy.hudMessage, style: .failure)
            return
        }
        _ = engine.applyToRememberedWindow(action)
        closePicker()
    }

    /// マウスの動きで選んだコマンドを、動きを始めた点の下の窓へ当てる。
    /// 失敗したときの HUD は engine の `onFailure` が出す。
    private func perform(_ command: SnapCommand, atPoint point: CGPoint) {
        guard !runner.isRunning else {
            hud.show(ShortcutBlock.busy.hudMessage, style: .failure)
            return
        }
        engine.perform(command, atPoint: point)
    }

    /// 「⌘Z で戻せます」を出したままピッカーを閉じると、利用者が押した ⌘Z が元のアプリに届く。
    /// 閉じたら取り消せないので、閉じるときに消す（funpon の「破壊的な操作」）。
    private func hideUndoNotice() {
        if let undoNotice {
            hud.hide(undoNotice)
            self.undoNotice = nil
        }
    }

    /// ピッカーを閉じる。開いていなければ何もしない。
    func closePicker() {
        picker?.close()
    }

    /// 設定画面を開く。route でタブと、そのタブの中で見せるカテゴリやセットを指定する。
    /// route がなければ前回のタブのまま開く（メニューの「設定…」。fuda と同じ）。
    func openSettings(_ route: SettingsRoute? = nil) {
        // ピッカーを開いたまま ⌘, で来たときは、先にピッカーを閉じる。元のアプリへは戻さない。
        // 閉じずに設定を出すと、ピッカーが resignKey で閉じて元のアプリを前面に戻し、設定からフォーカスを奪う。
        picker?.closeStayingActive()
        if let route { navigation.receive(route) }
        let controller = settingsWindow ?? SettingsWindowController(model: self)
        settingsWindow = controller
        controller.show(route)
    }

    /// ピッカーの ⌘E（セット）。セットタブを開き、set があればそれを展開する。
    private func openSettings(for set: LayoutSet?) {
        openSettings(.layoutSet(id: set?.id))
    }

    /// ピッカーの ⌘E（区画）。ショートカットタブを開き、そのカテゴリの見出しまでスクロールする。
    private func openSettings(for category: SnapCommand.Category) {
        openSettings(.shortcuts(category: category))
    }
}

/// esc の keyDown を見張る。グローバルの監視はほかのアプリへのキーを読むだけで、横取りはしない。
@MainActor
private final class EscapeMonitor {
    private static let escapeKeyCode: UInt16 = 53
    private var monitors: [Any] = []

    init(onEscape: @escaping @MainActor () -> Void) {
        let isEscape: (NSEvent) -> Bool = { $0.keyCode == Self.escapeKeyCode && !$0.isARepeat }
        if let global = NSEvent.addGlobalMonitorForEvents(matching: .keyDown, handler: { event in
            if isEscape(event) { MainActor.assumeIsolated { onEscape() } }
        }) {
            monitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: .keyDown, handler: { event in
            guard isEscape(event) else { return event }
            MainActor.assumeIsolated { onEscape() }
            return nil
        }) {
            monitors.append(local)
        }
    }

    func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors.removeAll()
    }
}
