// MailCheckEngine.swift — runs the unchanged addon/Engine.js + addon/Data.js in JavaScriptCore
// 判定ルールは addon/Engine.js だけが正。ここでは JavaScriptCore で実行するだけ。
// The rules live only in addon/Engine.js; this file just runs it.

import Foundation
import JavaScriptCore

public struct CheckReason: Decodable, Equatable {
    public let points: Int
    public let key: String
    public let params: [String: String]

    enum CodingKeys: String, CodingKey { case points, key, params }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        points = try c.decode(Int.self, forKey: .points)
        key = try c.decode(String.self, forKey: .key)
        // params values are strings or numbers in JS -> keep them as text
        let raw = (try? c.decode([String: JSONScalar].self, forKey: .params)) ?? [:]
        params = raw.mapValues { $0.text }
    }
}

/// JSON の文字列か数値 / a JSON string or number
private struct JSONScalar: Decodable {
    let text: String
    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let s = try? c.decode(String.self) { text = s }
        else if let d = try? c.decode(Double.self) { text = d == d.rounded() ? String(Int(d)) : String(d) }
        else if let b = try? c.decode(Bool.self) { text = String(b) }
        else { text = "" }
    }
}

public struct CheckResult: Decodable, Equatable {
    public enum Verdict: String, Decodable { case OFFICIAL, UNKNOWN, CAUTION, DANGER }
    public let verdict: Verdict
    public let score: Int
    public let reasons: [CheckReason]
    public let provider: String?
}

public enum MailCheckEngineError: Error, CustomStringConvertible {
    case missingResource(String)
    case javaScript(String)
    case badResult(String)

    public var description: String {
        switch self {
        case .missingResource(let n): return "missing bundle resource \(n)"
        case .javaScript(let m): return "JavaScript error: \(m)"
        case .badResult(let m): return "unexpected engine result: \(m)"
        }
    }
}

/// JSContext はスレッドセーフではないので、1つのインスタンスを同時に使わないこと
/// JSContext is not thread-safe: don't use one instance from several threads at once.
public final class MailCheckEngine {
    private let context: JSContext
    private var lastError: String?

    public init(engineSource: String, dataSource: String) throws {
        guard let ctx = JSContext() else { throw MailCheckEngineError.javaScript("cannot create JSContext") }
        context = ctx
        ctx.exceptionHandler = { [weak self] _, exc in self?.lastError = exc?.toString() ?? "unknown" }
        try run(engineSource, name: "Engine.js")
        try run(dataSource, name: "Data.js")
        try run("""
            function __mailcheckRun(mail, provider) {
              return JSON.stringify(MailCheck.check(mail, MAILCHECK_CONFIG, provider));
            }
            """, name: "glue.js")
        guard ctx.objectForKeyedSubscript("MailCheck")?.isObject == true,
              ctx.objectForKeyedSubscript("MAILCHECK_CONFIG")?.isObject == true else {
            throw MailCheckEngineError.javaScript("MailCheck / MAILCHECK_CONFIG not defined")
        }
    }

    /// バンドルに同梱した Engine.js / Data.js から作る / load Engine.js + Data.js from a bundle
    public convenience init(bundle: Bundle) throws {
        func load(_ name: String) throws -> String {
            guard let url = bundle.url(forResource: name, withExtension: "js") else {
                throw MailCheckEngineError.missingResource("\(name).js")
            }
            return try String(contentsOf: url, encoding: .utf8)
        }
        try self.init(engineSource: load("Engine"), dataSource: load("Data"))
    }

    private func run(_ source: String, name: String) throws {
        lastError = nil
        context.evaluateScript(source, withSourceURL: URL(fileURLWithPath: name))
        if let e = lastError { throw MailCheckEngineError.javaScript("\(name): \(e)") }
    }

    /// MailCheck.check(mail, MAILCHECK_CONFIG, provider)
    /// provider: "gmail" | "outlook" | "icloud" | "auto" (detect from the topmost Authentication-Results)
    public func check(_ mail: ParsedMail, provider: String = "auto") throws -> CheckResult {
        try check(jsMail: mail.jsObject, provider: provider)
    }

    /// fixtures.json の mail をそのまま渡す用 / for passing fixture objects as-is
    public func check(jsMail: [String: Any], provider: String) throws -> CheckResult {
        lastError = nil
        let fn = context.objectForKeyedSubscript("__mailcheckRun")
        let out = fn?.call(withArguments: [jsMail, provider])
        if let e = lastError { throw MailCheckEngineError.javaScript(e) }
        guard let json = out?.toString(), let data = json.data(using: .utf8) else {
            throw MailCheckEngineError.badResult("no output")
        }
        do {
            return try JSONDecoder().decode(CheckResult.self, from: data)
        } catch {
            throw MailCheckEngineError.badResult(String(describing: error))
        }
    }

    /// MailCheck.t(MAILCHECK_MESSAGES, key, lang, params) — lang: "ja" | "en"
    public func text(_ key: String, lang: String, params: [String: String] = [:]) -> String {
        let mc = context.objectForKeyedSubscript("MailCheck")
        let msgs = context.objectForKeyedSubscript("MAILCHECK_MESSAGES")
        let r = mc?.invokeMethod("t", withArguments: [msgs as Any, key, lang, params])
        return r?.toString() ?? key
    }

    /// 端末の言語から "ja" / "en" / pick "ja" or "en" from the user's languages
    public static var preferredLanguage: String {
        (Locale.preferredLanguages.first ?? "en").hasPrefix("ja") ? "ja" : "en"
    }
}
