import EventKit
import Foundation

/// Strictly opt-in Calendar-aware "Charge Before Meeting" nudge.
/// NEVER requests EventKit permission on launch — only when the user explicitly toggles `vb.calendarNudgeEnabled` ON.
/// Zero extra timers: piggybacks lazily on existing adaptive polling ticks (~10 min cache).
final class CalendarNudgeManager: ObservableObject {
    @Published private(set) var authorizationStatus: EKAuthorizationStatus = EKEventStore.authorizationStatus(for: .event)

    private var eventStore: EKEventStore?
    private var lastCheckDate: Date = .distantPast
    private var nudgedEventIDs = Set<String>()
    private let notchHUD: NotchHUDController

    init(notchHUD: NotchHUDController) {
        self.notchHUD = notchHUD
    }

    func requestAccessAndEnable(completion: @escaping (Bool) -> Void) {
        let store = eventStore ?? EKEventStore()
        self.eventStore = store
        if #available(macOS 14.0, *) {
            store.requestFullAccessToEvents { [weak self] granted, _ in
                DispatchQueue.main.async {
                    self?.authorizationStatus = EKEventStore.authorizationStatus(for: .event)
                    completion(granted)
                }
            }
        }
    }

    func evaluate(snapshot: BatterySnapshot, settings: AppSettings) {
        guard settings.calendarNudgeEnabled,
              snapshot.hasBattery,
              !snapshot.isPluggedIn,
              snapshot.percent <= settings.calendarNudgeBatteryThreshold else {
            return
        }

        let status = EKEventStore.authorizationStatus(for: .event)
        guard status == .fullAccess else { return }

        let now = Date()
        guard now.timeIntervalSince(lastCheckDate) >= 600 else { return } // 10 min lazy check
        lastCheckDate = now

        let store = eventStore ?? EKEventStore()
        self.eventStore = store
        let lead = TimeInterval(max(10, settings.calendarNudgeLeadMinutes) * 60)
        let pred = store.predicateForEvents(withStart: now, end: now.addingTimeInterval(lead), calendars: nil)
        let events = store.events(matching: pred)
            .filter { !$0.isAllDay && $0.startDate > now }
            .sorted { $0.startDate < $1.startDate }

        guard let next = events.first else { return }
        let eid = next.eventIdentifier ?? "\(next.title ?? "evt")-\(Int(next.startDate.timeIntervalSince1970))"
        guard !nudgedEventIDs.contains(eid) else { return }
        nudgedEventIDs.insert(eid)

        let minsUntil = max(1, Int((next.startDate.timeIntervalSince(now) / 60.0).rounded()))
        let title = (next.title ?? "Meeting").trimmingCharacters(in: .whitespacesAndNewlines)
        notchHUD.show(.alert(
            id: "vb.cal.\(eid)",
            title: "Charge Before Meeting",
            subtitle: "\(title) in \(minsUntil)m · \(snapshot.percent)% — plug in now",
            pillText: "\(snapshot.percent)%",
            icon: "calendar.badge.clock",
            accent: .orange,
            duration: 5.0
        ))
    }
}
