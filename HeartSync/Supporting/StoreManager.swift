import Foundation
import StoreKit

/// StoreKit 2 manager for the one-time HeartSync Premium unlock.
///
/// Honesty rules enforced here:
/// - Only a `.verified` transaction for the Premium product grants Premium.
///   Unverified transactions never unlock anything and are left unfinished so
///   StoreKit can redeliver them for verification.
/// - No persisted Boolean grants access. The source of truth is
///   `Transaction.currentEntitlements`, re-checked at launch and on foreground,
///   plus the `Transaction.updates` listener started at launch (which also
///   covers Ask to Buy approvals, refunds/revocations and purchases made on
///   another device with the same Apple Account).
/// - Price text always comes from the loaded `Product` (`displayPrice`); no
///   price is hard-coded in the UI.
/// - Pending, cancelled, unavailable and offline outcomes are reported as
///   what they are; nothing reports a purchase that did not verify.
@MainActor
final class StoreManager: ObservableObject {
    static let premiumProductID = "com.amartyakarmakar.heartsync.premium"

    enum ProductLoadState: Equatable {
        case idle
        case loading
        case loaded
        /// Product could not be loaded (offline, or not yet created/approved
        /// in App Store Connect). The message is shown as-is in the paywall.
        case unavailable(String)
    }

    @Published private(set) var product: Product?
    @Published private(set) var productLoadState: ProductLoadState = .idle
    /// Starts locked until StoreKit verifies entitlement.
    @Published private(set) var isPremium = false
    @Published private(set) var isCheckingEntitlements = true
    private var entitlementGeneration = 0
    @Published private(set) var isWorking = false
    @Published private(set) var statusMessage: String?

    private var updatesTask: Task<Void, Never>?

    private enum StorageKeys {
        static let entitlementCache = "heartsync.premium.entitlementCache.v1"
    }

    /// - Parameter autostart: starts the transaction listener and the initial
    ///   product/entitlement load. Previews and UI tests pass `false` so they
    ///   never talk to the App Store; the real app always autostarts at launch.
    init(defaults: UserDefaults = .standard, autostart: Bool = true) {
        // Retire the old unsigned launch cache rather than trusting it.
        defaults.removeObject(forKey: StorageKeys.entitlementCache)
        if autostart {
            start()
        }
    }

    func start() {
        guard updatesTask == nil else { return }
        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                guard let self else { return }
                await self.handle(result)
            }
        }
        Task {
            await refreshEntitlements()
            await loadProduct()
        }
    }

    // MARK: - Product loading

    func loadProduct() async {
        if productLoadState == .loading { return }
        productLoadState = .loading
        do {
            let products = try await Product.products(for: [Self.premiumProductID])
            if let loaded = products.first(where: { $0.id == Self.premiumProductID }) {
                product = loaded
                productLoadState = .loaded
            } else {
                product = nil
                productLoadState = .unavailable(
                    "Premium isn't available from the App Store right now. Check your connection and try again."
                )
            }
        } catch {
            product = nil
            productLoadState = .unavailable(
                "Premium couldn't be loaded from the App Store: \(error.localizedDescription) Check your connection and try again."
            )
        }
    }

    // MARK: - Entitlements

    /// Re-derive entitlement from verified current transactions.
    /// Called at launch, when the app returns to the foreground, after
    /// a restore, and whenever the paywall appears.
    func refreshEntitlements() async {
        entitlementGeneration += 1
        let generation = entitlementGeneration
        isCheckingEntitlements = true
        var facts: [PremiumTransactionFacts] = []
        for await result in Transaction.currentEntitlements {
            switch result {
            case .verified(let transaction):
                facts.append(Self.facts(for: transaction, isVerified: true))
            case .unverified(let transaction, _):
                // Recorded so the pure rule can reject it; never grants.
                facts.append(Self.facts(for: transaction, isVerified: false))
            }
        }
        // Ignore a stale scan if a newer verification/update has completed.
        guard generation == entitlementGeneration else { return }
        setPremium(
            PremiumEntitlement.isEntitled(
                transactions: facts,
                productID: Self.premiumProductID,
                now: .now
            )
        )
    }

    // MARK: - Purchase and restore

    func purchase() async {
        guard !isWorking, !isCheckingEntitlements, !isPremium else { return }
        guard let product else {
            statusMessage = "Premium isn't loaded yet, so there is nothing to buy. Try loading it again."
            return
        }
        isWorking = true
        defer { isWorking = false }
        do {
            switch try await product.purchase() {
            case .success(let verification):
                await handle(verification, fromPurchase: true)
            case .pending:
                statusMessage = "Your purchase is pending approval (for example Ask to Buy). Premium unlocks automatically if it is approved — you don't need to buy again."
            case .userCancelled:
                statusMessage = "Purchase cancelled. Premium was not unlocked."
            @unknown default:
                statusMessage = "The App Store returned an unexpected purchase result. Premium was not unlocked; check Restore Purchases before buying again."
            }
        } catch {
            statusMessage = "The purchase didn't complete: \(error.localizedDescription) Premium was not unlocked."
        }
    }

    func restorePurchases() async {
        guard !isWorking else { return }
        isWorking = true
        defer { isWorking = false }
        do {
            try await AppStore.sync()
            await refreshEntitlements()
            statusMessage = isPremium
                ? "Premium restored for this Apple Account."
                : "Restore finished, but no Premium purchase was found for this Apple Account."
        } catch let error as StoreKitError {
            if case .userCancelled = error {
                statusMessage = "Restore cancelled. Nothing changed."
            } else {
                statusMessage = "Restore didn't finish: \(error.localizedDescription)"
            }
        } catch {
            statusMessage = "Restore didn't finish: \(error.localizedDescription)"
        }
    }

    // MARK: - Transaction handling

    /// Shared path for purchase results and `Transaction.updates` deliveries.
    private func handle(
        _ result: VerificationResult<Transaction>,
        fromPurchase: Bool = false
    ) async {
        switch result {
        case .verified(let transaction):
            let decision = PremiumEntitlement.decision(
                for: Self.facts(for: transaction, isVerified: true),
                productID: Self.premiumProductID,
                now: .now
            )
            switch decision {
            case .grant:
                setPremium(true)
                if fromPurchase {
                    statusMessage = "Premium unlocked. Thank you — extended trends are now available."
                }
            case .revoke:
                setPremium(false)
                statusMessage = "Premium is no longer active for this Apple Account (for example after a refund), so extended trends are locked again. Everything free stays available."
            case .ignore:
                // A verified transaction for a different product: not ours to
                // finish or act on.
                return
            }
            await transaction.finish()
        case .unverified(let transaction, let error):
            // Never grant, never finish: leaving it unfinished lets StoreKit
            // redeliver it once it can be verified.
            guard transaction.productID == Self.premiumProductID else { return }
            statusMessage = "A Premium transaction couldn't be verified (\(error.localizedDescription)), so Premium was not unlocked. If you were charged, try Restore Purchases."
        }
    }

    private func setPremium(_ entitled: Bool) {
        entitlementGeneration += 1
        isPremium = entitled
        isCheckingEntitlements = false
    }

    private static func facts(for transaction: Transaction, isVerified: Bool) -> PremiumTransactionFacts {
        PremiumTransactionFacts(
            productID: transaction.productID,
            isVerified: isVerified,
            revocationDate: transaction.revocationDate,
            expirationDate: transaction.expirationDate
        )
    }
}
