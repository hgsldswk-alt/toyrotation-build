import Charts
import SwiftUI

struct BinView: View {
    @EnvironmentObject private var model: AppModel
    let id: UUID
    @State private var camera = false
    @State private var confirmDelete = false
    @State private var showHistory = false
    @State private var showStatistics = false

    var body: some View {
        ScrollView {
            if let bin = model.bin(id) {
                let recent = Rotation.recentOutings(bin, now: model.now)
                let visible = model.hasPro ? bin.outings : recent
                VStack(alignment: .leading, spacing: 14) {
                    Button { if model.testing { model.retake(id, photo: nil) } else { camera = true } } label: {
                        BinPhoto(image: model.photo(bin.photo), caption: L.t("bin.retake"), height: 220)
                    }
                    .buttonStyle(.plain)
                    TextField(L.f("bin.default", bin.number), text: Binding(
                        get: { model.bin(id)?.name ?? "" },
                        set: { value in model.updateBin(id) { $0.name = String(value.prefix(20)) } }))
                        .font(.title2.weight(.bold))
                        .accessibilityIdentifier("bin.name")
                    if !bin.isOut {
                        Button(L.t("bin.take-out")) { model.swap(bringOut: id) }
                            .buttonStyle(PrimaryButton())
                            .accessibilityIdentifier("bin.take-out")
                    }
                    HStack(spacing: 10) {
                        stat(L.t("bin.outings"), "\(visible.count)")
                        if model.hasPro { stat(L.t("bin.loved-rate"), lovedRate(bin)) }
                        stat(L.t("bin.last"), visible.isEmpty ? "—" : last(bin))
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L.t("bin.history")).font(.headline)
                        historyRows(visible, recentOnly: !model.hasPro)
                        if !model.hasPro {
                            Button {
                                model.usePremium(.history) {
                                    showHistory = true
                                    return bin.outings.count > recent.count
                                }
                            } label: {
                                Label(L.t("premium.history"), systemImage: "lock.fill")
                                    .padding(.vertical, 8)
                            }
                            .accessibilityIdentifier("premium.history")
                        }
                    }
                    .cardBox()
                    Button {
                        model.usePremium(.statistics) {
                            showStatistics = true
                            return bin.lovedRate != nil
                        }
                    } label: {
                        Label(L.t("premium.statistics"), systemImage: model.hasPro ? "chart.bar.fill" : "lock.fill")
                    }
                    .buttonStyle(PrimaryButton(filled: false))
                    .accessibilityIdentifier("premium.statistics")
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L.t("bin.note")).font(.headline)
                        TextField(L.t("bin.note.placeholder"), text: Binding(
                            get: { model.bin(id)?.note ?? "" },
                            set: { value in model.updateBin(id) { $0.note = String(value.prefix(200)) } }), axis: .vertical)
                    }
                    .cardBox()
                    Button(L.t("bin.delete"), role: .destructive) { confirmDelete = true }
                        .font(.subheadline)
                }
                .padding(.horizontal, 18).padding(.bottom, 24)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .background(D.paper.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $camera) {
            CameraPicker { image in
                camera = false
                model.retake(id, photo: image)
            }
            .ignoresSafeArea()
        }
        .confirmationDialog(L.t("bin.delete.confirm"), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(L.t("bin.delete"), role: .destructive) { model.delete(id) }
        }
        .sheet(isPresented: $showHistory) {
            detailSheet("premium.history", isPresented: $showHistory) {
                if let bin = model.bin(id) { historyRows(bin.outings).cardBox() }
            }
        }
        .sheet(isPresented: $showStatistics) {
            detailSheet("premium.statistics", isPresented: $showStatistics) {
                if let bin = model.bin(id) { statistics(bin) }
            }
        }
    }

    private func detailSheet<Content: View>(_ title: String, isPresented: Binding<Bool>,
                                          @ViewBuilder content: () -> Content) -> some View {
        NavigationStack {
            ScrollView { content().padding(18) }
                .frame(maxWidth: .infinity)
                .background(D.paper.ignoresSafeArea())
                .navigationTitle(L.t(title))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(L.t("common.done")) { isPresented.wrappedValue = false }
                            .accessibilityIdentifier("premium.details.close")
                    }
                }
        }
    }

    private func historyRows(_ outings: [Outing], recentOnly: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if outings.isEmpty {
                Text(L.t(recentOnly ? "bin.history.recent-empty" : "bin.history.empty"))
                    .font(.subheadline).foregroundStyle(D.muted)
            }
            ForEach(Array(outings.reversed().enumerated()), id: \.offset) { _, outing in
                HStack {
                    Text(range(outing)).font(.subheadline)
                    Spacer()
                    if let reaction = outing.reaction {
                        Text(L.t(reaction.key)).font(.subheadline.weight(.semibold))
                            .foregroundStyle(reaction == .loved ? D.coral : D.muted)
                    } else if outing.end == nil {
                        Text(L.t("bin.now-out")).font(.subheadline.weight(.semibold)).foregroundStyle(D.green)
                    }
                }
            }
        }
    }

    private func statistics(_ bin: Bin) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            stat(L.t("bin.loved-rate"), lovedRate(bin))
            if bin.lovedRate == nil {
                Text(L.t("premium.statistics.empty")).font(.subheadline).foregroundStyle(D.muted)
            } else {
                Chart(Reaction.allCases) { reaction in
                    BarMark(x: .value(L.t("premium.export.reaction"), L.t(reaction.key)),
                            y: .value(L.t("bin.outings"), bin.outings.filter { $0.reaction == reaction }.count))
                        .foregroundStyle(model.theme.accent)
                }
                .frame(height: 180)
            }
        }
        .cardBox()
    }

    private func lovedRate(_ bin: Bin) -> String {
        bin.lovedRate.map { "\(Int(($0 * 100).rounded()))%" } ?? "—"
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(D.muted)
            Text(value).font(.system(size: 26, weight: .heavy)).foregroundStyle(D.ink)
                .lineLimit(1).minimumScaleFactor(0.6)
        }
        .cardBox()
    }

    private func last(_ bin: Bin) -> String {
        if bin.isOut { return L.t("bin.now-out") }
        return Rotation.daysStored(bin, now: model.now).map { L.f("home.days", $0) } ?? "—"
    }

    private func range(_ outing: Outing) -> String {
        let f = Date.FormatStyle().month(.twoDigits).day(.twoDigits)
        return outing.start.formatted(f) + " → " + (outing.end?.formatted(f) ?? "…")
    }
}
