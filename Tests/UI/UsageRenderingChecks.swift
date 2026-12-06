import AppKit
import SwiftUI
import AgentSwoopCore
import CodexSwoopCore

/// Offscreen-only synthetic rendering of the per-profile usage block. No NSWindow, activation,
/// ProfileManager, process or real metadata; every number below is fictional.
@main struct UsageRenderingChecks {
    @MainActor static func main() throws {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let now = Date(timeIntervalSince1970: 1_791_800_000)
        let subject = UsageSubject(provider: .codex, profileID: UUID())

        func window(_ id: String, _ minutes: Int?, used: Double, resetsIn: TimeInterval?) -> QuotaWindow {
            QuotaWindow(id: id, durationMinutes: minutes, usedPercent: used, resetsAt: resetsIn.map { now.addingTimeInterval($0) }, measuredAt: now)!
        }
        func snapshot(_ limits: [QuotaLimit], age: TimeInterval = 20, availability: UsageAvailability = .available,
                      balance: UsageBalance? = nil, allowed: Bool? = nil) -> UsageSnapshot {
            var value = UsageSnapshot(subject: subject, source: .codexAppServer, availability: availability)
            let measured = now.addingTimeInterval(-age)
            value.measurement = UsageMeasurement(limits: limits, balance: balance, plan: "plus", usageAllowed: allowed, measuredAt: measured, staleAfter: 900)
            value.lastSuccess = measured
            return value
        }
        func bare(_ availability: UsageAvailability) -> UsageSnapshot { UsageSnapshot(subject: subject, source: .codexAppServer, availability: availability) }
        let general = QuotaLimit(id: "codex", name: nil, windows: [window("primary", 300, used: 28.1, resetsIn: 8_000), window("secondary", 10_080, used: 59, resetsIn: 3 * 86_400 + 5_000)])
        let model = QuotaLimit(id: "gpt_special", name: "Special model with a rather long fictional name", windows: [window("primary", 300, used: 91, resetsIn: 1_200)])
        func makeCases() -> [(String, UsageSnapshot)] {
            [
            ("two-windows", snapshot([general])),
            ("one-window", snapshot([QuotaLimit(id: "codex", name: nil, windows: [window("secondary", 10_080, used: 12, resetsIn: 86_400)])])),
            ("three-plus-model", snapshot([QuotaLimit(id: "codex", name: nil, windows: [window("primary", 300, used: 5, resetsIn: 600), window("secondary", 10_080, used: 80, resetsIn: 90_000), window("tertiary", 1_440, used: 99, resetsIn: 30)]), model], balance: UsageBalance(text: "12.50", unlimited: false))),
            ("critical", snapshot([QuotaLimit(id: "codex", name: nil, windows: [window("primary", 300, used: 97, resetsIn: 3_000)])])),
            ("stale", snapshot([general], age: 4_000)),
            ("reset-passed", snapshot([QuotaLimit(id: "codex", name: nil, windows: [window("primary", 300, used: 90, resetsIn: -120), window("secondary", 10_080, used: 40, resetsIn: 50_000)])], age: 300)),
            ("timeout-keeps-numbers", snapshot([general], age: 700, availability: .unavailable(.timeout))),
            ("not-allowed", snapshot([general], allowed: false)),
            ("reading", { var value = bare(.pending); value.isRefreshing = true; return value }()),
            ("not-configured", bare(.notConfigured)),
            ("awaiting-data", bare(.awaitingData)),
            ("auth-required", bare(.authenticationRequired)),
            ("unverified", bare(.unverified(.accountNotAttributable))),
            ("same-account", bare(.unverified(.sameAccountAsAnotherProfile))),
            ("rate-limited", bare(.rateLimited(until: now.addingTimeInterval(900)))),
            ("unavailable", bare(.unavailable(.executableMissing))),
            ("cursor-unified-exhausted", {
                var value = UsageSnapshot(subject: UsageSubject(provider: .cursor, profileID: UUID()), source: .cursorWeb, availability: .available)
                let measured = now.addingTimeInterval(-20)
                let weekly = QuotaWindow(id: "weekly_included", durationMinutes: 10_080, usedPercent: 100, resetsAt: now.addingTimeInterval(2 * 86_400), measuredAt: measured)!
                value.measurement = UsageMeasurement(
                    limits: [QuotaLimit(id: "included", name: nil, windows: [weekly], detail: L10n.text("usage.cursor.weekly.help"))],
                    balance: UsageBalance(text: "$0.00", unlimited: false, label: L10n.text("usage.cursor.additionalMonthly")),
                    extraBalances: [UsageBalance(text: "$0.00", unlimited: false, label: L10n.text("usage.cursor.creditBalance"))],
                    plan: "Premium", measuredAt: measured, staleAfter: 1_800, attribution: .webDashboard(.cursor))
                value.lastSuccess = measured
                return value
            }()),
            ("cursor-legacy-monthly", {
                var value = UsageSnapshot(subject: UsageSubject(provider: .cursor, profileID: UUID()), source: .cursorWeb, availability: .available)
                let measured = now.addingTimeInterval(-45)
                let reset = now.addingTimeInterval(15 * 86_400)
                let included = QuotaWindow(id: "monthly_cycle", durationMinutes: nil, usedPercent: 40, resetsAt: reset, measuredAt: measured)!
                let auto = QuotaWindow(id: "monthly_cycle", durationMinutes: nil, usedPercent: 20, resetsAt: reset, measuredAt: measured)!
                let api = QuotaWindow(id: "monthly_cycle", durationMinutes: nil, usedPercent: 60, resetsAt: reset, measuredAt: measured)!
                value.measurement = UsageMeasurement(
                    limits: [
                        QuotaLimit(id: "included", name: nil, windows: [included]),
                        QuotaLimit(id: "cursor_models", name: L10n.text("usage.cursor.pool.cursorModels"), windows: [auto]),
                        QuotaLimit(id: "other_models", name: L10n.text("usage.cursor.pool.otherModels"), windows: [api]),
                    ],
                    balance: UsageBalance(text: "$12.34 of $50.00", unlimited: false, label: L10n.text("usage.cursor.onDemand")),
                    plan: "pro", measuredAt: measured, staleAfter: 1_800, attribution: .webDashboard(.cursor))
                value.lastSuccess = measured
                return value
            }()),
            ("claude-stale-web", {
                var value = UsageSnapshot(subject: UsageSubject(provider: .claudeDesktop, profileID: UUID()), source: .claudeStatusLine, availability: .available)
                let measured = now.addingTimeInterval(-4_000)
                let w5 = QuotaWindow(id: "five_hour", durationMinutes: 300, usedPercent: 67, resetsAt: now.addingTimeInterval(7_200), measuredAt: measured)!
                let w7 = QuotaWindow(id: "seven_day", durationMinutes: 10_080, usedPercent: 81, resetsAt: now.addingTimeInterval(3 * 86_400), measuredAt: measured)!
                value.measurement = UsageMeasurement(limits: [QuotaLimit(id: "claude", name: nil, windows: [w5, w7])],
                                                     plan: "pro", measuredAt: measured, staleAfter: 900,
                                                     accountLabel: "b•••@example.com", attribution: .webDashboard(.claude))
                value.lastSuccess = measured
                return value
            }()),
            ("claude-free-no-usage", {
                var value = UsageSnapshot(subject: UsageSubject(provider: .claudeDesktop, profileID: UUID()), source: .claudeStatusLine, availability: .available)
                let measured = now.addingTimeInterval(-20)
                value.measurement = UsageMeasurement(limits: [], plan: "free", measuredAt: measured, staleAfter: 900,
                                                     accountLabel: "a•••@example.com", attribution: .webDashboard(.claude))
                value.lastSuccess = measured
                return value
            }()),
            ]
        }
        var rendered = 0
        var stateCount = 0
        for language in [AppLanguage.english, .russian, .uzbek] {
            L10n.setSessionLanguage(language)
            let cases = makeCases()
            stateCount = cases.count
            for (name, value) in cases {
                guard let model = UsagePresentation.model(for: value, now: now) else { fatalError("no model for \(name)") }
                for scheme in [ColorScheme.light, .dark] {
                    for width in [310.0, 402.0] {
                        let view = VStack(alignment: .leading, spacing: 8) {
                            Text("FICTIONAL DATA · UI CHECK").font(.caption2).foregroundStyle(.secondary)
                            Text("Fictional Personal").lineLimit(1).truncationMode(.middle)
                            UsageModelView(model: model, now: now, refreshHelp: "Refresh", expandAdditional: name == "three-plus-model", setUp: {}) {}
                            Divider()
                            Text(String(repeating: "Long fictional account name ", count: 5)).lineLimit(1).truncationMode(.middle)
                        }.padding(12).frame(width: width + 24).background(scheme == .dark ? Color(nsColor: .darkGray) : Color(nsColor: .white))
                            .environment(\.colorScheme, scheme)
                        NSApplication.shared.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
                        let host = NSHostingView(rootView: view)
                        host.appearance = NSApplication.shared.appearance
                        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
                        let size = host.fittingSize
                        guard size.width <= width + 25, size.height > 60, size.height < 700 else { fatalError("Invalid synthetic layout for \(name): \(size)") }
                        host.frame = NSRect(origin: .zero, size: size)
                        host.layoutSubtreeIfNeeded()
                        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
                        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { fatalError("No offscreen bitmap") }
                        host.cacheDisplay(in: host.bounds, to: rep)
                        guard let png = rep.representation(using: .png, properties: [:]), png.count > 1000 else { fatalError("Blank rendering") }
                        try png.write(to: output.appendingPathComponent("\(language.rawValue)-\(name)-\(scheme == .dark ? "dark" : "light")-\(Int(width)).png"))
                        rendered += 1
                    }
                }
            }
        }
        print("PASS \(rendered) offscreen Usage renders: \(stateCount) states, EN/RU/UZ-Latn, narrow and normal width, Light/Dark. No windows created or activated.")
    }
}
