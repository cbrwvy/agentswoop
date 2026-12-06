import Foundation

/// Cursor dashboard link. Since AS-009 Cursor usage is read from the dashboard inside AgentSwoop's own web session
/// (`WebUsage.swift`) for profiles the owner linked; this link stays as a fallback that opens the dashboard in the
/// owner's default browser. AgentSwoop sends nothing to it.
public enum CursorUsageFallback {
    /// Cursor's account dashboard (usage tab). Opened by the owner's default browser; AgentSwoop sends nothing to it.
    public static let dashboardURL = URL(string: "https://cursor.com/dashboard")!
}
