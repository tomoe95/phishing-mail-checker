# mailcheck for Mac Mail / Mac メール用 mailcheck

Mail extension with two parts:
- **Message actions** (`MEMessageActionHandler`): every new Inbox message — DANGER → red background + red flag ·
  CAUTION → yellow background + yellow flag · others unchanged.
- **Banner** (`MEMessageSecurityHandler`, added 2026-11-30): when a message is **opened** (any mailbox), 🔴 / 🟡 / ✅ mail
  gets a banner above it ("🔴 Checker-chan: Likely fake · Score 130") with a **Why** button that opens a coloured panel with the
  reasons. ⚪ normal mail, own copies and real encrypted / signed mail (S/MIME, PGP) get no banner; the message itself is
  never changed; Checker-chan never signs or encrypts outgoing mail.

受信トレイの新着メールを判定し、偽物の可能性が高いものを赤、要注意を黄色にします（旗も付けます）。
メールを開くと 🔴 / 🟡 / ✅ のときはバナーが出て、「判定の理由」で理由のパネルを開けます。

| Folder | What |
|---|---|
| `Shared/MIMEParser.swift` | raw RFC 5322/MIME → `{authResults, from, replyTo, subject, text, html}` |
| `Shared/MailCheckEngine.swift` | runs the **unchanged** `../addon/Engine.js` + `Data.js` in JavaScriptCore (copied as bundle resources at build time) |
| `Shared/MailScreening.swift`, `Shared/MessageBanner.swift` | which mail is judged / skipped; when a banner is shown and what it says (no MailKit → unit-tested) |
| `MailCheckExtension/` | `MailExtension` (principal class), `MessageActionHandler` (colours), `SecurityHandler` + `ReasonsViewController` (banner + Why panel), `EngineService` (one JS engine, one serial queue) |
| `MailCheck/` | SwiftUI host app: how to enable the extension, and "Check an .eml file…" for testing |
| `MailCheckTests/` | all `addon/test/fixtures.json` cases in JSC + `samples/*.eml` through the Swift parser (LF and CRLF) + which mails are skipped + banner content |

```sh
cd mac
xcodebuild -project MailCheck.xcodeproj -scheme MailCheck -derivedDataPath build build
xcodebuild -project MailCheck.xcodeproj -scheme MailCheck -derivedDataPath build test
```

**Which messages are judged** (`Shared/MailScreening.swift`): every Inbox message, also ones without
Authentication-Results (the engine adds +15 and still checks domains, display names, links, wording).
Only my own copy is skipped: From is one of To/Cc (bare address, case-insensitive; MailKit's addresses first,
parsed headers as fallback) **and** there is no Authentication-Results — forged "from yourself" scams carry the
provider's dmarc=fail and are still judged.

The provider (Gmail / iCloud / Outlook) is detected per message from the **topmost** Authentication-Results
(`MailCheck.check(mail, cfg, 'auto')`). Mail only passes Inbox messages to the extension.
Logs (verdict + score only, never content): `log stream --predicate 'subsystem == "local.mailcheck.MailExtension"'`
