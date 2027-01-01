// Tatami/App/Settings/SettingsWindowController.swift
import AppKit
import Funpon
import SwiftUI

/// 設定ウィンドウ。窓とタブの切り替えは funpon の SettingsWindow（fuda と同じ）が受け持ち、
/// ここでは tatami のタブの中身と大きさを決める。
@MainActor
final class SettingsWindowController {
    private let window: SettingsWindow

    init(model: AppModel) {
        window = SettingsWindow(tabs: SettingsPane.allCases.map { pane in
            SettingsWindow.Tab(label: pane.label, image: pane.image(), content: Self.content(for: pane, model: model))
        })
    }

    /// route の行き先のタブを選んで前面に出す。nil なら前回のタブのまま開く（fuda と同じ）。
    func show(_ route: SettingsRoute?) {
        window.show(tab: SettingsPane.tabIndex(for: route))
    }

    private static func content(for pane: SettingsPane, model: AppModel) -> AnyView {
        switch pane {
        case .general:
            AnyView(GeneralPane(layoutSets: model.layoutSets))
        case .shortcuts:
            AnyView(
                ShortcutsPane(
                    settings: model.settings, favorites: model.favorites,
                    navigation: model.navigation, layoutSets: model.layoutSets
                )
                .frame(width: 520, height: 560)
            )
        case .gestures:
            AnyView(GesturesPane(model: model).frame(width: 520, height: 560))
        case .layoutSets:
            AnyView(LayoutSetsTab(model: model).frame(width: 760, height: 600))
        case .permissions:
            AnyView(PermissionsPane(model: model))
        }
    }
}
