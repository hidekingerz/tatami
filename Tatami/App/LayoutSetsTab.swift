// Tatami/App/LayoutSetsTab.swift
import AppKit
import KeyboardShortcuts
import SwiftUI
import UniformTypeIdentifiers

/// 設定画面の「セット」タブ。セットの一覧と編集を並べる。Mission Control の前提の確認は「権限」タブにある。
///
/// セットの読み書きは `LayoutSetStore` のメソッドだけで行い、変更はその場で保存する。
/// `store.onChange` は ShortcutRegistrar がホットキーの同期に使う唯一の口なので、ここでは触らない。
struct LayoutSetsTab: View {
    let model: AppModel

    /// 展開しているセット。
    @State private var expanded: Set<UUID> = []
    @State private var isCapturing = false
    /// 追加したばかりのセット。そのセットの名前欄がフォーカスを取ったら nil に戻る。
    @State private var newSetID: UUID?
    /// 「いまの配置を保存」のシートで足したセット。シートが閉じてから `newSetID` に移す
    /// （シートが出ているあいだは、設定ウインドウの文字欄がフォーカスを取れないため）。
    @State private var capturedSetID: UUID?

    init(model: AppModel) {
        self.model = model
    }

    private var store: LayoutSetStore { model.layoutSets }

    var body: some View {
        Form {
            Section("セット") {
                if store.sets.isEmpty {
                    Text("セットはまだありません。「セットを追加」か「いまの配置を保存」で作れます。")
                        .foregroundStyle(.secondary)
                }
                ForEach(store.sets) { set in
                    LayoutSetEditor(
                        set: set, store: store, isExpanded: expansion(for: set.id), nameFocusRequest: $newSetID
                    ) { deleted in
                        model.hud.show(deleted.deletedMessage, symbolName: "trash")
                    }
                }
            }

            Section {
                HStack {
                    Button("セットを追加") {
                        // 追加した直後にすることは名前を付けることなので、名前欄へフォーカスを移す。
                        newSetID = add(LayoutSet(name: "名称未設定"))
                    }
                    Button("いまの配置を保存") {
                        isCapturing = true
                    }
                    Spacer()
                }
            }
        }
        .formStyle(.grouped)
        .sheet(isPresented: $isCapturing, onDismiss: {
            newSetID = capturedSetID
            capturedSetID = nil
        }) {
            CaptureSheet { desktop in
                captureCurrentLayout(desktop: desktop)
            }
        }
        .onAppear {
            expandSelectedSet()
        }
        // 設定画面が開いたままピッカーの ⌘E で別のセットを指定された場合も展開する。
        .onChange(of: model.navigation.pendingSetID) {
            expandSelectedSet()
        }
    }

    private func expansion(for id: UUID) -> Binding<Bool> {
        Binding(
            get: { expanded.contains(id) },
            set: { isOpen in
                if isOpen {
                    expanded.insert(id)
                } else {
                    expanded.remove(id)
                }
            }
        )
    }

    /// ピッカーから指定されたセットを展開し、指定を消費する（次に開いたときに勝手に開き直さないように）。
    private func expandSelectedSet() {
        guard let selectedID = model.navigation.pendingSetID else { return }
        expanded.insert(selectedID)
        model.navigation.pendingSetID = nil
    }

    /// いまの配置を行にした「名称未設定」セットを足して開く。
    private func captureCurrentLayout(desktop: Int?) {
        capturedSetID = add(LayoutSet(name: "名称未設定", rows: model.capture.capture(desktop: desktop)))
    }

    /// セットを足して開く。足したセットの id を返す。
    private func add(_ set: LayoutSet) -> UUID {
        store.add(set)
        expanded.insert(set.id)
        return set.id
    }
}

/// 1 セット分の編集欄。ヘッダに名前・キー・削除、開くと行の一覧。
struct LayoutSetEditor: View {
    let set: LayoutSet
    let store: LayoutSetStore
    @Binding var isExpanded: Bool
    /// 名前欄へフォーカスを移してほしいセット。自分の id なら、フォーカスを移して nil に戻す。
    @Binding var nameFocusRequest: UUID?
    /// セットを消したあとに呼ぶ。HUD で消したことと戻し方を知らせる。
    var onDeleted: (LayoutSet) -> Void = { _ in }

    @Environment(\.undoManager) private var undoManager
    /// 名前欄にポインタが乗っているか。乗っているかフォーカスがあるときだけ枠を出し、編集できると分かるようにする。
    @State private var isHoveringName = false
    @FocusState private var isNameFocused: Bool

    /// 同じアプリの行が 2 つ以上あり、どれもタイトルで絞り込んでいない bundle identifier。
    /// アプリが未選択の行どうしは、同じアプリとして数えない。
    private var ambiguousBundleIDs: Set<String> {
        let groups = Dictionary(grouping: set.rows.filter(\.hasApp), by: \.bundleIdentifier)
        return Set(groups.filter { $0.value.count >= 2 && $0.value.allSatisfy(\.titleFilter.isEmpty) }.keys)
    }

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            let ambiguous = ambiguousBundleIDs
            // 列見出し。行は列幅をそろえた表として読めるようにする（LayoutRowColumns）。
            if !set.rows.isEmpty {
                HStack(spacing: LayoutRowColumns.spacing) {
                    Text("アプリ").frame(width: LayoutRowColumns.app, alignment: .leading)
                    Text("タイトルに含む文字").frame(maxWidth: .infinity, alignment: .leading)
                    Text("区画").frame(width: LayoutRowColumns.region, alignment: .leading)
                    Text("デスクトップ").frame(width: LayoutRowColumns.desktop, alignment: .leading)
                    Color.clear.frame(width: LayoutRowColumns.remove)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            ForEach(set.rows) { row in
                LayoutRowEditor(
                    row: row,
                    showsDuplicateHint: ambiguous.contains(row.bundleIdentifier),
                    onChange: { updated in
                        edit { set in
                            guard let index = set.rows.firstIndex(where: { $0.id == updated.id }) else { return }
                            set.rows[index] = updated
                        }
                    },
                    onDelete: {
                        deleteRow(row)
                    }
                )
                // 行の順は適用する順。
                .contextMenu {
                    Button("上へ移動") { moveRow(row, by: -1) }
                        .disabled(!set.rows.canMove(id: row.id, by: -1))
                    Button("下へ移動") { moveRow(row, by: 1) }
                        .disabled(!set.rows.canMove(id: row.id, by: 1))
                    Divider()
                    Button("行を削除", role: .destructive) { deleteRow(row) }
                }
            }
            HStack {
                Button {
                    edit { set in set.rows.append(LayoutRow(bundleIdentifier: "", appName: "")) }
                } label: {
                    Label("行を追加", systemImage: "plus.circle")
                }
                Spacer()
                // 削除はヘッダに置かない。DisclosureGroup のラベルにボタンがあると、行全体の「押す」操作
                // （アクセシビリティや Space キー）がそのボタンに回され、開くつもりでセットが消える。
                // ⌘Z で戻せるので確認は出さない。消したことと戻し方は HUD で知らせる（行の削除と同じ）。
                Button(role: .destructive) {
                    deleteSet()
                } label: {
                    Label("セットを削除", systemImage: "trash")
                }
            }
            .buttonStyle(.borderless)
        } label: {
            HStack(spacing: 10) {
                // セット全体の区画を 1 枚の画面に重ねた図。ピッカーと同じ絵で、閉じていても中身の見当が付く。
                RegionGlyph(actions: set.effectiveRows.compactMap(\.action))
                    .size(width: 32, height: 20)
                TextField("セット名", text: Binding(
                    get: { set.name },
                    set: { name in edit { set in set.name = name } }
                ))
                .labelsHidden()
                .textFieldStyle(.plain)
                .focused($isNameFocused)
                .padding(.horizontal, 4)
                .padding(.vertical, 2)
                .background(
                    RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(Color.secondary.opacity(nameBorderOpacity), lineWidth: 1)
                )
                .onHover { isHoveringName = $0 }
                .help("クリックして名前を変更")
                KeyboardShortcuts.Recorder(for: set.shortcutName)
                    .shortcutValidation {
                        ShortcutCatalog.validate($0, for: set.shortcutName, sets: store.sets)
                    }
            }
            // セットの並び順は、メニューバーのメニューとピッカーの並び順になる。
            .contextMenu {
                Button("上へ移動") { store.move(id: set.id, by: -1) }
                    .disabled(!store.sets.canMove(id: set.id, by: -1))
                Button("下へ移動") { store.move(id: set.id, by: 1) }
                    .disabled(!store.sets.canMove(id: set.id, by: 1))
                Divider()
                Button("セットを削除", role: .destructive) {
                    deleteSet()
                }
            }
        }
        // 「セットを追加」の直後は、この行が画面に出たときに依頼が届いている。出た瞬間は名前欄がまだ窓に入っておらず、
        // そこでフォーカスを頼むと、AppKit が先頭の文字欄（1 つ目のセットの名前）を選んでしまう。1 拍遅らせる。
        .onAppear {
            Task { @MainActor in focusNameIfRequested() }
        }
        // 「いまの配置を保存」は、シートが閉じたあとに依頼が届く。この行はもう窓に入っている。
        .onChange(of: nameFocusRequest) { focusNameIfRequested() }
    }

    /// 追加したばかりのセットなら、名前欄へフォーカスを移す。フォーカスを受けた文字欄は中身を全選択にするので、
    /// そのまま打てば「名称未設定」が置き換わる。
    private func focusNameIfRequested() {
        guard nameFocusRequest == set.id else { return }
        isNameFocused = true
        nameFocusRequest = nil
    }

    private var nameBorderOpacity: Double {
        if isNameFocused { return 0.8 }
        return isHoveringName ? 0.5 : 0
    }

    /// セットを消し、⌘Z で同じ位置に、記録していたキーごと戻せるようにする。
    /// 削除で ShortcutRegistrar がキーを消すので、消す前のキーを覚えておき、戻したあと（ハンドラが付き直したあと）に記録し直す。
    private func deleteSet() {
        guard let removed = store.removeUndoably(id: set.id, undoManager: undoManager) else { return }
        onDeleted(removed)
    }

    /// 行を 1 つ上（-1）か下（1）へ動かす。端より外へは動かない。
    private func moveRow(_ row: LayoutRow, by delta: Int) {
        edit { set in set.rows.move(id: row.id, by: delta) }
    }

    /// 行を消し、⌘Z で同じ位置に戻せるようにする。
    private func deleteRow(_ row: LayoutRow) {
        guard let index = store.set(id: set.id)?.rows.firstIndex(where: { $0.id == row.id }) else { return }
        edit { set in set.rows.remove(at: index) }
        let setID = set.id
        undoManager?.registerUndo(withTarget: store) { store in
            guard var latest = store.set(id: setID) else { return }
            latest.rows.insert(row, at: min(index, latest.rows.count))
            store.update(latest)
        }
        undoManager?.setActionName("行の削除")
    }

    /// store にある最新の値を変更して保存する。描画時点の `set` を元にすると、
    /// 再描画の前に続けて届いた変更を上書きしてしまうため。
    private func edit(_ transform: (inout LayoutSet) -> Void) {
        guard var latest = store.set(id: set.id) else { return }
        transform(&latest)
        store.update(latest)
    }
}

/// 行の列幅。見出し行（LayoutSetEditor）と各行（LayoutRowEditor）で共有し、表として縦にそろえる。
/// タイトルの列だけ幅を決めず、残りを全部使う。
enum LayoutRowColumns {
    static let app: CGFloat = 170
    static let region: CGFloat = 130
    static let desktop: CGFloat = 72
    static let remove: CGFloat = 16
    static let spacing: CGFloat = 10
}

/// 1 行分の編集欄。1 行に アプリ / タイトルの絞り込み / 区画 / デスクトップ / 削除 を並べ、注意書きはその下に出す。
struct LayoutRowEditor: View {
    /// アプリの Picker で「bundle identifier を入力…」を表す tag。bundle identifier と重ならない値にする。
    private static let customBundleIDTag = "\u{0}custom"
    /// アプリの Picker で「ほかのアプリを選ぶ…」を表す tag。
    private static let chooseAppTag = "\u{0}choose"
    /// ファイル選択を最初に開くフォルダ。
    private static let applicationsFolder = URL(filePath: "/Applications", directoryHint: .isDirectory)

    let row: LayoutRow
    let showsDuplicateHint: Bool
    let onChange: (LayoutRow) -> Void
    let onDelete: () -> Void

    @State private var isEnteringBundleID = false
    @State private var isChoosingApp = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: LayoutRowColumns.spacing) {
                Group {
                    if isEnteringBundleID {
                        TextField("bundle identifier", text: Binding(
                            get: { row.bundleIdentifier },
                            set: { id in
                                var updated = row
                                updated.bundleIdentifier = id
                                updated.appName = Self.appName(for: id)
                                onChange(updated)
                            }
                        ))
                        .onSubmit { isEnteringBundleID = false }
                    } else {
                        appPicker
                    }
                }
                .frame(width: LayoutRowColumns.app, alignment: .leading)
                TextField("タイトル", text: Binding(
                    get: { row.titleFilter },
                    set: { filter in
                        var updated = row
                        updated.titleFilter = filter
                        onChange(updated)
                    }
                ), prompt: Text("絞り込まない"))
                .labelsHidden()
                .frame(maxWidth: .infinity)
                regionMenu
                    .frame(width: LayoutRowColumns.region, alignment: .leading)
                desktopPicker
                    .frame(width: LayoutRowColumns.desktop, alignment: .leading)
                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "minus.circle")
                }
                .buttonStyle(.borderless)
                .frame(width: LayoutRowColumns.remove)
                .help("行を削除（⌘Z で元に戻せます）")
                .accessibilityLabel("行を削除")
            }
            if let editorHint = row.editorHint {
                if editorHint.needsAction {
                    attention(editorHint.message)
                } else {
                    hint(editorHint.message)
                }
            }
            if showsDuplicateHint {
                hint("同じアプリが複数あります。区別するならタイトルで絞り込んでください。")
            }
        }
        .foregroundStyle(row.isEffective ? .primary : .secondary)
        .padding(.vertical, 2)
        // 起動していないアプリは、/Applications から名前で選ぶ。
        .fileImporter(isPresented: $isChoosingApp, allowedContentTypes: [.application]) { result in
            guard case .success(let url) = result else { return }
            choose(appAt: url)
        }
        .fileDialogDefaultDirectory(Self.applicationsFolder)
    }

    /// ファイル選択で選んだアプリを行に入れる。bundle identifier を読めないものは、ビープを鳴らして何もしない。
    private func choose(appAt url: URL) {
        guard let app = ChosenApp(url: url) else {
            NSSound.beep()
            return
        }
        var updated = row
        updated.bundleIdentifier = app.bundleIdentifier
        updated.appName = app.name
        onChange(updated)
    }

    /// 利用者がすることがある注意書き。直す欄（アプリのメニュー）の真下に、注意のアイコンと通常の色の文字で出す。
    /// 行は効かないあいだ灰色になるので、文字の色を primary に戻す。
    private func attention(_ text: String) -> some View {
        Label {
            Text(text)
                .foregroundStyle(.primary)
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill")
                .symbolRenderingMode(.multicolor)
        }
        .font(.callout)
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.leading, LayoutRowColumns.app + LayoutRowColumns.spacing)
    }

    /// 起動中の通常アプリを名前順に。同じ bundle identifier は 1 つにまとめる。
    private var runningApps: [(bundleID: String, name: String)] {
        var seen = Set<String>()
        return NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app -> (bundleID: String, name: String)? in
                guard let id = app.bundleIdentifier, seen.insert(id).inserted else { return nil }
                return (id, app.localizedName ?? id)
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private var appPicker: some View {
        let apps = runningApps
        let isListed = apps.contains { $0.bundleID == row.bundleIdentifier }
        return Picker("アプリ", selection: Binding(
            get: { row.bundleIdentifier },
            set: { id in
                if id == Self.chooseAppTag {
                    isChoosingApp = true
                    return
                }
                if id == Self.customBundleIDTag {
                    isEnteringBundleID = true
                    return
                }
                var updated = row
                updated.bundleIdentifier = id
                updated.appName = apps.first { $0.bundleID == id }?.name ?? Self.appName(for: id)
                onChange(updated)
            }
        )) {
            // 起動していないアプリ（または未選択）でも、いまの値を先頭に出す。
            if !isListed {
                Text(currentAppLabel).tag(row.bundleIdentifier)
                Divider()
            }
            ForEach(apps, id: \.bundleID) { app in
                Text(app.name).tag(app.bundleID)
            }
            Divider()
            // 起動していないアプリは、まず名前で選ばせる。ファイル選択で選べないものだけ、ID を手で入れる。
            Text("ほかのアプリを選ぶ…").tag(Self.chooseAppTag)
            Text("bundle identifier を入力…").tag(Self.customBundleIDTag)
        }
        .labelsHidden()
    }

    private var currentAppLabel: String {
        if row.bundleIdentifier.isEmpty { return "アプリを選択" }
        return row.appName.isEmpty ? row.bundleIdentifier : row.appName
    }

    private var regionMenu: some View {
        Menu {
            Button("変えない") { setAction(nil) }
            Divider()
            ForEach(SnapCommand.Category.allCases, id: \.self) { category in
                Menu(category.title) {
                    ForEach(category.actions, id: \.self) { action in
                        Button {
                            setAction(action)
                        } label: {
                            Label {
                                Text(action.title)
                            } icon: {
                                Image(nsImage: RegionMenuImages.image(for: action))
                            }
                        }
                    }
                }
            }
        } label: {
            // Menu のラベルでは Canvas が描かれないので、項目と同じ NSImage を使う。
            if let action = row.action {
                Label {
                    Text(action.title)
                } icon: {
                    Image(nsImage: RegionMenuImages.image(for: action))
                }
            } else {
                Text("変えない")
            }
        }
        .fixedSize()
    }

    private var desktopPicker: some View {
        Picker("デスクトップ", selection: Binding(
            get: { row.desktop },
            set: { desktop in
                var updated = row
                updated.desktop = desktop
                onChange(updated)
            }
        )) {
            Text("変えない").tag(Int?.none)
            ForEach(Array(LayoutRow.desktopRange), id: \.self) { number in
                Text("\(number)").tag(Int?.some(number))
            }
        }
        .labelsHidden()
        .fixedSize()
    }

    private func setAction(_ action: SnapAction?) {
        var updated = row
        updated.action = action
        onChange(updated)
    }

    /// bundle identifier からアプリ名を引く。起動中ならその名前、インストール済みならアプリのファイル名、どちらでもなければ id のまま。
    private static func appName(for bundleID: String) -> String {
        if let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first,
           let name = app.localizedName {
            return name
        }
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            return ChosenApp.displayName(at: url)
        }
        return bundleID
    }
}

/// 「いまの配置を保存」で、全行に入れるデスクトップ番号を 1 回だけ聞くシート。
private struct CaptureSheet: View {
    let onSave: (Int?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var desktop: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("いまの配置を保存")
                .font(.headline)
            Picker("各行のデスクトップ", selection: $desktop) {
                Text("変えない").tag(Int?.none)
                ForEach(Array(LayoutRow.desktopRange), id: \.self) { number in
                    Text("\(number)").tag(Int?.some(number))
                }
            }
            Text("いま表示しているデスクトップの番号を選ぶと、適用時にそのデスクトップへ移します。tatami からは今のデスクトップの番号が分からないので、選んでください。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Spacer()
                Button("キャンセル", role: .cancel) {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                Button("保存") {
                    onSave(desktop)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 380)
    }
}

/// 区画メニューの項目に付ける画像。NSMenu は SwiftUI のビューを描けないので NSImage にする。
@MainActor
private enum RegionMenuImages {
    private static var cache: [SnapAction: NSImage] = [:]

    static func image(for action: SnapAction) -> NSImage {
        if let cached = cache[action] {
            return cached
        }
        let renderer = ImageRenderer(content: RegionGlyph(action: action))
        renderer.scale = 2
        let image = renderer.nsImage ?? NSImage(size: NSSize(width: 24, height: 15))
        image.isTemplate = true
        cache[action] = image
        return image
    }
}
