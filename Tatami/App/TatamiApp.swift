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
    }
}
