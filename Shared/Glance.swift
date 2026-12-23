import Foundation
import GlyphVault

/// One app's live fact on the home screen, read from data the device already has (the hub's routes
/// on the iPhone, the vault's files on the Mac). Nothing here writes. `fact` is a number and a one or
/// two word unit ("3 today", "225 to review"), right-aligned on the row; `detail` is what it counts,
/// shown only on hover or to VoiceOver, never in the list (Fru: "too wordy").
public struct Glance: Equatable, Sendable {
    public var fact: String
    public var detail: String?
    public init(_ fact: String, detail: String? = nil) { self.fact = fact; self.detail = detail }
}

/// What is being timed right now, for the Now card.
public struct Running: Equatable, Sendable {
    public var project: String
    public var start: Date        // when the clock would read 0:00 (paused time already left out)
    public var today: TimeInterval // today's total before this session
}

public enum Glances {
    // MARK: Time (GET /time, or data/apps/time/sessions/*.jsonl)

    /// Seven days of hours, oldest first, ending today: the same sessions the glance is read from,
    /// totalled a day at a time. Nothing is asked of the hub that it was not already sending.
    public static func week(_ data: Data, now: Date = .now, calendar: Calendar = .current) -> [TimeInterval] {
        let sessions = TimeLog.sessions(TimeLog.events(in: data))
        let today = calendar.startOfDay(for: now)
        return (0..<7).reversed().map { back in
            guard let from = calendar.date(byAdding: .day, value: -back, to: today) else { return 0 }
            let to = calendar.date(byAdding: .day, value: 1, to: from) ?? now
            return TimeLog.totals(sessions, from: from, to: min(to, now), now: now).reduce(0) { $0 + $1.seconds }
        }
    }

    public static func time(_ data: Data, now: Date = .now, calendar: Calendar = .current) -> (glance: Glance?, running: Running?) {
        let sessions = TimeLog.sessions(TimeLog.events(in: data))
        let day = calendar.startOfDay(for: now)
        let today = TimeLog.totals(sessions, from: day, to: now, now: now).reduce(0) { $0 + $1.seconds }
        // The card is for a clock that is actually counting, so the paused ones are out before
        // the question is asked: another device may be running one while this one sits paused.
        // How long an open session stays "now" is TimeLog's answer, shared with Glyph Time.
        if let s = TimeLog.open(sessions.filter { $0.pausedSince == nil }, now: now) {
            let active = s.active(at: now)
            let name = s.project ?? "Untitled"
            return (Glance("\(hm(today)) today", detail: "\(name) running"),
                    Running(project: name, start: now.addingTimeInterval(-active), today: max(0, today - active)))
        }
        guard today >= 60 else { return (nil, nil) }
        let top = TimeLog.totals(sessions, from: day, to: now, now: now).max { $0.seconds < $1.seconds }
        return (Glance("\(hm(today)) today", detail: top.map { "Most on \($0.project)" }), nil)
    }

    /// "2h 12m", "45m": short enough for the row's right edge.
    static func hm(_ s: TimeInterval) -> String {
        let m = Int(max(0, s) / 60)
        return m < 60 ? "\(m)m" : m % 60 == 0 ? "\(m / 60)h" : "\(m / 60)h \(m % 60)m"
    }

    static func date(_ s: String) -> Date? {
        let f = ISO8601DateFormatter()
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: s)
    }
/// Glyph Arena (build/_meta/arena/policy.json): how many routes Studio is following, and
    /// what this month's duels have cost against the cap.
    public static func arena(_ policyJSON: Data) -> Glance? {
        guard let o = (try? JSONSerialization.jsonObject(with: policyJSON)) as? [String: Any] else { return nil }
        let routes = (o["routes"] as? [[String: Any]])?.count ?? 0
        guard routes > 0 else { return nil }
        var detail: String?
        if let b = o["budget"] as? [String: Any], let spent = b["spent_usd"] as? Double, let cap = b["cap_usd"] as? Double {
            detail = String(format: "$%.2f of $%.0f this month", spent, cap)
        }
        return Glance("\(routes) \(routes == 1 ? "route" : "routes")", detail: detail)
    }
}

/// Where spoken words go: a simple keyword router, the first match wins (Time, Omega, CRM, Well),
/// everything else to Jot. Returns the app's id and the link that hands it the words.
public enum Router {
    static let rules: [(app: String, words: [String])] = [
        ("time", ["remind", "reminder", "reminders", "alarm", "timer", "wake me"]),
        ("omega", ["goal", "goals", "vision", "mission", "values"]),
        ("crm", ["met", "meet", "person", "company", "contact"]),
        ("well", ["ate", "eat", "eating", "meal", "breakfast", "lunch", "dinner", "snack", "symptom", "symptoms", "stool", "poop",
                  "mood", "slept", "headache", "pain", "medicine", "pill"]),
    ]

    public static func app(for words: String) -> String {
        let said = " " + words.lowercased().map { $0.isLetter || $0 == "'" ? $0 : " " }.reduce(into: "") { $0.append($1) } + " "
        for r in rules where r.words.contains(where: { said.contains(" \($0) ") }) { return r.app }
        return "jot"
    }

    /// The app's link with the words: each app's own handler takes `text`.
    public static func link(app: String, words: String) -> URL? {
        guard let a = Family.apps.first(where: { $0.id == app }) else { return nil }
        let path = ["time": "talk", "jot": "note"][app] ?? ""
        var c = URLComponents()
        c.scheme = a.scheme
        c.host = path
        c.queryItems = [URLQueryItem(name: "text", value: words)]
        return c.url
    }
}
