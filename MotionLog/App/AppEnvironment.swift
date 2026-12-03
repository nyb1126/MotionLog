import Foundation
import Observation
import SwiftData

@MainActor @Observable
final class AppBootstrap {
    private(set) var environment: AppEnvironment?
    private(set) var errorMessage: String?
    private(set) var isLoading = false

    init() { load() }

    func load() {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let isUITesting = ProcessInfo.processInfo.arguments.contains("-ui-testing-reset-store")
            let schema = Schema(versionedSchema: MotionLogSchemaV1.self)
            let configuration = ModelConfiguration(
                "MotionLog",
                schema: schema,
                isStoredInMemoryOnly: isUITesting,
                cloudKitDatabase: .none
            )
            let container = try ModelContainer(
                for: schema,
                migrationPlan: MotionLogMigrationPlan.self,
                configurations: [configuration]
            )
            let environment = try AppEnvironment(container: container)
            self.environment = environment
            self.errorMessage = nil
        } catch {
            self.environment = nil
            self.errorMessage = "无法打开本地数据库。MotionLog 没有清除任何数据。请重试；如果问题持续，请先保留应用数据并导出诊断信息。\n\n\(error.localizedDescription)"
        }
    }
}

@MainActor @Observable
final class AppEnvironment {
    let container: ModelContainer
    let repository: WorkoutRepository
    let supportingRepository:SupportingRepository
    let notificationService = NotificationService()
    private(set) var workouts: [WorkoutSummary] = []
    private(set) var exercises: [ExerciseDTO] = []
    private(set) var activeSession: ActiveSessionSnapshot?
    private(set) var settings=AppSettingsDTO(appearance:"system",defaultPoolLengthM:25,defaultRestSec:90,autoRestEnabled:true,backupReminderDays:7,lastExportAt:nil)
    var lastError: String?

    init(container: ModelContainer) throws {
        self.container = container
        self.repository = WorkoutRepository(container: container)
        self.supportingRepository=SupportingRepository(container:container)
        try repository.prepareStore()
        try refresh()
    }

    func refresh(search: String = "", filter: SportType? = nil, includeDrafts: Bool = true) throws {
        workouts = try repository.fetch(filter: filter, includeDrafts: includeDrafts, search: search)
        exercises = try repository.exercises()
        activeSession = try repository.activeSession()
        settings = try supportingRepository.settings()
    }

    func save(_ draft: WorkoutDraft) throws {
        _ = try repository.save(draft)
        try refresh()
    }

    func delete(_ id: UUID) throws {
        try repository.delete(id: id)
        try refresh()
    }

    func startTimer(_ draft:WorkoutDraft) throws { activeSession=try repository.startTimer(draft); try refresh() }
    func pauseTimer() throws { activeSession=try repository.pauseTimer() }
    func resumeTimer() throws { activeSession=try repository.resumeTimer() }
    func resolveClockRollback(continueRunning:Bool) throws { activeSession=try repository.resolveClockRollback(continueRunning:continueRunning) }
    func beginRest(seconds:Int) throws { activeSession=try repository.beginRest(seconds:seconds);if let endAt=activeSession?.restEndAt{Task{try? await notificationService.scheduleRest(endAt:endAt,requestAuthorization:true)}} }
    func endRest() throws { activeSession=try repository.endRest();Task{await notificationService.cancelRest()} }
    func finishTimer() throws -> WorkoutDraft { let draft=try repository.finishTimer();Task{await notificationService.cancelRest()};try refresh();return draft }
    func saveSettings(_ value:AppSettingsDTO)throws{try supportingRepository.saveSettings(value);settings=value}
    func newDraft(type:SportType)->WorkoutDraft{var draft=WorkoutDraft(type:type);draft.poolLengthM=settings.defaultPoolLengthM;return draft}

    func reconcileNotifications(requestAuthorization: Bool = false) async {
        do {
            let plans = try supportingRepository.plans().filter { !$0.archived }
            let occurrences = try supportingRepository.pendingPlanOccurrences()
            try await notificationService.reconcile(
                plans: plans,
                occurrences: occurrences,
                settings: settings,
                requestAuthorization: requestAuthorization
            )
        } catch {
            lastError = "通知对账失败：\(error.localizedDescription)"
        }
    }

    var completedWorkouts: [WorkoutSummary] { workouts.filter { $0.status == .completed } }
    var drafts: [WorkoutSummary] { workouts.filter { $0.status != .completed } }
}
