import Foundation
import SwiftUI

/// Paywall for the one-time Premium unlock, and the Premium extended-trends
/// view once entitled. The free core (check-in, Moments, weekly summary,
/// backup export/import) is never gated; Premium only adds extended trends.
/// Price text comes from the loaded StoreKit product, never hard-coded.
struct PremiumView: View {
    @EnvironmentObject private var store: HeartSyncStore
    @EnvironmentObject private var storeManager: StoreManager

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Label("HeartSync Premium", systemImage: "sparkles")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(HeartSyncTheme.ink)
                    Text("A one-time purchase — not a subscription. Premium adds extended trends over your last 30 days. Everything you already use stays free.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }

            Section("Free, always") {
                Label("Daily check-in for both perspectives", systemImage: "checkmark.circle.fill")
                Label("Moments history and search", systemImage: "checkmark.circle.fill")
                Label("Weekly story and shareable weekly summary", systemImage: "checkmark.circle.fill")
                Label("Backup export and import", systemImage: "checkmark.circle.fill")
            }

            Section("Premium adds") {
                Label("Extended trends: 30-day energy and connection averages for both of you", systemImage: "chart.line.uptrend.xyaxis")
                Label("Days you checked in together in the last 30 days", systemImage: "person.2.fill")
                Label("Week-over-week change in average connection", systemImage: "arrow.up.arrow.down")
                Text("Premium does not add accounts or sync. Check-ins stay on this device, exactly as they do now; the purchase is tied to your Apple Account so it can be restored.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if storeManager.isCheckingEntitlements && !storeManager.isPremium {
                Section("Checking Premium") {
                    ProgressView("Verifying your App Store purchase…")
                }
            } else if storeManager.isPremium {
                Section("Extended trends") {
                    extendedTrendsContent
                }
                .accessibilityIdentifier("premium.trends")
            } else {
                Section("Unlock Premium") {
                    purchaseContent
                }
            }

            Section {
                Button {
                    Task { await storeManager.restorePurchases() }
                } label: {
                    Label("Restore Purchases", systemImage: "arrow.clockwise")
                }
                .disabled(storeManager.isWorking)
                .accessibilityIdentifier("premium.restore")

                if storeManager.isWorking {
                    ProgressView("Talking to the App Store…")
                }
                if let message = storeManager.statusMessage {
                    Text(message)
                        .font(.footnote)
                        .accessibilityIdentifier("premium.status")
                }
                // Terms/privacy destinations are not published yet; do not
                // invent URLs. Replace this note with real links before release.
                Text("Terms of Use and Privacy Policy links: pending publication.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("premium.legalPending")
            }
        }
        .scrollContentBackground(.hidden)
        .background(HeartSyncTheme.background.ignoresSafeArea())
        .navigationTitle("Premium")
        .task {
            await storeManager.refreshEntitlements()
            if storeManager.product == nil {
                await storeManager.loadProduct()
            }
        }
    }

    @ViewBuilder
    private var purchaseContent: some View {
        switch storeManager.productLoadState {
        case .idle, .loading:
            ProgressView("Loading Premium from the App Store…")
                .accessibilityIdentifier("premium.loading")
        case .unavailable(let message):
            Text(message)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier("premium.unavailable")
            Button {
                Task { await storeManager.loadProduct() }
            } label: {
                Label("Try loading again", systemImage: "arrow.clockwise")
            }
            .disabled(storeManager.isWorking)
            .accessibilityIdentifier("premium.retryLoad")
        case .loaded:
            if let product = storeManager.product {
                VStack(alignment: .leading, spacing: 4) {
                    Text(product.displayName)
                        .font(.headline)
                    if !product.description.isEmpty {
                        Text(product.description)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Text("\(product.displayPrice), one time")
                        .font(.subheadline.weight(.semibold))
                        .accessibilityIdentifier("premium.price")
                }
                .accessibilityElement(children: .combine)

                Button {
                    Task { await storeManager.purchase() }
                } label: {
                    Label("Unlock Premium — \(product.displayPrice)", systemImage: "lock.open.fill")
                }
                .disabled(storeManager.isWorking || storeManager.isCheckingEntitlements)
                .accessibilityIdentifier("premium.buy")
            }
        }
    }

    @ViewBuilder
    private var extendedTrendsContent: some View {
        let trends = ExtendedTrends(history: store.history)
        if trends.daysCheckedIn == 0 {
            Text("No check-ins in the last 30 days yet. Save a check-in and your extended trends will appear here.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        } else {
            LabeledContent("Days checked in (30 days)", value: "\(trends.daysCheckedIn)")
            LabeledContent("Days together", value: "\(trends.daysTogether)")
            if let value = trends.averageEnergy {
                LabeledContent("Your average energy", value: "\(formatted(value)) / 5")
            }
            if let value = trends.averageConnection {
                LabeledContent("Your average connection", value: "\(formatted(value)) / 5")
            }
            if let value = trends.partnerAverageEnergy {
                LabeledContent("Partner average energy", value: "\(formatted(value)) / 5")
            }
            if let value = trends.partnerAverageConnection {
                LabeledContent("Partner average connection", value: "\(formatted(value)) / 5")
            }
            if let delta = trends.connectionWeekOverWeekDelta {
                LabeledContent(
                    "Connection vs previous week",
                    value: "\(delta >= 0 ? "+" : "")\(formatted(delta))"
                )
            } else {
                Text("Week-over-week connection change appears once you have check-ins in both the last 7 days and the 7 days before that.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Text("Averages describe what you recorded; they are not a relationship-health score or medical advice.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func formatted(_ value: Double) -> String {
        String(format: "%.1f", value)
    }
}

struct PremiumView_Previews: PreviewProvider {
    static var previews: some View {
        HeartSyncPreview {
            NavigationStack { PremiumView() }
        }
    }
}
