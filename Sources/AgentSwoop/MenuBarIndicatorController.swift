import AppKit
import Combine
import AgentSwoopCore

/// Keeps the status item in step with the owner's indicator choice. It renders readings that are already
/// cached (it is told about changes by the usage monitor) and never asks a provider for anything. The
/// only timer is a once-a-minute re-check while an indicator is shown, so a reading that ages into
/// "stale" is marked as such even when nothing new arrives; icon-only mode has no timer at all.
@MainActor
final class MenuBarIndicatorController {
    private let item: NSStatusItem
    private let usage: UsageMonitor
    private var subscription: AnyCancellable?
    private var timer: Timer?
    private var applied: MenuBarIndicator?

    init(item: NSStatusItem, usage: UsageMonitor) {
        self.item = item; self.usage = usage
        subscription = usage.$revision.receive(on: DispatchQueue.main).sink { [weak self] _ in
            MainActor.assumeIsolated { self?.apply() }
        }
        apply()
    }

    isolated deinit { timer?.invalidate() }

    func apply() {
        let indicator = usage.alerts.indicator()
        updateTimer(active: usage.alerts.settings.menuBarMode != .iconOnly)
        guard indicator != applied, let button = item.button else { return }
        applied = indicator
        let base = "AgentSwoop"
        guard let text = indicator.text else {
            item.length = NSStatusItem.squareLength
            button.title = ""; button.imagePosition = .imageOnly
            button.toolTip = base; button.setAccessibilityLabel(base)
            return
        }
        item.length = NSStatusItem.variableLength
        button.imagePosition = .imageLeft
        var attributes: [NSAttributedString.Key: Any] = [.font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)]
        // System colours adapt to light and dark; a healthy value keeps the default menu bar text colour.
        if indicator.isStale || indicator.style == .unavailable {
            attributes[.foregroundColor] = NSColor.secondaryLabelColor
        } else if indicator.level == .critical {
            attributes[.foregroundColor] = NSColor.systemRed
        } else if indicator.level == .warning {
            attributes[.foregroundColor] = NSColor.systemOrange
        }
        button.attributedTitle = NSAttributedString(string: " " + text, attributes: attributes)
        button.toolTip = base + "\n" + indicator.tooltip
        button.setAccessibilityLabel(base + ", " + indicator.accessibilityLabel.replacingOccurrences(of: "\n", with: ", "))
    }

    private func updateTimer(active: Bool) {
        if active, timer == nil {
            let timer = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.apply() }
            }
            timer.tolerance = 15
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
        } else if !active, let timer {
            timer.invalidate(); self.timer = nil
        }
    }
}
