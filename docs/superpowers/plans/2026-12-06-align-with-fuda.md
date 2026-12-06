# fuda と同じ感覚で使える見た目・操作・設定画面 Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** tatami のピッカー・HUD・メニューバー・設定画面を、fuda と同じ見た目とキー操作に揃える。

**Architecture:** 文字サイズ（倍率）とピッカーのキー判定、窓の位置計算、設定タブの定義を純粋な型に切り出してテストし、SwiftUI / AppKit の見た目はそれを使う薄い層にする。設定画面は SwiftUI の `Settings` シーンをやめ、fuda と同じ AppKit の `NSTabViewController`（ツールバー型）を持つ窓コントローラに置き換える。

**Tech Stack:** Swift 6, SwiftUI + AppKit, swift-testing, KeyboardShortcuts（SPM）。macOS 26。

**Spec:** `docs/superpowers/specs/2026-12-06-align-with-fuda-design.md`

**参照する fuda の実装:** `~/ghq/github.com/hidekingerz/fuda/Sources/`（`Panel/PanelView.swift` の `KeyHint` / `rowBackground` / `TabSwitcher` / フッター、`Panel/PanelController.swift` の窓の設定と `positionPanel`、`Panel/PanelTextSize.swift`、`App/HUD.swift`、`Settings/*`）。見た目の数値は fuda のコードを正とする。

## Global Constraints

- ビルド・テストは `xcodebuild -project Tatami.xcodeproj -scheme Tatami -destination 'platform=macOS' -derivedDataPath build/DerivedData test`。ソースフォルダは同期グループなので、新しいファイルは置くだけでターゲットに入る。
- 文字サイズは「標準 / 大 / 特大」＝倍率 1.0 / 1.2 / 1.4、初期値は大。
- ピッカーの基準の文字: 行 13pt、補足 11pt、検索欄 16pt、フッター 11pt、タブ切り替え 12pt（すべて倍率を掛ける）。
- 行の塗り: 角丸 6、余白 横 10 / 縦 6。
- HUD: アイコン 22pt + 文言 15pt medium、余白 横 22 / 縦 16、角丸 14、マウスのある画面の可視領域の下から 20%、0.3 秒でフェード。
- ピッカーの編集は ⌘E のみ（⌘⏎ は廃止）。⌃P / ⌃N で上下移動。⇥ / ⇧⇥、⌘1 / ⌘2、↑↓、→←、⌘D、esc、⏎ は現状維持。
- 設定画面のタブ: 一般（gearshape）/ ショートカット（keyboard）/ セット / 権限（lock.shield）。窓はリサイズ不可 `[.titled, .closable]`、`toolbarStyle = .preference`、タブ名を窓のタイトルにする。
- 補足文は `.font(.caption)` + `.foregroundStyle(.secondary)`。
- UI の文言は日本語。コメントも既存に合わせて日本語。
- 色は accentColor のまま（新しい色は作らない）。

## Review Focus

1. **マウスが副ディスプレイ（原点が負や右側）にあるとき**、ピッカーと HUD がその画面の中に出る → Task 3 / Task 4 の位置計算テストに、原点がずれた画面のケースを入れる。
2. **巡回コマンドにしか属さない区画（左半分など）で ⌘E** → ショートカットタブの「半分」の見出しへ移る（`singleCommand` が nil のときの既存のフォールバック）→ Task 2 のテストに入れる。
3. **設定画面に移したあとも ⌘Z（行・セットの削除の取り消し）が効く** → AppKit の窓に載せ替えても `@Environment(\.undoManager)` が窓の UndoManager を返すこと。Task 7 の手動確認に入れる。
4. **別のデスクトップで設定を開く／閉じる** → 今のデスクトップに出て、閉じたら tatami が非アクティブになる（27 コマンドが beep しない）。Task 5 の手動確認に入れる。
5. **⌃N / ⌃P を IME の変換中に押す** → ピッカーは開いている間 ABC 入力なので通常は起きないが、修飾キーの判定は ⌃ だけのときに限る（⌃⇧N などは無視）→ Task 2 のテストに入れる。

---

### Task 1: 文字サイズの設定（PickerTextSize）

**Files:**
- Create: `Tatami/Model/PickerTextSize.swift`
- Test: `TatamiTests/PickerTextSizeTests.swift`

**Interfaces:**
- Produces:
  - `enum PickerTextSize: String, CaseIterable, Identifiable, Sendable { case standard, large, extraLarge }`
  - `static let defaultsKey = "picker.textSize"`
  - `var label: String`（"標準" / "大" / "特大"）、`var scale: CGFloat`（1.0 / 1.2 / 1.4）
  - `static func current(_ defaults: UserDefaults = .standard) -> PickerTextSize`（未設定・不正な値は `.large`）
  - `EnvironmentValues.pickerTextScale: CGFloat`（既定 1.0）

- [ ] **Step 1: テストを書く** — `倍率は標準1大1.2特大1.4`（`[.standard, .large, .extraLarge].map(\.scale) == [1.0, 1.2, 1.4]`）、`未設定なら大`（空の suite で `current(defaults) == .large`）、`不正な値なら大`（`"huge"` を入れて `.large`）、`保存した値を読む`（`"standard"` → `.standard`）。UserDefaults は `PickerStateTests` と同じく suite を作って deinit で消す。
- [ ] **Step 2: 失敗を確認** — 上記コマンドに `-only-testing:TatamiTests/PickerTextSizeTests`。Expected: `cannot find 'PickerTextSize'` でビルド失敗。
- [ ] **Step 3: 実装** — fuda の `PanelTextSize` から窓の大きさの部分を除いた形。
- [ ] **Step 4: 通ることを確認** — Expected: PASS。
- [ ] **Step 5: Commit** — `feat: add picker text size setting model`

### Task 2: ピッカーのキー判定（PickerKeyCommand）

**Files:**
- Create: `Tatami/Model/PickerKeyCommand.swift`
- Modify: `Tatami/App/PickerView.swift`（`.onKeyPress` 群、`submit(edit:)`、フッター）
- Modify: `Tatami/App/PickerPanel.swift` / `Tatami/App/AppModel.swift`（編集の経路の名前だけ。⌘⏎ の記述をコメントから消す）
- Test: `TatamiTests/PickerKeyCommandTests.swift`

**Interfaces:**
- Produces:
  - `enum PickerKeyCommand: Equatable { case moveUp, moveDown, edit, toggleFavorite, selectTab(PickerTab) }`
  - `static func resolve(characters: String, modifiers: EventModifiers) -> PickerKeyCommand?` — 文字キーの組み合わせだけを判定する（矢印・⏎・⇥・esc は今の `.onKeyPress(.upArrow)` などのまま）。
    - ⌃ だけ + "p" → `.moveUp`、⌃ だけ + "n" → `.moveDown`
    - ⌘ だけ + "e" → `.edit`、⌘ だけ + "d" → `.toggleFavorite`
    - ⌘ だけ + "1" → `.selectTab(.sets)`、⌘ だけ + "2" → `.selectTab(.regions)`
    - 大文字（⇪）も同じに扱う。修飾キーが他に混ざれば nil。
  - `SnapAction` の編集先: 既存の `action.singleCommand?.category ?? .halves` をそのまま使う（Task 6 の `SettingsRoute.shortcuts(category:)` に渡す）。

- [ ] **Step 1: テストを書く** — 上の 6 つの組み合わせ、`⌃⇧N は nil`、`⌘P は nil`（⌃P と取り違えない）、`修飾なしの e は nil`（検索欄に打てる）、`⌘E は大文字でも edit`。区画の編集先について `左半分の編集先は半分`（`SnapAction.leftHalf.singleCommand?.category ?? .halves == .halves`）と `右1/3の編集先は1/3`。
- [ ] **Step 2: 失敗を確認** — Expected: `cannot find 'PickerKeyCommand'`。
- [ ] **Step 3: 実装して PickerView から使う** — 文字キーの `.onKeyPress` を `.onKeyPress(phases: .down)` 1 つにまとめ、`resolve` の結果で振り分ける。nil なら `.ignored`。`.onKeyPress(.return)` は ⌘ の有無を見ずに適用だけにする（⌘⏎ 廃止）。
- [ ] **Step 4: 全テストが通ることを確認** — Expected: PASS（既存の `PickerStateTests` も含む）。
- [ ] **Step 5: Commit** — `feat: match fuda's picker keys (⌘E to edit, ⌃P/⌃N to move)`

### Task 3: ピッカーの窓と見た目

**Files:**
- Modify: `Tatami/App/PickerPanel.swift`（styleMask、位置、大きさ。`anchorTop` と `setFrame` の上書きは削除）
- Modify: `Tatami/App/PickerView.swift`（倍率、フッター、行、右クリックメニュー、もう一方のタブの帯）
- Create: `Tatami/App/KeyHint.swift`
- Modify: `Tatami/App/KeyChip.swift`（倍率を掛ける）
- Test: `TatamiTests/PickerPanelLayoutTests.swift`

**Interfaces:**
- Consumes: Task 1 の `PickerTextSize` / `pickerTextScale`、Task 2 の `PickerKeyCommand`。
- Produces:
  - `PickerPanel.baseSize: CGSize = CGSize(width: 560, height: 440)`（倍率を掛けた固定サイズ。高さ固定・一覧はスクロール〔builder の判断として採用〕）
  - `static func size(for textSize: PickerTextSize) -> CGSize`
  - `static func origin(for size: CGSize, in visible: CGRect) -> CGPoint` — fuda の `positionPanel` と同じ式（x は中央、y は `visible.midY - size.height / 2 + visible.height * 0.1`）。
  - `struct KeyHint: View { let key: String; let label: String }` — fuda の `KeyHint` と同じ見た目、`pickerTextScale` を読む。

- [ ] **Step 1: テストを書く** — `大の大きさは基準の1.2倍`（`size(for: .large) == CGSize(width: 672, height: 528)`）、`主画面では中央より1割上`（visible `(0, 0, 1000, 800)`、size `(560, 440)` → `(220, 260)`）、`左にある副画面でもその画面の中に出る`（visible `(-1440, 100, 1440, 900)` → x が `-1440...0` に収まり、`(-1000, 300)`）。
- [ ] **Step 2: 失敗を確認** — Expected: `has no member 'size'` などでビルド失敗。
- [ ] **Step 3: 窓を実装** — styleMask を `[.titled, .fullSizeContentView, .closable]` にし、`titleVisibility = .hidden`、`titlebarAppearsTransparent = true`、`isMovableByWindowBackground = true`（fuda の `PanelController.init` と同じ）。`canBecomeKey` の上書きは残す。`show()` で `size(for: .current())` に `setContentSize` し、マウスのある画面（なければ `NSScreen.main`）の `visibleFrame` で `origin` を求める。`collectionBehavior`・`level`・入力ソース・前のアプリへ戻す処理はそのまま。
- [ ] **Step 4: 見た目を実装** — `PickerView` のルートで `@AppStorage(PickerTextSize.defaultsKey)` を読み、`.environment(\.pickerTextScale, scale)` を流す。固定の `.system(size:)` をすべて基準値 × 倍率にする（Global Constraints の値）。グリフの大きさ（区画 36×22、セット 48×32）も倍率を掛ける。背景は fuda と同じく `.background(.regularMaterial)`（角丸のクリップは窓に任せる）。
  - フッター: fuda と同じ `HStack(spacing: 14)` に `KeyHint` を並べ、`Spacer()` のあと右端に「n 件」。セットタブ: ⏎ 適用 / →← 内訳 / ⌘E 編集 / ⇥ 区画 / esc 閉じる。区画タブ: ⏎ 適用 / ⌘D お気に入り / ⌘E 編集 / ⇥ セット / esc 閉じる。検索欄の横の件数は消す。
  - 行の塗り: `rowBackground(isSelected:)` を fuda と同じ値で作り、`RegionRow` と `PickerRow` で使う。
  - もう一方のタブの帯: 文言の横の「⇥ 切り替え」を `KeyHint(key: "⇥", label: "切り替え")` にする。0 件のときの強調（背景 0.2、文字 primary）は残す。
  - 右クリックメニュー: 区画の行は「適用」「編集」「お気に入りに追加」/「お気に入りから外す」、セットの行は「適用」「編集」。
- [ ] **Step 5: 全テストが通ることを確認し、手で確認** — アプリをビルドして `/Applications` に入れ、ピッカーを開いて、信号ボタン付きの窓、文字サイズ、フッターのチップ、右クリックメニュー、ドラッグで動くこと、マウスのある画面に出ることを見る。
- [ ] **Step 6: Commit** — `feat: give the picker fuda's window, text sizes and footer`

### Task 4: HUD

**Files:**
- Modify: `Tatami/App/ResultHUD.swift`
- Modify: `Tatami/App/AppModel.swift:69-73, 160-165`（アイコンを渡す）
- Modify: `Tatami/Engine/LayoutSetRunner.swift`（`LayoutRunResult.symbolName`）
- Test: `TatamiTests/LayoutSetRunnerTests.swift`（symbolName）、`TatamiTests/ResultHUDTests.swift`（位置）

**Interfaces:**
- Produces:
  - `ResultHUD.show(_ text: String, symbolName: String, duration: Duration? = nil)`
  - `ResultHUD.showPersistent(_ text: String, symbolName: String)`
  - `static func origin(for size: CGSize, in visible: CGRect) -> CGPoint` — x は中央、y は `visible.minY + visible.height * 0.2`。
  - `LayoutRunResult.symbolName: String` — 全件配置: `"checkmark.circle"`、一部だけ配置: `"exclamationmark.triangle"`、0 件配置（配置する行がない場合を含む）: `"xmark.circle"`。
  - 呼び出し側の割り当て: 適用中 `"arrow.triangle.2.circlepath"`、区画の「対象のウィンドウがありません」「ウィンドウを動かせませんでした」は `"xmark.circle"`。

- [ ] **Step 1: テストを書く** — `symbolName` の 3 ケース（既存の `LayoutSetRunnerTests` の結果の作り方に合わせる）、`HUDは可視領域の下から2割`（visible `(0, 0, 1000, 800)`、size `(300, 60)` → `(350, 160)`）、`副画面でもその画面の中`。既存の `duration(for:)` のテストがあれば残す。
- [ ] **Step 2: 失敗を確認**
- [ ] **Step 3: 実装** — `HUDContent` を fuda の `HUDView` の見た目にし、折り返しの上限 520 は残す。位置はマウスのある画面。消すときは `NSAnimationContext` で 0.3 秒かけて `alphaValue` を 0 にしてから `orderOut`（fuda の `fadeOut` と同じ）。表示の前に `alphaValue = 1` に戻す。クリックで閉じる・適用中はマウスを素通しする挙動は残す。
- [ ] **Step 4: 全テストが通ることを確認**
- [ ] **Step 5: Commit** — `feat: give the HUD fuda's look and placement`

### Task 5: 設定タブの定義と窓コントローラ

**Files:**
- Create: `Tatami/App/Settings/SettingsPane.swift`
- Create: `Tatami/App/Settings/SettingsWindowController.swift`
- Modify: `Tatami/App/SettingsView.swift`（`SettingsView` と `SettingsWindowConfigurator` を削除。`CommandListTab` / `CommandRow` は仮のショートカットタブとして残し、Task 6 で移してからファイルを消す）
- Modify: `Tatami/App/TatamiApp.swift`（`Settings` シーンと `.windowResizability` を削除）
- Modify: `Tatami/App/AppModel.swift`（`settingsTab` → `settingsRoute`、`openSettingsAction` と `presentSettings` の回避策を削除し、`settingsWindow.show(_:)` を使う）
- Modify: `Tatami/App/MenuBarView.swift`（`openSettings` 環境値をやめて `model.openSettings()`）
- Test: `TatamiTests/SettingsPaneTests.swift`

**Interfaces:**
- Produces:
  - `enum SettingsPane: CaseIterable { case general, shortcuts, layoutSets, permissions }` — `label`（一般 / ショートカット / セット / 権限）、`symbolName`（gearshape / keyboard / なし＝セットは `RegionGlyph.layoutSetsTabImage` / lock.shield）、`func image() -> NSImage`。
  - `enum SettingsRoute: Equatable { case pane(SettingsPane); case shortcuts(category: SnapCommand.Category); case layoutSet(id: UUID?) }` と `var pane: SettingsPane`。
  - `@MainActor @Observable final class SettingsNavigation { var pendingCategory: SnapCommand.Category?; var pendingSetID: UUID? }` — タブの中身がスクロール・展開してから nil に戻す。
  - `@MainActor final class SettingsWindowController { init(model: AppModel); func show(_ route: SettingsRoute) }` — fuda の `SettingsWindowController` と `SettingsTabViewController`（上端を保って高さを変える）を移植。`window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]`、`styleMask = [.titled, .closable]`。`NSWindow.willCloseNotification` で `NSApp.deactivate()`（今の `SettingsWindowConfigurator` の役目）。
  - `AppModel.openSettings(_ route: SettingsRoute = .pane(.general))`（ピッカーの編集とメニューから呼ぶ）。`AppModel.navigation: SettingsNavigation`。
- 各タブの中身はこのタスクではいまの画面を仮に載せる（一般・権限は空の Form でよい）。Task 6・7 で差し替える。

- [ ] **Step 1: テストを書く** — `タブは一般ショートカットセット権限の順`（`SettingsPane.allCases.map(\.label) == ["一般", "ショートカット", "セット", "権限"]`）、`区画の編集はショートカットタブ`（`SettingsRoute.shortcuts(category: .thirds).pane == .shortcuts`）、`セットの編集はセットタブ`、上下端を保つ枠の計算（fuda の `SettingsTabTests` に倣い、`frame(resizing:contentHeightDelta:)` で上端 `maxY` が変わらない）。
- [ ] **Step 2: 失敗を確認**
- [ ] **Step 3: 実装**
- [ ] **Step 4: 全テストが通ることを確認し、手で確認** — メニューの「設定…」で開く、別のデスクトップで開くと今のデスクトップに出る、閉じたあと ⌃⌥ のコマンドが beep せずに効く、ピッカーの ⌘E でセットタブ／ショートカットタブが開く。
- [ ] **Step 5: Commit** — `feat: rebuild the settings window as fuda's toolbar tabs`

### Task 6: 一般タブとショートカットタブ

**Files:**
- Create: `Tatami/App/Settings/GeneralPane.swift`
- Create: `Tatami/App/Settings/ShortcutsPane.swift`（`CommandRow` を移し、`Tatami/App/SettingsView.swift` を削除）
- Modify: `Tatami/App/LayoutSetsTab.swift`（「ピッカー」セクションを削除）

**Interfaces:**
- Consumes: Task 1 `PickerTextSize`、Task 5 `SettingsNavigation.pendingCategory`、`ShortcutRegistrar.pickerName`。
- Produces: `struct GeneralPane: View`、`struct ShortcutsPane: View { let settings: CommandSettings; let favorites: FavoriteRegions; let navigation: SettingsNavigation }`。

- [ ] **Step 1: 一般タブを実装** — fuda の `GeneralSettingsView` と同じ形。セクション「ピッカー」に `KeyboardShortcuts.Recorder("ピッカーを開く:", name: ShortcutRegistrar.pickerName)` と補足「開いたあとは ⇥ でセットと区画を切り替えられます。」、セクション「表示」に `Picker("ピッカーの文字サイズ", …)`（`.segmented`）。幅 420、`.fixedSize(horizontal: false, vertical: true)`。
- [ ] **Step 2: ショートカットタブを実装** — カテゴリごとの `Section`（見出し: カテゴリ名と「n / m を使用中」）に `CommandRow` を並べる。末尾に補足「オフのコマンドはキーを登録しないので、他のアプリの同じキーを奪いません。」。幅 520、高さは上限 560 でその中をスクロール。`navigation.pendingCategory` が来たら `ScrollViewReader` でその見出しへ移り、nil に戻す。
- [ ] **Step 3: 全テストが通ることを確認し、手で確認** — 文字サイズを変えて次に開いたピッカーに効く、ピッカーの区画で ⌘E を押すとショートカットタブのそのカテゴリが見える、トグルとキーの記録がこれまでどおり効く。
- [ ] **Step 4: Commit** — `feat: add the general and shortcuts settings panes`

### Task 7: セットタブと権限タブ

**Files:**
- Create: `Tatami/App/Settings/PermissionsPane.swift`
- Create: `Tatami/Model/DesktopSetupStatus.swift`
- Modify: `Tatami/App/LayoutSetsTab.swift`（Mission Control の警告 3 つと関連する状態・処理を権限タブへ移す。`pendingSetID` で展開）
- Test: `TatamiTests/DesktopSetupStatusTests.swift`

**Interfaces:**
- Produces:
  - `enum DesktopShortcutStatus: Equatable { case notUsed; case allEnabled; case missing([Int]) }`
  - `static func desktopShortcutStatus(used: Set<Int>, enabled: Set<Int>) -> DesktopShortcutStatus`（`missing` は昇順）
  - `struct PermissionsPane: View { let model: AppModel }`

- [ ] **Step 1: テストを書く** — `使っている番号がなければ notUsed`、`全部有効なら allEnabled`、`足りない番号を昇順で返す`（used `[3, 1, 2]`, enabled `[2]` → `.missing([1, 3])`）。
- [ ] **Step 2: 失敗を確認**
- [ ] **Step 3: 実装** — 権限タブ: セクション「アクセシビリティ」は fuda の `PermissionSettingsView` と同じ形（`model.isTrusted`、未許可なら「システム設定を開く」）。補足「ウィンドウを動かすのに必要です。」。セクション「Mission Control」に 3 行: 自動並べ替え（オフなら ✓、オンなら「オフにする…」で今の確認ダイアログ → Dock 再起動）、アプリの切り替えでスペースに切り替える（オンなら ✓、オフなら「システム設定を開く」）、デスクトップ切り替えのショートカット（`.notUsed` は印なしで「デスクトップを使うセットはありません」、`.allEnabled` は ✓、`.missing` は番号と「システム設定を開く」）。補足「デスクトップの移動を使うときに必要です。」。状態は fuda と同じく 1 秒おきに読み直す。幅 520。セットタブ: 警告を消し、幅 760、高さ上限 600 でスクロール。
- [ ] **Step 4: 全テストが通ることを確認し、手で確認** — 権限タブで 3 項目が今の OS 設定どおりに出る、「オフにする…」が今までどおり効く、セットタブで行・セットの削除を ⌘Z で戻せる（Review Focus 3）。
- [ ] **Step 5: Commit** — `feat: move setup checks into a permissions pane`

### Task 8: メニューバー

**Files:**
- Modify: `Tatami/App/MenuBarView.swift`

- [ ] **Step 1: 実装** — 並び: 「ピッカーを開く」/（セットがあれば）セットの一覧と区切り / 区切り / 「アクセシビリティ権限: 許可済み」（許可済みは押してもシステム設定を開くだけ）か「アクセシビリティ権限を許可…」/ 「設定…」`.keyboardShortcut(",")` / `DebugMenu` / 区切り / 「tatami を終了」`.keyboardShortcut("q")`。今の先頭の「アクセシビリティ権限が必要です…」は上の項目に統合する。
- [ ] **Step 2: ビルドして手で確認** — 項目と並びが fuda と同じ、⌘, と ⌘Q の表示。
- [ ] **Step 3: Commit** — `feat: match fuda's menu bar items`

### Task 9: README と仕上げ

**Files:**
- Modify: `README.md`

- [ ] **Step 1: README を直す** — ピッカーの操作（⌘E 編集、⌃P / ⌃N、右クリック）、文字サイズの設定、設定画面のタブ構成（一般 / ショートカット / セット / 権限）と、Mission Control の前提を権限タブで確かめられること。`docs/images/` の画像はそのまま（撮り直しは利用者）。
- [ ] **Step 2: 全テスト** — Expected: `** TEST SUCCEEDED **`。
- [ ] **Step 3: clean build して `/Applications` に入れ替え、通しで手で確認** — Review Focus 1〜5 を含めて確認する。
- [ ] **Step 4: Commit** — `docs: describe fuda-aligned picker keys and settings panes`
