import CoreGraphics
import Foundation
import os

/// スナップが成立しなかった理由。UI 側は beep とログに使う。
enum SnapFailure: Sendable, Equatable {
    case notTrusted
    case noScreen
    case window(WindowServiceError)
    case noTargetWindow
    /// 対象が tatami 自身の窓。
    case ownWindow
    case unknown(any Error)

    /// `unknown` は比べようがないので常に false。
    static func == (lhs: SnapFailure, rhs: SnapFailure) -> Bool {
        switch (lhs, rhs) {
        case (.notTrusted, .notTrusted), (.noScreen, .noScreen), (.noTargetWindow, .noTargetWindow),
             (.ownWindow, .ownWindow):
            true
        case let (.window(a), .window(b)):
            a == b
        default:
            false
        }
    }
}

/// ショートカットやジェスチャー 1 回分のスナップを実行する司令塔。
///
/// 権限確認 → ウィンドウ取得 → 画面特定 → 区画決定 → 枠計算 → 適用 → 記憶更新 の順に進む。
/// 座標は WindowService との境界で AX 座標、レイアウト計算は NS 座標。
@MainActor
final class SnapEngine {
    private let windowService: any WindowService
    private let screens: any ScreenProviding
    private let permission: any PermissionChecking
    private let placer: WindowPlacer
    private let onFailure: @MainActor (SnapFailure) -> Void
    private let ownProcessIdentifier: pid_t
    private let logger = Logger(subsystem: "dev.hidekingerz.tatami", category: "SnapEngine")

    /// 直前のスナップの記憶。ループ判定に使う。
    private(set) var memory: CycleMemory?

    /// ピッカーを開く前の最前面ウィンドウ。区画適用の対象になる。
    private(set) var rememberedWindow: WindowHandle?

    init(
        windowService: any WindowService,
        screens: any ScreenProviding,
        permission: any PermissionChecking,
        onFailure: @escaping @MainActor (SnapFailure) -> Void,
        ownProcessIdentifier: pid_t = ProcessInfo.processInfo.processIdentifier
    ) {
        self.windowService = windowService
        self.screens = screens
        self.permission = permission
        self.placer = WindowPlacer(windowService: windowService, screens: screens)
        self.onFailure = onFailure
        self.ownProcessIdentifier = ownProcessIdentifier
    }

    func perform(_ command: SnapCommand) {
        guard permission.isTrusted else {
            permission.requestAccess()
            fail(.notTrusted)
            return
        }

        do {
            apply(command, to: try windowService.focusedWindow())
        } catch {
            fail(failure(for: error))
        }
    }

    /// point（AX 座標）の下の窓に command を当てる。成功は nil。失敗は onFailure にも渡す。
    /// 窓を前面に出したり、アプリをアクティブにしたりはしない。
    @discardableResult
    func perform(_ command: SnapCommand, atPoint point: CGPoint) -> SnapFailure? {
        guard permission.isTrusted else {
            permission.requestAccess()
            return fail(.notTrusted)
        }

        do {
            let window = try windowService.window(at: point)
            // 持ち主が読めない窓は、自分の窓ではないとみなして続ける。
            if (try? windowService.processIdentifier(of: window)) == ownProcessIdentifier {
                return fail(.ownWindow)
            }
            return apply(command, to: window)
        } catch {
            return fail(failure(for: error))
        }
    }

    /// 窓に command を当てて記憶を更新する。巡回の次の段は記憶から決める。
    @discardableResult
    private func apply(_ command: SnapCommand, to window: WindowHandle) -> SnapFailure? {
        do {
            let currentAX = try windowService.frame(of: window)
            let action = CycleResolver.resolve(
                command: command, memory: memory, window: window, currentFrame: currentAX
            )
            let appliedAX = try placer.place(window, action: action)

            memory = CycleMemory(window: window, action: action, appliedFrame: appliedAX)
            logger.debug(
                "\(String(describing: command), privacy: .public) -> \(String(describing: action), privacy: .public) applied=\(String(describing: appliedAX), privacy: .public)"
            )
            return nil
        } catch {
            return fail(failure(for: error))
        }
    }

    private func failure(for error: any Error) -> SnapFailure {
        switch error {
        case PlacementError.noScreen: .noScreen
        case WindowServiceError.noWindowAtPoint: .noTargetWindow
        case let error as WindowServiceError: .window(error)
        default: .unknown(error)
        }
    }

    /// 直前のスナップの記憶を捨てる。レイアウトセット適用後など、ループ判定を初期化したいときに使う。
    func clearMemory() {
        memory = nil
    }

    /// 現在のフォーカスウィンドウを対象として記憶する。取れなければ nil。
    func rememberFocusedWindow() {
        do {
            rememberedWindow = try windowService.focusedWindow()
        } catch {
            rememberedWindow = nil
            logger.error("remember failed: \(String(describing: error), privacy: .public)")
        }
    }

    func forgetRememberedWindow() {
        rememberedWindow = nil
    }

    /// 記憶したウィンドウに区画を適用する。成功は nil。結果にかかわらず記憶は消える。
    @discardableResult
    func applyToRememberedWindow(_ action: SnapAction) -> SnapFailure? {
        guard permission.isTrusted else {
            permission.requestAccess()
            fail(.notTrusted)
            rememberedWindow = nil
            return .notTrusted
        }
        guard let window = rememberedWindow else {
            fail(.noTargetWindow)
            return .noTargetWindow
        }
        defer { rememberedWindow = nil }

        do {
            let applied = try placer.place(window, action: action)
            memory = CycleMemory(window: window, action: action, appliedFrame: applied)
            return nil
        } catch PlacementError.noScreen {
            fail(.noScreen)
            return .noScreen
        } catch let error as WindowServiceError {
            fail(.window(error))
            return .window(error)
        } catch {
            fail(.unknown(error))
            return .unknown(error)
        }
    }

    /// 失敗を記録して知らせる。呼び出し元がそのまま返せるように failure を返す。
    @discardableResult
    private func fail(_ failure: SnapFailure) -> SnapFailure {
        logger.error("snap failed: \(String(describing: failure), privacy: .public)")
        onFailure(failure)
        return failure
    }
}

extension SnapFailure {
    /// ピッカーから区画を適用して失敗したときに HUD に出す文言。
    var hudMessage: String {
        switch self {
        case .notTrusted: "アクセシビリティの許可がないので、ウィンドウを動かせません"
        case .noTargetWindow: "対象のウィンドウがありません"
        case .ownWindow:
            "カーソルの下が tatami のウインドウなので、動かすウィンドウがありません\n動かしたいウィンドウの上で、もう一度ジェスチャーをしてください"
        // 理由がわからない失敗に「もう一度試してください」と書かない。試しても直るとは限らない（funpon の「失敗の文言」）
        default: "ウィンドウを動かせませんでした"
        }
    }
}
