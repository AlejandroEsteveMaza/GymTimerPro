import Foundation

@main
struct EntitlementRegression {
    typealias Policy = StoreKitAccessPolicy
    typealias Evidence = Policy.Evidence

    static func date(_ seconds: TimeInterval) -> Date {
        Date(timeIntervalSince1970: seconds)
    }

    static func transaction(
        _ id: UInt64 = 1, productID: String = "premium_monthly",
        signed: TimeInterval = 100, expires: TimeInterval? = 200, revoked: Bool = false
    ) -> Evidence {
        Evidence(id: id, productID: productID, signedAt: date(signed),
                 validUntil: expires.map(date), revokedOrUpgraded: revoked)
    }

    @MainActor static func main() async {
        var failures: [String] = []
        var count = 0
        func check(_ condition: @autoclosure () -> Bool, _ rule: String) {
            count += 1
            if !condition() { failures.append(rule) }
        }

        check(Policy.productIDs == ["premium_yearly", "premium_monthly"], "preserves SKU identities and annual-first ordering")
        check(StoreKitCatalogState.loaded([]) == .unavailable, "empty successful catalog is unavailable")
        check(StoreKitCatalogState.loaded(["premium_monthly", "unrelated"]) == .partial, "only recognized SKUs count toward a full catalog")
        check(StoreKitCatalogState.loaded(Set(Policy.productIDs)) == .available, "partial catalog can recover to both SKUs")

        var access = Policy()
        check(access.state == .unknown && !access.isPro, "cold start without verified evidence is unknown and Free")
        access.reconcile(.init(evidence: [], complete: false), now: date(100))
        check(access.state == .unknown && !access.isPro, "error or unverified matching transaction alone never unlocks or proves absence")
        access.reconcile(.init(evidence: [transaction(productID: "unrelated")], complete: true), now: date(100))
        check(access.state == .verifiedNoAccess && !access.isPro, "complete scan with only unrelated SKUs proves no Pro access")

        let monthly = transaction()
        let annual = transaction(2, productID: "premium_yearly", expires: 300)
        access.reconcile(.init(evidence: [], complete: true), including: [monthly], now: date(100))
        check(access.state == .verifiedAccess && access.isPro && access.grantsAccess(for: monthly),
              "verified monthly checkout is delivered even if the snapshot has not caught up")
        access.reconcile(.init(evidence: [], complete: true), now: date(101))
        check(access.isPro, "a second lagging read does not undo a just-verified purchase")
        access.reconcile(.init(evidence: [], complete: true), now: date(130))
        check(!access.isPro, "the checkout propagation bridge is bounded")
        access.reconcile(.init(evidence: [annual], complete: true), now: date(100))
        check(access.state == .verifiedAccess && access.isPro && access.grantsAccess(for: annual),
              "annual current entitlement preserves existing Pro independently of checkout")

        let renewed = transaction(2, productID: "premium_yearly", signed: 180, expires: 500)
        access.reconcile(.init(evidence: [annual], complete: true), including: [renewed], now: date(180))
        access.reconcile(.init(evidence: [annual], complete: true), now: date(300))
        check(access.isPro && access.nextDeadline == date(500), "older snapshot cannot replace a delivered same-ID renewal")
        access.advance(to: date(500))
        check(access.state == .unknown && !access.isPro && access.nextDeadline == nil, "open-app expiry fails closed before scanning again")
        access.reconcile(.init(evidence: [], complete: true), now: date(500))
        check(access.state == .verifiedNoAccess && !access.isPro, "complete post-expiry scan confirms absence")

        access = Policy()
        let grace = transaction(expires: 250)
        access.reconcile(.init(evidence: [grace], complete: true), now: date(201))
        check(access.isPro && access.nextDeadline == date(250), "a normalized Apple grace deadline preserves access after paid expiry")
        access.reconcile(.init(evidence: [], complete: false), now: date(202))
        check(access.state == .offlineAccess && access.nextDeadline == date(250), "unresolved grace status preserves previously verified grace only to its deadline")
        access.advance(to: date(250))
        check(!access.isPro, "Apple grace also expires while the app remains open")

        access = Policy()
        let long = transaction(expires: 200_000)
        access.reconcile(.init(evidence: [long], complete: true), now: date(100))
        access.reconcile(.init(evidence: [], complete: false), now: date(200))
        check(access.state == .offlineAccess && access.isPro && access.nextDeadline == date(86_500),
              "indeterminate query retains a verified grant for at most 24 hours")
        access.reconcile(.init(evidence: [], complete: false), now: date(86_499))
        access.advance(to: date(86_500))
        check(access.state == .unknown && !access.isPro, "repeated errors do not extend offline access")
        access = Policy()
        access.reconcile(.init(evidence: [monthly], complete: true), now: date(100))
        access.reconcile(.init(evidence: [], complete: false), now: date(150))
        check(access.state == .offlineAccess && access.nextDeadline == date(200), "offline access never extends beyond signed expiry")
        access.reconcile(.init(evidence: [], complete: true), now: date(151))
        check(access.state == .verifiedNoAccess && !access.isPro, "completed absence clears a still-unexpired offline grant")
        access.reconcile(.init(evidence: [], complete: false), now: date(152))
        check(access.state == .unknown && !access.isPro, "errors after verified absence cannot resurrect access")

        access.reconcile(.init(evidence: [monthly, annual], complete: true), now: date(160))
        let revoked = transaction(signed: 170, revoked: true)
        access.invalidate(revoked, now: date(170))
        access.reconcile(.init(evidence: [monthly, annual], complete: true), including: [revoked], now: date(170))
        check(access.isPro && !access.grantsAccess(for: monthly) && access.grantsAccess(for: annual),
              "revocation removes only matching access and cannot be undone by stale snapshot evidence")
        access.invalidate(transaction(2, productID: "premium_yearly", signed: 175, revoked: true), now: date(175))
        check(!access.isPro, "verified revocation of final grant removes access before an async refresh")
        access.reconcile(.init(evidence: [], complete: false), now: date(176))
        check(access.state == .unknown && !access.isPro, "connection error cannot restore a revoked grant")

        var expiryOrdering = Policy()
        let olderGrant = transaction(signed: 100, expires: 400)
        let expiredUpdate = transaction(signed: 200, expires: 201)
        expiryOrdering.reconcile(.init(evidence: [olderGrant], complete: true), now: date(100))
        expiryOrdering.reconcile(.init(evidence: [], complete: true),
                                 including: [expiredUpdate], now: date(201))
        check(!expiryOrdering.isPro, "newer expired evidence removes access")
        expiryOrdering.reconcile(.init(evidence: [olderGrant], complete: true), now: date(202))
        check(!expiryOrdering.isPro, "an older snapshot cannot restore expired access")

        var clockCorrection = Policy()
        clockCorrection.reconcile(.init(evidence: [olderGrant], complete: true), now: date(100))
        clockCorrection.advance(to: date(500))
        clockCorrection.requireFreshReadAfterClockCorrection()
        clockCorrection.reconcile(.init(evidence: [], complete: false), now: date(105))
        check(!clockCorrection.isPro, "clock correction never revives a cached grant")
        clockCorrection.reconcile(.init(evidence: [olderGrant], complete: true), now: date(105))
        check(clockCorrection.isPro, "fresh verified evidence can restore the paid grant on corrected time")

        var correction = Policy()
        let checkout = transaction(42, signed: 100, expires: 1_000)
        correction.reconcile(.init(evidence: [], complete: true),
                             including: [checkout], now: date(100))
        correction.requireFreshReadAfterClockCorrection()
        correction.reconcile(.init(evidence: [], complete: false),
                             including: [checkout], now: date(110))
        check(!correction.isPro, "buffered pre-correction delivery cannot replace a verified rescan")
        let freshCheckout = transaction(43, signed: 110, expires: 1_000)
        correction.reconcile(.init(evidence: [], complete: true),
                             includingCheckout: [freshCheckout], now: date(110))
        check(correction.grantsAccess(for: freshCheckout),
              "a verified checkout started after rebasing can precede StoreKit indexing")

        let lastPaidRead = Policy.Snapshot(evidence: [monthly], complete: true)
        check(lastPaidRead.crossedDeadline(startedAt: date(199), now: date(200)),
              "a read that crossed expiry requires a new grace lookup")
        check(!lastPaidRead.crossedDeadline(startedAt: date(200), now: date(201)),
              "a read started at expiry does not repeatedly trigger a boundary read")
        var unresolvedGrace = Policy.Snapshot(evidence: [], complete: true)
        unresolvedGrace.record(monthly, resolved: false)
        check(unresolvedGrace.crossedDeadline(startedAt: date(199), now: date(200)),
              "an unresolved grace read still records its signed paid boundary for an immediate reread")
        var boundary = Policy()
        boundary.reconcile(lastPaidRead, now: date(199))
        boundary.reconcile(unresolvedGrace, now: date(200))
        check(boundary.state == .unknown && !boundary.isPro,
              "a retained paid boundary is not grace evidence")

        var transition = Policy()
        var paidInventory = Policy.Snapshot(evidence: [], complete: true)
        paidInventory.recordPaid(monthly)
        transition.reconcile(paidInventory, now: date(195))
        check(transition.isPro && transition.nextDeadline == date(200),
              "apply signed paid access before waiting for grace")
        transition.applyVerifiedGrace(for: monthly, until: date(250), now: date(199))
        var graceInventory = Policy.Snapshot(evidence: [], complete: true)
        graceInventory.recordPaid(monthly)
        transition.reconcile(graceInventory, now: date(200))
        check(transition.isPro && transition.nextDeadline == date(250),
              "the same paid transaction in inventory cannot overwrite verified grace")
        check(transition.shouldReadGrace(for: monthly, now: date(200)),
              "verified grace does not stop reading status for terminal changes")
        var revokedDuringGrace = transition
        revokedDuringGrace.applyVerifiedRevocation(transaction(revoked: true), now: date(201))
        revokedDuringGrace.reconcile(graceInventory, now: date(202))
        check(revokedDuringGrace.state == .verifiedNoAccess && !revokedDuringGrace.isPro,
              "a verified status revocation wins over lagging paid inventory")
        transition.advance(to: date(250))
        check(!transition.isPro, "grace itself ends at its verified deadline")
        transition.reconcile(.init(evidence: [], complete: true), now: date(251))
        transition.applyVerifiedGrace(for: monthly, until: date(270), now: date(251))
        check(!transition.isPro, "a late grace lookup cannot restore inventory that is no longer current")
        transition.reconcile(graceInventory, now: date(200))
        check(transition.state == .unknown && !transition.isPro,
              "inventory at paid expiry without a verified grace date does not extend access")
        var confirmedExpiry = transition
        confirmedExpiry.applyVerifiedGraceEnd(for: monthly, now: date(200))
        confirmedExpiry.reconcile(graceInventory, now: date(201))
        check(confirmedExpiry.state == .verifiedNoAccess &&
              !confirmedExpiry.needsGraceRetry(for: monthly, now: date(201)),
              "a verified expired status settles the same paid inventory without retrying as unknown")
        transition.invalidate(transaction(revoked: true), now: date(200))
        transition.applyVerifiedGrace(for: monthly, until: date(250), now: date(200))
        check(!transition.isPro, "a delayed verified grace response cannot undo revocation")

        var crossClock = Policy()
        let startedBeforeRebase = Policy.DeliverySource.checkout
        crossClock.requireFreshReadAfterClockCorrection()
        crossClock.reconcile(.init(evidence: [], complete: false),
                             including: [monthly], now: date(110))
        check(!crossClock.isPro, "queued listener evidence cannot satisfy the post-rebase read")
        crossClock.applyVerifiedDelivery(freshCheckout, source: startedBeforeRebase, now: date(110))
        check(crossClock.grantsAccess(for: freshCheckout),
              "the newly verified checkout result is accepted even if checkout started before rebasing")

        var delayedCheckout = Policy()
        delayedCheckout.requireFreshReadAfterClockCorrection()
        delayedCheckout.applyVerifiedDelivery(freshCheckout, source: .checkout, now: date(110))
        delayedCheckout.advance(to: date(140))
        delayedCheckout.reconcile(.init(evidence: [], complete: true),
                                  includingCheckout: [freshCheckout], now: date(141))
        check(!delayedCheckout.isPro, "a delayed empty read cannot replay checkout beyond the 30-second bridge")

        var indexLag = Policy()
        var graceDelivery = monthly
        graceDelivery.graceUntil = date(280)
        indexLag.reconcile(.init(evidence: [], complete: true), including: [graceDelivery], now: date(205))
        check(indexLag.isPro && indexLag.nextDeadline == date(235),
              "verified listener grace bridges an inventory read that has not indexed the delivery")
        indexLag.reconcile(.init(evidence: [], complete: true), including: [graceDelivery], now: date(236))
        check(!indexLag.isPro, "repeated grace delivery cannot extend its bridge")
        var shortGrace = Policy()
        graceDelivery.graceUntil = date(210)
        shortGrace.reconcile(.init(evidence: [], complete: true), including: [graceDelivery], now: date(205))
        check(shortGrace.isPro && shortGrace.nextDeadline == date(210),
              "a listener grace bridge cannot outlive the verified grace deadline")

        let indexedOlder = transaction(501, signed: 180, expires: 400)
        let newerExpired = transaction(501, signed: 250, expires: 295)
        let lagged = Policy.Snapshot(evidence: [indexedOlder], complete: true)
        var versionLag = Policy()
        versionLag.reconcile(lagged, now: date(300))
        let acceptedExpiry = versionLag.observeVerifiedPaidExpiry(newerExpired, now: date(300))
        check(acceptedExpiry && !versionLag.isPro, "newer signed expiry supersedes indexed paid access")
        versionLag.applyVerifiedGrace(for: newerExpired, until: date(310), now: date(300), delivery: .listener)
        check(versionLag.isPro && versionLag.nextDeadline == date(310),
              "older indexed version must not suppress the latest signed grace")
        versionLag.reconcile(lagged, now: date(305))
        check(versionLag.isPro && versionLag.nextDeadline == date(310),
              "another stale snapshot preserves only the existing grace bridge")
        versionLag.reconcile(lagged, now: date(310))
        check(!versionLag.isPro, "older indexed paid evidence cannot revive access after signed grace expires")

        var retry = Policy.ReadRetry()
        check(retry.takeDelay() == 2 && retry.takeDelay() == 5 && retry.takeDelay() == 10 && retry.takeDelay() == nil,
              "unknown reads retry without indefinite polling")
        retry.reset()
        check(retry.takeDelay() == 2, "a foreground or established read starts a new bounded retry window")

        var delivery = StoreKitDelivery()
        check(!delivery.begin(transaction(productID: "unrelated")), "verified unrelated product is never accepted for delivery or finish")
        check(delivery.begin(annual) && !delivery.begin(annual), "purchase and listener cannot deliver same event concurrently")
        delivery.finished(annual)
        var reSigned = annual
        reSigned.signedAt = date(120)
        check(!delivery.begin(reSigned), "same commercial evidence is idempotent even when re-signed")
        check(delivery.begin(renewed), "same-ID renewal with changed expiry is not a duplicate")
        check(delivery.begin(transaction(2, productID: "premium_yearly", signed: 185, revoked: true)),
              "same-ID revocation is not a duplicate, even while renewal is in flight")
        delivery.leaveUnfinished(renewed)
        check(delivery.begin(renewed), "an unresolved delivery is not permanently deduplicated and can be retried")

        let olderPaid = transaction(80, signed: 100, expires: 1_000)
        let newerExpiry = transaction(80, signed: 200, expires: 290)
        let otherPaid = transaction(81, productID: "premium_yearly", signed: 100, expires: 1_000)
        let terminal = transaction(81, productID: "premium_yearly", signed: 300, revoked: true)
        let laggingInventory = Policy.Snapshot(evidence: [olderPaid, otherPaid], complete: true)
        var terminalPolicy = Policy()
        terminalPolicy.reconcile(laggingInventory, now: date(250))
        let graceReads = StoreKitGraceDeliveryReads()
        let (started, notification) = AsyncStream<Void>.makeStream()
        var allowGraceToReturn: CheckedContinuation<Void, Never>?
        let listener = Task { @MainActor in
            let graceTask = graceReads.submit(newerExpiry, observe: {
                terminalPolicy.observeVerifiedPaidExpiry(newerExpiry, now: date(300))
            }, resolve: {
                await withCheckedContinuation { continuation in
                    allowGraceToReturn = continuation
                    notification.yield(())
                }
            })
            terminalPolicy.applyVerifiedRevocation(terminal, now: date(300))
            await graceTask?.value
        }
        var graceStarted = started.makeAsyncIterator()
        _ = await graceStarted.next()
        terminalPolicy.reconcile(laggingInventory, now: date(300))
        check(!terminalPolicy.grantsAccess(for: olderPaid),
              "apply signed paid expiry despite an unresolved grace lookup and lagging inventory")
        check(!terminalPolicy.grantsAccess(for: otherPaid),
              "process a later verified revocation while the listener's grace lookup is suspended")
        allowGraceToReturn?.resume()
        await listener.value

        if !failures.isEmpty {
            for failure in failures { FileHandle.standardError.write(Data("FAIL: \(failure)\n".utf8)) }
            FileHandle.standardError.write(Data("\(failures.count)/\(count) checks failed\n".utf8))
            exit(1)
        }
        print("\(count) entitlement regression checks passed")
    }
}
