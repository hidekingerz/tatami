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

    /// キーを記録したり消したりするたびに増やす。キーの割り当ては観測できないので、これで見出しの数を描き直す。
    @State private var shortcutRevision = 0

    var body: some View {
        ScrollViewReader { proxy in
            Form {
                // トグルが何を切り替えるかは、27 行を読む前に知らせる。
                Section {
                    Text("オフのコマンドはキーを登録しないので、他のアプリの同じキーを奪いません")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                ForEach(SnapCommand.Category.allCases, id: \.self) { category in
                    Section {
                        ForEach(category.commands, id: \.self) { command in
                            CommandRow(
                                command: command, settings: settings, favorites: favorites, layoutSets: layoutSets,
                                onShortcutChange: { shortcutRevision += 1 }
                            )
                        }
                    } header: {
                        HStack {
                            Text(category.title)
                            Spacer()
                            Text("\(inUseCount(of: category)) / \(category.commands.count) を使用中")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .id(category)
                }
            }
            .formStyle(.grouped)
            .onAppear { scrollToPendingCategory(proxy) }
            .onChange(of: navigation.pendingCategory) { scrollToPendingCategory(proxy) }
        }
    }

    /// キーで使えるコマンドの数（オンで、かつキーあり）。
    private func inUseCount(of category: SnapCommand.Category) -> Int {
        // 読むだけで、キーが変わったときの描き直しの対象になる。
        _ = shortcutRevision
        return category.inUseCount(
            isEnabled: settings.isEnabled,
            hasShortcut: { KeyboardShortcuts.getShortcut(for: $0.shortcutName) != nil }
        )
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
/// 記録欄は、オフの行でも操作できる。オフのまま × でキーを消せる。オフの行でキーを記録したら、そのコマンドをオンにする
/// （キーを入れるのは、使うときだから。funpon の「設定ウインドウのタブ」）。
/// KeyboardShortcuts はキーを記録した時点でホットキーを登録するので、オフのまま記録できると「オフなのに効く」状態になる。
struct CommandRow: View {
    /// キーの記録欄が変わったあと、コマンドをオンにするか。オフの行でキーを記録したときだけ。
    static func turnsOn(afterRecording recorded: Bool, isOn: Bool) -> Bool {
        recorded && !isOn
    }

    let command: SnapCommand
    let settings: CommandSettings
    let favorites: FavoriteRegions
    let layoutSets: LayoutSetStore
    /// キーを記録したか消したあとに呼ぶ。見出しの「使用中」の数を描き直させる。
    var onShortcutChange: () -> Void = {}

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

            KeyboardShortcuts.Recorder(for: command.shortcutName) { shortcut in
                // オフの行でキーを記録したら、オンにする。× で消したとき（nil）は、オフのまま
                if CommandRow.turnsOn(afterRecording: shortcut != nil, isOn: settings.isEnabled(command)) {
                    settings.setEnabled(true, for: command)
                }
                // 見出しの「使用中」の数を描き直させる
                onShortcutChange()
            }
                .shortcutValidation {
                    ShortcutCatalog.validate($0, for: command.shortcutName, sets: layoutSets.sets)
                }
                .accessibilityLabel(command.title)
        }
    }
}
