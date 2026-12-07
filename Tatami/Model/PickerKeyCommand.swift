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
    /// ⌘⌫。選択中のセットを消す（確認せず、⌘Z で戻せる）。
    case delete
    case undo
    case redo

    /// 押された文字と修飾キーから操作を決める。修飾キーは ⌘ だけ、⌃ だけ、または ⌘⇧Z のときに限る。
    /// それ以外（修飾なし、⇧ や ⌥ が混ざる）は nil で、検索欄の入力などに任せる。
    static func resolve(characters: String, modifiers: EventModifiers) -> PickerKeyCommand? {
        let relevant = modifiers.intersection([.command, .control, .option, .shift])
        // ⌫ は DEL（U+007F）で届く。BS（U+0008）で届くこともあり、これは ⌃H と同じ文字なので、英字に戻す前に見る。
        if relevant == .command, characters == "\u{7F}" || characters == "\u{08}" {
            return .delete
        }
        switch (relevant, normalized(characters)) {
        case (.control, "p"): return .moveUp
        case (.control, "n"): return .moveDown
        case (.command, "e"): return .edit
        case (.command, "d"): return .toggleFavorite
        case (.command, "1"): return .selectTab(.sets)
        case (.command, "2"): return .selectTab(.regions)
        case (.command, "z"): return .undo
        case ([.command, .shift], "z"): return .redo
        default: return nil
        }
    }

    /// 小文字にそろえる。⌃ 付きのキーは制御文字（⌃N なら U+000E）で届くことがあるので、英小文字に戻す。
    private static func normalized(_ characters: String) -> String {
        guard characters.unicodeScalars.count == 1,
              let scalar = characters.unicodeScalars.first,
              (0x01...0x1A).contains(scalar.value),
              let letter = Unicode.Scalar(scalar.value + 0x60) else {
            return characters.lowercased()
        }
        return String(Character(letter))
    }
}

extension SnapAction {
    /// ピッカーの ⌘E で開く設定のカテゴリ。巡回コマンドにしか属さない区画（左半分など）は「半分」。
    var editCategory: SnapCommand.Category {
        singleCommand?.category ?? .halves
    }
}
