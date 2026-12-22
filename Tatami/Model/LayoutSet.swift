import Foundation

/// レイアウトセットの 1 行。アプリ（とタイトル絞り込み）に対して、区画とデスクトップを指定する。
struct LayoutRow: Identifiable, Codable, Hashable, Sendable {
    /// 指定できるデスクトップ番号。
    static let desktopRange = 1...10

    let id: UUID
    var bundleIdentifier: String
    var appName: String
    /// 空なら絞り込まない。
    var titleFilter: String
    /// nil なら区画を変えない。
    var action: SnapAction?
    /// nil ならデスクトップを動かさない。
    var desktop: Int?

    init(
        id: UUID = UUID(),
        bundleIdentifier: String,
        appName: String,
        titleFilter: String = "",
        action: SnapAction? = nil,
        desktop: Int? = nil
    ) {
        self.id = id
        self.bundleIdentifier = bundleIdentifier
        self.appName = appName
        self.titleFilter = titleFilter
        self.action = action
        self.desktop = desktop
    }

    /// action も desktop もない「何もしない行」。
    var isNoOp: Bool { action == nil && desktop == nil }

    /// アプリを選んであるか。「行を追加」した直後は未選択（bundle identifier が空）。
    var hasApp: Bool { !bundleIdentifier.trimmingCharacters(in: .whitespaces).isEmpty }

    /// 適用したときに効く行か。アプリが未選択の行と、何もしない行は効かない。
    /// 効かない行は、照合にも、結果の件数にも、ピッカーの要約にも入れない。
    var isEffective: Bool { hasApp && !isNoOp }

    /// 設定の行の下に出す注意書き。効く行なら nil。
    /// アプリが未選択なら、区画やデスクトップより先にアプリを選ばせる。
    var editorHint: LayoutRowHint? {
        if !hasApp { return .appUnselected }
        if isNoOp { return .noOp }
        return nil
    }

    private enum CodingKeys: String, CodingKey {
        case id, bundleIdentifier, appName, titleFilter, action, desktop
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        bundleIdentifier = try c.decode(String.self, forKey: .bundleIdentifier)
        appName = try c.decode(String.self, forKey: .appName)
        titleFilter = try c.decode(String.self, forKey: .titleFilter)
        // 未知の区画名（将来の版で追加されたもの）で、セット全体を読めなくしない。
        action = try c.decodeIfPresent(String.self, forKey: .action).flatMap(SnapAction.init(rawValue:))
        // 範囲外のデスクトップ番号は「動かさない」に丸める。
        desktop = try c.decodeIfPresent(Int.self, forKey: .desktop).flatMap {
            Self.desktopRange.contains($0) ? $0 : nil
        }
    }
}

/// 設定の行の下に出す注意書き。
enum LayoutRowHint: Equatable, Sendable {
    /// アプリが未選択。選ぶまで、この行は適用されない。
    case appUnselected
    /// 区画もデスクトップも変えない。
    case noOp

    var message: String {
        switch self {
        case .appUnselected: "アプリを選んでください"
        case .noOp: "区画もデスクトップも変えないので、この行は何もしません"
        }
    }

    /// 利用者がすることがあるか。あるものは、補足の書式（小さい灰色の文字）では気づきにくいので目立たせる。
    var needsAction: Bool {
        switch self {
        case .appUnselected: true
        case .noOp: false
        }
    }
}

/// 名前を付けたレイアウトの組。
struct LayoutSet: Identifiable, Codable, Hashable, Sendable {
    let id: UUID
    var name: String
    var rows: [LayoutRow]

    init(id: UUID = UUID(), name: String, rows: [LayoutRow] = []) {
        self.id = id
        self.name = name
        self.rows = rows
    }
}

extension LayoutSet {
    /// 適用したときに効く行（`LayoutRow.isEffective`）。行の順。
    var effectiveRows: [LayoutRow] { rows.filter(\.isEffective) }

    /// 設定でセットを消したときに HUD に出す文言。確認ダイアログを出さない代わりに、⌘Z で戻せることを知らせる。
    var deletedMessage: String {
        "セット「\(name)」を削除しました（⌘Z で戻せます）"
    }
}
