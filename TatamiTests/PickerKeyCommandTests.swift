import SwiftUI
import Testing
@testable import Tatami

struct PickerKeyCommandTests {
    func resolve(_ characters: String, _ modifiers: EventModifiers) -> PickerKeyCommand? {
        PickerKeyCommand.resolve(characters: characters, modifiers: modifiers)
    }

    @Test func コントロールPとNで上下() {
        #expect(resolve("p", .control) == .moveUp)
        #expect(resolve("n", .control) == .moveDown)
    }

    @Test func コマンドEで編集しコマンドDでお気に入り() {
        #expect(resolve("e", .command) == .edit)
        #expect(resolve("d", .command) == .toggleFavorite)
    }

    @Test func コマンド1と2でタブを選ぶ() {
        #expect(resolve("1", .command) == .selectTab(.sets))
        #expect(resolve("2", .command) == .selectTab(.regions))
    }

    @Test func コマンド削除で削除しコマンドZで取り消しとやり直し() {
        #expect(resolve("\u{7F}", .command) == .delete)
        #expect(resolve("\u{08}", .command) == .delete)
        #expect(resolve("z", .command) == .undo)
        #expect(resolve("Z", [.command, .shift]) == .redo)
        #expect(resolve("z", [.command, .shift]) == .redo)
        #expect(resolve("\u{7F}", []) == nil)                // 修飾なしの ⌫ は検索欄の文字を消す
    }

    @Test func コントロールで制御文字が届いても上下() {
        #expect(resolve("\u{10}", .control) == .moveUp)
        #expect(resolve("\u{0E}", .control) == .moveDown)
    }

    @Test func 大文字でも同じ() {
        #expect(resolve("E", .command) == .edit)
        #expect(resolve("N", .control) == .moveDown)
    }

    @Test func ほかの修飾キーが混ざれば何もしない() {
        #expect(resolve("n", [.control, .shift]) == nil)
        #expect(resolve("e", [.command, .option]) == nil)
    }

    @Test func コマンドPはコントロールPと取り違えない() {
        #expect(resolve("p", .command) == nil)
    }

    @Test func 修飾なしの文字は検索欄に打てる() {
        #expect(resolve("e", []) == nil)
        #expect(resolve("n", []) == nil)
    }

    @Test func 左半分の編集先は半分() {
        #expect(SnapAction.leftHalf.editCategory == .halves)
    }

    @Test func 右3分の1の編集先は3分の1() {
        #expect(SnapAction.rightThird.editCategory == .thirds)
    }
}
