// Tatami/App/LayoutSetStore.swift
import Foundation
import KeyboardShortcuts
import Observation
import OSLog
import SwiftUI

/// レイアウトセットの保存先。`[LayoutSet]` を JSON にして UserDefaults に置く。
///
/// 読み込めない JSON は `corruptKey` にそのまま退避し、空で起動する。
/// 退避したデータは後続の保存では上書きしない。
@MainActor
@Observable
final class LayoutSetStore {
    static let key = "layoutSets.v1"
    static let corruptKey = "layoutSets.v1.corrupt"

    private static let logger = Logger(subsystem: "dev.hidekingerz.tatami", category: "LayoutSetStore")

    @ObservationIgnored private let defaults: UserDefaults

    /// 変更のたびに保存したあとで呼ばれる。ShortcutRegistrar がホットキーの再登録に使う。
    @ObservationIgnored var onChange: (([LayoutSet]) -> Void)?

    private(set) var sets: [LayoutSet]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key) {
            do {
                sets = try JSONDecoder().decode([LayoutSet].self, from: data)
            } catch {
                // 壊れたデータは消さずに退避する。corruptKey は上書きしない。
                if defaults.data(forKey: Self.corruptKey) == nil {
                    defaults.set(data, forKey: Self.corruptKey)
                }
                Self.logger.error("レイアウトセットの読み込みに失敗: \(error.localizedDescription, privacy: .public)")
                sets = []
            }
        } else {
            sets = []
        }
    }

    func set(id: UUID) -> LayoutSet? {
        sets.first { $0.id == id }
    }

    func add(_ set: LayoutSet) {
        sets.append(set)
        commit()
    }

    /// index の位置に set を差し込む。末尾より後ろなら末尾に足す。削除の取り消しで元の位置に戻すために使う。
    func insert(_ set: LayoutSet, at index: Int) {
        sets.insert(set, at: min(max(index, 0), sets.count))
        commit()
    }

    /// id が一致する要素を置き換える。なければ何もしない。
    func update(_ set: LayoutSet) {
        guard let index = sets.firstIndex(where: { $0.id == set.id }) else { return }
        sets[index] = set
        commit()
    }

    func remove(id: UUID) {
        sets.removeAll { $0.id == id }
        commit()
    }

    /// セットを消し、undoManager の ⌘Z で同じ位置に、記録していたキーごと戻せるようにする。⌘⇧Z でまた消せる。
    /// 削除で ShortcutRegistrar がキーを消すので、消す前のキーを覚えておき、戻したあと（ハンドラが付き直したあと）に記録し直す。
    /// 消したセットを返す。なければ何もせず nil。
    @discardableResult
    func removeUndoably(id: UUID, undoManager: UndoManager?) -> LayoutSet? {
        guard let index = sets.firstIndex(where: { $0.id == id }) else { return nil }
        let removed = sets[index]
        let shortcut = KeyboardShortcuts.getShortcut(for: removed.shortcutName)
        remove(id: id)
        undoManager?.registerUndo(withTarget: self) { store in
            guard store.set(id: removed.id) == nil else { return }
            store.insert(removed, at: index)
            if let shortcut {
                KeyboardShortcuts.setShortcut(shortcut, for: removed.shortcutName)
            }
            // 取り消しの中で登録したものは、やり直し（⌘⇧Z）になる。
            undoManager?.registerUndo(withTarget: store) { store in
                store.removeUndoably(id: removed.id, undoManager: undoManager)
            }
            undoManager?.setActionName(Self.deleteActionName)
        }
        undoManager?.setActionName(Self.deleteActionName)
        return removed
    }

    /// 編集メニューの「取り消す」に出る名前。
    static let deleteActionName = "セットの削除"

    /// セットを delta だけ動かす（-1 で 1 つ上、1 で 1 つ下）。並び順は、メニューバーのメニューとピッカーの並び順になる。
    /// 端より外へは動かさず、そのときは保存も通知もしない。
    func move(id: UUID, by delta: Int) {
        guard sets.move(id: id, by: delta) else { return }
        commit()
    }

    func move(fromOffsets: IndexSet, toOffset: Int) {
        sets.move(fromOffsets: fromOffsets, toOffset: toOffset)
        commit()
    }

    private func commit() {
        save()
        onChange?(sets)
    }

    private func save() {
        do {
            defaults.set(try JSONEncoder().encode(sets), forKey: Self.key)
        } catch {
            Self.logger.error("レイアウトセットの保存に失敗: \(error.localizedDescription, privacy: .public)")
        }
    }
}
