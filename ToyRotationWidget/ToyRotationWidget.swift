import AppIntents
import ImageIO
import SwiftUI
import UIKit
import WidgetKit

private struct Entry: TimelineEntry {
    let date: Date
    let name: String?
    let daysLeft: Int
    let next: String?
    let photo: UIImage?
    var locked: PremiumFeature?
    var colored = false
}

private struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry {
        Entry(date: Date(), name: L.f("bin.default", 2), daysLeft: 3, next: L.f("bin.default", 5), photo: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : make(Date(), family: context.family))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let calendar = Calendar.current
        let now = Date()
        let midnight = calendar.startOfDay(for: now)
        let store = ToyStore.shared()
        let access = store.premiumAccess
        let hasBin = store.load().map { !Rotation.out($0, room: $0.currentRoom).isEmpty } == true
        let feature = premiumFeature(for: context.family) ?? .widgetStyle
        if !context.isPreview, hasBin, !access.hasPro(at: now), store.takeWidgetPreview(feature) {
            let end = now.addingTimeInterval(20 * 60)
            completion(Timeline(entries: [
                make(now, family: context.family, preview: feature), make(end, family: context.family)
            ], policy: .atEnd))
            return
        }
        var dates = [now] + (1...3).compactMap { calendar.date(byAdding: .day, value: $0, to: midnight) }
        if let legacyEnd = access.legacyEnd, legacyEnd > now, !access.permanentlyUnlocked {
            dates.append(legacyEnd)
        }
        completion(Timeline(entries: dates.sorted().map { make($0, family: context.family) }, policy: .atEnd))
    }

    private func premiumFeature(for family: WidgetFamily) -> PremiumFeature? {
        switch family {
        case .systemSmall: nil
        case .accessoryRectangular, .accessoryCircular, .accessoryInline: .lockWidget
        default: .widgetSize
        }
    }

    private func make(_ date: Date, family: WidgetFamily, preview: PremiumFeature? = nil) -> Entry {
        let store = ToyStore.shared()
        let access = store.premiumAccess
        let pro = access.hasPro(at: date)
        if let feature = premiumFeature(for: family), !pro, preview != feature {
            return Entry(date: date, name: nil, daysLeft: 0, next: nil, photo: nil, locked: feature)
        }
        guard let data = store.load(), let bin = Rotation.out(data, room: data.currentRoom).first else {
            return Entry(date: date, name: nil, daysLeft: 0, next: nil, photo: nil)
        }
        let photo = bin.photo.flatMap(store.photoURL).flatMap { thumbnail($0) }
        return Entry(date: date, name: bin.displayName, daysLeft: Rotation.daysLeft(bin, settings: data.settings, now: date),
                     next: Rotation.next(data, room: data.currentRoom)?.displayName, photo: photo,
                     colored: preview == .widgetStyle || (pro && access.coloredWidget))
    }

    private func thumbnail(_ url: URL) -> UIImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceThumbnailMaxPixelSize: 400,
                  kCGImageSourceCreateThumbnailWithTransform: true,
              ] as CFDictionary) else { return nil }
        return UIImage(cgImage: cg)
    }
}

private func due(_ days: Int) -> String {
    days <= 0 ? L.t("widget.due-today") : L.f("widget.due-in", days)
}

private struct WidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: Entry
    private let coral = Color(red: 0.878, green: 0.404, blue: 0.247)

    var body: some View {
        if let feature = entry.locked {
            Label(L.t("paywall.title"), systemImage: "lock.fill")
                .font(.caption.weight(.semibold))
                .widgetURL(URL(string: "toyrotation://premium/\(feature.rawValue)"))
                .containerBackground(for: .widget) { Color.clear }
        } else if family == .accessoryInline {
            Text(entry.name.map { "\($0) · \(due(entry.daysLeft))" } ?? L.t("widget.empty"))
                .containerBackground(for: .widget) { Color.clear }
        } else if family == .accessoryCircular {
            VStack(spacing: 2) {
                Image(systemName: "shippingbox.fill")
                Text(entry.name == nil ? "—" : due(entry.daysLeft)).font(.system(size: 9, weight: .semibold))
                    .lineLimit(2).minimumScaleFactor(0.7)
            }
            .containerBackground(for: .widget) { Color.clear }
        } else if family == .accessoryRectangular {
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name.map { L.f("widget.playing", $0) } ?? L.t("widget.empty")).font(.headline).lineLimit(1)
                if entry.name != nil { Text(due(entry.daysLeft)).font(.caption) }
            }
            .containerBackground(for: .widget) { Color.clear }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                if let name = entry.name {
                    Text(L.t("widget.out")).font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.9))
                    Text(name).font(.headline.weight(.heavy)).lineLimit(1)
                    Text(due(entry.daysLeft)).font(.caption.weight(.semibold))
                    if let next = entry.next, family != .systemSmall {
                        Label(next, systemImage: "arrow.right.circle").font(.caption).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if entry.next != nil {
                        Button(intent: SwapIntent()) {
                            Text(L.t("widget.swap")).font(.caption.weight(.bold)).frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(coral)
                    }
                } else {
                    Text(L.t("widget.empty")).font(.subheadline.weight(.semibold))
                }
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .containerBackground(for: .widget) {
                ZStack {
                    if let photo = entry.photo, !entry.colored {
                        Image(uiImage: photo).resizable().scaledToFill()
                        LinearGradient(colors: [.black.opacity(0.55), .black.opacity(0.15), .black.opacity(0.55)],
                                       startPoint: .top, endPoint: .bottom)
                    } else {
                        LinearGradient(colors: [Color(red: 0.94, green: 0.76, blue: 0.35), coral], startPoint: .topLeading, endPoint: .bottomTrailing)
                    }
                }
            }
        }
    }
}

@main
struct ToyRotationWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: ToyStore.widgetKind, provider: Provider()) { entry in
            WidgetView(entry: entry)
        }
        .configurationDisplayName(L.t("widget.name"))
        .description(L.t("widget.description"))
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge,
                            .accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}
