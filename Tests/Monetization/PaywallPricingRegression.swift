import Foundation

@main
enum PaywallPricingRegression {
    typealias Policy = PaywallPricingPolicy

    static func main() {
        var failures = 0
        var checks = 0
        func check(_ condition: Bool, _ label: String) {
            checks += 1
            if !condition {
                failures += 1
                FileHandle.standardError.write(Data("FAIL: \(label)\n".utf8))
            }
        }

        let annual = Policy.EligibilityRequest(generation: UUID(), productID: "annual")
        let monthly = Policy.EligibilityRequest(generation: UUID(), productID: "monthly")
        let refreshedAnnual = Policy.EligibilityRequest(generation: UUID(), productID: "annual")
        check(PaywallPlanDefaults.defaultProductID(availableIDs: [monthly.productID, annual.productID], annualProductID: annual.productID)
              == annual.productID, "annual remains the default even when listed second")
        check(PaywallPlanDefaults.defaultProductID(availableIDs: [monthly.productID], annualProductID: annual.productID)
              == monthly.productID, "the only available product is the fallback")
        check(PaywallPlanDefaults.defaultProductID(availableIDs: [], annualProductID: annual.productID)
              == nil, "empty catalog has no default")
        check(PaywallPlanDefaults.defaultProductID(availableIDs: [annual.productID, monthly.productID],
                                                   annualProductID: annual.productID, preferredID: monthly.productID)
              == monthly.productID, "retry does not change an explicitly selected monthly plan")
        let annualOffer = Policy.Offer(isFree: true, period: .init(value: 2, unit: .week), periodCount: 1)
        let monthlyOffer = Policy.Offer(isFree: true, period: .init(value: 3, unit: .day), periodCount: 2)
        let paidOffer = Policy.Offer(isFree: false, period: .init(value: 2, unit: .week), periodCount: 1)
        let invalidOffer = Policy.Offer(isFree: true, period: .init(value: 1, unit: .week), periodCount: 0)
        check(Policy.checkout(offer: annualOffer, request: annual, response: annual, eligible: true)
              == .trial(.init(value: 2, unit: .week)), "eligible annual displays its trial")
        check(Policy.checkout(offer: monthlyOffer, request: monthly, response: monthly, eligible: true)
              == .trial(.init(value: 6, unit: .day)), "eligible monthly displays its complete trial period")
        check(Policy.checkout(offer: annualOffer, request: annual, response: annual, eligible: false)
              == .paid, "ineligible stays paid")
        check(Policy.checkout(offer: annualOffer, request: annual, response: nil, eligible: nil)
              == .paid, "unknown stays paid")
        check(Policy.checkout(offer: nil, request: annual, response: annual, eligible: true)
              == .paid, "no offer stays paid")
        check(Policy.checkout(offer: paidOffer, request: annual, response: annual, eligible: true)
              == .paid, "paid introductory offer does not promise a free trial")
        check(Policy.checkout(offer: invalidOffer, request: annual, response: annual, eligible: true)
              == .paid, "invalid trial length stays paid")
        check(Policy.checkout(offer: monthlyOffer, request: monthly, response: annual, eligible: true)
              == .paid, "changing plans invalidates the previous result")
        check(Policy.checkout(offer: annualOffer, request: refreshedAnnual, response: annual, eligible: true)
              == .paid, "reloading or returning to the same plan invalidates the previous result")
        check(Policy.checkout(offer: annualOffer, request: nil, response: annual, eligible: true)
              == .paid, "an unavailable catalog never uses the last result")

        func savings(_ annual: Decimal, _ monthly: Decimal, currency: String = "EUR", months: Int = 1, years: Int = 1) -> Int? {
            Policy.annualSavingsPercent(
                annual: .init(amount: annual, currency: currency, period: .init(value: years, unit: .year)),
                monthly: .init(amount: monthly, currency: "EUR", period: .init(value: months, unit: .month))
            )
        }
        check(savings(9, 1) == 25, "annual savings compare against twelve monthly charges")
        check(savings(10, 1) == 16, "fractional savings are not overstated")
        check(savings(12, 1) == nil, "equal prices do not show a badge")
        check(savings(13, 1) == nil, "more expensive annual plan does not show a badge")
        check(savings(9, 1, currency: "USD") == nil, "different currencies are not compared")
        check(savings(9, 1, months: 3) == nil, "quarterly prices are not monthly prices")
        check(savings(9, 1, years: 2) == nil, "two-year prices are not annual prices")
        check(savings(0, 1) == nil && savings(9, 0) == nil, "invalid prices are not compared")

        if failures > 0 { exit(1) }
        print("Paywall pricing: \(checks) checks passed")
    }
}
