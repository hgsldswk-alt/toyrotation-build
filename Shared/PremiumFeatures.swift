import Foundation

enum PremiumFeature: String, Codable {
    case history, statistics, export, theme, reminders, widgetSize, widgetStyle, lockWidget, shareStats
}

enum ToyTheme: String, CaseIterable, Identifiable {
    case coral, mint, sky
    var id: String { rawValue }
}

struct PremiumAccess: Codable, Equatable {
    var permanentlyUnlocked = false
    var legacyStart: Date?
    var legacyEnd: Date?
    var coloredWidget = false
    var reminderPreviewDue: Date?
    var reminderPreviewRoom: UUID?
    var reminderPreviewBin: UUID?

    func hasPro(at date: Date) -> Bool {
        permanentlyUnlocked || (legacyStart.map { $0 <= date } == true && legacyEnd.map { date < $0 } == true)
    }
}

extension ToyStore {
    private var accessURL: URL { folder.appendingPathComponent("premium-access.json") }

    var premiumAccess: PremiumAccess {
        guard let data = try? Data(contentsOf: accessURL) else {
            return PremiumAccess(permanentlyUnlocked: Launch.isFree)
        }
        return (try? JSONDecoder().decode(PremiumAccess.self, from: data)) ?? PremiumAccess()
    }

    @discardableResult
    func savePremiumAccess(_ access: PremiumAccess) -> Bool {
        if access == premiumAccess { return true }
        do {
            let data = try JSONEncoder().encode(access)
            try data.write(to: accessURL, options: .atomic)
            return true
        } catch { return false }
    }

    private func previewURL(_ feature: PremiumFeature) -> URL {
        folder.appendingPathComponent("preview-\(feature.rawValue)")
    }

    func grantWidgetPreview(_ feature: PremiumFeature) -> Bool {
        FileManager.default.createFile(atPath: previewURL(feature).path, contents: Data())
    }

    func takeWidgetPreview(_ feature: PremiumFeature) -> Bool {
        do {
            try FileManager.default.removeItem(at: previewURL(feature))
            return true
        } catch { return false }
    }
}
