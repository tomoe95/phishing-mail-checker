// MessageBanner.swift — what the banner above an opened message says (no MailKit here, so it can be unit-tested)
// 開いたメールの上に出すバナーの中身を決める（MailKit を使わないのでテストしやすい）
//
// Shown for 🔴 DANGER, 🟡 CAUTION and ✅ OFFICIAL (⚪ normal mail gets none). Never for:
//   - encrypted / signed mail (S/MIME, PGP/MIME): those belong to real security extensions and must not be touched
//   - my own copies (same rule as the colouring, see MailScreening.swift)

import Foundation

/// バナーとパネルに出す内容（Mail がバナーの context として保存し、パネルを開くときに返してくる）
/// Banner + panel content. Mail stores it as the banner's context and hands it back when the panel opens.
public struct BannerContent: Codable, Equatable {
    public let verdict: String       // "DANGER" | "CAUTION" | "OFFICIAL"
    public let title: String         // banner line, e.g. "🔴 Checker-chan: Likely fake · Score 130"
    public let buttonTitle: String   // "Why" / "判定の理由"
    public let headline: String      // "🔴 Likely fake"
    public let advice: String
    public let reasons: [String]     // "+30 Link points to a raw IP address…"

    public var contextData: Data { (try? JSONEncoder().encode(self)) ?? Data() }
    public static func from(contextData: Data) -> BannerContent? {
        try? JSONDecoder().decode(BannerContent.self, from: contextData)
    }
}

public enum MessageBanner {
    public static let productName = "Checker-chan"

    /// 暗号化・署名されたメールか（一番外側の Content-Type で判断）/ encrypted or signed at the top level?
    public static func isCryptographic(_ data: Data) -> Bool {
        let top = MIMEParser.Part(bytes: [UInt8](data)[...])
        let (type, params) = top.contentType
        switch type {
        case "multipart/signed", "multipart/encrypted",
             "application/pkcs7-mime", "application/x-pkcs7-mime":
            return true
        default:
            // PGP/MIME announces itself with a protocol parameter
            return (params["protocol"] ?? "").lowercased().contains("pgp")
        }
    }

    /// 判定結果 → バナー（🔴 / 🟡 / ✅、⚪ は出さない）/ result -> banner content (DANGER / CAUTION / OFFICIAL)
    public static func content(for r: CheckResult, engine: MailCheckEngine, lang: String) -> BannerContent? {
        let icon: String
        switch r.verdict {
        case .DANGER: icon = "🔴"
        case .CAUTION: icon = "🟡"
        case .OFFICIAL: icon = "✅"
        case .UNKNOWN: return nil
        }
        func t(_ key: String, _ params: [String: String] = [:]) -> String { engine.text(key, lang: lang, params: params) }
        let verdictText = t("verdict.\(r.verdict.rawValue)")
        let score = t("addon.score", ["score": String(r.score)])
        // 公式メールに「スコア 0」は不要 / no "Score 0" on verified official mail
        let title = r.verdict == .OFFICIAL ? "\(icon) \(productName): \(verdictText)"
                                           : "\(icon) \(productName): \(verdictText) · \(score)"
        return BannerContent(
            verdict: r.verdict.rawValue,
            title: title,
            buttonTitle: t("addon.why"),
            headline: "\(icon) \(verdictText)",
            advice: t("addon.advice.\(r.verdict.rawValue)"),
            reasons: r.reasons.map { ($0.points > 0 ? "+\($0.points)  " : "✓  ") + t($0.key, $0.params) })
    }

    /// 生のメール → バナー（出さない場合は nil）/ raw message -> banner content, or nil for "no banner"
    public static func make(for data: Data, engine: MailCheckEngine, lang: String) throws -> BannerContent? {
        if isCryptographic(data) { return nil }
        let mail = MIMEParser.parse(data)
        guard let r = try MailScreening.judge(mail, kitFrom: nil, kitRecipients: nil, engine: engine) else { return nil }
        return content(for: r, engine: engine, lang: lang)
    }
}
