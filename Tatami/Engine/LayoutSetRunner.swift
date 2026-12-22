import Foundation

/// 配置または移動に失敗した行と、その行で最初に起きたエラー。
struct FailedRow: Sendable {
    let row: LayoutRow
    let error: any Error
}

/// レイアウトセット 1 回分の適用結果。
struct LayoutRunResult: Sendable {
    let set: LayoutSet
    /// 成功した行。配置した行に加え、デスクトップ移動だけの行（配置なし）が誤りなく終わったものも入れる。
    /// 自動並べ替えがオンで移動を飛ばしたデスクトップ移動だけの行は、何もしていないので入れない。
    let placed: [LayoutRow]
    let skipped: [SkippedRow]
    let failed: [FailedRow]
    /// 自動並べ替えがオンでデスクトップ移動を飛ばした。
    let skippedDesktopMoves: Bool
    /// esc で中止したため運ばなかった行。
    var cancelled: [LayoutRow] = []

    /// 結果に出てくる行の数（同じ行は 1 回だけ数える）。
    private var rowCount: Int {
        var seen = Set<UUID>()
        return (placed + skipped.map(\.row) + failed.map(\.row)).filter { seen.insert($0.id).inserted }.count
    }

    /// HUD のアイコン（SF Symbol）。全件配置はチェック、一部だけは注意、1 件も配置できなければバツ。
    /// デスクトップの移動を飛ばしたときは、全件配置でも注意にする（文言の「飛ばしました」と揃える）。
    var symbolName: String {
        if !cancelled.isEmpty { return placed.isEmpty ? "xmark.circle" : "exclamationmark.triangle" }
        if rowCount > 0 && placed.count == rowCount { return skippedDesktopMoves ? "exclamationmark.triangle" : "checkmark.circle" }
        return placed.isEmpty ? "xmark.circle" : "exclamationmark.triangle"
    }

    /// HUD に出す理由の数の上限。HUD は長くても 10 秒で消えるので、読み切れる量にする（funpon の「文言」）。
    static let maxReasons = 2

    /// HUD の文言（§2.5）。1 行目に結果、理由は 1 件ずつ改行する（funpon の「文言」）。
    /// 理由が `maxReasons` を超えるときは、超えたぶんを「ほか N 件」と書く。
    var summary: String {
        let rowCount = rowCount
        let name = HUDText.quoted(set.name)
        let result: String
        if !cancelled.isEmpty {
            result = "\(name)の適用を中止しました（\(placed.count) 件を配置済み）"
        } else {
            guard rowCount > 0 else { return "\(name)に配置する行がありません" }
            let count = placed.count == rowCount ? "\(rowCount) 件" : "\(rowCount) 件中 \(placed.count) 件"
            result = "\(name)の \(count)を配置しました"
        }
        // 理由は行の順に並べる。1 行は skipped か failed のどちらか一方にしか入らない。
        var reasons: [String] = []
        for row in set.rows {
            if let failure = failed.first(where: { $0.row.id == row.id }) {
                reasons.append(Self.message(for: failure.error, row: row))
            } else if let skip = skipped.first(where: { $0.row.id == row.id }) {
                reasons.append(Self.message(for: skip.reason, appName: row.appName))
            }
        }
        if skippedDesktopMoves {
            reasons.append("デスクトップの移動を飛ばしました（自動並べ替えがオンのため。設定の「権限」で切り替えられます）")
        }
        return HUDText.lines(result: result, reasons: reasons, maxReasons: Self.maxReasons)
    }

    private static func message(for reason: SkipReason, appName: String) -> String {
        let app = HUDText.subject(appName)
        return switch reason {
        case .appNotRunning: "\(app)は起動していません"
        case .noMatchingWindow: "\(app)に合うウィンドウがありません"
        case .fullScreen: "\(app)はフルスクリーンです"
        }
    }

    private static func message(for error: any Error, row: LayoutRow) -> String {
        let app = HUDText.subject(row.appName)
        return switch error as? SpaceMoveError {
        case .shortcutDisabled(let desktop)?: "デスクトップ \(desktop) へ切り替えるショートカットがオフです"
        case .modifiersHeld?: "修飾キーが押されたままだったので \(app)を移動できませんでした"
        case .windowNotOnScreen?: "\(app)を前面に出せませんでした"
        case .noGrabPoint?: "\(app)を掴めませんでした（ウィンドウが隠れていないか確認）"
        case .interrupted?: "マウスが動いたので \(app)の移動を中止しました"
        case .spaceDidNotChange(let desktop)?: "デスクトップ \(desktop) へ切り替わりませんでした"
        case .windowLeftBehind?: row.desktop.map { "\(app)をデスクトップ \($0) へ移せませんでした" } ?? "\(app)を移せませんでした"
        case .eventPostFailed?, .frameUnreadable?, nil: "\(app)の配置に失敗しました"
        }
    }
}

/// HUD の文言の書き方（funpon の「文言」）。
enum HUDText {
    /// 利用者が付けた名前（セットなど）は「」で囲む。
    static func quoted(_ name: String) -> String {
        "「\(name)」"
    }

    /// アプリの名前は囲まない。英字で終わる名前は、続く日本語とのあいだに半角の空白を入れる。
    static func subject(_ appName: String) -> String {
        guard let last = appName.unicodeScalars.last, last.isASCII else { return appName }
        return appName + " "
    }

    /// 1 行目に結果、理由は 1 件ずつ改行する。理由が maxReasons を超えるぶんは「ほか N 件」と書く。
    static func lines(result: String, reasons: [String], maxReasons: Int) -> String {
        var lines = [result] + reasons.prefix(maxReasons)
        if reasons.count > maxReasons {
            lines.append("ほか \(reasons.count - maxReasons) 件")
        }
        return lines.joined(separator: "\n")
    }
}

/// 適用中の進み具合。HUD の「適用中…」の文言に使う。
struct LayoutRunProgress: Equatable {
    let set: LayoutSet
    /// 運び終えた行の数。
    let done: Int
    /// 運ぶ行の数（起動していないアプリなどで飛ばす行は含めない）。
    let total: Int
    /// デスクトップの移動がある。合成したマウス操作の途中でマウスが動くと、その行の移動が中止される。
    let movesDesktops: Bool

    /// 1 行目に進み具合、案内は 1 件ずつ改行する（funpon の「文言」）。
    var message: String {
        var text = "\(HUDText.quoted(set.name))を適用中…"
        if total > 1 {
            text += "（\(min(done + 1, total)) / \(total)）"
        }
        if movesDesktops {
            text += "\nマウスを動かさずに待ってください"
        }
        // 行と行の間でしか止めないので、次の行がないなら案内しない。
        if total > 1 {
            text += "\nesc で中止"
        }
        return text
    }
}

/// レイアウトセットを行の順に適用する（設計書 §2.4）。
///
/// 実行中だけ「tatami が信じている現在のデスクトップ番号」を持ち、activate などで自分以外の切替が起きたら
/// 分からなくなったものとして nil に戻す。すでに目的のデスクトップにある窓を掴んで無駄に待つのを避けるため。
@MainActor
final class LayoutSetRunner {
    /// 窓が見えるのを待つ間の問い合わせ間隔。
    private static let pollInterval: Duration = .milliseconds(20)

    private(set) var isRunning = false
    /// esc で中止を頼まれた。次の行へ進む前に見る。
    private var cancelRequested = false

    private let enumerator: any WindowEnumerating
    private let windowService: any WindowService
    private let placer: WindowPlacer
    private let spaceMover: any SpaceMoving
    private let dockPreferences: any DockPreferencesReading
    private let permission: any PermissionChecking
    private let onScreenTimeout: Duration
    private let settleInterval: Duration
    private let onStarted: @MainActor (LayoutSet) -> Void
    private let onProgress: @MainActor (LayoutRunProgress) -> Void
    private let onFinished: @MainActor (LayoutRunResult) -> Void

    /// - Parameters:
    ///   - onScreenTimeout: raise 後に窓が見えるまで待つ上限。
    ///   - settleInterval: 窓が見えてから切替の通知を数える前に待つ時間。activate が起こした切替の通知は遅れて届くことがある。
    init(
        enumerator: any WindowEnumerating, windowService: any WindowService, placer: WindowPlacer,
        spaceMover: any SpaceMoving, dockPreferences: any DockPreferencesReading,
        permission: any PermissionChecking,
        onScreenTimeout: Duration = .seconds(1),
        settleInterval: Duration = .milliseconds(300),
        onStarted: @escaping @MainActor (LayoutSet) -> Void,
        onProgress: @escaping @MainActor (LayoutRunProgress) -> Void = { _ in },
        onFinished: @escaping @MainActor (LayoutRunResult) -> Void
    ) {
        self.enumerator = enumerator
        self.windowService = windowService
        self.placer = placer
        self.spaceMover = spaceMover
        self.dockPreferences = dockPreferences
        self.permission = permission
        self.onScreenTimeout = onScreenTimeout
        self.settleInterval = settleInterval
        self.onStarted = onStarted
        self.onProgress = onProgress
        self.onFinished = onFinished
    }

    /// 適用中なら、いま運んでいる行を終えたところで止める。合成したマウス操作の途中では止めない
    /// （掴んだ窓やデスクトップ切替のキーを中途半端に残さないため）。適用中でなければ何もしない。
    func cancel() {
        if isRunning { cancelRequested = true }
    }

    /// 実行中・権限なしなら何もせず false。権限なしのときは requestAccess を呼ぶ。
    @discardableResult
    func apply(_ set: LayoutSet) async -> Bool {
        guard !isRunning else { return false }
        guard permission.isTrusted else {
            permission.requestAccess()
            return false
        }
        isRunning = true
        cancelRequested = false
        defer {
            isRunning = false
            cancelRequested = false
        }
        onStarted(set)

        let skipMoves = dockPreferences.rearrangesSpacesAutomatically
        var currentDesktop: Int?
        var unreachable: Set<Int> = []
        // この実行で switchTo が切替を確かめた番号。
        var confirmedDesktops: Set<Int> = []
        var lastDesktopWindow: WindowHandle?
        var firstPlacedWindow: WindowHandle?

        // nil（起動していない）は入れず、[]（窓がない）はそのまま入れる。
        var windowsByBundle: [String: [WindowInfo]] = [:]
        for id in Set(set.rows.map(\.bundleIdentifier)) {
            if let windows = enumerator.windows(ofBundleIdentifier: id) {
                windowsByBundle[id] = windows
            }
        }
        let plan = LayoutSetPlanner.plan(set, windowsByBundle: windowsByBundle)

        var placed: [LayoutRow] = []
        var failed: [FailedRow] = []
        var cancelled: [LayoutRow] = []

        let movesDesktops = !skipMoves && plan.steps.contains { $0.row.desktop != nil }
        func report(_ done: Int) {
            onProgress(LayoutRunProgress(set: set, done: done, total: plan.steps.count, movesDesktops: movesDesktops))
        }
        report(0)

        for (index, step) in plan.steps.enumerated() {
            if cancelRequested {
                cancelled = plan.steps[index...].map(\.row)
                break
            }
            defer { report(index + 1) }
            let row = step.row
            let window = step.window.handle
            // 行につき最初の 1 つだけ記録する。
            var rowError: (any Error)?
            func record(_ error: any Error) {
                if rowError == nil { rowError = error }
            }

            do {
                if step.window.isMinimized {
                    try windowService.unminimize(window)
                }
                if let desktop = row.desktop, !skipMoves {
                    try await bring(
                        window, to: desktop, currentDesktop: &currentDesktop, unreachable: &unreachable,
                        confirmedDesktops: &confirmedDesktops, lastDesktopWindow: &lastDesktopWindow
                    )
                } else {
                    // 隠されたアプリの窓は raise しても見えないので先に unhide する（activate する行は activate が行う）。
                    try windowService.unhide(window)
                    try windowService.raise(window)
                }
            } catch {
                record(error)
            }

            // 移動に失敗しても配置は行う（少なくとも並ぶことを優先する）。
            if let action = row.action {
                do {
                    try placer.place(window, action: action)
                    placed.append(row)
                    if firstPlacedWindow == nil { firstPlacedWindow = window }
                } catch {
                    record(error)
                }
            } else if row.desktop != nil, !skipMoves, rowError == nil {
                // デスクトップ移動だけの行は、誤りなく運べたら成功として数える。
                placed.append(row)
            }
            if let rowError {
                failed.append(FailedRow(row: row, error: rowError))
            }
        }

        // キーボードフォーカスを見えている窓へ移す。raise だけでは元のアプリにフォーカスが残る。
        if let focus = lastDesktopWindow ?? firstPlacedWindow {
            try? windowService.activate(focus)
        }

        let movedAnyDesktop = plan.steps.contains { $0.row.desktop != nil }
        onFinished(LayoutRunResult(
            set: set, placed: placed, skipped: plan.skipped, failed: failed,
            skippedDesktopMoves: skipMoves && movedAnyDesktop, cancelled: cancelled
        ))
        return true
    }

    /// 窓をデスクトップ desktop へ連れていく（設計書 §2.4 手順 5）。失敗は投げる。
    private func bring(
        _ window: WindowHandle, to desktop: Int, currentDesktop: inout Int?, unreachable: inout Set<Int>,
        confirmedDesktops: inout Set<Int>, lastDesktopWindow: inout WindowHandle?
    ) async throws {
        // この実行で切り替わらなかった番号へは、掴んで待つことを繰り返さない。
        if unreachable.contains(desktop) {
            throw SpaceMoveError.spaceDidNotChange(desktop: desktop)
        }
        if currentDesktop != desktop {
            // false は「すでにそこ」か「存在しない」で区別できないので、仮にそこにいるとみなす。
            if try await spaceMover.switchTo(desktop: desktop) {
                confirmedDesktops.insert(desktop)
            }
            currentDesktop = desktop
        }

        let before = spaceMover.spaceChangeCount
        try windowService.activate(window)
        try windowService.raise(window)
        lastDesktopWindow = window

        guard await waitUntilOnScreen(window) else {
            throw SpaceMoveError.windowNotOnScreen
        }
        if settleInterval > .zero {
            try? await Task.sleep(for: settleInterval)
        }
        // activate が別デスクトップへの切替を起こしたら、いまの番号は分からない。
        if spaceMover.spaceChangeCount > before {
            currentDesktop = nil
        }
        guard currentDesktop != desktop else { return }   // 窓はもう目的のデスクトップにある

        do {
            try await spaceMover.move(window, toDesktop: desktop)
            currentDesktop = desktop
        } catch SpaceMoveError.spaceDidNotChange(let number) where confirmedDesktops.contains(number) {
            // この実行で切り替われた番号なのに切り替わらなかったのは、遅れた（または重複した）通知で
            // 「activate で切り替わった」と誤って判断し、すでにそこにいたため。窓は目的のデスクトップにある。
            currentDesktop = number
        } catch SpaceMoveError.spaceDidNotChange(let number) {
            unreachable.insert(number)
            throw SpaceMoveError.spaceDidNotChange(desktop: number)
        }
    }

    /// 窓がいまのデスクトップに見えるまで、onScreenTimeout を上限に待つ。
    private func waitUntilOnScreen(_ window: WindowHandle) async -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now + onScreenTimeout
        while !enumerator.isOnScreen(window) {
            guard clock.now < deadline else { return false }
            try? await Task.sleep(for: Self.pollInterval)
        }
        return true
    }
}
