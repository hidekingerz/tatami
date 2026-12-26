# tatami

macOS のメニューバー常駐アプリ。ウィンドウを区画に寄せ、アプリの並びをセットとして一度に復元する。

## 操作感は fuda と揃える

tatami と fuda（クリップボード履歴）は、同じ感覚で使えるようにしている。見た目と操作の決まりは、共有パッケージ [funpon](https://github.com/hidekingerz/funpon) にある。

- 画面、キー操作、設定、HUD、メニュー、文言を足すときや変えるときは、`funpon:funpon` スキルを使う。
- 決まりの本文は funpon の `.claude/skills/funpon/design-system.md`。
- 窓、HUD、設定ウインドウ、文字サイズ、KeyHint・KeyChip・行の背景は、funpon の部品を使う。同じものを tatami 側に作り直さない。

## ビルドとテスト

```sh
xcodebuild -project Tatami.xcodeproj -scheme Tatami -destination 'platform=macOS' -derivedDataPath build.noindex/DerivedData test
```
