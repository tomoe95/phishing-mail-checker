// MIMEParser.swift — small RFC 5322 / MIME parser for mailcheck
// メールの生データ（RFC 5322 / MIME）を、判定エンジンに渡す形に変換する小さなパーサー
//
// Produces exactly what addon/Engine.js expects (see README "Architecture"):
//   authResults: ALL Authentication-Results values of the top-level header, in original order (top first)
//   from, replyTo, subject: unfolded + RFC 2047 decoded strings
//   text, html: concatenation of every text/plain and text/html part (like Python's msg.walk())

import Foundation

/// 判定エンジンに渡すメール / the mail object handed to Engine.js
public struct ParsedMail: Equatable {
    public var authResults: [String] = []
    public var from = ""
    public var replyTo = ""
    public var to = ""          // decoded To / Cc (used to recognise mail I sent to myself; not sent to the engine)
    public var cc = ""
    public var subject = ""
    public var text = ""
    public var html = ""

    /// JavaScriptCore に渡す辞書 / dictionary passed to JavaScriptCore
    public var jsObject: [String: Any] {
        ["authResults": authResults, "from": from, "replyTo": replyTo,
         "subject": subject, "text": text, "html": html]
    }
}

public enum MIMEParser {
    /// 本文が巨大なメールで正規表現が遅くならないように / keep regex work bounded on huge mails
    public static var maxBodyCharacters = 2_000_000

    // MARK: - public entry point

    public static func parse(_ data: Data) -> ParsedMail {
        let bytes = [UInt8](data)
        let part = Part(bytes: bytes[...])
        var mail = ParsedMail()
        mail.authResults = part.headerValues("authentication-results")
        mail.from = decodeHeader(part.headerValues("from").first ?? "")
        mail.replyTo = decodeHeader(part.headerValues("reply-to").first ?? "")
        mail.subject = decodeHeader(part.headerValues("subject").first ?? "")
        mail.to = part.headerValues("to").map(decodeHeader).joined(separator: ", ")
        mail.cc = part.headerValues("cc").map(decodeHeader).joined(separator: ", ")
        var text = "", html = ""
        collectBodies(part, text: &text, html: &html, depth: 0)
        mail.text = String(text.prefix(maxBodyCharacters))
        mail.html = String(html.prefix(maxBodyCharacters))
        return mail
    }

    // MARK: - one MIME entity (headers + body)

    struct Part {
        /// (lower-cased name, unfolded raw value) in original order
        var headers: [(name: String, value: String)] = []
        var body: ArraySlice<UInt8>

        init(bytes: ArraySlice<UInt8>) {
            let (headerBytes, body) = MIMEParser.splitHeaderBody(bytes)
            self.body = body
            self.headers = MIMEParser.parseHeaders(headerBytes)
        }

        func headerValues(_ name: String) -> [String] {
            headers.filter { $0.name == name }.map { $0.value }
        }

        var contentType: (type: String, params: [String: String]) {
            guard let raw = headerValues("content-type").first else { return ("text/plain", [:]) }
            let (value, params) = MIMEParser.parseParameterized(raw)
            return (value.isEmpty ? "text/plain" : value.lowercased(), params)
        }

        var transferEncoding: String {
            (headerValues("content-transfer-encoding").first ?? "")
                .trimmingCharacters(in: .whitespaces).lowercased()
        }
    }

    // MARK: - headers

    /// ヘッダーと本文の境目（最初の空行）/ split at the first empty line
    static func splitHeaderBody(_ b: ArraySlice<UInt8>) -> (ArraySlice<UInt8>, ArraySlice<UInt8>) {
        var i = b.startIndex
        // a part that starts with an empty line has no headers
        if i < b.endIndex, b[i] == 10 { return (b[i..<i], b[(i + 1)...]) }
        if i + 1 < b.endIndex, b[i] == 13, b[i + 1] == 10 { return (b[i..<i], b[(i + 2)...]) }
        while i < b.endIndex {
            if b[i] == 10 {
                let n = i + 1
                if n < b.endIndex, b[n] == 10 { return (b[b.startIndex..<i], b[(n + 1)...]) }
                if n + 1 < b.endIndex, b[n] == 13, b[n + 1] == 10 { return (b[b.startIndex..<i], b[(n + 2)...]) }
            }
            i += 1
        }
        return (b, b[b.endIndex...])
    }

    /// 折り返しを戻してヘッダーを並び順どおりに / unfold, keep the original order
    static func parseHeaders(_ bytes: ArraySlice<UInt8>) -> [(name: String, value: String)] {
        // RFC 6532 allows raw UTF-8 in headers; anything else is read as Latin-1 (bytes kept 1:1)
        let s = String(bytes: bytes, encoding: .utf8) ?? String(bytes: bytes, encoding: .isoLatin1) ?? ""
        var result: [(name: String, value: String)] = []
        var current: String?
        func flush() {
            guard let line = current, let colon = line.firstIndex(of: ":") else { return }
            let name = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            guard !name.isEmpty, !name.contains(" ") else { return }
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            result.append((name, value))
        }
        // Swift では "\r\n" が1文字なので先に揃える / in Swift "\r\n" is ONE Character: normalise first
        let normalized = s.replacingOccurrences(of: "\r\n", with: "\n")
        for rawLine in normalized.split(separator: "\n", omittingEmptySubsequences: false) {
            var line = String(rawLine)
            if line.hasSuffix("\r") { line.removeLast() }
            if let first = line.first, first == " " || first == "\t" {
                // 折り返し: 改行だけを取り除く / folding: only the line break is removed
                if current != nil { current! += line }
            } else {
                flush()
                current = line
            }
        }
        flush()
        return result
    }

    /// `text/html; charset="utf-8"` -> ("text/html", ["charset": "utf-8"])
    static func parseParameterized(_ raw: String) -> (String, [String: String]) {
        var params: [String: String] = [:]
        let chars = Array(raw)
        var i = 0
        func skipWS() { while i < chars.count, chars[i].isWhitespace { i += 1 } }
        var value = ""
        while i < chars.count, chars[i] != ";" { value.append(chars[i]); i += 1 }
        while i < chars.count {
            i += 1 // skip ';'
            skipWS()
            var key = ""
            while i < chars.count, chars[i] != "=", chars[i] != ";" { key.append(chars[i]); i += 1 }
            guard i < chars.count, chars[i] == "=" else { continue }
            i += 1
            skipWS()
            var v = ""
            if i < chars.count, chars[i] == "\"" {
                i += 1
                while i < chars.count, chars[i] != "\"" {
                    if chars[i] == "\\", i + 1 < chars.count { i += 1 }
                    v.append(chars[i]); i += 1
                }
                i += 1
                while i < chars.count, chars[i] != ";" { i += 1 }
            } else {
                while i < chars.count, chars[i] != ";" { v.append(chars[i]); i += 1 }
                v = v.trimmingCharacters(in: .whitespaces)
            }
            let k = key.trimmingCharacters(in: .whitespaces).lowercased()
            if !k.isEmpty, params[k] == nil { params[k] = v }
        }
        return (value.trimmingCharacters(in: .whitespaces), params)
    }

    // MARK: - RFC 2047 encoded-words

    private static let encodedWord = try! NSRegularExpression(
        pattern: "=\\?([^?\\s]+)\\?([BbQq])\\?([^?\\s]*)\\?=")

    /// `=?UTF-8?B?5qW95aSp?= <a@b.jp>` -> `楽天 <a@b.jp>`
    public static func decodeHeader(_ value: String) -> String {
        let ns = value as NSString
        let matches = encodedWord.matches(in: value, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return value }
        var out = ""
        var pending: (charset: String, bytes: [UInt8])?   // 続きの encoded-word をまとめて復号 / join adjacent words
        var last = 0
        func flushPending() {
            if let p = pending { out += decodeText(p.bytes, charset: p.charset) }
            pending = nil
        }
        for m in matches {
            let between = ns.substring(with: NSRange(location: last, length: m.range.location - last))
            let adjacent = pending != nil && between.allSatisfy { $0.isWhitespace }
            if !adjacent {
                flushPending()
                out += between
            }
            var charset = ns.substring(with: m.range(at: 1))
            if let star = charset.firstIndex(of: "*") { charset = String(charset[..<star]) } // RFC 2231 language
            let enc = ns.substring(with: m.range(at: 2)).uppercased()
            let payload = ns.substring(with: m.range(at: 3))
            let bytes = enc == "B" ? decodeBase64(Array(payload.utf8)) : decodeQ(payload)
            if let p = pending, p.charset.lowercased() == charset.lowercased() {
                pending = (p.charset, p.bytes + bytes)
            } else {
                flushPending()
                pending = (charset, bytes)
            }
            last = m.range.location + m.range.length
        }
        flushPending()
        out += ns.substring(from: last)
        return out
    }

    private static func decodeQ(_ s: String) -> [UInt8] {
        var out: [UInt8] = []
        let b = Array(s.utf8)
        var i = 0
        while i < b.count {
            if b[i] == UInt8(ascii: "_") { out.append(0x20); i += 1; continue }
            if b[i] == UInt8(ascii: "="), i + 2 < b.count, let h = hexValue(b[i + 1]), let l = hexValue(b[i + 2]) {
                out.append(h << 4 | l); i += 3; continue
            }
            out.append(b[i]); i += 1
        }
        return out
    }

    // MARK: - bodies

    static func collectBodies(_ part: Part, text: inout String, html: inout String, depth: Int) {
        guard depth < 30 else { return }   // 異常に深い入れ子は打ち切る / stop on absurd nesting
        let (ctype, params) = part.contentType
        if ctype.hasPrefix("multipart/") {
            guard let boundary = params["boundary"], !boundary.isEmpty else { return }
            for sub in splitMultipart(part.body, boundary: boundary) {
                collectBodies(Part(bytes: sub), text: &text, html: &html, depth: depth + 1)
            }
        } else if ctype == "message/rfc822" {
            // Python の msg.walk() と同じく添付メールの中も見る / like Python's walk(): look inside attached mails
            let inner = decodeTransfer(part.body, encoding: part.transferEncoding)
            collectBodies(Part(bytes: inner[...]), text: &text, html: &html, depth: depth + 1)
        } else if ctype == "text/plain" || ctype == "text/html" {
            let raw = decodeTransfer(part.body, encoding: part.transferEncoding)
            var s = decodeText(raw, charset: params["charset"] ?? "us-ascii")
            s = s.replacingOccurrences(of: "\r\n", with: "\n")
            if ctype == "text/plain" { text += s } else { html += s }
        }
    }

    /// multipart を各パートに分ける（区切り行の前の改行は区切りの一部）
    /// split a multipart body; the line break before a delimiter belongs to the delimiter
    static func splitMultipart(_ body: ArraySlice<UInt8>, boundary: String) -> [ArraySlice<UInt8>] {
        let delim = Array(("--" + boundary).utf8)
        var parts: [ArraySlice<UInt8>] = []
        var partStart: Int? = nil
        var i = body.startIndex
        var lineStart = body.startIndex
        while lineStart < body.endIndex {
            // find end of this line
            i = lineStart
            while i < body.endIndex, body[i] != 10 { i += 1 }
            let lineEnd = i                                  // index of '\n' or endIndex
            let next = i < body.endIndex ? i + 1 : body.endIndex
            if lineEnd - lineStart >= delim.count, body[lineStart..<(lineStart + delim.count)].elementsEqual(delim) {
                let rest = body[(lineStart + delim.count)..<lineEnd]
                let isClose = rest.starts(with: [45, 45])    // "--"
                let restOK = rest.dropFirst(isClose ? 2 : 0).allSatisfy { $0 == 32 || $0 == 9 || $0 == 13 }
                if restOK {
                    if let s = partStart {
                        // drop the CRLF / LF that precedes the delimiter line
                        var e = lineStart
                        if e > s, body[e - 1] == 10 { e -= 1 }
                        if e > s, body[e - 1] == 13 { e -= 1 }
                        parts.append(body[s..<e])
                    }
                    if isClose { return parts }
                    partStart = next
                }
            }
            lineStart = next
        }
        if let s = partStart, s < body.endIndex { parts.append(body[s..<body.endIndex]) } // missing close delimiter
        return parts
    }

    static func decodeTransfer(_ body: ArraySlice<UInt8>, encoding: String) -> [UInt8] {
        switch encoding {
        case "base64": return decodeBase64(Array(body))
        case "quoted-printable": return decodeQuotedPrintable(body)
        default: return Array(body)
        }
    }

    /// 改行や不正な文字を無視する寛容な base64 / lenient base64 (ignores line breaks and junk)
    static func decodeBase64(_ input: [UInt8]) -> [UInt8] {
        var out: [UInt8] = []
        out.reserveCapacity(input.count * 3 / 4)
        var acc: UInt32 = 0, bits = 0
        for c in input {
            let v: UInt32
            switch c {
            case 65...90: v = UInt32(c - 65)
            case 97...122: v = UInt32(c - 71)
            case 48...57: v = UInt32(c + 4)
            case 43, 45: v = 62   // + (and URL-safe -)
            case 47, 95: v = 63   // / (and URL-safe _)
            case 61: return out   // '=' padding: done
            default: continue
            }
            acc = (acc << 6) | v
            bits += 6
            if bits >= 8 {
                bits -= 8
                out.append(UInt8((acc >> UInt32(bits)) & 0xFF))
            }
        }
        return out
    }

    static func decodeQuotedPrintable(_ b: ArraySlice<UInt8>) -> [UInt8] {
        var out: [UInt8] = []
        out.reserveCapacity(b.count)
        var i = b.startIndex
        while i < b.endIndex {
            let c = b[i]
            if c == 61 { // '='
                // soft line break: "=\n", "=\r\n" (optionally with trailing spaces)
                var j = i + 1
                while j < b.endIndex, b[j] == 32 || b[j] == 9 { j += 1 }
                if j < b.endIndex, b[j] == 10 { i = j + 1; continue }
                if j + 1 < b.endIndex, b[j] == 13, b[j + 1] == 10 { i = j + 2; continue }
                if j == b.endIndex { break }
                if i + 2 < b.endIndex, let h = hexValue(b[i + 1]), let l = hexValue(b[i + 2]) {
                    out.append(h << 4 | l); i += 3; continue
                }
            }
            out.append(c); i += 1
        }
        return out
    }

    private static func hexValue(_ c: UInt8) -> UInt8? {
        switch c {
        case 48...57: return c - 48
        case 65...70: return c - 55
        case 97...102: return c - 87
        default: return nil
        }
    }

    // MARK: - charsets

    /// IANA の文字コード名で復号（UTF-8 / ISO-2022-JP / Shift_JIS / ISO-8859-x …）
    /// decode bytes using an IANA charset name; falls back to UTF-8, then Latin-1
    public static func decodeText(_ bytes: [UInt8], charset: String) -> String {
        let data = Data(bytes)
        if let enc = encoding(forCharset: charset), let s = String(data: data, encoding: enc) { return s }
        if let s = String(data: data, encoding: .utf8) { return s }
        // 誤った宣言の日本語メール / Japanese mail with a wrong or missing charset
        if bytes.contains(0x1B), let s = String(data: data, encoding: .iso2022JP) { return s }
        return String(decoding: bytes, as: UTF8.self)   // replacement characters for invalid bytes
    }

    static func encoding(forCharset raw: String) -> String.Encoding? {
        var name = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        // よくある別名 / common aliases CoreFoundation does not know
        let aliases = ["utf8": "utf-8", "x-sjis": "shift_jis", "sjis": "shift_jis", "shift-jis": "shift_jis",
                       "ms932": "windows-31j", "cp932": "windows-31j", "x-unknown": "utf-8", "unknown-8bit": "utf-8",
                       "ascii": "us-ascii", "latin1": "iso-8859-1"]
        if let a = aliases[name] { name = a }
        if name.isEmpty || name == "us-ascii" { return .utf8 }   // ASCII is a subset; real mail often lies
        let cf = CFStringConvertIANACharSetNameToEncoding(name as CFString)
        guard cf != kCFStringEncodingInvalidId else { return nil }
        return String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(cf))
    }
}
