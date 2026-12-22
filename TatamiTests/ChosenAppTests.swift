import Foundation
import Testing
@testable import Tatami

struct ChosenAppTests {
    /// 一時フォルダに、Info.plist だけを持つアプリのバンドルを作る。identifier が nil なら Info.plist に書かない。
    private func makeApp(named name: String, identifier: String?) throws -> URL {
        let root = FileManager.default.temporaryDirectory.appending(path: "ChosenAppTests-\(UUID().uuidString)")
        let app = root.appending(path: "\(name).app")
        let contents = app.appending(path: "Contents")
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        var info: [String: Any] = ["CFBundlePackageType": "APPL"]
        if let identifier { info["CFBundleIdentifier"] = identifier }
        let data = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
        try data.write(to: contents.appending(path: "Info.plist"))
        return app
    }

    @Test func 選んだアプリからbundleIdentifierと名前を読む() throws {
        let url = try makeApp(named: "Sample", identifier: "dev.example.sample")
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let app = try #require(ChosenApp(url: url))
        #expect(app.bundleIdentifier == "dev.example.sample")
        #expect(app.name == "Sample")
    }

    @Test func bundleIdentifierがなければnil() throws {
        let url = try makeApp(named: "NoID", identifier: nil)
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        #expect(ChosenApp(url: url) == nil)
    }

    @Test func アプリのバンドルでなければnil() {
        #expect(ChosenApp(url: FileManager.default.temporaryDirectory.appending(path: "no-such-\(UUID().uuidString)")) == nil)
    }
}
