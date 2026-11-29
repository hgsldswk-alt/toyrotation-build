import Foundation

struct Entitlement: Codable, Equatable {
    static let legacyTrialDays = 30

    var firstOpen: Date
    var proStartedAt: Date?
    var trialClaimedAt: Date?
    var purchasedPro: Bool
    var trialDays: Int

    init(firstOpen: Date = Date(), proStartedAt: Date? = nil, trialClaimedAt: Date? = nil,
         purchasedPro: Bool = false, trialDays: Int = 0) {
        self.firstOpen = firstOpen
        self.proStartedAt = proStartedAt
        self.trialClaimedAt = trialClaimedAt
        self.purchasedPro = purchasedPro
        self.trialDays = trialDays
    }

    private enum CodingKeys: String, CodingKey {
        case firstOpen, proStartedAt, trialClaimedAt, purchasedPro, trialDays
    }

    init(from decoder: Decoder) throws {
        let saved = try decoder.container(keyedBy: CodingKeys.self)
        firstOpen = try saved.decode(Date.self, forKey: .firstOpen)
        proStartedAt = try saved.decodeIfPresent(Date.self, forKey: .proStartedAt)
        trialClaimedAt = try saved.decodeIfPresent(Date.self, forKey: .trialClaimedAt)
        purchasedPro = try saved.decodeIfPresent(Bool.self, forKey: .purchasedPro) ?? false
        trialDays = try saved.decodeIfPresent(Int.self, forKey: .trialDays) ?? Self.legacyTrialDays
    }

    var trialStart: Date {
        let firstPaidOpen = proStartedAt ?? firstOpen
        return min(firstPaidOpen, trialClaimedAt ?? firstPaidOpen)
    }

    var trialEnd: Date { trialStart.addingTimeInterval(Double(trialDays) * 86_400) }

    func hasPro(at now: Date, free: Bool = Launch.isFree) -> Bool {
        free || purchasedPro || (trialDays > 0 && now >= trialStart && now < trialEnd)
    }

    func remainingDays(at now: Date) -> Int {
        guard trialDays > 0, now < trialEnd else { return 0 }
        return Int(ceil(trialEnd.timeIntervalSince(max(now, trialStart)) / 86_400))
    }

    mutating func restoreLegacyTrial(purchasedAt: Date) {
        trialClaimedAt = min(trialClaimedAt ?? purchasedAt, purchasedAt)
        trialDays = Self.legacyTrialDays
    }
}
