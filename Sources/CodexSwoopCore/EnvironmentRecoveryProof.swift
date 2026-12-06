import Foundation

/// Reconciles submitted requests with fresh strict ownership evidence, never account identity.
/// This proof authorizes no effect; a subsequent manual choice still needs a new plan and consent.
public enum EnvironmentRecoveryProof {
    public static func validate(scope: EnvironmentOperationScope, effects: [EnvironmentSubmittedEffect],
        inventory: DesktopInstanceInventory, livePIDs: Set<Int32>, launcherRunning: Bool) throws {
        try inventory.validate()
        guard !effects.isEmpty, !launcherRunning else { throw AccountOpeningError.recoveryRequired }
        let target = inventory.entries.first { $0.association == scope.target }?.instance
        // Missing processes alone cannot settle a partial close-and-open operation.
        guard target != nil else { throw AccountOpeningError.recoveryRequired }
        if let expected = scope.targetInstance, target != expected { throw AccountOpeningError.recoveryRequired }
        for item in scope.others where !effects.contains(.normalQuit(item.instance)) {
            guard inventory.entries.first(where: { $0.association == item.association })?.instance == item.instance else {
                throw AccountOpeningError.recoveryRequired
            }
        }
        for effect in effects {
            switch effect {
            case .activation(let requested):
                guard target == requested else {
                    throw AccountOpeningError.recoveryRequired
                }
            case .launch:
                guard target != nil else { throw AccountOpeningError.recoveryRequired }
            case .normalQuit(let requested):
                guard let item = scope.others.first(where: { $0.instance == requested }),
                      !inventory.entries.contains(where: { $0.association == item.association }),
                      requested.related.allSatisfy({ !livePIDs.contains($0.pid) }) else {
                    throw AccountOpeningError.recoveryRequired
                }
            case .unknown: throw AccountOpeningError.recoveryRequired
            }
        }
    }

    public static func canArchiveExitedOperation(scope: EnvironmentOperationScope, record: PendingOpeningOperation,
        currentBootSession: String, inventory: DesktopInstanceInventory, livePIDs: Set<Int32>, launcherRunning: Bool) throws -> Bool {
        try inventory.validate()
        guard !launcherRunning else { throw AccountOpeningError.recoveryRequired }
        if record.bootSession != currentBootSession {
            return true
        }
        for effect in record.effects {
            switch effect {
            case .normalQuit(let requested):
                guard let item = scope.others.first(where: { $0.instance == requested }),
                      !inventory.entries.contains(where: { $0.association == item.association }),
                      requested.related.allSatisfy({ !livePIDs.contains($0.pid) }) else {
                    throw AccountOpeningError.recoveryRequired
                }
            case .activation, .launch:
                break
            case .unknown:
                throw AccountOpeningError.recoveryRequired
            }
        }
        let currentTarget = inventory.entries.first { $0.association == scope.target }?.instance
        if record.effects.isEmpty {
            if currentTarget == scope.targetInstance { return true }
            if currentTarget == nil, scope.targetInstance?.related.allSatisfy({ !livePIDs.contains($0.pid) }) ?? true {
                return true
            }
            throw AccountOpeningError.recoveryRequired
        }
        for effect in record.effects {
            if case let .activation(requested) = effect {
                if currentTarget == requested { return false }
                guard currentTarget == nil,
                      requested.related.allSatisfy({ !livePIDs.contains($0.pid) }),
                      scope.targetInstance?.related.allSatisfy({ !livePIDs.contains($0.pid) }) ?? true else {
                    throw AccountOpeningError.recoveryRequired
                }
                return true
            }
        }
        guard currentTarget == nil,
              scope.targetInstance?.related.allSatisfy({ !livePIDs.contains($0.pid) }) ?? true else {
            throw AccountOpeningError.recoveryRequired
        }
        return true
    }
}
