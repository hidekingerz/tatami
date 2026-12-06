// Tatami/App/Settings/SettingsWindowController.swift
import AppKit
import SwiftUI

/// 設定ウィンドウ。fuda と同じく、macOS 標準の設定画面のようにツールバーのタブで切り替える。
/// 高さはタブごとの中身に合わせて変わり、ドラッグでのリサイズはしない。
@MainActor
final class SettingsWindowController {
    private let model: AppModel
    private var closeObserver: NSObjectProtocol?

    init(model: AppModel) {
        self.model = model
    }

    private lazy var tabs: SettingsTabViewController = {
        let tabs = SettingsTabViewController()
        tabs.tabStyle = .toolbar
        // フェードさせると、新しいタブの中身が古い高さのまま見えてからずれるので、切り替えは一度に行う。
        tabs.transitionOptions = []
        for pane in SettingsPane.allCases {
            let hosting = NSHostingController(rootView: content(for: pane))
            hosting.sizingOptions = .preferredContentSize
            // タブを切り替えると、ウィンドウのタイトルがタブの名前になる（macOS 標準の設定画面と同じ）。
            hosting.title = pane.label
            let item = NSTabViewItem(viewController: hosting)
            item.label = pane.label
            item.image = pane.image()
            tabs.addTabViewItem(item)
        }
        return tabs
    }()

    private lazy var window: NSWindow = {
        let window = NSWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable]
        window.toolbarStyle = .preference
        window.isReleasedWhenClosed = false
        // 別のデスクトップや全画面のアプリを見ているときも、今の画面に出す。
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        window.center()
        // メニューバーアプリは窓を閉じてもアクティブなままで、そのままだと 27 コマンドが
        // `NSApp.isActive` の判定で beep するので、閉じたら前のアプリへフォーカスを返す。
        closeObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: window, queue: .main
        ) { _ in
            MainActor.assumeIsolated { NSApp.deactivate() }
        }
        return window
    }()

    /// pane のタブを選んで前面に出す。
    func show(_ pane: SettingsPane) {
        if let index = SettingsPane.allCases.firstIndex(of: pane) {
            tabs.selectedTabViewItemIndex = index
        }
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        // アプリが前面に出してもらえない場合でも、ウィンドウは前に出す。
        window.orderFrontRegardless()
        tabs.clearInitialFocus()
    }

    @ViewBuilder
    private func content(for pane: SettingsPane) -> some View {
        switch pane {
        case .general:
            GeneralPane()
        case .shortcuts:
            ShortcutsPane(settings: model.settings, favorites: model.favorites, navigation: model.navigation)
                .frame(width: 520, height: 560)
        case .layoutSets:
            LayoutSetsTab(model: model)
                .frame(width: 760, height: 600)
        case .permissions:
            PermissionsPane(model: model)
        }
    }
}

extension View {
    /// 設定タブの Form の共通の形。幅を決め、高さは中身に合わせる（fuda の `settingsForm` と同じ）。
    func settingsForm(width: CGFloat) -> some View {
        formStyle(.grouped)
            .frame(width: width)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// タブを切り替える前に、新しいタブの中身の高さへウィンドウを合わせる（fuda と同じ）。
/// NSTabViewController に任せると、中身を差し替えてからウィンドウを伸ばすので、
/// 新しい中身が古い高さのまま一瞬見えて、そのあと下へずれる。
final class SettingsTabViewController: NSTabViewController {
    override func tabView(_ tabView: NSTabView, willSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, willSelect: tabViewItem)
        guard let window = view.window, let next = tabViewItem?.viewController else { return }
        let delta = next.view.fittingSize.height - view.frame.height
        guard abs(delta) > 0.5 else { return }
        window.setFrame(Self.frame(resizing: window.frame, contentHeightDelta: delta), display: true)
    }

    override func tabView(_ tabView: NSTabView, didSelect tabViewItem: NSTabViewItem?) {
        super.tabView(tabView, didSelect: tabViewItem)
        clearInitialFocus()
    }

    /// AppKit はタブを選んだときや窓が key になったときに、最初のテキスト欄を入力待ちにする。
    /// セットタブではそれがセット名の欄で、開いただけで打った文字が名前を置き換えてしまうので、フォーカスを外す。
    /// SwiftUI のレイアウトのあとに AppKit が選び直すので、1 拍遅らせる。
    func clearInitialFocus() {
        DispatchQueue.main.async { [weak self] in
            self?.view.window?.makeFirstResponder(nil)
        }
    }

    /// 上端の位置を変えずに、中身の高さの差だけウィンドウの高さを変えた枠。
    /// AppKit の座標は下が原点なので、上端を保つには高さの差だけ下端を動かす。
    nonisolated static func frame(resizing frame: NSRect, contentHeightDelta delta: CGFloat) -> NSRect {
        NSRect(x: frame.minX, y: frame.minY - delta, width: frame.width, height: frame.height + delta)
    }
}
