// MailScreening.swift — which messages the Mail extension judges (no MailKit here, so it can be unit-tested)
// どのメールを判定するか（MailKit を使わないのでテストしやすい）
//
// Rule: every message is judged, EXCEPT a copy of mail I sent to myself:
//   From (bare address, case-insensitive) is one of the To/Cc addresses
//   AND the message has no Authentication-Results header.
// Why the second condition: "I hacked your account" scams forge YOUR address as the sender. Those arrive
// through your provider, which stamps Authentication-Results (usually dmarc=fail) — they must still be judged.
// Mail without Authentication-Results from anyone else is judged too (the engine adds +15 r.no_auth and keeps
// checking look-alike domains, display names, links and wording).

import Foundation

public enum MailAddresses {
    /// `"Tanaka, Taro" <Taro@Example.com>, b@x.jp (work)` -> ["taro@example.com", "b@x.jp"]
    public static func bareAddresses(_ header: String) -> [String] {
        splitList(header).compactMap(bare)
    }

    /// `"Name" <A@B.com>` / `A@B.com` / `<a@b.com>` -> "a@b.com"; nil if it isn't an address
    public static func bare(_ raw: String) -> String? {
        var s = raw
        // group syntax "Friends: a@b;" -> "a@b"
        if let colon = topLevelIndex(of: ":", in: s) { s = String(s[s.index(after: colon)...]) }
        s = s.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ";")))
        if let lt = s.lastIndex(of: "<"), let gt = s.lastIndex(of: ">"), lt < gt {
            s = String(s[s.index(after: lt)..<gt])
        } else {
            s = s.replacingOccurrences(of: "\\([^)]*\\)", with: "", options: .regularExpression)  // comments
        }
        s = s.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"'")))
            .lowercased()
        guard let at = s.lastIndex(of: "@"), at != s.startIndex, s.index(after: at) != s.endIndex,
              !s.contains(" ") else { return nil }
        return s
    }

    /// split on commas that are not inside quotes, <...> or (...)
    static func splitList(_ s: String) -> [String] {
        var parts: [String] = [], cur = "", inQuote = false, angle = 0, paren = 0, escaped = false
        for c in s {
            if escaped { cur.append(c); escaped = false; continue }
            switch c {
            case "\\" where inQuote: escaped = true
            case "\"": inQuote.toggle()
            case "<" where !inQuote: angle += 1
            case ">" where !inQuote: angle = max(0, angle - 1)
            case "(" where !inQuote: paren += 1
            case ")" where !inQuote: paren = max(0, paren - 1)
            case "," where !inQuote && angle == 0 && paren == 0:
                parts.append(cur); cur = ""; continue
            default: break
            }
            cur.append(c)
        }
        parts.append(cur)
        return parts
    }

    private static func topLevelIndex(of ch: Character, in s: String) -> String.Index? {
        var inQuote = false, angle = 0
        for i in s.indices {
            let c = s[i]
            if c == "\"" { inQuote.toggle() }
            else if !inQuote && c == "<" { angle += 1 }
            else if !inQuote && c == ">" { angle -= 1 }
            else if !inQuote && angle == 0 && c == ch { return i }
        }
        return nil
    }
}

public enum MailScreening {
    /// From が To/Cc のどれかと同じ（表示名・大文字小文字は無視）/ From equals one of To/Cc (bare, case-insensitive)
    public static func isSentToSelf(from: String, recipients: [String]) -> Bool {
        guard let f = MailAddresses.bare(from) else { return false }
        return recipients.contains { MailAddresses.bare($0) == f }
    }

    /// - Parameters:
    ///   - kitFrom: MEMessage.fromAddress.addressString (nil -> parsed From header is used)
    ///   - kitRecipients: To + Cc addressString values from MailKit (nil or empty -> parsed To/Cc headers)
    public static func shouldSkip(_ mail: ParsedMail, kitFrom: String?, kitRecipients: [String]?) -> Bool {
        guard mail.authResults.isEmpty else { return false }   // stamped by a provider: always judge
        let from = (kitFrom?.isEmpty == false ? kitFrom : nil) ?? mail.from
        var recipients = (kitRecipients ?? []).filter { !$0.isEmpty }
        if recipients.isEmpty {
            recipients = MailAddresses.bareAddresses(mail.to) + MailAddresses.bareAddresses(mail.cc)
        }
        return isSentToSelf(from: from, recipients: recipients)
    }

    /// nil = skipped (my own copy); otherwise the engine's result with provider "auto"
    public static func judge(_ mail: ParsedMail, kitFrom: String?, kitRecipients: [String]?,
                             engine: MailCheckEngine) throws -> CheckResult? {
        if shouldSkip(mail, kitFrom: kitFrom, kitRecipients: kitRecipients) { return nil }
        return try engine.check(mail, provider: "auto")
    }
}
