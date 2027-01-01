import Foundation
import Funpon
import Testing
@testable import Tatami

@MainActor
struct GesturesPaneTests {
    // MARK: - アクションのメニュー

    @Test func アクションはピッカー_区画_セットの順() {
        let set = LayoutSet(name: "連絡")
        let groups = GesturesPane.actionGroups(sets: [set])
        #expect(groups.first == .init(title: nil, actions: [.picker]))
        #expect(groups.dropFirst().dropLast().map(\.title) == SnapCommand.Category.allCases.map(\.title))
        #expect(groups.dropFirst().dropLast().flatMap(\.actions) == SnapCommand.allCases.map(GestureAction.command))
        #expect(groups.last == .init(title: "セット", actions: [.layoutSet(set.id)]))
    }

    @Test func セットがなければセットのまとまりを出さない() {
        #expect(GesturesPane.actionGroups(sets: []).count == 1 + SnapCommand.Category.allCases.count)
    }

    @Test func 消されたセットを指すアクションは未選択として見せる() {
        let set = LayoutSet(name: "連絡")
        let binding = GestureBinding(action: .layoutSet(set.id))
        #expect(GesturesPane.selectedAction(for: binding, sets: []) == nil)
        #expect(GesturesPane.selectedAction(for: binding, sets: [set]) == .layoutSet(set.id))
        #expect(GesturesPane.selectedAction(for: GestureBinding(action: .picker), sets: []) == .picker)
    }

    // MARK: - 注意書き

    @Test func することがある行に注意書きを出す() {
        let set = LayoutSet(name: "連絡")
        #expect(GesturesPane.attention(for: GestureBinding(), sets: []) == "動きを記録してください")
        #expect(GesturesPane.attention(for: GestureBinding(gesture: Gesture([.left])), sets: []) == "アクションを選んでください")
        #expect(GesturesPane.attention(for: GestureBinding(gesture: Gesture([.left]), action: .layoutSet(set.id)), sets: [])
            == "アクションを選んでください")
        #expect(GesturesPane.attention(for: GestureBinding(gesture: Gesture([.left]), action: .layoutSet(set.id)), sets: [set]) == nil)
    }

    // MARK: - 使わないアプリ

    @Test func アプリを引けなければbundle_identifierを出す() {
        #expect(GesturesPane.appName(for: "com.example.gone", url: { _ in nil }) == "com.example.gone")
    }

    @Test func アプリを引けたらその名前を出す() {
        let url = URL(filePath: "/System/Applications/Calculator.app", directoryHint: .isDirectory)
        #expect(GesturesPane.appName(for: "com.apple.calculator", url: { _ in url }) == ChosenApp.displayName(at: url))
    }

    @Test func 消すボタンはアプリの名前で読み分ける() {
        #expect(GesturesPane.removeAppLabel(appName: "Safari") == "Safari を一覧から外す")
        #expect(GesturesPane.removeAppLabel(appName: "メモ") == "メモを一覧から外す")
    }

    // MARK: - 記録中の監視の停止

    @Test func 最初の行で止め最後の行で再開する() {
        var rows = RecordingRows()
        let a = UUID()
        let b = UUID()
        let first = rows.update(a, isRecording: true)
        let second = rows.update(b, isRecording: true)
        let third = rows.update(a, isRecording: false)
        let fourth = rows.update(b, isRecording: false)
        #expect(first == .pause)
        #expect(second == nil)
        #expect(third == nil)
        #expect(fourth == .resume)
    }

    @Test func 記録していない行の終了は何もしない() {
        var rows = RecordingRows()
        let change = rows.update(UUID(), isRecording: false)
        #expect(change == nil)
    }

    @Test func まとめて終えると再開し_後から届く終了は無視する() {
        var rows = RecordingRows()
        let id = UUID()
        _ = rows.update(id, isRecording: true)
        let cleared = rows.clear()
        let late = rows.update(id, isRecording: false)
        let again = rows.clear()
        #expect(cleared == .resume)
        #expect(late == nil)
        #expect(again == nil)
    }
}
