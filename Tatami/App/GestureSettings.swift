import Foundation
import Funpon
import Observation

/// マウスの動きの設定（使うか、開始のしかた、除外するアプリ）。UserDefaults に置く。
@MainActor
@Observable
final class GestureSettings {
    static let enabledKey = "gestures.enabled"
    static let triggerKey = "gestures.trigger"
    static let excludedAppsKey = "gestures.excludedApps"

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
    }

    func exclude(_ bundleIdentifier: String) {
        guard !excludedApps.contains(bundleIdentifier) else { return }
        excludedApps.append(bundleIdentifier)
    }

    func include(_ bundleIdentifier: String) {
        excludedApps.removeAll { $0 == bundleIdentifier }
    }
}
