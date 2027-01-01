import ApplicationServices
import CoreGraphics
@testable import Tatami

/// テスト用の WindowService。枠はメモリ上に持ち、setFrame に制約を掛けられる。
@MainActor
final class FakeWindowService: WindowService {
    var window = WindowHandle(element: AXUIElementCreateApplication(1))
    var currentFrame = CGRect(x: 0, y: 0, width: 800, height: 600)

    /// focusedWindow() で投げるエラー。nil なら成功。
    var focusedWindowError: WindowServiceError?
    /// window(at:) で投げるエラー。nil なら成功。
    var windowAtPointError: WindowServiceError?
    /// window(at:) が返す窓。nil なら window。
    var pointWindow: WindowHandle?
    /// ownerProcessIdentifier(at:) が返す値。
    var ownerProcessIdentifier: pid_t? = 1
    /// frame(of:) で投げるエラー。nil なら成功。
    var frameError: WindowServiceError?
    /// setFrame 直後の 1 回の frame(of:) だけで投げるエラー。読み直し失敗を再現する。
    var frameErrorAfterSet: WindowServiceError?
    /// setFrame で投げるエラー。
    var setFrameError: WindowServiceError?
    /// ウィンドウの最小幅。目標がこれより小さければこの幅に丸められる。
    var minimumWidth: CGFloat = 0

    /// raise で投げるエラー。nil なら成功。
    var raiseError: WindowServiceError?
    /// raise のたびに（raiseCalls に積んだあと）呼ぶフック。
    var onRaise: ((WindowHandle) -> Void)?

    private(set) var windowAtPointCalls: [CGPoint] = []
    private(set) var setFrameCalls: [CGRect] = []
    private(set) var unminimizeCalls: [WindowHandle] = []
    private(set) var raiseCalls: [WindowHandle] = []
    private(set) var unhideCalls: [WindowHandle] = []
    private(set) var activateCalls: [WindowHandle] = []
    private var pendingReadError: WindowServiceError?

    func focusedWindow() throws -> WindowHandle {
        if let focusedWindowError { throw focusedWindowError }
        return window
    }

    func window(at point: CGPoint) throws -> WindowHandle {
        windowAtPointCalls.append(point)
        if let windowAtPointError { throw windowAtPointError }
        return pointWindow ?? window
    }

    func ownerProcessIdentifier(at point: CGPoint) -> pid_t? {
        ownerProcessIdentifier
    }

    func frame(of window: WindowHandle) throws -> CGRect {
        if let frameError { throw frameError }
        if let pendingReadError {
            self.pendingReadError = nil
            throw pendingReadError
        }
        return currentFrame
    }

    func setFrame(_ frame: CGRect, of window: WindowHandle) throws {
        if let setFrameError { throw setFrameError }
        setFrameCalls.append(frame)
        pendingReadError = frameErrorAfterSet
        var applied = frame
        if applied.width < minimumWidth {
            applied.size.width = minimumWidth
        }
        currentFrame = applied
    }

    func unminimize(_ window: WindowHandle) throws {
        unminimizeCalls.append(window)
    }

    func raise(_ window: WindowHandle) throws {
        if let raiseError { throw raiseError }
        raiseCalls.append(window)
        onRaise?(window)
    }

    func unhide(_ window: WindowHandle) throws {
        unhideCalls.append(window)
    }

    func activate(_ window: WindowHandle) throws {
        activateCalls.append(window)
    }
}
