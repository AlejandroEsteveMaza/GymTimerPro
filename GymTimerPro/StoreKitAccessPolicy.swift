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
        var graceUntil: Date?

        var verifiedDeadline: Date? {
            guard let validUntil else { return nil }
            return max(validUntil, graceUntil ?? validUntil)
        }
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

        mutating func recordPaid(_ item: Evidence) {
            record(item, resolved: item.revokedOrUpgraded || item.validUntil != nil)
        }

        func crossedDeadline(startedAt: Date, now: Date) -> Bool {
            let crossed = { (deadline: Date) in startedAt < deadline && deadline <= now }
            return unresolvedDeadlines.contains(where: crossed) || evidence.contains { item in
                guard !item.revokedOrUpgraded, let deadline = item.validUntil else { return false }
                return crossed(deadline)
            }
        }
    }

    enum DeliverySource: Equatable {
        case checkout
        case listener
    }

    mutating func applyVerifiedDelivery(_ item: Evidence, source: DeliverySource, now: Date) {
        let isCheckout = source == .checkout
        reconcile(.init(evidence: [], complete: false),
                  including: isCheckout ? [] : [item], includingCheckout: isCheckout ? [item] : [],
                  now: now, observesInventory: false)
    }

    mutating func observeVerifiedPaidExpiry(_ paid: Evidence, now: Date) -> Bool {
        guard Self.productIDs.contains(paid.productID), !paid.revokedOrUpgraded,
              !invalidatedIDs.contains(paid.id), let expiry = paid.validUntil, expiry <= now,
              latestSignedDates[paid.id].map({ $0 <= paid.signedAt }) ?? true else { return false }
        latestSignedDates[paid.id] = paid.signedAt
        if grants[paid.id]?.evidence.signedAt != paid.signedAt || !hasVerifiedGrace(for: paid, now: now) {
            grants[paid.id] = nil
            propagationDeadlines[paid.id] = nil
        }
        advance(to: now)
        return true
    }

    mutating func applyVerifiedGrace(for paid: Evidence, until: Date, now: Date, delivery: DeliverySource? = nil) {
        guard latestSignedDates[paid.id] == paid.signedAt,
              !invalidatedIDs.contains(paid.id), let expiry = paid.validUntil,
              until > max(expiry, now) else { return }
        let indexed = currentInventory[paid.id]
        if indexed != paid {
            let indexedVersionLags = indexed.map {
                $0.productID == paid.productID && $0.signedAt < paid.signedAt
            } ?? false
            guard let delivery, !requiresFreshRead || delivery == .checkout,
                  indexedVersionLags || !observedInSnapshot.contains(paid.id),
                  propagationDeadlines[paid.id] == nil else { return }
            propagationDeadlines[paid.id] = min(until, now.addingTimeInterval(30))
        }
        var evidence = paid
        evidence.graceUntil = until
        noGrace[paid.id] = nil
        grants[paid.id] = Grant(evidence: evidence, deadline: until,
                               fallbackDeadline: min(until, now.addingTimeInterval(24 * 60 * 60)), current: true)
        publishState(otherwise: .unknown)
    }

    mutating func applyVerifiedGraceEnd(for paid: Evidence, now: Date) {
        guard currentInventory[paid.id] == paid, latestSignedDates[paid.id] == paid.signedAt,
              !invalidatedIDs.contains(paid.id), let expiry = paid.validUntil, expiry <= now else { return }
        noGrace[paid.id] = paid
        grants[paid.id] = nil
        advance(to: now)
        publishInventoryState(now: now)
    }

    mutating func applyVerifiedRevocation(_ terminal: Evidence, now: Date) {
        guard terminal.revokedOrUpgraded else { return }
        invalidate(terminal, now: now)
        publishInventoryState(now: now)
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
    private var currentInventory: [UInt64: Evidence] = [:]
    private var inventoryComplete = false
    private var noGrace: [UInt64: Evidence] = [:]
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
        includingCheckout checkout: [Evidence] = [], now: Date, observesInventory: Bool = true
    ) {
        let currentUpdates = ((requiresFreshRead ? [] : updates) + checkout).filter { item in
            // A successful delivery can seed the index bridge once. Seeing
            // that same unindexed observation later does not renew the bridge.
            item.revokedOrUpgraded || observedInSnapshot.contains(item.id) ||
                (latestSignedDates[item.id].map { item.signedAt > $0 } ?? true)
        }
        if snapshot.complete { requiresFreshRead = false }
        let evidence = (snapshot.evidence + currentUpdates).filter { Self.productIDs.contains($0.productID) }
        for item in evidence where item.revokedOrUpgraded {
            invalidatedIDs.insert(item.id)
            grants[item.id] = nil
            propagationDeadlines[item.id] = nil
            noGrace[item.id] = nil
        }

        if observesInventory {
            inventoryComplete = snapshot.complete
            currentInventory.removeAll(keepingCapacity: true)
            for item in snapshot.evidence where Self.productIDs.contains(item.productID) &&
                !item.revokedOrUpgraded && !invalidatedIDs.contains(item.id) {
                if currentInventory[item.id].map({ $0.signedAt <= item.signedAt }) ?? true {
                    currentInventory[item.id] = item
                }
                observedInSnapshot.insert(item.id)
                // An older paid row cannot end the indexing bridge for newer signed grace.
                let hasNewerGrace = grants[item.id].map {
                    $0.evidence.graceUntil != nil && $0.evidence.signedAt > item.signedAt
                } ?? false
                if !hasNewerGrace { propagationDeadlines[item.id] = nil }
            }
            noGrace = noGrace.filter { currentInventory[$0.key] == $0.value }
        }
        for item in currentUpdates where Self.productIDs.contains(item.productID) && !item.revokedOrUpgraded {
            guard !observedInSnapshot.contains(item.id), !invalidatedIDs.contains(item.id),
                  latestSignedDates[item.id] == nil, let until = item.verifiedDeadline, until > now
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
        if observesInventory {
            for id in next.keys {
                next[id]?.current = snapshot.complete && propagationDeadlines[id] != nil
            }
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
            if let retained = grants[item.id], retained.evidence.graceUntil != nil,
               retained.evidence.signedAt == item.signedAt,
               retained.evidence.validUntil == item.validUntil,
               retained.effectiveDeadline > now {
                next[item.id] = retained
                continue
            }
            if let deadline = item.verifiedDeadline, deadline > now {
                next[item.id] = Grant(evidence: item, deadline: deadline,
                                      fallbackDeadline: min(deadline, now.addingTimeInterval(24 * 60 * 60)), current: true)
            } else {
                next[item.id] = nil
            }
        }
        grants = next.filter { $0.value.effectiveDeadline > now }
        publishInventoryState(now: now)
    }

    mutating func invalidate(_ evidence: Evidence, now: Date) {
        guard Self.productIDs.contains(evidence.productID), evidence.revokedOrUpgraded else { return }
        invalidatedIDs.insert(evidence.id)
        grants[evidence.id] = nil
        currentInventory[evidence.id] = nil
        noGrace[evidence.id] = nil
        propagationDeadlines[evidence.id] = nil
        advance(to: now)
    }

    mutating func requireFreshReadAfterClockCorrection() {
        requiresFreshRead = true
        grants.removeAll()
        currentInventory.removeAll()
        inventoryComplete = false
        noGrace.removeAll()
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

    func hasVerifiedGrace(for evidence: Evidence, now: Date) -> Bool {
        guard let grant = grants[evidence.id], grant.evidence.signedAt == evidence.signedAt,
              let grace = grant.evidence.graceUntil else { return false }
        return grace > now
    }

    func shouldReadGrace(for paid: Evidence, now: Date) -> Bool {
        guard currentInventory[paid.id] == paid, !invalidatedIDs.contains(paid.id),
              noGrace[paid.id] != paid, let expiry = paid.validUntil else { return false }
        // Continue checking even while grace grants access: a verified
        // terminal status can arrive before currentEntitlements catches up.
        return expiry.timeIntervalSince(now) <= 20
    }

    func needsGraceRetry(for paid: Evidence, now: Date) -> Bool {
        shouldReadGrace(for: paid, now: now) && (paid.validUntil ?? .distantFuture) <= now &&
            !hasVerifiedGrace(for: paid, now: now)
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

    private mutating func publishInventoryState(now: Date) {
        let unresolved = currentInventory.values.contains { needsGraceRetry(for: $0, now: now) }
        publishState(otherwise: inventoryComplete && !unresolved ? .verifiedNoAccess : .unknown)
    }
}

@MainActor
final class StoreKitGraceDeliveryReads {
    private var reads: [UInt64: (signedAt: Date, task: Task<Void, Never>)] = [:]

    func submit(
        _ paid: StoreKitAccessPolicy.Evidence, observe: () -> Bool, resolve: @escaping @MainActor () async -> Void
    ) -> Task<Void, Never>? {
        guard observe() else { return nil }
        if let read = reads[paid.id], read.signedAt >= paid.signedAt { return read.task }
        cancel(paid.id)
        let task = Task { [weak self] in
            guard !Task.isCancelled else { return }
            await resolve()
            if !Task.isCancelled { self?.reads[paid.id] = nil }
        }
        reads[paid.id] = (paid.signedAt, task)
        return task
    }

    func cancel(_ id: UInt64) {
        reads.removeValue(forKey: id)?.task.cancel()
    }

    func cancelAll() {
        for read in reads.values { read.task.cancel() }
        reads.removeAll()
    }

    deinit {
        for read in reads.values { read.task.cancel() }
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

    func isDelivering(_ evidence: StoreKitAccessPolicy.Evidence) -> Bool {
        inFlight.contains(Key(evidence))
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
