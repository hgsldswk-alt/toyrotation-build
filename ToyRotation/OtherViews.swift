import UniformTypeIdentifiers
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var newRoom = ""
    @State private var exporting = false
    @State private var report: RotationReport?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if model.purchases.entitlement?.purchasedPro == true {
                        Label(L.t("settings.unlocked"), systemImage: "checkmark.seal.fill")
                            .foregroundStyle(D.green)
                    } else if !Launch.isFree {
                        Button { model.showPaywall = true } label: {
                            HStack(spacing: 12) {
                                PremiumIcon(symbol: "lock.open.fill", color: D.coral)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(L.t("paywall.title")).font(.headline).foregroundStyle(D.ink)
                                    Text(upgradeSubtitle).font(.footnote).foregroundStyle(D.muted)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
                                    .foregroundStyle(D.muted).accessibilityHidden(true)
                            }
                            .padding(14)
                            .background(.linearGradient(colors: [D.pale, D.card],
                                                        startPoint: .topLeading, endPoint: .bottomTrailing),
                                        in: RoundedRectangle(cornerRadius: 18))
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                        .accessibilityIdentifier("settings.unlock")
                    }
                }

                Section(L.t("settings.rotation")) {
                    Picker(L.t("settings.cycle"), selection: $model.data.settings.cycleDays) {
                        ForEach(ToySettings.cycleChoices, id: \.self) { Text(L.f("settings.days", $0)).tag($0) }
                    }
                    .accessibilityIdentifier("settings.cycle")
                    Picker(L.t("settings.out"), selection: $model.data.settings.outCount) {
                        ForEach(ToySettings.outChoices, id: \.self) { Text("\($0)").tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                Section(L.t("settings.reminder")) {
                    Toggle(L.t("settings.remind"), isOn: $model.data.settings.remind)
                    if model.data.settings.remind {
                        DatePicker(L.t("settings.time"), selection: Binding(get: {
                            Calendar.current.date(bySettingHour: model.data.settings.reminderHour,
                                                  minute: model.data.settings.reminderMinute, second: 0, of: Date()) ?? Date()
                        }, set: { date in
                            let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                            model.data.settings.reminderHour = parts.hour ?? 9
                            model.data.settings.reminderMinute = parts.minute ?? 0
                        }), displayedComponents: .hourAndMinute)
                        premiumButton("premium.reminders", icon: "bell.badge.fill") { model.setEarlyReminders() }
                        if model.hasPro && model.data.settings.earlyReminders == true {
                            Text(L.t("premium.reminders.enabled")).font(.footnote).foregroundStyle(D.muted)
                        }
                    }
                }
                Section {
                    ForEach(model.data.rooms) { room in
                        HStack {
                            Text(room.name)
                            Spacer()
                            if room.id == model.data.currentRoom { Image(systemName: "checkmark").foregroundStyle(D.coral) }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture { model.selectRoom(room.id) }
                    }
                    HStack {
                        TextField(L.t("settings.room.placeholder"), text: $newRoom)
                            .accessibilityIdentifier("settings.room.name")
                        Button(L.t("settings.room.add")) {
                            if model.addRoom(newRoom) { newRoom = "" }
                        }
                        .disabled(newRoom.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityIdentifier("settings.room.add")
                    }
                } header: { Text(L.t("settings.rooms")) } footer: { Text(L.t("settings.rooms.footer")) }
                Section(L.t("settings.share")) {
                    Button(L.t("settings.copy-code")) { model.copyCode() }
                    Button(L.t("settings.paste-code")) {
                        if model.testing, let text = ProcessInfo.processInfo.environment["UITEST_CODE"] {
                            model.pasteCode(text)
                        } else {
                            model.pasteCode(UIPasteboard.general.string)
                        }
                    }
                    .accessibilityIdentifier("settings.paste-code")
                }
                Section(L.t("premium.settings.heading")) {
                    Menu {
                        ForEach(ToyTheme.allCases) { theme in
                            Button(L.t("premium.theme.\(theme.rawValue)")) { model.setTheme(theme) }
                        }
                    } label: { Label(L.t("premium.theme"), systemImage: "paintpalette.fill") }
                    premiumButton("premium.widgetSize", icon: "square.grid.2x2.fill") { model.showWidgetOption(.widgetSize) }
                    premiumButton("premium.widgetStyle", icon: "photo.on.rectangle") { model.showWidgetOption(.widgetStyle) }
                    premiumButton("premium.lockWidget", icon: "lock.iphone") { model.showWidgetOption(.lockWidget) }
                    premiumButton("premium.export", icon: "square.and.arrow.up") {
                        model.usePremium(.export, consumeOnSuccess: false) {
                            report = RotationReport(data: model.data)
                            exporting = true
                            return true
                        }
                    }
                }
                if !Launch.isFree {
                    Section {
                        Button(L.t("settings.restore")) {
                            Task {
                                await model.purchases.restore()
                                if let message = model.purchases.message {
                                    model.notify(message)
                                    model.purchases.message = nil
                                }
                            }
                        }
                            .disabled(model.purchases.busy)
                    }
                }
            }
            .navigationTitle(L.t("settings.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L.t("common.done")) { dismiss() } } }
        }
        .premiumPresentation(showsFeedback: true)
        .fileExporter(isPresented: $exporting, document: report, contentType: .commaSeparatedText,
                      defaultFilename: "Toy Rotation") { result in
            if case .success = result { model.finishPreview(.export) }
            if case .failure = result { model.notify(L.t("premium.export.error")) }
            report = nil
        }
    }

    private var upgradeSubtitle: String {
        if let entitlement = model.purchases.entitlement, entitlement.hasPro(at: model.now, free: false) {
            return L.f("settings.legacy-remaining", entitlement.remainingDays(at: model.now))
        }
        return L.t("paywall.lifetime")
    }

    private func premiumButton(_ key: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Label(L.t(key), systemImage: icon)
                if !model.hasPro {
                    Spacer()
                    Image(systemName: "lock.fill").font(.caption).foregroundStyle(D.muted).accessibilityHidden(true)
                }
            }
        }
        .accessibilityIdentifier(key)
    }
}

struct ShareCard: View {
    let photo: UIImage?
    let binName: String
    let swaps: Int
    let favorite: String?
    let stats: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            BinPhoto(image: photo, caption: L.f("share.this-week", binName), height: 260)
            if stats {
                Text(favorite.map { L.f("share.summary.fav", swaps, $0) } ?? L.f("share.summary", swaps))
                    .font(.title3.weight(.heavy))
                Text(L.t("share.stats-line")).font(.subheadline).foregroundStyle(D.muted)
            }
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(L.t("share.tags")).font(.subheadline.weight(.bold)).foregroundStyle(D.coral)
                    Text(L.t("app.name")).font(.caption).foregroundStyle(D.muted)
                }
                Spacer()
                if let qr = QR.image() {
                    Image(uiImage: qr).interpolation(.none).resizable().frame(width: 68, height: 68)
                }
            }
        }
        .padding(18)
        .frame(width: 360)
        .background(D.paper)
        .foregroundStyle(D.ink)
    }
}

struct SharePreview: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var stats = false

    private var card: ShareCard {
        let bin = model.outBins.first
        return ShareCard(photo: model.photo(bin?.photo), binName: bin?.displayName ?? "", swaps: model.data.swaps,
                         favorite: Rotation.favorite(model.data)?.displayName, stats: stats)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    card.clipShape(RoundedRectangle(cornerRadius: 20)).overlay(RoundedRectangle(cornerRadius: 20).stroke(D.line))
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("share.card")
                    Picker("", selection: Binding(get: { stats }, set: { v in
                        if v {
                            model.usePremium(.shareStats) { stats = true; return true }
                        } else { stats = false }
                    })) {
                        Text(L.t("share.style.photo")).tag(false)
                        Text(L.t("share.style.stats")).tag(true)
                    }
                    .pickerStyle(.segmented)
                    Button(L.t("share.send")) {
                        let renderer = ImageRenderer(content: card)
                        renderer.scale = 3
                        if let image = renderer.uiImage {
                            dismiss()
                            model.later { model.share(image) }
                        }
                    }
                    .buttonStyle(PrimaryButton())
                    .accessibilityIdentifier("share.send")
                    Button(L.t("settings.copy-code")) { model.copyCode() }.buttonStyle(PrimaryButton(filled: false))
                }
                .padding(18)
            }
            .background(D.paper.ignoresSafeArea())
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(L.t("common.close")) { dismiss() } } }
        }
        .premiumPresentation(showsFeedback: true)
    }
}

struct MilestoneView: View {
    @EnvironmentObject private var model: AppModel
    let value: Int

    var body: some View {
        VStack(spacing: 12) {
            Text(L.t("milestone.label")).font(.caption.weight(.bold)).foregroundStyle(D.muted)
            Text(value == 90 ? L.t("milestone.months") : L.f("milestone.swaps", value))
                .font(.system(size: 36, weight: .heavy)).foregroundStyle(D.coral).multilineTextAlignment(.center)
            Text(L.t(value == 90 ? "milestone.months.body" : "milestone.swaps.body"))
                .foregroundStyle(D.muted).multilineTextAlignment(.center)
            Button(L.t("milestone.share")) { model.sheet = nil; model.later { model.sheet = .share } }
                .buttonStyle(PrimaryButton())
                .accessibilityIdentifier("milestone.share")
        }
        .padding(24)
        .presentationDetents([.medium])
    }
}
