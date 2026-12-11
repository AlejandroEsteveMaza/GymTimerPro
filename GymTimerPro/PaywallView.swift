import StoreKit
import SwiftUI

struct PaywallView: View {
    let dailyLimit: Int
    let consumedToday: Int
    let accentColor: Color
    let entryPoint: PaywallEntryPoint
    let infoLevel: PaywallInfoLevel

    @EnvironmentObject private var purchaseManager: PurchaseManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.purchase) private var purchaseAction

    @State private var selectedProductID: String?
    @State private var eligibilityGeneration = UUID()
    @State private var eligibilityResult: EligibilityResult?
    @State private var isRestoring = false
    @State private var restoreMessage: String?

    private struct EligibilityContext: Equatable {
        let request: PaywallPricingPolicy.EligibilityRequest
        let catalog: [Data]
    }

    private struct EligibilityResult {
        let context: EligibilityContext
        let isEligible: Bool
    }

    private var shouldDismissWhenUserIsPro: Bool {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments.map { $0.lowercased() }
        let isUITesting = args.contains("-ui_testing") || args.contains("ui-testing")
        if isUITesting, ProcessInfo.processInfo.environment["UITEST_KEEP_PAYWALL_VISIBLE_FOR_PRO"] == "1" {
            return false
        }
        #endif
        return true
    }

    init(
        dailyLimit: Int,
        consumedToday: Int,
        accentColor: Color,
        entryPoint: PaywallEntryPoint = .proModule,
        infoLevel: PaywallInfoLevel = .standard
    ) {
        self.dailyLimit = dailyLimit
        self.consumedToday = consumedToday
        self.accentColor = accentColor
        self.entryPoint = entryPoint
        self.infoLevel = infoLevel
    }

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    headerSection
                    benefitsSection
                    plansSection
                    ctaSection
                    linksSection
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .accessibilityLabel(Text("common.cancel"))
                    .accessibilityIdentifier("paywallCloseButton")
                }
            }
        }
        .task {
            await purchaseManager.loadProducts()
        }
        .task {
            await purchaseManager.reconcileEntitlements()
            dismissIfAlreadySubscribed()
        }
        .task(id: eligibilityContext) { [context = eligibilityContext] in
            await checkEligibility(for: context)
        }
        .onChange(of: purchaseManager.isPro) {
            dismissIfAlreadySubscribed()
        }
        .alert(
            "paywall.info.title",
            isPresented: Binding(
                get: { restoreMessage != nil },
                set: { if !$0 { restoreMessage = nil } }
            )
        ) {
            Button("common.ok") { restoreMessage = nil }
        } message: {
            Text(restoreMessage ?? "")
        }
    }

    private var copy: PaywallSubscriptionCopy {
        PaywallSubscriptionCopy(infoLevel: infoLevel)
    }

    private var orderedProducts: [Product] {
        purchaseManager.proProducts.sorted {
            planPriority(for: $0) < planPriority(for: $1)
        }
    }

    private var annualProduct: Product? {
        orderedProducts.first(where: { planKind(for: $0) == .yearly })
    }

    private var monthlyProduct: Product? {
        orderedProducts.first(where: { planKind(for: $0) == .monthly })
    }

    private var selectedProduct: Product? {
        if let selectedProductID, let selected = purchaseManager.proProductsByID[selectedProductID] {
            return selected
        }
        return PaywallPlanDefaults.defaultProductID(
            availableIDs: orderedProducts.map(\.id),
            annualProductID: PurchaseManager.annualProductID
        ).flatMap { purchaseManager.proProductsByID[$0] }
    }

    private var canUseCatalog: Bool {
        switch purchaseManager.catalogState {
        case .available, .partial: true
        case .idle, .loading, .unavailable, .connectionError: false
        }
    }

    private var isPurchasing: Bool {
        if case .purchasing = purchaseManager.checkoutState { return true }
        return false
    }

    private var blocksCheckout: Bool {
        switch purchaseManager.checkoutState {
        case .purchasing, .pending: true
        case .idle, .cancelled, .confirmed, .failed: false
        }
    }

    private var eligibilityContext: EligibilityContext? {
        guard canUseCatalog, !blocksCheckout, !isRestoring, !purchaseManager.isPro,
              let product = selectedProduct,
              product.subscription?.introductoryOffer?.paymentMode == .freeTrial
        else { return nil }
        return EligibilityContext(
            request: .init(generation: eligibilityGeneration, productID: product.id),
            catalog: orderedProducts.map(\.jsonRepresentation)
        )
    }

    private var trialPeriodText: String? {
        let context = eligibilityContext
        let result = eligibilityResult.flatMap { $0.context == context ? $0 : nil }
        guard case let .trial(period) = PaywallPricingPolicy.checkout(
            offer: selectedProduct.flatMap(pricingOffer),
            request: context?.request,
            response: result?.context.request,
            eligible: result?.isEligible
        ) else { return nil }
        return formattedPeriod(period)
    }

    private var hasReachedDailyLimit: Bool {
        consumedToday >= dailyLimit
    }

    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("paywall.badge.pro")
                .font(.caption.weight(.semibold))
                .foregroundStyle(accentColor)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(accentColor.opacity(0.15), in: Capsule())

            Text(copy.title)
                .font(.title2.bold())
                .foregroundStyle(.primary)

            Text(copy.subtitle)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            if hasReachedDailyLimit {
                Text(L10n.format("paywall.subtitle_limit_format", consumedToday, dailyLimit))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            Color(uiColor: .secondarySystemBackground),
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
    }

    private var benefitsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(copy.benefitsTitle)
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(accentColor)
                Text(copy.benefit)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
            }
        }
        .padding(16)
        .background(
            Color(uiColor: .secondarySystemBackground),
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
    }

    private var plansSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(copy.plansTitle)
            if let trialPeriodText {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .foregroundStyle(accentColor)
                    Text(L10n.format("paywall.trial_incentive_format", trialPeriodText))
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(accentColor.opacity(0.12), in: Capsule())
            }
            catalogStatus
            if canUseCatalog {
                ForEach(orderedProducts, id: \.id) { product in
                    planCard(product)
                }
            }
        }
        .padding(16)
        .background(
            Color(uiColor: .secondarySystemBackground),
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
    }

    @ViewBuilder
    private var catalogStatus: some View {
        switch purchaseManager.catalogState {
        case .idle, .loading:
            HStack {
                ProgressView()
                Text("paywall.price.loading")
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .padding(12)
        case .available:
            EmptyView()
        case .partial:
            catalogRecovery("paywall.catalog.partial")
        case .unavailable:
            catalogRecovery("paywall.catalog.unavailable")
        case .connectionError:
            catalogRecovery("paywall.catalog.connection_error")
        }
    }

    private func catalogRecovery(_ message: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Button("paywall.catalog.retry") {
                invalidateEligibility()
                Task { await purchaseManager.loadProducts(force: true) }
            }
            .tint(accentColor)
            .disabled(isPurchasing || isRestoring)
            .accessibilityIdentifier("paywallRetryButton")
        }
    }

    private func planCard(_ product: Product) -> some View {
        let isSelected = selectedProduct?.id == product.id
        let planLabel = switch planKind(for: product) {
        case .yearly: copy.annualLabel
        case .monthly: copy.monthlyLabel
        case .other: product.displayName
        }
        let badge = product.id == annualProduct?.id ? annualSavingsBadge : nil

        return Button {
            guard !isSelected else { return }
            selectedProductID = product.id
            invalidateEligibility()
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(isSelected ? accentColor : .secondary)

                    VStack(alignment: .leading, spacing: 4) {
                        Text(planLabel)
                            .font(.headline)
                            .foregroundStyle(.primary)

                        if let badge {
                            Text(badge)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(accentColor)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(accentColor.opacity(0.14), in: Capsule())
                        }
                    }

                    Spacer(minLength: 0)

                    Text(priceLine(for: product))
                        .font(.headline)
                        .foregroundStyle(.primary)
                }

            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(uiColor: .tertiarySystemBackground))
            )
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(isSelected ? accentColor : Color.clear, lineWidth: 1.5)
            }
        }
        .buttonStyle(.plain)
        .disabled(isPurchasing || isRestoring)
    }

    private var ctaSection: some View {
        VStack(spacing: 10) {
            Button {
                Task { await buy() }
            } label: {
                Text(LocalizedStringKey(trialPeriodText == nil ? "paywall.cta.paid" : "paywall.cta.trial"))
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.roundedRectangle(radius: 14))
            .tint(accentColor)
            .disabled(!canUseCatalog || blocksCheckout || isRestoring || purchaseManager.isPro || selectedBillingPeriod == nil)
            .accessibilityIdentifier("paywallPurchaseButton")

            if canUseCatalog, let product = selectedProduct, let billingPeriod = selectedBillingPeriod {
                if let trialPeriodText {
                    billingTerms(
                        L10n.format("paywall.terms.trial", trialPeriodText, product.displayPrice, billingPeriod),
                        identifier: "paywallTrialTerms"
                    )
                } else {
                    billingTerms(
                        L10n.format("paywall.terms.paid", product.displayPrice, billingPeriod),
                        identifier: "paywallPaidTerms"
                    )
                }
            }

            checkoutStatus

            if let secondary = copy.ctaSecondary {
                Button(secondary) { dismiss() }
                    .buttonStyle(.plain)
            }
        }
    }

    private func billingTerms(_ text: String, identifier: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier(identifier)
    }

    @ViewBuilder
    private var checkoutStatus: some View {
        switch purchaseManager.checkoutState {
        case .idle:
            EmptyView()
        case .purchasing:
            HStack {
                ProgressView()
                Text("paywall.checkout.purchasing")
            }
            .font(.footnote)
        case .pending:
            checkoutMessage("paywall.checkout.pending")
                .accessibilityIdentifier("paywallPurchasePending")
            Button("paywall.catalog.retry") {
                Task { await purchaseManager.recoverPendingCheckout() }
            }
            .accessibilityIdentifier("paywallRecoverCheckoutButton")
        case .cancelled:
            checkoutMessage("paywall.error.user_cancelled")
        case .confirmed where purchaseManager.isPro:
            checkoutMessage("paywall.checkout.confirmed")
        case .confirmed:
            EmptyView()
        case .failed:
            checkoutMessage("paywall.checkout.failed")
        }
    }

    private func checkoutMessage(_ message: LocalizedStringKey) -> some View {
        Text(message)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
    }

    private var linksSection: some View {
        VStack(spacing: 10) {
            Button(L10n.tr("paywall.button.restore")) {
                Task { await restore() }
            }
            .buttonStyle(.plain)
            .disabled(isPurchasing || isRestoring)

            if let manageURL = PaywallSubscriptionLinks.manage {
                Button(L10n.tr("paywall.button.manage")) {
                    openURL(manageURL)
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 16) {
                if let termsURL {
                    Button(L10n.tr("paywall.button.terms")) {
                        openURL(termsURL)
                    }
                    .buttonStyle(.plain)
                }

                if let privacyURL {
                    Button(L10n.tr("paywall.button.privacy")) {
                        openURL(privacyURL)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity)
    }

    private var termsURL: URL? {
        let fallback = "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/"
        let value = Bundle.main.object(forInfoDictionaryKey: "PAYWALL_TERMS_URL") as? String
        return URL(string: value ?? fallback)
    }

    private var privacyURL: URL? {
        let fallback = "https://www.apple.com/legal/privacy/"
        let value = Bundle.main.object(forInfoDictionaryKey: "PAYWALL_PRIVACY_URL") as? String
        return URL(string: value ?? fallback)
    }

    private var selectedBillingPeriod: String? {
        guard let period = selectedProduct?.subscription?.subscriptionPeriod,
              let billingPeriod = pricingPeriod(period) else { return nil }
        return formattedPeriod(billingPeriod)
    }

    private var annualSavingsBadge: String? {
        guard let annual = annualProduct.flatMap(pricingPrice),
              let monthly = monthlyProduct.flatMap(pricingPrice),
              let percent = PaywallPricingPolicy.annualSavingsPercent(annual: annual, monthly: monthly)
        else { return nil }
        let fraction = Double(percent) / 100
        let formatted = fraction.formatted(.percent.precision(.fractionLength(0)).locale(copyLocale))
        return L10n.format("paywall.savings.format", formatted)
    }

    private func pricingPrice(_ product: Product) -> PaywallPricingPolicy.Price? {
        guard let subscriptionPeriod = product.subscription?.subscriptionPeriod,
              let period = pricingPeriod(subscriptionPeriod) else { return nil }
        return .init(amount: product.price, currency: product.priceFormatStyle.currencyCode, period: period)
    }

    private func pricingOffer(_ product: Product) -> PaywallPricingPolicy.Offer? {
        guard let offer = product.subscription?.introductoryOffer,
              let period = pricingPeriod(offer.period) else { return nil }
        return .init(isFree: offer.paymentMode == .freeTrial, period: period, periodCount: offer.periodCount)
    }

    private func pricingPeriod(_ period: Product.SubscriptionPeriod) -> PaywallPricingPolicy.Period? {
        let unit: PaywallPricingPolicy.Period.Unit
        switch period.unit {
        case .day: unit = .day
        case .week: unit = .week
        case .month: unit = .month
        case .year: unit = .year
        @unknown default: return nil
        }
        return .init(value: period.value, unit: unit)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func dismissIfAlreadySubscribed() {
        guard purchaseManager.isPro, !isRestoring, shouldDismissWhenUserIsPro else { return }
        switch purchaseManager.checkoutState {
        case .purchasing, .pending, .confirmed:
            return
        case .idle, .cancelled, .failed:
            break
        }
        dismiss()
    }

    private func invalidateEligibility() {
        eligibilityGeneration = UUID()
        eligibilityResult = nil
    }

    private func checkEligibility(for context: EligibilityContext?) async {
        guard !Task.isCancelled, context == eligibilityContext else { return }
        eligibilityResult = nil
        guard let context,
              let subscription = purchaseManager.proProductsByID[context.request.productID]?.subscription
        else { return }
        let isEligible = await subscription.isEligibleForIntroOffer
        guard !Task.isCancelled, context == eligibilityContext else { return }
        eligibilityResult = EligibilityResult(context: context, isEligible: isEligible)
    }

    private func buy() async {
        guard canUseCatalog, !blocksCheckout, !isRestoring, !purchaseManager.isPro,
              let product = selectedProduct, selectedBillingPeriod != nil else { return }
        invalidateEligibility()
        await purchaseManager.purchase(productID: product.id) { product in
            try await purchaseAction(product)
        }
    }

    private func restore() async {
        guard !isPurchasing, !isRestoring else { return }
        isRestoring = true
        invalidateEligibility()
        let didSync = await purchaseManager.restorePurchases()
        isRestoring = false
        if didSync && purchaseManager.isPro && shouldDismissWhenUserIsPro {
            dismiss()
        } else {
            restoreMessage = PaywallSubscriptionCopy.restoreMessage(didSync: didSync, isPro: purchaseManager.isPro)
        }
    }

    private func planPriority(for product: Product) -> Int {
        switch planKind(for: product) {
        case .yearly:
            return 0
        case .monthly:
            return 1
        case .other:
            return 2
        }
    }

    private func priceLine(for product: Product) -> String {
        "\(product.displayPrice)/\(periodShortText(for: product))"
    }

    private enum PlanKind {
        case yearly
        case monthly
        case other
    }

    private func planKind(for product: Product) -> PlanKind {
        guard let period = product.subscription?.subscriptionPeriod else {
            return .other
        }
        switch period.unit {
        case .month where period.value == 1:
            return .monthly
        case .year where period.value == 1:
            return .yearly
        default:
            return .other
        }
    }

    private func periodShortText(for product: Product) -> String {
        guard let period = product.subscription?.subscriptionPeriod else {
            return L10n.tr("paywall.period.generic")
        }
        guard let duration = pricingPeriod(period) else { return L10n.tr("paywall.period.generic") }
        return formattedPeriod(duration) ?? L10n.tr("paywall.period.generic")
    }

    private var copyLocale: Locale {
        Bundle.main.preferredLocalizations.first.map { Locale(identifier: $0) } ?? .current
    }

    private func formattedPeriod(_ period: PaywallPricingPolicy.Period) -> String? {
        let formatter = DateComponentsFormatter()
        formatter.unitsStyle = .full
        formatter.maximumUnitCount = 1
        formatter.zeroFormattingBehavior = .dropAll
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = copyLocale
        formatter.calendar = calendar

        var components = DateComponents()
        switch period.unit {
        case .day:
            components.day = period.value
            formatter.allowedUnits = [.day]
        case .week:
            components.weekOfYear = period.value
            formatter.allowedUnits = [.weekOfYear]
        case .month:
            components.month = period.value
            formatter.allowedUnits = [.month]
        case .year:
            components.year = period.value
            formatter.allowedUnits = [.year]
        }
        return formatter.string(from: components)
    }
}
