import Foundation

extension Array where Element: Identifiable {
    /// id の要素を delta だけ動かせるか。端より外へは動かせない。id がなければ false。
    func canMove(id: Element.ID, by delta: Int) -> Bool {
        destination(ofID: id, by: delta) != nil
    }

    /// id の要素を delta だけ動かす（-1 で 1 つ上、1 で 1 つ下）。動かせたら true。動かせなければ何も変えない。
    @discardableResult
    mutating func move(id: Element.ID, by delta: Int) -> Bool {
        guard let (from, to) = destination(ofID: id, by: delta) else { return false }
        insert(remove(at: from), at: to)
        return true
    }

    /// id の要素のいまの位置と、delta だけ動かした先の位置。動かせなければ nil。
    private func destination(ofID id: Element.ID, by delta: Int) -> (from: Int, to: Int)? {
        guard delta != 0, let from = firstIndex(where: { $0.id == id }) else { return nil }
        let to = from + delta
        guard indices.contains(to) else { return nil }
        return (from, to)
    }
}
