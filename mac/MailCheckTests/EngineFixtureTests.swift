// EngineFixtureTests.swift — addon/test/fixtures.json through JavaScriptCore + the Swift MIME parser
// fixtures.json の全ケースを JavaScriptCore で、samples/*.eml は Swift の MIME パーサー経由でも確認する

import XCTest

final class EngineFixtureTests: XCTestCase {
    struct Fixture {
        let name: String
        let provider: String
        let mail: [String: Any]
        let verdict: String
        let score: Int
        let reasons: [String]
    }

    static let bundle = Bundle(for: EngineFixtureTests.self)

    static func loadFixtures() throws -> [Fixture] {
        let url = try XCTUnwrap(bundle.url(forResource: "fixtures", withExtension: "json"))
        let arr = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [[String: Any]])
        return try arr.map { o in
            let exp = try XCTUnwrap(o["expected"] as? [String: Any])
            return Fixture(name: try XCTUnwrap(o["name"] as? String),
                           provider: try XCTUnwrap(o["provider"] as? String),
                           mail: try XCTUnwrap(o["mail"] as? [String: Any]),
                           verdict: try XCTUnwrap(exp["verdict"] as? String),
                           score: try XCTUnwrap(exp["score"] as? Int),
                           reasons: try XCTUnwrap(exp["reasons"] as? [String]))
        }
    }

    func makeEngine() throws -> MailCheckEngine { try MailCheckEngine(bundle: Self.bundle) }

    func summary(_ r: CheckResult) -> String {
        "\(r.verdict.rawValue) \(r.score) \(r.reasons.map { "\($0.key):\($0.points)" }.sorted())"
    }

    func expected(_ f: Fixture) -> String { "\(f.verdict) \(f.score) \(f.reasons.sorted())" }

    /// 全フィクスチャが Node と同じ結果になる / every fixture gives the same result as in Node
    func testAllFixturesInJavaScriptCore() throws {
        let engine = try makeEngine()
        let fixtures = try Self.loadFixtures()
        XCTAssertGreaterThanOrEqual(fixtures.count, 34)
        for f in fixtures {
            let r = try engine.check(jsMail: f.mail, provider: f.provider)
            XCTAssertEqual(summary(r), expected(f), f.name)
            for reason in r.reasons {
                for lang in ["ja", "en"] {
                    let s = engine.text(reason.key, lang: lang, params: reason.params)
                    XCTAssertFalse(s.contains("{") || s == reason.key, "\(f.name) \(reason.key) \(lang): \(s)")
                }
            }
        }
    }

    /// samples/*.eml を Swift で解析した結果が fixtures.json の mail と一致し、判定も一致する
    /// parsing samples/*.eml in Swift yields the fixture's mail object and the same verdict
    func testSamplesThroughSwiftParser() throws {
        let engine = try makeEngine()
        let fixtures = try Self.loadFixtures()
        let dir = try XCTUnwrap(Self.bundle.url(forResource: "samples", withExtension: nil))
        let files = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "eml" }
        XCTAssertEqual(files.count, 12)
        func norm(_ s: String) -> String { s.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ") }
        for file in files {
            let f = try XCTUnwrap(fixtures.first { $0.name == file.lastPathComponent }, file.lastPathComponent)
            // Mail の rawData は CRLF。両方の改行で試す / Mail's rawData uses CRLF: try both line endings
            let lf = try Data(contentsOf: file)
            let crlf = Data(String(decoding: lf, as: UTF8.self).replacingOccurrences(of: "\n", with: "\r\n").utf8)
            for data in [lf, crlf] {
                let mail = MIMEParser.parse(data)
                XCTAssertEqual(mail.authResults.map(norm), (f.mail["authResults"] as? [String] ?? []).map(norm), f.name)
                XCTAssertEqual(mail.from, f.mail["from"] as? String, f.name)
                XCTAssertEqual(mail.replyTo, f.mail["replyTo"] as? String ?? "", f.name)
                XCTAssertEqual(mail.subject, f.mail["subject"] as? String, f.name)
                XCTAssertEqual(mail.text, f.mail["text"] as? String, f.name)
                XCTAssertEqual(mail.html, f.mail["html"] as? String, f.name)
                XCTAssertEqual(summary(try engine.check(mail, provider: f.provider)), expected(f), f.name)
                // Mac では受信サービスをヘッダーから推定する / on the Mac the provider is detected from the headers
                let auto = try engine.check(mail, provider: "auto")
                XCTAssertEqual(summary(auto), expected(f), "\(f.name) (auto)")
                XCTAssertEqual(auto.provider, f.provider, "\(f.name) provider")
            }
        }
    }

    func testRelayAddressFromRawMail() throws {
        let raw = """
        Authentication-Results: dmarc.icloud.com; dmarc=pass header.from=privaterelay.appleid.com\r
        Authentication-Results: spf.icloud.com; spf=pass smtp.mailfrom=privaterelay.appleid.com\r
        From: "Amazon.co.jp" <support_at_amaz0n-co-jp_com_p4t9w2r6yx_9f8e@privaterelay.appleid.com>\r
        Subject: =?ISO-2022-JP?B?GyRCJSIlKyUmJXMlSCQsRGQ7XyQ1JGwkXiQ3JD8bKEI=?=\r
        Content-Type: text/html; charset=utf-8\r
        \r
        <a href="https://amaz0n-co-jp.com/signin">sign in</a>\r
        """
        let mail = MIMEParser.parse(Data(raw.utf8))
        XCTAssertEqual(mail.subject, "アカウントが停止されました")
        let r = try makeEngine().check(mail)
        XCTAssertEqual(r.provider, "icloud")
        XCTAssertEqual(r.verdict, .DANGER)
        XCTAssertTrue(r.reasons.contains { $0.key == "r.relay" && $0.params["original"] == "support@amaz0n-co-jp.com" })
        XCTAssertTrue(r.reasons.contains { $0.key == "r.lookalike_from" })
    }
}
