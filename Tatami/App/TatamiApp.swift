// Tatami/App/TatamiApp.swift
import SwiftUI

/// アプリのエントリポイント。シーンはメニューバー項目だけで、設定ウィンドウは AppKit の窓（`SettingsWindowController`）で出す。
@main
struct TatamiApp: App {
    @State private var model: AppModel

    init() {
        let model = AppModel()
        model.start()
        _model = State(initialValue: model)
    }

    var body: some Scene {
        MenuBarExtra("tatami", systemImage: "rectangle.split.2x1") {
            MenuBarView(model: model)
        }
        // SwiftUI は標準のメインメニューを自動で入れる。tatami はメニューバー常駐で、このメニューは画面に出ないので、
        // ピッカーや設定を開いたまま ⌘Q や ⌘H を押すと、何が起きたか分からないまま tatami が終了したり隠れたりする。
        // 終了はメニューバーのメニューから行う。編集メニュー（⌘V・⌘A・⌘Z など）は文字欄に要るので残す。
        // 設定（⌘,）は足す。ピッカーや設定ウィンドウがキーを受けているあいだ、メニューバーのメニューを開かなくても効く。
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("設定…") {
                    model.openSettings()
                }
                .keyboardShortcut(",", modifiers: .command)
            }
            CommandGroup(replacing: .appTermination) {}
            CommandGroup(replacing: .appVisibility) {}
            CommandGroup(replacing: .windowSize) {}
            CommandGroup(replacing: .sidebar) {}
            CommandGroup(replacing: .help) {}
        }
    }
}
