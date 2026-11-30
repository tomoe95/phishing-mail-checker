// MIMEParserTests.swift — headers, encoded-words, transfer encodings, charsets, multipart

import XCTest

final class MIMEParserTests: XCTestCase {
    func parse(_ s: String) -> ParsedMail { MIMEParser.parse(Data(s.utf8)) }

    func testUnfoldAndOrderOfAuthenticationResults() {
        let m = parse("""
        Authentication-Results: mx.google.com; dkim=none;\r
         spf=fail smtp.mailfrom=x.example\r
        Received: from a by b\r
        authentication-results: mx.google.com; dmarc=pass header.from=apple.com\r
        From: a@b.com\r
        \r
        body\r

        """)
        XCTAssertEqual(m.authResults, ["mx.google.com; dkim=none; spf=fail smtp.mailfrom=x.example",
                                       "mx.google.com; dmarc=pass header.from=apple.com"])
        XCTAssertEqual(m.text, "body\n")
    }

    func testEncodedWords() {
        XCTAssertEqual(MIMEParser.decodeHeader("=?utf-8?b?5qW95aSp44Kr44O844OJ?= <info@rakuten-card.co.jp>"),
                       "楽天カード <info@rakuten-card.co.jp>")
        // adjacent words are joined (whitespace between them dropped), Q encoding with '_'
        XCTAssertEqual(MIMEParser.decodeHeader("=?UTF-8?Q?Caf=C3=A9_?= =?UTF-8?Q?Bleu?= news"), "Café Bleu news")
        // a multi-byte character split across two words
        XCTAssertEqual(MIMEParser.decodeHeader("=?UTF-8?B?44Ki?= =?UTF-8?B?44Oe44K+44Oz?="), "アマゾン")
        XCTAssertEqual(MIMEParser.decodeHeader("=?ISO-8859-1?Q?J=F6rg?= <j@x.de>"), "Jörg <j@x.de>")
        XCTAssertEqual(MIMEParser.decodeHeader("=?shift_jis?B?g0GDfYNdg5M=?="), "アマゾン")
        XCTAssertEqual(MIMEParser.decodeHeader("plain text"), "plain text")
    }

    func testCharsetsInBodies() throws {
        let sjis = try XCTUnwrap("至急ご確認ください".data(using: .shiftJIS)).base64EncodedString()
        let jis = try XCTUnwrap("本人確認".data(using: .iso2022JP))
        let jisText = String(decoding: jis, as: UTF8.self)   // ISO-2022-JP is 7-bit
        let m = parse("""
        From: x@y.jp\r
        Content-Type: multipart/mixed; boundary=OUTER\r
        \r
        preamble\r
        --OUTER\r
        Content-Type: multipart/alternative; boundary="inner b"\r
        \r
        --inner b\r
        Content-Type: text/plain; charset=Shift_JIS\r
        Content-Transfer-Encoding: base64\r
        \r
        \(sjis)\r
        --inner b\r
        Content-Type: text/html; charset="iso-8859-1"\r
        Content-Transfer-Encoding: quoted-printable\r
        \r
        <a href=3D"https://example.com/a">J=F6rg</a> long line =\r
        joined\r
        --inner b--\r
        --OUTER\r
        Content-Type: text/plain; charset=ISO-2022-JP\r
        \r
        \(jisText)\r
        --OUTER\r
        Content-Type: image/png\r
        Content-Transfer-Encoding: base64\r
        \r
        iVBORw0KGgo=\r
        --OUTER--\r
        epilogue\r
        """)
        XCTAssertEqual(m.text, "至急ご確認ください本人確認")
        XCTAssertEqual(m.html, "<a href=\"https://example.com/a\">Jörg</a> long line joined")
    }

    func testSinglePartWithoutContentTypeAndLFOnly() {
        let m = parse("From: \"Shop\" <a@shop.example>\nReply-To: b@other.example\nSubject: hi\n\nline1\nline2\n")
        XCTAssertEqual(m.from, "\"Shop\" <a@shop.example>")
        XCTAssertEqual(m.replyTo, "b@other.example")
        XCTAssertEqual(m.text, "line1\nline2\n")
        XCTAssertEqual(m.authResults, [])
    }

    func testAttachedMessageIsSearchedLikePython() {
        let m = parse("""
        From: a@b.com\r
        Content-Type: multipart/mixed; boundary=X\r
        \r
        --X\r
        Content-Type: message/rfc822\r
        \r
        From: inner@c.com\r
        Content-Type: text/html\r
        \r
        <a href="http://203.0.113.5/">x</a>\r
        --X--\r
        """)
        XCTAssertEqual(m.from, "a@b.com")
        XCTAssertEqual(m.html, "<a href=\"http://203.0.113.5/\">x</a>")
    }

    func testMissingCloseDelimiterAndGarbage() {
        let m = parse("Content-Type: multipart/alternative; boundary=Z\n\n--Z\nContent-Type: text/plain\n\nunterminated")
        XCTAssertEqual(m.text, "unterminated")
        _ = MIMEParser.parse(Data([0xFF, 0xFE, 0x00, 0x0A, 0x0A, 0x80]))   // must not crash
        _ = MIMEParser.parse(Data())
    }
}
