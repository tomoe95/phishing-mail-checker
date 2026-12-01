// SecurityHandler.swift — shows a warning banner above an opened 🔴 / 🟡 message, "Why" opens the reasons
// 開いた 🔴 / 🟡 のメールの上に警告バナーを出し、「判定の理由」で理由のパネルを開く
//
// PROTOTYPE. Uses Mail's message-security extension point (made for S/MIME-style add-ons):
//   - decoding: we never change the message; the original data is returned unchanged with a banner,
//     and nothing at all (nil) for normal mail, own copies and real encrypted / signed mail.
//   - encoding (sending): Checker-chan never signs or encrypts — it always answers "can't".

import Foundation
import MailKit
import os

final class SecurityHandler: NSObject, MEMessageSecurityHandler {
    static let shared = SecurityHandler()
    private let log = Logger(subsystem: "local.mailcheck.MailExtension", category: "banner")

    // MARK: - opening a message (MEMessageDecoder)

    nonisolated func decodedMessage(forMessageData data: Data) -> MEDecodedMessage? {
        let lang = MailCheckEngine.preferredLanguage
        do {
            guard let banner = try EngineService.shared.run({ engine in
                try MessageBanner.make(for: data, engine: engine, lang: lang)
            }) else { return nil }
            log.notice("banner verdict=\(banner.verdict, privacy: .public)")   // never subject / sender / body
            let security = MEMessageSecurityInformation(signers: [], isEncrypted: false,
                                                        signingError: nil, encryptionError: nil)
            return MEDecodedMessage(data: data, securityInformation: security, context: banner.contextData,
                                    banner: MEDecodedMessageBanner(title: banner.title,
                                                                   primaryActionTitle: banner.buttonTitle,
                                                                   // not closable: try to keep the warning visible
                                                                   // (Mail hid it after "Why" while it was dismissable)
                                                                   dismissable: false))
        } catch {
            log.error("banner check failed: \(String(describing: error), privacy: .public)")
            return nil
        }
    }

    // MARK: - the "Why" panel

    func extensionViewController(messageContext context: Data) -> MEExtensionViewController? {
        guard let content = BannerContent.from(contextData: context) else { return nil }
        return ReasonsViewController(content: content)
    }

    func primaryActionClicked(forMessageContext context: Data,
                              completionHandler: @escaping (MEExtensionViewController?) -> Void) {
        completionHandler(extensionViewController(messageContext: context))
    }

    func extensionViewController(signers messageSigners: [MEMessageSigner]) -> MEExtensionViewController? {
        nil   // we never sign anything
    }

    // MARK: - sending (MEMessageEncoder): never sign or encrypt

    func getEncodingStatus(for message: MEMessage, composeContext: MEComposeContext,
                           completionHandler: @escaping (MEOutgoingMessageEncodingStatus) -> Void) {
        completionHandler(MEOutgoingMessageEncodingStatus(canSign: false, canEncrypt: false,
                                                          securityError: nil, addressesFailingEncryption: []))
    }

    func encode(_ message: MEMessage, composeContext: MEComposeContext,
                completionHandler: @escaping (MEMessageEncodingResult) -> Void) {
        completionHandler(MEMessageEncodingResult(encodedMessage: nil, signingError: nil, encryptionError: nil))
    }
}
