import Foundation
import Funpon
import Testing
@testable import Tatami

final class TextSizeKeyTests {
    let suiteName = "dev.hidekingerz.tatamiTests.TextSizeKey.\(UUID().uuidString)"
    let defaults: UserDefaults
    init() { defaults = UserDefaults(suiteName: suiteName)! }
    deinit { UserDefaults.standard.removePersistentDomain(forName: suiteName) }

    @Test func 保存キーは今までと同じ() {
        #expect(TextSize.pickerDefaultsKey == "picker.textSize")
    }

    @Test func 保存済みの標準を読める() {
        defaults.set("standard", forKey: "picker.textSize")
        #expect(TextSize.current(key: TextSize.pickerDefaultsKey, defaults: defaults) == .standard)
    }
}
