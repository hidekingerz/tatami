# tatami を funpon に乗せ換える 実装計画

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** tatami の自前の部品を funpon に置き換え、見た目と操作を変えずに、デザインシステムに乗せる。

**Architecture:** tatami に SPM で funpon を足す。次の部品を funpon の型に置き換え、自前の実装とテストを消す。
- TextSize、KeyHint、KeyChip、行の背景
- HUD
- パネルの窓
- 設定ウインドウ
- 設定フォームの形
アプリ固有の処理は tatami に残す。対象はキー操作、閉じたときに元のアプリへ戻す処理、入力ソース、SettingsNavigation、各ペイン、HUD のアイコンの選び方。

**Tech Stack:** Swift 6、SwiftUI と AppKit、macOS 26、SPM（funpon 0.1.0）、swift-testing

**Spec:** `~/ghq/github.com/hidekingerz/funpon/docs/superpowers/specs/2026-12-07-funpon-design.md`（funpon リポジトリ。PR #1 で main に入る）。決まりの本文は funpon の `.claude/skills/funpon/design-system.md`。

## Global Constraints
- テストのコマンド: `xcodebuild -project Tatami.xcodeproj -scheme Tatami -destination 'platform=macOS' -derivedDataPath build/DerivedData test`
- funpon は `https://github.com/hidekingerz/funpon.git` から `from: 0.1.0` で取り込む。タグができるまでは、ブランチ `feat/funpon-v0.1.0` を仮に指す。PR の前に必ず 0.1.0 に戻す。
- 文字サイズの保存キー `picker.textSize` は変えない。保存済みの値をそのまま読めること。
- 見た目と操作を変えない。例外は「設定…」を前回のタブで開くことだけ（Task 4）。
- 非公開の部品を funpon のものと同じ名前で残さない（KeyHint、KeyChip、HUD）。名前がぶつかるため。

## Review Focus
1. 文字サイズの保存値が `"standard"` などの rawValue で、funpon の `TextSize` と同じに読めること。読めないと、利用者の設定が「大」に戻る。
2. FloatingPanel を継いだ PickerPanel で、`close()`、`resignKey()`、`cancelOperation` の上書きが今までどおり効くこと。ESC、ほかのアプリのクリック、⏎ のどれで閉じても元のアプリへ戻ること。
3. 設定のセットタブで、名前の欄に最初のフォーカスが入らないこと（funpon の内部処理に任せる）。
4. 「適用中…」の HUD がマウスを素通しし、合成ドラッグを邪魔しないこと。
5. ピッカーの編集（⌘E）から開いた設定画面が、目的のタブとセット・カテゴリを開くこと。

---

### Task 1: funpon を取り込み、TextSize と行の部品を置き換える

**Files:**
- Modify: `Tatami.xcodeproj/project.pbxproj`（KeyboardShortcuts と同じ形で、XCRemoteSwiftPackageReference「funpon」、プロダクト Funpon、Frameworks のビルドファイルを足す。ID は AA…0043〜0045 を使う）
- Delete: `Tatami/Model/PickerTextSize.swift`、`Tatami/App/KeyHint.swift`、`Tatami/App/KeyChip.swift`、`TatamiTests/PickerTextSizeTests.swift`
- Modify: `Tatami/App/PickerView.swift`、`Tatami/App/Settings/GeneralPane.swift`、`Tatami/App/PickerPanel.swift`（`size(for:)`）
- Create: `Tatami/Model/TextSizeKey.swift`（`extension TextSize { static let pickerDefaultsKey = "picker.textSize" }`）
- Test: `TatamiTests/TextSizeKeyTests.swift`

**Interfaces:**
- Produces: `TextSize.pickerDefaultsKey`。ピッカーの倍率は `\.funponTextScale` で流す。

- [ ] Step 1: 失敗するテストを書く。`TextSizeKeyTests`
  - `保存キーは今までと同じ`: `#expect(TextSize.pickerDefaultsKey == "picker.textSize")`
  - `保存済みの標準を読める`: 一時の suite に `"standard"` を入れ、`TextSize.current(key: .pickerDefaultsKey, defaults:) == .standard`
- [ ] Step 2: テストを実行する。Expected: コンパイルに失敗する（Funpon も pickerDefaultsKey もない）。
- [ ] Step 3: pbxproj に funpon を足し（仮にブランチを指す）、TextSizeKey.swift を作る。
  - 置き換え: `PickerTextSize` → `TextSize`、`pickerTextScale` → `funponTextScale`、`pickerRowBackground` → `funponRowBackground`
  - `@AppStorage(TextSize.pickerDefaultsKey)` にする。
  - 自前の部品とテストを消す。
  - 使うファイルに `import Funpon` を足す。
- [ ] Step 4: テストを実行する。Expected: 全部通る。
- [ ] Step 5: コミットする。`refactor: take TextSize, KeyHint, KeyChip and row background from funpon`

### Task 2: HUD を funpon の HUD にする

**Files:**
- Delete: `Tatami/App/ResultHUD.swift`
- Modify: `Tatami/App/AppModel.swift`（`let hud = HUD()`、import Funpon）
- Modify: `TatamiTests/ResultHUDTests.swift`。origin と duration のテストは funpon に移ったので消す。LayoutSetRunner の symbolName のテストは残す。ファイル名がふさわしくなくなるなら、`LayoutSetRunnerSymbolTests.swift` に改名する。

**Interfaces:**
- Consumes: `HUD.show(_:symbolName:duration:)`、`HUD.showPersistent(_:symbolName:)`。どちらも ResultHUD と同じシグネチャ。

- [ ] Step 1: 消して置き換え、ビルドとテストを実行する。Expected: 全部通る。symbolName のテストも残っている。
- [ ] Step 2: コミットする。`refactor: use funpon's HUD`

### Task 3: PickerPanel を FloatingPanel の子にする

**Files:**
- Modify: `Tatami/App/PickerPanel.swift`
  - `final class PickerPanel: FloatingPanel` にする。
  - `super.init(contentSize: Self.baseSize, activates: true)` を呼ぶ。
  - 窓の設定（styleMask、titlebar、level、collectionBehavior など）は消す。
  - `canBecomeKey` の上書きも消す。
  - 消すもの: `static func origin(for:in:)`、マウスの画面を探す処理
  - 変えるもの: `show()` は `place(size: FloatingPanel.size(base: Self.baseSize, scale: TextSize.current(key: .pickerDefaultsKey).scale))` にする。
  - `baseSize = 560×440` は残す。
- Modify: `TatamiTests/PickerPanelLayoutTests.swift`。funpon に移った origin と size の式のテストは消す。tatami の標準の大きさのテストだけを残す。

**Interfaces:**
- Consumes: `FloatingPanel.init(contentSize:activates:)`、`FloatingPanel.size(base:scale:)`、`place(size:)`

- [ ] Step 1: 失敗するテストを書く。`PickerPanelLayoutTests.特大の大きさ`: `FloatingPanel.size(base: PickerPanel.baseSize, scale: TextSize.extraLarge.scale) == CGSize(width: 784, height: 616)`
- [ ] Step 2: テストを実行する。Expected: FAIL（PickerPanel が FloatingPanel を使っていない、または式が消えていない）。
- [ ] Step 3: 置き換える。
- [ ] Step 4: テストを実行する。Expected: 全部通る。
- [ ] Step 5: コミットする。`refactor: build the picker panel on FloatingPanel`

### Task 4: 設定ウインドウを funpon の SettingsWindow にする

**Files:**
- Modify: `Tatami/App/Settings/SettingsWindowController.swift`
  - funpon の `SettingsWindow` を持つ薄いクラスにする。
  - 持つもの: `SettingsPane.allCases` から `SettingsWindow.Tab(label:image:content: AnyView(...))` を作る処理、各ペインの `.frame`
  - 残す API: `show(_ pane: SettingsPane?)`。nil なら前回のタブ。
  - 消すもの: `SettingsTabViewController`、`settingsForm`、閉じたときの deactivate、フォーカスを外す処理（funpon が受け持つ）
- Modify: `GeneralPane.swift`、`PermissionsPane.swift`。`settingsForm(width:)` を `funponSettingsForm(width:)` にする。
- Modify: `Tatami/App/AppModel.swift`
  - `openSettings(_ route: SettingsRoute? = nil)` にする。nil は前回のタブ。
  - メニューの「設定…」は nil で呼ぶ。fuda と同じにするためで、design-system.md の既知のずれを解消する。
  - ⌘E からはこれまでどおり route を渡す。
- Modify: `Tatami/App/Settings/SettingsPane.swift`。nil の扱いが要るなら、SettingsRoute に手を入れる。
- Modify: `TatamiTests/SettingsPaneTests.swift`。`frame(resizing:)` のテストは funpon に移ったので消す。
- Modify: funpon の `design-system.md`。既知のずれから「設定…のタブ」を消し、fuda の乗せ換えに関わらない形にする。これは funpon への別の小さな PR で行う。tatami の PR には含めない。

**Interfaces:**
- Consumes: `SettingsWindow.init(tabs:)`、`SettingsWindow.Tab.init(label:image:content:)`、`show(tab:)`、`selectedTabIndex`

- [ ] Step 1: 失敗するテストを書く。`SettingsPaneTests.ルートがなければ前回のタブ`: `SettingsRoute` から選ぶタブの番号を返す純粋関数 `SettingsPane.tabIndex(for: SettingsRoute?) -> Int?` を足す。nil なら nil、`.pane(.permissions)` なら 3、`.layoutSet` なら 2、`.shortcuts` なら 1。
- [ ] Step 2: テストを実行する。Expected: コンパイルに失敗する。
- [ ] Step 3: 置き換える。
- [ ] Step 4: テストを実行する。Expected: 全部通る。
- [ ] Step 5: コミットする。`refactor: use funpon's SettingsWindow; 設定… reopens the last tab`

### Task 5: CLAUDE.md、0.1.0 への固定、実機での確認

**Files:**
- Create: `CLAUDE.md`。中身は短くする。
  - UI、キー、設定、HUD、メニュー、文言に触れる変更では `funpon:funpon` スキルを使う。
  - 決まりは funpon の design-system.md にある。
  - テストのコマンド
- Modify: `project.pbxproj`。funpon を `upToNextMajorVersion 0.1.0` に固定する（タグを打ったあと）。
- Modify: `README.md`。必要なら、依存に funpon を足したことを書く。

- [ ] Step 1: 乗せ換える前の main のビルドで、スクリーンショットを撮る（`screencapture -l`）。対象はピッカー（文字サイズ標準と特大）、HUD、設定の 4 タブ。
- [ ] Step 2: このブランチを /Applications に入れ、同じ画面を撮って並べる。Expected: 違うのは「設定…」で開くタブだけ。
- [ ] Step 3: テストを全部実行する。Expected: 全部通る。
- [ ] Step 4: コミットする。`docs: add CLAUDE.md pointing at the funpon skill`
- [ ] Step 5: ユーザーに /Applications の版を確かめてもらう。

### Task 6: claude-plugins に funpon を登録する（別リポジトリ）

**Files（`~/ghq/github.com/hidekingerz/claude-plugins`）:**
- Modify: `.claude-plugin/marketplace.json`。dokumi と同じ形でエントリ `funpon` を足す。
  - `source: {source: git-subdir, url: https://github.com/hidekingerz/funpon.git, path: .claude/skills}`
  - `strict: false`
  - `skills: ["./funpon"]`
  - description、author、homepage、license
- Modify: `README.md`。「別リポジトリのプラグイン」に funpon の節と `/plugin install funpon@hidekingerz` を足す。
- 使わなくなったローカルのブランチ `feature/fuda-tatami-parity`（設計メモ 1 コミット、未 push）は、ユーザーに確かめてから消す。

- [ ] Step 1: ブランチ `feature/funpon-plugin` を main から切り、編集する。
- [ ] Step 2: `python3 -m json.tool .claude-plugin/marketplace.json` を実行する。Expected: 文法エラーなし。
- [ ] Step 3: コミットして PR を作る。
- [ ] Step 4: マージ後、`/plugin marketplace update hidekingerz` と `/plugin install funpon@hidekingerz` を実行してもらう。tatami で `funpon:funpon` が一覧に出ることを確かめる。
