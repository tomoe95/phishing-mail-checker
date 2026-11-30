// MessageActionHandler.swift — judges each new Inbox message and colours it
// 受信トレイに届いた新着メールを判定し、偽物は赤・要注意は黄色にする
//   DANGER  -> red background + red flag
//   CAUTION -> yellow background + yellow flag
//   others  -> no change

import Foundation
import MailKit
import os

final class MessageActionHandler: NSObject, MEMessageActionHandler {
    static let shared = MessageActionHandler()

    private let log = Logger(subsystem: "local.mailcheck.MailExtension", category: "actions")

    func decideAction(for message: MEMessage, completionHandler: @escaping (MEMessageActionDecision?) -> Void) {
        // 本文がまだ無ければ、ダウンロード後にもう一度呼んでもらう / ask again once the body is downloaded
        guard let raw = message.rawData else {
            completionHandler(.invokeAgainWithBody)
            return
        }
        // MailKit が知っている差出人・宛先（無ければ後でヘッダーから）/ MailKit's addresses (headers are the fallback)
        let kitFrom = message.fromAddress.addressString
        let kitRecipients = (message.toAddresses + message.ccAddresses).compactMap { $0.addressString }
        DispatchQueue.global(qos: .utility).async { [self] in
            let decision = decide(raw, kitFrom: kitFrom, kitRecipients: kitRecipients)
            completionHandler(decision)
        }
    }

    private func decide(_ raw: Data, kitFrom: String?, kitRecipients: [String]) -> MEMessageActionDecision? {
        let mail = MIMEParser.parse(raw)
        do {
            // 自分宛ての自分の控えだけ判定しない（MailScreening.swift 参照）/ only my own copies are skipped
            guard let result = try EngineService.shared.run({ engine in
                try MailScreening.judge(mail, kitFrom: kitFrom, kitRecipients: kitRecipients, engine: engine)
            }) else {
                log.notice("skipped: own copy (sent to myself, no Authentication-Results)")
                return nil
            }
            // 件名や差出人は記録しない / never log message contents
            log.notice("verdict=\(result.verdict.rawValue, privacy: .public) score=\(result.score) provider=\(result.provider ?? "unknown", privacy: .public)")
            return MarkPolicy.decision(for: result.verdict)
        } catch {
            log.error("check failed: \(String(describing: error), privacy: .public)")
            return nil
        }
    }
}

enum MarkPolicy {
    static func actions(for verdict: CheckResult.Verdict) -> [MEMessageAction] {
        switch verdict {
        case .DANGER: return [.setBackgroundColor(.red), .flag(.red)]
        case .CAUTION: return [.setBackgroundColor(.yellow), .flag(.yellow)]
        case .OFFICIAL, .UNKNOWN: return []
        }
    }

    static func decision(for verdict: CheckResult.Verdict) -> MEMessageActionDecision? {
        let a = actions(for: verdict)
        return a.isEmpty ? nil : .actions(a)
    }
}
