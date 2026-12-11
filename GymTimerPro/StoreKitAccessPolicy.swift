import Foundation

enum StoreKitCatalogState: Equatable {
    case idle, loading, available, partial, unavailable, connectionError

    static func loaded(_ productIDs: Set<String>) -> Self {
        switch productIDs.intersection(StoreKitAccessPolicy.productIDs).count {
        case 0: .unavailable
        case StoreKitAccessPolicy.productIDs.count: .available
        default: .partial
        }
    }
}

struct StoreKitAccessPolicy {
    static let monthlyProductID = "premium_monthly"
    static let annualProductID = "premium_yearly"
    static let productIDs = [annualProductID, monthlyProductID]

    enum State: Equatable {
        case unknown, verifiedNoAccess, verifiedAccess, offlineAccess
    }

    struct Evidence: Equatable {
        var id: UInt64
        var productID: String
        var signedAt: Date
        var validUntil: Date?
        var revokedOrUpgraded = false
    }

    struct Snapshot {
        var evidence: [Evidence]
        var complete: Bool
        private(set) var unresolvedDeadlines: [Date] = []

        mutating func record(_ item: Evidence, resolved: Bool) {
            if resolved {
                evidence.append(item)
            } else if let deadline = item.validUntil {
                // Used solely to schedule a reread; never an access grant.
                unresolvedDeadlines.append(deadline)
            }
            complete = complete && resolved
        }

        func crossedDeadline(startedAt: Date, now: Date) -> Bool {
            let crossed = { (deadline: Date) in startedAt < deadline && deadline <= now }
            return unresolvedDeadlines.contains(where: crossed) || evidence.contains { item in
                guard !item.revokedOrUpgraded, let deadline = item.validUntil else { return false }
                return crossed(deadline)
            }
        }
    }

    struct ReadRetry {
        private var attempts = 0

        mutating func takeDelay() -> Int? {
            let delays = [2, 5, 10]
            guard attempts < delays.count else { return nil }
            defer { attempts += 1 }
            return delays[attempts]
        }

        mutating func reset() { attempts = 0 }
    }

    // StoreKit's verified on-device entitlements also work offline. If the
    // result is indeterminate, only this session's verified evidence can carry
    // access, for 24 hours at most and never past signed expiry (or Apple grace).
    // No application-owned entitlement is read from or written to preferences.
    private struct Grant {
        let evidence: Evidence
        let deadline: Date
        let fallbackDeadline: Date
        var current: Bool

        var effectiveDeadline: Date { current ? deadline : fallbackDeadline }
    }

    private var grants: [UInt64: Grant] = [:]
    // Keep signed ordering even after the corresponding grant expires.
    private var latestSignedDates: [UInt64: Date] = [:]
    private var propagationDeadlines: [UInt64: Date] = [:]
    private var observedInSnapshot: Set<UInt64> = []
    private var invalidatedIDs: Set<UInt64> = []
    private var requiresFreshRead = false
    private(set) var state: State = .unknown
    var isPro: Bool { state == .verifiedAccess || state == .offlineAccess }
    var nextDeadline: Date? {
        grants.map { id, grant in
            min(grant.effectiveDeadline, propagationDeadlines[id] ?? .distantFuture)
        }.min()
    }

    mutating func reconcile(
        _ snapshot: Snapshot, including updates: [Evidence] = [],
        includingCheckout checkout: [Evidence] = [], now: Date
    ) {
        let currentUpdates = (requiresFreshRead ? [] : updates) + checkout
        if snapshot.complete { requiresFreshRead = false }
        let evidence = (snapshot.evidence + currentUpdates).filter { Self.productIDs.contains($0.productID) }
        for item in evidence where item.revokedOrUpgraded {
            invalidatedIDs.insert(item.id)
            grants[item.id] = nil
            propagationDeadlines[item.id] = nil
        }

        for item in snapshot.evidence where Self.productIDs.contains(item.productID) {
            observedInSnapshot.insert(item.id)
            propagationDeadlines[item.id] = nil
        }
        for item in currentUpdates where Self.productIDs.contains(item.productID) && !item.revokedOrUpgraded {
            guard !observedInSnapshot.contains(item.id), !invalidatedIDs.contains(item.id),
                  latestSignedDates[item.id] == nil, let until = item.validUntil, until > now
            else { continue }
            // Direct verified delivery can precede StoreKit's entitlement index.
            propagationDeadlines[item.id] = min(until, now.addingTimeInterval(30))
        }
        for (id, deadline) in propagationDeadlines where deadline <= now {
            grants[id] = nil
        }
        propagationDeadlines = propagationDeadlines.filter { $0.value > now }

        var next = snapshot.complete ? [:] : grants
        if snapshot.complete {
            for id in propagationDeadlines.keys {
                next[id] = grants[id]
            }
        }
        for id in next.keys {
            next[id]?.current = snapshot.complete && propagationDeadlines[id] != nil
        }

        // Take the newest signed version per transaction; a lagging snapshot
        // must not replace a renewal already delivered by Transaction.updates.
        for item in evidence.sorted(by: { $0.signedAt < $1.signedAt }) where !invalidatedIDs.contains(item.id) {
            if let latest = latestSignedDates[item.id], item.signedAt < latest {
                if var retained = next[item.id] ?? grants[item.id],
                   retained.evidence.signedAt == latest {
                    retained.current = retained.current && snapshot.complete
                    next[item.id] = retained
                }
                continue
            }
            latestSignedDates[item.id] = item.signedAt
            if let deadline = item.validUntil, deadline > now {
                next[item.id] = Grant(evidence: item, deadline: deadline,
                                      fallbackDeadline: min(deadline, now.addingTimeInterval(24 * 60 * 60)), current: true)
            } else {
                next[item.id] = nil
            }
        }
        grants = next.filter { $0.value.effectiveDeadline > now }
        publishState(otherwise: snapshot.complete ? .verifiedNoAccess : .unknown)
    }

    mutating func invalidate(_ evidence: Evidence, now: Date) {
        guard Self.productIDs.contains(evidence.productID), evidence.revokedOrUpgraded else { return }
        invalidatedIDs.insert(evidence.id)
        grants[evidence.id] = nil
        propagationDeadlines[evidence.id] = nil
        advance(to: now)
    }

    mutating func requireFreshReadAfterClockCorrection() {
        requiresFreshRead = true
        grants.removeAll()
        propagationDeadlines.removeAll()
        state = .unknown
    }

    mutating func advance(to now: Date) {
        let otherwise: State = state == .verifiedNoAccess ? .verifiedNoAccess : .unknown
        grants = grants.filter { id, grant in
            grant.effectiveDeadline > now && (propagationDeadlines[id] ?? .distantFuture) > now
        }
        propagationDeadlines = propagationDeadlines.filter { $0.value > now }
        publishState(otherwise: otherwise)
    }

    func grantsAccess(for evidence: Evidence) -> Bool {
        !evidence.revokedOrUpgraded && grants[evidence.id]?.evidence.productID == evidence.productID
    }

    func transactionIDs(for productID: String) -> Set<UInt64> {
        Set(grants.values.filter { $0.evidence.productID == productID }.map(\.evidence.id))
    }

    private mutating func publishState(otherwise: State) {
        if grants.values.contains(where: \.current) {
            state = .verifiedAccess
        } else {
            state = grants.isEmpty ? otherwise : .offlineAccess
        }
    }
}

struct StoreKitDelivery {
    private struct Key: Hashable {
        let id: UInt64
        let validUntil: Date?
        let revokedOrUpgraded: Bool

        init(_ evidence: StoreKitAccessPolicy.Evidence) {
            id = evidence.id
            validUntil = evidence.validUntil
            revokedOrUpgraded = evidence.revokedOrUpgraded
        }
    }

    private var inFlight: Set<Key> = []
    private var completed: Set<Key> = []

    mutating func begin(_ evidence: StoreKitAccessPolicy.Evidence) -> Bool {
        let key = Key(evidence)
        return StoreKitAccessPolicy.productIDs.contains(evidence.productID)
            && !completed.contains(key) && inFlight.insert(key).inserted
    }

    mutating func finished(_ evidence: StoreKitAccessPolicy.Evidence) {
        let key = Key(evidence)
        guard inFlight.remove(key) != nil else { return }
        completed.insert(key)
    }

    mutating func leaveUnfinished(_ evidence: StoreKitAccessPolicy.Evidence) {
        inFlight.remove(Key(evidence))
    }
}
