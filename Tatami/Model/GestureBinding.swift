import Foundation
import Funpon

/// マウスの動きに割り当てるアクション。
enum GestureAction: Hashable, Sendable {
    case picker
    case command(SnapCommand)
    case layoutSet(UUID)
}

extension GestureAction: Codable {
    private enum CodingKeys: String, CodingKey {
        case kind, command, id
    }

    private enum Kind: String, Codable {
        case picker, command, layoutSet
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        switch try c.decode(Kind.self, forKey: .kind) {
        case .picker:
            self = .picker
        case .command:
            let rawValue = try c.decode(String.self, forKey: .command)
            guard let command = SnapCommand(rawValue: rawValue) else {
                throw DecodingError.dataCorruptedError(forKey: .command, in: c, debugDescription: "知らないコマンド: \(rawValue)")
            }
            self = .command(command)
        case .layoutSet:
            self = .layoutSet(try c.decode(UUID.self, forKey: .id))
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .picker:
            try c.encode(Kind.picker, forKey: .kind)
        case .command(let command):
            try c.encode(Kind.command, forKey: .kind)
            try c.encode(command.rawValue, forKey: .command)
        case .layoutSet(let id):
            try c.encode(Kind.layoutSet, forKey: .kind)
            try c.encode(id, forKey: .id)
        }
    }
}

extension GestureAction {
    /// 画面に出すアクションの名前。指すセットが sets になければ nil。
    func label(sets: [LayoutSet]) -> String? {
        switch self {
        case .picker: "ピッカーを開く"
        case .command(let command): command.title
        case .layoutSet(let id): sets.first { $0.id == id }?.name
        }
    }
}

/// 「動き → アクション」の 1 行。どちらも未選択（nil）でよい。
struct GestureBinding: Identifiable, Equatable, Sendable, Codable {
    var id: UUID
    var gesture: Gesture?
    var action: GestureAction?

    init(id: UUID = UUID(), gesture: Gesture? = nil, action: GestureAction? = nil) {
        self.id = id
        self.gesture = gesture
        self.action = action
    }

    private enum CodingKeys: String, CodingKey {
        case id, gesture, action
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        // 読めない動きやアクション（将来の版で追加されたものなど）は未選択にして、行は残す。
        gesture = try? c.decode(Gesture.self, forKey: .gesture)
        action = try? c.decode(GestureAction.self, forKey: .action)
    }
}
