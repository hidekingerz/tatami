import Foundation
import Testing
@testable import Tatami

@MainActor
final class PickerTextSizeTests {
    let suiteName = "dev.hidekingerz.tatamiTests.PickerTextSize.\(UUID().uuidString)"
    let defaults: UserDefaults
    init() { defaults = UserDefaults(suiteName: suiteName)! }
    deinit { UserDefaults.standard.removePersistentDomain(forName: suiteName) }

    @Test func 倍率は標準1大1点2特大1点4() {
        #expect([PickerTextSize.standard, .large, .extraLarge].map(\.scale) == [1.0, 1.2, 1.4])
    }

    @Test func ラベルは標準と大と特大() {
        #expect(PickerTextSize.allCases.map(\.label) == ["標準", "大", "特大"])
    }

    @Test func 未設定なら大() {
        #expect(PickerTextSize.current(defaults) == .large)
    }

    @Test func 不正な値なら大() {
        defaults.set("huge", forKey: PickerTextSize.defaultsKey)
        #expect(PickerTextSize.current(defaults) == .large)
    }

    @Test func 保存した値を読む() {
        defaults.set("standard", forKey: PickerTextSize.defaultsKey)
        #expect(PickerTextSize.current(defaults) == .standard)
    }
}
