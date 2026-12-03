import SwiftUI

struct HomeView: View {
    @Bindable var environment: AppEnvironment
    @State private var addingType: SportType?
    @State private var editorDraft: WorkoutDraft?
    @State private var errorMessage: String?
    @State private var goals: [GoalDTO] = []
    @State private var goalDrafts: [WorkoutDraft] = []

    private var weekWorkouts: [WorkoutSummary] {
        let calendar = Calendar(identifier: .iso8601)
        let interval = calendar.dateInterval(of: .weekOfYear, for: Date())
        return environment.completedWorkouts.filter { interval?.contains($0.startAt) == true }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                if environment.activeSession != nil {
                    NavigationLink { ActiveSessionView(environment:environment) } label: {
                        Label("继续正在进行的训练",systemImage:"timer").frame(maxWidth:.infinity,alignment:.leading)
                    }.buttonStyle(.borderedProminent)
                } else if let draft=environment.drafts.first {
                    Button {
                        do { editorDraft=try environment.repository.fetchDraft(id:draft.id) } catch { errorMessage=error.localizedDescription }
                    } label: { Label("继续未完成的\(draft.type.title)记录",systemImage:"arrow.clockwise.circle.fill").frame(maxWidth:.infinity,alignment:.leading) }
                    .buttonStyle(.borderedProminent)
                }

                HStack(spacing: 12) {
                    MetricCard(title: "本周训练") { Text("\(weekWorkouts.count) 次").font(.title.bold()) }
                    MetricCard(title: "本周时长") { Text(weekWorkouts.reduce(0) { $0 + $1.durationSec }.durationText).font(.title3.bold()) }
                }

                if !activeGoals.isEmpty {
                    Text("目标进度").font(.title2.bold())
                    ForEach(activeGoals) { goal in
                        let progress = MetricCalculator.goalProgress(goal: goal, drafts: goalDrafts)
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(goalTitle(goal)).font(.headline)
                                Spacer()
                                Text("\(progress.formatted()) / \(goal.targetValue.formatted()) \(goalUnit(goal))")
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                            ProgressView(value: min(progress, goal.targetValue), total: max(goal.targetValue, 1))
                                .tint(MotionTheme.brand)
                        }
                        .padding(12)
                        .background(.background, in: RoundedRectangle(cornerRadius: 14))
                    }
                }

                Text("快速新增").font(.title2.bold())
                HStack(spacing: 10) {
                    ForEach(SportType.allCases) { type in
                        Button { addingType = type } label: {
                            VStack(spacing: 8) {
                                Image(systemName: type.symbol).font(.title2)
                                Text(type.title).font(.subheadline)
                            }
                            .frame(maxWidth: .infinity, minHeight: 72)
                        }
                        .buttonStyle(.bordered)
                        .tint(MotionTheme.color(for: type))
                        .accessibilityLabel("新增\(type.title)记录")
                    }
                }

                Text("最近记录").font(.title2.bold())
                if environment.completedWorkouts.isEmpty {
                    ContentUnavailableView("还没有运动记录", systemImage: "figure.run.circle", description: Text("选择上方运动类型，保存第一条真实记录。"))
                        .frame(minHeight: 220)
                } else {
                    ForEach(environment.completedWorkouts.prefix(5)) { workout in
                        NavigationLink { WorkoutDetailView(environment: environment, workoutID: workout.id) } label: { WorkoutSummaryRow(workout: workout) }
                            .buttonStyle(.plain)
                    }
                }
            }
            .padding(16)
        }
        .background(Color(uiColor: .secondarySystemBackground))
        .navigationTitle("今日")
        .sheet(item: $addingType) { type in
            NavigationStack { WorkoutEditorView(environment: environment, draft: environment.newDraft(type:type)) }
        }
        .sheet(item:$editorDraft){draft in NavigationStack{WorkoutEditorView(environment:environment,draft:draft)}}
        .task { loadGoals() }
        .alert("无法读取草稿",isPresented:Binding(get:{errorMessage != nil},set:{if !$0{errorMessage=nil}})){Button("好",role:.cancel){}}message:{Text(errorMessage ?? "未知错误")}
    }

    private var activeGoals: [GoalDTO] {
        let today = dayString(Date())
        return goals.filter { $0.enabled && $0.startDay <= today && ($0.endDay == nil || today <= $0.endDay!) }
    }

    private func loadGoals() {
        do {
            goals = try environment.supportingRepository.goals()
            goalDrafts = try environment.repository.exportDrafts()
        }
        catch { errorMessage = error.localizedDescription }
    }

    private func goalTitle(_ goal: GoalDTO) -> String {
        let period = goal.period == .week ? "每周" : "每月"
        let sport = goal.sportType?.title ?? "全部运动"
        switch goal.metric {
        case .sessions: return "\(period) · \(sport)次数"
        case .duration: return "\(period) · \(sport)时长"
        case .swimDistance: return "\(period) · 游泳距离"
        }
    }

    private func goalUnit(_ goal: GoalDTO) -> String {
        switch goal.metric { case .sessions: "次"; case .duration: "秒"; case .swimDistance: "米" }
    }

    private func dayString(_ date: Date) -> String {
        let formatter = DateFormatter(); formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX"); formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}

struct ActiveSessionView:View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var environment:AppEnvironment
    @State private var reviewDraft:WorkoutDraft?
    @State private var errorMessage:String?
    @State private var confirmFinish=false
    @State private var showClockRollback=false
    @ScaledMetric(relativeTo:.largeTitle) private var timerFontSize=54

    var body:some View {
        VStack(spacing:24) {
            if let session=environment.activeSession {
                Image(systemName:session.type.symbol).font(.system(size:56)).foregroundStyle(MotionTheme.color(for:session.type))
                TimelineView(.periodic(from:.now,by:1)) { context in
                    VStack(spacing:8){
                        Text(timeText(session.elapsed(at:context.date))).font(.system(size:timerFontSize,weight:.semibold,design:.rounded)).minimumScaleFactor(0.55).lineLimit(1).monospacedDigit().accessibilityLabel("已训练 \(session.elapsed(at:context.date)) 秒")
                        if session.restEndAt != nil { Text("休息 \(session.restRemaining(at:context.date)) 秒").font(.title2.monospacedDigit()).foregroundStyle(MotionTheme.brand).accessibilityLabel("休息剩余 \(session.restRemaining(at:context.date)) 秒") }
                    }
                }
                Text(session.status == .paused ? "已暂停" : "训练中").foregroundStyle(.secondary)
                HStack(spacing:16) {
                    if session.status == .paused { Button { action{try environment.resumeTimer()} } label:{Label("继续",systemImage:"play.fill")}.buttonStyle(.borderedProminent) }
                    else { Button { action{try environment.pauseTimer()} } label:{Label("暂停",systemImage:"pause.fill")}.buttonStyle(.borderedProminent) }
                    Button(role:.destructive){confirmFinish=true}label:{Label("结束",systemImage:"stop.fill")}.buttonStyle(.bordered)
                }
                if session.restEndAt == nil,session.status == .active { Button{action{try environment.beginRest(seconds:environment.settings.defaultRestSec)}}label:{Label("开始休息 \(environment.settings.defaultRestSec) 秒",systemImage:"hourglass")}.buttonStyle(.bordered).disabled(environment.settings.defaultRestSec <= 0) }
                else if session.restEndAt != nil { Button{action{try environment.endRest()}}label:{Label("结束休息",systemImage:"xmark.circle")}.buttonStyle(.bordered) }
            } else { ContentUnavailableView("没有进行中的训练",systemImage:"timer") }
            Spacer()
        }.padding(24).navigationTitle("实时训练").navigationBarTitleDisplayMode(.inline)
        .task {
            while !Task.isCancelled {
                if environment.activeSession?.hasClockRollback(at:Date()) == true { showClockRollback=true }
                if let restEndAt=environment.activeSession?.restEndAt,restEndAt <= Date(){try? environment.endRest()}
                try? await Task.sleep(for:.seconds(1))
            }
        }
        .confirmationDialog("结束后将进入确认页",isPresented:$confirmFinish,titleVisibility:.visible){Button("结束并确认"){action{reviewDraft=try environment.finishTimer()}};Button("取消",role:.cancel){}}
        .alert("检测到设备时间回拨",isPresented:$showClockRollback){
            Button("按当前时间继续"){action{try environment.resolveClockRollback(continueRunning:true)}}
            Button("安全暂停"){action{try environment.resolveClockRollback(continueRunning:false)}}
        } message:{Text("当前时间早于计时开始时间。已累计时长不会改变，请选择重新建立计时基准或暂停。")}
        .sheet(item:$reviewDraft,onDismiss:{try? environment.refresh()}){draft in NavigationStack{WorkoutEditorView(environment:environment,draft:draft)}}
        .alert("计时操作失败",isPresented:Binding(get:{errorMessage != nil},set:{if !$0{errorMessage=nil}})){Button("好",role:.cancel){}}message:{Text(errorMessage ?? "未知错误")}
    }
    private func action(_ operation: () throws -> Void) { do { try operation() } catch { errorMessage = error.localizedDescription } }
    private func timeText(_ seconds:Int)->String{String(format:"%02d:%02d:%02d",seconds/3600,(seconds%3600)/60,seconds%60)}
}

struct WorkoutSummaryRow: View {
    let workout: WorkoutSummary
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: workout.type.symbol)
                .foregroundStyle(MotionTheme.color(for: workout.type))
                .frame(width: 36, height: 36)
                .background(MotionTheme.color(for: workout.type).opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 3) {
                Text(workout.title).font(.headline)
                Text(workout.startAt.formatted(date: .abbreviated, time: .shortened)).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 3) {
                Text(workout.durationSec.durationText).font(.subheadline)
                if let distance = workout.distanceM { Text(distance.distanceText).font(.caption).foregroundStyle(.secondary) }
            }
        }
        .padding(14)
        .background(.background, in: RoundedRectangle(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}
