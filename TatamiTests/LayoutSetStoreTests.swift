import Foundation
import Testing
@testable import Tatami

@MainActor
final class LayoutSetStoreTests {
    let suiteName = "dev.hidekingerz.tatamiTests.LayoutSetStore.\(UUID().uuidString)"
    let defaults: UserDefaults
    init() { defaults = UserDefaults(suiteName: suiteName)! }
    deinit { UserDefaults.standard.removePersistentDomain(forName: suiteName) }

    func row(_ app: String) -> LayoutRow {
        LayoutRow(bundleIdentifier: "com.example.\(app)", appName: app, action: .maximize)
    }

    @Test func 取り消せる削除は同じ位置に戻しやり直せる() {
        let store = LayoutSetStore(defaults: defaults)
        let a = LayoutSet(name: "作業"), b = LayoutSet(name: "連絡"), c = LayoutSet(name: "会議")
        [a, b, c].forEach(store.add)
        let undo = UndoManager()
        undo.groupsByEvent = false

        undo.beginUndoGrouping()
        let removed = store.removeUndoably(id: b.id, undoManager: undo)
        undo.endUndoGrouping()
        #expect(removed == b)
        #expect(store.sets == [a, c])
        #expect(undo.undoActionName == "セットの削除")

        undo.undo()
        #expect(store.sets == [a, b, c])
        #expect(undo.canRedo)

        undo.redo()
        #expect(store.sets == [a, c])
        #expect(undo.canUndo)
    }

    @Test func セットを1つ分動かすと保存し変更を知らせる() {
        let store = LayoutSetStore(defaults: defaults)
        let a = LayoutSet(name: "作業"), b = LayoutSet(name: "連絡"), c = LayoutSet(name: "会議")
        [a, b, c].forEach(store.add)
        var notified: [[LayoutSet]] = []
        store.onChange = { notified.append($0) }

        store.move(id: c.id, by: -1)
        #expect(store.sets == [a, c, b])
        #expect(notified == [[a, c, b]])
        #expect(LayoutSetStore(defaults: defaults).sets == [a, c, b])
    }

    @Test func 端のセットを外へ動かしても何も変わらず知らせもしない() {
        let store = LayoutSetStore(defaults: defaults)
        let a = LayoutSet(name: "作業"), b = LayoutSet(name: "連絡")
        [a, b].forEach(store.add)
        var notified = 0
        store.onChange = { _ in notified += 1 }

        store.move(id: a.id, by: -1)
        store.move(id: b.id, by: 1)
        #expect(store.sets == [a, b])
        #expect(notified == 0)
    }

    @Test func ないセットの取り消せる削除は何もしない() {
        let store = LayoutSetStore(defaults: defaults)
        let undo = UndoManager()
        #expect(store.removeUndoably(id: UUID(), undoManager: undo) == nil)
        #expect(!undo.canUndo)
    }

    @Test func 何もなければ空() {
        #expect(LayoutSetStore(defaults: defaults).sets.isEmpty)
    }

    @Test func 追加と更新と削除が保存され別インスタンスで読める() {
        let store = LayoutSetStore(defaults: defaults)
        var set = LayoutSet(name: "作業", rows: [row("a")])
        store.add(set)
        set.name = "作業2"
        set.rows.append(row("b"))
        store.update(set)
        store.add(LayoutSet(name: "連絡"))
        #expect(LayoutSetStore(defaults: defaults).sets == store.sets)
        #expect(store.sets.map(\.name) == ["作業2", "連絡"])
        #expect(store.set(id: set.id)?.rows.count == 2)

        store.remove(id: set.id)
        #expect(LayoutSetStore(defaults: defaults).sets.map(\.name) == ["連絡"])
    }

    @Test func 並び替えが保存される() {
        let store = LayoutSetStore(defaults: defaults)
        store.add(LayoutSet(name: "a"))
        store.add(LayoutSet(name: "b"))
        store.add(LayoutSet(name: "c"))
        store.move(fromOffsets: IndexSet(integer: 2), toOffset: 0)
        #expect(LayoutSetStore(defaults: defaults).sets.map(\.name) == ["c", "a", "b"])
    }

    @Test func 削除したセットを元の位置に戻せる() {
        let store = LayoutSetStore(defaults: defaults)
        store.add(LayoutSet(name: "a"))
        let b = LayoutSet(name: "b", rows: [row("x")])
        store.add(b)
        store.add(LayoutSet(name: "c"))
        store.remove(id: b.id)
        store.insert(b, at: 1)
        #expect(store.sets.map(\.name) == ["a", "b", "c"])
        #expect(LayoutSetStore(defaults: defaults).sets == store.sets)
    }

    @Test func 戻す位置が末尾より後ろなら末尾に足す() {
        let store = LayoutSetStore(defaults: defaults)
        store.add(LayoutSet(name: "a"))
        store.insert(LayoutSet(name: "b"), at: 5)
        #expect(store.sets.map(\.name) == ["a", "b"])
    }

    @Test func 壊れたJSONは退避して空で起動する() {
        defaults.set(Data("not json".utf8), forKey: LayoutSetStore.key)
        let store = LayoutSetStore(defaults: defaults)
        #expect(store.sets.isEmpty)
        #expect(defaults.data(forKey: LayoutSetStore.corruptKey) == Data("not json".utf8))
        store.add(LayoutSet(name: "new"))
        #expect(defaults.data(forKey: LayoutSetStore.corruptKey) == Data("not json".utf8))
        #expect(LayoutSetStore(defaults: defaults).sets.map(\.name) == ["new"])
    }

    @Test func 変更のたびにonChangeが呼ばれる() {
        let store = LayoutSetStore(defaults: defaults)
        var counts: [Int] = []
        store.onChange = { counts.append($0.count) }
        let set = LayoutSet(name: "a")
        store.add(set)
        store.update(set)
        store.remove(id: set.id)
        #expect(counts == [1, 1, 0])
    }
}
