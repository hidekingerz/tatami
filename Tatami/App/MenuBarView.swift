// Tatami/App/MenuBarView.swift
import KeyboardShortcuts
import SwiftUI

/// メニューバー項目をクリックしたときのメニュー。項目の並びと文言は fuda のメニューと揃える。
/// 権限状態は `TrustStatus` の観測対象の値を読む（ポーリングと通知に加えて、このメニューを開いたときにも読み直す）。
struct MenuBarView: View {
    let model: AppModel

    var body: some View {
        // グローバルなショートカットを持つ項目には、利用者が割り当てたキーを項目の右に出す。
        // 表示だけで、項目の動作は変えない（funpon の「メニューバーのメニュー」）。
        Button("ピッカーを開く") {
            model.openPicker()
        }
        .globalKeyboardShortcut(ShortcutRegistrar.pickerName)
        if !model.layoutSets.sets.isEmpty {
            Divider()
            ForEach(model.layoutSets.sets) { set in
                Button(set.name) {
                    model.apply(set)
                }
                .globalKeyboardShortcut(set.shortcutName)
            }
        }
        Divider()
        // 許可済みのときは状態の表示なので、押せない項目にする
        Button(model.trust.isTrusted ? "アクセシビリティ権限: 許可済み" : "アクセシビリティ権限を許可…") {
            model.permission.openSystemSettings()
        }
        .disabled(model.trust.isTrusted)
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
