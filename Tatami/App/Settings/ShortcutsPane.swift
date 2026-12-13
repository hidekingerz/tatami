// Tatami/App/Settings/ShortcutsPane.swift
import KeyboardShortcuts
import SwiftUI

/// 設定の「ショートカット」タブ。27 コマンドをカテゴリの見出しで区切って 1 枚に並べる。
/// ピッカーの ⌘E（区画）で開かれたときは、そのカテゴリの見出しまでスクロールする。
struct ShortcutsPane: View {
    let settings: CommandSettings
    let favorites: FavoriteRegions
    let navigation: SettingsNavigation
    /// コマンドのキーが、セットのキーと重ならないかを確かめるのに使う。
    let layoutSets: LayoutSetStore

    var body: some View {
        ScrollViewReader { proxy in
            Form {
                ForEach(SnapCommand.Category.allCases, id: \.self) { category in
                    Section {
                        ForEach(category.commands, id: \.self) { command in
                            CommandRow(command: command, settings: settings, favorites: favorites, layoutSets: layoutSets)
                        }
                    } header: {
                        HStack {
                            Text(category.title)
                            Spacer()
                            Text("\(category.commands.filter(settings.isEnabled).count) / \(category.commands.count) を使用中")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .id(category)
                }
                Section {
                    Text("オフのコマンドはキーを登録しないので、他のアプリの同じキーを奪いません")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .formStyle(.grouped)
            .onAppear { scrollToPendingCategory(proxy) }
            .onChange(of: navigation.pendingCategory) { scrollToPendingCategory(proxy) }
        }
    }

    /// ピッカーから指定されたカテゴリの見出しへ移り、指定を消費する。
    private func scrollToPendingCategory(_ proxy: ScrollViewProxy) {
        guard let category = navigation.pendingCategory else { return }
        proxy.scrollTo(category, anchor: .top)
        navigation.pendingCategory = nil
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
    let layoutSets: LayoutSetStore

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
                .accessibilityLabel(favorites.contains(command.sequence[0]) ? "お気に入りから外す" : "お気に入りに追加")
            }

            RegionGlyph(action: command.sequence[0], isEnabled: isOn)

            Text(command.isCycle ? "\(command.title) ⟳" : command.title)
                .foregroundStyle(isOn ? .primary : .secondary)
                .accessibilityHidden(true)

            Spacer()

            KeyboardShortcuts.Recorder(for: command.shortcutName)
                .shortcutValidation {
                    ShortcutCatalog.validate($0, for: command.shortcutName, sets: layoutSets.sets)
                }
                .accessibilityLabel(command.title)
                .disabled(!isOn)
        }
    }
}
