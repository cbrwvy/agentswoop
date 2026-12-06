import AppKit
import SwiftUI

/// Geometry shared by every row of the menu bar popover so columns line up across providers.
/// Widths are logical points; text is never scaled to fit.
enum MenuMetrics {
    /// Previous fixed popover width was 320 pt. 464 pt is +45 % and leaves room for aligned usage columns.
    static let preferredWidth: CGFloat = 464
    static let minimumWidth: CGFloat = 372
    static let screenMargin: CGFloat = 24
    static let popoverHorizontalPadding: CGFloat = 14
    static let popoverVerticalPadding: CGFloat = 14
    /// Outer margin between the vertical scrollbar track and the popover's trailing edge.
    static let scrollViewTrailingMargin: CGFloat = 2
    /// Minimum visual clearance between trailing interactive controls and the vertical scrollbar track.
    static let scrollbarClearance: CGFloat = 4
    /// Floor for vertical scrollbar width when system metrics are unavailable.
    static let minimumVerticalScrollerWidth: CGFloat = 15

    /// The popover width for the screen the menu appears on; never wider than the visible area.
    static func width(availableScreenWidth: CGFloat?) -> CGFloat {
        guard let available = availableScreenWidth, available > 0 else { return preferredWidth }
        return max(minimumWidth, min(preferredWidth, available - screenMargin))
    }

    /// Height the provider list may use before it scrolls: whatever the screen allows after the title,
    /// footer and notices, never more than 560 pt.
    static func listMaxHeight(availableScreenHeight: CGFloat?) -> CGFloat {
        guard let available = availableScreenHeight, available > 0 else { return 560 }
        return max(200, min(560, available - 230))
    }

    /// Exact scroll-view height: hugs measured content while below `maxHeight` (preventing half-clipped rows),
    /// and clamps cleanly to `maxHeight` once content overflows.
    static func scrollHeight(contentHeight: CGFloat, maxHeight: CGFloat) -> CGFloat? {
        guard contentHeight > 0 else { return nil }
        return min(ceil(contentHeight), maxHeight)
    }

    /// System vertical scrollbar width for a given macOS scroller style.
    @MainActor static func verticalScrollerWidth(for style: NSScroller.Style) -> CGFloat {
        max(minimumVerticalScrollerWidth, ceil(NSScroller.scrollerWidth(for: .regular, scrollerStyle: style)))
    }

    /// Trailing content margin inside the vertical ScrollView so interactive controls (Open, New Session,
    /// Refresh, Add Profile and profile menus) never overlap or crowd the scrollbar under either overlay
    /// ("Automatically" / "When scrolling") or legacy ("Always") macOS scrollbar preferences, while keeping
    /// row width and usage bar alignment stable.
    static func scrollContentTrailingMargin(
        scrollerStyle: NSScroller.Style,
        scrollerWidth: CGFloat,
        isScrollable: Bool
    ) -> CGFloat {
        let reservedTrack = max(minimumVerticalScrollerWidth, ceil(scrollerWidth))
        switch scrollerStyle {
        case .overlay:
            return reservedTrack + scrollbarClearance
        case .legacy:
            return isScrollable ? scrollbarClearance : reservedTrack + scrollbarClearance
        @unknown default:
            return reservedTrack + scrollbarClearance
        }
    }

    @MainActor static var width: CGFloat { width(availableScreenWidth: NSScreen.main?.visibleFrame.width) }
    @MainActor static var listMaxHeight: CGFloat { listMaxHeight(availableScreenHeight: NSScreen.main?.visibleFrame.height) }

    // Profile row columns (from the leading edge): icon, name (flexible), plan, status slot, Open, menu.
    static let iconColumn: CGFloat = 20
    static let planColumn: CGFloat = 54
    static let statusSlot: CGFloat = 10
    static let spinnerSlot: CGFloat = 12
    static let openColumn: CGFloat = 112
    static let menuColumn: CGFloat = 24
    /// Usage blocks start under the profile name.
    static let usageIndent: CGFloat = iconColumn + 6
}
