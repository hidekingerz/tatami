import Testing
@testable import Tatami

struct DesktopSetupStatusTests {
    @Test func 使っている番号がなければnotUsed() {
        #expect(DesktopShortcutStatus.evaluate(used: [], enabled: [1, 2]) == .notUsed)
    }

    @Test func 全部有効ならallEnabled() {
        #expect(DesktopShortcutStatus.evaluate(used: [1, 2], enabled: [1, 2, 3]) == .allEnabled)
    }

    @Test func 足りない番号を昇順で返す() {
        #expect(DesktopShortcutStatus.evaluate(used: [3, 1, 2], enabled: [2]) == .missing([1, 3]))
    }

    @Test func デスクトップを使わないなら前提は判定しない() {
        #expect(RequirementStatus.evaluate(isMet: false, isNeeded: false) == .notNeeded)
        #expect(RequirementStatus.evaluate(isMet: true, isNeeded: false) == .notNeeded)
    }

    @Test func 使うなら満たしているかで判定する() {
        #expect(RequirementStatus.evaluate(isMet: true, isNeeded: true) == .met)
        #expect(RequirementStatus.evaluate(isMet: false, isNeeded: true) == .unmet)
    }
}
