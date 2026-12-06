import AppKit
import SwiftUI
import WebKit
import AgentSwoopCore
import CodexSwoopCore

/// AgentSwoop's dedicated web sessions for dashboard usage (Cursor, claude.ai). Experimental.
///
/// - Each connected account has its own persistent `WKWebsiteDataStore(forIdentifier:)`: not the default store,
///   not Safari's, not any other application's, and never shared with a different account. Cookies never leave
///   WebKit: this file never touches the cookie store, never builds a header and never copies a credential.
///   Disconnecting one connection deletes only that connection's store.
/// - The owner signs in on the provider's official page in a window AgentSwoop opens only on request.
///   Top-level navigation is limited to HTTPS on the provider's own and supported identity-provider hosts.
///   Google OAuth attempts inside the embedded view are stopped cleanly with guidance to use email sign-in,
///   because Google blocks OAuth in embedded web views (`disallowed_useragent`).
/// - Background reads use a short-lived, windowless web view that may only load the data origin; it runs the
///   same-origin reads in an isolated script world and is released afterwards. Nothing is shown and focus is
///   never taken. Reads are bounded (25 s, 256 KiB per reply) and serialized per connection by `WebUsageHub`.
@MainActor
final class WebUsageSessionController: NSObject, WebUsageFetching {
    private var windows: [WebUsageStoreKey: NSWindow] = [:]
    private var busy = false

    static func dataStore(_ dataStoreID: UUID) -> WKWebsiteDataStore {
        WKWebsiteDataStore(forIdentifier: dataStoreID)
    }

    // MARK: Background reads

    func fetch(_ service: WebUsageService, dataStoreID: UUID) async -> WebUsageFetchResult {
        // One read at a time across sessions (the hub already serializes per connection).
        while busy { try? await Task.sleep(for: .milliseconds(200)) }
        busy = true
        defer { busy = false }
        let reader = BackgroundReader(service: service, dataStoreID: dataStoreID)
        return await reader.run()
    }

    // MARK: Connect / Reconnect / Disconnect

    /// Opens (or brings forward) the sign-in window for either an existing connection (`existingConnection != nil`)
    /// or a brand-new independent session (`existingConnection == nil`, allocating a fresh `WKWebsiteDataStore`).
    func connect(_ service: WebUsageService,
                 existingConnection: WebUsageConnection?,
                 otherConnections: [WebUsageConnection],
                 candidates: [(id: UUID, title: String)],
                 preselected: Set<UUID>,
                 store: WebUsageLinkStore,
                 onChanged: @escaping (WebUsageStoreKey) -> Void) {
        let isNewSession = existingConnection == nil
        let dataStoreID = existingConnection?.dataStoreID ?? UUID()
        let key = WebUsageStoreKey(service: service, dataStoreID: dataStoreID)
        if let window = windows[key] {
            NSApplication.shared.activate(ignoringOtherApps: true)
            window.makeKeyAndOrderFront(nil); return
        }
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = Self.dataStore(dataStoreID)
        let webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 520, height: 640), configuration: configuration)
        let model = WebConnectModel(service: service, existingConnection: existingConnection,
                                    otherConnections: otherConnections, candidates: candidates, preselected: preselected)
        let guardian = SignInNavigationGuard(service: service) { [weak model] notice in
            model?.signInNotice = notice
        }
        webView.navigationDelegate = guardian
        webView.uiDelegate = guardian
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 540, height: 800),
                              styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.title = existingConnection.map { L10n.text("web.connect.title", "\($0.service.sourceName) · \($0.displayLabel)") }
            ?? L10n.text("web.connect.title", service.sourceName)
        var committed = false

        model.check = { [weak self, weak model] in
            guard let self, let model else { return }
            model.state = .checking
            let result = await self.fetch(service, dataStoreID: dataStoreID)
            model.apply(result)
        }
        model.reloadStart = { [weak webView, weak model] in
            model?.signInNotice = nil
            webView?.load(URLRequest(url: service.startURL))
        }
        model.useExisting = { [weak model, weak window] chosen in
            guard let model else { return }
            do {
                for profileID in model.selected {
                    try store.linkProfile(profileID, to: chosen.id)
                }
                onChanged(chosen.storeKey)
                window?.close()
            } catch {
                model.state = .failed(L10n.text("web.connect.saveFailed"))
            }
        }
        model.link = { [weak model, weak window] in
            guard let model, case let .signedIn(account, _, _) = model.state else { return }
            let connection = WebUsageConnection(
                id: existingConnection?.id ?? dataStoreID,
                service: service,
                dataStoreID: dataStoreID,
                account: account,
                profiles: Array(model.selected),
                linkedAt: Date())
            do {
                try store.saveConnection(connection, allowAccountChange: false)
                committed = true
                onChanged(key)
                window?.close()
            } catch WebUsageConnectionError.accountMismatch {
                model.state = .differentAccount(actual: account.label ?? service.sourceName,
                                                expected: existingConnection?.displayLabel ?? service.sourceName)
            } catch {
                model.state = .failed(L10n.text("web.connect.saveFailed"))
            }
        }
        let root = WebConnectView(model: model, webView: webView)
        window.contentView = NSHostingView(rootView: root)
        window.center()
        objc_setAssociatedObject(window, &Self.guardKey, guardian, .OBJC_ASSOCIATION_RETAIN)
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: window, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.windows[key] = nil
                // Clean up an aborted brand-new session so abandoned Connect attempts leave no orphan data store.
                if isNewSession && !committed {
                    Task { try? await WKWebsiteDataStore.remove(forIdentifier: dataStoreID) }
                }
            }
        }
        windows[key] = window
        webView.load(URLRequest(url: service.startURL))
        NSApplication.shared.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private static var guardKey: UInt8 = 0

    /// Forgets one connection and deletes ONLY that connection's dedicated WebKit data store.
    /// Other connected accounts, apps and browsers stay signed in.
    func disconnect(_ connection: WebUsageConnection, store: WebUsageLinkStore) async {
        windows[connection.storeKey]?.close()
        _ = store.removeConnection(id: connection.id)
        try? await WKWebsiteDataStore.remove(forIdentifier: connection.dataStoreID)
    }
}

/// Restricts top-level sign-in navigation to the provider's official hosts, allows provider subframes
/// (such as Cloudflare verification frames), and stops embedded Google OAuth attempts cleanly with email guidance.
@MainActor
private final class SignInNavigationGuard: NSObject, WKNavigationDelegate, WKUIDelegate {
    let service: WebUsageService
    let onNotice: @MainActor (WebConnectModel.Notice?) -> Void

    init(service: WebUsageService, onNotice: @escaping @MainActor (WebConnectModel.Notice?) -> Void) {
        self.service = service; self.onNotice = onNotice
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        // Subframes (Cloudflare verification, embedded widgets of the provider) are governed by the page itself.
        guard action.targetFrame?.isMainFrame != false else { return .allow }
        switch service.signInNavigationDecision(for: action.request.url) {
        case .allow:
            return .allow
        case .blockedEmbeddedGoogleOAuth:
            onNotice(.googleEmbeddedBlocked)
            return .cancel
        case .disallowedHost:
            onNotice(.externalBlocked)
            return .cancel
        }
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        // Popups (for example "Continue with Google" opening a popup window) follow the same policy.
        switch service.signInNavigationDecision(for: navigationAction.request.url) {
        case .allow:
            if let url = navigationAction.request.url { webView.load(URLRequest(url: url)) }
        case .blockedEmbeddedGoogleOAuth:
            onNotice(.googleEmbeddedBlocked)
        case .disallowedHost:
            onNotice(.externalBlocked)
        }
        return nil
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if WebUsageService.isEmbeddedGoogleOAuth(webView.url) {
            onNotice(.googleEmbeddedBlocked)
        } else if service.shouldClearSignInNotice(afterFinishing: webView.url) {
            onNotice(nil)
        }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        handleLoadFailure(error, url: webView.url)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        handleLoadFailure(error, url: webView.url)
    }

    private func handleLoadFailure(_ error: Error, url: URL?) {
        let nsError = error as NSError
        // Ignore expected cancellations (for example our own policy stop or a superseding navigation).
        if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled { return }
        if nsError.domain == "WebKitErrorDomain" && nsError.code == 102 { return }
        onNotice(.navigationFailed(url: url, detail: nsError.localizedDescription))
    }
}

/// One windowless read: load the data origin's tiny anchor document, then run the dashboard's own same-origin
/// requests in an isolated script world against the connection's dedicated WebKit store.
@MainActor
private final class BackgroundReader: NSObject, WKNavigationDelegate {
    let service: WebUsageService
    let dataStoreID: UUID
    private var webView: WKWebView?
    private var loaded: CheckedContinuation<Bool, Never>?

    init(service: WebUsageService, dataStoreID: UUID) {
        self.service = service; self.dataStoreID = dataStoreID
    }

    func run() async -> WebUsageFetchResult {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = WebUsageSessionController.dataStore(dataStoreID)
        configuration.mediaTypesRequiringUserActionForPlayback = .all
        let webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 400, height: 300), configuration: configuration)
        webView.navigationDelegate = self
        self.webView = webView
        defer { webView.stopLoading(); webView.navigationDelegate = nil; self.webView = nil }
        let timeout = Task { [weak self] in
            try? await Task.sleep(for: .seconds(25))
            guard !Task.isCancelled else { return }
            self?.finishLoad(false)
        }
        defer { timeout.cancel() }
        let ok = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            loaded = continuation
            webView.load(URLRequest(url: service.anchorURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20))
        }
        guard ok, webView.url?.host?.lowercased() == service.dataHost else { return .failed("the dashboard origin did not load") }
        switch service {
        case .cursor:
            return await documents(webView, [
                "account": ["path": "/api/auth/me", "method": "GET"],
                "usage": ["path": "/api/usage-summary", "method": "GET"],
                "sand": ["path": "/api/dashboard/get-sand-usage-status", "method": "POST"],
                "v2usage": ["path": "/api/dashboard/v2/usage-status?scope=user", "method": "GET"],
            ])
        case .claude:
            let first = await documents(webView, [
                "account": ["path": "/api/account", "method": "GET"],
                "organizations": ["path": "/api/organizations", "method": "GET"],
            ])
            guard case var .documents(found) = first else { return first }
            guard let list = found["organizations"], (200...299).contains(list.status),
                  let organizations = (try? JSONSerialization.jsonObject(with: list.body)) as? [[String: Any]],
                  let organization = ClaudeWebUsage.organizationID(organizations) else { return first }
            guard case let .documents(usage) = await documents(webView, [
                "usage": ["path": "/api/organizations/\(organization)/usage", "method": "GET"],
            ]) else { return first }
            found.merge(usage) { _, new in new }
            return .documents(found)
        }
    }

    private static let script = """
    const out = {};
    for (const [name, spec] of Object.entries(requests)) {
      const path = spec && spec.path;
      const method = spec && spec.method === 'POST' ? 'POST' : 'GET';
      if (typeof path !== 'string' || !path.startsWith('/api/')) { continue; }
      try {
        const init = {
          method,
          credentials: 'same-origin',
          cache: 'no-store',
          redirect: 'error',
          headers: method === 'POST'
            ? { 'Accept': 'application/json', 'Content-Type': 'application/json' }
            : { 'Accept': 'application/json' }
        };
        if (method === 'POST') { init.body = '{}'; }
        const response = await fetch(path, init);
        const text = await response.text();
        out[name] = { status: response.status, body: text.length > 262144 ? '' : text };
      } catch (e) {
        out[name] = { status: 0, body: '' };
      }
    }
    return out;
    """

    private func documents(_ webView: WKWebView, _ requests: [String: [String: String]]) async -> WebUsageFetchResult {
        do {
            let raw = try await webView.callAsyncJavaScript(Self.script, arguments: ["requests": requests], in: nil, contentWorld: .defaultClient)
            guard let object = raw as? [String: Any] else { return .failed("the page returned no result") }
            var documents: [String: WebDocument] = [:]
            for (name, value) in object {
                guard let entry = value as? [String: Any], let status = (entry["status"] as? NSNumber)?.intValue,
                      let body = entry["body"] as? String else { continue }
                documents[name] = WebDocument(status: status, body: Data(body.utf8))
            }
            return .documents(documents)
        } catch {
            return .failed("the page script failed")
        }
    }

    private func finishLoad(_ ok: Bool) {
        let continuation = loaded; loaded = nil
        continuation?.resume(returning: ok)
    }

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard action.targetFrame?.isMainFrame != false else { return .cancel }
        return service.allowsBackgroundNavigation(to: action.request.url) ? .allow : .cancel
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { finishLoad(true) }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { finishLoad(false) }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { finishLoad(false) }
}

// MARK: Connection window

@MainActor
final class WebConnectModel: ObservableObject {
    enum State: Equatable {
        case signIn, checking
        case signedIn(WebUsageAccount, plan: String?, usageAvailable: Bool)
        case signedOut, unusable
        case differentAccount(actual: String, expected: String)
        case failed(String)
    }
    enum Notice: Equatable {
        case googleEmbeddedBlocked
        case externalBlocked
        case navigationFailed(url: URL?, detail: String)
    }
    let service: WebUsageService
    let existingConnection: WebUsageConnection?
    let otherConnections: [WebUsageConnection]
    let candidates: [(id: UUID, title: String)]
    @Published var state = State.signIn
    @Published var signInNotice: Notice?
    @Published var selected: Set<UUID>
    var check: (() async -> Void)?
    var reloadStart: (() -> Void)?
    var useExisting: ((WebUsageConnection) -> Void)?
    var link: (() -> Void)?

    init(service: WebUsageService, existingConnection: WebUsageConnection?, otherConnections: [WebUsageConnection],
         candidates: [(id: UUID, title: String)], preselected: Set<UUID>) {
        self.service = service; self.existingConnection = existingConnection
        self.otherConnections = otherConnections; self.candidates = candidates; selected = preselected
    }

    func apply(_ result: WebUsageFetchResult) {
        let reading: WebUsageReading
        switch result {
        case let .failed(note): state = .failed(note); return
        case let .documents(documents):
            reading = service == .cursor ? CursorWebUsage.parse(documents, now: Date()) : ClaudeWebUsage.parse(documents, now: Date())
        }
        switch reading {
        case let .measurement(account, measurement):
            if let existing = existingConnection, existing.accountDigest != account.digest {
                signInNotice = nil
                state = .differentAccount(actual: account.label ?? service.sourceName, expected: existing.displayLabel)
                return
            }
            signInNotice = nil
            let hasUsage = !measurement.isEmpty || !measurement.allBalances.isEmpty
            state = .signedIn(account, plan: measurement.plan.map { UsagePresentation.planTitle($0) }, usageAvailable: hasUsage)
        case let .authenticatedNoUsage(account, plan, _, _):
            if let existing = existingConnection, existing.accountDigest != account.digest {
                signInNotice = nil
                state = .differentAccount(actual: account.label ?? service.sourceName, expected: existing.displayLabel)
                return
            }
            signInNotice = nil
            state = .signedIn(account, plan: plan.map { UsagePresentation.planTitle($0) }, usageAvailable: false)
        case .signedOut: state = .signedOut
        case .unusable: state = .unusable
        case .rateLimited: state = .failed(L10n.text("usage.short.rateLimited"))
        case let .failed(note): state = .failed(note)
        }
    }

    var noticeText: String? {
        switch signInNotice {
        case nil: nil
        case .googleEmbeddedBlocked: WebSignInGuidance.googleBlockedMessage(for: service)
        case .externalBlocked: WebSignInGuidance.externalBlockedMessage(for: service)
        case let .navigationFailed(url, detail): WebSignInGuidance.navigationFailedMessage(for: service, url: url, detail: detail)
        }
    }
}

struct WebConnectView: View {
    @ObservedObject var model: WebConnectModel
    let webView: WKWebView

    var body: some View {
        VStack(spacing: 0) {
            WebViewHost(webView: webView).frame(minHeight: 420)
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                Text(WebSignInGuidance.introText(for: model.service)).font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if model.existingConnection == nil, !model.otherConnections.isEmpty, !model.selected.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L10n.text("web.connect.useExistingTitle", model.service.sourceName))
                            .font(.caption).fontWeight(.medium)
                        HStack(spacing: 6) {
                            ForEach(model.otherConnections) { existing in
                                Button(L10n.text("web.connect.useExistingButton", existing.displayLabel)) {
                                    model.useExisting?(existing)
                                }
                                .controlSize(.small)
                            }
                        }
                    }
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.05)))
                }
                if let notice = model.noticeText {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill").font(.caption).foregroundStyle(.orange)
                        Text(notice).font(.caption).foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 6).fill(Color.orange.opacity(0.1)))
                }
                status
                if case let .signedIn(account, _, _) = model.state {
                    Text(L10n.text("web.connect.choose", account.label ?? model.service.sourceName)).font(.caption).fontWeight(.medium)
                    ForEach(model.candidates, id: \.id) { candidate in
                        Toggle(candidate.title, isOn: Binding(get: { model.selected.contains(candidate.id) },
                                                              set: { on in if on { model.selected.insert(candidate.id) } else { model.selected.remove(candidate.id) } }))
                            .font(.caption)
                    }
                }
                HStack {
                    Button(L10n.text("web.connect.check")) { Task { await model.check?() } }
                        .disabled(model.state == .checking)
                    Button(L10n.text("web.connect.backToSignIn")) { model.reloadStart?() }
                        .disabled(model.state == .checking)
                    Spacer()
                    if case .signedIn = model.state {
                        Button(L10n.text("web.connect.link")) { model.link?() }
                            .keyboardShortcut(.defaultAction)
                            .disabled(model.selected.isEmpty)
                    }
                }
            }
            .padding(12)
        }
        .frame(minWidth: 500, minHeight: 700)
    }

    @ViewBuilder private var status: some View {
        switch model.state {
        case .signIn: Text(L10n.text("web.connect.signIn")).font(.caption)
        case .checking: HStack { ProgressView().controlSize(.small); Text(L10n.text("web.connect.checking")).font(.caption) }
        case let .signedIn(account, plan, usageAvailable):
            if usageAvailable {
                Text(L10n.text("web.connect.signedIn", account.label ?? "—")).font(.caption).foregroundStyle(.green)
                    .fixedSize(horizontal: false, vertical: true)
            } else if let plan {
                Text(L10n.text("web.connect.signedInNoUsagePlan", account.label ?? "—", plan)).font(.caption).foregroundStyle(.green)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(L10n.text("web.connect.signedInNoUsage", account.label ?? "—")).font(.caption).foregroundStyle(.green)
                    .fixedSize(horizontal: false, vertical: true)
            }
        case .signedOut: Text(WebSignInGuidance.signedOutMessage(for: model.service)).font(.caption).foregroundStyle(.orange)
            .fixedSize(horizontal: false, vertical: true)
        case .unusable: Text(L10n.text("web.connect.unusable")).font(.caption).foregroundStyle(.orange)
            .fixedSize(horizontal: false, vertical: true)
        case let .differentAccount(actual, expected):
            Text(L10n.text("web.connect.differentAccount", actual, expected)).font(.caption).foregroundStyle(.orange)
                .fixedSize(horizontal: false, vertical: true)
        case let .failed(note): Text(L10n.text("web.connect.failed", note)).font(.caption).foregroundStyle(.orange)
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct WebViewHost: NSViewRepresentable {
    let webView: WKWebView
    func makeNSView(context: Context) -> WKWebView { webView }
    func updateNSView(_ nsView: WKWebView, context: Context) {}
}
