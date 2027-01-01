import Foundation
import Funpon
import Observation
import OSLog

/// マウスの動きの割り当ての保存先。`[GestureBinding]` を JSON にして UserDefaults に置く。
///
/// 読み込めない JSON は `corruptKey` にそのまま退避し、空で起動する。
/// 退避したデータは後続の保存では上書きしない。
@MainActor
@Observable
final class GestureStore {
    static let key = "gestures.v1"
    static let corruptKey = "gestures.v1.corrupt"

    private static let logger = Logger(subsystem: "dev.hidekingerz.tatami", category: "GestureStore")

    @ObservationIgnored private let defaults: UserDefaults

    /// 変更のたびに保存したあとで呼ばれる。
    @ObservationIgnored var onChange: (([GestureBinding]) -> Void)?

    private(set) var bindings: [GestureBinding]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.key) {
            do {
                bindings = try JSONDecoder().decode([Row].self, from: data).compactMap(\.binding)
            } catch {
                // 壊れたデータは消さずに退避する。corruptKey は上書きしない。
                if defaults.data(forKey: Self.corruptKey) == nil {
                    defaults.set(data, forKey: Self.corruptKey)
                }
                Self.logger.error("マウスの動きの読み込みに失敗: \(error.localizedDescription, privacy: .public)")
                bindings = []
            }
        } else {
            bindings = []
        }
    }

    /// 読めない行があっても、ほかの行を読むための入れ物。オブジェクトでない要素はエラーにする。
    private struct Row: Decodable {
        let binding: GestureBinding?

        private enum NoKeys: CodingKey {}

        init(from decoder: Decoder) throws {
            _ = try decoder.container(keyedBy: NoKeys.self)
            binding = try? GestureBinding(from: decoder)
        }
    }

    func add(_ binding: GestureBinding) {
        bindings.append(binding)
        commit()
    }

    /// id が一致する行を置き換える。なければ何もしない。
    func update(_ binding: GestureBinding) {
        guard let index = bindings.firstIndex(where: { $0.id == binding.id }) else { return }
        bindings[index] = binding
        commit()
    }

    func remove(id: UUID) {
        guard let index = bindings.firstIndex(where: { $0.id == id }) else { return }
        bindings.remove(at: index)
        commit()
    }

    /// gesture に割り当てたアクション。動きが一致し、アクションがあり、指すセットが sets にある、最初の行。
    func action(for gesture: Gesture, sets: [LayoutSet]) -> GestureAction? {
        bindings.lazy
            .filter { $0.gesture == gesture }
            .compactMap(\.action)
            .first { $0.label(sets: sets) != nil }
    }

    /// id の行に gesture を入れてよければ nil。ほかの行で使っていれば、断る文言。
    func validate(_ gesture: Gesture, for id: UUID, sets: [LayoutSet]) -> String? {
        guard let other = bindings.first(where: { $0.id != id && $0.gesture == gesture }) else { return nil }
        return GestureText.duplicate(label: other.action?.label(sets: sets) ?? "アクションを選んでいない行")
    }

    private func commit() {
        save()
        onChange?(bindings)
    }

    private func save() {
        do {
            defaults.set(try JSONEncoder().encode(bindings), forKey: Self.key)
        } catch {
            Self.logger.error("マウスの動きの保存に失敗: \(error.localizedDescription, privacy: .public)")
        }
    }
}
