// Tatami/App/Settings/PermissionsPane.swift
import Funpon
import SwiftUI

/// 設定の「権限」タブ。アクセシビリティの許可と、デスクトップの移動に要る Mission Control の前提 3 つの状態を並べる。
///
/// 行は funpon の `StatusRow` で出し、文言は「項目名: 今の状態」と書く（funpon の「設定ウインドウのタブ」）。
/// アクセシビリティの状態は、メニューバーのメニューと同じ観測できる状態（`TrustStatus`）を読む。
/// Mission Control の設定は通知がないので、窓が前面にあるあいだ 1 秒おきに OS から読み直す。
struct PermissionsPane: View {
    let model: AppModel

    @Environment(\.openURL) private var openURL
    @Environment(\.appearsActive) private var appearsActive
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
                // メニューバーのメニューと同じ文言にする
                if model.trust.isTrusted {
                    StatusRow(PermissionsText.trusted, state: .met)
                } else {
                    StatusRow(PermissionsText.untrusted, state: .unmet, actionLabel: "システム設定を開く") {
                        model.permission.openSystemSettings()
                    }
                }
                caption("ウィンドウを動かすのに必要です")
            }
            Section("Mission Control") {
                // 満たすべき条件（「〜がオフ」）ではなく、今の状態を書く。条件は節の補足に書く
                if rearrangesSpaces {
                    StatusRow(
                        PermissionsText.rearranges(isOn: true), state: state(isMet: false), actionLabel: "オフにする…"
                    ) {
                        isConfirmingDisable = true
                    }
                } else {
                    StatusRow(PermissionsText.rearranges(isOn: false), state: state(isMet: true))
                }
                if switchesToAppSpace {
                    StatusRow(PermissionsText.switchesSpace(isOn: true), state: state(isMet: true))
                } else {
                    StatusRow(
                        PermissionsText.switchesSpace(isOn: false), state: state(isMet: false), actionLabel: "システム設定を開く"
                    ) {
                        open(Self.desktopSettingsURL)
                    }
                }
                desktopShortcutRow
                caption(PermissionsText.missionControlCaption)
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
        let status = DesktopShortcutStatus.evaluate(used: usedDesktops, enabled: enabledDesktopShortcuts)
        switch status {
        case .notUsed:
            StatusRow(PermissionsText.desktopShortcuts(status), state: .notNeeded)
        case .allEnabled:
            StatusRow(PermissionsText.desktopShortcuts(status), state: .met)
        case .missing:
            StatusRow(PermissionsText.desktopShortcuts(status), state: .unmet, actionLabel: "システム設定を開く") {
                open(Self.keyboardShortcutsURL)
            }
        }
    }

    /// デスクトップを使うセットがあるか。なければ Mission Control の前提は判定しない。
    private var usesDesktops: Bool { !usedDesktops.isEmpty }

    /// Mission Control の前提の状態。デスクトップを使わないなら、満たしていなくても「今は要らない」にする。
    private func state(isMet: Bool) -> StatusRow.State {
        switch RequirementStatus.evaluate(isMet: isMet, isNeeded: usesDesktops) {
        case .notNeeded: .notNeeded
        case .met: .met
        case .unmet: .unmet
        }
    }

    private func caption(_ text: String) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
    }

    private func open(_ url: URL?) {
        if let url { openURL(url) }
    }

    /// OS 側の設定を読み直す。アクセシビリティの状態は `TrustStatus` が追いつくので、ここでは OS に聞かない。
    private func refresh() {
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

/// 権限タブの行の文言。「項目名: 今の状態」と書く。
enum PermissionsText {
    static let trusted = "アクセシビリティ権限: 許可済み"
    static let untrusted = "アクセシビリティ権限: 未許可"

    /// システム設定での項目名をそのまま引く。利用者がシステム設定で同じ文字を探せるように。
    static func rearranges(isOn: Bool) -> String {
        "「最新の使用状況に基づいて操作スペースを自動的に並べ替える」: \(isOn ? "オン" : "オフ")"
    }

    static func switchesSpace(isOn: Bool) -> String {
        "「アプリケーションの切り替えで、アプリケーションのウインドウが開いているスペースに切り替える」: \(isOn ? "オン" : "オフ")"
    }

    static func desktopShortcuts(_ status: DesktopShortcutStatus) -> String {
        switch status {
        case .notUsed: "「デスクトップ N へ切り替え」のショートカット: 使うセットがないので不要"
        case .allEnabled: "「デスクトップ N へ切り替え」のショートカット: オン"
        case .missing(let desktops):
            "「デスクトップ \(desktops.map(String.init).joined(separator: "、")) へ切り替え」のショートカット: オフ"
        }
    }

    /// 満たすべき条件は、行ではなく補足に書く。
    static let missionControlCaption = "デスクトップの移動を使うときに必要です。1 つ目はオフ、2 つ目はオン、ショートカットはオンにします。"
}
