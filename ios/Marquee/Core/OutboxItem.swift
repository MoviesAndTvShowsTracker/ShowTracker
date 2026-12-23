import Foundation

/// One change to the diary, ready to send now or later.
struct OutboxItem: Codable, Sendable, Identifiable {
    enum Kind: Codable, Equatable, Sendable {
        /// A watch, or taking one back.
        case log(Bool)
        /// Something that's on or off, like a favourite.
        case toggle(Bool)
        case set
    }

    var id = UUID()
    let path: String
    private(set) var body: Data
    /// What it's about. Two items with the same subject can cancel out.
    let subject: String
    /// For telling you which one didn't save.
    let title: String
    let kind: Kind
    /// Gets the time you logged it if it has to wait.
    let dated: Bool
    var at = Date.now
    /// The server may have it already: only its answer was lost.
    var mayHaveArrived = false
    /// Times the server itself broke on this one.
    var breaks = 0
    /// Set aside so it doesn't hold up the rest. Never thrown away unless you say so.
    var aside: Aside?

    enum Aside: Codable, Equatable, Sendable {
        /// The server keeps breaking on it. Tried again after a while.
        case broke(Date)
        /// The server said no. Only you can try it again.
        case refused(String)
    }

    init(path: String, body: some Encodable, subject: String, title: String?, kind: Kind, dated: Bool = false) {
        self.path = path
        // These are our own plain bodies of text and numbers, which always encode.
        self.body = (try? JSONEncoder().encode(body)) ?? Data("{}".utf8)
        self.subject = subject
        self.title = title ?? "something you logged"
        self.kind = kind
        self.dated = dated
    }

    /// True when sending both would leave things as they were. A new log after a removal isn't one: it's a new watch.
    func undoes(_ earlier: OutboxItem) -> Bool {
        guard subject == earlier.subject else { return false }
        return switch (kind, earlier.kind) {
        case (.log(false), .log(true)): true
        case (.toggle(let now), .toggle(let before)): now != before
        default: false
        }
    }

    /// As it goes in the queue: stamped with when it happened, unless you picked a day.
    var stamped: OutboxItem {
        guard dated, var json = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
              json["watchedAt"] == nil, json["undated"] == nil else { return self }
        json["watchedAt"] = ISODate.string(at)
        var item = self
        item.body = (try? JSONSerialization.data(withJSONObject: json)) ?? body
        return item
    }
}
