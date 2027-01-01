import Foundation
import Funpon
import Testing
@testable import Tatami

@MainActor
final class GestureStoreTests {
    let suiteName = "dev.hidekingerz.tatamiTests.GestureStore.\(UUID().uuidString)"
    let defaults: UserDefaults
    init() { defaults = UserDefaults(suiteName: suiteName)! }
    deinit { UserDefaults.standard.removePersistentDomain(forName: suiteName) }

    @Test func 保存して読み戻せる() {
        let store = GestureStore(defaults: defaults)
        let binding = GestureBinding(gesture: Gesture([.down, .right]), action: .command(.cycleRight))
        store.add(binding)
        #expect(GestureStore(defaults: defaults).bindings == [binding])
    }

    @Test func アクションは決まった形で保存する() throws {
        let setID = UUID()
        let cases: [(GestureAction, [String: String])] = [
            (.picker, ["kind": "picker"]),
            (.command(.cycleLeft), ["kind": "command", "command": "cycleLeft"]),
            (.layoutSet(setID), ["kind": "layoutSet", "id": setID.uuidString]),
        ]
        for (action, expected) in cases {
            let data = try JSONEncoder().encode(action)
            #expect(try JSONDecoder().decode([String: String].self, from: data) == expected)
            #expect(try JSONDecoder().decode(GestureAction.self, from: data) == action)
        }
    }

    @Test func 更新と削除が保存され知らせる() {
        let store = GestureStore(defaults: defaults)
        var a = GestureBinding()
        let b = GestureBinding(action: .picker)
        var notified: [[GestureBinding]] = []
        store.onChange = { notified.append($0) }
        store.add(a)
        store.add(b)
        a.gesture = Gesture([.up])
        store.update(a)
        #expect(GestureStore(defaults: defaults).bindings == [a, b])
        store.remove(id: b.id)
        #expect(GestureStore(defaults: defaults).bindings == [a])
        #expect(notified.map(\.count) == [1, 2, 2, 1])
        store.update(b)
        store.remove(id: b.id)
        #expect(notified.count == 4)
    }

    @Test func 読めないデータは退避して空で起動する() {
        defaults.set(Data("not json".utf8), forKey: GestureStore.key)
        #expect(GestureStore(defaults: defaults).bindings.isEmpty)
        #expect(defaults.data(forKey: GestureStore.corruptKey) == Data("not json".utf8))
    }

    @Test func 退避したデータは上書きしない() {
        defaults.set(Data("first".utf8), forKey: GestureStore.key)
        GestureStore(defaults: defaults).add(GestureBinding())
        defaults.set(Data("second".utf8), forKey: GestureStore.key)
        #expect(GestureStore(defaults: defaults).bindings.isEmpty)
        #expect(defaults.data(forKey: GestureStore.corruptKey) == Data("first".utf8))
    }

    @Test func 知らないコマンドの行は_アクションなしで残り_ほかの行は読める() {
        let id1 = UUID(), id2 = UUID()
        let json = """
        [{"id":"\(id1)","gesture":{"directions":["left"]},"action":{"kind":"command","command":"noSuchCommand"}},
         {"id":"\(id2)","gesture":{"directions":["up"]},"action":{"kind":"picker"}}]
        """
        defaults.set(Data(json.utf8), forKey: GestureStore.key)
        let store = GestureStore(defaults: defaults)
        #expect(store.bindings.map(\.id) == [id1, id2])
        #expect(store.bindings[0].action == nil && store.bindings[0].gesture == Gesture([.left]))
        #expect(store.bindings[1].action == .picker)
        #expect(defaults.data(forKey: GestureStore.corruptKey) == nil)
    }

    @Test func 読めない動きは空にし_idが読めない行だけ捨てる() {
        let id1 = UUID(), id2 = UUID()
        let json = """
        [{"id":"\(id1)","gesture":{"directions":["left","left"]},"action":{"kind":"picker"}},
         {"id":"broken","action":{"kind":"picker"}},
         {"action":{"kind":"picker"}},
         {"id":"\(id2)"}]
        """
        defaults.set(Data(json.utf8), forKey: GestureStore.key)
        let store = GestureStore(defaults: defaults)
        #expect(store.bindings == [GestureBinding(id: id1, action: .picker), GestureBinding(id: id2)])
        #expect(defaults.data(forKey: GestureStore.corruptKey) == nil)
    }

    @Test(arguments: [#"{"id":"x"}"#, "[1,2]"])
    func オブジェクトの配列でなければ退避する(json: String) {
        defaults.set(Data(json.utf8), forKey: GestureStore.key)
        #expect(GestureStore(defaults: defaults).bindings.isEmpty)
        #expect(defaults.data(forKey: GestureStore.corruptKey) == Data(json.utf8))
    }

    @Test func 消されたセットを指す行は何もせず_戻れば効く() {
        let set = LayoutSet(name: "連絡")
        let store = GestureStore(defaults: defaults)
        let gesture = Gesture([.down, .up])!
        store.add(GestureBinding(gesture: gesture, action: .layoutSet(set.id)))
        #expect(store.action(for: gesture, sets: []) == nil)
        #expect(store.bindings.count == 1)
        #expect(store.action(for: gesture, sets: [set]) == .layoutSet(set.id))
    }

    @Test func 同じ動きの行が二つあれば先の行だけが効く() {
        let store = GestureStore(defaults: defaults)
        let gesture = Gesture([.left])!
        store.add(GestureBinding(gesture: gesture, action: .command(.cycleLeft)))
        store.add(GestureBinding(gesture: gesture, action: .command(.maximize)))
        #expect(store.action(for: gesture, sets: []) == .command(.cycleLeft))
    }

    @Test func ほかの行で使っている動きは断り_同じ行への入れ直しは通す() {
        let store = GestureStore(defaults: defaults)
        let a = GestureBinding(gesture: Gesture([.left]), action: .command(.cycleLeft))
        let b = GestureBinding()
        store.add(a); store.add(b)
        #expect(store.validate(Gesture([.left])!, for: b.id, sets: [])
            == "この動きは「左半分 → 左 1/3 → 左 2/3」で使っています。別の動きを選んでください。")
        #expect(store.validate(Gesture([.left])!, for: a.id, sets: []) == nil)
        #expect(store.validate(Gesture([.left, .down])!, for: b.id, sets: []) == nil)   // 「←」と「←↓」は両立
    }

    @Test func アクションのない行で使っている動きは_その旨で断る() {
        let store = GestureStore(defaults: defaults)
        store.add(GestureBinding(gesture: Gesture([.up])))
        #expect(store.validate(Gesture([.up])!, for: UUID(), sets: [])
            == "この動きは「アクションを選んでいない行」で使っています。別の動きを選んでください。")
    }

    @Test func アクションの名前() {
        let set = LayoutSet(name: "連絡")
        #expect(GestureAction.picker.label(sets: []) == "ピッカーを開く")
        #expect(GestureAction.command(.maximize).label(sets: []) == SnapCommand.maximize.title)
        #expect(GestureAction.layoutSet(set.id).label(sets: [set]) == "連絡")
        #expect(GestureAction.layoutSet(set.id).label(sets: []) == nil)
    }
}
