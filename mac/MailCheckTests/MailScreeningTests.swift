// MailScreeningTests.swift — which messages the extension judges (MailScreening.swift)

import XCTest

final class MailScreeningTests: XCTestCase {
    var engine: MailCheckEngine!

    override func setUpWithError() throws {
        engine = try MailCheckEngine(bundle: Bundle(for: MailScreeningTests.self))
    }

    func parse(_ s: String) -> ParsedMail {
        MIMEParser.parse(Data(s.replacingOccurrences(of: "\n", with: "\r\n").utf8))
    }

    /// no Authentication-Results, stranger, raw-IP link claiming apple.com -> judged, DANGER
    func testNoAuthHeaderPhishingIsJudged() throws {
        let m = parse("""
        From: "Apple Support" <support@secure-help.example>
        To: me@example.com
        Subject: Your Apple ID has been locked
        Content-Type: text/html; charset=utf-8

        <p>Your account has been locked.</p><a href="http://203.0.113.5/login">https://www.apple.com</a>
        """)
        XCTAssertTrue(m.authResults.isEmpty)
        let r = try XCTUnwrap(try MailScreening.judge(m, kitFrom: nil, kitRecipients: nil, engine: engine),
                              "must not be skipped")
        XCTAssertEqual(r.verdict, .DANGER)
        let keys = Set(r.reasons.map(\.key))
        XCTAssertTrue(keys.isSuperset(of: ["r.no_auth", "r.link_ip", "r.link_mismatch"]), "\(keys)")
    }

    /// no Authentication-Results, nothing suspicious -> judged, UNKNOWN 15
    func testNoAuthHeaderNormalMailIsJudged() throws {
        let m = parse("""
        From: Friend <friend@example.org>
        To: me@example.com
        Subject: Lunch?

        Shall we have lunch tomorrow?
        """)
        let r = try XCTUnwrap(try MailScreening.judge(m, kitFrom: nil, kitRecipients: nil, engine: engine))
        XCTAssertEqual(r.verdict, .UNKNOWN)
        XCTAssertEqual(r.score, 15)
        XCTAssertEqual(r.reasons.map(\.key), ["r.no_auth"])
    }

    /// my own copy: me -> me, no Authentication-Results -> skipped (no actions)
    func testOwnCopyIsSkipped() throws {
        let m = parse("""
        From: me@example.com
        To: me@example.com
        Subject: note to self

        <a href="http://203.0.113.5/">https://www.apple.com</a>
        """)
        XCTAssertNil(try MailScreening.judge(m, kitFrom: nil, kitRecipients: nil, engine: engine))
        // same decision when the addresses come from MailKit
        XCTAssertTrue(MailScreening.shouldSkip(m, kitFrom: "me@example.com", kitRecipients: ["me@example.com"]))
    }

    /// From differs from To only in letter case / display name -> still "sent to myself"
    func testCaseAndDisplayNameAreIgnored() {
        XCTAssertTrue(MailScreening.isSentToSelf(from: "\"Test User\" <Me@Example.COM>", recipients: ["me@example.com"]))
        XCTAssertTrue(MailScreening.isSentToSelf(from: "me@example.com", recipients: ["Someone <x@y.jp>", "ME <ME@EXAMPLE.com>"]))
        XCTAssertFalse(MailScreening.isSentToSelf(from: "me@example.com", recipients: ["me@example.org"]))
        let m = parse("""
        From: =?UTF-8?B?44Gm44GZ44Go?= <Me@Example.com>
        To: "Friends, all" <friend@x.jp>, me@example.com
        Subject: hi

        hi
        """)
        XCTAssertTrue(MailScreening.shouldSkip(m, kitFrom: nil, kitRecipients: nil))   // via parsed To
        // Cc counts too, and an empty MailKit list falls back to the headers
        let cc = parse("From: me@example.com\nTo: a@b.jp\nCc: Me <ME@example.com>\n\nx\n")
        XCTAssertTrue(MailScreening.shouldSkip(cc, kitFrom: nil, kitRecipients: []))
    }

    /// "I hacked your account" scam forges MY address as the sender, but the provider stamps
    /// Authentication-Results (dmarc=fail) -> must still be judged
    func testForgedSelfMailWithAuthHeaderIsJudged() throws {
        let m = parse("""
        Authentication-Results: mx.google.com; spf=fail smtp.mailfrom=me@example.com; dmarc=fail (p=REJECT) header.from=example.com
        From: me@example.com
        To: me@example.com
        Subject: I hacked your account

        Pay within 48 hours.
        """)
        XCTAssertFalse(MailScreening.shouldSkip(m, kitFrom: "me@example.com", kitRecipients: ["me@example.com"]))
        let r = try XCTUnwrap(try MailScreening.judge(m, kitFrom: "me@example.com",
                                                      kitRecipients: ["me@example.com"], engine: engine))
        XCTAssertTrue(r.reasons.contains { $0.key == "r.dmarc_fail" })
        XCTAssertEqual(r.verdict, .CAUTION)   // 45 + urgency 5
    }

    func testAddressListParsing() {
        XCTAssertEqual(MailAddresses.bareAddresses("\"Tanaka, Taro\" <Taro@Example.com>, b@x.jp (work), undisclosed-recipients:;"),
                       ["taro@example.com", "b@x.jp"])
        XCTAssertEqual(MailAddresses.bareAddresses("Friends: a@b.jp, c@d.jp;"), ["a@b.jp", "c@d.jp"])
        XCTAssertNil(MailAddresses.bare("not an address"))
    }
}
