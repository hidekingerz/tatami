// Tatami/App/MenuBarView.swift
import SwiftUI

/// メニューバー項目をクリックしたときのメニュー。項目の並びと文言は fuda のメニューと揃える。
/// 権限状態は `TrustStatus` の観測対象の値を読む（ポーリングと通知に加えて、このメニューを開いたときにも読み直す）。
struct MenuBarView: View {
    let model: AppModel

    var body: some View {
        Button("ピッカーを開く") {
            model.openPicker()
        }
        if !model.layoutSets.sets.isEmpty {
            Divider()
            ForEach(model.layoutSets.sets) { set in
                Button(set.name) {
                    model.apply(set)
                }
            }
        }
        Divider()
        Button(model.trust.isTrusted ? "アクセシビリティ権限: 許可済み" : "アクセシビリティ権限を許可…") {
            model.permission.openSystemSettings()
        }
        Button("設定…") {
            model.openSettings()
        }
        .keyboardShortcut(",")
        if DebugMenu.isEnabled {
            DebugMenu()
        }
        Divider()
        Button("tatami を終了") {
            NSApp.terminate(nil)
        }
        .keyboardShortcut("q")
    }
}
