// ContentView.swift — UI text exists in Japanese and English

import SwiftUI
import UniformTypeIdentifiers

/// アプリの表示テキスト（日英）/ app UI strings (ja + en)
enum L10n {
    static let lang = MailCheckEngine.preferredLanguage
    private static let table: [String: (ja: String, en: String)] = [
        "title": ("Checker-chan", "Checker-chan"),
        "intro": ("新しく届いたメールを判定し、偽物の可能性が高いメールを赤、要注意のメールを黄色で表示します（旗も付けます）。",
                  "Checker-chan checks every new Inbox message in Mail. Likely fakes turn red, suspicious mail turns yellow, and both get a flag."),
        "howto": ("有効にする方法", "How to turn it on"),
        "step1": ("1. メール App を開く", "1. Open the Mail app"),
        "step2": ("2. メール → 設定… → 機能拡張", "2. Mail → Settings… → Extensions"),
        "step3": ("3. 「Checker-chan」にチェックを入れる", "3. Tick “Checker-chan”"),
        "note": ("判定はすべてこの Mac の中で行われ、メールの内容が外部に送られることはありません。受信トレイの新着メールだけが対象です。",
                 "Everything runs on this Mac — no mail content leaves it. Only new messages arriving in the Inbox are checked."),
        "openMail": ("メールを開く", "Open Mail"),
        "tryFile": (".eml ファイルを判定…", "Check an .eml file…"),
        "score": ("スコア", "Score"),
        "noReasons": ("怪しい点は見つかりませんでした", "No warning signs found"),
        "error": ("判定できませんでした", "Couldn't check this file"),
    ]
    static func s(_ key: String) -> String {
        guard let e = table[key] else { return key }
        return lang == "ja" ? e.ja : e.en
    }
}

struct ContentView: View {
    @State private var importing = false
    @State private var result: (CheckResult, [String])?
    @State private var errorText: String?
    @State private var engine: MailCheckEngine? = try? MailCheckEngine(bundle: .main)

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(L10n.s("title")).font(.largeTitle.bold())
            Text(L10n.s("intro")).fixedSize(horizontal: false, vertical: true)
            GroupBox(L10n.s("howto")) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(L10n.s("step1")); Text(L10n.s("step2")); Text(L10n.s("step3"))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(4)
            }
            Text(L10n.s("note")).font(.callout).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button(L10n.s("openMail")) {
                    if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.mail") {
                        NSWorkspace.shared.openApplication(at: url, configuration: .init())
                    }
                }
                Button(L10n.s("tryFile")) { importing = true }
            }
            if let res = result { resultView(res.0, res.1) }
            if let e = errorText { Text("\(L10n.s("error")): \(e)").foregroundStyle(.red) }
            Spacer(minLength: 0)
        }
        .padding(24)
        .fileImporter(isPresented: $importing,
                      allowedContentTypes: [UTType(filenameExtension: "eml") ?? .data, .data]) { picked in
            check(picked)
        }
    }

    @ViewBuilder private func resultView(_ r: CheckResult, _ lines: [String]) -> some View {
        let (icon, color): (String, Color) = {
            switch r.verdict {
            case .DANGER: return ("🔴", .red)
            case .CAUTION: return ("🟡", .yellow)
            case .OFFICIAL: return ("✅", .green)
            case .UNKNOWN: return ("⚪", .gray)
            }
        }()
        VStack(alignment: .leading, spacing: 6) {
            Text("\(icon) \(engine?.text("verdict.\(r.verdict.rawValue)", lang: L10n.lang) ?? r.verdict.rawValue)  ·  \(L10n.s("score")) \(r.score)")
                .font(.title3.bold())
            if lines.isEmpty { Text(L10n.s("noReasons")) }
            ForEach(lines, id: \.self) { Text("• \($0)").fixedSize(horizontal: false, vertical: true) }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.15), in: RoundedRectangle(cornerRadius: 8))
    }

    private func check(_ picked: Result<URL, Error>) {
        result = nil; errorText = nil
        do {
            let url = try picked.get()
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            guard let engine else { throw MailCheckEngineError.missingResource("Engine.js") }
            let mail = MIMEParser.parse(try Data(contentsOf: url))
            let r = try engine.check(mail, provider: "auto")
            // 公式判定の理由（0点）も表示する / also show 0-point reasons such as why it is official
            let lines = r.reasons.map {
                ($0.points > 0 ? "+\($0.points)  " : "") + engine.text($0.key, lang: L10n.lang, params: $0.params)
            }
            result = (r, lines)
        } catch {
            errorText = String(describing: error)
        }
    }
}
