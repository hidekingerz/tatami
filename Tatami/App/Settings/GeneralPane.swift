// Tatami/App/Settings/GeneralPane.swift
import Funpon
import KeyboardShortcuts
import SwiftUI

/// 設定の「一般」タブ。ピッカーを開くキーと、ピッカーの文字サイズ（fuda の「一般」タブと同じ形）。
struct GeneralPane: View {
    /// ピッカーを開くキーが、セットのキーと重ならないかを確かめるのに使う。
    let layoutSets: LayoutSetStore
    @AppStorage(TextSize.pickerDefaultsKey) private var textSize: TextSize = .large

    var body: some View {
        Form {
            Section("ピッカー") {
                // ラベルは「:」で終えない（funpon の「文言」）
                KeyboardShortcuts.Recorder(ShortcutCatalog.picker.label, name: ShortcutCatalog.picker.name)
                    .shortcutValidation {
                        ShortcutCatalog.validate($0, for: ShortcutCatalog.picker.name, sets: layoutSets.sets)
                    }
                Text("開いたあとは ⇥ でセットと区画を切り替えられます")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("表示") {
                Picker("ピッカーの文字サイズ", selection: $textSize) {
                    ForEach(TextSize.allCases) { size in
                        Text(size.label).tag(size)
                    }
                }
                .pickerStyle(.segmented)
            }
        }
        .funponSettingsForm(width: 420)
    }
}
