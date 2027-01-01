import Foundation
import Funpon
import Testing
@testable import Tatami

@MainActor
final class GestureSettingsTests {
    let suiteName = "dev.hidekingerz.tatamiTests.GestureSettings.\(UUID().uuidString)"
    let defaults: UserDefaults
    init() { defaults = UserDefaults(suiteName: suiteName)! }
    deinit { UserDefaults.standard.removePersistentDomain(forName: suiteName) }

    @Test func 初期値はオフで右ボタン() {
        let settings = GestureSettings(defaults: defaults)
        #expect(!settings.isEnabled && settings.trigger == .rightButton && settings.excludedApps.isEmpty)
    }

    @Test func 変えると保存し_知らせる() {
        let settings = GestureSettings(defaults: defaults)
        var changes = 0
        settings.onChange = { changes += 1 }
        settings.isEnabled = true; settings.trigger = .control
        settings.exclude("org.blender"); settings.exclude("org.blender")
        #expect(changes == 3)
        let reloaded = GestureSettings(defaults: defaults)
        #expect(reloaded.isEnabled && reloaded.trigger == .control && reloaded.excludedApps == ["org.blender"])
    }

    @Test func 長押しの時間は初期値300ミリ秒で_秒数で保存する() {
        let settings = GestureSettings(defaults: defaults)
        #expect(settings.holdDelay == .milliseconds(300))
        var changes = 0
        settings.onChange = { changes += 1 }
        settings.holdDelay = .milliseconds(300)
        #expect(changes == 0)
        settings.holdDelay = .milliseconds(700)
        #expect(changes == 1)
        #expect(defaults.double(forKey: GestureSettings.holdDelayKey) == 0.7)
        #expect(GestureSettings(defaults: defaults).holdDelay == .milliseconds(700))
    }

    @Test func 保存してあった長押しの時間がおかしければ直して読む() {
        func loaded(_ value: Any) -> Duration {
            defaults.set(value, forKey: GestureSettings.holdDelayKey)
            return GestureSettings(defaults: defaults).holdDelay
        }
        #expect(loaded(30.0) == .seconds(1))
        #expect(loaded(-1.0) == .milliseconds(200))
        #expect(loaded(0.44) == .milliseconds(400))
        #expect(loaded(Double.nan) == .milliseconds(300))
        #expect(loaded("abc") == .milliseconds(300))
    }

    @Test func 変わらなければ知らせず_外したアプリは戻せる() {
        let settings = GestureSettings(defaults: defaults)
        settings.exclude("org.blender")
        var changes = 0
        settings.onChange = { changes += 1 }
        settings.isEnabled = false
        settings.trigger = .rightButton
        settings.include("com.example.none")
        #expect(changes == 0)
        settings.include("org.blender")
        #expect(changes == 1)
        #expect(GestureSettings(defaults: defaults).excludedApps.isEmpty)
    }
}
