import SwiftUI
import Charts
import UniformTypeIdentifiers

struct SettingsView: View {
    @Bindable var environment: AppEnvironment

    var body: some View {
        List {
            Section("训练管理") {
                NavigationLink { BodyListView(environment:environment) } label:{Label("身体记录",systemImage:"figure")}
                NavigationLink { GoalListView(environment:environment) } label:{Label("目标",systemImage:"target")}
                NavigationLink { PlanListView(environment:environment) } label:{Label("训练计划",systemImage:"calendar.badge.clock")}
                NavigationLink { CourseListView(environment:environment) } label:{Label("学泳课程",systemImage:"graduationcap")}
                NavigationLink { ExerciseLibraryView(environment:environment) } label:{Label("动作库",systemImage:"dumbbell")}
                NavigationLink { TemplateListView(environment:environment) } label:{Label("训练模板",systemImage:"square.on.square")}
                NavigationLink { DataManagementView(environment:environment) } label:{Label("数据管理",systemImage:"externaldrive")}
            }
            Section("数据概览") {
                LabeledContent("已完成训练", value:"\(environment.completedWorkouts.count) 条")
                LabeledContent("未完成草稿", value:"\(environment.drafts.count) 条")
                LabeledContent("动作库", value:"\(environment.exercises.count) 个")
            }
            Section("默认设置") {
                NavigationLink { PreferencesView(environment:environment) } label:{Label("偏好设置",systemImage:"slider.horizontal.3")}
                LabeledContent("单位", value:"公制")
                LabeledContent("每周起始日", value:"周一")
            }
            Section("隐私") {
                Label("全部数据仅保存在本机", systemImage:"lock.shield")
                Text("MotionLog 不要求账号，不包含广告、遥测或网络后端；系统文件选择器仅在你主动备份或恢复时使用。")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("版本") { LabeledContent("MotionLog", value:"1.0.0 (1)"); LabeledContent("数据结构", value:"Schema V1") }
        }
        .navigationTitle("我的")
    }
}

private struct BodyListView:View {
    @Bindable var environment:AppEnvironment;@State private var items:[BodyMetricDTO]=[];@State private var trend:[BodyMetricDTO]=[];@State private var adding=false;@State private var editing:BodyMetricDTO?;@State private var error:String?
    var body:some View { List { if items.isEmpty{ContentUnavailableView("没有身体记录",systemImage:"figure",description:Text("记录真实测量值，不推测未测量指标。"))} else { Chart(trend){item in LineMark(x:.value("日期",item.measuredAt),y:.value("值",item.value)).foregroundStyle(by:.value("指标",bodyName(item.kind)))}.frame(height:220);Text("趋势同日只取最后一次测量；历史保留全部条目。 ").font(.caption).foregroundStyle(.secondary);ForEach(items){item in Button{editing=item}label:{LabeledContent("\(bodyName(item.kind)) · \(item.measuredAt.formatted(date:.abbreviated,time:.shortened))",value:"\(item.value.formatted()) \(bodyUnit(item.kind))")}.buttonStyle(.plain).swipeActions{Button("删除",role:.destructive){perform{try environment.supportingRepository.deleteBodyMetric(item.id)}}}} } }.navigationTitle("身体记录").toolbar{Button("新增",systemImage:"plus"){adding=true}}.sheet(isPresented:$adding,onDismiss:load){NavigationStack{BodyEditorView(environment:environment)}}.sheet(item:$editing,onDismiss:load){item in NavigationStack{BodyEditorView(environment:environment,item:item)}}.task{load()}.alert("操作失败",isPresented:Binding(get:{error != nil},set:{if !$0{error=nil}})){Button("好",role:.cancel){}}message:{Text(error ?? "未知错误")} }
    private func load(){do{items=try environment.supportingRepository.bodyMetrics();trend=try environment.supportingRepository.bodyTrend()}catch{self.error=error.localizedDescription}}
    private func perform(_ work: () throws -> Void) { do { try work(); load() } catch { self.error = error.localizedDescription } }
}

private struct BodyEditorView:View {
    @Environment(\.dismiss) private var dismiss;@Bindable var environment:AppEnvironment;private let id:UUID;private let isEditing:Bool;@State private var kind:BodyMetricKind;@State private var value:Double;@State private var date:Date;@State private var note:String;@State private var error:String?
    init(environment:AppEnvironment,item:BodyMetricDTO?=nil){self.environment=environment;id=item?.id ?? UUID();isEditing=item != nil;_kind=State(initialValue:item?.kind ?? .weight);_value=State(initialValue:item?.value ?? 0);_date=State(initialValue:item?.measuredAt ?? Date());_note=State(initialValue:item?.note ?? "")}
    var body:some View{Form{Picker("指标",selection:$kind){ForEach(BodyMetricKind.allCases,id:\.self){Text(bodyName($0)).tag($0)}};TextField("测量值",value:$value,format:.number).keyboardType(.decimalPad);DatePicker("测量时间",selection:$date,in:...Date());TextField("备注（可选）",text:$note)}.navigationTitle(isEditing ? "修改身体记录":"新增身体记录").toolbar{ToolbarItem(placement:.cancellationAction){Button("取消"){dismiss()}};ToolbarItem(placement:.confirmationAction){Button("保存"){do{try environment.supportingRepository.saveBodyMetric(id:id,kind:kind,value:value,measuredAt:date,note:note);dismiss()}catch{self.error=error.localizedDescription}}}}.alert("无法保存",isPresented:Binding(get:{error != nil},set:{if !$0{error=nil}})){Button("返回修改",role:.cancel){}}message:{Text(error ?? "未知错误")}}
}

private struct GoalListView:View {
    @Bindable var environment:AppEnvironment;@State private var items:[GoalDTO]=[];@State private var adding=false;@State private var error:String?
    var body:some View{List{if items.isEmpty{ContentUnavailableView("没有目标",systemImage:"target",description:Text("可设置每周或每月次数、时长及游泳距离目标。"))}else{ForEach(items){item in VStack(alignment:.leading){Text(goalName(item.metric)).font(.headline);Text("\(item.period == .week ? "每周":"每月") · \(item.targetValue.formatted()) \(goalUnit(item.metric))").foregroundStyle(.secondary)}.swipeActions{Button("删除",role:.destructive){perform{try environment.supportingRepository.deleteGoal(item.id)}}}}}}.navigationTitle("目标").toolbar{Button("新增",systemImage:"plus"){adding=true}}.sheet(isPresented:$adding,onDismiss:load){NavigationStack{GoalEditorView(environment:environment)}}.task{load()}.alert("操作失败",isPresented:Binding(get:{error != nil},set:{if !$0{error=nil}})){Button("好",role:.cancel){}}message:{Text(error ?? "未知错误")}}
    private func load(){do{items=try environment.supportingRepository.goals()}catch{self.error=error.localizedDescription}};private func perform(_ work: () throws -> Void){do{try work();load()}catch{self.error=error.localizedDescription}}
}

private struct GoalEditorView:View {
    @Environment(\.dismiss)private var dismiss;@Bindable var environment:AppEnvironment;@State private var metric=GoalMetric.sessions;@State private var sport:SportType?;@State private var period=GoalPeriod.week;@State private var target=1.0;@State private var start=Date();@State private var note="";@State private var error:String?
    var body:some View{Form{Picker("指标",selection:$metric){Text("训练次数").tag(GoalMetric.sessions);Text("训练时长").tag(GoalMetric.duration);Text("游泳距离").tag(GoalMetric.swimDistance)};Picker("运动",selection:$sport){Text("全部").tag(SportType?.none);ForEach(SportType.allCases){Text($0.title).tag(Optional($0))}};Picker("周期",selection:$period){Text("每周").tag(GoalPeriod.week);Text("每月").tag(GoalPeriod.month)};TextField("目标值（时长使用秒，距离使用米）",value:$target,format:.number).keyboardType(.decimalPad);DatePicker("开始日期",selection:$start,displayedComponents:.date);TextField("备注（可选）",text:$note)}.navigationTitle("新增目标").toolbar{ToolbarItem(placement:.cancellationAction){Button("取消"){dismiss()}};ToolbarItem(placement:.confirmationAction){Button("保存"){do{try environment.supportingRepository.saveGoal(metric:metric,sportType:sport,period:period,targetValue:target,startDay:dayString(start),endDay:nil,note:note);dismiss()}catch{self.error=error.localizedDescription}}}}.alert("无法保存",isPresented:Binding(get:{error != nil},set:{if !$0{error=nil}})){Button("返回修改",role:.cancel){}}message:{Text(error ?? "未知错误")}}
}

private struct CourseListView:View {
    @Bindable var environment:AppEnvironment;@State private var items:[CoursePackDTO]=[];@State private var adding=false;@State private var error:String?
    var body:some View{List{if items.isEmpty{ContentUnavailableView("没有课程包",systemImage:"graduationcap",description:Text("添加实际购买或赠送的游泳课时。"))}else{ForEach(items){item in VStack(alignment:.leading,spacing:4){Text(item.name).font(.headline);Text("总计 \(item.total) · 已用 \(item.used) · 剩余 \(item.remaining)").foregroundStyle(item.remaining < 0 ? Color.red:Color.secondary);if let price=item.priceFen{Text("总价 ¥\(Double(price)/100,format:.number.precision(.fractionLength(2)))").font(.caption)}}.swipeActions{Button("归档"){perform{try environment.supportingRepository.archiveCoursePack(item.id)}}}}}}.navigationTitle("学泳课程").toolbar{Button("新增",systemImage:"plus"){adding=true}}.sheet(isPresented:$adding,onDismiss:load){NavigationStack{CourseEditorView(environment:environment)}}.task{load()}.alert("操作失败",isPresented:Binding(get:{error != nil},set:{if !$0{error=nil}})){Button("好",role:.cancel){}}message:{Text(error ?? "未知错误")}}
    private func load(){do{items=try environment.supportingRepository.coursePacks().filter{!$0.archived}}catch{self.error=error.localizedDescription}};private func perform(_ work: () throws -> Void){do{try work();load()}catch{self.error=error.localizedDescription}}
}

private struct CourseEditorView:View {
    @Environment(\.dismiss)private var dismiss;@Bindable var environment:AppEnvironment;@State private var name="";@State private var purchased=0;@State private var bonus=0;@State private var prior=0;@State private var date=Date();@State private var priceYuan:Double?;@State private var note="";@State private var error:String?
    var body:some View{Form{TextField("课程包名称",text:$name);Stepper("购买：\(purchased) 节",value:$purchased,in:0...10000);Stepper("赠送：\(bonus) 节",value:$bonus,in:0...10000);Stepper("历史已用：\(prior) 节",value:$prior,in:0...max(0,purchased+bonus));DatePicker("购买日期",selection:$date,displayedComponents:.date);OptionalCoursePriceField(value:$priceYuan);TextField("备注（可选）",text:$note)}.navigationTitle("新增课程包").toolbar{ToolbarItem(placement:.cancellationAction){Button("取消"){dismiss()}};ToolbarItem(placement:.confirmationAction){Button("保存"){do{try environment.supportingRepository.saveCoursePack(name:name,purchased:purchased,bonus:bonus,priorUsed:prior,purchasedAt:date,priceFen:priceYuan.map{Int(($0*100).rounded())},note:note);dismiss()}catch{self.error=error.localizedDescription}}}}.alert("无法保存",isPresented:Binding(get:{error != nil},set:{if !$0{error=nil}})){Button("返回修改",role:.cancel){}}message:{Text(error ?? "未知错误")}}
}

private struct PlanListView: View {
    @Bindable var environment: AppEnvironment
    @State private var items: [PlanDTO] = []
    @State private var pending: [PendingPlanOccurrence] = []
    @State private var adding = false
    @State private var error: String?

    var body: some View {
        List {
            if !pending.isEmpty {
                Section("未来 30 天待完成") {
                    ForEach(pending) { occurrence in
                        let candidates = eligibleWorkouts(for: occurrence)
                        VStack(alignment: .leading) {
                            Text(occurrence.planTitle)
                                .font(.headline)
                            Text("\(occurrence.localDay) · \(timeText(hour: occurrence.localHour, minute: occurrence.localMinute))")
                                .foregroundStyle(.secondary)
                            Menu("关联当天记录") {
                                if candidates.isEmpty {
                                    Text("当天没有可关联记录")
                                } else {
                                    ForEach(candidates) { candidate in
                                        Button(candidate.title) {
                                            perform {
                                                try environment.supportingRepository.completePlan(
                                                    planId: occurrence.planId,
                                                    localDay: occurrence.localDay,
                                                    workoutId: candidate.id
                                                )
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        .swipeActions {
                            Button("跳过") {
                                perform {
                                    try environment.supportingRepository.markPlanSkipped(
                                        planId: occurrence.planId,
                                        localDay: occurrence.localDay
                                    )
                                }
                            }
                        }
                    }
                }
            }

            if items.isEmpty {
                ContentUnavailableView(
                    "没有训练计划",
                    systemImage: "calendar.badge.clock",
                    description: Text("添加一次性或每周重复的真实计划。")
                )
            } else {
                Section("计划") {
                    ForEach(items) { item in
                        VStack(alignment: .leading) {
                            Text(item.title)
                                .font(.headline)
                            Text(planSchedule(item))
                                .foregroundStyle(.secondary)
                        }
                        .swipeActions {
                            Button("删除", role: .destructive) {
                                perform {
                                    try environment.supportingRepository.deletePlan(item.id)
                                }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("训练计划")
        .toolbar {
            Button("新增", systemImage: "plus") {
                adding = true
            }
        }
        .sheet(isPresented: $adding, onDismiss: load) {
            NavigationStack {
                PlanEditorView(environment: environment)
            }
        }
        .task {
            load()
        }
        .alert(
            "操作失败",
            isPresented: Binding(
                get: { error != nil },
                set: { if !$0 { error = nil } }
            )
        ) {
            Button("好", role: .cancel) {}
        } message: {
            Text(error ?? "未知错误")
        }
    }

    private func load() {
        do {
            items = try environment.supportingRepository.plans().filter { !$0.archived }
            pending = try environment.supportingRepository.pendingPlanOccurrences()
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func eligibleWorkouts(for occurrence: PendingPlanOccurrence) -> [PlanWorkoutCandidate] {
        (try? environment.supportingRepository.eligibleWorkouts(
            planId: occurrence.planId,
            localDay: occurrence.localDay
        )) ?? []
    }

    private func perform(_ work: () throws -> Void) {
        do {
            try work()
            load()
            Task { await environment.reconcileNotifications() }
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func planSchedule(_ plan: PlanDTO) -> String {
        let weekdayNames = ["一", "二", "三", "四", "五", "六", "日"]
        let validNames = plan.weekdays.compactMap { day in
            weekdayNames.indices.contains(day - 1) ? weekdayNames[day - 1] : nil
        }
        let days = validNames.isEmpty ? "一次性" : validNames.joined(separator: "、")
        return "\(plan.type.title) · \(days) · \(timeText(hour: plan.localHour, minute: plan.localMinute))"
    }

    private func timeText(hour: Int, minute: Int) -> String {
        String(format: "%02d:%02d", hour, minute)
    }
}

private struct PlanEditorView:View {
    @Environment(\.dismiss)private var dismiss;@Bindable var environment:AppEnvironment;@State private var title="";@State private var type=SportType.swim;@State private var start=Date();@State private var time=Date();@State private var weekdays:Set<Int>=[];@State private var reminder=false;@State private var lead=30;@State private var note="";@State private var error:String?
    var body:some View{Form{TextField("计划标题",text:$title);Picker("运动",selection:$type){ForEach(SportType.allCases){Text($0.title).tag($0)}};DatePicker("开始日期",selection:$start,displayedComponents:.date);DatePicker("时间",selection:$time,displayedComponents:.hourAndMinute);Section("每周重复（不选则仅一次）"){HStack{ForEach(1...7,id:\.self){day in Button(["一","二","三","四","五","六","日"][day-1]){if weekdays.contains(day){weekdays.remove(day)}else{weekdays.insert(day)}}.buttonStyle(.borderedProminent).tint(weekdays.contains(day) ? MotionTheme.brand:.gray)}}};Toggle("本地提醒",isOn:$reminder);if reminder{Stepper("提前 \(lead) 分钟",value:$lead,in:0...1440)};TextField("备注（可选）",text:$note)}.navigationTitle("新增计划").toolbar{ToolbarItem(placement:.cancellationAction){Button("取消"){dismiss()}};ToolbarItem(placement:.confirmationAction){Button("保存"){let parts=Calendar.current.dateComponents([.hour,.minute],from:time);do{try environment.supportingRepository.savePlan(title:title,type:type,startDay:dayString(start),endDay:nil,hour:parts.hour ?? 0,minute:parts.minute ?? 0,weekdays:Array(weekdays),reminderEnabled:reminder,leadMinutes:lead,note:note);Task{await environment.reconcileNotifications(requestAuthorization:reminder)};dismiss()}catch{self.error=error.localizedDescription}}}}.alert("无法保存",isPresented:Binding(get:{error != nil},set:{if !$0{error=nil}})){Button("返回修改",role:.cancel){}}message:{Text(error ?? "未知错误")}}
}

private struct ExerciseLibraryView:View {
    @Bindable var environment:AppEnvironment;@State private var adding=false;@State private var error:String?;@State private var search=""
    private var filtered:[ExerciseDTO]{environment.exercises.filter{search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) || $0.muscle.localizedCaseInsensitiveContains(search) || $0.equipment.localizedCaseInsensitiveContains(search)}}
    var body:some View{List{if filtered.isEmpty{ContentUnavailableView.search(text:search)}else{ForEach(Dictionary(grouping:filtered,by:\.muscle).keys.sorted(),id:\.self){muscle in Section(muscle){ForEach(filtered.filter{$0.muscle == muscle}){exercise in HStack{VStack(alignment:.leading){Text(exercise.name);Text("\(exercise.equipment) · \(exercise.metricMode.rawValue)").font(.caption).foregroundStyle(.secondary)};Spacer();if exercise.isBuiltin{Text("内置").font(.caption).foregroundStyle(.secondary)}}.swipeActions{if !exercise.isBuiltin{Button("归档"){perform{try environment.supportingRepository.archiveExercise(exercise.id)}}}}}}}}}.navigationTitle("动作库").searchable(text:$search,prompt:"搜索动作、肌群或器械").toolbar{Button("自定义",systemImage:"plus"){adding=true}}.sheet(isPresented:$adding,onDismiss:{try? environment.refresh()}){NavigationStack{ExerciseEditorView(environment:environment)}}.alert("操作失败",isPresented:Binding(get:{error != nil},set:{if !$0{error=nil}})){Button("好",role:.cancel){}}message:{Text(error ?? "未知错误")}}
    private func perform(_ work: () throws -> Void){do{try work();try environment.refresh()}catch{self.error=error.localizedDescription}}
}

private struct TemplateListView: View {
    @Bindable var environment: AppEnvironment
    @State private var items: [WorkoutTemplateDTO] = []
    @State private var selectedDraft: WorkoutDraft?
    @State private var error: String?

    var body: some View {
        List {
            if items.isEmpty {
                ContentUnavailableView(
                    "没有训练模板",
                    systemImage: "square.on.square",
                    description: Text("在任意训练编辑页保存当前结构，即可在这里重复使用。")
                )
            } else {
                ForEach(items) { item in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(item.name).font(.headline)
                        Text(item.type.title).foregroundStyle(.secondary)
                        Button("用此模板新建草稿") { use(item) }
                            .buttonStyle(.bordered)
                    }
                    .swipeActions {
                        Button("归档") { archive(item) }
                    }
                }
            }
        }
        .navigationTitle("训练模板")
        .task { load() }
        .sheet(item: $selectedDraft, onDismiss: load) { draft in
            NavigationStack {
                WorkoutEditorView(environment: environment, draft: draft)
            }
        }
        .alert("操作失败", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("好", role: .cancel) {}
        } message: {
            Text(error ?? "未知错误")
        }
    }

    private func load() {
        do { items = try environment.supportingRepository.templates() }
        catch { self.error = error.localizedDescription }
    }

    private func use(_ item: WorkoutTemplateDTO) {
        do { selectedDraft = try environment.supportingRepository.draftFromTemplate(item.id) }
        catch { self.error = error.localizedDescription }
    }

    private func archive(_ item: WorkoutTemplateDTO) {
        do { try environment.supportingRepository.archiveTemplate(item.id); load() }
        catch { self.error = error.localizedDescription }
    }
}

private struct ExerciseEditorView:View {
    @Environment(\.dismiss)private var dismiss;@Bindable var environment:AppEnvironment;@State private var name="";@State private var muscle="";@State private var equipment="";@State private var mode=StrengthMetricMode.weighted;@State private var error:String?
    var body:some View{Form{TextField("动作名称",text:$name);TextField("主要肌群",text:$muscle);TextField("器械",text:$equipment);Picker("计量方式",selection:$mode){ForEach(StrengthMetricMode.allCases,id:\.self){Text($0.rawValue).tag($0)}}}.navigationTitle("自定义动作").toolbar{ToolbarItem(placement:.cancellationAction){Button("取消"){dismiss()}};ToolbarItem(placement:.confirmationAction){Button("保存"){do{try environment.supportingRepository.createExercise(name:name,muscle:muscle,equipment:equipment,mode:mode);try environment.refresh();dismiss()}catch{self.error=error.localizedDescription}}}}.alert("无法保存",isPresented:Binding(get:{error != nil},set:{if !$0{error=nil}})){Button("返回修改",role:.cancel){}}message:{Text(error ?? "未知错误")}}
}

private struct PreferencesView:View {
    @Bindable var environment:AppEnvironment;@State private var settings=AppSettingsDTO(appearance:"system",defaultPoolLengthM:25,defaultRestSec:90,autoRestEnabled:true,backupReminderDays:7,lastExportAt:nil);@State private var saved=false;@State private var error:String?
    var body:some View{Form{Picker("外观",selection:$settings.appearance){Text("跟随系统").tag("system");Text("浅色").tag("light");Text("深色").tag("dark")};TextField("默认泳池长度（米）",value:$settings.defaultPoolLengthM,format:.number).keyboardType(.decimalPad);Stepper("默认休息：\(settings.defaultRestSec) 秒",value:$settings.defaultRestSec,in:0...3600,step:5);Toggle("自动开始组间休息",isOn:$settings.autoRestEnabled);Stepper("备份提醒：\(settings.backupReminderDays == 0 ? "关闭":"\(settings.backupReminderDays) 天")",value:$settings.backupReminderDays,in:0...365)}.navigationTitle("偏好设置").toolbar{Button("保存"){do{try environment.saveSettings(settings);Task{await environment.reconcileNotifications(requestAuthorization:settings.backupReminderDays > 0)};saved=true}catch{self.error=error.localizedDescription}}}.task{settings=environment.settings}.alert("已保存",isPresented:$saved){Button("好",role:.cancel){}}.alert("无法保存",isPresented:Binding(get:{error != nil},set:{if !$0{error=nil}})){Button("返回修改",role:.cancel){}}message:{Text(error ?? "未知错误")}}
}

private struct DataManagementView:View {
    @Bindable var environment:AppEnvironment
    @State private var backupURL:URL?;@State private var csvURL:URL?;@State private var isWorking=false;@State private var encrypt=false;@State private var password="";@State private var confirmPassword="";@State private var importPassword="";@State private var isImporting=false;@State private var pendingPayload:BackupPayload?;@State private var preview:BackupImportPreview?;@State private var confirmReplace=false;@State private var error:String?
    private var backupType:UTType{UTType(filenameExtension:"motionlog") ?? .data}

    var body:some View{
        List{
            Section("完整备份"){
                Text("备份包含全部训练、身体、目标、课程、模板、计划与设置。请把文件保存到 App 外部；卸载 App 会删除沙盒内数据。")
                Toggle("使用密码加密",isOn:$encrypt)
                if encrypt{SecureField("密码（至少 8 位）",text:$password);SecureField("确认密码",text:$confirmPassword)}
                Button{exportBackup()}label:{Label("生成完整备份",systemImage:"externaldrive.badge.plus")}.disabled(isWorking)
                if let backupURL{ShareLink(item:backupURL){Label("分享 \(backupURL.lastPathComponent)",systemImage:"square.and.arrow.up")}}
                if let last=environment.settings.lastExportAt{LabeledContent("最近成功备份",value:last.formatted(date:.abbreviated,time:.shortened))}
            }
            Section("恢复"){
                Text("先预览再导入。默认合并并保留本地冲突；覆盖恢复会替换备份范围内的数据。")
                SecureField("备份密码（未加密则留空）",text:$importPassword)
                Button{isImporting=true}label:{Label("选择 .motionlog 文件",systemImage:"doc.badge.arrow.up")}.disabled(isWorking)
                if let preview{
                    Text("训练 \(preview.incomingWorkouts) 条 · 新增 \(preview.newRecords) · 相同 \(preview.identicalRecords) · 冲突 \(preview.conflictingRecords)")
                    Button("合并并保留本地"){restore(.mergeKeepLocal)}.disabled(isWorking)
                    Button("覆盖恢复",role:.destructive){confirmReplace=true}.disabled(isWorking)
                }
            }
            Section("CSV 分析导出"){
                Text("导出已完成训练、游泳分组、力量组和身体指标。CSV 采用 UTF-8 BOM、CRLF 和公式注入防护；此文件不能用于恢复。")
                Button{exportCSV()}label:{Label("生成 CSV 压缩包",systemImage:"tablecells")}.disabled(isWorking)
                if let csvURL{ShareLink(item:csvURL){Label("分享 \(csvURL.lastPathComponent)",systemImage:"square.and.arrow.up")}}
            }
            if isWorking{ProgressView("正在处理…")}
        }
        .navigationTitle("数据管理")
        .fileImporter(isPresented:$isImporting,allowedContentTypes:[backupType]){selectImport($0)}
        .confirmationDialog("覆盖恢复会用备份替换现有数据",isPresented:$confirmReplace,titleVisibility:.visible){Button("确认覆盖",role:.destructive){restore(.replaceAll)};Button("取消",role:.cancel){}}
        .onDisappear{if let backupURL{try? FileManager.default.removeItem(at:backupURL)};if let csvURL{try? FileManager.default.removeItem(at:csvURL)}}
        .alert("数据操作失败",isPresented:Binding(get:{error != nil},set:{if !$0{error=nil}})){Button("好",role:.cancel){}}message:{Text(error ?? "未知错误")}
    }

    private func exportBackup(){
        guard !encrypt || (password.count >= 8 && password == confirmPassword)else{error="密码至少 8 位，且两次输入必须一致。";return}
        isWorking=true
        do{let payload=try BackupService.capture(container:environment.container);let selectedPassword=encrypt ? password:nil;Task{do{let url=try await Task.detached(priority:.userInitiated){try BackupService.export(payload:payload,password:selectedPassword)}.value;backupURL=url;var settings=environment.settings;settings.lastExportAt=Date();try environment.saveSettings(settings);await environment.reconcileNotifications()}catch{self.error=error.localizedDescription};isWorking=false}}catch{self.error=error.localizedDescription;isWorking=false}
    }
    private func selectImport(_ result:Result<URL,Error>){
        do{let url=try result.get();let selectedPassword=importPassword.isEmpty ? nil:importPassword;isWorking=true;Task{let scoped=url.startAccessingSecurityScopedResource();defer{if scoped{url.stopAccessingSecurityScopedResource()}};do{let decoded=try await Task.detached(priority:.userInitiated){try BackupService.decode(url:url,password:selectedPassword)}.value;pendingPayload=decoded.1;preview=try BackupService.preview(container:environment.container,payload:decoded.1)}catch{self.error=error.localizedDescription;pendingPayload=nil;preview=nil};isWorking=false}}catch{self.error=error.localizedDescription;pendingPayload=nil;preview=nil}
    }
    private func restore(_ mode:BackupImportMode){guard let pendingPayload else{return};isWorking=true;do{try BackupService.restore(container:environment.container,payload:pendingPayload,mode:mode,importSettings:mode == .replaceAll);try environment.refresh();preview=nil;self.pendingPayload=nil;Task{await environment.reconcileNotifications()}}catch{self.error=error.localizedDescription};isWorking=false}
    private func exportCSV(){isWorking=true;let workouts:[WorkoutDraft];let body:[BodyMetricDTO];do{workouts=try environment.repository.exportDrafts();body=try environment.supportingRepository.bodyMetrics()}catch{self.error=error.localizedDescription;isWorking=false;return};Task{do{let url=try await Task.detached(priority:.userInitiated){try CSVExporter.export(workouts:workouts,bodyMetrics:body)}.value;csvURL=url}catch{self.error=error.localizedDescription};isWorking=false}}
}

private struct OptionalCoursePriceField:View{ @Binding var value:Double?;@State private var text="";init(value:Binding<Double?>){_value=value;_text=State(initialValue:value.wrappedValue.map { String($0) } ?? "")};var body:some View{TextField("总价（元，可选）",text:$text).keyboardType(.decimalPad).onChange(of:text){_,new in value=new.isEmpty ? nil:Double(new)}} }
private func bodyName(_ kind:BodyMetricKind)->String{switch kind{case .weight:"体重";case .bodyFat:"体脂率";case .chest:"胸围";case .waist:"腰围";case .hip:"臀围"}}
private func bodyUnit(_ kind:BodyMetricKind)->String{switch kind{case .weight:"kg";case .bodyFat:"%";default:"cm"}}
private func goalName(_ metric:GoalMetric)->String{switch metric{case .sessions:"训练次数";case .duration:"训练时长";case .swimDistance:"游泳距离"}}
private func goalUnit(_ metric:GoalMetric)->String{switch metric{case .sessions:"次";case .duration:"秒";case .swimDistance:"米"}}
private func dayString(_ date:Date)->String{let formatter=DateFormatter();formatter.calendar=Calendar(identifier:.gregorian);formatter.locale=Locale(identifier:"en_US_POSIX");formatter.dateFormat="yyyy-MM-dd";return formatter.string(from:date)}
