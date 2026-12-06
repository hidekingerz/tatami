// Tatami/App/PickerView.swift
import Funpon
import KeyboardShortcuts
import Observation
import SwiftUI

/// ピッカーの入力状態。パネルを閉じても残り、開くたびに `reset()` で初期化する。タブは閉じても覚えておく。
@MainActor
@Observable
final class PickerState {
    /// 今表示しているタブ。変わると保存し、選択と内訳を初期状態に戻す。検索欄の文字は残す。
    var tab: PickerTab {
        didSet {
            guard tab != oldValue else { return }
            defaults.set(tab.rawValue, forKey: PickerTab.defaultsKey)
            selectedIndex = 0
            expandedID = nil
        }
    }
    /// 検索欄の文字。変わると選択を先頭に戻す。
    var query = "" {
        didSet { selectedIndex = 0 }
    }
    /// 絞り込んだ一覧の中での選択位置。
    var selectedIndex = 0
    /// 内訳を開いているセット。
    var expandedID: UUID?
    /// 区画を当てるウィンドウのアプリ名。ピッカーを開く前に前面だったアプリ。動かすウィンドウがなければ nil。
    var regionTargetAppName: String?
    /// 増えるたびに検索欄へフォーカスを移す合図。パネルは使い回すので onAppear だけでは足りない。
    private(set) var focusRequest = 0

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        tab = PickerTab.resolve(defaults.string(forKey: PickerTab.defaultsKey))
    }

    /// tab の一覧を query で絞った行。区画はお気に入りを先頭に、それぞれカテゴリ順を保つ。
    static func items(tab: PickerTab, sets: [LayoutSet], favorites: Set<SnapAction>, query: String) -> [PickerItem] {
        let tokens = PickerQuery.tokens(query)
        switch tab {
        case .sets:
            return sets
                .filter { PickerQuery.matches(tokens: tokens, terms: PickerQuery.terms(of: $0)) }
                .map(PickerItem.set)
        case .regions:
            let all = SnapAction.allInCategoryOrder
            let ordered = all.filter(favorites.contains) + all.filter { !favorites.contains($0) }
            return ordered
                .filter { PickerQuery.matches(tokens: tokens, terms: $0.searchTerms) }
                .map(PickerItem.region)
        }
    }

    /// 検索中に、もう一方のタブで一致する件数。検索欄が空（空白だけを含む）なら 0。
    static func otherTabMatchCount(tab: PickerTab, sets: [LayoutSet], favorites: Set<SnapAction>, query: String) -> Int {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return 0 }
        return items(tab: tab.other, sets: sets, favorites: favorites, query: query).count
    }

    func toggleTab() {
        tab = tab.other
    }

    /// 開くたびに、検索と選択と内訳を初期状態に戻し、検索欄へフォーカスを移す。タブは前回のまま。
    /// セットのタブでは、前回適用したセットを選んだ状態にする（⏎ だけでもう一度適用できる）。
    func reset(sets: [LayoutSet]) {
        query = ""
        let lastID = defaults.string(forKey: Self.lastAppliedSetKey).flatMap(UUID.init(uuidString:))
        selectedIndex = tab == .sets ? (sets.firstIndex { $0.id == lastID } ?? 0) : 0
        expandedID = nil
        focusRequest += 1
    }

    /// 区画のタブで、どのウィンドウに効くかを先に知らせる文言。
    static func regionTargetMessage(appName: String?) -> String {
        guard let appName else { return "動かすウィンドウがありません。動かしたいウィンドウを前面にしてから開いてください" }
        return "\(appName) のウィンドウを動かします"
    }

    /// 前回適用したセットの id を保存するキー。
    static let lastAppliedSetKey = "picker.lastAppliedSetID"

    /// セットを適用したら呼ぶ。ショートカットやメニューから適用したときも覚える。
    static func recordApplied(_ set: LayoutSet, defaults: UserDefaults = .standard) {
        defaults.set(set.id.uuidString, forKey: lastAppliedSetKey)
    }
}

/// レイアウトセットと区画を選んで適用するピッカーの中身。上にタブと検索欄、中に今のタブの行、下にキーのヒントと件数。
/// 見た目は fuda のパネルに揃え、文字サイズの設定（`TextSize`）の倍率を全体に掛ける。
///
/// キー操作は検索欄がフォーカスを持っていても効くよう、ルートの `.onKeyPress` で受ける
/// （`NSPanel.keyDown` はフィールドエディタが先に消費するので届かない）。
struct PickerView: View {
    let store: LayoutSetStore
    let favorites: FavoriteRegions
    let settings: CommandSettings
    let state: PickerState
    let onApply: (LayoutSet) -> Void
    let onApplyRegion: (SnapAction) -> Void
    let onEdit: (LayoutSet?) -> Void
    let onEditRegion: (SnapCommand.Category) -> Void
    let onClose: () -> Void

    @FocusState private var isSearchFocused: Bool
    @AppStorage(TextSize.pickerDefaultsKey) private var textSize: TextSize = .large

    init(
        store: LayoutSetStore,
        favorites: FavoriteRegions,
        settings: CommandSettings,
        state: PickerState,
        onApply: @escaping (LayoutSet) -> Void,
        onApplyRegion: @escaping (SnapAction) -> Void,
        onEdit: @escaping (LayoutSet?) -> Void,
        onEditRegion: @escaping (SnapCommand.Category) -> Void,
        onClose: @escaping () -> Void = {}
    ) {
        self.store = store
        self.favorites = favorites
        self.settings = settings
        self.state = state
        self.onApply = onApply
        self.onApplyRegion = onApplyRegion
        self.onEdit = onEdit
        self.onEditRegion = onEditRegion
        self.onClose = onClose
    }

    private var scale: CGFloat { textSize.scale }

    private var items: [PickerItem] {
        PickerState.items(tab: state.tab, sets: store.sets, favorites: favorites.regions, query: state.query)
    }

    private var otherTabMatchCount: Int {
        PickerState.otherTabMatchCount(tab: state.tab, sets: store.sets, favorites: favorites.regions, query: state.query)
    }

    /// 選択中の行。一覧が空なら nil。選択位置が一覧の外なら端に寄せる。
    private var selected: PickerItem? {
        let items = items
        guard !items.isEmpty else { return nil }
        return items[min(max(state.selectedIndex, 0), items.count - 1)]
    }

    var body: some View {
        VStack(spacing: 0) {
            searchBar
            Divider()
            if state.tab == .regions {
                regionTargetLine
            }
            if otherTabMatchCount > 0 {
                otherTabHint
            }
            content
            Divider()
            footer
        }
        // 大きさは PickerPanel が文字サイズから決める。中身は窓（タイトルバーの下）いっぱいに広げる。
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.regularMaterial)
        .environment(\.funponTextScale, scale)
        .onKeyPress(.upArrow) {
            moveSelection(by: -1)
            return .handled
        }
        .onKeyPress(.downArrow) {
            moveSelection(by: 1)
            return .handled
        }
        .onKeyPress(.rightArrow) {
            guard let set = selected?.setValue else { return .ignored }
            state.expandedID = set.id
            return .handled
        }
        .onKeyPress(.leftArrow) {
            guard state.expandedID != nil else { return .ignored }
            state.expandedID = nil
            return .handled
        }
        .onKeyPress(.return, phases: .down) { _ in
            submit(edit: false)
            return .handled
        }
        // ⇥ と ⇧⇥ でタブを切り替える（⇧⇥ は backtab 文字 U+0019 で届く）。
        .onKeyPress(keys: [.tab, KeyEquivalent("\u{19}")], phases: .down) { _ in
            state.toggleTab()
            return .handled
        }
        // ⌘E・⌘D・⌘1・⌘2・⌃P・⌃N。fuda のパネルと同じキー。修飾なしの文字は検索欄へ流す。
        .onKeyPress(phases: .down) { press in
            guard let command = PickerKeyCommand.resolve(characters: press.characters, modifiers: press.modifiers) else {
                return .ignored
            }
            perform(command)
            return .handled
        }
        .onKeyPress(.escape) {
            onClose()
            return .handled
        }
        .onAppear { isSearchFocused = true }
        .onChange(of: state.focusRequest) { isSearchFocused = true }
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            PickerTabSwitcher(selection: Binding(get: { state.tab }, set: { state.tab = $0 }))
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
            TextField(
                state.tab == .sets ? "セットを検索" : "区画を検索",
                text: Binding(get: { state.query }, set: { state.query = $0 })
            )
                .textFieldStyle(.plain)
                .font(.system(size: 16 * scale))
                .focused($isSearchFocused)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    /// 区画のタブで、どのウィンドウに効くかを先に出す。動かすウィンドウがないときは、選んでから失敗させない。
    private var regionTargetLine: some View {
        let hasTarget = state.regionTargetAppName != nil
        return HStack(spacing: 6) {
            Image(systemName: hasTarget ? "macwindow" : "exclamationmark.triangle")
            Text(PickerState.regionTargetMessage(appName: state.regionTargetAppName))
            Spacer()
        }
        .font(.system(size: 11 * scale))
        .foregroundStyle(hasTarget ? Color.secondary : Color.primary)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    /// 区画を当てられるか。当てるウィンドウがなければビープを鳴らして何もしない。
    private func applyRegionIfPossible(_ action: SnapAction) {
        guard state.regionTargetAppName != nil else {
            NSSound.beep()
            return
        }
        onApplyRegion(action)
    }

    /// 今のタブで見つからなくても、もう一方にあることを知らせる。クリックか ⇥ で切り替える。
    private var otherTabHint: some View {
        // 今のタブが 0 件のときは、これが唯一の手がかりなので目立たせる。
        let isOnlyLead = items.isEmpty
        return Button {
            state.toggleTab()
        } label: {
            HStack(spacing: 6) {
                Text("\(state.tab.other.label)\(isOnlyLead ? "に" : "にも") \(otherTabMatchCount) 件あります")
                    .foregroundStyle(isOnlyLead ? .primary : .secondary)
                KeyHint(key: "⇥", label: "切り替え")
                Spacer()
            }
            .font(.system(size: 11 * scale, weight: isOnlyLead ? .medium : .regular))
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(Color.accentColor.opacity(isOnlyLead ? 0.2 : 0.08))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var content: some View {
        if items.isEmpty {
            if state.tab == .sets, store.sets.isEmpty {
                message("セットはまだありません。⌘E で設定を開いて作れます")
            } else {
                message("一致する項目はありません")
            }
        } else {
            list
        }
    }

    private func message(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 13 * scale))
            .multilineTextAlignment(.center)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var list: some View {
        let items = items
        let selectedID = selected?.id
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(items) { item in
                        row(for: item, isSelected: item.id == selectedID)
                            .id(item.id)
                    }
                }
                .padding(6)
            }
            .frame(maxHeight: .infinity)
            .onChange(of: selectedID) { _, id in
                guard let id else { return }
                proxy.scrollTo(id)
            }
        }
    }

    @ViewBuilder
    private func row(for item: PickerItem, isSelected: Bool) -> some View {
        switch item {
        case .set(let set):
            PickerRow(set: set, isSelected: isSelected, isExpanded: set.id == state.expandedID, keyLabel: keyLabel(for: set))
                .contentShape(Rectangle())
                .onTapGesture { onApply(set) }
                .contextMenu {
                    Button("適用") { onApply(set) }
                    Button("編集") { onEdit(set) }
                }
                .accessibilityAction { onApply(set) }
                .accessibilityAction(named: "編集") { onEdit(set) }
        case .region(let action):
            let isFavorite = favorites.contains(action)
            RegionRow(
                action: action,
                isSelected: isSelected,
                isFavorite: isFavorite,
                keyLabel: keyLabel(for: action),
                onToggleFavorite: { toggleFavorite(action) }
            )
            .opacity(state.regionTargetAppName == nil ? 0.5 : 1)
            .contentShape(Rectangle())
            .onTapGesture { applyRegionIfPossible(action) }
            .contextMenu {
                Button("適用") { applyRegionIfPossible(action) }
                    .disabled(state.regionTargetAppName == nil)
                Button("編集") { onEditRegion(action.editCategory) }
                Divider()
                Button(isFavorite ? "お気に入りから外す" : "お気に入りに追加") { toggleFavorite(action) }
            }
            .accessibilityAction { applyRegionIfPossible(action) }
        }
    }

    /// 区画に単独で対応するコマンドがあり、有効で、キーが割り当てられているときだけ、そのキーの表記。
    private func keyLabel(for action: SnapAction) -> String? {
        guard let command = action.singleCommand, settings.isEnabled(command) else { return nil }
        return KeyboardShortcuts.getShortcut(for: command.shortcutName)?.description
    }

    /// セットに割り当てたキーの表記。未割当なら nil で、何も出さない。
    private func keyLabel(for set: LayoutSet) -> String? {
        KeyboardShortcuts.getShortcut(for: set.shortcutName)?.description
    }

    /// キーのヒントと件数。fuda のパネルのフッターと同じ並び。
    private var footer: some View {
        HStack(spacing: 14) {
            KeyHint(key: "⏎", label: "適用")
            if state.tab == .sets {
                KeyHint(key: "→←", label: "内訳")
            } else {
                KeyHint(key: "⌘D", label: "お気に入り")
            }
            KeyHint(key: "⌘E", label: "編集")
            KeyHint(key: "⇥", label: state.tab.other.label)
            KeyHint(key: "esc", label: "閉じる")
            Spacer()
            Text("\(items.count) 件")
                .foregroundStyle(.secondary)
        }
        .font(.system(size: 11 * scale))
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
    }

    private func perform(_ command: PickerKeyCommand) {
        switch command {
        case .moveUp: moveSelection(by: -1)
        case .moveDown: moveSelection(by: 1)
        case .edit: submit(edit: true)
        case .toggleFavorite:
            if let region = selected?.region { toggleFavorite(region) }
        case .selectTab(let tab): state.tab = tab
        }
    }

    /// ★ を付け外しし、並びが変わるので選択を同じ区画の新しい位置に移す。
    private func toggleFavorite(_ region: SnapAction) {
        favorites.toggle(region)
        state.selectedIndex = items.firstIndex(of: .region(region)) ?? state.selectedIndex
    }

    /// 選択を動かす。端で止まり、循環しない。
    private func moveSelection(by delta: Int) {
        let count = items.count
        guard count > 0 else { return }
        state.selectedIndex = min(max(state.selectedIndex + delta, 0), count - 1)
    }

    /// ⏎ は選択中の行を適用し、⌘E は設定で編集する。区画の編集はその区画のカテゴリを開く。
    private func submit(edit: Bool) {
        guard let selected else {
            // セットが 1 つもないときの ⌘E は、設定のセットタブを開いて作れるようにする（空のときの案内と同じ）。
            if edit, state.tab == .sets, store.sets.isEmpty { onEdit(nil) }
            return
        }
        switch selected {
        case .set(let set):
            if edit {
                onEdit(set)
            } else {
                onApply(set)
            }
        case .region(let action):
            if edit {
                onEditRegion(action.editCategory)
            } else {
                applyRegionIfPossible(action)
            }
        }
    }
}

/// 検索欄の左に置くセット／区画の切り替え。クリックでも ⇥ でも切り替わる。
/// フォーカスを取らないので、クリックしても検索欄に入力し続けられる。
private struct PickerTabSwitcher: View {
    @Environment(\.funponTextScale) private var scale
    @Binding var selection: PickerTab

    var body: some View {
        HStack(spacing: 2) {
            ForEach(PickerTab.allCases) { tab in
                let isSelected = selection == tab
                Button {
                    selection = tab
                } label: {
                    Text(tab.label)
                        .font(.system(size: 12 * scale, weight: isSelected ? .semibold : .regular))
                        .foregroundStyle(isSelected ? Color.white : Color.secondary)
                        .padding(.horizontal, 10 * scale)
                        .padding(.vertical, 5 * scale)
                        .background(
                            RoundedRectangle(cornerRadius: 5)
                                .fill(isSelected ? Color.accentColor : Color.clear)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusable(false)
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 7).fill(.quaternary))
        .help("⇥ で切り替え（⌘1 セット / ⌘2 区画）")
    }
}

/// ピッカーの区画の 1 行。グリフ、区画名、割当キー、★。
private struct RegionRow: View {
    @Environment(\.funponTextScale) private var scale
    let action: SnapAction
    let isSelected: Bool
    let isFavorite: Bool
    let keyLabel: String?
    let onToggleFavorite: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            RegionGlyph(action: action)
                .size(width: 36 * scale, height: 22 * scale)
                .highlighted(isSelected)
            Text(action.title)
                .font(.system(size: 13 * scale))
                .foregroundStyle(primaryStyle)
            Spacer(minLength: 8)
            if let keyLabel {
                KeyChip(label: keyLabel, isSelected: isSelected)
            }
            Button {
                onToggleFavorite()
            } label: {
                Image(systemName: isFavorite ? "star.fill" : "star")
                    .font(.system(size: 13 * scale))
                    .foregroundStyle(starStyle)
            }
            .buttonStyle(.borderless)
            .help("お気に入りに追加／外す（⌘D）")
        }
        .funponRowBackground(isSelected: isSelected)
        // 行を 1 つのボタンとして読ませる。★ は名前付きのアクションで操作できるようにする。
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(named: isFavorite ? "お気に入りから外す" : "お気に入りに追加", onToggleFavorite)
    }

    private var accessibilityText: String {
        [action.title, isFavorite ? "お気に入り" : nil, keyLabel.map { "キー \($0)" }]
            .compactMap { $0 }
            .joined(separator: "、")
    }

    private var primaryStyle: Color {
        isSelected ? .white : .primary
    }

    private var secondaryStyle: Color {
        isSelected ? .white : .secondary
    }

    /// 付いている ★ はアクセント色で目立たせる。選択中は背景がアクセント色なので白にする。
    private var starStyle: Color {
        guard isFavorite else { return secondaryStyle }
        return isSelected ? .white : .accentColor
    }
}

/// ピッカーのセットの 1 行。グリフ、名前、要約、デスクトップのバッジ、割当キー。開いていれば下に内訳。
private struct PickerRow: View {
    @Environment(\.funponTextScale) private var scale
    let set: LayoutSet
    let isSelected: Bool
    let isExpanded: Bool
    /// 割当キーの表記。未割当なら nil で、チップを出さない。
    let keyLabel: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                RegionGlyph(actions: set.rows.compactMap(\.action))
                    .size(width: 48 * scale, height: 32 * scale)
                    .highlighted(isSelected)
                VStack(alignment: .leading, spacing: 2) {
                    Text(set.name)
                        .font(.system(size: 13 * scale, weight: .semibold))
                        .foregroundStyle(primaryStyle)
                    Text(summary)
                        .font(.system(size: 11 * scale))
                        .foregroundStyle(secondaryStyle)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                Spacer(minLength: 8)
                ForEach(desktops, id: \.self) { desktop in
                    Text("デスクトップ \(desktop)")
                        .font(.system(size: 10 * scale))
                        .foregroundStyle(secondaryStyle)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .overlay(RoundedRectangle(cornerRadius: 4).stroke(secondaryStyle, lineWidth: 1))
                }
                if let keyLabel {
                    KeyChip(label: keyLabel, isSelected: isSelected)
                }
            }
            if isExpanded {
                breakdown
            }
        }
        .funponRowBackground(isSelected: isSelected)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private var accessibilityText: String {
        var parts = [self.set.name]
        if !summary.isEmpty { parts.append(summary) }
        parts += desktops.map { "デスクトップ \($0)" }
        if let keyLabel { parts.append("キー \(keyLabel)") }
        return parts.joined(separator: "、")
    }

    /// 内訳。行ごとに「アプリ名 / 区画名 / デスクトップ N」。ここではウィンドウとの照合はしない。
    private var breakdown: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(set.rows.filter { !$0.isNoOp }) { row in
                HStack(spacing: 0) {
                    Text(row.appName)
                        .frame(width: 140 * scale, alignment: .leading)
                    Text(row.action?.title ?? "変えない")
                        .frame(width: 110 * scale, alignment: .leading)
                    if let desktop = row.desktop {
                        Text("デスクトップ \(desktop)")
                    }
                }
                .lineLimit(1)
            }
        }
        .font(.system(size: 11 * scale))
        .foregroundStyle(secondaryStyle)
        // グリフの幅と間隔（10）だけ字下げして、名前の列に揃える。
        .padding(.leading, 48 * scale + 10)
    }

    /// 「アプリ名 区画名」を「 ・ 」でつないだ要約。何もしない行は除く。
    private var summary: String {
        // 先頭の `set` はセッター節と解釈されるので self を付ける。
        self.set.rows
            .filter { !$0.isNoOp }
            .map { row in [row.appName, row.action?.title].compactMap { $0 }.joined(separator: " ") }
            .joined(separator: " ・ ")
    }

    /// 行に出てくるデスクトップ番号（重複なし、昇順）。
    private var desktops: [Int] {
        Array(Set(set.rows.compactMap(\.desktop))).sorted()
    }

    private var primaryStyle: Color {
        isSelected ? .white : .primary
    }

    private var secondaryStyle: Color {
        isSelected ? .white : .secondary
    }
}
