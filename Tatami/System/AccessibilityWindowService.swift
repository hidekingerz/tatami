// Tatami/System/AccessibilityWindowService.swift
import AppKit
import ApplicationServices

/// AXUIElement を使った WindowService の実装。
struct AccessibilityWindowService: WindowService {
    /// AX 呼び出し 1 回あたりの待ち時間の上限（秒）。既定は約 6 秒。
    private static let messagingTimeout: Float = 1
    /// 点の下の窓として数えるレイヤー。通常の窓と、浮いたパネル（持ち主は問わない。カーソルの下に見えているものが相手）。
    /// Dock、メニューバー、HUD（ステータスバーの高さ。マウスを素通しする）などは数えない。
    nonisolated static let pickableLayers: Set<Int> = [
        Int(CGWindowLevelForKey(.normalWindow)), Int(CGWindowLevelForKey(.floatingWindow)),
    ]

    func focusedWindow() throws -> WindowHandle {
        guard let app = NSWorkspace.shared.frontmostApplication else {
            throw WindowServiceError.noFrontmostApplication
        }
        let appElement = AXUIElementCreateApplication(app.processIdentifier)
        // AX 呼び出しは同期 IPC で、メインスレッドから呼んでいる。最前面アプリが応答しないと
        // その間ショートカットもメニューも止まるので、待ち時間を短く切る。
        // タイムアウトは要素ごとの設定で子要素に引き継がれないため、ウィンドウ要素にも別途設定する。
        AXUIElementSetMessagingTimeout(appElement, Self.messagingTimeout)
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(appElement, kAXFocusedWindowAttribute as CFString, &value)
        guard result == .success else {
            throw WindowServiceError.noFocusedWindow
        }
        guard let value, CFGetTypeID(value) == AXUIElementGetTypeID() else {
            throw WindowServiceError.invalidValue
        }
        let windowElement = value as! AXUIElement
        AXUIElementSetMessagingTimeout(windowElement, Self.messagingTimeout)
        return WindowHandle(element: windowElement)
    }

    /// 先に窓の一覧から持ち主を決めて、そのアプリにだけ要素を聞く。システム全体の要素は使わない
    /// （そこに付けたタイムアウトは、プロセス全体の AX の既定値になってしまう）。
    func window(at point: CGPoint) throws -> WindowHandle {
        guard let pid = ownerProcessIdentifier(at: point) else {
            throw WindowServiceError.noWindowAtPoint
        }
        let appElement = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(appElement, Self.messagingTimeout)
        var found: AXUIElement?
        let result = AXUIElementCopyElementAtPosition(appElement, Float(point.x), Float(point.y), &found)
        guard result == .success, let element = found else {
            throw WindowServiceError.noWindowAtPoint
        }
        // 要素のタイムアウトは引き継がれないので、属性を読む前にも付ける。
        AXUIElementSetMessagingTimeout(element, Self.messagingTimeout)
        // 点の下にあるのはたいてい窓の中の部品なので、その部品が属する窓を引く。
        let windowElement: AXUIElement
        if copyValue(kAXRoleAttribute, of: element) as? String == kAXWindowRole {
            windowElement = element
        } else {
            guard let value = copyValue(kAXWindowAttribute, of: element),
                  CFGetTypeID(value) == AXUIElementGetTypeID()
            else {
                throw WindowServiceError.noWindowAtPoint
            }
            windowElement = value as! AXUIElement
        }
        AXUIElementSetMessagingTimeout(windowElement, Self.messagingTimeout)
        return WindowHandle(element: windowElement)
    }

    func ownerProcessIdentifier(at point: CGPoint) -> pid_t? {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        guard let windows = windows as? [[String: Any]] else { return nil }
        return Self.ownerPID(in: windows, at: point, layers: Self.pickableLayers)
    }

    /// CGWindowList の一覧（手前から順）で、point を含み、レイヤーが layers にあり、見えていて
    /// 持ち主を読める最初の窓の持ち主。完全に透明な窓は数えない（AccessibilityWindowEnumerator と同じ）。
    /// 枠は point と同じ左上原点の全体座標。
    nonisolated static func ownerPID(
        in windows: [[String: Any]], at point: CGPoint, layers: Set<Int>
    ) -> pid_t? {
        for window in windows {
            guard let layer = window[kCGWindowLayer as String] as? Int, layers.contains(layer),
                  let alpha = (window[kCGWindowAlpha as String] as? NSNumber)?.doubleValue, alpha > 0,
                  let dictionary = window[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: dictionary),
                  bounds.contains(point),
                  let pid = window[kCGWindowOwnerPID as String] as? pid_t
            else { continue }
            return pid
        }
        return nil
    }

    func frame(of window: WindowHandle) throws -> CGRect {
        var origin = CGPoint.zero
        var size = CGSize.zero
        try read(kAXPositionAttribute, as: .cgPoint, into: &origin, from: window)
        try read(kAXSizeAttribute, as: .cgSize, into: &size, from: window)
        return CGRect(origin: origin, size: size)
    }

    /// size → position → size の順で適用する。
    /// 先に size を縮めておくことで、画面端での position のクランプを避ける。
    func setFrame(_ frame: CGRect, of window: WindowHandle) throws {
        var size = frame.size
        var origin = frame.origin
        try write(kAXSizeAttribute, as: .cgSize, value: &size, to: window)
        try write(kAXPositionAttribute, as: .cgPoint, value: &origin, to: window)
        try write(kAXSizeAttribute, as: .cgSize, value: &size, to: window)
    }

    func unminimize(_ window: WindowHandle) throws {
        try setAttribute(kAXMinimizedAttribute, to: kCFBooleanFalse, of: window)
    }

    func raise(_ window: WindowHandle) throws {
        try setAttribute(kAXMainAttribute, to: kCFBooleanTrue, of: window)
        let result = AXUIElementPerformAction(window.element, kAXRaiseAction as CFString)
        guard result == .success else {
            throw WindowServiceError.axError(result)
        }
    }

    func unhide(_ window: WindowHandle) throws {
        NSRunningApplication(processIdentifier: try pid(of: window))?.unhide()
    }

    /// activate の成否は最終的には見ない。通ったかどうかは SpaceMover の「見えているか」の確認で分かる。
    func activate(_ window: WindowHandle) throws {
        let pid = try pid(of: window)
        guard let app = NSRunningApplication(processIdentifier: pid) else { return }
        app.unhide()
        if !app.activate() {
            // 協調アクティベーションで拒否されたときの保険（Rectangle / yabai と同じ）。結果は見ない。
            AXUIElementSetAttributeValue(
                AXUIElementCreateApplication(pid), kAXFrontmostAttribute as CFString, kCFBooleanTrue
            )
        }
    }

    private func pid(of window: WindowHandle) throws -> pid_t {
        var pid: pid_t = 0
        let result = AXUIElementGetPid(window.element, &pid)
        guard result == .success else {
            throw WindowServiceError.axError(result)
        }
        return pid
    }

    private func copyValue(_ attribute: String, of element: AXUIElement) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return nil }
        return value
    }

    private func setAttribute(_ attribute: String, to value: CFTypeRef, of window: WindowHandle) throws {
        let result = AXUIElementSetAttributeValue(window.element, attribute as CFString, value)
        guard result == .success else {
            throw WindowServiceError.axError(result)
        }
    }

    private func read<T>(
        _ attribute: String, as type: AXValueType, into out: inout T, from window: WindowHandle
    ) throws {
        var value: CFTypeRef?
        let result = AXUIElementCopyAttributeValue(window.element, attribute as CFString, &value)
        guard result == .success else {
            throw WindowServiceError.axError(result)
        }
        guard let value, CFGetTypeID(value) == AXValueGetTypeID(),
              withUnsafeMutablePointer(to: &out, { AXValueGetValue(value as! AXValue, type, $0) })
        else {
            throw WindowServiceError.invalidValue
        }
    }

    private func write<T>(
        _ attribute: String, as type: AXValueType, value: inout T, to window: WindowHandle
    ) throws {
        guard let axValue = withUnsafePointer(to: &value, { AXValueCreate(type, $0) }) else {
            throw WindowServiceError.invalidValue
        }
        let result = AXUIElementSetAttributeValue(window.element, attribute as CFString, axValue)
        guard result == .success else {
            throw WindowServiceError.axError(result)
        }
    }
}
