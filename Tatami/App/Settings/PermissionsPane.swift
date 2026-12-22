// Tatami/App/Settings/PermissionsPane.swift
import Funpon
import SwiftUI

/// 設定の「権限」タブ。アクセシビリティの許可と、デスクトップの移動に要る Mission Control の前提 3 つの状態を並べる。
/// 状態は fuda と同じく 1 秒おきに OS から読み直す。
struct PermissionsPane: View {
    let model: AppModel

    @Environment(\.openURL) private var openURL
    @Environment(\.appearsActive) private var appearsActive
    @State private var isTrusted = false
    /// Mission Control の自動並べ替え（mru-spaces）がオンか。
    @State private var rearrangesSpaces = false
    /// 「アプリケーションの切り替えで…スペースに切り替える」（workspaces-auto-swoosh）がオンか。
    @State private var switchesToAppSpace = true
    /// 「デスクトップ N へ切り替え」が有効な N。
    @State private var enabledDesktopShortcuts: Set<Int> = []
    @State private var isConfirmingDisable = false
    @State private var disableFailed = false

    private static let desktopSettingsURL = URL(string: "x-apple.systempreferences:com.apple.Desktop-Settings.extension")
    private static let keyboardShortcutsURL = URL(string: "x-apple.systempreferences:com.apple.Keyboard-Settings.extension?Shortcuts")

    /// いずれかのセットの行が指しているデスクトップ番号。
    private var usedDesktops: Set<Int> {
        Set(model.layoutSets.sets.flatMap(\.effectiveRows).compactMap(\.desktop))
    }

    var body: some View {
        Form {
            Section("アクセシビリティ") {
                HStack {
                    statusIcon(isTrusted)
                    Text(isTrusted ? "アクセシビリティ: 許可済み" : "アクセシビリティ: 未許可")
                    Spacer()
                    if !isTrusted {
                        Button("システム設定を開く") { model.permission.openSystemSettings() }
                    }
                }
                caption("ウィンドウを動かすのに必要です")
            }
            Section("Mission Control") {
                HStack(alignment: .top) {
                    requirementIcon(!rearrangesSpaces)
                    Text("「最新の使用状況に基づいて操作スペースを自動的に並べ替える」がオフ")
                        .foregroundStyle(usesDesktops ? .primary : .secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    if rearrangesSpaces {
                        Button("オフにする…") { isConfirmingDisable = true }
                    }
                }
                HStack(alignment: .top) {
                    requirementIcon(switchesToAppSpace)
                    Text("「アプリケーションの切り替えで、アプリケーションのウインドウが開いているスペースに切り替える」がオン")
                        .foregroundStyle(usesDesktops ? .primary : .secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    if !switchesToAppSpace {
                        Button("システム設定を開く") { open(Self.desktopSettingsURL) }
                    }
                }
                desktopShortcutRow
                caption("デスクトップの移動を使うときに必要です")
            }
        }
        .funponSettingsForm(width: 520)
        .confirmationDialog(
            "Dock を再起動します。デスクトップの並びが変わることがあります。",
            isPresented: $isConfirmingDisable
        ) {
            Button("オフにする") { disableAutomaticRearrangement() }
            Button("キャンセル", role: .cancel) {}
        }
        .alert("自動並べ替えをオフにできませんでした", isPresented: $disableFailed) {
            Button("システム設定を開く") { open(Self.desktopSettingsURL) }
            Button("閉じる", role: .cancel) {}
        } message: {
            Text("システム設定 → デスクトップと Dock で手動でオフにしてください")
        }
        // 窓が前面にある間だけ 1 秒おきに読み直す（fuda と同じ間隔）。窓は閉じても解放されないので、
        // .task だけでは止まらない。閉じたりほかのアプリへ移ったりしたら止め、戻ってきたらすぐ読み直す。
        .task(id: appearsActive) {
            guard appearsActive else { return }
            while !Task.isCancelled {
                refresh()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    @ViewBuilder
    private var desktopShortcutRow: some View {
        switch DesktopShortcutStatus.evaluate(used: usedDesktops, enabled: enabledDesktopShortcuts) {
        case .notUsed:
            HStack {
                Image(systemName: "minus.circle")
                    .foregroundStyle(.secondary)
                Text("「デスクトップ N へ切り替え」のショートカット: 使うセットがないので不要")
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        case .allEnabled:
            HStack {
                statusIcon(true)
                Text("「デスクトップ N へ切り替え」のショートカットが有効")
            }
        case .missing(let desktops):
            HStack(alignment: .top) {
                statusIcon(false)
                Text("デスクトップ \(desktops.map(String.init).joined(separator: "、")) へ切り替えるショートカットがオフ")
                    .fixedSize(horizontal: false, vertical: true)
                Spacer()
                Button("システム設定を開く") { open(Self.keyboardShortcutsURL) }
            }
        }
    }

    /// デスクトップを使うセットがあるか。なければ Mission Control の前提は判定しない。
    private var usesDesktops: Bool { !usedDesktops.isEmpty }

    /// Mission Control の前提のアイコン。デスクトップを使わないなら、満たしていなくても灰色の「−」にする。
    @ViewBuilder
    private func requirementIcon(_ isMet: Bool) -> some View {
        switch RequirementStatus.evaluate(isMet: isMet, isNeeded: usesDesktops) {
        case .notNeeded:
            Image(systemName: "minus.circle")
                .foregroundStyle(.secondary)
        case .met:
            statusIcon(true)
        case .unmet:
            statusIcon(false)
        }
    }

    private func statusIcon(_ ok: Bool) -> some View {
        Image(systemName: ok ? "checkmark.circle.fill" : "xmark.circle.fill")
            .foregroundStyle(ok ? .green : .red)
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    private func open(_ url: URL?) {
        if let url { openURL(url) }
    }

    /// 権限と OS 側の設定を読み直す。
    private func refresh() {
        isTrusted = model.permission.isTrusted
        rearrangesSpaces = model.dockPreferences.rearrangesSpacesAutomatically
        switchesToAppSpace = model.dockPreferences.switchesToAppSpace
        enabledDesktopShortcuts = Set(LayoutRow.desktopRange.filter {
            model.missionControl.switchToDesktopShortcut($0) != nil
        })
    }

    /// mru-spaces を書き換えて Dock を再起動する（終了を待つので少し固まる）。直後に読み直す。
    private func disableAutomaticRearrangement() {
        do {
            try model.dockPreferences.disableAutomaticRearrangement()
        } catch {
            disableFailed = true
        }
        refresh()
    }
}
