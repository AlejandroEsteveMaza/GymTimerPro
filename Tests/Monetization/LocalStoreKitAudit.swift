// Opt-in simulator diagnostics. Copy this file and the local fixture into the
// UI-test target of a disposable checkout, never into the shipping app target.
import StoreKit
import StoreKitTest
import XCTest

final class LocalStoreKitAudit: XCTestCase {
    @MainActor private func localStore(verifyWithPurchase: Bool = true) async throws -> SKTestSession {
        continueAfterFailure = false
        let session = try SKTestSession(configurationFileNamed: "GymTimerPro")
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        // Establish the test app's StoreKit context before using the runner's
        // off-device test API on a freshly created simulator.
        let warmup = XCUIApplication()
        warmup.launch()
        XCTAssertTrue(warmup.descendants(matching: .any)["homeScreen"].waitForExistence(timeout: 20))
        warmup.terminate()
        if verifyWithPurchase {
            let transaction = try await session.buyProduct(identifier: "premium_monthly")
            guard transaction.environment == .xcode else {
                throw XCTSkip("No verified Xcode StoreKit test environment; checkout disabled.")
            }
            session.clearTransactions()
        }
        return session
    }

    @MainActor private func openPaywall(entitled: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "ui-testing",
                               "-purchase.cachedIsPro", "1"]
        app.launchEnvironment["UITEST_RESET_WORKOUT_STATE"] = "1"
        app.launchEnvironment["UITEST_TOTAL_SETS"] = "4"
        app.launchEnvironment["UITEST_CURRENT_SET"] = "1"
        app.launchEnvironment["UITEST_USAGE_CONSUMED"] = "16"
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["homeScreen"].waitForExistence(timeout: 20))
        if entitled {
            XCTAssertTrue(app.staticTexts["Pro"].waitForExistence(timeout: 15))
        } else {
            XCTAssertTrue(app.staticTexts["Free"].waitForExistence(timeout: 15),
                          "Legacy launch defaults must not grant Pro.")
            app.descendants(matching: .any)["startRestButton"].tap()
        }
        return app
    }

    @MainActor private func element(_ id: String, _ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    @MainActor private func capture(_ name: String, element target: XCUIElement, app: XCUIApplication) {
        XCTAssertTrue(target.waitForExistence(timeout: 15))
        if !target.isHittable { app.swipeUp() }
        XCTAssertTrue(target.isHittable, "Diagnostic state must be in the viewport")
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @MainActor private func localCheckoutButton(_ app: XCUIApplication) throws -> XCUIElement {
        let target = element("paywallPurchaseButton", app)
        XCTAssertTrue(target.waitForExistence(timeout: 15))
        // These distinct prices are placed only in the disposable Xcode fixture.
        // Refuse to tap if the app displays a different catalog.
        let prices = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "$11.37"))
        guard prices.firstMatch.waitForExistence(timeout: 10) else {
            throw XCTSkip("App catalog did not expose the Xcode-only annual price; checkout not tapped.")
        }
        if !target.isHittable { app.swipeUp() }
        XCTAssertTrue(target.isHittable)
        return target
    }

    @MainActor private func openMonthlyPlan(_ app: XCUIApplication) {
        let monthly = app.staticTexts["Monthly"].firstMatch
        let monthlyPlan = monthly.exists ? monthly : app.staticTexts["Monthly plan"].firstMatch
        if !monthlyPlan.isHittable { app.swipeDown() }
        monthlyPlan.tap()
    }

    @MainActor private func acknowledgeCheckout(_ app: XCUIApplication) {
        let close = element("paywallCloseButton", app)
        if close.exists {
            XCTAssertTrue(app.staticTexts["Purchase confirmed."].waitForExistence(timeout: 15))
            close.tap()
        }
        XCTAssertTrue(app.staticTexts["Pro"].waitForExistence(timeout: 15))
    }

    @MainActor func testEligibleAndAnnualCheckout() async throws {
        // A preflight purchase changes this same subscription group's trial history.
        // Require the sentinel catalog before tapping checkout instead.
        let session = try await localStore(verifyWithPurchase: false)
        let app = openPaywall()
        capture("paywall-eligible", element: element("paywallTrialTerms", app), app: app)
        try localCheckoutButton(app).tap()
        let transaction = NSPredicate { _, _ in
            session.allTransactions().contains { $0.productIdentifier == "premium_yearly" }
        }
        await fulfillment(of: [XCTNSPredicateExpectation(predicate: transaction, object: nil)], timeout: 20)
        acknowledgeCheckout(app)
    }

    @MainActor func testAnnualCheckoutWithoutRequiringTrial() async throws {
        let session = try await localStore(verifyWithPurchase: false)
        try await assertCheckout(productID: "premium_yearly", in: session)
    }

    @MainActor func testAnnualCheckoutWithVerifiedLocalPreflight() async throws {
        let session = try await localStore()
        try await assertCheckout(productID: "premium_yearly", in: session)
    }

    @MainActor func testMonthlyCheckoutWithVerifiedLocalPreflight() async throws {
        let session = try await localStore()
        try await assertCheckout(productID: "premium_monthly", in: session)
    }

    @MainActor private func assertCheckout(productID: String, in session: SKTestSession) async throws {
        XCTAssertTrue(session.allTransactions().isEmpty, "A seeded transaction cannot count as checkout.")
        let app = openPaywall()
        if productID == "premium_monthly" { openMonthlyPlan(app) }
        try localCheckoutButton(app).tap()
        let purchase = NSPredicate { _, _ in
            session.allTransactions().contains { $0.productIdentifier == productID }
        }
        await fulfillment(of: [XCTNSPredicateExpectation(predicate: purchase, object: nil)], timeout: 20)
        acknowledgeCheckout(app)
    }

    @MainActor func testIneligibleAndMonthlyCheckout() async throws {
        let session = try await localStore()
        _ = try await session.buyProduct(identifier: "premium_yearly")
        try session.expireSubscription(productIdentifier: "premium_yearly")
        let app = openPaywall()
        capture("paywall-no-trial", element: element("paywallPaidTerms", app), app: app)
        openMonthlyPlan(app)
        try localCheckoutButton(app).tap()
        let transaction = NSPredicate { _, _ in
            session.allTransactions().contains { $0.productIdentifier == "premium_monthly" }
        }
        await fulfillment(of: [XCTNSPredicateExpectation(predicate: transaction, object: nil)], timeout: 20)
        acknowledgeCheckout(app)
    }

    @MainActor func testCatalogFailureAndRetry() async throws {
        let session = try await localStore(verifyWithPurchase: false)
        try await session.setSimulatedError(.generic(.networkError(URLError(.notConnectedToInternet))),
                                           forAPI: .loadProducts)
        let app = openPaywall()
        let retry = element("paywallRetryButton", app)
        capture("paywall-load-failed", element: retry, app: app)
        try await session.setSimulatedError(nil, forAPI: .loadProducts)
        retry.tap()
        let checkout = element("paywallPurchaseButton", app)
        let enabled = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in checkout.exists && checkout.isEnabled }, object: nil
        )
        await fulfillment(of: [enabled], timeout: 15)
    }

    @MainActor func testCancellationLeavesCheckoutAvailable() async throws {
        let session = try await localStore()
        try await session.setSimulatedError(.generic(.userCancelled), forAPI: .purchase)
        let app = openPaywall()
        try localCheckoutButton(app).tap()
        XCTAssertTrue(app.staticTexts["Purchase cancelled."].waitForExistence(timeout: 15))
        XCTAssertFalse(app.staticTexts["Pro"].exists)
        XCTAssertTrue(element("paywallPurchaseButton", app).isEnabled)
        XCTAssertTrue(session.allTransactions().isEmpty)
    }

    @MainActor func testRestoreWithoutPurchasesDoesNotGrantAccess() async throws {
        _ = try await localStore(verifyWithPurchase: false)
        let app = openPaywall()
        element("paywallCloseButton", app).tap()
        app.tabBars.buttons["Settings"].tap()
        let restore = app.buttons["Restore purchase"]
        if !restore.isHittable { app.swipeUp() }
        XCTAssertTrue(restore.waitForExistence(timeout: 15))
        restore.tap()
        XCTAssertTrue(app.alerts.staticTexts["Purchases checked. No active Pro subscription was confirmed."]
            .waitForExistence(timeout: 15))
        XCTAssertFalse(app.staticTexts["Pro"].exists)
    }

    @MainActor func testPendingThenApproved() async throws {
        let session = try await localStore()
        session.askToBuyEnabled = true
        let app = openPaywall()
        try localCheckoutButton(app).tap()
        capture("paywall-pending", element: element("paywallPurchasePending", app), app: app)
        XCTAssertFalse(app.staticTexts["Pro"].exists)
        let pending = try XCTUnwrap(session.allTransactions().first { $0.productIdentifier == "premium_yearly" })
        try session.approveAskToBuyTransaction(identifier: pending.identifier)
        acknowledgeCheckout(app)
    }

    @MainActor func testDeclinedPaymentDoesNotGrantPro() async throws {
        let session = try await localStore()
        try await session.setSimulatedError(.purchase(.purchaseNotAllowed), forAPI: .purchase)
        let app = openPaywall()
        try localCheckoutButton(app).tap()
        XCTAssertTrue(app.staticTexts["Couldn’t complete the purchase. Try again."].waitForExistence(timeout: 15))
        XCTAssertFalse(app.staticTexts["Pro"].exists)
        XCTAssertTrue(session.allTransactions().isEmpty)
    }

    @MainActor func testPendingRecoveryDoesNotReplayPayment() async throws {
        let session = try await localStore()
        session.askToBuyEnabled = true
        let app = openPaywall()
        try localCheckoutButton(app).tap()
        XCTAssertTrue(element("paywallPurchasePending", app).waitForExistence(timeout: 15))

        session.clearTransactions()
        session.askToBuyEnabled = false
        element("paywallCloseButton", app).tap()
        element("startRestButton", app).tap()

        let retry = element("paywallRecoverCheckoutButton", app)
        XCTAssertTrue(retry.waitForExistence(timeout: 15))
        if !retry.isHittable { app.swipeUp() }
        retry.tap()
        let checkout = element("paywallPurchaseButton", app)
        let enabled = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in checkout.exists && checkout.isEnabled }, object: nil
        )
        await fulfillment(of: [enabled], timeout: 15)
        XCTAssertTrue(session.allTransactions().isEmpty, "Recovery must not retry payment")
        XCTAssertFalse(app.staticTexts["Purchase confirmed."].exists)
    }

    @MainActor func testExternalVerifiedMonthlyRenewalAndRevocation() async throws {
        let session = try await localStore()
        let app = openPaywall()
        let external = try await session.buyProduct(identifier: "premium_monthly")
        XCTAssertEqual(external.environment, .xcode)
        XCTAssertTrue(app.staticTexts["Pro"].waitForExistence(timeout: 15))
        try session.forceRenewalOfSubscription(productIdentifier: "premium_monthly")
        let renewed = NSPredicate { _, _ in
            session.allTransactions().filter { $0.productIdentifier == "premium_monthly" }.count > 1
        }
        await fulfillment(of: [XCTNSPredicateExpectation(predicate: renewed, object: nil)], timeout: 15)
        try session.expireSubscription(productIdentifier: "premium_monthly")
        XCTAssertTrue(app.staticTexts["Free"].waitForExistence(timeout: 20))
        app.terminate()
        _ = openPaywall()
        let restored = try await session.buyProduct(identifier: "premium_yearly")
        XCTAssertEqual(restored.environment, .xcode)
        app.terminate()
        let subscriber = openPaywall(entitled: true)
        try session.refundTransaction(identifier: UInt(restored.id))
        XCTAssertTrue(subscriber.staticTexts["Free"].waitForExistence(timeout: 20))
    }
}
