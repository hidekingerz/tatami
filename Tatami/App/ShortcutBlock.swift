// Tatami/App/ShortcutBlock.swift
import Foundation

/// グローバルなショートカットを押しても、何もできなかった理由。
///
/// 押しても何も起きないと、キーが効いていないのか、今はできないのかがわからない。
/// ビープだけで済ませず、理由を HUD で出す（funpon の「失敗の知らせ方」）。
enum ShortcutBlock: Equatable {
    /// セットを適用している途中。合成したマウス操作を邪魔しないよう、ほかの操作を受けない。
    case busy
    /// tatami 自身の窓（設定ウインドウ、ピッカー）が前面にある。動かす相手のウィンドウがない。
    /// 設定でキーを記録した直後に試すと、必ずここに来る。
    case ownWindowIsFront

    /// いまの状態で、ウィンドウを動かすショートカットを受けられない理由。受けられるなら nil。
    static func forSnap(isBusy: Bool, isActive: Bool) -> ShortcutBlock? {
        if isBusy { return .busy }
        if isActive { return .ownWindowIsFront }
        return nil
    }

    /// HUD に出す文言。1 行目に何が起きたか、2 行目に利用者がすること。
    var hudMessage: String {
        switch self {
        case .busy:
            "セットを適用しているので、実行できません\n適用が終わってから、もう一度実行してください"
        case .ownWindowIsFront:
            "tatami のウインドウが前面にあるので、動かすウィンドウがありません\n設定ウインドウやピッカーを閉じてから、もう一度押してください"
        }
    }
}
