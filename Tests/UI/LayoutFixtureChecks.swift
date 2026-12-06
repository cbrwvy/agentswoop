import AppKit
import SwiftUI
import AgentSwoopCore
import CodexSwoopCore

/// Offscreen layout fixtures for a menu with five or more provider sections. Everything here is
/// synthetic: sections are drawn from the production row components, nothing is registered in the
/// provider registry, no process is started and no storage is read.
@main struct LayoutFixtureChecks {
    struct Fixture {
        let name: String
        let subtitle: String
        let usage: UsageSnapshot?
        let running: Bool
        var setUp = false
        var experimental = false
        var expandAdditional = false
        /// Cursor: no supported usage interface (AS-007): one honest line and a dashboard link, no numbers, no refresh.
        var cursorLink = false
    }
    struct Group { let title: String; let symbol: String; let installed: Bool; let profiles: [Fixture]; var caption: String? = nil; var canAdd = true }

    @MainActor static func main() throws {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        let now = Date(timeIntervalSince1970: 1_791_800_000)
        let subject = UsageSubject(provider: .codex, profileID: UUID())

        func window(_ id: String, _ minutes: Int?, used: Double, resetsIn: TimeInterval?) -> QuotaWindow {
            QuotaWindow(id: id, durationMinutes: minutes, usedPercent: used, resetsAt: resetsIn.map { now.addingTimeInterval($0) }, measuredAt: now)!
        }
        func snapshot(_ limits: [QuotaLimit], plan: String?, age: TimeInterval = 40, balance: UsageBalance? = nil) -> UsageSnapshot {
            var value = UsageSnapshot(subject: subject, source: .codexAppServer, availability: .available)
            let measured = now.addingTimeInterval(-age)
            value.measurement = UsageMeasurement(limits: limits, balance: balance, plan: plan, usageAllowed: nil, measuredAt: measured, staleAfter: 900)
            value.lastSuccess = measured
            return value
        }
        func bare(_ availability: UsageAvailability) -> UsageSnapshot { UsageSnapshot(subject: subject, source: .claudeStatusLine, availability: availability) }
        // Antigravity: parsed by the production decoder from a reply shaped like the real `agy usage --json`.
        let agyReply = """
        {"status":"SUCCESS","num_turns":0,"usage":{"total_tokens":0},"command":{"name":"usage","data":{"groups":[
         {"name":"Gemini Models","description":"Models within this group: Gemini 4 Neon, Gemini 4 Carbon","buckets":[
          {"id":"gemini-weekly","window":"weekly","remaining_fraction":0.62,"reset_time":"2026-10-17T07:30:10Z"},
          {"id":"gemini-5h","window":"5h","remaining_fraction":1,"reset_time":"2026-10-12T12:30:10Z"}]},
         {"name":"Claude and GPT models","description":"Models within this group: Claude Opus 5.5, Claude Sonnet 5.5","buckets":[
          {"id":"3p-weekly","window":"weekly","remaining_fraction":0.339,"reset_time":"2026-10-15T06:59:03Z"},
          {"id":"3p-5h","window":"5h","remaining_fraction":0.08,"reset_time":"2026-10-12T14:00:00Z"}]},
         {"name":"A third future group with a very long descriptive name","buckets":[
          {"id":"x-weekly","window":"weekly","remaining_fraction":0.5,"reset_time":"2026-10-16T00:00:00Z"}]}]}}}
        """
        func antigravitySnapshot(_ json: String) -> UsageSnapshot {
            var value = UsageSnapshot(subject: UsageSubject(provider: .antigravity, profileID: UUID()), source: .antigravityCLI, availability: .available)
            let measured = now.addingTimeInterval(-40)
            guard case let .measurement(m) = AntigravityUsageDecoder.decode(Data(json.utf8), now: measured) else { fatalError("fixture reply must decode") }
            value.measurement = m; value.lastSuccess = measured
            return value
        }
        let general = QuotaLimit(id: "general", name: nil, windows: [window("five_hour", 300, used: 28, resetsIn: 8_000), window("seven_day", 10_080, used: 59, resetsIn: 3 * 86_400 + 5_000)])
        var models: [QuotaLimit] = []
        for index in 1...8 {
            let step = Double(index)
            let primary = window("primary", 300, used: step * 11, resetsIn: step * 1_800)
            let secondary = window("secondary", 10_080, used: step * 9, resetsIn: step * 40_000)
            models.append(QuotaLimit(id: "model\(index)", name: "Fictional model \(index) with a long descriptive name", windows: [primary, secondary]))
        }
        let cursorUnified: UsageSnapshot = {
            var value = UsageSnapshot(subject: UsageSubject(provider: .cursor, profileID: UUID()), source: .cursorWeb, availability: .available)
            let measured = now.addingTimeInterval(-30)
            let weekly = QuotaWindow(id: "weekly_included", durationMinutes: 10_080, usedPercent: 100, resetsAt: now.addingTimeInterval(2 * 86_400), measuredAt: measured)!
            value.measurement = UsageMeasurement(
                limits: [QuotaLimit(id: "included", name: nil, windows: [weekly], detail: L10n.text("usage.cursor.weekly.help"))],
                balance: UsageBalance(text: "$0.00", unlimited: false, label: L10n.text("usage.cursor.additionalMonthly")),
                extraBalances: [UsageBalance(text: "$0.00", unlimited: false, label: L10n.text("usage.cursor.creditBalance"))],
                plan: "Premium", measuredAt: measured, staleAfter: 1_800, accountLabel: "a•••@example.com", attribution: .webDashboard(.cursor))
            value.lastSuccess = measured
            return value
        }()
        let claudeWebFirst: UsageSnapshot = {
            var value = UsageSnapshot(subject: UsageSubject(provider: .claudeDesktop, profileID: UUID()), source: .claudeStatusLine, availability: .available)
            let measured = now.addingTimeInterval(-30)
            value.measurement = UsageMeasurement(limits: [general], plan: "pro", measuredAt: measured, staleAfter: 900,
                                                 accountLabel: "b•••@example.com", attribution: .webDashboard(.claude))
            value.lastSuccess = measured
            return value
        }()
        let claudeWebSecond: UsageSnapshot = {
            var value = UsageSnapshot(subject: UsageSubject(provider: .claudeDesktop, profileID: UUID()), source: .claudeStatusLine, availability: .available)
            let measured = now.addingTimeInterval(-2_000)
            let w = [window("five_hour", 300, used: 12, resetsIn: 14_000), window("seven_day", 10_080, used: 25, resetsIn: 5 * 86_400)]
            value.measurement = UsageMeasurement(limits: [QuotaLimit(id: "claude", name: nil, windows: w)], plan: "max", measuredAt: measured, staleAfter: 900,
                                                 accountLabel: "c•••@example.com", attribution: .webDashboard(.claude))
            value.lastSuccess = measured
            return value
        }()
        let groups: [Group] = [
            Group(title: "Codex", symbol: "sparkles", installed: true, profiles: [
                Fixture(name: "Personal", subtitle: "Default account", usage: snapshot([general], plan: "plus", balance: UsageBalance(text: "12.50", unlimited: false)), running: true),
                Fixture(name: "Team workspace with a very long fictional profile name that must not wrap", subtitle: "Separate profile", usage: snapshot([general], plan: "enterprise", age: 4_000), running: false),
                Fixture(name: "Free tier", subtitle: "Separate profile", usage: snapshot([QuotaLimit(id: "general", name: nil, windows: [window("monthly", 43_200, used: 10, resetsIn: 20 * 86_400)])], plan: "free"), running: false),
            ]),
            Group(title: "Claude Desktop", symbol: "bubble.left.and.bubble.right", installed: true, profiles: [
                Fixture(name: "Main account", subtitle: "b•••@example.com", usage: claudeWebFirst, running: true),
                Fixture(name: "Second account", subtitle: "c•••@example.com", usage: claudeWebSecond, running: false, experimental: true),
                Fixture(name: "Research", subtitle: "Separate profile · Experimental", usage: bare(.notConnected), running: false, setUp: true, experimental: true),
            ]),
            Group(title: "Claude Code CLI", symbol: "terminal", installed: true, profiles: [
                Fixture(name: "Main account", subtitle: "Default account · Sessions running: 2", usage: snapshot([general], plan: "pro"), running: true),
                Fixture(name: "Client project", subtitle: "client@example.net", usage: bare(.unavailable(.cacheCorrupted)), running: false),
            ]),
            Group(title: "Antigravity", symbol: "wand.and.stars", installed: true, profiles: [
                Fixture(name: "Main account", subtitle: "Default account", usage: antigravitySnapshot(agyReply), running: true),
            ], caption: L10n.text("agent.section.singleAccount"), canAdd: false),
            Group(title: "Cursor", symbol: "cursorarrow.rays", installed: true, profiles: [
                Fixture(name: "Main account", subtitle: "Default account · a•••@example.com", usage: cursorUnified, running: false),
                Fixture(name: "Client work with a very long fictional profile name", subtitle: "client@example.org", usage: bare(.notConnected), running: true, setUp: true, experimental: true),
            ]),
            Group(title: "Fixture Alpha", symbol: "cpu", installed: true, profiles: [
                Fixture(name: "Many model limits", subtitle: "Separate profile", usage: snapshot([general] + models, plan: "ultra"), running: false, expandAdditional: true),
            ]),
            Group(title: "Fixture Beta", symbol: "cube", installed: false, profiles: [
                Fixture(name: "Not installed yet", subtitle: "Separate profile", usage: nil, running: false),
            ]),
            Group(title: "Fixture Gamma", symbol: "bolt", installed: true, profiles: [
                Fixture(name: "Rate limited", subtitle: "Separate profile", usage: bare(.rateLimited(until: now.addingTimeInterval(900))), running: false),
                Fixture(name: "Same account elsewhere", subtitle: "Separate profile", usage: bare(.unverified(.sameAccountAsAnotherProfile)), running: true),
            ]),
        ]

        @MainActor func row(_ fixture: Fixture, isCLI: Bool) -> some View {
            let model = UsagePresentation.model(for: fixture.usage, now: now)
            return ProfileRowChrome(symbol: "person.crop.circle", plan: model?.plan, running: fixture.running) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 4) {
                        Text(fixture.name).font(.system(size: 13, weight: .medium)).lineLimit(1).truncationMode(.middle)
                        if fixture.experimental { Image(systemName: "flask").font(.system(size: 10, weight: .semibold)).foregroundStyle(.orange) }
                    }
                    Text(fixture.subtitle).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                }
            } open: {
                OpenButton(title: L10n.text(isCLI ? "agent.action.newSession" : "agent.action.open"),
                           help: isCLI ? "New Session" : "Open",
                           busy: fixture.name.hasPrefix("Same")) {}
            } menu: {
                NativeAccountMenu(title: "Manage", label: "Manage", symbol: "ellipsis.circle", activation: 0, items: [AccountMenuItem(title: "Edit") {}])
            } usage: {
                if let model {
                    UsageModelView(model: model, now: now, refreshHelp: "Refresh", expandAdditional: fixture.expandAdditional,
                                   setUp: fixture.setUp ? {} : nil) {}
                }
            }
        }

        let activeStyle = NSScroller.preferredScrollerStyle
        let activeScrollerWidth = MenuMetrics.verticalScrollerWidth(for: activeStyle)
        let styleLabel = activeStyle == .overlay ? "overlay" : "legacy"
        let scrollbarOnly = CommandLine.arguments.contains("--scrollbar-only")

        @MainActor func menu(_ content: [Group], width: CGFloat, scrolling: Bool) -> some View {
            let maxHeight = MenuMetrics.listMaxHeight(availableScreenHeight: 900)
            let trailingMargin = MenuMetrics.scrollContentTrailingMargin(
                scrollerStyle: activeStyle,
                scrollerWidth: activeScrollerWidth,
                isScrollable: scrolling
            )
            return VStack(alignment: .leading, spacing: 8) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(L10n.text("agent.title")).font(.headline)
                        Spacer()
                        Image(systemName: "arrow.clockwise")
                        Image(systemName: "gearshape")
                    }
                    Divider()
                }
                .padding(.horizontal, MenuMetrics.popoverHorizontalPadding)
                ScrollView(.vertical, showsIndicators: true) {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(content.enumerated()), id: \.offset) { index, group in
                            if index > 0 { Divider() }
                            VStack(alignment: .leading, spacing: 2) {
                                ProviderSectionHeader(title: group.title, icon: nil, symbol: group.symbol, count: group.profiles.count,
                                                      detail: "Version 1.0 (informational)", installed: group.installed,
                                                      notInstalledLabel: L10n.text("agent.status.missing")) {
                                    if group.canAdd {
                                        Button {} label: { Image(systemName: "plus") }.buttonStyle(.borderless)
                                    }
                                }
                                if let caption = group.caption { Text(caption).font(.caption2).foregroundStyle(.secondary).lineLimit(1).padding(.leading, MenuMetrics.iconColumn + 6) }
                                ForEach(Array(group.profiles.enumerated()), id: \.offset) { _, profile in
                                    row(profile, isCLI: group.title == "Claude Code CLI")
                                }
                            }
                        }
                    }
                    .padding(.vertical, 2)
                    .padding(.trailing, trailingMargin)
                }
                .padding(.leading, MenuMetrics.popoverHorizontalPadding)
                .padding(.trailing, MenuMetrics.scrollViewTrailingMargin)
                .frame(height: scrolling ? maxHeight : nil)
                .frame(maxHeight: scrolling ? maxHeight : nil)
                .clipped()
                VStack(alignment: .leading, spacing: 8) {
                    Divider()
                    HStack { Spacer(); Image(systemName: "power").foregroundStyle(.secondary) }
                }
                .padding(.horizontal, MenuMetrics.popoverHorizontalPadding)
            }
            .padding(.vertical, MenuMetrics.popoverVerticalPadding)
            .frame(width: width)
        }

        let fiveProviders = groups.filter { ["Codex", "Claude Desktop", "Claude Code CLI", "Antigravity", "Cursor"].contains($0.title) }
        precondition(fiveProviders.count == 5)
        let cases: [(String, [Group], Bool)] = [
            ("five-providers-scroll", fiveProviders, true),
            ("five-providers-full", fiveProviders, false),
            ("six-providers-scroll", groups, true),
            ("six-providers-full", groups, false),
            ("one-provider", Array(groups.prefix(1)), false),
        ]
        var rendered = 0
        if !scrollbarOnly {
            for language in [AppLanguage.english, .russian, .uzbek] {
                L10n.setSessionLanguage(language)
                for (name, content, scrolling) in cases {
                    for width in [MenuMetrics.preferredWidth, MenuMetrics.minimumWidth] {
                        for scheme in [ColorScheme.light, .dark] {
                            let view = menu(content, width: width, scrolling: scrolling)
                                .background(scheme == .dark ? Color(red: 0.12, green: 0.12, blue: 0.12) : Color.white)
                                .environment(\.colorScheme, scheme)
                            NSApplication.shared.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
                            let host = NSHostingView(rootView: view)
                            host.appearance = NSApplication.shared.appearance
                            RunLoop.main.run(until: Date().addingTimeInterval(0.08))
                            let size = host.fittingSize
                            guard size.width == width, size.height > 120, size.height <= (scrolling ? 760 : 2_400) else {
                                fatalError("Invalid layout \(name) \(language.rawValue) \(width): \(size)")
                            }
                            host.frame = NSRect(origin: .zero, size: size)
                            host.layoutSubtreeIfNeeded()
                            RunLoop.main.run(until: Date().addingTimeInterval(0.08))
                            guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { fatalError("No bitmap") }
                            host.cacheDisplay(in: host.bounds, to: rep)
                            guard let png = rep.representation(using: .png, properties: [:]), png.count > 1000 else { fatalError("Blank rendering") }
                            try png.write(to: output.appendingPathComponent("\(language.rawValue)-\(name)-\(Int(width))-\(scheme == .dark ? "dark" : "light").png"))
                            rendered += 1
                        }
                    }
                }
            }
        }

        // AS-014 scrollbar overlap regression checks inside an offscreen (never shown) NSWindow so AppKit
        // materializes the real NSScrollView, NSClipView, vertical NSScroller and NSPopUpButton controls.
        func findViews<T: NSView>(_ type: T.Type, in view: NSView) -> [T] {
            var found: [T] = []
            if let match = view as? T { found.append(match) }
            for child in view.subviews { found.append(contentsOf: findViews(type, in: child)) }
            return found
        }

        var scrollbarVerified = 0
        L10n.setSessionLanguage(.english)
        for (name, content) in [("five-providers-scroll", fiveProviders), ("six-providers-scroll", groups)] {
            for width in [MenuMetrics.preferredWidth, MenuMetrics.minimumWidth] {
                for scheme in [ColorScheme.light, .dark] {
                    let view = menu(content, width: width, scrolling: true)
                        .background(scheme == .dark ? Color(red: 0.12, green: 0.12, blue: 0.12) : Color.white)
                        .environment(\.colorScheme, scheme)
                    let appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
                    NSApplication.shared.appearance = appearance
                    let host = NSHostingView(rootView: view)
                    host.appearance = appearance
                    RunLoop.main.run(until: Date().addingTimeInterval(0.05))
                    let size = host.fittingSize
                    guard size.width == width, size.height > 120, size.height <= 760 else {
                        fatalError("Invalid scrollbar layout \(name) \(width) \(styleLabel): \(size)")
                    }
                    let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
                    window.appearance = appearance
                    window.contentView = host
                    host.frame = NSRect(origin: .zero, size: size)
                    window.layoutIfNeeded()
                    RunLoop.main.run(until: Date().addingTimeInterval(0.08))

                    let scrollViews = findViews(NSScrollView.self, in: host)
                    guard let sv = scrollViews.first else { fatalError("Missing NSScrollView in \(name)") }
                    // In overlay mode, AppKit may briefly hide the scroller until scroll; flash to verify visible frame.
                    if sv.scrollerStyle == .overlay { sv.flashScrollers() }
                    sv.tile()
                    window.layoutIfNeeded()
                    RunLoop.main.run(until: Date().addingTimeInterval(0.05))

                    guard let vScroller = sv.verticalScroller else { fatalError("Missing vertical NSScroller in \(name)") }
                    guard !sv.hasHorizontalScroller else { fatalError("Unexpected horizontal scrollbar in \(name) \(width) \(styleLabel)") }
                    guard !vScroller.isHidden else { fatalError("Vertical scrollbar unexpectedly hidden in overflowing \(name) \(width) \(styleLabel)") }

                    let clipFrame = sv.contentView.convert(sv.contentView.bounds, to: host)
                    let docFrame = sv.documentView.map { $0.convert($0.bounds, to: host) } ?? .zero
                    let scrollerFrame = vScroller.convert(vScroller.bounds, to: host)
                    guard docFrame.width > 0, scrollerFrame.width >= MenuMetrics.minimumVerticalScrollerWidth else {
                        fatalError("Unexpected scroll frames in \(name): doc=\(docFrame) scroller=\(scrollerFrame)")
                    }
                    guard docFrame.width <= clipFrame.width + 0.5 else {
                        fatalError("Horizontal overflow in \(name) \(width) \(styleLabel): docW=\(docFrame.width) clipW=\(clipFrame.width)")
                    }
                    // Verify the vertical scrollbar stays at the outer trailing edge of the scroll view
                    // and never overlaps any profile menu (⋯) or action button inside the scroll content.
                    guard scrollerFrame.maxX >= host.bounds.maxX - MenuMetrics.scrollViewTrailingMargin - 1.5 else {
                        fatalError("Vertical scrollbar unexpectedly inset in \(name) \(width) \(styleLabel): scrollerMaxX=\(scrollerFrame.maxX) hostMaxX=\(host.bounds.maxX)")
                    }
                    let menus = findViews(NSPopUpButton.self, in: sv)
                    guard !menus.isEmpty else { fatalError("Expected profile menu buttons in \(name)") }
                    for menuButton in menus {
                        let btnFrame = menuButton.convert(menuButton.bounds, to: host)
                        guard btnFrame.maxX <= scrollerFrame.minX - MenuMetrics.scrollbarClearance + 0.5 else {
                            fatalError("Scrollbar overlaps profile menu button in \(name) \(width) \(styleLabel): btnMaxX=\(btnFrame.maxX) scrollerMinX=\(scrollerFrame.minX)")
                        }
                    }
                    let buttons = findViews(NSButton.self, in: sv)
                    guard !buttons.isEmpty else { fatalError("Expected action buttons in \(name)") }
                    for button in buttons {
                        let btnFrame = button.convert(button.bounds, to: host)
                        guard btnFrame.maxX <= scrollerFrame.minX - MenuMetrics.scrollbarClearance + 0.5 else {
                            fatalError("Scrollbar overlaps button in \(name) \(width) \(styleLabel): btnMaxX=\(btnFrame.maxX) scrollerMinX=\(scrollerFrame.minX)")
                        }
                    }

                    if name == "five-providers-scroll" {
                        // Force scroller visible for representative inspection render so scrollbar clearance is visually verifiable.
                        vScroller.alphaValue = 1.0
                        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { fatalError("No scrollbar bitmap") }
                        host.cacheDisplay(in: host.bounds, to: rep)
                        guard let png = rep.representation(using: .png, properties: [:]), png.count > 1000 else { fatalError("Blank scrollbar rendering") }
                        try png.write(to: output.appendingPathComponent("scrollbar-\(styleLabel)-\(Int(width))-\(scheme == .dark ? "dark" : "light").png"))
                    }
                    scrollbarVerified += 1
                }
            }
        }

        // Width, height and scrollbar gutter rules are pure and checked directly.
        precondition(MenuMetrics.width(availableScreenWidth: 1_280) == MenuMetrics.preferredWidth)
        precondition(MenuMetrics.width(availableScreenWidth: 380) == MenuMetrics.minimumWidth)
        precondition(MenuMetrics.width(availableScreenWidth: nil) == MenuMetrics.preferredWidth)
        precondition(MenuMetrics.listMaxHeight(availableScreenHeight: 650) == 420 && MenuMetrics.listMaxHeight(availableScreenHeight: 2_000) == 560)
        precondition(MenuMetrics.scrollHeight(contentHeight: 0, maxHeight: 560) == nil)
        precondition(MenuMetrics.scrollHeight(contentHeight: 320.4, maxHeight: 560) == 321)
        precondition(MenuMetrics.scrollHeight(contentHeight: 780, maxHeight: 560) == 560)
        precondition(MenuMetrics.scrollContentTrailingMargin(scrollerStyle: .overlay, scrollerWidth: 17, isScrollable: true) == 21)
        precondition(MenuMetrics.scrollContentTrailingMargin(scrollerStyle: .overlay, scrollerWidth: 17, isScrollable: false) == 21)
        precondition(MenuMetrics.scrollContentTrailingMargin(scrollerStyle: .legacy, scrollerWidth: 17, isScrollable: true) == 4)
        precondition(MenuMetrics.scrollContentTrailingMargin(scrollerStyle: .legacy, scrollerWidth: 17, isScrollable: false) == 21)
        precondition(MenuMetrics.scrollContentTrailingMargin(scrollerStyle: .overlay, scrollerWidth: 15, isScrollable: true) == 19)
        precondition(MenuMetrics.scrollContentTrailingMargin(scrollerStyle: .legacy, scrollerWidth: 15, isScrollable: true) == 4)
        print("PASS \(rendered) static layout renders + \(scrollbarVerified) scrollbar clearance checks (\(styleLabel), scrollerWidth=\(Int(activeScrollerWidth))pt): five real providers + fixture sections, 464 pt and 372 pt, Light/Dark.")
    }
}
