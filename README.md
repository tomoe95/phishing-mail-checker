# Checker-chan — is this email genuine?

[日本語](README.ja.md)

**Checker-chan**（チェッカーちゃん）helps people spot phishing emails. It checks common warning signs of phishing —
the receiving server's authentication results, look-alike domains, deceptive links, pressure wording — and shows a
clear verdict with the reasons: **✅ verified official · ⚪ normal · 🟡 caution · 🔴 likely fake**.

It runs in two places, from **one shared rule engine**:

| | Gmail add-on (web + phone) | Mac Mail extension |
|---|---|---|
| What you see | a side panel with verdict, score and reasons when you open an email | new Inbox mail turns **red** / **yellow** with a flag (the flag syncs to iPhone); opening it shows a banner, **Why** opens the reasons |
| Runs on | Google Apps Script, inside the user's own Google account | the user's Mac (sandboxed, no network access) |
| Languages | Japanese + English | Japanese + English |

> Status: personal project, pre-release. Website: https://tomoe95.github.io/ · Contact: checkerchan2027@gmail.com

## How it decides

Each warning sign adds points: DANGER ≥ 60, CAUTION ≥ 25. **Verified official** needs a DMARC pass *and* a sender domain on
the official brand list *and* no dangerous link.

| Signal | Points |
|---|---|
| DMARC fail while using an official brand's domain (spoofing) | +70 |
| Look-alike sender domain (`amaz0n-co-jp.com`, `appel.com`) · brand only in the display name | +60 |
| Link to a look-alike domain | +50 |
| DMARC fail | +45 |
| Shown URL ≠ real link target | +35 |
| Link to a raw IP address | +30 |
| Microsoft composite authentication fail | +25 |
| Punycode domain | +20 |
| No trusted authentication result · SPF fail without DKIM | +15 |
| No DMARC result · Reply-To elsewhere · tracker hiding the real destination | +10 |
| Pressure wording (ja + en) | +5–15 |

## Things that were tricky (and are covered by tests)

- **Only the receiving server's results count.** Attackers paste fake `Authentication-Results: … dmarc=pass` headers into
  their mail; those end up *below* the real ones. The provider (Gmail / Outlook / iCloud) is detected from the **topmost**
  header only, and for iCloud only its own block (which always ends with `spf.icloud.com`, verified on real mail) is trusted.
- **DMARC pass ≠ genuine** — attackers set up DMARC on their own look-alike domains, so a pass alone never makes mail "official".
- **The engine must never crash on email content** — a crash means "no verdict", which an attacker could exploit
  (e.g. an invisible `&#99999999;`). Fuzzed with 20 000 malformed emails: 0 crashes.
- **Real-world text is messy** — a genuine Amazon mail quoting “https://www.amazon.com” must not turn the closing quote into
  part of the domain; Japanese brackets 「…」 and full-width punctuation are handled too.
- **Apple "Hide My Email" addresses** are decoded to the real sender before checking.
- **Mac Mail hands extensions raw bytes** — a small Swift MIME parser handles folded headers, RFC 2047 encoded words,
  multipart, base64 / quoted-printable and charsets incl. ISO-2022-JP and Shift_JIS.

## Architecture

```
addon/Engine.js + Data.js   the rules (plain ES5 JS) — the single source of truth
   ├─ Gmail add-on:   addon/Code.js (CardService UI) runs Engine.js in Google Apps Script
   └─ Mac extension:  mac/Shared/MailCheckEngine.swift runs the SAME Engine.js in JavaScriptCore
                      mac/Shared/MIMEParser.swift   raw email → {authResults, from, subject, text, html}
                      mac/MailCheckExtension/       MailKit: colour + flag new mail, banner + "Why" panel
```

**Privacy by design:** no server, no storage, no network requests, no analytics. The Gmail add-on only reads the email that
is open (read-only scope); the Mac extension has no network permission at all.

## Tests

```sh
node addon/test/parity.test.js && node addon/test/ui.test.js     # 42 email cases + Gmail UI with a fake CardService
cd mac && xcodebuild -project MailCheck.xcodeproj -scheme MailCheck -derivedDataPath build test
                                                                    # same cases in JavaScriptCore, MIME parser, Mac logic
```

`mac/manual-tests/` has synthetic emails to try in the Mac app ("Check an .eml file…"). All test data is synthetic
(`.example` domains, `203.0.113.0/24` documentation addresses).

## Build it yourself

**Mac** (free Apple ID is enough for your own Mac): open `mac/MailCheck.xcodeproj` in Xcode → for the *MailCheck* and
*MailCheckExtension* targets set **Signing & Capabilities → Team** to your Apple ID and change the bundle identifiers
(`com.example.mailcheck` → `com.yourname.mailcheck`, the extension must keep the `.MailExtension` suffix) → build →
copy the app to Applications → **Mail → Settings → Extensions →** tick it.

**Gmail add-on**: create an Apps Script project, copy `addon/.clasp.json.example` to `addon/.clasp.json` with your script ID,
then `cd addon && clasp push` (only `Engine.js`, `Data.js`, `Code.js`, `appsscript.json` are uploaded) and install it as a
test deployment.

## License

[MIT](LICENSE) © 2026 tomoe95. The name "Checker-chan" is not covered by the licence.
