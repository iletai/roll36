import Observation
import StoreKit

/// Shared UI state for a purchase or restore in flight: busy flag plus a short inline message.
@Observable
final class PurchaseFlow {
    private(set) var isBusy = false
    private(set) var message: String?

    /// True only when the purchase completed (entitlements are already refreshed).
    func purchase(_ operation: () async throws -> PurchaseOutcome) async -> Bool {
        isBusy = true
        message = nil
        defer { isBusy = false }
        do {
            switch try await operation() {
            case .purchased: return true
            case .pending: message = String(localized: "Waiting for approval. The unlock appears once it is approved.")
            case .cancelled: message = String(localized: "Purchase cancelled.")
            }
        } catch {
            message = Self.describe(error)
        }
        return false
    }

    func restore(_ operation: () async throws -> Bool) async {
        isBusy = true
        message = nil
        defer { isBusy = false }
        do {
            let found = try await operation()
            message = found
                ? String(localized: "Purchases restored.")
                : String(localized: "No purchases found for this Apple Account.")
        } catch StoreKitError.userCancelled {
            message = nil
        } catch {
            message = Self.describe(error)
        }
    }

    private static func describe(_ error: Error) -> String {
        switch error as? PurchaseError {
        case .productUnavailable: String(localized: "The App Store is not available right now. Try again later.")
        case .unverified: String(localized: "The purchase could not be verified.")
        default: String(localized: "Something went wrong. Try again.")
        }
    }
}

extension PurchaseService {
    /// What the App Store will charge, in the buyer's money. An ellipsis until it has answered: 1.0 showed a US price then,
    /// which is not what anyone in Vietnam pays.
    func price(forStock stockID: String) -> String {
        ProductCatalog().productID(forStock: stockID).flatMap(displayPrice(forProductID:)) ?? "…"
    }

    var fullUnlockPrice: String { displayPrice(forProductID: ProductCatalog().fullUnlockID) ?? "…" }
}
