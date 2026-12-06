// Tatami/Model/DesktopSetupStatus.swift
import Foundation

/// セットが使うデスクトップ番号について、「デスクトップ N へ切り替え」のショートカットが有効かどうか。
enum DesktopShortcutStatus: Equatable {
    /// デスクトップを使うセットがない。良し悪しは判定しない。
    case notUsed
    /// 使っている番号はすべて有効。
    case allEnabled
    /// 使っているのに無効な番号（昇順）。
    case missing([Int])

    static func evaluate(used: Set<Int>, enabled: Set<Int>) -> DesktopShortcutStatus {
        guard !used.isEmpty else { return .notUsed }
        let missing = used.subtracting(enabled).sorted()
        return missing.isEmpty ? .allEnabled : .missing(missing)
    }
}

/// デスクトップの移動に要る Mission Control の前提 1 つの状態。
enum RequirementStatus: Equatable {
    /// デスクトップを使うセットがないので、満たしていなくても困らない。
    case notNeeded
    case met
    case unmet

    static func evaluate(isMet: Bool, isNeeded: Bool) -> RequirementStatus {
        guard isNeeded else { return .notNeeded }
        return isMet ? .met : .unmet
    }
}
