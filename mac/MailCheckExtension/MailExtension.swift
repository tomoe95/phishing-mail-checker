// MailExtension.swift — principal class of the Mail extension (Info.plist NSExtensionPrincipalClass)
// Mail 拡張機能の入口 / entry point Mail instantiates

import MailKit

class MailExtension: NSObject, MEExtension {
    /// 新着メールに色と旗を付ける / colour + flag new Inbox mail
    func handlerForMessageActions() -> MEMessageActionHandler {
        MessageActionHandler.shared
    }

    /// 開いたメールの上の警告バナー（試作）/ warning banner above an opened message (prototype)
    func handlerForMessageSecurity() -> MEMessageSecurityHandler {
        SecurityHandler.shared
    }
}
