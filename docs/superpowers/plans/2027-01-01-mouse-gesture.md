# マウスジェスチャー Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** きっかけ（右ボタン、⌃、⌥、⌘）を押しながらカーソルを方向の並びで動かすと、割り当てた tatami のアクション（区画、セット、ピッカー）が走るようにする。

**Architecture:** アプリを知らない部分は funpon に置く。判定と状態機械と設定の部品は `Funpon` ターゲット、`CGEventTap` の監視は新しい `FunponGesture` ターゲット。tatami は「動き → アクション」の保存、設定タブ、実行、監視の始め方と止め方を持つ。

**Tech Stack:** Swift 6、SwiftUI / AppKit、CoreGraphics（`CGEventTap`）、Accessibility API、Swift Testing、swift-snapshot-testing（funpon）、KeyboardShortcuts（既存）。

**Spec:** `docs/superpowers/specs/2027-01-01-mouse-gesture-design.md`（以下「設計」。節は §N で指す）

## Global Constraints

- リポジトリは 3 つ。funpon: `~/ghq/github.com/hidekingerz/funpon`、tatami: `~/ghq/github.com/hidekingerz/tatami`、fuda: `~/ghq/github.com/hidekingerz/fuda`。
- funpon と tatami で UI、文言、設定に触るタスクは、先に funpon の `.claude/skills/funpon/SKILL.md` と `design-system.md` の該当する節を読む。部品の値をアプリ側で上書きしない。
- 動きは 1〜4 画。方向は ← → ↑ ↓ だけ。座標は `CGEvent` と同じ左上原点（y が増えると下）。
- しきい値: 右ボタンは 1 画 24pt。修飾キーは最初の 1 画 60pt、2 画目以降 30pt。長押しで戻すまで 0.3 秒。
- ジェスチャーの初期値はオフ。オフのあいだは tap を作らない。
- 監視（funpon）は権限を聞かない。`AXIsProcessTrusted` を呼ばない。
- 送り直すイベントには、最初の版から印（`eventSourceUserData`）を付ける。
- `SnapCommand` の rawValue は変えない。
- tatami の main に、手元の funpon へのパス参照を入れない。
- PR のマージ、タグ、push は、そのつど利用者に確かめてから行う。作り手がするのは、ブランチでのコミットと、確かめたあとの PR 作成まで。
- テスト: funpon は `swift test`（funpon の直下で）。tatami は `xcodebuild -project Tatami.xcodeproj -scheme Tatami -destination 'platform=macOS' -derivedDataPath build.noindex/DerivedData test`（1 つだけ走らせるときは `-only-testing:TatamiTests/<型の名前>` を足す）。
- fuda への組み込み、アプリをまたいだ重複の確認、危険な操作の制限は、今回しない（設計 §4）。

## Review Focus

設計が暗に求めているが、ふつうに書いたテストでは通らない入力。それぞれ、持ち主のタスクにテストを足してある。

1. **預かっている最中に監視が止まる**（権限を外された、ジェスチャーをオフにした、きっかけを変えた、セットの適用が始まった）。右ボタンが押されたまま残らず、預かっていた押下が送り直される。→ Task A2（`.pause`）、Task A4（実機の項目）
2. **行が指すセットが消される。** アプリは落ちず、その行は何もしない。削除を取り消すと元どおり効く。→ Task B1、B4
3. **保存されたデータが読めない、または知らないコマンドを含む**（古い版へ戻した、手で書き換えた）。アプリは起動し、読める行は残る。→ Task B1
4. **マイナスの座標**（主画面の左や上に置いた副画面）。方向の判定と、位置から窓を引く処理が、符号を取り違えない。→ Task A1、B2
5. **すでに入っている重複**（同じ動きの行が 2 つ）。1 回の動きでアクションが 2 つ走らない。先の行だけが効く。→ Task B4

---

## Part 0: 権限の確かめ（利用者と一緒に）

### Task 0: 入力監視の許可が要るかを確かめる

設計 §8.1。ここで決まるのは、修飾キーの tap を `listenOnly` にするか `defaultTap` にするか（Task A4）と、権限タブに行を足すか（Task B6）。

**Files:** なし（`spike/mouse-gesture` ブランチの試作をそのまま使う。コードは変えない）

- [ ] **Step 1: 利用者に断る。** tatami の入力監視の許可を外して試すこと、試したあと元に戻せることを伝え、了承を得る。了承がなければ、ここで止まって利用者に聞く。
- [ ] **Step 2: 許可を外す。** `tccutil reset ListenEvent dev.hidekingerz.tatami` を実行する。
- [ ] **Step 3: 試作を起動する。** `/Applications/Tatami.app` を終了してもらい、`spike/mouse-gesture` をビルドして Debug 版を起動する（`defaults write dev.hidekingerz.tatami debugMenu -bool YES` が要る）。
- [ ] **Step 4: 2 種類の tap を試してもらう。** デバッグ →「ジェスチャーの試作」→「右ボタン」（`defaultTap`）と「⌃」（`listenOnly`）。それぞれ、HUD の「入力監視=」の値、動きが HUD に出たか、システムが許可を求める窓を出したかを聞く。
- [ ] **Step 5: ログで裏を取る。** `/usr/bin/log show --last 15m --info --predicate 'subsystem == "dev.hidekingerz.tatami" AND category == "GestureSpike"'`
- [ ] **Step 6: 結果を設計 §9 に書き足してコミットする。** 次のどれかを明記する。
  - 両方ともアクセシビリティだけで動く → 設計のまま。
  - `listenOnly` だけが入力監視を求める → 修飾キーも `defaultTap` にする（Task A4 の `tapOptions`）。
  - `defaultTap` も入力監視を求める → Task B6 の「入力監視の行」を行う。
- [ ] **Step 7: 元に戻す。** 試作を終了し、`/Applications/Tatami.app` を起動し直す。

---

## Part A: funpon（ブランチ `feat/gesture`）

### ファイルの割り当て

| ファイル | 受け持ち |
|---|---|
| `Sources/Funpon/Gesture/Gesture.swift` | `GestureDirection`、`Gesture`、`GestureTrigger`、`GestureEvent` |
| `Sources/Funpon/Gesture/GestureStrokeReader.swift` | 軌跡 → 方向の並び |
| `Sources/Funpon/Gesture/GestureTracker.swift` | きっかけの状態機械 |
| `Sources/Funpon/Gesture/GestureText.swift` | 決まった文言 |
| `Sources/Funpon/Gesture/GestureChip.swift` | 動きの表示 |
| `Sources/Funpon/Gesture/GestureRecorder.swift` | 動きを記録する欄（表示と入力） |
| `Sources/Funpon/Gesture/GestureTriggerPicker.swift` | きっかけを選ぶ欄 |
| `Sources/FunponGesture/GestureMonitor.swift` | `CGEventTap` の殻、止める理由、除外 |
| `Tests/FunponTests/Gesture*.swift` | 上のロジックのテスト |

### Task A1: 動きの型と、軌跡の判定

**Files:**
- Create: `Sources/Funpon/Gesture/Gesture.swift`、`Sources/Funpon/Gesture/GestureStrokeReader.swift`
- Test: `Tests/FunponTests/GestureStrokeReaderTests.swift`、`Tests/FunponTests/GestureTests.swift`

**Interfaces — Produces:**

```swift
public enum GestureDirection: String, Codable, Hashable, Sendable, CaseIterable {
    case left, right, up, down
    public var symbol: String      // "←" "→" "↑" "↓"
    public var spokenName: String  // "左" "右" "上" "下"
}

public struct Gesture: Codable, Hashable, Sendable {
    public static let maxStrokes = 4
    public let directions: [GestureDirection]
    /// 空、5 画以上、同じ方向の連続は nil。デコードでも同じ条件で失敗させる。
    public init?(_ directions: [GestureDirection])
    public var text: String        // "↓→"
    public var spokenText: String  // "下、右"
}

public enum GestureTrigger: String, Codable, Hashable, Sendable, CaseIterable {
    case rightButton, control, option, command
    public var label: String       // "右ボタン" "⌃" "⌥" "⌘"
    public var isModifier: Bool
}

public struct GestureEvent: Equatable, Sendable {
    public let gesture: Gesture
    public let start: CGPoint      // きっかけを押した位置（CGEvent の画面座標）
    public let end: CGPoint        // 離した位置
}

public struct GestureStrokeReader: Sendable {
    public struct Thresholds: Equatable, Sendable {
        public var firstDistance: CGFloat
        public var nextDistance: CGFloat
        public static let rightButton = Thresholds(firstDistance: 24, nextDistance: 24)
        public static let modifier = Thresholds(firstDistance: 60, nextDistance: 30)
    }
    public init(start: CGPoint, thresholds: Thresholds)
    /// 読めた方向。5 画以上になってもそのまま積む。
    public private(set) var directions: [GestureDirection]
    /// 点を足す。方向が増えたら true。
    public mutating func add(_ point: CGPoint) -> Bool
    /// 1〜4 画なら Gesture。それ以外は nil。
    public var gesture: Gesture?
}
```

判定の決まり: 基準点から、横と縦の大きいほうがしきい値以上になったら 1 画と認めて、基準点をその点へ移す。横と縦が同じなら横。直前と同じ方向なら足さない（基準点は移す）。

- [ ] **Step 1: 失敗するテストを書く**

```swift
// GestureStrokeReaderTests.swift
@Test func yが増えると下_減ると上() {
    var reader = GestureStrokeReader(start: .zero, thresholds: .rightButton)
    #expect(reader.add(CGPoint(x: 0, y: 24)))
    #expect(reader.directions == [.down])
    #expect(reader.add(CGPoint(x: 0, y: 0)))
    #expect(reader.directions == [.down, .up])
}
@Test func しきい値に届かなければ読まない() {
    var reader = GestureStrokeReader(start: .zero, thresholds: .rightButton)
    #expect(!reader.add(CGPoint(x: 23, y: 0)))
    #expect(reader.directions.isEmpty && reader.gesture == nil)
}
@Test func 同じ方向は続けて足さない() {
    var reader = GestureStrokeReader(start: .zero, thresholds: .rightButton)
    _ = reader.add(CGPoint(x: 30, y: 0)); _ = reader.add(CGPoint(x: 60, y: 0))
    #expect(reader.directions == [.right])
}
@Test func 修飾キーは最初の1画だけ遠い() {
    var reader = GestureStrokeReader(start: .zero, thresholds: .modifier)
    #expect(!reader.add(CGPoint(x: 59, y: 0)))
    #expect(reader.add(CGPoint(x: 60, y: 0)))
    #expect(reader.add(CGPoint(x: 60, y: 30)))
    #expect(reader.gesture?.text == "→↓")
}
@Test func マイナスの座標でも向きを取り違えない() {
    var reader = GestureStrokeReader(start: CGPoint(x: -1000, y: -500), thresholds: .rightButton)
    #expect(reader.add(CGPoint(x: -1030, y: -500)))
    #expect(reader.add(CGPoint(x: -1030, y: -530)))
    #expect(reader.directions == [.left, .up])
}
@Test func 五画以上はGestureにならない() {
    var reader = GestureStrokeReader(start: .zero, thresholds: .rightButton)
    for point in [CGPoint(x: 30, y: 0), CGPoint(x: 30, y: 30), CGPoint(x: 0, y: 30), .zero, CGPoint(x: 30, y: 0)] {
        _ = reader.add(point)
    }
    #expect(reader.directions.count == 5 && reader.gesture == nil)
}

// GestureTests.swift
@Test func 空と五画以上と同じ方向の連続は作れない() {
    #expect(Gesture([]) == nil)
    #expect(Gesture([.left, .right, .left, .right, .left]) == nil)
    #expect(Gesture([.left, .left]) == nil)
    #expect(Gesture([.down, .right])?.text == "↓→")
    #expect(Gesture([.down, .right])?.spokenText == "下、右")
}
@Test func 保存して読み戻せ_壊れた並びは読めない() throws {
    let gesture = try #require(Gesture([.down, .right]))
    let data = try JSONEncoder().encode(gesture)
    #expect(try JSONDecoder().decode(Gesture.self, from: data) == gesture)
    let bad = Data(#"{"directions":["left","left"]}"#.utf8)
    #expect(throws: (any Error).self) { try JSONDecoder().decode(Gesture.self, from: bad) }
}
@Test func きっかけの名前() {
    #expect(GestureTrigger.allCases.map(\.label) == ["右ボタン", "⌃", "⌥", "⌘"])
    #expect(GestureTrigger.allCases.map(\.isModifier) == [false, true, true, true])
}
```

- [ ] **Step 2: `swift test --filter Gesture` で失敗を確かめる**（型がない）
- [ ] **Step 3: 上の Interfaces のとおりに実装する**
- [ ] **Step 4: `swift test --filter Gesture` で通るのを確かめる**
- [ ] **Step 5: コミット**（`feat: gesture types and stroke reader`）

### Task A2: きっかけの状態機械

**Files:**
- Create: `Sources/Funpon/Gesture/GestureTracker.swift`
- Test: `Tests/FunponTests/GestureTrackerTests.swift`

**Interfaces — Consumes:** Task A1 の型。

**Interfaces — Produces:**

```swift
public struct GestureTracker: Sendable {
    public static let holdFallback: Duration = .milliseconds(300)

    public enum Modifiers: Equatable, Sendable { case triggerOnly, none, other }

    public enum Input: Equatable, Sendable {
        // 右ボタン
        case rightDown(CGPoint), rightDragged(CGPoint), rightUp(CGPoint)
        case holdElapsed                      // 殻のタイマーが 0.3 秒たったと知らせる
        // 修飾キー
        case modifiers(Modifiers, at: CGPoint)
        case moved(CGPoint)
        case keyDown, mouseDown
        // どちらも
        case pause                            // 監視が止まる直前に殻が送る
    }

    public enum Effect: Equatable, Sendable {
        case startHoldTimer, cancelHoldTimer
        case replayPress                      // 預かった押下を送り直す
        case replayClick                      // 預かった押下と、いまの解放を送り直す
        case progress([GestureDirection])     // ここまで読めた
        case recognized(GestureEvent)         // 離したあと。1〜4 画
        case ended                            // progress を出したあと、一致なしで終わった
    }

    public struct Output: Equatable, Sendable {
        public var swallow: Bool              // このイベントを預かるか（右ボタンだけ true になりうる）
        public var effects: [Effect]
    }

    public init(trigger: GestureTrigger)
    public mutating func handle(_ input: Input) -> Output
}
```

動きは設計 §5.3 のとおり。表にすると:

| きっかけ | 入力 | 状態 | 出力 |
|---|---|---|---|
| 右ボタン | `rightDown` | 待ち | 預かる、`startHoldTimer` |
| 右ボタン | `rightDragged` | 預かり中、1 画増えた | 預かる、最初の 1 画なら `cancelHoldTimer`、`progress` |
| 右ボタン | `rightDragged` | 預かり中、増えない | 預かる |
| 右ボタン | `holdElapsed` | 預かり中、0 画 | `replayPress`、離すまで素通し |
| 右ボタン | `holdElapsed` | それ以外 | 何もしない |
| 右ボタン | `rightUp` | 預かり中、0 画 | 預かる、`cancelHoldTimer`、`replayClick` |
| 右ボタン | `rightUp` | 預かり中、1〜4 画 | 預かる、`recognized` |
| 右ボタン | `rightUp` | 預かり中、5 画以上 | 預かる、`ended` |
| 右ボタン | `rightDragged` / `rightUp` | 素通し中、待ち | 預からない（`rightUp` で待ちに戻る） |
| 右ボタン | `pause` | 預かり中 | `cancelHoldTimer`、`replayPress`、`progress` を出していれば `ended`、待ちに戻る |
| 修飾キー | `modifiers(.triggerOnly)` | 待ち | 読み始める |
| 修飾キー | `moved` | 読み中、1 画増えた | `progress` |
| 修飾キー | `keyDown` / `mouseDown` / `modifiers(.other)` | 読み中 | 取り消す。`progress` を出していれば `ended`。`modifiers(.none)` まで読み直さない |
| 修飾キー | `modifiers(.none)` | 読み中、1〜4 画 | `recognized` |
| 修飾キー | `modifiers(.none)` | 読み中、0 画 | 何もしない |
| 修飾キー | `modifiers(.none)` | 読み中、5 画以上 | `ended` |
| 修飾キー | `pause` | 読み中 | `progress` を出していれば `ended`、待ちに戻る |

修飾キーは、どの入力でも `swallow` は false。きっかけが修飾キーのとき、右ボタンの入力は `swallow: false`、効果なし。逆も同じ。

- [ ] **Step 1: 失敗するテストを書く。** 上の表の行ごとに 1 つ。値を縛るものを必ず入れる:

```swift
@Test func 動かさずに離すと右クリックを送り直す() {
    var tracker = GestureTracker(trigger: .rightButton)
    #expect(tracker.handle(.rightDown(.zero)) == .init(swallow: true, effects: [.startHoldTimer]))
    #expect(tracker.handle(.rightUp(.zero)) == .init(swallow: true, effects: [.cancelHoldTimer, .replayClick]))
}
@Test func 動かしたら離したあとに知らせ_右クリックは送り直さない() {
    var tracker = GestureTracker(trigger: .rightButton)
    _ = tracker.handle(.rightDown(CGPoint(x: 100, y: 100)))
    #expect(tracker.handle(.rightDragged(CGPoint(x: 100, y: 130)))
        == .init(swallow: true, effects: [.cancelHoldTimer, .progress([.down])]))
    let out = tracker.handle(.rightUp(CGPoint(x: 100, y: 130)))
    let event = GestureEvent(gesture: Gesture([.down])!, start: CGPoint(x: 100, y: 100), end: CGPoint(x: 100, y: 130))
    #expect(out == .init(swallow: true, effects: [.recognized(event)]))
}
@Test func 長押しで押下を送り直し_離すまで素通し() {
    var tracker = GestureTracker(trigger: .rightButton)
    _ = tracker.handle(.rightDown(.zero))
    #expect(tracker.handle(.holdElapsed) == .init(swallow: false, effects: [.replayPress]))
    #expect(tracker.handle(.rightDragged(CGPoint(x: 50, y: 0))) == .init(swallow: false, effects: []))
    #expect(tracker.handle(.rightUp(CGPoint(x: 50, y: 0))) == .init(swallow: false, effects: []))
    #expect(tracker.handle(.rightDown(.zero)).swallow)   // 次の押下はまた預かる
}
@Test func 動かしたあとの長押しは何もしない() { /* rightDown, rightDragged(1 画), holdElapsed → effects: [] */ }
@Test func 預かっている最中に止められたら押下を送り直す() {
    var tracker = GestureTracker(trigger: .rightButton)
    _ = tracker.handle(.rightDown(.zero))
    #expect(tracker.handle(.pause).effects == [.cancelHoldTimer, .replayPress])
    #expect(tracker.handle(.rightUp(.zero)) == .init(swallow: false, effects: []))
}
@Test func 動きの途中で止められたら押下を送り直し_表示を消す() { /* rightDown, rightDragged(1 画), pause → [.cancelHoldTimer, .replayPress, .ended] */ }
@Test func 五画以上は知らせず終わる() { /* … rightUp → effects: [.ended] */ }
@Test func 修飾キーは離したあとに知らせ_何も預からない() {
    var tracker = GestureTracker(trigger: .control)
    #expect(tracker.handle(.modifiers(.triggerOnly, at: .zero)) == .init(swallow: false, effects: []))
    #expect(tracker.handle(.moved(CGPoint(x: 60, y: 0))) == .init(swallow: false, effects: [.progress([.right])]))
    let event = GestureEvent(gesture: Gesture([.right])!, start: .zero, end: CGPoint(x: 60, y: 0))
    #expect(tracker.handle(.modifiers(.none, at: CGPoint(x: 60, y: 0))) == .init(swallow: false, effects: [.recognized(event)]))
}
@Test(arguments: [GestureTracker.Input.keyDown, .mouseDown, .modifiers(.other, at: .zero)])
func キーやクリックやほかの修飾キーで取り消し_離すまで読み直さない(cancel: GestureTracker.Input) {
    var tracker = GestureTracker(trigger: .control)
    _ = tracker.handle(.modifiers(.triggerOnly, at: .zero))
    _ = tracker.handle(.moved(CGPoint(x: 60, y: 0)))
    #expect(tracker.handle(cancel).effects == [.ended])
    #expect(tracker.handle(.modifiers(.triggerOnly, at: .zero)).effects.isEmpty)
    #expect(tracker.handle(.moved(CGPoint(x: 200, y: 0))).effects.isEmpty)
    #expect(tracker.handle(.modifiers(.none, at: .zero)).effects.isEmpty)
}
@Test func 揺れだけなら何も知らせない() { /* triggerOnly, moved(59pt), none → effects: [] */ }
@Test func きっかけが修飾キーのとき右ボタンは預からない() { /* control の tracker に rightDown → swallow false, effects [] */ }
```

- [ ] **Step 2: `swift test --filter GestureTracker` で失敗を確かめる**
- [ ] **Step 3: 実装する**
- [ ] **Step 4: `swift test --filter GestureTracker` で通るのを確かめる**
- [ ] **Step 5: コミット**（`feat: gesture trigger state machine`）

### Task A3: 文言と設定の部品

先に `design-system.md` の「一覧の行」（`KeyChip`）、「設定ウインドウのタブ」、「文言」、「変更の手順」を読む。

**Files:**
- Create: `Sources/Funpon/Gesture/GestureText.swift`、`GestureChip.swift`、`GestureRecorder.swift`、`GestureTriggerPicker.swift`
- Modify: `Sources/Funpon/Catalog.swift`（見本と `#Preview`）、`Tests/FunponTests/SnapshotTests.swift`
- Test: `Tests/FunponTests/GestureRecorderTests.swift`、`Tests/FunponTests/GestureTextTests.swift`

**Interfaces — Produces:**

```swift
public enum GestureText {
    /// 「この動きは「〇〇」で使っています。別の動きを選んでください。」
    public static func duplicate(label: String) -> String
    /// 「右クリックメニューは、ボタンを離したときか、0.3 秒押し続けたときに出ます」
    public static let rightButtonNote: String
    /// 途中の HUD。actionName があれば「↓→ 右半分」、なければ「↓→」。
    public static func progress(_ directions: [GestureDirection], actionName: String?) -> String
}

/// 動きを KeyChip と同じ見た目で出す。VoiceOver は「動き 下、右」。
public struct GestureChip: View { public init(_ gesture: Gesture) }

/// 記録欄の編集の中身。入力 1 つごとに呼ぶ純粋なロジック。
public struct GestureDraft: Equatable, Sendable {
    public private(set) var directions: [GestureDirection]
    public init(_ gesture: Gesture?)
    public mutating func append(_ direction: GestureDirection)  // 直前と同じ方向と、5 画目は足さない
    public mutating func removeLast()
    public var gesture: Gesture?
}

public struct GestureRecorder: View {
    public enum Display: Equatable {
        case empty                            // 「動きを記録」
        case recorded(Gesture)
        case recording([GestureDirection])    // 空なら「動かすか、矢印キーを押す」
        case rejected(String)
    }
    /// 表示だけ。スナップショットはこれを撮る。
    public struct Field: View { public init(_ display: Display) }

    /// - validate: 入れてよければ nil。断るなら理由（`GestureText.duplicate` など）。
    /// - onRecordingChange: 記録を始めたら true、終えたら false。アプリはこれで監視を止める。
    public init(
        gesture: Binding<Gesture?>,
        validate: @escaping (Gesture) -> String?,
        onRecordingChange: @escaping (Bool) -> Void
    )
}

public struct GestureTriggerPicker: View {
    /// ラベルは「きっかけ」。右ボタンを選んでいるあいだ、下に GestureText.rightButtonNote を補足の書式で出す。
    public init(selection: Binding<GestureTrigger>)
}
```

記録欄の操作（設計 §5.5）: 押すと記録中。矢印キーで 1 画足す。欄の上で左ボタンを押したまま動かすと、`GestureStrokeReader`（`.rightButton` のしきい値）で読んで足す。⌫ で 1 画消す。⏎ か欄の外を押すと確定（`validate` が理由を返したら `.rejected` を出して、値は変えない）。esc でやめる。記録済みのとき、× で消す。入力は窓の中の `NSEvent`（ローカルの監視）で取る。tap には依存しない。

- [ ] **Step 1: 失敗するテストを書く**

```swift
@Test func 重複を断る文言() {
    #expect(GestureText.duplicate(label: "左半分") == "この動きは「左半分」で使っています。別の動きを選んでください。")
}
@Test func 途中の表示は動きと当たっているアクションの名前() {
    #expect(GestureText.progress([.down, .right], actionName: "右半分") == "↓→ 右半分")
    #expect(GestureText.progress([.down, .right], actionName: nil) == "↓→")
}
@Test func 下書きは同じ方向の連続と五画目を足さない() {
    var draft = GestureDraft(nil)
    draft.append(.left); draft.append(.left)
    #expect(draft.directions == [.left])
    [.up, .right, .down, .left].forEach { draft.append($0) }
    #expect(draft.directions == [.left, .up, .right, .down])
    draft.removeLast()
    #expect(draft.gesture?.text == "←↑→")
    #expect(GestureDraft(nil).gesture == nil)
}
```

- [ ] **Step 2: `swift test --filter Gesture` で失敗を確かめる**
- [ ] **Step 3: 実装する。** 寸法は `Metrics.KeyChip` を使い、新しい値は `Metrics` に足す。
- [ ] **Step 4: 見本とスナップショットを足す。** `Catalog.GestureChips`（「↓」「↓→」「←↑→↓」）、`Catalog.GestureRecorderFields`（`Display` の 4 状態を縦に）、`Catalog.GestureTriggerPickers`（右ボタンと ⌃）。`SnapshotTests` に `動きのチップ`（`cases`）、`動きの記録欄`（`Appearance.allCases`）、`きっかけを選ぶ欄`（`Appearance.allCases`）。`SNAPSHOT_TESTING_RECORD=all swift test --filter SnapshotTests` で撮り、増えた画像を目で見て確かめる。既存の画像に差分が出ていないことも確かめる（`git status` で、増えたファイルだけ）。
- [ ] **Step 5: `swift test` がすべて通るのを確かめる**
- [ ] **Step 6: コミット**（`feat: gesture settings parts`）

### Task A4: 監視（`FunponGesture`）

**Files:**
- Modify: `Package.swift`（product `FunponGesture` と target `FunponGesture`（`dependencies: ["Funpon"]`）、テスト target の依存に `FunponGesture` を足す）
- Create: `Sources/FunponGesture/GestureMonitor.swift`、`Sources/FunponGesture/GesturePauseReasons.swift`
- Test: `Tests/FunponTests/GesturePauseReasonsTests.swift`、`Tests/FunponTests/GestureMonitorPlanTests.swift`

**Interfaces — Consumes:** `GestureTracker`、`GestureTrigger`、`GestureEvent`、`GestureDirection`。

**Interfaces — Produces:**

```swift
public struct GesturePauseReason: Hashable, Sendable, ExpressibleByStringLiteral {
    public init(stringLiteral value: String)
}

struct GesturePauseReasons {                  // internal。テストから見る
    mutating func insert(_ reason: GesturePauseReason) -> Bool   // 止まっていなかったのが止まったら true
    mutating func remove(_ reason: GesturePauseReason) -> Bool   // 止まっていたのが動けるようになったら true
    var isPaused: Bool { get }
}

@MainActor
public final class GestureMonitor {
    public enum StartError: Error, Equatable { case tapUnavailable }

    /// 送り直したイベントに付ける印（eventSourceUserData）。すべての funpon の tap が素通しにする。
    public static let replayMarker: Int64 = 0x66756E706F6E  // "funpon"

    public var onProgress: (@MainActor ([GestureDirection]) -> Void)?
    public var onGesture: (@MainActor (GestureEvent) -> Void)?
    public var onEnded: (@MainActor () -> Void)?
    /// tap が死んで、再開もできなかった（権限を外された）。監視は自分で止まったあとに呼ぶ。
    public var onStopped: (@MainActor () -> Void)?

    public init()
    public private(set) var isRunning: Bool
    /// 動いていたら、止めてから始め直す。権限は聞かない。tap を作れなければ投げる。
    public func start(trigger: GestureTrigger, excludedBundleIDs: Set<String>) throws(StartError)
    public func stop()
    public func pause(_ reason: GesturePauseReason)
    public func resume(_ reason: GesturePauseReason)

    // internal。テストから見る
    static func eventTypes(for trigger: GestureTrigger) -> [CGEventType]
    static func tapOptions(for trigger: GestureTrigger) -> CGEventTapOptions
    static func modifiers(from flags: CGEventFlags, trigger: GestureTrigger) -> GestureTracker.Modifiers
}
```

決まり（設計 §5.4）:

- `eventTypes`: 右ボタンは `rightMouseDown`、`rightMouseUp`、`rightMouseDragged`。修飾キーは `flagsChanged`、`keyDown`、`mouseMoved`、`leftMouseDown`、`rightMouseDown`、`otherMouseDown`。
- `tapOptions`: 右ボタンは `.defaultTap`。修飾キーは `.listenOnly`。**Task 0 の結果が「`listenOnly` だけが入力監視を求める」なら、修飾キーも `.defaultTap` にし、コールバックは必ずイベントをそのまま返す。**
- `modifiers(from:trigger:)`: ⌃ ⌥ ⇧ ⌘ のうち、きっかけだけが立っていれば `.triggerOnly`、どれも立っていなければ `.none`、それ以外は `.other`。
- tap は `.cgSessionEventTap`、`.headInsertEventTap`。
- コールバックの最初に、`tapDisabledByTimeout` / `tapDisabledByUserInput` なら再開する。再開しても `CGEvent.tapIsEnabled` が false なら、預かっているものを送り直して止まり、`onStopped` を呼ぶ。
- 印（`replayMarker`）のあるイベントは、何もせず返す。
- 送り直しは、預かった押下の `CGEvent`（`copy()`）に印を付けて `.cgSessionEventTap` へ post する。`replayClick` は、押下のあとに、いまの解放の写しを同じように post する。
- `startHoldTimer` は `GestureTracker.holdFallback` 後に `.holdElapsed` を入れる。`cancelHoldTimer` と `stop` と `pause` で取り消す。
- 除外: `NSWorkspace.didActivateApplicationNotification` で前面のアプリの bundle identifier を覚えておく（`start` のときにも読む）。きっかけが始まる入力（`rightDown`、`modifiers(.triggerOnly)`）が来たとき、それが一覧にあれば tracker に渡さず、そのまま返す。
- `pause`: 理由を足す。止まっていなかったのなら、tracker に `.pause` を入れて効果を実行し、`CGEvent.tapEnable(tap:enable:false)`。`resume`: 理由を引く。空になったら tap を有効に戻す。`start` の前に `pause` されていても効く（始めたときに無効のまま）。
- コールバックは main を待たない。main の実行ループで回すなら、コールバックの中で同期の IPC（AX、`NSWorkspace` への問い合わせ）をしない。`onProgress` などの呼び出しは、コールバックを返したあとに回す（`DispatchQueue.main.async`）。

- [ ] **Step 1: 失敗するテストを書く**

```swift
@Test func 理由が一つでも残っていれば止まっている() {
    var reasons = GesturePauseReasons()
    #expect(reasons.insert("a"))          // 止まった
    #expect(!reasons.insert("b"))         // もう止まっている
    #expect(!reasons.remove("a"))         // まだ b が残る
    #expect(reasons.isPaused)
    #expect(reasons.remove("b"))          // 動けるようになった
    #expect(!reasons.remove("b"))         // ない理由を引いても変わらない
}
@Test func 右ボタンは預かれるtapで右ボタンだけを見る() {
    #expect(GestureMonitor.eventTypes(for: .rightButton) == [.rightMouseDown, .rightMouseUp, .rightMouseDragged])
    #expect(GestureMonitor.tapOptions(for: .rightButton) == .defaultTap)
}
@Test func 修飾キーはきっかけだけが立っているときだけ読み始める() {
    #expect(GestureMonitor.modifiers(from: [.maskControl], trigger: .control) == .triggerOnly)
    #expect(GestureMonitor.modifiers(from: [.maskControl, .maskAlternate], trigger: .control) == .other)
    #expect(GestureMonitor.modifiers(from: [.maskAlternate], trigger: .control) == .other)
    #expect(GestureMonitor.modifiers(from: [], trigger: .control) == .none)
    #expect(GestureMonitor.modifiers(from: [.maskControl, .maskNonCoalesced], trigger: .control) == .triggerOnly)
}
```

- [ ] **Step 2: `swift test --filter Gesture` で失敗を確かめる**
- [ ] **Step 3: 実装する**
- [ ] **Step 4: `swift test` がすべて通るのを確かめる**
- [ ] **Step 5: コミット**（`feat: gesture monitor (FunponGesture)`）

tap そのものは `swift test` では動かせない。実機での確かめは Task B7 で行う。

### Task A5: 決まりを書き、PR を作る

**Files:**
- Modify: `.claude/skills/funpon/design-system.md`、`.claude/skills/funpon/SKILL.md`（部品の一覧に足す）、`README.md`（product が 2 つになったこと）

- [ ] **Step 1: `design-system.md` に節「ジェスチャー」を足す。** 中身は設計 §5.6 の 8 項目（設定タブ、初期値はオフ、右ボタンの注意書き、重複の断り方、失敗の知らせ方、動きの途中の表示、キーでも同じことができること、2 つのアプリが同じきっかけを持つとき）。これに加えて、監視は権限を聞かないこと、止める口は理由ごとに重ねること、送り直しの印、`FunponGesture` は使うアプリだけが取り込むこと、しきい値と 0.3 秒の値。
- [ ] **Step 2: 既存の節を直す。**
  - 「設定ウインドウのタブ」: 並びを「一般、ショートカット、ジェスチャー、アプリ固有、権限」にし、アイコン `hand.draw`、持たないアプリでは出さないことを足す。
  - 「失敗の知らせ方」: グローバルなショートカットの行に、ジェスチャーを足す（一致した動きで何もできなかったら HUD。一致しなければ黙る）。キーの言い方（「もう一度押してください」）が入っている失敗の文言は、動きにも通じる言い方を決めて書く。
  - 「意図した違い」: 設定タブの幅に、tatami のジェスチャー 520 を足す。
  - 「既知のずれ」: fuda はジェスチャーをまだ持たないこと、アプリをまたいだ重複の確認がないこと。
- [ ] **Step 3: `swift test` がすべて通るのを確かめる**
- [ ] **Step 4: コミット**（`docs: gesture rules`）
- [ ] **Step 5: 利用者に確かめてから、push して PR を作る。** PR には、増えたスナップショットの画像を載せる。マージと `v0.5.0` のタグは利用者が行うか、確かめてから行う。

---

## Part B: tatami（ブランチ `feat/mouse-gesture`）

### 手元の funpon を参照する（タグを待たずに進めるとき）

funpon の `v0.5.0` がまだなら、`Tatami.xcodeproj` のパッケージ参照を手元の funpon（`../funpon`）に向けた**単独のコミット**（`chore(dev): local funpon — drop before PR`）を最初に置き、ターゲット Tatami に product `FunponGesture` を足す。タグが打たれたら、そのコミットを、`minimumVersion = 0.5.0` にして `FunponGesture` を足すコミットに置き換える（Task B7）。パス参照を残したまま PR を作らない。

### ファイルの割り当て

| ファイル | 受け持ち |
|---|---|
| `Tatami/Model/GestureBinding.swift` | `GestureBinding`、`GestureAction` |
| `Tatami/App/GestureStore.swift` | 行の保存、引き当て、重複の確認 |
| `Tatami/App/GestureSettings.swift` | オン・オフ、きっかけ、使わないアプリ |
| `Tatami/App/GestureCoordinator.swift` | 監視の始め方と止め方、アクションの実行、途中の HUD |
| `Tatami/App/Settings/GesturesPane.swift` | 設定タブ |
| 既存: `WindowService.swift`、`AccessibilityWindowService.swift`、`SnapEngine.swift`、`SettingsPane.swift`、`SettingsWindowController.swift`、`AppModel.swift`、`README.md` | 口を足す、つなぐ |

### Task B1: 行の型と保存

**Files:**
- Create: `Tatami/Model/GestureBinding.swift`、`Tatami/App/GestureStore.swift`、`Tatami/App/GestureSettings.swift`
- Test: `TatamiTests/GestureStoreTests.swift`、`TatamiTests/GestureSettingsTests.swift`

**Interfaces — Consumes:** `Funpon.Gesture`、`Funpon.GestureTrigger`、`Funpon.GestureText`、`LayoutSet`、`SnapCommand`。

**Interfaces — Produces:**

```swift
enum GestureAction: Hashable, Sendable {
    case picker
    case command(SnapCommand)
    case layoutSet(UUID)
}
// 保存の形: {"kind":"picker"} / {"kind":"command","command":"cycleLeft"} / {"kind":"layoutSet","id":"<UUID>"}

struct GestureBinding: Identifiable, Equatable, Sendable, Codable {
    var id: UUID
    var gesture: Gesture?
    var action: GestureAction?
    init(id: UUID = UUID(), gesture: Gesture? = nil, action: GestureAction? = nil)
    // デコード: gesture と action は、読めなければ nil にする（行は残す）。id が読めない行だけ捨てる。
}

@MainActor @Observable
final class GestureStore {
    static let key = "gestures.v1"
    static let corruptKey = "gestures.v1.corrupt"
    init(defaults: UserDefaults = .standard)
    private(set) var bindings: [GestureBinding]
    @ObservationIgnored var onChange: (([GestureBinding]) -> Void)?
    func add(_ binding: GestureBinding)
    func update(_ binding: GestureBinding)       // id が一致する行を置き換える
    func remove(id: UUID)

    /// gesture に割り当てたアクション。動きが一致し、アクションがあり、指すセットが sets にある、最初の行。
    func action(for gesture: Gesture, sets: [LayoutSet]) -> GestureAction?
    /// id の行に gesture を入れてよければ nil。ほかの行で使っていれば GestureText.duplicate(label:)。
    /// ラベルは、その行のアクションの名前。アクションがなければ「アクションを選んでいない行」。
    func validate(_ gesture: Gesture, for id: UUID, sets: [LayoutSet]) -> String?
}

extension GestureAction {
    /// 「ピッカーを開く」/ SnapCommand.title / セットの名前。セットがなければ nil。
    func label(sets: [LayoutSet]) -> String?
}

@MainActor @Observable
final class GestureSettings {
    static let enabledKey = "gestures.enabled"           // Bool、初期値 false
    static let triggerKey = "gestures.trigger"           // GestureTrigger.rawValue、初期値 rightButton
    static let excludedAppsKey = "gestures.excludedApps" // [String]
    init(defaults: UserDefaults = .standard)
    var isEnabled: Bool
    var trigger: GestureTrigger
    private(set) var excludedApps: [String]
    func exclude(_ bundleIdentifier: String)             // すでにあれば足さない
    func include(_ bundleIdentifier: String)
    @ObservationIgnored var onChange: (() -> Void)?      // どれかが変わるたび
}
```

`GestureStore` は `LayoutSetStore` と同じ作りにする（読み込めない JSON は `corruptKey` に退避して空で起動。退避したデータは上書きしない）。

- [ ] **Step 1: 失敗するテストを書く。** `LayoutSetStoreTests` と同じく、テストごとの `UserDefaults(suiteName:)` を使う。

```swift
@Test func 保存して読み戻せる() {
    let store = GestureStore(defaults: defaults)
    let binding = GestureBinding(gesture: Gesture([.down, .right]), action: .command(.cycleRight))
    store.add(binding)
    #expect(GestureStore(defaults: defaults).bindings == [binding])
}
@Test func 読めないデータは退避して空で起動する() {
    defaults.set(Data("not json".utf8), forKey: GestureStore.key)
    #expect(GestureStore(defaults: defaults).bindings.isEmpty)
    #expect(defaults.data(forKey: GestureStore.corruptKey) == Data("not json".utf8))
}
@Test func 知らないコマンドの行は_アクションなしで残り_ほかの行は読める() {
    let id1 = UUID(), id2 = UUID()
    let json = """
    [{"id":"\(id1)","gesture":{"directions":["left"]},"action":{"kind":"command","command":"noSuchCommand"}},
     {"id":"\(id2)","gesture":{"directions":["up"]},"action":{"kind":"picker"}}]
    """
    defaults.set(Data(json.utf8), forKey: GestureStore.key)
    let store = GestureStore(defaults: defaults)
    #expect(store.bindings.map(\.id) == [id1, id2])
    #expect(store.bindings[0].action == nil && store.bindings[0].gesture == Gesture([.left]))
    #expect(store.bindings[1].action == .picker)
    #expect(defaults.data(forKey: GestureStore.corruptKey) == nil)
}
@Test func 消されたセットを指す行は何もせず_戻れば効く() {
    let set = LayoutSet(name: "連絡")
    let store = GestureStore(defaults: defaults)
    let gesture = Gesture([.down, .up])!
    store.add(GestureBinding(gesture: gesture, action: .layoutSet(set.id)))
    #expect(store.action(for: gesture, sets: []) == nil)
    #expect(store.bindings.count == 1)
    #expect(store.action(for: gesture, sets: [set]) == .layoutSet(set.id))
}
@Test func 同じ動きの行が二つあれば先の行だけが効く() {
    let store = GestureStore(defaults: defaults)
    let gesture = Gesture([.left])!
    store.add(GestureBinding(gesture: gesture, action: .command(.cycleLeft)))
    store.add(GestureBinding(gesture: gesture, action: .command(.maximize)))
    #expect(store.action(for: gesture, sets: []) == .command(.cycleLeft))
}
@Test func ほかの行で使っている動きは断り_同じ行への入れ直しは通す() {
    let store = GestureStore(defaults: defaults)
    let a = GestureBinding(gesture: Gesture([.left]), action: .command(.cycleLeft))
    let b = GestureBinding()
    store.add(a); store.add(b)
    #expect(store.validate(Gesture([.left])!, for: b.id, sets: [])
        == "この動きは「左半分 → 左 1/3 → 左 2/3」で使っています。別の動きを選んでください。")
    #expect(store.validate(Gesture([.left])!, for: a.id, sets: []) == nil)
    #expect(store.validate(Gesture([.left, .down])!, for: b.id, sets: []) == nil)   // 「←」と「←↓」は両立
}
@Test func アクションの名前() {
    let set = LayoutSet(name: "連絡")
    #expect(GestureAction.picker.label(sets: []) == "ピッカーを開く")
    #expect(GestureAction.command(.maximize).label(sets: []) == SnapCommand.maximize.title)
    #expect(GestureAction.layoutSet(set.id).label(sets: [set]) == "連絡")
    #expect(GestureAction.layoutSet(set.id).label(sets: []) == nil)
}

// GestureSettingsTests.swift
@Test func 初期値はオフで右ボタン() {
    let settings = GestureSettings(defaults: defaults)
    #expect(!settings.isEnabled && settings.trigger == .rightButton && settings.excludedApps.isEmpty)
}
@Test func 変えると保存し_知らせる() {
    let settings = GestureSettings(defaults: defaults)
    var changes = 0
    settings.onChange = { changes += 1 }
    settings.isEnabled = true; settings.trigger = .control
    settings.exclude("org.blender"); settings.exclude("org.blender")
    #expect(changes == 3)
    let reloaded = GestureSettings(defaults: defaults)
    #expect(reloaded.isEnabled && reloaded.trigger == .control && reloaded.excludedApps == ["org.blender"])
}
```

- [ ] **Step 2: `-only-testing:TatamiTests/GestureStoreTests -only-testing:TatamiTests/GestureSettingsTests` で失敗を確かめる**
- [ ] **Step 3: 実装する**
- [ ] **Step 4: 同じコマンドで通るのを確かめる**
- [ ] **Step 5: コミット**（`feat: gesture bindings and settings storage`）

### Task B2: 位置から窓を引き、その窓にコマンドを当てる

**Files:**
- Modify: `Tatami/System/WindowService.swift`、`Tatami/System/AccessibilityWindowService.swift`、`Tatami/Engine/SnapEngine.swift`、`TatamiTests/Fakes/FakeWindowService.swift`
- Test: `TatamiTests/SnapEngineTests.swift`（足す）

**Interfaces — Produces:**

```swift
// WindowServiceError に足す
case noWindowAtPoint

// WindowService に足す
/// AX 座標（左上原点。CGEvent の location と同じ）の点の下にある窓。なければ noWindowAtPoint。
func window(at point: CGPoint) throws -> WindowHandle
/// 窓の持ち主のプロセス。
func processIdentifier(of window: WindowHandle) throws -> pid_t

// SnapFailure に足す
case ownWindow          // 対象が tatami 自身の窓

// SnapEngine
init(..., ownProcessIdentifier: pid_t = ProcessInfo.processInfo.processIdentifier)   // 既存の引数のあとに足す
/// point の下の窓に command を当てる。成功は nil。失敗は onFailure にも渡す。
@discardableResult
func perform(_ command: SnapCommand, atPoint point: CGPoint) -> SnapFailure?
```

- `AccessibilityWindowService.window(at:)`: `AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), x, y, &element)` で要素を取り、`kAXWindowAttribute` を読む。要素の役割が `kAXWindowRole` なら、その要素自身。取れなければ `noWindowAtPoint`。取った窓に `AXUIElementSetMessagingTimeout` を既存と同じ値で付ける。`processIdentifier(of:)` は既存の private な `pid(of:)` を出す。
- `SnapEngine.perform(_:atPoint:)`: 権限 → `window(at:)` → 持ち主が `ownProcessIdentifier` なら `.ownWindow` → 既存の `perform(_:)` と同じ流れ（`frame(of:)`、`CycleResolver`、`placer.place`、`memory` の更新）。`perform(_:)` と共通の部分は 1 つの private な関数にまとめる。窓を raise も activate もしない。
- `SnapFailure.hudMessage`: `noWindowAtPoint` は `.window(.noWindowAtPoint)` ではなく `.noTargetWindow` にして返す（文言「対象のウィンドウがありません」）。`.ownWindow` の文言は、funpon の PR（Task A5）で決めた言い方に合わせる。
- `FakeWindowService` に足すもの: `var windowAtPointError: WindowServiceError?`（nil なら成功）、`var pointWindow: WindowHandle?`（`window(at:)` が返す窓。nil なら `window`）、`private(set) var windowAtPointCalls: [CGPoint]`、`var processIdentifier: pid_t = 1`。

- [ ] **Step 1: 失敗するテストを書く**

```swift
@Test func 位置の下の窓に当て_前面には出さない() {
    let engine = makeEngine()
    let point = CGPoint(x: -300, y: 40)            // 主画面の左の副画面でも、点はそのまま渡す
    #expect(engine.perform(.maximize, atPoint: point) == nil)
    #expect(windows.windowAtPointCalls == [point])
    #expect(windows.setFrameCalls == [visibleAX])
    #expect(windows.raiseCalls.isEmpty && windows.activateCalls.isEmpty)
}
@Test func 下に窓がなければ対象なしで知らせる() {
    var failures: [SnapFailure] = []
    let engine = makeEngine { failures.append($0) }
    windows.windowAtPointError = .noWindowAtPoint
    #expect(engine.perform(.maximize, atPoint: .zero) == .noTargetWindow)
    #expect(failures == [.noTargetWindow])
    #expect(windows.setFrameCalls.isEmpty)
}
@Test func 自分の窓は動かさない() {
    let engine = SnapEngine(windowService: windows, screens: screens, permission: permission,
                            onFailure: { _ in }, ownProcessIdentifier: 1)
    #expect(engine.perform(.maximize, atPoint: .zero) == .ownWindow)
    #expect(windows.setFrameCalls.isEmpty)
}
@Test func 位置で当てた巡回コマンドも半分_1_3_2_3と進む() {
    let engine = makeEngine()
    (0..<3).forEach { _ in engine.perform(.cycleRight, atPoint: .zero) }
    #expect(windows.setFrameCalls.map(\.width) == [960, 640, 1280])
}
@Test func 権限がなければ位置でも動かさない() { /* permission を未許可に → .notTrusted、setFrameCalls は空 */ }
```

`makeEngine` は `ownProcessIdentifier: 999` を渡すように直す（`FakeWindowService.processIdentifier` の初期値 1 と重ならないように）。

- [ ] **Step 2: `-only-testing:TatamiTests/SnapEngineTests` で失敗を確かめる**
- [ ] **Step 3: 実装する**
- [ ] **Step 4: tatami のテストがすべて通るのを確かめる**（`WindowService` を満たす型がほかにないかも、ビルドで確かめる）
- [ ] **Step 5: コミット**（`feat: snap the window under a point`）

### Task B3: 監視とアクションをつなぐ

**Files:**
- Create: `Tatami/App/GestureCoordinator.swift`
- Modify: `Tatami/App/AppModel.swift`
- Test: `TatamiTests/GestureCoordinatorTests.swift`

**Interfaces — Consumes:** `FunponGesture.GestureMonitor`、`GestureStore`、`GestureSettings`、`SnapEngine.perform(_:atPoint:)`、`TrustStatus.isTrusted`、`HUD`。

**Interfaces — Produces:**

```swift
@MainActor
protocol GestureMonitoring: AnyObject {       // GestureMonitor をテストで差し替えるため。GestureMonitor を extension で適合させる
    var onProgress: (@MainActor ([GestureDirection]) -> Void)? { get set }
    var onGesture: (@MainActor (GestureEvent) -> Void)? { get set }
    var onEnded: (@MainActor () -> Void)? { get set }
    var onStopped: (@MainActor () -> Void)? { get set }
    var isRunning: Bool { get }
    func start(trigger: GestureTrigger, excludedBundleIDs: Set<String>) throws(GestureMonitor.StartError)
    func stop()
    func pause(_ reason: GesturePauseReason)
    func resume(_ reason: GesturePauseReason)
}

@MainActor @Observable
final class GestureCoordinator {
    static let applyingSet: GesturePauseReason = "applyingSet"
    static let recording: GesturePauseReason = "recording"

    struct Actions {
        var snap: @MainActor (SnapCommand, CGPoint) -> Void
        var applySet: @MainActor (LayoutSet) -> Void
        var openPicker: @MainActor () -> Void
    }

    init(monitor: any GestureMonitoring, store: GestureStore, settings: GestureSettings,
         layoutSets: LayoutSetStore, hud: HUD, isTrusted: @escaping @MainActor () -> Bool, actions: Actions)

    /// tap を作れなかった。設定タブが注意書きを出す。
    private(set) var tapUnavailable: Bool
    /// 設定と権限に合わせて、監視を始めるか止めるかを決め直す。設定が変わったとき、権限が変わったときに呼ぶ。
    func refresh()
    func pause(_ reason: GesturePauseReason)
    func resume(_ reason: GesturePauseReason)
}
```

- 動く条件: `settings.isEnabled && isTrusted()`。満たせば `monitor.start(trigger:excludedBundleIDs:)`（きっかけか除外が変わったときも始め直す）。満たさなければ `monitor.stop()`。`start` が投げたら `tapUnavailable = true`、成功したら false。
- `onProgress`: `hud.showProgress(GestureText.progress(directions, actionName:))`。`actionName` は、`Gesture(directions)` が作れて、`store.action(for:sets:)` があれば、その `label(sets:)`。
- `onGesture`: 途中の HUD を消す → `store.action(for:sets:)` → `.command` は `actions.snap(command, event.start)`、`.layoutSet` は `layoutSets.set(id:)` を引いて `actions.applySet`、`.picker` は `actions.openPicker()`。一致がなければ何もしない。
- `onEnded`: 途中の HUD を消す。
- `onStopped`: `refresh()`（権限が外れていれば止まったままになる）。
- HUD を消すのは、自分が出した途中の表示だけ（`HUD.Presentation` を覚えておき、`hud.hide(_:)`）。

`AppModel` でのつなぎ（`start()` の、テストホストの分岐のあと）:

- `gestureStore`、`gestureSettings`、`gestures`（`GestureCoordinator`）をプロパティに足す。
- `actions.snap`: `runner.isRunning` なら `hud.show(ShortcutBlock.busy.hudMessage, style: .failure)`。そうでなければ `engine.perform(command, atPoint: point)`（失敗の HUD は engine の `onFailure` が出す）。
- `gestureSettings.onChange` と、`trust.isTrusted` の変化（`withObservationTracking` で見張り直す）で `gestures.refresh()`。起動時にも 1 回。
- `apply(_ set:)`: `Task` の中で `runner.apply` の前に `gestures.pause(GestureCoordinator.applyingSet)`、`defer` で `resume`。

- [ ] **Step 1: 失敗するテストを書く。** `FakeGestureMonitor`（`TatamiTests/Fakes/FakeGestureMonitor.swift`。`startCalls: [(GestureTrigger, Set<String>)]`、`stopCount`、`pauseCalls`、`resumeCalls`、`startError: GestureMonitor.StartError?`）を作る。

```swift
@Test func オンで権限があるときだけ始める() {
    settings.isEnabled = false; trusted = true; coordinator.refresh()
    #expect(monitor.startCalls.isEmpty)
    settings.isEnabled = true; trusted = false; coordinator.refresh()
    #expect(monitor.startCalls.isEmpty)
    trusted = true; coordinator.refresh()
    #expect(monitor.startCalls.count == 1 && monitor.startCalls[0].0 == .rightButton)
}
@Test func 権限が外れたら止める() { /* 始めたあと trusted = false; refresh → stopCount == 1 */ }
@Test func きっかけや除外が変わったら始め直す() {
    /* 始めたあと settings.trigger = .control; settings.exclude("org.blender"); refresh
       → 最後の startCalls == (.control, ["org.blender"]) */
}
@Test func tapを作れなければ知らせる() {
    monitor.startError = .tapUnavailable
    settings.isEnabled = true; trusted = true; coordinator.refresh()
    #expect(coordinator.tapUnavailable)
}
@Test func コマンドは押した位置で実行する() {
    store.add(GestureBinding(gesture: Gesture([.left]), action: .command(.cycleLeft)))
    monitor.onGesture?(GestureEvent(gesture: Gesture([.left])!, start: CGPoint(x: 10, y: 20), end: CGPoint(x: -50, y: 20)))
    #expect(snapped.count == 1 && snapped[0].0 == .cycleLeft && snapped[0].1 == CGPoint(x: 10, y: 20))
}
@Test func 一致しない動きは何もしない() { /* store が空 → snapped, appliedSets, pickerOpens がすべて空 */ }
@Test func セットとピッカーはそのまま呼ぶ() { /* .layoutSet(id) → appliedSets == [set]。.picker → pickerOpens == 1 */ }
@Test func 消されたセットを指す動きは何もしない() { /* layoutSets に入れずに .layoutSet(id) → appliedSets は空 */ }
@Test func 止める理由はそのまま監視へ渡す() {
    coordinator.pause(GestureCoordinator.applyingSet); coordinator.resume(GestureCoordinator.applyingSet)
    #expect(monitor.pauseCalls == ["applyingSet"] && monitor.resumeCalls == ["applyingSet"])
}
```

- [ ] **Step 2: `-only-testing:TatamiTests/GestureCoordinatorTests` で失敗を確かめる**
- [ ] **Step 3: 実装し、`AppModel` につなぐ**
- [ ] **Step 4: tatami のテストがすべて通るのを確かめる**
- [ ] **Step 5: コミット**（`feat: wire gesture monitor to actions`）

### Task B4: 設定タブ

先に `design-system.md` の「設定ウインドウのタブ」「文言」と、Task A5 で足した「ジェスチャー」を読む。

**Files:**
- Create: `Tatami/App/Settings/GesturesPane.swift`
- Modify: `Tatami/App/Settings/SettingsPane.swift`、`Tatami/App/Settings/SettingsWindowController.swift`、`TatamiTests/SettingsPaneTests.swift`
- Test: `TatamiTests/GesturesPaneTests.swift`

**Interfaces — Produces:**

```swift
// SettingsPane: case の並びを general, shortcuts, gestures, layoutSets, permissions にする
// label "ジェスチャー"、image は systemSymbolName "hand.draw"

struct GesturesPane: View {
    init(model: AppModel)

    /// アクションのメニューの中身。ピッカー、区画（カテゴリごと）、セットの順。
    struct ActionGroup: Equatable { let title: String?; let actions: [GestureAction] }
    static func actionGroups(sets: [LayoutSet]) -> [ActionGroup]

    /// 行の下に出す注意書き。なければ nil。
    static func attention(for binding: GestureBinding, sets: [LayoutSet]) -> String?
}
```

- 画面は設計 §6.2 の図のとおり。`Form` を `.formStyle(.grouped)` にし、`SettingsWindowController` で `.frame(width: 520, height: 560)`。
- 節 1: 「ジェスチャーを使う」のトグル、`GestureTriggerPicker(selection:)`。`model.gestures.tapUnavailable` のとき、トグルの真下に `SettingsAttention`（文言は Task A5 で決めた言い方）。
- 節 2「動き」: 行ごとに `GestureRecorder(gesture:validate:onRecordingChange:)`、アクションの `Picker`（`actionGroups`）、消すボタン（×）。最後に「追加」ボタン（空の行を足す）。
  - `validate` は `store.validate(_:for:sets:)`。
  - `onRecordingChange` は、true で `model.gestures.pause(GestureCoordinator.recording)`、false で `resume`。タブが消えるとき（`onDisappear`）にも `resume` する。
  - `attention`: 動きが空なら「動きを記録してください」。アクションがない、または指すセットがないなら「アクションを選んでください」。両方なら動きのほうを出す。
- 節 3「使わないアプリ」: 一覧（名前は `NSWorkspace.shared.urlForApplication(withBundleIdentifier:)` から `ChosenApp.displayName(at:)`。引けなければ bundle identifier）、消すボタン、「アプリを追加…」（`LayoutSetsTab.swift` の 375 行目あたりと同じ `NSOpenPanel` → `ChosenApp(url:)`）。補足: 「ここに入れたアプリが前面にあるあいだは、ジェスチャーを読みません」
- オフのあいだ、節 1 のきっかけと、節 2、節 3 は `.disabled(true)`（隠さない）。
- トグルをオンにしたとき、`model.trust.isTrusted` が false なら `model.permission.requestAccess()`。

- [ ] **Step 1: 失敗するテストを書く**

```swift
// SettingsPaneTests.swift（既存のテストを直す）
@Test func タブは一般ショートカットジェスチャーセット権限の順() {
    #expect(SettingsPane.allCases.map(\.label) == ["一般", "ショートカット", "ジェスチャー", "セット", "権限"])
}
// 「ルートの行き先のタブ番号」の期待値も、セットが 3、権限が 4 になるよう直す

// GesturesPaneTests.swift
@Test func アクションはピッカー_区画_セットの順() {
    let set = LayoutSet(name: "連絡")
    let groups = GesturesPane.actionGroups(sets: [set])
    #expect(groups.first == .init(title: nil, actions: [.picker]))
    #expect(groups.dropFirst().dropLast().map(\.title) == SnapCommand.Category.allCases.map(\.title))
    #expect(groups.dropFirst().dropLast().flatMap(\.actions) == SnapCommand.allCases.map(GestureAction.command))
    #expect(groups.last == .init(title: "セット", actions: [.layoutSet(set.id)]))
}
@Test func セットがなければセットのまとまりを出さない() {
    #expect(GesturesPane.actionGroups(sets: []).count == 1 + SnapCommand.Category.allCases.count)
}
@Test func することがある行に注意書きを出す() {
    let set = LayoutSet(name: "連絡")
    #expect(GesturesPane.attention(for: GestureBinding(), sets: []) == "動きを記録してください")
    #expect(GesturesPane.attention(for: GestureBinding(gesture: Gesture([.left])), sets: []) == "アクションを選んでください")
    #expect(GesturesPane.attention(for: GestureBinding(gesture: Gesture([.left]), action: .layoutSet(set.id)), sets: [])
        == "アクションを選んでください")
    #expect(GesturesPane.attention(for: GestureBinding(gesture: Gesture([.left]), action: .layoutSet(set.id)), sets: [set]) == nil)
}
```

- [ ] **Step 2: `-only-testing:TatamiTests/SettingsPaneTests -only-testing:TatamiTests/GesturesPaneTests` で失敗を確かめる**
- [ ] **Step 3: 実装する**
- [ ] **Step 4: tatami のテストがすべて通るのを確かめる**
- [ ] **Step 5: 画面を見て確かめる。** Debug 版を起動して設定を開き、設計 §6.2 の図と見比べる（ライトとダーク）。行を足す、動きを記録する（矢印キーとドラッグ）、重複を断る、消す、アプリを足す、を一通り触る。
- [ ] **Step 6: コミット**（`feat: gestures settings tab`）

### Task B5: README

**Files:**
- Modify: `README.md`

- [ ] **Step 1: ジェスチャーの節を足す。** 書くこと: 設定の「ジェスチャー」タブでオンにすること、きっかけの 4 種類、動きは 1〜4 画の方向の並びであること、対象はきっかけを押したときにカーソルの下にある窓であること、右ボタンを選ぶと右クリックメニューが離したときか 0.3 秒後に出ること、右ドラッグを使うアプリは「使わないアプリ」に入れること、同じアクションはショートカットとピッカーからもできること。既存の節の文体に合わせる。
- [ ] **Step 2: コミット**（`docs: README for gestures`）

### Task B6: 入力監視の行（Task 0 の結果が「`defaultTap` も入力監視を求める」のときだけ）

それ以外の結果なら、このタスクは飛ばす。

**Files:**
- Modify: `Tatami/System/PermissionGate.swift`、`Tatami/App/Settings/PermissionsPane.swift`、`Tatami/App/GestureCoordinator.swift`
- Test: `TatamiTests/GestureCoordinatorTests.swift`（足す）

- [ ] **Step 1: 失敗するテストを書く**（`init` に `canListen: @escaping @MainActor () -> Bool` を足し、動く条件に入れる: オン、アクセシビリティ、入力監視の 3 つがそろったときだけ `start`）
- [ ] **Step 2: 失敗を確かめる**
- [ ] **Step 3: 実装する。** `PermissionGate` に `var canListenToEvents: Bool`（`CGPreflightListenEventAccess()`）、`func requestListenAccess()`（`CGRequestListenEventAccess()`）、`func openInputMonitoringSettings()` を足す。`PermissionsPane` に `StatusRow("入力監視の権限: 許可済み" / "入力監視の権限: 未許可", …)` を足す。ジェスチャーがオフのときは「今は要らない」の状態で出す。文言とボタンは `design-system.md` の権限タブの決まりに従う。
- [ ] **Step 4: tatami のテストがすべて通るのを確かめる**
- [ ] **Step 5: コミット**（`feat: input monitoring permission for gestures`）

### Task B7: funpon 0.5.0 を取り込み、実機で確かめ、PR を作る

**Files:**
- Modify: `Tatami.xcodeproj/project.pbxproj`、`Tatami.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved`

- [ ] **Step 1: funpon の `v0.5.0` のタグがあるのを確かめる。** なければ、ここで止まって利用者に聞く。
- [ ] **Step 2: 手元の参照のコミットを、`minimumVersion = 0.5.0` と product `FunponGesture` を足すコミットに置き換える。** `git grep -n 'XCLocalSwiftPackageReference\|\.\./funpon' Tatami.xcodeproj` が何も返さないのを確かめる。
- [ ] **Step 3: tatami のテストがすべて通るのを確かめる**
- [ ] **Step 4: 実機で確かめる（利用者と一緒に）。** 設計 §8 の 8 項目を、きっかけごとに。結果を 1 項目ずつ記録する。
  1. 右ボタンを動かさずにすぐ離す → 通常の右クリック（Finder、ブラウザ、エディタ）
  2. 0.3 秒押し続ける → メニューが出て、押したまま項目を選べる
  3. ⌃ 付きのショートカット（⌃⌥B など）で動きが出ない
  4. セットの適用中に右ボタンが普段どおり働き、終わるとジェスチャーが戻る
  5. 設定で動きを記録している間、ジェスチャーが走らない
  6. 除外したアプリが前面のとき、右ドラッグがそのまま届く
  7. アクセシビリティの許可を外す → 右クリックが詰まらずに監視が止まる。許可し直すと戻る
  8. 背面の窓の上でジェスチャー → その窓が動き、前面には出ない
  - 加えて: 右ボタンを預かっている最中に、ジェスチャーをオフにする、きっかけを変える → 右ボタンが押されたまま残らない
- [ ] **Step 5: 直すものがあれば、持ち主のタスクに戻って直す。** funpon 側の直しなら、funpon の PR と版（0.5.1）が先。
- [ ] **Step 6: 利用者に確かめてから、push して PR を作る。**

---

## Part C: fuda

### Task C1: funpon 0.5.0 に上げる

**Files:** fuda のパッケージ参照（`project.yml` か `.xcodeproj`。fuda の作りに従う）

- [ ] **Step 1: funpon の版を 0.5.0 に上げる。** product は `Funpon` のまま。`FunponGesture` は足さない。
- [ ] **Step 2: fuda のテストがすべて通るのを確かめる**（コマンドは fuda の `CLAUDE.md` に従う）
- [ ] **Step 3: コミット。利用者に確かめてから、push して PR を作る。**
