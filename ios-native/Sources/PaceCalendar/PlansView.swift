import SwiftUI
import StoreKit

struct PlansView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var theme: ThemeStore
    @AppStorage("pace.plan") private var selectedPlan = "free"
    @State private var products: [String: Product] = [:]
    @State private var loading = false
    @State private var purchasing = false
    @State private var toastMessage: String?

    private static let offers: [PlanOffer] = [
        PlanOffer(key: "monthly", productID: "shop.ilseplacencia.pace.plus.monthly",
                  price: "A$4.99", detail: "per month · first month free", bestValue: false),
        PlanOffer(key: "yearly", productID: "shop.ilseplacencia.pace.plus.yearly",
                  price: "A$39.99", detail: "per year · A$3.33 a month", bestValue: true),
        PlanOffer(key: "lifetime", productID: "shop.ilseplacencia.pace.plus.lifetime",
                  price: "A$99.99", detail: "once, for life", bestValue: false)
    ]

    var body: some View {
        ZStack(alignment: .bottom) {
            ThemedBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 12) {
                        Image("SkipFront").resizable().scaledToFit().frame(width: 66, height: 66)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Plans")
                                .font(.paceBody(12)).fontWeight(.bold).textCase(.uppercase)
                                .tracking(1.1).foregroundStyle(PaceColor.waterDeep)
                            Text("Pace Plus")
                                .font(.paceHeading(27)).fontWeight(.semibold)
                                .foregroundStyle(theme.inkOnBackground)
                        }
                    }
                    Text("Nothing is locked on a bad day.")
                        .font(.paceBody(15)).foregroundStyle(theme.secondaryOnBackground)

                    PaceCard {
                        HStack(spacing: 12) {
                            Image(systemName: "sailboat.fill")
                                .font(.system(size: 22)).foregroundStyle(PaceColor.waterDeep)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Free forever")
                                    .font(.paceBody(16)).fontWeight(.bold).foregroundStyle(PaceColor.pine)
                                Text("Pace stays free to use.")
                                    .font(.paceBody(12)).foregroundStyle(PaceColor.softInk)
                            }
                            Spacer(minLength: 0)
                            if selectedPlan == "free" {
                                Text("Your plan")
                                    .font(.paceBody(11)).fontWeight(.bold).foregroundStyle(PaceColor.green)
                            }
                        }
                    }

                    Text("Pace Plus")
                        .font(.paceBody(15)).fontWeight(.bold).foregroundStyle(PaceColor.pine)
                        .padding(.top, 3)

                    ForEach(Self.offers) { offer in
                        offerButton(offer)
                    }

                    Button("Stay on Free") { dismiss() }
                        .font(.paceBody(15)).fontWeight(.semibold)
                        .foregroundStyle(PaceColor.waterDeep)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(PaceColor.white)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(PaceColor.waterMid, lineWidth: 1))
                        .accessibilityIdentifier("plans.stayFree")

                    Text("First month free")
                        .font(.paceBody(12)).foregroundStyle(theme.secondaryOnBackground)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.bottom, 12)
                }
                .padding(.horizontal, 20)
                .padding(.top, 18)
            }
            .scrollIndicators(.hidden)

            if let toastMessage {
                Text(toastMessage)
                    .font(.paceBody(13)).fontWeight(.semibold)
                    .foregroundStyle(PaceColor.pine)
                    .padding(.horizontal, 18).padding(.vertical, 11)
                    .background(PaceColor.white)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(PaceColor.waterMid, lineWidth: 1))
                    .shadow(color: PaceColor.pine.opacity(0.12), radius: 12, y: 4)
                    .padding(.bottom, 24)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .accessibilityIdentifier("plans.toast")
            }
        }
        .navigationTitle("Plans")
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("plans.screen")
        .task { await loadProducts() }
    }

    private func offerButton(_ offer: PlanOffer) -> some View {
        Button {
            beginPurchase(offer)
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(offer.price)
                        .font(.paceHeading(20)).fontWeight(.bold).foregroundStyle(PaceColor.pine)
                    Text(offer.detail)
                        .font(.paceBody(12)).foregroundStyle(PaceColor.softInk)
                }
                Spacer(minLength: 4)
                if offer.bestValue {
                    Text("Best value")
                        .font(.paceBody(11)).fontWeight(.bold).foregroundStyle(PaceColor.pine)
                        .padding(.horizontal, 10).padding(.vertical, 7)
                        .background(PaceColor.sage)
                        .clipShape(Capsule())
                } else {
                    Image(systemName: "arrow.right")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(PaceColor.waterDeep)
                }
            }
            .padding(15)
            .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
            .background(PaceColor.white)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(offer.bestValue ? PaceColor.stillWater : PaceColor.waterMid,
                        lineWidth: offer.bestValue ? 2 : 1))
        }
        .buttonStyle(.plain)
        .disabled(purchasing)
        .accessibilityIdentifier("plans.buy.\(offer.key)")
    }

    @MainActor
    private func loadProducts() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        do {
            let fetched = try await Product.products(for: Self.offers.map { $0.productID })
            products = Dictionary(uniqueKeysWithValues: fetched.map { ($0.id, $0) })
        } catch {
            products = [:]
        }
    }

    @MainActor
    private func beginPurchase(_ offer: PlanOffer) {
        guard let product = products[offer.productID] else {
            showToast("Coming soon")
            return
        }
        guard !purchasing else { return }
        Task { await purchase(product, for: offer) }
    }

    @MainActor
    private func purchase(_ product: Product, for offer: PlanOffer) async {
        purchasing = true
        defer { purchasing = false }
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                switch verification {
                case .verified(let transaction):
                    selectedPlan = offer.key
                    await transaction.finish()
                    showToast("Pace Plus is ready")
                case .unverified(_, _):
                    showToast("Purchase could not be verified")
                }
            case .userCancelled:
                break
            case .pending:
                showToast("Waiting for approval")
            @unknown default:
                showToast("Coming soon")
            }
        } catch {
            showToast("Coming soon")
        }
    }

    @MainActor
    private func showToast(_ message: String) {
        withAnimation(.easeOut(duration: 0.2)) { toastMessage = message }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if toastMessage == message {
                withAnimation(.easeIn(duration: 0.2)) { toastMessage = nil }
            }
        }
    }
}

private struct PlanOffer: Identifiable {
    let key: String
    let productID: String
    let price: String
    let detail: String
    let bestValue: Bool
    var id: String { key }
}
