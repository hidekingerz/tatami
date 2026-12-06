// Tatami/App/SettingsView.swift
import KeyboardShortcuts
import SwiftUI

/// 1 カテゴリ分のコマンド一覧。
struct CommandListTab: View {
    let category: SnapCommand.Category
    let settings: CommandSettings
    let favorites: FavoriteRegions

    var body: some View {
        Form {
            Section {
                ForEach(category.commands, id: \.self) { command in
                    CommandRow(command: command, settings: settings, favorites: favorites)
                }
            } header: {
                HStack {
                    Text(category.title)
                    Spacer()
                    Text("\(enabledCount) / \(category.commands.count) を使用中")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }

    private var enabledCount: Int {
        category.commands.filter(settings.isEnabled).count
    }
}

/// 1 コマンド分の行: トグル / ★ / 区画グリフ / 名前 / キーのレコーダー。
///
/// 無効のときは Recorder を操作不可にする。KeyboardShortcuts はキーを記録した時点でホットキーを登録するので、
/// 無効中に記録できると「無効なのに効く」状態になる。
struct CommandRow: View {
    let command: SnapCommand
    let settings: CommandSettings
    let favorites: FavoriteRegions

    var body: some View {
        let isOn = settings.isEnabled(command)
        HStack(spacing: 10) {
            Toggle(command.title, isOn: Binding(
                get: { settings.isEnabled(command) },
                set: { settings.setEnabled($0, for: command) }
            ))
            .toggleStyle(.switch)
            .labelsHidden()
            .controlSize(.small)

            // 巡回コマンドはピッカーの区画ではないので ★ を出さず、同じ幅を空けて列を揃える。
            if command.isCycle {
                Color.clear.frame(width: 16)
            } else {
                Button {
                    favorites.toggle(command.sequence[0])
                } label: {
                    Image(systemName: favorites.contains(command.sequence[0]) ? "star.fill" : "star")
                        .frame(width: 16)
                }
                .buttonStyle(.borderless)
                .help("ピッカーの先頭に出す")
            }

            RegionGlyph(action: command.sequence[0], isEnabled: isOn)

            Text(command.isCycle ? "\(command.title) ⟳" : command.title)
                .foregroundStyle(isOn ? .primary : .secondary)
                .accessibilityHidden(true)

            Spacer()

            KeyboardShortcuts.Recorder(for: command.shortcutName)
                .accessibilityLabel(command.title)
                .disabled(!isOn)
        }
    }
}
