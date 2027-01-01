import AppKit
import Funpon
import SwiftUI
import UniformTypeIdentifiers

/// 設定の「ジェスチャー」タブ。使うかときっかけ、動きとアクションの割り当て、使わないアプリを並べる。
///
/// 割り当ては `GestureStore`、設定は `GestureSettings` のメソッドだけで読み書きし、変更はその場で保存する。
/// 動きを記録しているあいだは監視を止める（自分の記録する動きで、アクションが走らないように）。
struct GesturesPane: View {
    let model: AppModel

    /// 記録中の行。監視を止めるのと再開するのを、ここで数える。
    @State private var recordingRows = RecordingRows()
    @State private var isChoosingApp = false

    /// ファイル選択を最初に開くフォルダ。
    private static let applicationsFolder = URL(filePath: "/Applications", directoryHint: .isDirectory)

    init(model: AppModel) {
        self.model = model
    }

    private var store: GestureStore { model.gestureStore }
    private var settings: GestureSettings { model.gestureSettings }

    var body: some View {
        Form {
            Section {
                enabledToggle
                GestureTriggerPicker(selection: Binding(
                    get: { settings.trigger },
                    set: { settings.trigger = $0 }
                ))
                .disabled(!settings.isEnabled)
                if settings.trigger == .rightButton {
                    GestureHoldDelayPicker(selection: Binding(
                        get: { settings.holdDelay },
                        set: { settings.holdDelay = $0 }
                    ))
                    .disabled(!settings.isEnabled)
                }
            }
            Section("動き") {
                bindingRows
            }
            .disabled(!settings.isEnabled)
            Section("使わないアプリ") {
                excludedApps
            }
            .disabled(!settings.isEnabled)
        }
        .formStyle(.grouped)
        // 記録中の行を残したままタブが消えても、監視を止めたままにしない。
        .onDisappear { apply(recordingRows.clear()) }
        .fileImporter(isPresented: $isChoosingApp, allowedContentTypes: [.application]) { result in
            guard case .success(let url) = result else { return }
            exclude(appAt: url)
        }
        .fileDialogDefaultDirectory(Self.applicationsFolder)
    }

    // MARK: - 使うかどうか

    /// トグルと、tap を作れなかったときの注意書き。直す欄がないので、注意書きはトグルの真下に置く。
    private var enabledToggle: some View {
        VStack(alignment: .leading, spacing: 4) {
            Toggle("ジェスチャーを使う", isOn: Binding(
                get: { settings.isEnabled },
                set: { isOn in
                    settings.isEnabled = isOn
                    // 権限がなければ求める。オンのままにしておけば、許可されたときに監視が始まる。
                    if isOn && !model.trust.isTrusted { model.permission.requestAccess() }
                }
            ))
            if model.gestures.tapUnavailable {
                SettingsAttention("ジェスチャーを読めないので、tatami を再起動してください")
            }
        }
    }

    // MARK: - 動き

    @ViewBuilder
    private var bindingRows: some View {
        let sets = model.layoutSets.sets
        let groups = Self.actionGroups(sets: sets)
        ForEach(store.bindings) { binding in
            bindingRow(binding, groups: groups, sets: sets)
        }
        HStack {
            Spacer()
            Button {
                store.add(GestureBinding())
            } label: {
                Label("追加", systemImage: "plus.circle")
            }
            .buttonStyle(.borderless)
        }
    }

    /// 1 行分: 記録欄 / アクション / 消すボタン。することがあれば、注意書きを下に出す。
    private func bindingRow(_ binding: GestureBinding, groups: [ActionGroup], sets: [LayoutSet]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                GestureRecorder(
                    gesture: Binding(
                        get: { binding.gesture },
                        set: { gesture in edit(binding.id) { $0.gesture = gesture } }
                    ),
                    validate: { store.validate($0, for: binding.id, sets: model.layoutSets.sets) },
                    onRecordingChange: { apply(recordingRows.update(binding.id, isRecording: $0)) }
                )
                Picker("アクション", selection: Binding(
                    get: { Self.selectedAction(for: binding, sets: sets) },
                    set: { action in edit(binding.id) { $0.action = action } }
                )) {
                    Text("アクションを選ぶ").tag(GestureAction?.none)
                    ForEach(groups, id: \.title) { group in
                        if let title = group.title {
                            Section(title) { actionItems(group.actions, sets: sets) }
                        } else {
                            actionItems(group.actions, sets: sets)
                        }
                    }
                }
                .labelsHidden()
                .frame(maxWidth: .infinity, alignment: .leading)
                removeButton("この動きを消す") {
                    // 記録中の行を消しても、監視を止めたままにしない。
                    apply(recordingRows.update(binding.id, isRecording: false))
                    store.remove(id: binding.id)
                }
            }
            if let attention = Self.attention(for: binding, sets: sets) {
                SettingsAttention(attention)
            }
        }
        .padding(.vertical, 2)
    }

    private func actionItems(_ actions: [GestureAction], sets: [LayoutSet]) -> some View {
        ForEach(actions, id: \.self) { action in
            Text(action.label(sets: sets) ?? "").tag(GestureAction?.some(action))
        }
    }

    /// store にある最新の行を変更して保存する。描画時点の値を元にして、続けて届いた変更を上書きしないため。
    private func edit(_ id: UUID, _ transform: (inout GestureBinding) -> Void) {
        guard var latest = store.bindings.first(where: { $0.id == id }) else { return }
        transform(&latest)
        store.update(latest)
    }

    private func apply(_ change: RecordingRows.Change?) {
        switch change {
        case .pause: model.gestures.pause(GestureCoordinator.recording)
        case .resume: model.gestures.resume(GestureCoordinator.recording)
        case nil: break
        }
    }

    // MARK: - 使わないアプリ

    @ViewBuilder
    private var excludedApps: some View {
        ForEach(settings.excludedApps, id: \.self) { bundleIdentifier in
            HStack {
                let name = Self.appName(for: bundleIdentifier) {
                    NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0)
                }
                Text(name)
                Spacer()
                removeButton(Self.removeAppLabel(appName: name)) {
                    settings.include(bundleIdentifier)
                }
            }
        }
        HStack {
            Spacer()
            Button {
                isChoosingApp = true
            } label: {
                Label("アプリを追加…", systemImage: "plus.circle")
            }
            .buttonStyle(.borderless)
        }
        Text("ここに入れたアプリが前面にあるあいだは、ジェスチャーを読みません")
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    /// bundle identifier を読めないものは、ビープを鳴らして何もしない（セットの行と同じ）。
    private func exclude(appAt url: URL) {
        guard let app = ChosenApp(url: url) else {
            NSSound.beep()
            return
        }
        settings.exclude(app.bundleIdentifier)
    }

    /// 一覧から消すボタン。見た目はセットタブの行の削除と同じ。
    private func removeButton(_ label: String, action: @escaping () -> Void) -> some View {
        Button(role: .destructive, action: action) {
            Image(systemName: "minus.circle")
        }
        .buttonStyle(.borderless)
        .help(label)
        .accessibilityLabel(label)
    }
}

// MARK: - 表示の中身

extension GesturesPane {
    /// アクションのメニューのまとまり。title は区切りの見出し。
    struct ActionGroup: Equatable {
        let title: String?
        let actions: [GestureAction]
    }

    /// アクションのメニューの中身。ピッカー、区画（カテゴリごと）、セットの順。
    static func actionGroups(sets: [LayoutSet]) -> [ActionGroup] {
        var groups = [ActionGroup(title: nil, actions: [.picker])]
        groups += SnapCommand.Category.allCases.map { category in
            ActionGroup(title: category.title, actions: category.commands.map(GestureAction.command))
        }
        if !sets.isEmpty {
            groups.append(ActionGroup(title: "セット", actions: sets.map { .layoutSet($0.id) }))
        }
        return groups
    }

    /// メニューで選ばれて見えるアクション。消されたセットを指していれば、未選択（保存した値は変えない）。
    static func selectedAction(for binding: GestureBinding, sets: [LayoutSet]) -> GestureAction? {
        binding.action.flatMap { $0.label(sets: sets) == nil ? nil : $0 }
    }

    /// 行の下に出す注意書き。なければ nil。
    static func attention(for binding: GestureBinding, sets: [LayoutSet]) -> String? {
        if binding.gesture == nil { return "動きを記録してください" }
        if selectedAction(for: binding, sets: sets) == nil { return "アクションを選んでください" }
        return nil
    }

    /// 使わないアプリを消すボタンの名前。英字の名前と日本語のあいだには半角の空白を入れる（funpon の決まり）。
    static func removeAppLabel(appName: String) -> String {
        let separator = appName.last?.isASCII == true ? " " : ""
        return "\(appName)\(separator)を一覧から外す"
    }

    /// 一覧に出すアプリの名前。アプリを引けなければ bundle identifier。
    static func appName(for bundleIdentifier: String, url: (String) -> URL?) -> String {
        url(bundleIdentifier).map { ChosenApp.displayName(at: $0) } ?? bundleIdentifier
    }
}

/// 動きを記録している行。監視を止めるか再開するかを、変わり目だけで返す。
struct RecordingRows {
    enum Change: Equatable {
        case pause, resume
    }

    private var ids: Set<UUID> = []

    mutating func update(_ id: UUID, isRecording: Bool) -> Change? {
        let wasEmpty = ids.isEmpty
        if isRecording {
            ids.insert(id)
        } else {
            ids.remove(id)
        }
        guard ids.isEmpty != wasEmpty else { return nil }
        return wasEmpty ? .pause : .resume
    }

    /// すべての行の記録を終えたことにする。
    mutating func clear() -> Change? {
        guard !ids.isEmpty else { return nil }
        ids = []
        return .resume
    }
}
