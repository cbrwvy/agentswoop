import Foundation
import Darwin
import CodexSwoopCore

// Fictional values only. No process launch, native account transport or credential access.
func fictionalUsage(_ id: String = "fictional-plus-scope", used: Double = 28, weekly: Bool = true) -> Data {
    let primary: [String: Any] = ["usedPercent": used, "windowDurationMins": 300, "resetsAt": Date().addingTimeInterval(3600).timeIntervalSince1970]
    var bucket: [String: Any] = ["limitId": "codex", "primary": primary, "planType": "plus"]
    if weekly { bucket["secondary"] = ["usedPercent": 59, "windowDurationMins": 10080] }
    return try! JSONSerialization.data(withJSONObject: ["accountId": id, "rateLimits": bucket])
}
extension CoreChecks {
    @MainActor static func usageChecks(base: URL, run: @MainActor (String, @MainActor () async throws -> Void) async -> Void) async {
        func root(_ name: String) -> URL { base.appendingPathComponent("usage-" + name) }
        func json(_ string: String) -> Data { Data(string.utf8) }
        for (used, remaining) in [(0.0, 100.0), (100, 0), (28, 72), (28.125, 71.875), (-5, 100), (125, 0)] {
            await run("Usage parsing: fictional used \(used) becomes remaining \(remaining)") {
                let parsed = try UsageDecoder.initial(fictionalUsage(used: used), at: Date())
                try expect(parsed.buckets[0].primary?.remainingPercent == remaining, "Normalize remaining without reversing meaning")
                if used == 28.125 { try expect(parsed.buckets[0].primary?.remainingText == "71.875% left", "Source precision retained") }
            }
        }
        for raw in ["true", "\"50\"", "null", "1e999"] {
            await run("Usage parsing: rejects malformed percentage \(raw)") {
                do { _ = try UsageDecoder.initial(json("{\"rateLimits\":{\"primary\":{\"usedPercent\":\(raw)}}}"), at: Date()); throw CheckFailure(description: "Bad percentage accepted") } catch is CheckFailure { throw CheckFailure(description: "Bad percentage accepted") } catch {}
            }
        }
        await run("Usage parsing: rejects non-finite model values") {
            for n in [Double.nan, Double.infinity, -Double.infinity] {
                do { _ = try UsageWindow(usedPercent: n, durationMinutes: nil, resetsAt: nil, observedAt: Date()); throw CheckFailure(description: "Nonfinite accepted") }
                catch UsageFailure.invalidData {}
            }
        }
        for (minutes, title) in [(300, "5h"), (10080, "Weekly"), (15, "15 min")] {
            await run("Usage parsing: single actual window \(title), missing reset and unknown plan") {
                let value = try UsageDecoder.initial(json("{\"rateLimits\":{\"primary\":{\"usedPercent\":20,\"windowDurationMins\":\(minutes)},\"planType\":\"fictional-future-plan\"}}"), at: Date())
                try expect(value.buckets[0].windows.count == 1 && value.buckets[0].windows[0].title == title && value.buckets[0].windows[0].resetsAt == nil && value.buckets[0].plan == nil && value.accountScope == nil, "No inferred reset, plan, identity or missing window")
            }
        }
        for raw in ["0", "-1", "1.5", "1e99"] {
            await run("Usage parsing: rejects invalid duration \(raw)") {
                do { _ = try UsageDecoder.initial(json("{\"rateLimits\":{\"primary\":{\"usedPercent\":20,\"windowDurationMins\":\(raw)}}}"), at: Date()); throw CheckFailure(description: "Bad duration accepted") } catch UsageFailure.invalidData {}
            }
        }
        await run("Usage parsing: reviewed plan variants remain metadata, invalid reset and contradictory IDs fail") {
            let data = json("{\"rateLimits\":{\"planType\":\"self_serve_business_prolite\",\"primary\":{\"usedPercent\":25}}}")
            try expect(try UsageDecoder.initial(data, at: Date()).buckets[0].plan == "self_serve_business_prolite", "Known reviewed wire plan is retained")
            for reset in ["-1", "0", "253402300800", "true"] {
                do { _ = try UsageDecoder.initial(json("{\"rateLimits\":{\"primary\":{\"usedPercent\":20,\"resetsAt\":\(reset)}}}"), at: Date()); throw CheckFailure(description: "Bad reset accepted") }
                catch UsageFailure.invalidData {}
            }
            do { _ = try UsageDecoder.initial(json("{\"rateLimitsByLimitId\":{\"codex\":{\"limitId\":\"other\"}}}"), at: Date()); throw CheckFailure(description: "Contradictory ID accepted") }
            catch UsageFailure.invalidData {}
            let extreme = try UsageWindow(usedPercent: 1e300, durationMinutes: nil, resetsAt: nil, observedAt: Date())
            try expect(extreme.remainingText == "0% left" && extreme.remainingPercent == 0, "Text and bar clamp agree")
        }
        await run("Usage parsing: keyed buckets override legacy; credits never become windows") {
            let data = json("{\"rateLimits\":{\"primary\":{\"usedPercent\":0}},\"rateLimitsByLimitId\":{\"codex_other\":{\"primary\":{\"usedPercent\":80,\"windowDurationMins\":60}},\"codex\":{\"secondary\":{\"usedPercent\":59,\"windowDurationMins\":10080},\"credits\":{\"remainingPercent\":99},\"individualLimit\":{\"remainingPercent\":90}}}}")
            let value = try UsageDecoder.initial(data, at: Date())
            try expect(value.buckets.map(\.limitID) == ["codex", "codex_other"] && value.buckets[0].windows.count == 1 && value.buckets[0].windows[0].remainingPercent == 41 && value.buckets[1].windows[0].remainingPercent == 20, "Buckets are separate, no legacy fallback or credit mixing")
        }
        await run("Usage parsing: sparse omitted, explicit null and metadata null differ; freshness is per window") {
            let oldDate = Date().addingTimeInterval(-400)
            let base = try UsageDecoder.initial(fictionalUsage(), at: oldDate)
            let update = try UsageDecoder.rolling(json("{\"rateLimits\":{\"limitId\":\"codex\",\"primary\":{\"usedPercent\":40},\"planType\":null}}"), previous: base, at: Date())
            try expect(update.buckets[0].secondary == base.buckets[0].secondary && update.buckets[0].plan == "plus", "Omitted window and unavailable metadata retained")
            try expect(update.buckets[0].secondary?.isFresh(at: Date(), ttl: 300) == false, "Sparse update does not renew retained window")
            let cleared = try UsageDecoder.rolling(json("{\"rateLimits\":{\"limitId\":\"codex\",\"secondary\":null}}"), previous: update, at: Date())
            try expect(cleared.buckets[0].secondary == nil && cleared.buckets[0].primary == update.buckets[0].primary, "Explicit null clears window")
            try expect(try UsageDecoder.initial(json("{\"rateLimits\":{\"secondary\":null}}"), at: Date()).buckets[0].windows.isEmpty, "Initial missing data is empty")
        }
        await run("Usage parsing: malformed JSON is a data error and rolling buckets are bounded") {
            do { _ = try UsageDecoder.initial(json("not-json"), at: Date()); throw CheckFailure(description: "Malformed JSON accepted") }
            catch UsageFailure.invalidData {}
            let buckets = (0..<64).map { UsageBucket(limitID: "fictional-\($0)") }
            do { _ = try UsageDecoder.rolling(json("{\"rateLimits\":{\"limitId\":\"fictional-overflow\"}}"), previous: DecodedUsage(accountScope: nil, buckets: buckets), at: Date()); throw CheckFailure(description: "Unbounded rolling cache") }
            catch UsageFailure.invalidData {}
        }
    }
}
