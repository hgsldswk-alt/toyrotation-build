import StoreKit
import SwiftUI

@main
struct ToyRotationApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .tint(model.theme.accent)
                .preferredColorScheme(.light)
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.requestReview) private var requestReview
    @Environment(\.scenePhase) private var scenePhase

    private var reviewHome: Bool {
        model.path.isEmpty && model.sheet == nil && model.asking == nil && model.activity == nil && !model.addingBin
            && model.toast == nil && !model.presentingSwapMilestone && !model.purchases.busy && !model.testing
            && !model.showPaywall && model.premiumPreview == nil
    }

    var body: some View {
        Group {
            if !model.ready {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(D.paper.ignoresSafeArea())
            } else if model.firstPaywall {
                PaywallView(purchases: model.purchases, onClose: model.closeFirstPaywall)
            } else {
                home
            }
        }
        .task { await model.start() }
        .task(id: model.purchases.entitlement?.trialEnd) {
            await model.updateAtLegacyExpiry(model.purchases.entitlement?.trialEnd)
        }
        .onOpenURL { model.openWidgetURL($0) }
        .onChange(of: model.purchases.entitlement) { _, _ in if model.ready { model.syncPremiumAccess() } }
        .onReceive(model.purchases.objectWillChange) { _ in model.objectWillChange.send() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                model.becameActive()
                if model.ready { Task { await model.purchases.refresh() } }
            }
        }
    }

    private var home: some View {
        NavigationStack(path: $model.path) {
            HomeView()
                .navigationDestination(for: UUID.self) { id in BinView(id: id) }
        }
        .foregroundStyle(D.ink)
        .reviewAfterCoreAction(when: reviewHome) { requestReview() }
        .task(id: reviewHome && model.reviewSignal > 0 && scenePhase == .active) {
            guard reviewHome, model.reviewSignal > 0, scenePhase == .active else { return }
            do { try await Task.sleep(for: .milliseconds(800)) } catch { return }
            guard !Task.isCancelled, reviewHome else { return }
            model.requestSwapReview { requestReview() }
        }
        .premiumPresentation(active: model.sheet == nil)
        .sheet(item: $model.sheet) { sheet in
            switch sheet {
            case .settings: SettingsView()
            case .milestone(let value): MilestoneView(value: value)
            case .share: SharePreview()
            }
        }
        .sheet(item: $model.asking, onDismiss: { model.react(nil) }) { ask in ReactionSheet(ask: ask) }
        .sheet(item: $model.activity) { share in
            ActivitySheet(items: share.items).presentationDetents([.medium, .large])
        }
        .fullScreenCover(isPresented: $model.addingBin) {
            if model.testing {
                Color.clear.onAppear {
                    model.addBin(photo: UIImage(data: Fixtures.draw((.systemTeal, .systemIndigo), seed: model.data.bins.count)))
                }
            } else {
                CameraPicker { image in model.addBin(photo: image) }.ignoresSafeArea()
            }
        }
        .overlay(alignment: .bottom) {
            if let toast = model.toast, model.sheet == nil { ToastView(text: toast) }
        }
    }
}
