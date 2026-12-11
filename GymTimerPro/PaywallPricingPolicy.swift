import Foundation

enum PaywallPlanDefaults {
    static func defaultProductID(availableIDs: [String], annualProductID: String, preferredID: String? = nil) -> String? {
        if let preferredID, availableIDs.contains(preferredID) {
            return preferredID
        }
        if availableIDs.contains(annualProductID) {
            return annualProductID
        }
        return availableIDs.first
    }
}

enum PaywallPricingPolicy {
    struct Period: Equatable {
        enum Unit {
            case day, week, month, year
        }

        let value: Int
        let unit: Unit
    }

    struct Price {
        let amount: Decimal
        let currency: String
        let period: Period
    }

    struct Offer {
        let isFree: Bool
        let period: Period
        let periodCount: Int
    }

    struct EligibilityRequest: Equatable {
        let generation: UUID
        let productID: String
    }

    enum Checkout: Equatable {
        case paid
        case trial(Period)
    }

    static func checkout(
        offer: Offer?,
        request: EligibilityRequest?,
        response: EligibilityRequest?,
        eligible: Bool?
    ) -> Checkout {
        guard let offer, offer.isFree, let request, request == response, eligible == true,
              offer.period.value > 0, offer.periodCount > 0
        else { return .paid }

        let duration = offer.period.value.multipliedReportingOverflow(by: offer.periodCount)
        guard !duration.overflow else { return .paid }
        return .trial(Period(value: duration.partialValue, unit: offer.period.unit))
    }

    static func annualSavingsPercent(annual: Price, monthly: Price) -> Int? {
        guard annual.period == Period(value: 1, unit: .year),
              monthly.period == Period(value: 1, unit: .month),
              !annual.currency.isEmpty, annual.currency == monthly.currency,
              annual.amount > 0, monthly.amount > 0
        else { return nil }

        let yearlyCost = monthly.amount * 12
        guard annual.amount < yearlyCost else { return nil }
        var savings = (yearlyCost - annual.amount) * 100 / yearlyCost
        var rounded = Decimal()
        NSDecimalRound(&rounded, &savings, 0, .down)
        let percent = NSDecimalNumber(decimal: rounded).intValue
        return percent > 0 ? percent : nil
    }
}
