// Tatami/System/TrustSettling.swift
import Foundation

/// 権限が変わった直後は読まずに、前の値を返すための見張り。
///
/// macOS は、権限の変更を知らせる通知（`com.apple.accessibility.api`）を、変更が反映される数ミリ秒前に配る。
/// `AXIsProcessTrusted()` も、AX の問い合わせを受けた相手のアプリ（Dock など）も、通知のあと最初に聞かれたときに
/// TCC へ問い合わせて、答えを次の通知まで持ち続ける。通知の直後に聞くと変更前の答えをつかみ、それが残る
/// （2026-12-13 の実機のログで確認。通知から 0.5 秒あとに読んだ回は、どれも正しかった）。
struct TrustSettling {
    /// 通知のあと、読むのを控える長さ。
    static let window: Duration = .milliseconds(500)

    private var settleUntil: ContinuousClock.Instant?
    private var lastKnown: Bool?

    /// 権限が変わった通知が届いた。
    mutating func permissionChanged(now: ContinuousClock.Instant) {
        settleUntil = now + Self.window
    }

    /// 今の値。通知の直後は read を呼ばずに、前に読んだ値を返す。まだ一度も読んでいなければ読む。
    mutating func value(now: ContinuousClock.Instant, read: () -> Bool) -> Bool {
        if let lastKnown, let settleUntil, now < settleUntil {
            return lastKnown
        }
        let value = read()
        lastKnown = value
        return value
    }
}
