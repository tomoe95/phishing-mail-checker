# Manual tests for the Mac app / Mac アプリの手動テスト

## A. Test emails in this folder (Checker-chan app → "Check an .eml file…")
Open **Checker-chan** from Applications, click **Check an .eml file…** (「.eml ファイルを判定…」),
pick a file from `Downloads/mailcheck/mac/manual-tests`, and compare with the table.

| File | Expected | What it checks |
|---|---|---|
| `01_real_apple_receipt.eml` | ✅ Verified official, 0 | Real iCloud header order (bimi/arc on top) is recognised — the old version said "No Authentication-Results… (+15)" |
| `02_forged_dmarc_header_below.eml` | 🟡 Caution, 25 | Fake `dmarc=pass` written by the sender below iCloud's block is ignored — the old version said **Verified official** |
| `03_two_dkim_signatures.eml` | ⚪ Normal, 10 | Second DKIM signature is used (Japanese subject + ISO-2022-JP body must display correctly) |
| `04_icloud_block_without_end.eml` | ⚪ Normal, 15 ("No Authentication-Results…") | iCloud block without its last `spf.icloud.com` header → nothing trusted |
| `05_spoofed_apple_dmarc_fail.eml` | 🔴 Likely fake, 165 | iCloud's DMARC fail on a fake "apple.com" sender is caught (+70) |
| `06_hide_my_email_lookalike.eml` | 🔴 Likely fake, 125 | Hide My Email address decoded → real sender `support@amaz0n-co-jp.com` |
| `07_hide_my_email_genuine.eml` | ⚪ Normal, 0 | Hide My Email from booking.com → no false alarm |

## B. Your real mail
1. In Mail, **drag** a message from the message list onto the Desktop → it becomes an `.eml` file.
2. Check it with the Checker-chan app as above.
   - Genuine mail from Apple / Amazon / Rakuten / Google / Microsoft → **✅ Verified official**.
   - Ordinary mail (friends, shops) → usually **⚪ Normal**.
   - The reasons must **never** include "No Authentication-Results header from your trusted mail server" for iCloud mail
     (that was the bug). If one does, keep the file and report it.
3. Delete the `.eml` files from the Desktop afterwards (they are copies of your mail).

## C. Live test in Mail (after restarting Mail with ⌘Q)
Send from Gmail on the web to your iCloud address:
- Link text `https://www.apple.com` → address `http://203.0.113.5/login`, subject `Urgent: verify your account within 24 hours` → **red** + red flag
- Link text `www.apple.com` → address `https://example.com/`, subject `Your receipt` → **yellow** + yellow flag
- A normal mail without links → **no colour**

## D. Automatic tests (Terminal)
```sh
cd ~/Downloads/mailcheck
node addon/test/parity.test.js && node addon/test/ui.test.js
cd mac && xcodebuild -project MailCheck.xcodeproj -scheme MailCheck -derivedDataPath build test | tail -3
```
