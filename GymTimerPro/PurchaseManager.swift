import Combine
import Foundation
import OSLog
import StoreKit

@MainActor
final class PurchaseManager: ObservableObject {
    typealias CatalogState = StoreKitCatalogState
    typealias AccessState = StoreKitAccessPolicy.State

    enum CheckoutState: Equatable {
        case idle, purchasing, pending, cancelled, confirmed, failed
    }

    static let monthlyProductID = StoreKitAccessPolicy.monthlyProductID
    static let annualProductID = StoreKitAccessPolicy.annualProductID
    static let proProductIDs = StoreKitAccessPolicy.productIDs

    @Published private(set) var accessState: AccessState = .unknown
    @Published private(set) var isPro = false
    @Published private(set) var proProductsByID: [String: Product] = [:]
    @Published private(set) var catalogState: CatalogState = .idle
    @Published private(set) var checkoutState: CheckoutState = .idle

    var proProducts: [Product] {
        Self.proProductIDs.compactMap { proProductsByID[$0] }
    }

    private let monitorsEntitlements: Bool
    private let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "RepBuzz", category: "StoreKitAccess")
    private let clock = ContinuousClock()
    private var clockAnchor = ContinuousClock.now
    private var wallAnchor = Date.now
    private var access = StoreKitAccessPolicy()
    private var delivery = StoreKitDelivery()
    private var updatesTask: Task<Void, Never>?
    private var reconciliationTask: Task<Void, Never>?
    private var readRetryTask: Task<Void, Never>?
    private var readRetry = StoreKitAccessPolicy.ReadRetry()
    private var expiryTask: Task<Void, Never>?
    private var scheduledDeadline: Date?
    private var catalogTask: Task<Void, Never>?
    private var lastCatalogLoad: ContinuousClock.Instant?
    private var checkoutTask: Task<Void, Never>?
    private struct PendingCheckout: Equatable {
        let id = UUID()
        let productID: String
        let previousTransactions: Set<UInt64>
    }

    private var pendingCheckout: PendingCheckout?
    private var restoring = false
    private var updatesToReconcile: [(evidence: StoreKitAccessPolicy.Evidence, freshCheckout: Bool)] = []
    private var entitlementGeneration = UUID()
    private var graceReads: [UInt64: (evidence: StoreKitAccessPolicy.Evidence, task: Task<Void, Never>)] = [:]
    private let deliveryGraceReads = StoreKitGraceDeliveryReads()

    init(startTasks: Bool = true) {
        monitorsEntitlements = startTasks
        guard startTasks else { return }

        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                guard let self, !Task.isCancelled else { return }
                guard case .verified(let transaction) = result else {
                    await self.reconcileEntitlements()
                    continue
                }
                await self.deliver(transaction)
            }
        }
        Task { [weak self] in await self?.reconcileEntitlements() }
        Task { [weak self] in await self?.loadProducts() }
    }

    deinit {
        updatesTask?.cancel()
        expiryTask?.cancel()
        readRetryTask?.cancel()
        graceReads.values.forEach { $0.task.cancel() }
    }

    func loadProducts(force: Bool = false) async {
        if let catalogTask {
            await catalogTask.value
            return
        }
        if !force, catalogState == .available, let lastCatalogLoad,
           lastCatalogLoad.duration(to: clock.now) < .seconds(300) {
            return
        }

        catalogState = .loading
        let task = Task { [weak self] in
            guard let self else { return }
            defer { self.catalogTask = nil }
            do {
                let products = try await Product.products(for: Self.proProductIDs)
                self.proProductsByID = Dictionary(
                    products.filter { Self.proProductIDs.contains($0.id) }.map { ($0.id, $0) },
                    uniquingKeysWith: { first, _ in first }
                )
                self.lastCatalogLoad = self.clock.now
                self.catalogState = .loaded(Set(self.proProductsByID.keys))
            } catch {
                self.proProductsByID = [:]
                self.catalogState = .connectionError
            }
        }
        catalogTask = task
        await task.value
    }

    func reconcileEntitlements() async {
        reevaluateAccess()
        if let reconciliationTask {
            await reconciliationTask.value
            return
        }
        let task = Task { [weak self] in
            guard let self else { return }
            await self.readAndApplyEntitlements()
        }
        reconciliationTask = task
        await task.value
    }

    func reconcileOnActivation() async {
        readRetry.reset()
        let systemTime = Date.now
        if entitlementTime().timeIntervalSince(systemTime) > 60 {
            // Recover from a previously observed forward wall-clock jump.
            // Rebase only when asking StoreKit for fresh evidence, never by
            // extending a cached grant against the corrected device time.
            wallAnchor = systemTime
            clockAnchor = clock.now
            entitlementGeneration = UUID()
            updatesToReconcile.removeAll()
            graceReads.values.forEach { $0.task.cancel() }
            graceReads.removeAll()
            deliveryGraceReads.cancelAll()
            access.requireFreshReadAfterClockCorrection()
        }
        await reconcileEntitlements()
    }

    func purchase(
        productID: String,
        using action: @escaping @MainActor (Product) async throws -> Product.PurchaseResult
    ) async {
        guard checkoutTask == nil, !restoring else { return }
        guard let product = proProductsByID[productID] else {
            checkoutState = .failed
            return
        }
        pendingCheckout = nil
        checkoutState = .purchasing

        // An unstructured task belongs to the manager, not the presenting
        // sheet. Dismissal or foreground recovery never retries payment.
        let task = Task { [weak self] in
            guard let self else { return }
            defer { self.checkoutTask = nil }
            self.checkoutState = await self.performPurchase(of: product, using: action)
        }
        checkoutTask = task
        await task.value
    }

    func restorePurchases() async -> Bool {
        guard !restoring, checkoutTask == nil else { return false }
        restoring = true
        defer { restoring = false }
        do {
            try await AppStore.sync()
        } catch {
            await reconcileEntitlements()
            return false
        }
        // Join any older read first, then take a snapshot after sync.
        await reconciliationTask?.value
        await reconcileEntitlements()
        return accessState == .verifiedAccess || accessState == .verifiedNoAccess
    }

    func recoverPendingCheckout() async {
        guard checkoutState == .pending, let pending = pendingCheckout else { return }
        await reconcileEntitlements()
        // A matching approval observed during reconciliation wins. Otherwise,
        // clear only the presentation lock; never replay a StoreKit purchase.
        // Late verified approvals still flow through Transaction.updates.
        guard checkoutState == .pending, pendingCheckout == pending else { return }
        pendingCheckout = nil
        checkoutState = .idle
    }

    private func performPurchase(
        of product: Product,
        using action: @MainActor (Product) async throws -> Product.PurchaseResult
    ) async -> CheckoutState {
        let previousTransactions = access.transactionIDs(for: product.id)
        do {
            switch try await action(product) {
            case .success(.verified(let transaction)) where transaction.productID == product.id:
                // This verified result has just arrived, even when the checkout
                // sheet opened before the clock was corrected.
                await deliver(transaction, source: .checkout)
                return access.transactionIDs(for: product.id).contains(transaction.id) ? .confirmed : .failed
            case .success:
                await reconcileEntitlements()
                return .failed
            case .pending:
                if !access.transactionIDs(for: product.id).isSubset(of: previousTransactions) { return .confirmed }
                pendingCheckout = PendingCheckout(productID: product.id, previousTransactions: previousTransactions)
                return .pending
            case .userCancelled:
                return .cancelled
            @unknown default:
                await reconcileEntitlements()
                return .failed
            }
        } catch StoreKitError.userCancelled {
            return .cancelled
        } catch {
            await reconcileEntitlements()
            return .failed
        }
    }

    private func deliver(_ transaction: Transaction, source: StoreKitAccessPolicy.DeliverySource = .listener) async {
        guard Self.proProductIDs.contains(transaction.productID) else { return }
        let evidence = Self.evidence(for: transaction)
        if !evidence.revokedOrUpgraded, let expiry = evidence.validUntil, expiry <= entitlementTime() {
            let generation = entitlementGeneration
            let read = deliveryGraceReads.submit(evidence, observe: {
                let accepted = access.observeVerifiedPaidExpiry(evidence, now: entitlementTime())
                publishAccess()
                return accepted
            }, resolve: { [weak self] in
                let status = await Self.verifiedGraceStatus(of: transaction, paid: evidence)
                guard let self, !Task.isCancelled, self.entitlementGeneration == generation else { return }
                await self.completeExpiredDelivery(transaction, paid: evidence, status: status, source: source)
            })
            // Only a checkout waiting on its own result may join this lookup.
            // The serial update listener must keep consuming terminal events.
            if source == .checkout { await read?.value }
            return
        }
        if evidence.revokedOrUpgraded {
            deliveryGraceReads.cancel(evidence.id)
        }
        let resolved = evidence.revokedOrUpgraded || evidence.validUntil != nil
        let freshCheckout = source == .checkout
        guard delivery.begin(evidence) else {
            if freshCheckout, resolved, !evidence.revokedOrUpgraded, !access.grantsAccess(for: evidence),
               delivery.isDelivering(evidence) {
                access.applyVerifiedDelivery(evidence, source: source, now: entitlementTime())
                publishAccess()
                updatesToReconcile.append((evidence, true))
                await reconcileEntitlements()
            } else {
                await reconciliationTask?.value
            }
            return
        }

        // A verified terminal update takes effect before waiting on any read.
        access.invalidate(evidence, now: entitlementTime())
        if freshCheckout && resolved && !evidence.revokedOrUpgraded {
            access.applyVerifiedDelivery(evidence, source: source, now: entitlementTime())
        }
        publishAccess()
        if resolved { updatesToReconcile.append((evidence, freshCheckout)) }
        await reconcileEntitlements()
        let needsGrant = !evidence.revokedOrUpgraded
            && (!resolved || (evidence.verifiedDeadline.map { $0 > entitlementTime() } ?? false))
        if needsGrant, !access.grantsAccess(for: evidence) {
            delivery.leaveUnfinished(evidence)
            return
        }
        // Publish access (or removal) before finishing any owned transaction.
        await transaction.finish()
        delivery.finished(evidence)
    }

    private func completeExpiredDelivery(
        _ transaction: Transaction, paid: StoreKitAccessPolicy.Evidence,
        status: GraceStatus, source: StoreKitAccessPolicy.DeliverySource
    ) async {
        let now = entitlementTime()
        switch status {
        case .unresolved:
            return // Signed expiry already applied; leave the delivery unfinished.
        case .revoked(let terminal):
            access.applyVerifiedRevocation(terminal, now: now)
        case .ended:
            access.applyVerifiedGraceEnd(for: paid, now: now)
        case .grace(let grace):
            guard delivery.begin(paid) else { return }
            if grace > now {
                access.applyVerifiedGrace(for: paid, until: grace, now: now, delivery: source)
            } else {
                access.applyVerifiedGraceEnd(for: paid, now: now)
            }
            publishAccess()
            if grace > now && !access.grantsAccess(for: paid) {
                delivery.leaveUnfinished(paid)
                return
            }
            await transaction.finish()
            delivery.finished(paid)
            return
        }
        publishAccess()
        guard delivery.begin(paid) else { return }
        await transaction.finish()
        delivery.finished(paid)
    }

    private func readAndApplyEntitlements() async {
        defer { reconciliationTask = nil }
        while true {
            let generation = entitlementGeneration
            let updateCount = updatesToReconcile.count
            let startedAt = entitlementTime()
            let (snapshot, transactions) = await readCurrentEntitlements()
            // A transaction arrived during this read. Retake the snapshot and
            // include all verified updates so an older response cannot win.
            guard generation == entitlementGeneration, updatesToReconcile.count == updateCount else { continue }
            let now = entitlementTime()
            if snapshot.crossedDeadline(startedAt: startedAt, now: now) { continue }
            access.reconcile(snapshot,
                             including: updatesToReconcile.filter { !$0.freshCheckout }.map(\.evidence),
                             includingCheckout: updatesToReconcile.filter(\.freshCheckout).map(\.evidence),
                             now: now)
            updatesToReconcile.removeAll()
            publishAccess()
            scheduleGraceReads(transactions, now: now)
            let incompleteRead = !snapshot.complete && (accessState == .unknown || !snapshot.unresolvedDeadlines.isEmpty)
            let awaitingGrace = transactions.values.contains { transaction in
                access.needsGraceRetry(for: Self.evidence(for: transaction), now: now)
            }
            scheduleReadRetry(ifUnresolved: incompleteRead || awaitingGrace)
            return
        }
    }

    private func readCurrentEntitlements() async -> (StoreKitAccessPolicy.Snapshot, [UInt64: Transaction]) {
        var snapshot = StoreKitAccessPolicy.Snapshot(evidence: [], complete: true)
        var transactions: [UInt64: Transaction] = [:]
        // This StoreKit sequence does not throw. An empty completed sequence
        // describes the local StoreKit view, not a successful network check.
        for await result in Transaction.currentEntitlements {
            switch result {
            case .verified(let transaction) where Self.proProductIDs.contains(transaction.productID):
                snapshot.recordPaid(Self.evidence(for: transaction))
                if transactions[transaction.id].map({ $0.signedDate <= transaction.signedDate }) ?? true {
                    transactions[transaction.id] = transaction
                }
            case .unverified(let transaction, _) where Self.proProductIDs.contains(transaction.productID):
                snapshot.complete = false
            default:
                break
            }
        }
        return (snapshot, transactions)
    }

    private static func evidence(for transaction: Transaction) -> StoreKitAccessPolicy.Evidence {
        StoreKitAccessPolicy.Evidence(
            id: transaction.id, productID: transaction.productID, signedAt: transaction.signedDate,
            validUntil: transaction.expirationDate, revokedOrUpgraded: transaction.revocationDate != nil || transaction.isUpgraded
        )
    }

    private enum GraceStatus {
        case grace(Date)
        case ended
        case revoked(StoreKitAccessPolicy.Evidence)
        case unresolved
    }

    private static func verifiedGraceStatus(
        of transaction: Transaction, paid: StoreKitAccessPolicy.Evidence
    ) async -> GraceStatus {
        guard let status = await transaction.subscriptionStatus,
              case .verified(let latest) = status.transaction, latest.id == paid.id,
              latest.productID == paid.productID, latest.signedDate >= paid.signedAt else { return .unresolved }
        let latestEvidence = evidence(for: latest)
        if latestEvidence.revokedOrUpgraded { return .revoked(latestEvidence) }
        guard case .verified(let renewal) = status.renewalInfo else { return .unresolved }
        if status.state == .inGracePeriod, let grace = renewal.gracePeriodExpirationDate { return .grace(grace) }
        if (status.state == .expired || status.state == .inBillingRetryPeriod),
           renewal.gracePeriodExpirationDate == nil { return .ended }
        return .unresolved
    }

    private func scheduleGraceReads(_ transactions: [UInt64: Transaction], now: Date) {
        for (id, read) in graceReads where transactions[id].map(Self.evidence(for:)) != read.evidence {
            read.task.cancel()
            graceReads[id] = nil
        }
        let generation = entitlementGeneration
        for transaction in transactions.values {
            let paid = Self.evidence(for: transaction)
            guard graceReads[paid.id] == nil, access.shouldReadGrace(for: paid, now: now),
                  let expiry = paid.validUntil else { continue }
            let task = Task { [weak self] in
                let status = await Self.verifiedGraceStatus(of: transaction, paid: paid)
                guard let self, !Task.isCancelled, self.entitlementGeneration == generation else { return }
                self.graceReads[paid.id] = nil
                let now = self.entitlementTime()
                switch status {
                case .revoked(let terminal):
                    self.access.applyVerifiedRevocation(terminal, now: now)
                case .grace(let grace) where grace > now:
                    self.access.applyVerifiedGrace(for: paid, until: grace, now: now)
                case .grace, .ended:
                    self.access.applyVerifiedGraceEnd(for: paid, now: now)
                case .unresolved:
                    if expiry <= now {
                        self.logger.notice("Verified subscription grace status is unresolved after paid expiry.")
                    }
                }
                self.publishAccess()
            }
            graceReads[paid.id] = (paid, task)
        }
    }

    private func entitlementTime() -> Date {
        let instant = clock.now
        let elapsed = clockAnchor.duration(to: instant).components
        let monotonicDate = wallAnchor.addingTimeInterval(Double(elapsed.seconds) + Double(elapsed.attoseconds) / 1e18)
        let wallTime = Date.now
        if wallTime > monotonicDate {
            wallAnchor = wallTime
            clockAnchor = instant
            return wallTime
        }
        return monotonicDate
    }

    private func reevaluateAccess() {
        access.advance(to: entitlementTime())
        publishAccess()
    }

    private func publishAccess() {
        if isPro != access.isPro { isPro = access.isPro }
        if accessState != access.state { accessState = access.state }
        if let pendingCheckout, checkoutState == .pending,
           !access.transactionIDs(for: pendingCheckout.productID).isSubset(of: pendingCheckout.previousTransactions) {
            self.pendingCheckout = nil
            checkoutState = .confirmed
        }
        scheduleExpiryCheck()
    }

    private func scheduleExpiryCheck() {
        guard monitorsEntitlements else { return }
        let deadline = access.nextDeadline
        if expiryTask != nil, scheduledDeadline == deadline { return }
        expiryTask?.cancel()
        expiryTask = nil
        scheduledDeadline = deadline
        guard let deadline else { return }

        // Local StoreKit can learn of expiry/revocation before the previous
        // signed deadline (for example via Xcode's simulated expiry).
        let delay = max(0, min(10, deadline.timeIntervalSince(entitlementTime())))
        expiryTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            guard let self, !Task.isCancelled else { return }
            self.expiryTask = nil
            self.reevaluateAccess()
            if self.reconciliationTask == nil { await self.reconcileEntitlements() }
        }
    }

    private func scheduleReadRetry(ifUnresolved unresolved: Bool) {
        guard monitorsEntitlements else { return }
        if !unresolved {
            readRetryTask?.cancel()
            readRetryTask = nil
            readRetry.reset()
            return
        }
        guard readRetryTask == nil, let delay = readRetry.takeDelay() else { return }
        readRetryTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(delay)) } catch { return }
            guard let self, !Task.isCancelled else { return }
            self.readRetryTask = nil
            await self.reconcileEntitlements()
        }
    }
}
