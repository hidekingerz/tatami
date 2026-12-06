// Tatami/Model/PickerKeyCommand.swift
import SwiftUI

/// ピッカーで修飾キーと文字の組み合わせに割り当てた操作。fuda のパネルと同じキーにする。
/// 矢印・⏎・⇥・esc は PickerView の `.onKeyPress` で個別に受ける。
enum PickerKeyCommand: Equatable {
    case moveUp
    case moveDown
    case edit
    case toggleFavorite
    case selectTab(PickerTab)

    /// 押された文字と修飾キーから操作を決める。修飾キーは ⌘ だけ、または ⌃ だけのときに限る。
    /// それ以外（修飾なし、⇧ や ⌥ が混ざる）は nil で、検索欄の入力などに任せる。
    static func resolve(characters: String, modifiers: EventModifiers) -> PickerKeyCommand? {
        let relevant = modifiers.intersection([.command, .control, .option, .shift])
        switch (relevant, characters.lowercased()) {
        case (.control, "p"): return .moveUp
        case (.control, "n"): return .moveDown
        case (.command, "e"): return .edit
        case (.command, "d"): return .toggleFavorite
        case (.command, "1"): return .selectTab(.sets)
        case (.command, "2"): return .selectTab(.regions)
        default: return nil
        }
    }
}

extension SnapAction {
    /// ピッカーの ⌘E で開く設定のカテゴリ。巡回コマンドにしか属さない区画（左半分など）は「半分」。
    var editCategory: SnapCommand.Category {
        singleCommand?.category ?? .halves
    }
}
