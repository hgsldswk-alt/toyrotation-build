import StoreKit
import SwiftUI

struct PremiumIcon: View {
    let symbol: String
    let color: Color

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: 40, height: 40)
            .background(color.opacity(0.13), in: RoundedRectangle(cornerRadius: 12))
            .accessibilityHidden(true)
    }
}

struct PaywallView: View {
    @ObservedObject var purchases: Purchases
    var onClose: (() -> Void)?
    @Environment(\.dismiss) private var dismiss

    private let primary = Color(red: 0.67, green: 0.27, blue: 0.15)
    private let blue = ToyTheme.sky.accent
    private let green = ToyTheme.mint.accent
    private let gold = Color(red: 0.62, green: 0.39, blue: 0.13)

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    hero
                    benefits
                    comparison
                }
                .padding(18)
                .frame(maxWidth: 600)
                .frame(maxWidth: .infinity)
            }
            .background(D.paper.ignoresSafeArea())
            .safeAreaInset(edge: .bottom, spacing: 0) { checkout }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: close) {
                        if onClose != nil {
                            Text(L.t("paywall.continue-free")).font(.subheadline.weight(.semibold))
                        } else {
                            Image(systemName: "xmark.circle.fill").font(.title2).accessibilityLabel(L.t("common.close"))
                        }
                    }
                    .frame(minHeight: 44)
                    .tint(primary)
                    .accessibilityIdentifier("paywall.close")
                }
            }
            .task { await purchases.loadProducts() }
            .onChange(of: purchases.entitlement?.purchasedPro) { _, value in if value == true { close() } }
            .alert(L.t("notice.title"), isPresented: Binding(get: { purchases.message != nil }, set: {
                if !$0 { purchases.message = nil }
            })) {
                Button(L.t("common.ok"), role: .cancel) { purchases.message = nil }
            } message: { Text(purchases.message ?? "") }
        }
        .foregroundStyle(D.ink)
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                Circle().fill(.white.opacity(0.48)).frame(width: 85, height: 85)
                Image(systemName: "shippingbox.fill").font(.system(size: 38, weight: .semibold))
                    .foregroundStyle(primary).offset(y: 7)
                Image(systemName: "arrow.clockwise").font(.system(size: 24, weight: .bold))
                    .foregroundStyle(green).offset(x: 30, y: -26)
                Image(systemName: "puzzlepiece.fill").font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(gold).rotationEffect(.degrees(-20)).offset(x: -33, y: -22)
            }
            .accessibilityHidden(true)
            Text(L.t("paywall.title")).font(.largeTitle.bold()).accessibilityIdentifier("paywall.title")
                .accessibilityAddTraits(.isHeader)
            Text(L.t("paywall.body")).font(.subheadline).foregroundStyle(D.ink.opacity(0.82))
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.linearGradient(colors: [Color(red: 0.99, green: 0.75, blue: 0.61), D.pale],
                                    startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 22))
    }

    private var benefits: some View {
        VStack(alignment: .leading, spacing: 12) {
            benefit("paywall.bins", "paywall.bins.detail", "shippingbox.fill", primary)
            benefit("paywall.rooms", "paywall.rooms.detail", "house.fill", green)
            benefit("premium.history", "paywall.history.detail", "clock.arrow.circlepath", blue)
            benefit("premium.statistics", "paywall.statistics.detail", "chart.bar.fill", gold)
            benefit("premium.export", "paywall.export.detail", "square.and.arrow.up", primary)
            benefit("paywall.widgets", "paywall.widgets.detail", "rectangle.on.rectangle", blue)
            benefit("premium.reminders", "paywall.reminders.detail", "bell.badge.fill", gold)
            benefit("premium.theme", "paywall.theme.detail", "paintpalette.fill", green)
        }
        .cardBox()
        .shadow(color: .black.opacity(0.06), radius: 12, y: 4)
    }

    private func benefit(_ title: String, _ description: String, _ symbol: String, _ color: Color) -> some View {
        HStack(alignment: .center, spacing: 11) {
            PremiumIcon(symbol: symbol, color: color)
            VStack(alignment: .leading, spacing: 3) {
                Text(L.t(title)).font(.subheadline.weight(.semibold))
                Text(L.t(description)).font(.footnote).foregroundStyle(D.muted)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var comparison: some View {
        Grid(alignment: .leading, horizontalSpacing: 9, verticalSpacing: 9) {
            GridRow {
                Color.clear.frame(width: 1, height: 1).accessibilityHidden(true)
                Text(L.t("paywall.free-tier")).foregroundStyle(D.muted)
                Text(L.t("paywall.pro-tier")).foregroundStyle(primary)
            }
            .font(.caption.weight(.bold))
            GridRow {
                Text(L.t("paywall.compare.capacity"))
                Text(L.f("paywall.compare.free-capacity", ToyData.freeBins))
                Text(L.t("paywall.compare.pro-capacity"))
            }
            GridRow {
                Text(L.t("bin.history"))
                Text(L.t("paywall.compare.recent"))
                Text(L.t("paywall.compare.full"))
            }
            GridRow {
                Text(L.t("paywall.widgets"))
                Text(L.t("paywall.compare.small"))
                Text(L.t("paywall.compare.all-widgets"))
            }
            GridRow {
                Text(L.t("settings.reminder"))
                Text(L.t("paywall.compare.basic"))
                Text(L.t("paywall.compare.early"))
            }
        }
        .font(.caption)
        .fixedSize(horizontal: false, vertical: true)
        .cardBox()
    }

    private var checkout: some View {
        VStack(spacing: 5) {
            if let product = purchases.products.first(where: { $0.id == purchases.proID }) {
                Button(L.f("paywall.buy", product.displayPrice)) { Task { await purchases.purchasePro() } }
                    .buttonStyle(PrimaryButton(accent: primary)).disabled(purchases.busy)
                    .accessibilityIdentifier("paywall.buy")
            } else if Launch.has("-ui-testing") {
                Button(L.f("paywall.buy", L.t("paywall.price.sample"))) {}
                    .buttonStyle(PrimaryButton(accent: primary)).accessibilityIdentifier("paywall.buy")
            } else {
                Button(L.t(purchases.loadingProducts ? "paywall.loading" : "paywall.price-retry")) {
                    Task { await purchases.loadProducts() }
                }
                .buttonStyle(PrimaryButton(accent: primary)).disabled(purchases.busy || purchases.loadingProducts)
            }
            Text(L.t("paywall.lifetime")).font(.footnote.weight(.semibold))
            ViewThatFits {
                HStack(spacing: 12) { checkoutNote; restoreButton }
                VStack(spacing: 0) { checkoutNote; restoreButton }
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 10)
        .frame(maxWidth: 600)
        .frame(maxWidth: .infinity)
        .background(D.paper.shadow(color: .black.opacity(0.08), radius: 10, y: -4))
    }

    private var checkoutNote: some View {
        Text(L.t("paywall.no-ads")).font(.footnote).foregroundStyle(D.muted)
    }

    private var restoreButton: some View {
        Button(L.t("settings.restore")) { Task { await purchases.restore() } }
            .font(.footnote.weight(.semibold)).tint(primary)
            .frame(minHeight: 44).disabled(purchases.busy)
            .accessibilityIdentifier("paywall.restore")
    }

    private func close() {
        if let onClose { onClose() } else { dismiss() }
    }
}

private struct PremiumPresentation: ViewModifier {
    @EnvironmentObject private var model: AppModel
    let active: Bool
    let showsFeedback: Bool

    func body(content: Content) -> some View {
        content
            .alert(L.t("premium.preview.title"), isPresented: Binding(
                get: { active && model.premiumPreview != nil },
                set: { if active && !$0 { model.premiumPreview = nil } }
            ), presenting: model.premiumPreview) { request in
                Button(L.t("premium.preview.use")) {
                    switch request.feature {
                    case .history, .statistics, .export:
                        model.later(0.4) { model.confirmPreview(request) }
                    default:
                        model.confirmPreview(request)
                    }
                }
                Button(L.t("common.cancel"), role: .cancel) {}
            } message: { request in
                switch request.feature {
                case .theme: Text(L.t("premium.preview.theme-info"))
                case .reminders: Text(L.t("premium.preview.reminder-info"))
                case .widgetSize, .widgetStyle, .lockWidget: Text(L.t("premium.preview.widget-info"))
                default: EmptyView()
                }
            }
            .sheet(isPresented: Binding(
                get: { active && model.showPaywall }, set: { if active { model.showPaywall = $0 } }
            )) { PaywallView(purchases: model.purchases) }
            .overlay(alignment: .bottom) {
                if showsFeedback, let toast = model.toast { ToastView(text: toast) }
            }
    }
}

struct ToastView: View {
    let text: String
    var body: some View {
        Text(text).font(.footnote.weight(.semibold))
            .padding(.vertical, 10).padding(.horizontal, 16)
            .background(D.ink.opacity(0.9), in: Capsule())
            .foregroundStyle(.white)
            .padding(.bottom, 20)
            .accessibilityIdentifier("toast")
    }
}

extension View {
    func premiumPresentation(active: Bool = true, showsFeedback: Bool = false) -> some View {
        modifier(PremiumPresentation(active: active, showsFeedback: showsFeedback))
    }
}
