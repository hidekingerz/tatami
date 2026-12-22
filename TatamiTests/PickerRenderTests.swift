import AppKit
import Foundation
import Funpon
import SwiftUI
import Testing
@testable import Tatami

/// ピッカーと権限タブを、架空のデータで画像に描き出す。割り付けと色を目で確かめるのに使う。
/// `TEST_RUNNER_TATAMI_RENDER_DIR=/path/to/dir` を付けて実行したときだけ動く。
/// `picker-sets.png`、`picker-sets-expanded.png`、`picker-regions.png`、`picker-search.png`、`settings-permissions.png` を書き出す。
@MainActor
struct PickerRenderTests {
    nonisolated static var dir: String? { ProcessInfo.processInfo.environment["TATAMI_RENDER_DIR"] }

    @Test(.enabled(if: PickerRenderTests.dir != nil))
    func ピッカーを描き出す() async throws {
        let dir = try #require(Self.dir)
        let suite = "tatami.tests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = LayoutSetStore(defaults: defaults)
        store.add(LayoutSet(name: "作業", rows: [
            LayoutRow(bundleIdentifier: "com.apple.Safari", appName: "Safari", action: .leftHalf),
            LayoutRow(bundleIdentifier: "com.apple.Terminal", appName: "ターミナル", action: .rightHalf, desktop: 2),
        ]))
        store.add(LayoutSet(name: "連絡", rows: [
            LayoutRow(bundleIdentifier: "com.tinyspeck.slackmacgap", appName: "Slack", action: .maximize),
        ]))
        let favorites = FavoriteRegions(defaults: defaults)
        favorites.toggle(.leftHalf)
        favorites.toggle(.rightHalf)
        let state = PickerState(defaults: defaults)
        state.regionTargetAppName = "Safari"

        let view = PickerView(
            store: store, favorites: favorites, settings: CommandSettings(defaults: defaults), state: state,
            onApply: { _ in }, onApplyRegion: { _ in }, onEdit: { _ in }, onEditRegion: { _ in }
        )
        let size = PickerPanel.currentSize()
        let host = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        host.frame = CGRect(origin: .zero, size: size)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host

        state.tab = .sets
        try await write(host, to: dir, name: "picker-sets")
        state.expandedID = store.sets.first?.id
        try await write(host, to: dir, name: "picker-sets-expanded")
        state.tab = .regions
        try await write(host, to: dir, name: "picker-regions")
        state.query = "作"
        try await write(host, to: dir, name: "picker-search")
    }

    @Test(.enabled(if: PickerRenderTests.dir != nil))
    func 権限タブを描き出す() async throws {
        let dir = try #require(Self.dir)
        let host = NSHostingView(
            rootView: PermissionsPane(model: AppModel()).background(Color(nsColor: .windowBackgroundColor))
        )
        host.frame = CGRect(origin: .zero, size: host.fittingSize)
        let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        try await Task.sleep(for: .milliseconds(300))
        host.frame = CGRect(origin: .zero, size: host.fittingSize)
        try await write(host, to: dir, name: "settings-permissions")
    }

    private func write(_ host: NSView, to dir: String, name: String) async throws {
        try await Task.sleep(for: .milliseconds(300))
        host.layoutSubtreeIfNeeded()
        let rep = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: rep)
        let data = try #require(rep.representation(using: .png, properties: [:]))
        try data.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }
}
