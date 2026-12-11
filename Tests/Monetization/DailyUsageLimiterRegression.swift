import Foundation

// Compile with the production DailyUsageLimiter.swift; never model quota separately.
@main
struct DailyUsageLimiterRegression {
    @MainActor
    static func main() {
        let suite = "RepBuzz.DailyUsageLimiterRegression." + UUID().uuidString
        let storage = UserDefaults(suiteName: suite)!
        defer { storage.removePersistentDomain(forName: suite) }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let day = Date(timeIntervalSince1970: 1_700_000_000)
        let next = calendar.date(byAdding: .day, value: 1, to: day)!
        let limiter = DailyUsageLimiter(dailyLimit: 16, storage: storage, calendar: calendar)

        for expected in 1...16 {
            precondition(limiter.canConsume(now: day, isPro: false))
            limiter.consume(now: day, isPro: false)
            precondition(limiter.status.consumedToday == expected)
        }
        precondition(!limiter.canConsume(now: day, isPro: false))
        limiter.consume(now: day, isPro: false)
        precondition(limiter.status.consumedToday == 16)

        precondition(limiter.canConsume(now: day, isPro: true))
        limiter.consume(now: day, isPro: true)
        precondition(limiter.status.consumedToday == 16)
        precondition(!limiter.canConsume(now: day, isPro: false))

        precondition(limiter.canConsume(now: next, isPro: false))
        precondition(limiter.status.consumedToday == 0)
        limiter.consume(now: next, isPro: false)
        precondition(limiter.status.consumedToday == 1)

        // Preserve the actual policy in this maintenance slice, including clock rollback.
        precondition(limiter.canConsume(now: day, isPro: false))
        precondition(limiter.status.consumedToday == 0)
        print("Production DailyUsageLimiter: 16 starts, Pro bypass, and both calendar-day transitions passed.")
    }
}
