# Checker-chan（チェッカーちゃん）— このメールは本物？

[English](README.md)

**Checker-chan** はフィッシングメールを見分ける手助けをするツールです。受信サーバーの認証結果、似せたドメイン、表示と違うリンク、
焦らせる文言など、フィッシング詐欺によくある危険なサインをチェックし、**✅ 公式確認済み・⚪ 通常・🟡 要注意・🔴 偽物の可能性が高い**
の判定と理由を表示します。

**1つの判定エンジン**を2か所で使っています。

| | Gmail アドオン（Web・スマホ） | Mac のメール拡張機能 |
|---|---|---|
| 表示 | メールを開くと、判定・スコア・理由のパネル | 受信トレイの新着メールが**赤**／**黄色**になり旗が付く（旗は iPhone にも同期）。開くとバナーが出て「判定の理由」で理由を表示 |
| 動く場所 | Google Apps Script（利用者自身の Google アカウントの中） | 利用者の Mac（サンドボックス内、ネットワーク接続なし） |
| 言語 | 日本語・英語 | 日本語・英語 |

> 状態：個人プロジェクト（公開前）。ウェブサイト：https://tomoe95.github.io/ ・ 連絡先：checkerchan2027@gmail.com

## 判定のしくみ
怪しい点ごとに点数を付け、60点以上で 🔴、25点以上で 🟡。✅ は DMARC 合格・公式ドメイン・危険なリンクなしの3つが揃ったときだけです。
詳しい点数表と、苦労した点（偽の認証ヘッダー、エンジンが落ちないこと、全角かっこ「」の扱い、Apple の「メールを非公開」など）は
[README.md](README.md) を参照してください。

## 設計
- `addon/Engine.js` + `Data.js`：判定ルール（素の ES5 JavaScript）。唯一の正
- Gmail アドオン：`addon/Code.js` が Google Apps Script 上で Engine.js を実行
- Mac：`mac/Shared/MailCheckEngine.swift` が**同じ** Engine.js を JavaScriptCore で実行。`MIMEParser.swift` がメールの生データを解析

**プライバシーを最初から設計：** サーバーなし・保存なし・通信なし・解析なし。Gmail アドオンは開いているメールだけを読み取り専用で読み、
Mac の拡張機能にはネットワークの権限自体がありません。

## テスト
```sh
node addon/test/parity.test.js && node addon/test/ui.test.js
cd mac && xcodebuild -project MailCheck.xcodeproj -scheme MailCheck -derivedDataPath build test
```
テストのデータはすべて架空のものです（`.example` ドメイン、文書用 IP アドレス `203.0.113.0/24`）。

## 自分でビルドする
**Mac**（自分の Mac で使うだけなら無料の Apple ID で十分）：Xcode で `mac/MailCheck.xcodeproj` を開く → *MailCheck* と
*MailCheckExtension* の **Signing & Capabilities → Team** を自分の Apple ID にし、バンドル ID を変更 → ビルド →
アプリをアプリケーションフォルダにコピー → **メール → 設定 → 機能拡張** でチェック。

**Gmail アドオン**：Apps Script プロジェクトを作り、`addon/.clasp.json.example` を `addon/.clasp.json` にコピーしてスクリプト ID を入れ、
`cd addon && clasp push` → テストデプロイとしてインストール。

## ライセンス

[MIT](LICENSE) © 2026 tomoe95。「Checker-chan」という名前はライセンスの対象外です。
