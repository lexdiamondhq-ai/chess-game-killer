import Foundation
import Observation
import StoreKit

/// Whether the player has Premium, the plans on sale, and the free allowances.
///
/// Gates call `use(_:)` for a counted feature (it takes one use, or says the allowance is spent)
/// and `opens(_:)` for a locked one. When either says no, the screen shows the Premium offer.
///
/// Purchases go through StoreKit 2. In the Simulator, Xcode sells the plans from
/// Support/Premium.storekit, so buying can be tried before App Store Connect has them.
@MainActor
@Observable
final class Premium {
    static let shared = Premium.live()

    /// Remembered, so the app knows straight away at launch; StoreKit confirms it a moment later.
    nonisolated static let activeKey = "premium.active"

    private(set) var isPremium: Bool
    /// The plans as the App Store sells them, once loaded.
    private(set) var products: [PremiumPlan: Product] = [:]
    /// The plan being bought, while the App Store's sheet is up.
    private(set) var purchasing: PremiumPlan?
    private(set) var isRestoring = false
    /// Why the last purchase or restore didn't work, in plain words.
    var problem: String?
    /// The last try at loading the plans never reached the App Store (offline, most likely).
    @ObservationIgnored private var storeUnreachable = false
    /// Goes up with every use, so a screen showing what's left redraws.
    private(set) var uses = 0

    @ObservationIgnored let ledger: AllowanceLedger
    /// Everything open and uncounted: the tests, and screenshots that show a screen in full.
    @ObservationIgnored private(set) var unlimited: Bool
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var updates: Task<Void, Never>?
    @ObservationIgnored private var startupTask: Task<Void, Never>?
    @ObservationIgnored private var started = false
    @ObservationIgnored private var entitlementGen = 0
    /// Just bought: until then an empty answer from the App Store never turns Premium off,
    /// whichever check asks (the app coming forward as the payment sheet closes asks too).
    @ObservationIgnored private var boughtUntil: Date?

    init(defaults: UserDefaults = .standard, isPremium: Bool? = nil, unlimited: Bool = false) {
        self.defaults = defaults
        self.ledger = AllowanceLedger(defaults: defaults)
        self.unlimited = unlimited
        self.isPremium = isPremium ?? defaults.bool(forKey: Self.activeKey)
    }

    deinit {
        updates?.cancel()
        startupTask?.cancel()
    }

    /// The app's own: unlimited under XCTest (so tests and their pictures aren't counted),
    /// and Premium when CI launches with `-premium YES` for screenshots (Debug builds only).
    static func live(_ defaults: UserDefaults = .standard) -> Premium {
        #if DEBUG
        let underTest = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        let forced = defaults.string(forKey: "premium").map { ["yes", "true", "1"].contains($0.lowercased()) }
        return Premium(defaults: defaults, isPremium: forced, unlimited: underTest)
        #else
        return Premium(defaults: defaults, isPremium: nil, unlimited: false)
        #endif
    }

    #if DEBUG
    /// For the tests' pictures only: stands as a free player (false) or a Premium one (true),
    /// so both sides of the app can be drawn; nil goes back to everything open, as tests run.
    /// Nothing is saved, and the app itself never calls it.
    func pose(premium: Bool?) {
        unlimited = premium == nil
        isPremium = premium ?? false
    }
    #endif

    // MARK: Allowances

    /// The allowance that applies to this player now. Nil: unlimited.
    func allowance(_ feature: PremiumFeature) -> PremiumFeature.Allowance? {
        if unlimited { return nil }
        return isPremium ? feature.premium : feature.free
    }

    /// Uses left now. Nil: unlimited. Zero for a locked feature without Premium.
    func remaining(_ feature: PremiumFeature) -> Int? {
        _ = uses
        if feature.isLocked, !opens(feature) { return 0 }
        guard let allowance = allowance(feature) else { return nil }
        return ledger.remaining(feature, allowance: allowance)
    }

    /// Whether a counted feature can be used now, without taking a use.
    func canUse(_ feature: PremiumFeature, key: String? = nil) -> Bool {
        _ = uses
        if feature.isLocked, !opens(feature) { return false }
        guard let allowance = allowance(feature) else { return opens(feature) || !feature.isLocked }
        if let key, ledger.alreadyUsed(feature, key: key, allowance: allowance) { return true }
        return ledger.remaining(feature, allowance: allowance) > 0
    }

    /// Takes one use of a counted feature. False when it's spent: show the offer instead.
    /// The same `key` again in the same period is free.
    @discardableResult
    func use(_ feature: PremiumFeature, key: String? = nil) -> Bool {
        // A locked feature is Premium's alone; one that costs money each time is still counted there.
        if feature.isLocked, !opens(feature) { return false }
        guard let allowance = allowance(feature) else { return true }
        let took = ledger.take(feature, key: key, allowance: allowance)
        if took { uses += 1 }
        return took
    }

    /// Gives back a use whose request failed, so a dropped connection never costs a free try.
    func giveBack(_ feature: PremiumFeature, key: String? = nil) {
        guard let allowance = allowance(feature) else { return }
        ledger.giveBack(feature, key: key, allowance: allowance)
        uses += 1
    }

    /// Where this feature stops for this player: the free limit and its offer, or, for a player
    /// who has Premium, Premium's own daily cap (never a sales pitch).
    func limitLine(_ feature: PremiumFeature) -> String {
        if isPremium, let line = feature.premiumLimitLine { return line }
        return feature.limitLine
    }

    /// Whether a locked feature is open.
    func opens(_ feature: PremiumFeature) -> Bool {
        unlimited || isPremium || !feature.isLocked
    }

    // MARK: The App Store

    /// Loads the plans and the player's subscription, and listens for renewals and refunds.
    func start() {
        guard !started else { return }
        started = true
        updates?.cancel()
        updates = Task { [weak self] in
            for await update in Transaction.updates {
                guard !Task.isCancelled else { break }
                if case .verified(let transaction) = update { await transaction.finish() }
                await self?.refreshEntitlement()
            }
        }
        startupTask?.cancel()
        startupTask = Task { [weak self] in
            await self?.loadProducts()
            await self?.refreshEntitlement()
        }
    }

    func loadProducts() async {
        do {
            let found = try await Product.products(for: PremiumPlan.allCases.map(\.rawValue))
            var byPlan: [PremiumPlan: Product] = [:]
            for product in found {
                if let plan = PremiumPlan(rawValue: product.id) { byPlan[plan] = product }
            }
            products = byPlan
            storeUnreachable = false
        } catch {
            storeUnreachable = true
            NSLog("Premium: couldn't load products: \(error.localizedDescription)")
        }
    }

    /// Asks StoreKit whether a Premium subscription is active now.
    /// `keepingActive`: right after a purchase, an empty answer means StoreKit hasn't caught up
    /// yet, not that the subscription ended, so it doesn't turn Premium off.
    func refreshEntitlement(keepingActive: Bool = false) async {
        entitlementGen += 1
        let gen = entitlementGen
        var active = false
        // The App Store's signed transaction, which the coach and the scanner check for themselves.
        var proof: String?
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result, Self.grants(transaction) else { continue }
            active = true
            proof = result.jwsRepresentation
        }
        guard gen == entitlementGen else { return }
        #if DEBUG
        // A screenshot launch forced Premium on; leave it.
        if defaults.string(forKey: "premium") != nil { return }
        #endif
        let justBought = boughtUntil.map { Date.now < $0 } ?? false
        if (keepingActive || justBought) && isPremium && !active { return }
        setPremium(active, proof: proof)
    }

    /// Whether a transaction is a Premium plan that's live now: not refunded, not expired.
    static func grants(_ transaction: Transaction) -> Bool {
        guard PremiumPlan(rawValue: transaction.productID) != nil, transaction.revocationDate == nil else { return false }
        if let expires = transaction.expirationDate, expires < .now { return false }
        return true
    }

    func buy(_ plan: PremiumPlan) async {
        // One purchase at a time, and the button shows it is working from the first tap,
        // while the prices are still loading too.
        guard purchasing == nil else { return }
        problem = nil
        purchasing = plan
        defer { purchasing = nil }
        if products.isEmpty { await loadProducts() }
        guard let product = products[plan] else {
            problem = storeUnreachable ? "Can't reach the App Store. Check your connection and try again."
                                       : "The App Store isn't selling Premium yet. Try again later."
            return
        }
        do {
            switch try await product.purchase() {
            case .success(let verification):
                guard case .verified(let transaction) = verification else {
                    problem = "The App Store couldn't confirm that purchase."
                    return
                }
                await transaction.finish()
                // The App Store just said yes: open Premium now rather than waiting for
                // currentEntitlements, which can lag behind a fresh purchase (most of all in Sandbox).
                if Self.grants(transaction) {
                    entitlementGen += 1
                    boughtUntil = Date.now.addingTimeInterval(60)
                    setPremium(true, proof: verification.jwsRepresentation)
                }
                await refreshEntitlement(keepingActive: true)
            case .pending:
                problem = "Your purchase is waiting for approval. Premium opens once it's approved."
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            problem = "The purchase didn't go through. Check your connection and try again."
        }
    }

    func restore() async {
        guard !isRestoring else { return }
        problem = nil
        isRestoring = true
        defer { isRestoring = false }
        do {
            try await AppStore.sync()
        } catch {
            problem = "Couldn't reach the App Store to restore. Try again in a moment."
            return
        }
        await refreshEntitlement()
        if !isPremium { problem = "No Premium subscription was found for this Apple ID." }
    }

    /// The price for a plan as the App Store shows it, or the planned price before it loads.
    func price(_ plan: PremiumPlan) -> String {
        products[plan]?.displayPrice ?? plan.fallbackPrice
    }

    /// The line under the yearly plan: what it comes to a month and what it saves, in the
    /// App Store's own prices once they have loaded.
    var yearlyNote: String {
        guard let yearly = products[.yearly], let monthly = products[.monthly] else {
            return PremiumPlan.fallbackYearlyNote
        }
        return PremiumPlan.yearlyNote(yearly: yearly.price, monthly: monthly.price, style: yearly.priceFormatStyle)
    }

    /// Whether the plan starts with a free trial this player can still take.
    func hasTrial(_ plan: PremiumPlan) async -> Bool {
        guard let subscription = products[plan]?.subscription, subscription.introductoryOffer != nil else {
            return false
        }
        return await subscription.isEligibleForIntroOffer
    }

    /// How long that trial lasts, from the App Store's product; the planned week before it loads.
    func trialLength(_ plan: PremiumPlan) -> TrialLength {
        guard let period = products[plan]?.subscription?.introductoryOffer?.period else { return .oneWeek }
        let unit: TrialLength.Unit
        switch period.unit {
        case .day: unit = .day
        case .week: unit = .week
        case .month: unit = .month
        case .year: unit = .year
        @unknown default: unit = .day
        }
        return TrialLength(value: period.value, unit: unit)
    }

    /// `proof`: the App Store's signed transaction behind it, kept for the servers (PremiumProof).
    private func setPremium(_ active: Bool, proof: String? = nil) {
        isPremium = active
        defaults.set(active, forKey: Self.activeKey)
        if !active {
            PremiumProof.set(nil, defaults: defaults)
        } else if let proof {
            PremiumProof.set(proof, defaults: defaults)
        }
    }
}
