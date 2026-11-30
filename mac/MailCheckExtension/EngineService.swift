// EngineService.swift — one JavaScriptCore engine for the whole extension, used from one serial queue
// 拡張機能全体で判定エンジンを1つだけ使う（JSContext はスレッドセーフではないので1本のキューで順番に）

import Foundation

final class EngineService {
    static let shared = EngineService()
    private let queue = DispatchQueue(label: "local.mailcheck.engine")
    private var engine: MailCheckEngine?

    /// body をエンジンのキューで実行して結果を返す。このキューの中から呼ばないこと（デッドロック）
    /// Runs body on the engine queue and returns its result. Never call this from inside body (deadlock).
    func run<T>(_ body: (MailCheckEngine) throws -> T) throws -> T {
        try queue.sync {
            if engine == nil { engine = try MailCheckEngine(bundle: Bundle(for: EngineService.self)) }
            return try body(engine!)
        }
    }
}
