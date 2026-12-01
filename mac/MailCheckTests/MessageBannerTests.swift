// MessageBannerTests.swift — when the warning banner appears and what it says (MessageBanner.swift)

import XCTest

final class MessageBannerTests: XCTestCase {
    var engine: MailCheckEngine!

    override func setUpWithError() throws {
        engine = try MailCheckEngine(bundle: Bundle(for: MessageBannerTests.self))
    }

    func data(_ s: String) -> Data { Data(s.replacingOccurrences(of: "\n", with: "\r\n").utf8) }

    let gmailAuth = "Authentication-Results: mx.google.com; dkim=pass header.i=@gmail.com; spf=pass smtp.mailfrom=demo@gmail.com; dmarc=pass (p=NONE) header.from=gmail.com"

    /// the demo email from docs/screenshot-kit.md -> 🔴 banner with score 130 and 4 reasons
    func testDangerBannerEnglishAndJapanese() throws {
        let raw = data("""
        \(gmailAuth)
        From: Demo Sender <demo@gmail.com>
        To: me@example.com
        Subject: Urgent: verify your account within 24 hours
        Content-Type: text/html; charset=utf-8

        <div>We detected an unusual sign-in to your account.</div><div>Please verify your account within 24 hours or it will be suspended.</div><div><a href="http://203.0.113.5/signin">https://www.amazon.co.jp</a></div><div><a href="https://amaz0n-co-jp.example/signin">Sign in</a></div>
        """)
        let en = try XCTUnwrap(try MessageBanner.make(for: raw, engine: engine, lang: "en"))
        XCTAssertEqual(en.verdict, "DANGER")
        XCTAssertEqual(en.title, "🔴 Checker-chan: Likely fake · Score 130")
        XCTAssertEqual(en.buttonTitle, "Why")
        XCTAssertEqual(en.reasons.count, 4)
        XCTAssertTrue(en.reasons.contains { $0.hasPrefix("+50") && $0.contains("amaz0n-co-jp.example") }, "\(en.reasons)")
        let ja = try XCTUnwrap(try MessageBanner.make(for: raw, engine: engine, lang: "ja"))
        XCTAssertEqual(ja.title, "🔴 Checker-chan: 偽物の可能性が高い · スコア 130")
        XCTAssertEqual(ja.buttonTitle, "判定の理由")
        XCTAssertFalse(ja.reasons.joined().contains("{"), "untranslated placeholder")
    }

    func testCautionBanner() throws {
        let raw = data("""
        \(gmailAuth)
        From: Demo Sender <demo@gmail.com>
        To: me@example.com
        Subject: Your receipt
        Content-Type: text/html; charset=utf-8

        <div>See your receipt here:</div><div><a href="https://example.com/receipt">www.apple.com</a></div>
        """)
        let b = try XCTUnwrap(try MessageBanner.make(for: raw, engine: engine, lang: "en"))
        XCTAssertEqual(b.verdict, "CAUTION")
        XCTAssertEqual(b.title, "🟡 Checker-chan: Caution · Score 35")
    }

    /// verified official mail -> green ✅ banner (no score), the reason says why
    func testOfficialBanner() throws {
        let raw = data("""
        Authentication-Results: mx.google.com; dkim=pass header.i=@amazon.co.jp; spf=pass smtp.mailfrom=bounces.amazon.co.jp; dmarc=pass (p=QUARANTINE) header.from=amazon.co.jp
        From: "Amazon.co.jp" <shipment-tracking@amazon.co.jp>
        To: me@example.com
        Subject: Your order has shipped
        Content-Type: text/html; charset=utf-8

        <p>Your order has shipped.</p><a href="https://www.amazon.co.jp/gp/your-account/order-details">View order</a>
        """)
        let en = try XCTUnwrap(try MessageBanner.make(for: raw, engine: engine, lang: "en"))
        XCTAssertEqual(en.verdict, "OFFICIAL")
        XCTAssertEqual(en.title, "✅ Checker-chan: Verified official")
        XCTAssertEqual(en.reasons, ["✓  Passed DMARC and sent from Amazon's official domain (amazon.co.jp)"])
        let ja = try XCTUnwrap(try MessageBanner.make(for: raw, engine: engine, lang: "ja"))
        XCTAssertEqual(ja.title, "✅ Checker-chan: 公式確認済み")
    }

    /// normal mail gets no banner
    func testNoBannerForNormalMail() throws {
        let raw = data("""
        \(gmailAuth)
        From: Demo Sender <demo@gmail.com>
        To: me@example.com
        Subject: Lunch tomorrow?

        Shall we have lunch tomorrow at 12?
        """)
        XCTAssertNil(try MessageBanner.make(for: raw, engine: engine, lang: "en"))
    }

    /// real S/MIME / PGP mail belongs to real security extensions: never touched, even if it looks dangerous
    func testEncryptedOrSignedMailIsNeverTouched() throws {
        let body = "<a href=\"http://203.0.113.5/\">https://www.apple.com</a> verify your account within 24 hours"
        for ctype in ["multipart/signed; protocol=\"application/pkcs7-signature\"; micalg=sha-256; boundary=b",
                      "application/pkcs7-mime; smime-type=enveloped-data; name=smime.p7m",
                      "multipart/encrypted; protocol=\"application/pgp-encrypted\"; boundary=b",
                      "multipart/mixed; protocol=\"application/pgp-signature\"; boundary=b"] {
            let raw = data("\(gmailAuth)\nFrom: x@phish.example\nTo: me@example.com\nSubject: s\nContent-Type: \(ctype)\n\n\(body)\n")
            XCTAssertTrue(MessageBanner.isCryptographic(raw), ctype)
            XCTAssertNil(try MessageBanner.make(for: raw, engine: engine, lang: "en"), ctype)
        }
        XCTAssertFalse(MessageBanner.isCryptographic(data("Content-Type: multipart/alternative; boundary=b\n\nx")))
    }

    /// my own copy (me -> me, no Authentication-Results) gets no banner
    func testOwnCopyGetsNoBanner() throws {
        let raw = data("From: me@example.com\nTo: me@example.com\nSubject: note\nContent-Type: text/html\n\n<a href=\"http://203.0.113.5/\">https://www.apple.com</a>\n")
        XCTAssertNil(try MessageBanner.make(for: raw, engine: engine, lang: "en"))
    }

    /// Mail stores the banner context and gives it back when the panel opens
    func testContextRoundTrip() {
        let c = BannerContent(verdict: "DANGER", title: "t", buttonTitle: "Why", headline: "h", advice: "a",
                              reasons: ["+30  x", "✓  y"])
        XCTAssertEqual(BannerContent.from(contextData: c.contextData), c)
        XCTAssertNil(BannerContent.from(contextData: Data("garbage".utf8)))
    }
}
