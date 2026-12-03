import Foundation
import UserNotifications

actor NotificationService {
    private let center: UNUserNotificationCenter
    private let planPrefix = "motionlog.plan."
    private let backupIdentifier = "motionlog.backup.reminder"
    private let restIdentifier = "motionlog.rest.reminder"

    init(center: UNUserNotificationCenter = .current()) {
        self.center = center
    }

    func scheduleRest(endAt:Date,requestAuthorization:Bool) async throws {
        center.removePendingNotificationRequests(withIdentifiers:[restIdentifier])
        guard endAt > Date() else{return}
        var authorization=await center.notificationSettings().authorizationStatus
        if requestAuthorization,authorization == .notDetermined {
            _=try await center.requestAuthorization(options:[.alert,.sound])
            authorization=await center.notificationSettings().authorizationStatus
        }
        guard authorization == .authorized || authorization == .provisional || authorization == .ephemeral else{return}
        let content=UNMutableNotificationContent();content.title="休息结束";content.body="可以开始下一组训练了。";content.sound = .default
        let trigger=UNTimeIntervalNotificationTrigger(timeInterval:max(1,endAt.timeIntervalSinceNow),repeats:false)
        try await center.add(UNNotificationRequest(identifier:restIdentifier,content:content,trigger:trigger))
    }

    func cancelRest() { center.removePendingNotificationRequests(withIdentifiers:[restIdentifier]) }

    func reconcile(
        plans: [PlanDTO],
        occurrences: [PendingPlanOccurrence],
        settings: AppSettingsDTO,
        requestAuthorization: Bool,
        now: Date = Date()
    ) async throws {
        var authorization = await center.notificationSettings().authorizationStatus
        if requestAuthorization, authorization == .notDetermined {
            _ = try await center.requestAuthorization(options: [.alert, .sound])
            authorization = await center.notificationSettings().authorizationStatus
        }

        let existing = await center.pendingNotificationRequests()
        let planIdentifiers = existing.map(\.identifier).filter { $0.hasPrefix(planPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: planIdentifiers)

        let isAuthorized = authorization == .authorized || authorization == .provisional || authorization == .ephemeral
        guard isAuthorized else {
            center.removePendingNotificationRequests(withIdentifiers: [backupIdentifier])
            return
        }

        let plansByID = Dictionary(uniqueKeysWithValues: plans.map { ($0.id, $0) })
        var scheduled = 0
        for occurrence in occurrences {
            guard scheduled < 30,
                  let plan = plansByID[occurrence.planId],
                  plan.reminderEnabled,
                  let notificationDate = notificationDate(for: occurrence, plan: plan),
                  notificationDate > now else { continue }

            let content = UNMutableNotificationContent()
            content.title = "训练计划"
            content.body = "\(occurrence.planTitle)将在\(timeText(hour: occurrence.localHour, minute: occurrence.localMinute))开始"
            content.sound = .default
            content.userInfo = ["planId": occurrence.planId.uuidString, "localDay": occurrence.localDay]

            let components = calendarComponents(for: notificationDate, zoneID: plan.zoneID)
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            let identifier = "\(planPrefix)\(occurrence.planId.uuidString.lowercased()).\(occurrence.localDay)"
            try await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
            scheduled += 1
        }

        try await reconcileBackupReminder(settings: settings, existing: existing, now: now)
    }

    private func reconcileBackupReminder(
        settings: AppSettingsDTO,
        existing: [UNNotificationRequest],
        now: Date
    ) async throws {
        guard settings.backupReminderDays > 0 else {
            center.removePendingNotificationRequests(withIdentifiers: [backupIdentifier])
            return
        }

        if settings.lastExportAt == nil,
           existing.contains(where: { $0.identifier == backupIdentifier }) {
            return
        }

        center.removePendingNotificationRequests(withIdentifiers: [backupIdentifier])
        let base = settings.lastExportAt ?? now
        guard let fireDate = Calendar.current.date(
            byAdding: .day,
            value: settings.backupReminderDays,
            to: base
        ) else { return }
        let effectiveDate = max(fireDate, now.addingTimeInterval(60))

        let content = UNMutableNotificationContent()
        content.title = "该备份 MotionLog 了"
        content.body = "请导出完整备份并保存到应用沙盒之外的位置。"
        content.sound = .default
        let trigger = UNCalendarNotificationTrigger(
            dateMatching: Calendar.current.dateComponents(
                [.calendar, .timeZone, .year, .month, .day, .hour, .minute, .second],
                from: effectiveDate
            ),
            repeats: false
        )
        try await center.add(UNNotificationRequest(
            identifier: backupIdentifier,
            content: content,
            trigger: trigger
        ))
    }

    private func notificationDate(for occurrence: PendingPlanOccurrence, plan: PlanDTO) -> Date? {
        guard let zone = TimeZone(identifier: plan.zoneID) else { return nil }
        let dateParts = occurrence.localDay.split(separator: "-").compactMap { Int($0) }
        guard dateParts.count == 3 else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let event = calendar.date(from: DateComponents(
            timeZone: zone,
            year: dateParts[0],
            month: dateParts[1],
            day: dateParts[2],
            hour: occurrence.localHour,
            minute: occurrence.localMinute
        ))
        return event?.addingTimeInterval(TimeInterval(-max(0, plan.leadMinutes) * 60))
    }

    private func calendarComponents(for date: Date, zoneID: String) -> DateComponents {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zoneID) ?? .current
        return calendar.dateComponents(
            [.calendar, .timeZone, .year, .month, .day, .hour, .minute, .second],
            from: date
        )
    }

    private func timeText(hour: Int, minute: Int) -> String {
        String(format: "%02d:%02d", hour, minute)
    }
}
