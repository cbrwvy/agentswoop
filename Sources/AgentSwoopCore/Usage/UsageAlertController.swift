import Foundation
import CodexSwoopCore

/// Owns the owner's indicator/notification preferences and connects the pure rules to the cached usage
/// store and the notification centre. It reads snapshots that already exist and never asks a provider for
/// anything, never touches launching, and never switches an account.
@MainActor
public final class UsageAlertController {
    public private(set) var settings: UsageAlertSettings
    public private(set) var permission: UsageNotificationPermission = .notRequested
    /// True after an enable attempt that macOS refused, until the owner changes something.
    public private(set) var permissionDenied = false
    public var onChange: (() -> Void)?
    /// Names used in notification text and tooltips.
    public var providerName: @MainActor (ProviderID) -> String = { $0.rawValue }
    public var profileName: @MainActor (UsageWindowKey) -> String = { _ in "" }

    private let store: UsageAlertSettingsStore?
    private let delivering: (any UsageNotificationDelivering)?
    private let snapshots: @MainActor () -> [UsageSubject: UsageSnapshot]
    private let now: @MainActor () -> Date
    private let sleep: @Sendable (Duration) async throws -> Void
    private var engine = UsageAlertEngine()
    private var deliveryTask: Task<Void, Never>?
    private var flushTask: Task<Void, Never>?
    private var flushDue: Date?

    /// - Parameters:
    ///   - store: nil for disposable test storage (nothing is persisted).
    ///   - delivering: nil when no notification centre exists (tests, fixtures): events are dropped.
    public init(store: UsageAlertSettingsStore?, delivering: (any UsageNotificationDelivering)?,
                snapshots: @escaping @MainActor () -> [UsageSubject: UsageSnapshot],
                now: @escaping @MainActor () -> Date = { Date() },
                sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }) {
        self.store = store; self.delivering = delivering; self.snapshots = snapshots; self.now = now; self.sleep = sleep
        settings = store?.load() ?? UsageAlertSettings()
        // A saved "enabled" is trusted only after the system confirms the permission (refreshPermission).
    }

    deinit { deliveryTask?.cancel(); flushTask?.cancel() }

    // MARK: Preferences

    public func update(_ change: (inout UsageAlertSettings) -> Void) {
        var next = settings
        change(&next)
        next = next.normalized
        guard next != settings else { return }
        settings = next
        store?.save(next)
        permissionDenied = false
        // A muted alert must not come back if the switch is turned on again before the next read.
        if engine.pendingDue != nil { snapshotsChanged() }
        onChange?()
    }

    /// Enabling is an explicit owner action: only here is the system permission prompt requested.
    /// Disabling needs no permission. Returns the resulting switch position.
    @discardableResult
    public func setNotificationsEnabled(_ enabled: Bool) async -> Bool {
        guard enabled else { update { $0.notificationsEnabled = false }; return false }
        guard let delivering else { return false }
        var status = await delivering.currentPermission()
        if status == .notRequested { status = await delivering.requestPermission() }
        permission = status
        guard status == .granted else {
            update { $0.notificationsEnabled = false }
            permissionDenied = true
            onChange?()
            return false
        }
        // The engine tracks levels even while notifications are off, so windows that are already low
        // when the owner switches notifications on are the baseline: no immediate burst.
        update { $0.notificationsEnabled = true }
        return true
    }

    /// Re-reads the system permission (the owner may change it in System Settings). Never prompts.
    public func refreshPermission() async {
        guard let delivering else { return }
        let status = await delivering.currentPermission()
        guard status != permission else { return }
        permission = status
        onChange?()
    }

    /// A one-off message for the owner to confirm that delivery works. Only called from an explicit button.
    public func sendTestNotification(title: String, body: String) async {
        guard let delivering, permission == .granted else { return }
        await delivering.deliver(UsageNotificationContent(identifier: "usage-test", title: title, body: body))
    }

    // MARK: Events

    /// Called whenever the usage store changed. Cheap: a pass over at most a few dozen cached windows.
    public func snapshotsChanged() {
        let current = now()
        let deliveries = engine.evaluate(UsageObservations.collect(snapshots(), now: current), settings: settings, now: current)
        scheduleFlush(at: current)
        guard !deliveries.isEmpty, let delivering, permission == .granted else { return }
        let contents = deliveries.map { UsageNotificationText.content(for: $0, providerName: providerName, profileName: profileName, now: current) }
        let previous = deliveryTask
        deliveryTask = Task {
            await previous?.value
            for content in contents { await delivering.deliver(content) }
        }
    }

    public func noteWake() {
        engine.noteWake(at: now())
        scheduleFlush(at: now())
    }

    private func scheduleFlush(at current: Date) {
        let due = engine.pendingDue
        guard due != flushDue else { return }
        flushTask?.cancel(); flushTask = nil
        flushDue = due
        guard let due else { return }
        let delay = max(1, due.timeIntervalSince(current) + 1)
        let sleep = self.sleep
        flushTask = Task { [weak self] in
            do { try await sleep(.seconds(delay)) } catch { return }
            guard !Task.isCancelled, let self else { return }
            self.flushTask = nil; self.flushDue = nil
            self.snapshotsChanged()
        }
    }

    /// Test helper: waits for notifications already handed to the delivery queue.
    public func waitForDeliveries() async { await deliveryTask?.value }

    // MARK: Indicator

    public func indicator() -> MenuBarIndicator {
        let current = now()
        let providerName = self.providerName, profileName = self.profileName
        return MenuBarIndicatorModel.indicator(settings: settings, snapshots: snapshots(), now: current) { key, limit, minutes in
            let window = UsagePresentation.windowTitle(id: key.windowID, minutes: minutes)
            let label = (limit.flatMap { $0.isEmpty ? nil : $0 + " " } ?? "") + window
            return providerName(key.provider) + " · " + profileName(key) + " · " + label
        }
    }

    /// Windows the owner can choose in Settings, with display names.
    public func choices() -> [(choice: UsageWindowChoice, title: String)] {
        UsageWindowChoices.collect(snapshots()).map { choice in
            let window = UsagePresentation.windowTitle(id: choice.key.windowID, minutes: choice.windowMinutes)
            let label = (choice.limitName.flatMap { $0.isEmpty ? nil : $0 + " " } ?? "") + window
            return (choice, providerName(choice.key.provider) + " · " + profileName(choice.key) + " · " + label)
        }
    }
}
