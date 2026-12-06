import Foundation
import Darwin

/// Normalized, non-secret snapshot. Counts describe open descriptors, never file contents.
public struct DesktopProcessEvidence: Equatable, Sendable {
    public enum Role: Sendable { case main, backend, helper, external }
    public let generation: DesktopGeneration
    public let parent: Int32
    public let role: Role
    public let homeDescriptors: Int
    public let electronDescriptors: Int
    public let defaultDescriptors: Int
    public init(generation: DesktopGeneration, parent: Int32, role: Role,
                homeDescriptors: Int = 0, electronDescriptors: Int = 0, defaultDescriptors: Int = 0) {
        self.generation = generation; self.parent = parent; self.role = role
        self.homeDescriptors = homeDescriptors; self.electronDescriptors = electronDescriptors
        self.defaultDescriptors = defaultDescriptors
    }
}

public enum DesktopOwnership {
    /// Positive directory evidence plus stable ancestry is necessary, but does not prove account identity
    /// or absence of detached/shared work. Missing or contradictory evidence fails closed.
    public static func resolve(before: [DesktopProcessEvidence], after: [DesktopProcessEvidence],
                               standard: Bool) throws -> [[DesktopGeneration]] {
        guard Set(before.map { $0.generation.pid }).count == before.count,
              Set(after.map { $0.generation.pid }).count == after.count else { throw EnvironmentError.ambiguousInstance }
        let old = Dictionary(uniqueKeysWithValues: before.map { ($0.generation.pid, $0) })
        let new = Dictionary(uniqueKeysWithValues: after.map { ($0.generation.pid, $0) })
        func lineage(_ rows: [Int32: DesktopProcessEvidence], _ main: Int32) -> Set<Int32> {
            var members: Set<Int32> = [main]
            while true {
                let next = members.union(rows.values.filter { members.contains($0.parent) }.map { $0.generation.pid })
                if next == members { return members }; members = next
            }
        }
        func uses(_ row: DesktopProcessEvidence) -> Bool { row.homeDescriptors > 0 || row.electronDescriptors > 0 }
        // Counts may change between samples; identity, role and ancestry may not.
        func same(_ a: DesktopProcessEvidence, _ b: DesktopProcessEvidence?) -> Bool {
            guard let b else { return false }
            return a.generation == b.generation && a.parent == b.parent && a.role == b.role
        }

        // Main and backend must persist and match
        guard before.filter({ $0.role == .main || $0.role == .backend }).allSatisfy({ same($0, new[$0.generation.pid]) }) else {
            throw EnvironmentError.processChanged
        }

        // Any process in before that still exists in new must have matching generation (no PID reuse),
        // and matching parent/role.
        for row in before {
            if let next = new[row.generation.pid] {
                guard row.generation == next.generation else { throw EnvironmentError.processChanged }
                guard row.parent == next.parent && row.role == next.role else { throw EnvironmentError.ambiguousInstance }
            }
        }

        var result: [[DesktopGeneration]] = [], attributed = Set<Int32>()
        for main in before where main.role == .main {
            let members = lineage(old, main.generation.pid)
            guard members.contains(where: { old[$0].map(uses) ?? false }) else { continue }
            guard main.homeDescriptors > 0, main.electronDescriptors > 0,
                  before.contains(where: { members.contains($0.generation.pid) && $0.role == .backend && $0.homeDescriptors > 0 }) else {
                throw EnvironmentError.ambiguousInstance
            }
            let newLineage = lineage(new, main.generation.pid)
            guard members.allSatisfy({ pid in
                guard let row = old[pid] else { return false }
                guard row.generation.pid > 0 && row.generation.uid == getuid() && !row.generation.started.isEmpty
                    && (standard || row.defaultDescriptors == 0) else { return false }
                if let next = new[pid] {
                    return next.generation == row.generation && next.parent == row.parent && next.role == row.role
                        && (standard || next.defaultDescriptors == 0)
                }
                return row.role == .helper || row.role == .external
            }) else {
                throw EnvironmentError.ambiguousInstance
            }
            guard newLineage.allSatisfy({ pid in
                guard let row = new[pid] else { return false }
                guard row.generation.pid > 0 && row.generation.uid == getuid() && !row.generation.started.isEmpty
                    && (standard || row.defaultDescriptors == 0) else { return false }
                if let prev = old[pid] {
                    return prev.generation == row.generation && prev.parent == row.parent && prev.role == row.role
                }
                return true
            }) else {
                throw EnvironmentError.ambiguousInstance
            }
            let allMembers = members.union(newLineage)
            result.append(allMembers.sorted().compactMap { (new[$0] ?? old[$0])?.generation })
            attributed.formUnion(allMembers)
        }
        guard result.count <= 1,
              !before.contains(where: { uses($0) && !attributed.contains($0.generation.pid) }),
              !after.contains(where: { uses($0) && !attributed.contains($0.generation.pid) }) else {
            throw EnvironmentError.ambiguousInstance
        }
        return result
    }
}
