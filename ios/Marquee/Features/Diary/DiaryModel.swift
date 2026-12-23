import Foundation
import Observation

/// The months you've looked at. Months are counted from year 0, so next month is always plus one.
@MainActor
@Observable
final class DiaryModel {
    private(set) var months: [Int: MonthModel] = [:]
    private(set) var error: String?
    @ObservationIgnored private var items: [Int: [DiaryActivityItem]] = [:]
    @ObservationIgnored private let calendar = Calendar.current

    static func index(of date: Date, _ calendar: Calendar = .current) -> Int {
        let c = calendar.dateComponents([.year, .month], from: date)
        return (c.year ?? 0) * 12 + (c.month ?? 1) - 1
    }

    func start(of month: Int) -> Date {
        calendar.date(from: DateComponents(year: month / 12, month: month % 12 + 1)) ?? .now
    }

    /// The month as it is so far; an empty one while it loads.
    func month(_ index: Int) -> MonthModel {
        months[index] ?? MonthModel(month: start(of: index), items: [], today: .now, calendar: calendar)
    }

    func isLoaded(_ month: Int) -> Bool { months[month] != nil }

    /// This month first, then the ones either side so paging never waits.
    func open(_ month: Int, force: Bool = false) async {
        for near in [month, month - 1, month + 1] { restore(near) }
        await load(month, force: force)
        async let before: Void = load(month - 1, quiet: true)
        async let after: Void = load(month + 1, quiet: true)
        _ = await (before, after)
    }

    /// Takes the row away now; brings it back if the server says no.
    func remove(_ item: DiaryActivityItem, from month: Int) async {
        let before = items[month] ?? []
        set(before.filter { $0.id != item.id }, month)
        do {
            try await DiaryService.removeLog(item)
            ResponseCache.store(items[month] ?? [], key: Self.key(month))
        } catch {
            set(before, month)
            Feedback.failed("Couldn’t remove that. Try again.")
        }
    }

    private static func key(_ month: Int) -> String { "diary.\(name(month))" }
    private static func name(_ month: Int) -> String { String(format: "%04d-%02d", month / 12, month % 12 + 1) }

    private func restore(_ month: Int) {
        guard items[month] == nil else { return }
        if UITestingFixtures.isEnabled {
            set(UITestingFixtures.emptyDiary ? [] : UITestingFixtures.diaryItems, month)
        } else if let saved = ResponseCache.load([DiaryActivityItem].self, key: Self.key(month), maxAge: .infinity) {
            set(saved, month)
        }
    }

    private func load(_ month: Int, force: Bool = false, quiet: Bool = false) async {
        let key = Self.key(month)
        guard !UITestingFixtures.isEnabled, month <= Self.index(of: .now),
              force || items[month] == nil || Freshness.shared.isStale(key) else { return }
        do {
            let fresh = try await DiaryService.activity(month: Self.name(month))
            set(fresh, month)
            Freshness.shared.markLoaded(key)
            ResponseCache.store(fresh, key: key)
            if !quiet { error = nil }
        } catch is CancellationError {
        } catch {
            if !quiet, !Task.isCancelled { self.error = error.localizedDescription }
        }
    }

    private func set(_ new: [DiaryActivityItem], _ month: Int) {
        items[month] = new
        months[month] = MonthModel(month: start(of: month), items: new, today: .now, calendar: calendar)
    }
}
