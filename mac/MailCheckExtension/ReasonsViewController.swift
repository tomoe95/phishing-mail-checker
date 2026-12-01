// ReasonsViewController.swift — the panel behind the banner's "Why" button
// バナーの「判定の理由」ボタンで開くパネル

import MailKit
import SwiftUI

final class ReasonsViewController: MEExtensionViewController {
    private let content: BannerContent

    init(content: BannerContent) {
        self.content = content
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func loadView() {
        let host = NSHostingView(rootView: ReasonsView(content: content))
        host.frame = NSRect(x: 0, y: 0, width: 440, height: 320)
        view = host
        preferredContentSize = NSSize(width: 440, height: 320)
    }
}

private struct ReasonsView: View {
    let content: BannerContent
    /// Gmail アドオンと同じ色 / same colours as the Gmail add-on (Code.js VERDICT_COLOR)
    var color: Color {
        switch content.verdict {
        case "DANGER": return Color(red: 0xD9 / 255, green: 0x30 / 255, blue: 0x25 / 255)     // #d93025
        case "OFFICIAL": return Color(red: 0x13 / 255, green: 0x73 / 255, blue: 0x33 / 255)   // #137333
        default: return Color(red: 0xB0 / 255, green: 0x60 / 255, blue: 0x00 / 255)          // #b06000
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // 色付きの見出し帯 / coloured header band
            VStack(alignment: .leading, spacing: 6) {
                Text(content.headline).font(.title2.bold())
                Text(content.advice).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(.white)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(color)

            // 理由（薄い同系色の背景）/ reasons on a light tint of the same colour
            VStack(alignment: .leading, spacing: 8) {
                Text(content.buttonTitle).font(.headline)
                ScrollView {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(content.reasons, id: \.self) { line in
                            Text(line).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                Text("Checker-chan").font(.footnote).foregroundStyle(.secondary)
            }
            .padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(color.opacity(0.12))
        }
        .frame(minWidth: 400, minHeight: 260, alignment: .topLeading)
    }
}
