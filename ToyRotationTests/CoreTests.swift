import Foundation
import XCTest

final class CoreTests: XCTestCase {
    private let day: TimeInterval = 86_400
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    func testLegacyEntitlementKeepsOriginalWindowAndNewInstallIsFree() throws {
        let firstPaidOpen = now - 10 * day
        let oldJSON = """
        {"firstOpen":\((now - 50 * day).timeIntervalSinceReferenceDate),
         "proStartedAt":\(firstPaidOpen.timeIntervalSinceReferenceDate),"purchasedPro":false}
        """
        let old = try JSONDecoder().decode(Entitlement.self, from: Data(oldJSON.utf8))
        XCTAssertEqual(old.trialDays, 30)
        XCTAssertEqual(old.trialStart, firstPaidOpen)
        XCTAssertEqual(old.trialEnd, firstPaidOpen + 30 * day)
        XCTAssertTrue(old.hasPro(at: now, free: false))
        XCTAssertEqual(old.remainingDays(at: now), 20)
        XCTAssertFalse(old.hasPro(at: old.trialEnd, free: false))

        var fresh = Entitlement(firstOpen: now)
        XCTAssertEqual(fresh.trialDays, 0)
        XCTAssertEqual(fresh.remainingDays(at: now - day), 0)
        XCTAssertFalse(fresh.hasPro(at: now, free: false))
        XCTAssertFalse(fresh.hasPro(at: now + day, free: false))
        let roundTrip = try JSONDecoder().decode(Entitlement.self, from: JSONEncoder().encode(fresh))
        XCTAssertEqual(roundTrip, fresh)
        fresh.purchasedPro = true
        XCTAssertTrue(fresh.hasPro(at: now, free: false))
    }

    func testRestoringOldReceiptCannotRestartItsWindow() {
        var value = Entitlement(firstOpen: now)
        let purchaseDate = now - 32 * day
        value.restoreLegacyTrial(purchasedAt: purchaseDate)
        value.restoreLegacyTrial(purchasedAt: now - day)
        XCTAssertEqual(value.trialStart, purchaseDate)
        XCTAssertEqual(value.trialEnd, purchaseDate + 30 * day)
        XCTAssertFalse(value.hasPro(at: now, free: false))
        XCTAssertEqual(value.remainingDays(at: now), 0)
    }

    func testRecentHistoryKeepsCurrentBinAndUsesCompletionDay() {
        let calendar = Calendar(identifier: .gregorian)
        let today = calendar.startOfDay(for: now)
        let cutoff = calendar.date(byAdding: .day, value: -13, to: today)!
        var bin = Bin(roomID: UUID(), number: 1)
        let old = Outing(start: cutoff - 3 * day, end: cutoff - 1)
        let justIncluded = Outing(start: cutoff - day, end: cutoff)
        let active = Outing(start: cutoff - day)
        bin.outings = [old, justIncluded, active]
        XCTAssertEqual(Rotation.recentOutings(bin, now: now, calendar: calendar), [justIncluded, active])
        XCTAssertEqual(bin.outings.count, 3)
    }

    func testSettingsCreatedBeforeEarlyRemindersStillDecode() throws {
        let json = #"{"cycleDays":7,"outCount":1,"remind":true,"reminderHour":9,"reminderMinute":0}"#
        let settings = try JSONDecoder().decode(ToySettings.self, from: Data(json.utf8))
        XCTAssertTrue(settings.remind)
        XCTAssertNil(settings.earlyReminders)
    }

    private func sample() -> ToyData {
        var data = ToyData(roomName: "Playroom")
        let room = data.currentRoom
        for n in 1...4 { data.bins.append(Bin(roomID: room, number: n)) }
        data.bins[1].outings = [Outing(start: now - 30 * day, end: now - 23 * day)]
        data.bins[2].outings = [Outing(start: now - 20 * day, end: now - 13 * day)]
        data.bins[0].outings = [Outing(start: now - 3 * day)]
        return data
    }

    func testOutAndStoredOrder() {
        let data = sample()
        XCTAssertEqual(Rotation.out(data, room: data.currentRoom).map(\.number), [1])
        XCTAssertEqual(Rotation.stored(data, room: data.currentRoom).map(\.number), [4, 2, 3])
        XCTAssertEqual(Rotation.next(data, room: data.currentRoom)?.number, 4)
    }

    func testDaysOutAndLeft() {
        let data = sample()
        let bin = data.bins[0]
        XCTAssertEqual(Rotation.dayOut(bin, now: now), 4)
        XCTAssertEqual(Rotation.daysLeft(bin, settings: data.settings, now: now), 4)
        XCTAssertEqual(Rotation.daysStored(data.bins[1], now: now), 23)
        XCTAssertNil(Rotation.daysStored(data.bins[3], now: now))
    }

    func testSwapNextClosesOldestAndOpensNext() {
        var data = sample()
        let closed = Rotation.swap(&data, room: data.currentRoom, now: now)
        XCTAssertEqual(closed, data.bins[0].id)
        XCTAssertFalse(data.bins[0].isOut)
        XCTAssertTrue(data.bins[3].isOut)
        XCTAssertEqual(data.swaps, 1)
        XCTAssertEqual(data.firstSwap, now)
    }

    func testSwapChosenAndCapacity() {
        var data = sample()
        data.settings.outCount = 2
        let closed = Rotation.swap(&data, room: data.currentRoom, bringOut: data.bins[2].id, now: now)
        XCTAssertNil(closed, "room not full: nothing goes back")
        XCTAssertEqual(Rotation.out(data, room: data.currentRoom).count, 2)
        XCTAssertEqual(data.swaps, 0)
        XCTAssertNil(Rotation.swap(&data, room: data.currentRoom, bringOut: data.bins[2].id, now: now), "already out")
    }

    func testReactionAndFavorite() {
        var data = sample()
        Rotation.swap(&data, room: data.currentRoom, now: now)
        Rotation.react(&data, bin: data.bins[0].id, .loved)
        XCTAssertEqual(data.bins[0].outings.last?.reaction, .loved)
        XCTAssertEqual(data.bins[0].lovedRate, 1)
        XCTAssertEqual(Rotation.favorite(data)?.number, 1)
        XCTAssertNil(Rotation.favorite(ToyData(roomName: "x")))
    }

    func testRoomsAreSeparate() {
        var data = sample()
        let other = Room(name: "Bedroom")
        data.rooms.append(other)
        data.bins.append(Bin(roomID: other.id, number: 1))
        XCTAssertEqual(Rotation.stored(data, room: data.currentRoom).count, 3)
        XCTAssertEqual(Rotation.next(data, room: other.id)?.roomID, other.id)
        XCTAssertEqual(Rotation.nextNumber(data, room: other.id), 2)
        XCTAssertEqual(Rotation.nextNumber(data, room: data.currentRoom), 5)
    }

    func testDueDate() {
        var data = sample()
        data.settings.reminderHour = 9
        let due = Rotation.dueDate(data, room: data.currentRoom)!
        let cal = Calendar.current
        XCTAssertEqual(cal.component(.hour, from: due), 9)
        XCTAssertEqual(Rotation.days(from: now - 3 * day, to: due), 7)
    }

    func testSetupCode() throws {
        var data = sample()
        data.settings.cycleDays = 5
        data.rooms.append(Room(name: "Bedroom"))
        let code = SetupCode.make(data)
        let p = try XCTUnwrap(SetupCode.decode("try this \(code) !"))
        XCTAssertEqual(p.cycleDays, 5)
        XCTAssertEqual(p.rooms, ["Playroom", "Bedroom"])
        var mine = ToyData(roomName: "Playroom")
        SetupCode.apply(p, to: &mine, allowRooms: false)
        XCTAssertEqual(mine.settings.cycleDays, 5)
        XCTAssertEqual(mine.rooms.count, 1)
        SetupCode.apply(p, to: &mine, allowRooms: true)
        XCTAssertEqual(mine.rooms.map(\.name), ["Playroom", "Bedroom"])
        XCTAssertNil(SetupCode.decode("TOY1:zzz"))
        XCTAssertNil(SetupCode.decode("hello"))
    }

    func testCoreReviewRequiresThreeActionsOnTwoLocalDates() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
        let firstDay = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 11, day: 23, hour: 23)))
        let nextDay = firstDay.addingTimeInterval(2 * 3600)
        let empty = try JSONDecoder().decode(CoreReviewProgress.self, from: Data("{}".utf8))
        XCTAssertFalse(empty.isEligible)
        var progress = CoreReviewProgress.recording(empty, at: firstDay, calendar: calendar)
        var twoDays = progress
        twoDays.record(at: nextDay, calendar: calendar)
        XCTAssertFalse(twoDays.isEligible)
        progress.record(at: firstDay, calendar: calendar)
        XCTAssertFalse(progress.isEligible)

        var sameDay = progress
        sameDay.record(at: firstDay, calendar: calendar)
        XCTAssertFalse(sameDay.isEligible)

        let data = try JSONEncoder().encode(progress)
        progress = try JSONDecoder().decode(CoreReviewProgress.self, from: data)
        progress.record(at: nextDay, calendar: calendar)
        XCTAssertTrue(progress.isEligible)
    }

    func testReviewAfterFourthSwap() {
        var gate = ReviewGate()
        XCTAssertFalse(gate.shouldAsk(swaps: 3))
        XCTAssertTrue(gate.shouldAsk(swaps: 4))
        XCTAssertFalse(gate.shouldAsk(swaps: 5))
    }

    func testStringsLocalized() {
        for key in ["bin.default", "home.swap.days", "reaction.loved", "widget.swap", "notify.title"] {
            XCTAssertNotEqual(L.t(key), key)
        }
    }
}
