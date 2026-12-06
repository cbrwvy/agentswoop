import Foundation
import XCTest

/// Usage monitoring is read-only decoration. These checks keep it off the launch path and keep the
/// usage subsystem free of the things it must never do (inference, credentials, version gates).
final class UsageIndependenceTests: XCTestCase {
    private var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent() }
    private func source(_ path: String) throws -> String { try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8) }

    private func region(_ text: String, from start: String, to end: String) throws -> String {
        let lower = try XCTUnwrap(text.range(of: start), "missing \(start)")
        let upper = try XCTUnwrap(text.range(of: end, range: lower.upperBound..<text.endIndex), "missing \(end)")
        return String(text[lower.lowerBound..<upper.lowerBound])
    }

    func testOpenAndNewSessionNeverReadUsageState() throws {
        let workspace = try source("Sources/AgentSwoop/AgentWorkspace.swift")
        let launchPath = try region(workspace, from: "    // MARK: Open", to: "    // MARK: Claude Desktop sign-in guide")
        for forbidden in ["usage", "Usage", "snapshot", "freshness"] {
            XCTAssertFalse(launchPath.contains(forbidden), "the Open path must not depend on usage state (\(forbidden))")
        }
        for file in ["LaunchService", "ApplicationProvider", "ClaudeProviders", "AntigravityCursorProviders", "CodexProvider", "NativeSystemActions", "ProcessInspector"] {
            let text = try source("Sources/AgentSwoopCore/\(file).swift")
            XCTAssertFalse(text.contains("UsageSnapshot") || text.contains("UsageMonitor") || text.contains("UsageRefreshCoordinator"), "\(file) must not know about usage")
        }
    }

    func testAntigravityAndCursorUsageStayOffTheLaunchPathAndNeverPromptAModel() throws {
        for file in ["LaunchService", "ApplicationProvider", "AntigravityCursorProviders", "NativeSystemActions", "ProcessInspector"] {
            let text = try source("Sources/AgentSwoopCore/\(file).swift")
            for forbidden in ["AntigravityUsage", "CursorUsageFallback", "UsageTarget"] {
                XCTAssertFalse(text.contains(forbidden), "\(file) must not know about \(forbidden)")
            }
        }
        let agy = try source("Sources/AgentSwoopCore/Usage/AntigravityUsage.swift")
        // The only argument vectors the tool is ever started with.
        XCTAssertTrue(agy.contains("[\"usage\", \"--json\"]") && agy.contains("[\"-p\", \"/usage\", \"--output-format\", \"json\"]") && agy.contains("[\"--help\"]"))
        for forbidden in ["\"login\"", "\"logout\"", "\"--prompt\"", "\"--continue\"", "\"--dangerously-skip-permissions\"", "\"update\"", "\"install\"", "\"--version\"", "GEMINI_API_KEY\"]"] {
            XCTAssertFalse(agy.contains(forbidden), "the usage reader must not use \(forbidden)")
        }
        // AS-009: Cursor usage comes from its dashboard inside AgentSwoop's own web session. That session never
        // extracts, exports or forwards credentials: no cookie store access, no hand-built headers, no URLSession,
        // no Cursor/Claude state files, no browser profiles, no Keychain.
        for file in ["Sources/AgentSwoop/WebUsageSession.swift", "Sources/AgentSwoopCore/Usage/WebUsage.swift"] {
            let text = try source(file)
            for forbidden in ["httpCookieStore", "HTTPCookie", "allHTTPHeaderFields", "setValue(", "\"Cookie\"", "Authorization", "URLSession",
                              "state.vscdb", "WorkosCursorSessionToken", "sessionKey", "Cookies.binarycookies", "Keychain", "SecItem",
                              "customUserAgent", "applicationNameForUserAgent", ".default()", "nonPersistent"] {
                XCTAssertFalse(text.contains(forbidden), "\(file) must not contain \(forbidden)")
            }
        }
        let web = try source("Sources/AgentSwoop/WebUsageSession.swift")
        XCTAssertTrue(web.contains("WKWebsiteDataStore(forIdentifier:"), "a dedicated store, never the default one")
        XCTAssertTrue(web.contains("credentials: 'same-origin'") && web.contains("path.startsWith('/api/')"), "same-origin reads only")
        XCTAssertTrue(web.contains("allowsBackgroundNavigation") && web.contains("signInNavigationDecision"), "navigation is restricted")
        XCTAssertTrue(web.contains("blockedEmbeddedGoogleOAuth") && web.contains("uiDelegate"), "Google embedded OAuth attempts and popups are intercepted cleanly")
        let views = try source("Sources/AgentSwoop/ProviderViews.swift")
        XCTAssertTrue(views.contains("CursorUsageFallback.dashboardURL"), "the dashboard link stays available")
        for file in ["LaunchService", "ApplicationProvider", "AntigravityCursorProviders", "NativeSystemActions", "ProcessInspector"] {
            let text = try source("Sources/AgentSwoopCore/\(file).swift")
            XCTAssertFalse(text.contains("WebUsage"), "\(file) must not know about dashboard usage")
        }
    }

    func testOpenButtonsAreNeverDisabledByAnyState() throws {
        let views = try source("Sources/AgentSwoop/ProviderViews.swift")
        let button = try region(views, from: "struct OpenButton: View {", to: "struct ProviderSectionView")
        XCTAssertFalse(button.contains(".disabled("), "Open is always enabled")
        let menu = try source("Sources/AgentSwoop/MenuBarView.swift")
        let open = try region(menu, from: "OpenButton(title:", to: "NativeAccountMenu(title: L10n.text(\"menu.manage\"")
        XCTAssertFalse(open.contains(".disabled("))
        XCTAssertFalse(open.contains("usage"), "the Open button does not depend on usage")
    }

    func testUsageSubsystemNeverReadsCredentialsOrStartsInference() throws {
        let directory = root.appendingPathComponent("Sources/AgentSwoopCore/Usage")
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil).filter { $0.pathExtension == "swift" }
        XCTAssertGreaterThanOrEqual(files.count, 8)
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            for forbidden in ["auth.json", ".credentials", "Keychain", "SecItem", "URLSession", "api.anthropic.com", "chatgpt.com", "\"thread/start\"", "\"turn/start\"",
                              "\"account/login", "\"account/logout", "refreshToken\": true", "NSAppleScript", "osascript"] {
                XCTAssertFalse(text.contains(forbidden), "\(file.lastPathComponent) must not contain \(forbidden)")
            }
        }
        // The only app-server methods the usage exchange may issue.
        let protocolText = try String(contentsOf: directory.appendingPathComponent("CodexUsageProtocol.swift"), encoding: .utf8)
        let methods = Set(protocolText.components(separatedBy: "\"method\": \"").dropFirst().compactMap { $0.components(separatedBy: "\"").first })
        XCTAssertEqual(methods, ["initialize", "initialized", "account/read", "account/rateLimits/read"])
        XCTAssertTrue(protocolText.contains("\"refreshToken\": false"))
    }

    func testUsageNeverTouchesTheOwnersClaudeSettingsOutsideAnExplicitConsentFlow() throws {
        // Only the setup service may write settings.json, and only through apply/remove with a consent value.
        let directory = root.appendingPathComponent("Sources")
        var writers: [String] = []
        for case let url as URL in FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil) ?? NSEnumerator() where url.pathExtension == "swift" {
            let text = try String(contentsOf: url, encoding: .utf8)
            if text.contains("settings.json") && (text.contains("atomicWrite(") || text.contains(".write(to")) { writers.append(url.lastPathComponent) }
        }
        XCTAssertEqual(writers, ["StatusLineSetup.swift"])
        let setup = try source("Sources/AgentSwoopCore/Usage/StatusLineSetup.swift")
        XCTAssertTrue(setup.contains("guard consent.planFingerprint == plan.fingerprint"))
        let monitor = try source("Sources/AgentSwoop/UsageMonitor.swift")
        XCTAssertFalse(monitor.contains(".apply("), "monitoring never applies a setup by itself")
        let app = try source("Sources/AgentSwoop/AgentWorkspace.swift")
        XCTAssertEqual(app.components(separatedBy: "usage.setup.apply(").count - 1, 1)
        XCTAssertTrue(app.contains("NativeModalPresentation.run(alert) == .alertSecondButtonReturn"))
    }

    /// AS-008: the menu bar indicator, notifications and collapsible sections are display-only.
    func testAlertsAndIndicatorNeverStartRequestsSwitchAccountsOrTouchLaunching() throws {
        for file in ["UsageAlerts", "UsageAlertController"] {
            let text = try source("Sources/AgentSwoopCore/Usage/\(file).swift")
            for forbidden in ["Process(", "URLSession", "refreshNow", "refreshAllNow", "LaunchService", "AccountSwitching", "setTargets", "NSWorkspace"] {
                XCTAssertFalse(text.contains(forbidden), "\(file) must not use \(forbidden)")
            }
        }
        let indicator = try source("Sources/AgentSwoop/MenuBarIndicatorController.swift")
        XCTAssertFalse(indicator.contains("refresh(") || indicator.contains("refreshAll") || indicator.contains("LaunchService") || indicator.contains("open("))
        let notifier = try source("Sources/AgentSwoop/UsageNotifier.swift")
        XCTAssertEqual(notifier.components(separatedBy: "requestAuthorization").count - 1, 1, "one permission request site")
        let monitor = try source("Sources/AgentSwoop/UsageMonitor.swift")
        XCTAssertFalse(monitor.contains("requestPermission"), "the monitor never asks for permission by itself")
        let controller = try source("Sources/AgentSwoopCore/Usage/UsageAlertController.swift")
        let request = try region(controller, from: "public func setNotificationsEnabled", to: "/// Re-reads the system permission")
        XCTAssertTrue(request.contains("requestPermission"))
        XCTAssertEqual(controller.components(separatedBy: "requestPermission").count - 1, 1, "permission is requested only from the explicit enable action")
    }

    func testCollapsedSectionsOnlyHideRowsAndNeverDisableOpen() throws {
        let views = try source("Sources/AgentSwoop/ProviderViews.swift")
        XCTAssertFalse(views.contains(".disabled(collapsed") && views.contains("OpenButton"), "collapse does not disable anything")
        let workspace = try source("Sources/AgentSwoop/AgentWorkspace.swift")
        let launchPath = try region(workspace, from: "    // MARK: Open", to: "    // MARK: Claude Desktop sign-in guide")
        XCTAssertFalse(launchPath.contains("collapsed"), "the Open path does not read the collapse state")
    }

    /// AS-011 / AS-014: popover scroll reset, clipping, scrollbar trailing gutter, and untruncated source labels stay wired.
    func testPopoverScrollResetClippingAndSourceLabelPriorityStayIntact() throws {
        let menu = try source("Sources/AgentSwoop/MenuBarView.swift")
        XCTAssertTrue(menu.contains("ScrollViewReader") && menu.contains("scrollTopID"), "popover resets scroll to top on open")
        XCTAssertTrue(menu.contains("NSPopover.willShowNotification") && menu.contains("NSPopover.didShowNotification"))
        XCTAssertTrue(menu.contains(".clipped()"), "scroll area is clipped between fixed header and footer")
        XCTAssertTrue(menu.contains("contentMargins(.trailing, scrollTrailingMargin, for: .scrollContent)"), "scroll view reserves trailing space for vertical scrollbar")
        XCTAssertTrue(menu.contains("preferredScrollerStyleDidChangeNotification"), "popover adapts to overlay and always-visible macOS scrollbar preferences")
        let usageView = try source("Sources/AgentSwoop/UsageModelView.swift")
        XCTAssertTrue(usageView.contains("model.sourceLabel") && usageView.contains(".layoutPriority(1)"), "usage source labels keep priority over truncation")
    }
}
