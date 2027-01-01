// Tatami/App/Settings/SettingsPane.swift
import AppKit
import Foundation
import Observation

/// 設定ウィンドウのタブ。allCases の順でツールバーに並ぶ（fuda の設定画面と同じ構成）。
enum SettingsPane: CaseIterable {
    case general
    case shortcuts
    case gestures
    case layoutSets
    case permissions

    var label: String {
        switch self {
        case .general: "一般"
        case .shortcuts: "ショートカット"
        case .gestures: "ジェスチャー"
        case .layoutSets: "セット"
        case .permissions: "権限"
        }
    }

    /// ツールバーのアイコン。セットだけは区画の図（ほかのタブと揃えた SF Symbol がないため）。
    @MainActor
    func image() -> NSImage? {
        switch self {
        case .general: NSImage(systemSymbolName: "gearshape", accessibilityDescription: label)
        case .shortcuts: NSImage(systemSymbolName: "keyboard", accessibilityDescription: label)
        case .gestures: NSImage(systemSymbolName: "hand.draw", accessibilityDescription: label)
        case .layoutSets: RegionGlyph.layoutSetsTabImage
        case .permissions: NSImage(systemSymbolName: "lock.shield", accessibilityDescription: label)
        }
    }
}

extension SettingsPane {
    /// route の行き先のタブ番号。route がなければ nil（前回のタブのまま開く）。
    static func tabIndex(for route: SettingsRoute?) -> Int? {
        route.flatMap { allCases.firstIndex(of: $0.pane) }
    }
}

/// 設定画面をどこまで開くか。ピッカーの ⌘E は区画のカテゴリやセットまで指定する。
enum SettingsRoute: Equatable {
    case pane(SettingsPane)
    /// ショートカットタブを開き、そのカテゴリの見出しまでスクロールする。
    case shortcuts(category: SnapCommand.Category)
    /// セットタブを開き、id があればそのセットを展開する。
    case layoutSet(id: UUID?)

    var pane: SettingsPane {
        switch self {
        case .pane(let pane): pane
        case .shortcuts: .shortcuts
        case .layoutSet: .layoutSets
        }
    }
}

/// 設定画面のタブへの指示を預かる。タブの中身がスクロールや展開をしたら nil に戻す。
@MainActor
@Observable
final class SettingsNavigation {
    var pendingCategory: SnapCommand.Category?
    var pendingSetID: UUID?

    func receive(_ route: SettingsRoute) {
        switch route {
        case .pane: break
        case .shortcuts(let category): pendingCategory = category
        case .layoutSet(let id): pendingSetID = id
        }
    }
}
