// Tatami/App/ResultHUD.swift
import AppKit
import SwiftUI

/// レイアウトセットや区画の適用結果を、マウスのある画面の下寄りに短く出す HUD。見た目と出る場所は fuda の HUD と同じ。
///
/// 前面のアプリを奪わないよう、非アクティブ化パネルで出す。`.canJoinAllSpaces` なので、表示中にデスクトップを
/// 切り替えてもどの空間（フルスクリーン空間を含む）でも見えたままになる。`.transient` は Mission Control / Exposé に
/// 関するもので、そこでは HUD を窓として扱わない。
@MainActor
final class ResultHUD {
    /// 1 行に収める幅の上限。これを超える文は折り返す。
    private static let maxTextWidth: CGFloat = 520
    /// 消えるときのフェードの長さ（fuda と同じ）。
    private static let fadeDuration: TimeInterval = 0.3

    private let panel: NSPanel
    /// 中身の SwiftUI。折り返し後の大きさを測るために、ビューではなくコントローラで持つ。
    private let hosting: NSHostingController<HUDContent>
    /// 表示中の消去タイマー。次の表示の前に必ず cancel する。
    private var hideTask: Task<Void, Never>?

    init() {
        panel = NSPanel(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true
        )
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false

        hosting = NSHostingController(rootView: HUDContent(symbolName: "", text: "", onTap: {}))
        hosting.sizingOptions = []
        panel.contentView = hosting.view
    }

    /// アイコンと text を出し、duration 後にフェードして消す。duration が nil なら文字数で決める。
    /// 前の表示が残っていればその消去タイマーを cancel してから出す。クリックで即閉じる。
    func show(_ text: String, symbolName: String, duration: Duration? = nil) {
        present(text, symbolName: symbolName, ignoresMouse: false)
        let duration = duration ?? Self.duration(for: text)
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: duration)
            guard !Task.isCancelled else { return }
            self?.fadeOut()
        }
    }

    /// 消えないまま出す（「適用中…」用）。次の show で置き換わる。
    /// 適用中は合成マウス操作の掴む点に HUD が重なっても困らないよう、マウスを素通しする。
    func showPersistent(_ text: String, symbolName: String) {
        present(text, symbolName: symbolName, ignoresMouse: true)
    }

    /// 可視領域 visible の中で、横は中央、下端は可視領域の高さの 2 割の位置（fuda の HUD と同じ）。
    static func origin(for size: CGSize, in visible: CGRect) -> CGPoint {
        CGPoint(x: visible.midX - size.width / 2, y: visible.minY + visible.height * 0.2)
    }

    /// 40 字まで 2 秒、以後 20 字ごとに 0.5 秒足し、上限 4 秒。
    static func duration(for text: String) -> Duration {
        let extraSteps = max(0, (text.count - 40 + 19) / 20)
        return .milliseconds(min(2000 + 500 * extraSteps, 4000))
    }

    private func present(_ text: String, symbolName: String, ignoresMouse: Bool) {
        hideTask?.cancel()
        hideTask = nil

        hosting.rootView = HUDContent(symbolName: symbolName, text: text) { [weak self] in self?.hide() }
        panel.ignoresMouseEvents = ignoresMouse

        let size = hosting.sizeThatFits(
            in: CGSize(width: Self.maxTextWidth + HUDContent.horizontalPadding * 2, height: .greatestFiniteMagnitude)
        )
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        let visible = screen?.visibleFrame ?? .zero
        panel.setFrame(CGRect(origin: Self.origin(for: size, in: visible), size: size), display: true)
        // フェードの途中で次を出したときも、すぐ見えるようにする。
        panel.alphaValue = 1
        panel.orderFrontRegardless()
    }

    private func hide() {
        hideTask?.cancel()
        hideTask = nil
        panel.orderOut(nil)
    }

    /// 0.3 秒かけて透明にしてから隠す。途中で次の表示が来たら（不透明に戻っていたら）隠さない。
    private func fadeOut() {
        hideTask = nil
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.fadeDuration
            panel.animator().alphaValue = 0
        } completionHandler: { [weak self] in
            Task { @MainActor in
                guard let self, self.panel.alphaValue == 0 else { return }
                self.panel.orderOut(nil)
            }
        }
    }
}

/// HUD の中身。角丸の素材の上にアイコンと文言を置き、タップで閉じる。fuda の `HUDView` と同じ寸法。
private struct HUDContent: View {
    static let horizontalPadding: CGFloat = 22

    let symbolName: String
    let text: String
    let onTap: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbolName)
                .font(.system(size: 22))
            Text(text)
                .font(.system(size: 15, weight: .medium))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, Self.horizontalPadding)
        .padding(.vertical, 16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        .contentShape(RoundedRectangle(cornerRadius: 14))
        .onTapGesture(perform: onTap)
    }
}
