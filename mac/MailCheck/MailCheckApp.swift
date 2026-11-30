// MailCheckApp.swift — host app: explains how to enable the Mail extension, and can check an .eml file
// Mail 拡張機能の有効化手順を表示し、.eml ファイルを試しに判定できる小さなアプリ

import SwiftUI

@main
struct MailCheckApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .frame(minWidth: 520, minHeight: 460)
        }
        .windowResizability(.contentSize)
    }
}
