import Foundation
import Funpon
import Observation

/// マウスの動きの設定（使うか、開始のしかた、長押しまでの時間、除外するアプリ）。UserDefaults に置く。
@MainActor
@Observable
final class GestureSettings {
    static let enabledKey = "gestures.enabled"
    static let triggerKey = "gestures.trigger"
    static let excludedAppsKey = "gestures.excludedApps"
    static let holdDelayKey = "gestures.holdDelay"

    @ObservationIgnored private let defaults: UserDefaults

    /// どれかが変わるたびに、保存したあとで呼ばれる。
    @ObservationIgnored var onChange: (() -> Void)?

    var isEnabled: Bool {
        didSet {
            guard isEnabled != oldValue else { return }
            defaults.set(isEnabled, forKey: Self.enabledKey)
            onChange?()
        }
    }

    var trigger: GestureTrigger {
        didSet {
            guard trigger != oldValue else { return }
            defaults.set(trigger.rawValue, forKey: Self.triggerKey)
            onChange?()
        }
    }

    /// 右ボタンを動かさずに押し続けて、右クリックメニューが出るまでの時間。秒数で保存する。
    var holdDelay: Duration {
        didSet {
            guard holdDelay != oldValue else { return }
            defaults.set(holdDelay / .seconds(1), forKey: Self.holdDelayKey)
            onChange?()
        }
    }

    /// マウスの動きを使わないアプリの bundle identifier。足した順。
    private(set) var excludedApps: [String] {
        didSet {
            guard excludedApps != oldValue else { return }
            defaults.set(excludedApps, forKey: Self.excludedAppsKey)
            onChange?()
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        isEnabled = defaults.bool(forKey: Self.enabledKey)
        trigger = defaults.string(forKey: Self.triggerKey).flatMap(GestureTrigger.init(rawValue:)) ?? .rightButton
        excludedApps = defaults.stringArray(forKey: Self.excludedAppsKey) ?? []
        holdDelay = (defaults.object(forKey: Self.holdDelayKey) as? Double)
            .map { GestureHoldDelay.clamped($0) } ?? GestureHoldDelay.default
    }

    func exclude(_ bundleIdentifier: String) {
        guard !excludedApps.contains(bundleIdentifier) else { return }
        excludedApps.append(bundleIdentifier)
    }

    func include(_ bundleIdentifier: String) {
        excludedApps.removeAll { $0 == bundleIdentifier }
    }
}
