import Foundation

enum FilmPageLogic {
    static func seenTitle(_ count: Int) -> String? {
        let words = ["three", "four", "five", "six", "seven", "eight", "nine", "ten"]
        switch count {
        case ..<1: return nil
        case 1: return "You've seen it once"
        case 2: return "You've seen it twice"
        case 3...10: return "You've seen it \(words[count - 3]) times"
        default: return "You've seen it \(count) times"
        }
    }

    /// Only a known date in the future counts.
    static func isUnreleased(_ date: String?, today: Date, calendar: Calendar) -> Bool {
        guard let date, let day = HomeFeedLogic.day(date, calendar) else { return false }
        return day > calendar.startOfDay(for: today)
    }
}
