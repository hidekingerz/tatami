// Tatami/App/PickerPanel.swift
import AppKit
import Funpon
import SwiftUI

/// レイアウトセットと区画のピッカーを出すパネル。開いている間は入力ソースを ASCII にし、閉じたら戻す。
///
/// 検索欄に文字を入れるため、非アクティブ化パネルではなく通常の key window にする（tatami を前面にする）。
/// 閉じるときは開く前に前面だったアプリへ戻す。メニューバーアプリは窓を閉じてもアクティブなままで、
/// 戻さないと既存コマンドが `NSApp.isActive` の判定で beep し続けるため。
@MainActor
final class PickerPanel: NSPanel {
    /// 文字サイズが標準のときの大きさ。倍率を掛けた固定サイズで出し、一覧はその中でスクロールする（fuda のパネルと同じ）。
    static let baseSize = CGSize(width: 560, height: 440)

    /// 文字サイズの倍率を掛けた大きさ。
    static func size(for textSize: TextSize) -> CGSize {
        CGSize(width: baseSize.width * textSize.scale, height: baseSize.height * textSize.scale)
    }

    /// 可視領域 visible の中で、横は中央、縦は中央より可視領域の高さの 1 割上に置く原点（fuda の `positionPanel` と同じ式）。
    static func origin(for size: CGSize, in visible: CGRect) -> CGPoint {
        CGPoint(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2 + visible.height * 0.1)
    }

    private let store: LayoutSetStore
    private let inputSource: any InputSourceSwitching
    private let state = PickerState()
    private let onApply: @MainActor (LayoutSet) -> Void
    private let onApplyRegion: @MainActor (SnapAction) -> Void
    private let onEdit: @MainActor (LayoutSet?) -> Void
    private let onEditRegion: @MainActor (SnapCommand.Category) -> Void
    /// 閉じるたびに（どの経路でも）1 回呼ぶ。
    private let onDismiss: @MainActor () -> Void
    /// 開く前に前面だったアプリ。閉じるときにアクティブへ戻す。
    private var previousApp: NSRunningApplication?
    /// 閉じている途中。orderOut から resignKey 経由で再入しても restore / onDismiss を二重に呼ばない。
    private var isDismissing = false

    init(
        store: LayoutSetStore,
        favorites: FavoriteRegions,
        settings: CommandSettings,
        inputSource: any InputSourceSwitching,
        onApply: @escaping @MainActor (LayoutSet) -> Void,
        onApplyRegion: @escaping @MainActor (SnapAction) -> Void,
        onEdit: @escaping @MainActor (LayoutSet?) -> Void,
        onEditRegion: @escaping @MainActor (SnapCommand.Category) -> Void,
        onDismiss: @escaping @MainActor () -> Void
    ) {
        self.store = store
        self.inputSource = inputSource
        self.onApply = onApply
        self.onApplyRegion = onApplyRegion
        self.onEdit = onEdit
        self.onEditRegion = onEditRegion
        self.onDismiss = onDismiss
        // fuda のパネルと同じ窓: 信号ボタン付きで、タイトルバーは透明、背景をドラッグして動かせる。
        super.init(
            contentRect: CGRect(origin: .zero, size: Self.baseSize),
            styleMask: [.titled, .fullSizeContentView, .closable],
            backing: .buffered,
            defer: true
        )
        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        isMovableByWindowBackground = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false

        // 大きさは show() で文字サイズから決める。中身に合わせて窓を伸び縮みさせない。
        let hosting = NSHostingView(
            rootView: PickerView(
                store: store,
                favorites: favorites,
                settings: settings,
                state: state,
                onApply: { [weak self] set in self?.apply(set) },
                onApplyRegion: { [weak self] action in self?.applyRegion(action) },
                onEdit: { [weak self] set in self?.edit(set) },
                onEditRegion: { [weak self] category in self?.editRegion(category) },
                onClose: { [weak self] in self?.close() }
            )
        )
        hosting.sizingOptions = []
        contentView = hosting
    }

    /// 検索欄に入力できるよう key になれるようにする（非アクティブ化パネルではないが、明示しておく）。
    override var canBecomeKey: Bool { true }

    /// 出ていれば閉じ、出ていなければマウスのある画面の中央やや上に出して key にする。
    func toggle() {
        if isVisible {
            close()
        } else {
            show()
        }
    }

    /// 閉じて、開く前に前面だったアプリへ戻す。閉じていれば何もしない。
    override func close() {
        dismiss(restoringPreviousApp: true)
    }

    /// フォーカスを失ったら閉じる（別のアプリをクリックした、など）。
    /// 元のアプリに戻すのは tatami がまだ前面のときだけ。利用者が別アプリをクリックした場合は
    /// そのアプリに任せる（戻すと、クリックしたアプリからフォーカスを奪ってしまう）。
    override func resignKey() {
        super.resignKey()
        dismiss(restoringPreviousApp: NSApp.isActive)
    }

    /// 検索欄のフィールドエディタが esc を `cancelOperation:` にして送ってきた場合の受け口。
    /// 通常は PickerView の `.onKeyPress(.escape)` が先に処理する。
    override func cancelOperation(_ sender: Any?) {
        close()
    }

    private func show() {
        let frontmost = NSWorkspace.shared.frontmostApplication
        previousApp = frontmost == NSRunningApplication.current ? nil : frontmost
        inputSource.enterASCII()
        state.reset()

        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? .zero
        let size = Self.size(for: .current(key: TextSize.pickerDefaultsKey))
        setContentSize(size)
        setFrameOrigin(Self.origin(for: frame.size, in: visible))

        // activateIgnoringOtherApps は macOS 14 で非推奨（効果なし）なので、協調的アクティブ化を使う。
        NSApp.activate()
        makeKeyAndOrderFront(nil)
    }

    private func dismiss(restoringPreviousApp: Bool) {
        guard isVisible, !isDismissing else { return }
        isDismissing = true
        defer { isDismissing = false }
        // orderOut の途中で resignKey から close が再入しても二重に戻さないよう、先に手放す。
        let previous = previousApp
        previousApp = nil
        orderOut(nil)
        inputSource.restore()
        onDismiss()
        if restoringPreviousApp {
            previous?.activate()
        }
    }

    /// 閉じてから適用する。適用中に tatami が前面に残ると合成マウス操作を邪魔するため。
    private func apply(_ set: LayoutSet) {
        close()
        onApply(set)
    }

    /// 区画は閉じずに渡す。覚えておいたウィンドウに適用してから閉じるのは受け取り側の役目。
    private func applyRegion(_ action: SnapAction) {
        onApplyRegion(action)
    }

    /// 設定画面を開くので、元のアプリには戻さずに閉じる。
    private func edit(_ set: LayoutSet?) {
        dismiss(restoringPreviousApp: false)
        onEdit(set)
    }

    /// 区画のカテゴリのタブを設定画面で開くので、元のアプリには戻さずに閉じる。
    private func editRegion(_ category: SnapCommand.Category) {
        dismiss(restoringPreviousApp: false)
        onEditRegion(category)
    }
}
