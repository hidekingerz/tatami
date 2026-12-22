import Foundation
import Testing
@testable import Tatami

/// セットと行の「上へ移動」「下へ移動」が使う、id を指定した 1 つ分の移動。
struct MoveByIDTests {
    let a = LayoutRow(bundleIdentifier: "a", appName: "A")
    let b = LayoutRow(bundleIdentifier: "b", appName: "B")
    let c = LayoutRow(bundleIdentifier: "c", appName: "C")

    @Test func 上へ1つ動かす() {
        var rows = [a, b, c]
        let moved = rows.move(id: c.id, by: -1)
        #expect(moved)
        #expect(rows == [a, c, b])
    }

    @Test func 下へ1つ動かす() {
        var rows = [a, b, c]
        let moved = rows.move(id: a.id, by: 1)
        #expect(moved)
        #expect(rows == [b, a, c])
    }

    @Test func 端からはそれ以上動かない() {
        var rows = [a, b, c]
        let movedUp = rows.move(id: a.id, by: -1)
        let movedDown = rows.move(id: c.id, by: 1)
        #expect(!movedUp)
        #expect(!movedDown)
        #expect(rows == [a, b, c])
    }

    @Test func ないidは動かない() {
        var rows = [a, b]
        let moved = rows.move(id: c.id, by: 1)
        #expect(!moved)
        #expect(rows == [a, b])
    }

    /// メニューの項目を押せるかどうかの判定に使う。
    @Test func 動かせるかどうか() {
        let rows = [a, b, c]
        #expect(!rows.canMove(id: a.id, by: -1))
        #expect(rows.canMove(id: a.id, by: 1))
        #expect(rows.canMove(id: c.id, by: -1))
        #expect(!rows.canMove(id: c.id, by: 1))
        #expect(![a].canMove(id: a.id, by: 1))
    }
}
