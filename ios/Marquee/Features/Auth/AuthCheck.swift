import Foundation

/// What to say when signing in doesn't work.
enum AuthCheck {
    static func looksLikeEmail(_ text: String) -> Bool {
        text.trimmingCharacters(in: .whitespaces).wholeMatch(of: /[^\s@]+@[^\s@]+\.[^\s@.]+/) != nil
    }

    static func isTaken(_ error: Error) -> Bool {
        if case .server(let message, 400) = error as? APIError { return message.contains("already") }
        return false
    }

    static func words(for error: Error, isNew: Bool) -> String {
        if isTaken(error) { return "This email already has an account." }
        switch error as? APIError {
        case .unauthorized, .server(_, 401): return isNew ? "That didn't work. Try again." : "That password doesn't match this email."
        case .transport(let cause) where (cause as? URLError)?.code == .timedOut: return "Marquee is slow to answer. Try again in a moment."
        case .transport: return "No connection. Try again when you're back online."
        case .server(_, 500...): return "Something went wrong on our side. Try again in a minute."
        default: return error.localizedDescription
        }
    }
}
