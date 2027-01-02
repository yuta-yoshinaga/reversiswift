# ReversiSwift

[![CI](https://github.com/yuta-yoshinaga/reversiswift/actions/workflows/ci.yml/badge.svg?branch=develop)](https://github.com/yuta-yoshinaga/reversiswift/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/yuta-yoshinaga/reversiswift)](https://github.com/yuta-yoshinaga/reversiswift/releases)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

ブラウザで遊べるリバーシです。ルールの判定と CPU の思考は、Swift で書いたサーバーが行います。

**[遊んでみる](https://reversiswift.onrender.com/)**（しばらくアクセスがないとサーバーが止まるため、最初の表示に時間がかかることがあります。サーバーが止まっても、同じブラウザなら続きから遊べます）

<img src="docs/images/board.png" alt="対局中の画面" width="480">

## できること

- CPU との対戦（弱い・普通・やや強い・強い、先手か後手を選択）と、1 台での二人対戦
- 6×6 から 16×16 までの盤
- 置ける場所と、裏返せる石の数の表示（アシストモード）
- 直前に置かれた石の印と、CPU の強さごとの戦績（最後まで打った対局だけを数えます）
- 待った（1 手戻す。CPU との対局では自分の番まで戻ります。使った対局は戦績に数えません）
- 棋譜の表示
- ゲームの速さの変更と、終了アニメーションの切り替え
- キーボードでの操作。盤の上では矢印キーで動き、Enter で石を置きます
- 石、マス、枠線の色と、17 種類のテーマの変更
- 対局の再開。同じブラウザならページを再読み込みしても続きから遊べます

設定と戦績はブラウザに保存されます。アシストモード、ゲームスピード、ゲーム終了アニメ、テーマ、色は、対局を続けたまま変えられます。ほかの設定を変えると、確認のあとで新しい対局が始まります。

## 動かし方

### Swift で動かす

Swift 6.4 以降が必要です。リポジトリの直下でサーバーを起動します。

```sh
PORT=8080 swift run -c release Server
```

<http://localhost:8080/> を開きます。`public/` を読み込むため、リポジトリの直下で実行してください。`PORT` を省略すると 80 番ポートを使います。

### Docker で動かす

```sh
docker build -t reversiswift .
docker run --rm -p 8080:8080 reversiswift
```

## 仕組み

ブラウザは、押されたマスの座標をサーバーに送ります。サーバーは石を置けるかを判定し、CPU の手まで進めて、描画の指示を JSON で返します。対局はメモリ上のセッションに保存します。セッションは最後の利用から 24 時間で期限切れになり、最大 10,000 件まで保持します。セッションが失われたときは、Cookie に保存した対局から作り直します。

サーバーは次のように構成しています。SwiftPM のモジュール境界で依存の向きを強制しています。

| 場所 | 役割 |
|---|---|
| `Sources/Server/` | 起動処理と HTTP サーバーの待ち受け |
| `Sources/ReversiDomain/` | リバーシのルール、CPU、対局の状態 |
| `Sources/ReversiUseCase/` | 対局操作のユースケース |
| `Sources/ReversiAdapter/` | リクエストの解釈と応答の組み立て |
| `Sources/ReversiWeb/` | HTTP ルート、Cookie、セッション、静的ファイル |
| `public/` | 画面（HTML、CSS、JavaScript） |

HTTP サーバーには Hummingbird 2 を使い、静的ファイルの SHA-256 計算には swift-crypto を使います。CPU の思考は、CPU の数と同じ数のスレッドを持つ `NIOThreadPool` で実行します。

画面の `public/` は reversigo v2.0.0 の複製です。違いは `index.html` の起動行と `og:image` のホストの 2 か所です。`scripts/shared-page.sh check` で確かめられます。画面を直すときは reversigo 側を直してください。画面とサーバーのやり取りは[画面とサーバーの契約](https://github.com/yuta-yoshinaga/reversigo/blob/develop/docs/page-server-contract.md)を参照してください。

コードの説明は [API ドキュメント](https://yuta-yoshinaga.github.io/reversiswift/) で読めます。`develop` にマージするたびに更新されます。

### Go 版との一致

`Tests/Golden/cpu_games.jsonl` には、Go 版の乱数を固定して記録した 102 局、8,092 手順を収録しています。`Tests/GoldenTests` が応答と Cookie を照合します。記録の作り直しには Go が必要です。

```sh
Tests/Golden/generate.sh <reversigo の場所> v1.9.4
```

### Go 版との違い

- セッションの保存先がファイルではなくメモリです
- 古い形式 1 の Cookie は読み込みません
- `/version` は環境変数 `RENDER_GIT_COMMIT` の値を返します
- 同時に進める対局の処理を CPU の数までに抑えます
- 接続の時間制限が一部異なります。要求のヘッダーがそろうまで待つ時間は、次の要求を待つ間も含めて 1 回 180 秒までです。本文の受信は 30 秒までです。停止時は処理中の要求を最長 5 秒待ちます。応答の送信は 60 秒進まなければ切ります（Go 版は応答全体で 60 秒）
- `para` の検査が一部異なります。項目名の大文字と小文字を区別し、値が `null` の項目と、同じ名前が重なった項目は受け付けません。画面はこのような値を送りません
- 操作は `application/x-www-form-urlencoded` の本文だけから読みます。URL の問い合わせ文字列と multipart の本文は読みません。本文の上限は 1 MiB です（Go 版は 10 MB です）
- `/` が受け付けるのは GET と HEAD だけです

## ほかの版

同じリバーシを、ほかの言語でも作っています。

[Go](https://github.com/yuta-yoshinaga/reversigo) ／ [Rust](https://github.com/yuta-yoshinaga/reversirust) ／ [Ruby](https://github.com/yuta-yoshinaga/reversiruby) ／ [PHP](https://github.com/yuta-yoshinaga/reversiphp) ／ [Python](https://github.com/yuta-yoshinaga/ReversiPython) ／ [Java](https://github.com/yuta-yoshinaga/reversijava) ／ [Java（Spring Boot）](https://github.com/yuta-yoshinaga/reversispring) ／ [Node.js](https://github.com/yuta-yoshinaga/reversinodejs) ／ [ASP.NET Core](https://github.com/yuta-yoshinaga/ReversiAspDotNetCore) ／ [Zig](https://github.com/yuta-yoshinaga/reversizig) ／ [Kotlin](https://github.com/yuta-yoshinaga/reversikotlin) ／ [Elixir](https://github.com/yuta-yoshinaga/reversielixir) ／ [Haskell](https://github.com/yuta-yoshinaga/reversihaskell) ／ [C](https://github.com/yuta-yoshinaga/reversic) ／ [C++](https://github.com/yuta-yoshinaga/reversicplusplus) ／ [D](https://github.com/yuta-yoshinaga/reversid) ／ [Objective-C](https://github.com/yuta-yoshinaga/reversiobjectivec) ／ [COBOL](https://github.com/yuta-yoshinaga/reversicobol)

黒、白、青、赤の 4 色で遊ぶ版もあります。

[4 色の Java](https://github.com/yuta-yoshinaga/reversi4colorjava) ／ [4 色の PHP](https://github.com/yuta-yoshinaga/reversi4colorphp)

PC に入れて遊ぶアプリもあります。

2 色: [Electron（Windows・Mac・Linux）](https://github.com/yuta-yoshinaga/electron_reversi) ／ [WPF（Windows）](https://github.com/yuta-yoshinaga/reversiwpf) ／ [Windows Forms（Windows）](https://github.com/yuta-yoshinaga/reversiform)

4 色: [Electron（Windows・Mac・Linux）](https://github.com/yuta-yoshinaga/electron_reversi4color) ／ [WPF（Windows）](https://github.com/yuta-yoshinaga/reversi4colorwpf) ／ [Windows Forms（Windows）](https://github.com/yuta-yoshinaga/reversi4colorform)

ブラウザで遊ぶ版と Electron 版は、共通の画面を使っています。

## 開発

| コマンド | 内容 |
|---|---|
| `./.claude/receipt-check.sh` | 整形と全試験（Swift が無ければ Docker で実行） |
| `swift test -c release -Xswiftc -enable-testing` | テスト |
| `scripts/api-docs.sh` | API ドキュメントを `_site/` に作成 |
| `scripts/coverage.sh` | 行カバレッジ 80% 以上を確認 |
| `scripts/hooks-test.sh` | 共有フックの試験 |
| `scripts/shared-page.sh check` | 共通画面の複製を確認 |
| `scripts/smoke-image.sh reversiswift` | Docker イメージを確認 |

ほかのコマンドと開発の決まりは [CLAUDE.md](CLAUDE.md) にあります。変更は `develop` 向けの Pull Request で送ってください。

`master` にマージすると[本番環境](https://reversiswift.onrender.com/)に反映され、[Release](https://github.com/yuta-yoshinaga/reversiswift/releases) も作られます。

## コントリビューション

コントリビューション歓迎です！手順は [CONTRIBUTING.md](CONTRIBUTING.md) を参照してください。

1. Fork する
2. `develop` からブランチを作る (`git switch -c feat/amazing-feature`)
3. コミットする (`git commit -m 'feat: add amazing feature'`)
4. push する (`git push origin feat/amazing-feature`)
5. `develop` へ Pull Request を送る

## ライセンス

[MIT](LICENSE)
