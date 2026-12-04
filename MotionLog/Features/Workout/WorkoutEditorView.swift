import SwiftUI

struct WorkoutEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var environment: AppEnvironment
    @State private var draft: WorkoutDraft
    @State private var endTime: Date
    @State private var selectedExerciseID: UUID?
    @State private var previousPerformance: StrengthPerformanceDTO?
    @State private var errorMessage: String?
    @State private var isSaving = false
    @State private var templateName = ""
    @State private var isNamingTemplate = false
    @State private var templateSaved = false
    @State private var pendingSwimMode: SwimMode?
    @State private var swimModeUndo: SwimModeBackup?

    init(environment: AppEnvironment, draft: WorkoutDraft) {
        self.environment = environment
        _draft = State(initialValue: draft)
        _endTime = State(initialValue: draft.endAt ?? draft.startAt.addingTimeInterval(TimeInterval(max(0,draft.durationSec))))
        _selectedExerciseID = State(initialValue: environment.exercises.first?.id)
    }

    var body: some View {
        Form {
            Section("基本信息") {
                TextField("标题（可选）", text: $draft.title)
                DatePicker("开始时间", selection: $draft.startAt, in: ...Date())
                    .onChange(of:draft.startAt){oldValue,newValue in
                        if endTime <= oldValue.addingTimeInterval(1) || endTime < newValue { endTime=newValue }
                    }
                DatePicker("结束时间",selection:$endTime,in:draft.startAt...Date())
                LabeledContent("运动时长（自动计算）",value:calculatedDurationSec.durationText)
                TextField("场馆（可选）", text: $draft.venue)
                Stepper("主观强度（RPE）：\(draft.rpe.map { String($0) } ?? "未填写")", value: optionalInt($draft.rpe, defaultValue: 5), in: 1...10)
                Text("1 表示非常轻松，10 表示达到极限。").font(.footnote).foregroundStyle(.secondary)
            }

            switch draft.type {
            case .swim: swimSection
            case .strength: strengthSection
            case .cardio: cardioSection
            }

            Section("备注") { TextEditor(text: $draft.note).frame(minHeight: 100) }

            Section("模板") {
                Button {
                    templateName = draft.title.isEmpty ? "\(draft.type.title)模板" : draft.title
                    isNamingTemplate = true
                } label: {
                    Label("保存当前训练结构为模板", systemImage: "square.on.square")
                }
            }

            Section {
                Button { save(completed: true) } label: { Label("保存完成记录", systemImage: "checkmark.circle.fill").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("save-completed-workout")
                    .disabled(isSaving)
                Button("保存为草稿") { save(completed: false) }
                    .frame(maxWidth: .infinity)
                    .disabled(isSaving)
                if draft.status == .draft {
                    Button { startTimer() } label: { Label("开始实时训练",systemImage:"timer").frame(maxWidth:.infinity) }
                        .disabled(isSaving || environment.activeSession != nil)
                }
            }
        }
        .navigationTitle("新增\(draft.type.title)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
        .interactiveDismissDisabled(isSaving)
        .alert("无法保存", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) { Button("返回修改", role: .cancel) {} } message: { Text(errorMessage ?? "未知错误") }
        .alert("模板名称", isPresented: $isNamingTemplate) {
            TextField("模板名称", text: $templateName)
            Button("取消", role: .cancel) {}
            Button("保存") { saveTemplate() }
        } message: {
            Text("只保存训练结构和计划值，不保存完成状态、实测结果或课程关联。")
        }
        .alert("模板已保存", isPresented: $templateSaved) {
            Button("好", role: .cancel) {}
        }
        .confirmationDialog("切换记录模式会替换当前模式的数据",isPresented:Binding(get:{pendingSwimMode != nil},set:{if !$0{pendingSwimMode=nil}}),titleVisibility:.visible){
            Button("确认替换",role:.destructive){if let mode=pendingSwimMode{applySwimMode(mode)};pendingSwimMode=nil}
            Button("取消",role:.cancel){pendingSwimMode=nil}
        } message:{Text("切换后可在保存或离开前撤销。")}
    }

    @ViewBuilder private var swimSection: some View {
        Section("游泳方式") {
            Picker("水域", selection: $draft.waterType) { Text("泳池").tag(WaterType.pool); Text("公开水域").tag(WaterType.openWater) }
                .pickerStyle(.segmented)
            if draft.waterType == .pool { OptionalDoubleField("泳池长度（米）", value: $draft.poolLengthM) }
            Picker("记录模式", selection: Binding(get:{draft.swimMode},set:requestSwimMode)) { Text("快速总量").tag(SwimMode.quick); Text("详细分组").tag(SwimMode.sets) }
                .pickerStyle(.segmented)
            if swimModeUndo != nil { Button("撤销上次模式切换",systemImage:"arrow.uturn.backward"){undoSwimModeChange()} }
        }
        if draft.swimMode == .quick {
            Section("快速总量") {
                OptionalDoubleField("总距离（米）", value: $draft.quickDistanceM)
                Toggle("明确无辅助器材", isOn: Binding(get: { draft.quickEquipment == [] }, set: { draft.quickEquipment = $0 ? [] : nil; if !$0 { draft.quickLongestM = nil } }))
                if draft.quickEquipment == [] { OptionalDoubleField("最长无辅助连续距离（米）", value: $draft.quickLongestM) }
            }
        } else {
            Section("分组") {
                ForEach($draft.swimSets) { $set in
                    VStack(alignment: .leading, spacing: 8) {
                        Picker("泳姿", selection: $set.stroke) { ForEach(SwimStroke.allCases, id: \.self) { Text(strokeName($0)).tag($0) } }
                        Picker("练习", selection: $set.drill) { ForEach(SwimDrill.allCases, id: \.self) { Text(drillName($0)).tag($0) } }
                        Stepper("计划/完成：\(set.plannedRepeats) / \(set.completedRepeats)", value: $set.plannedRepeats, in: 1...1000)
                        Stepper("完成次数：\(set.completedRepeats)", value: $set.completedRepeats, in: 0...set.plannedRepeats)
                        TextField("单次距离（米）", value: $set.repDistanceM, format: .number).keyboardType(.decimalPad)
                        OptionalDoubleField("实际距离（可选）", value: $set.actualDistanceM)
                        OptionalIntField("游进时间（秒，可选）", value: $set.movingSec)
                        Toggle("明确无辅助器材", isOn: Binding(get: { set.equipment == [] }, set: { set.equipment = $0 ? [] : nil; if !$0 { set.longestContinuousM = nil } }))
                        if set.equipment == [], set.drill == .full { OptionalDoubleField("最长连续距离（米）", value: $set.longestContinuousM) }
                    }
                    .padding(.vertical, 6)
                }
                .onDelete { draft.swimSets.remove(atOffsets: $0) }
                Button { draft.swimSets.append(SwimSetDraft()) } label: { Label("添加分组", systemImage: "plus") }
            }
        }
        Section("学习记录") {
            Text("请按 1～5 分评价本次技术表现：1 表示需要重点练习，5 表示表现很好。评分为个人主观记录，不代表次数。")
                .font(.footnote).foregroundStyle(.secondary)
            TextField("教练建议（可选）", text: $draft.coachNote, axis: .vertical)
            ScorePicker(title: "换气", value: $draft.breathingScore)
            ScorePicker(title: "打腿", value: $draft.kickScore)
            ScorePicker(title: "划水", value: $draft.strokeScore)
        }
    }

    @ViewBuilder private var strengthSection: some View {
        Section("添加动作") {
            Picker("动作", selection: $selectedExerciseID) {
                ForEach(environment.exercises) { exercise in Text("\(exercise.name) · \(exercise.muscle)").tag(Optional(exercise.id)) }
            }
            if let previousPerformance {
                LabeledContent("上次成绩", value: performanceText(previousPerformance))
                Text(previousPerformance.performedAt.formatted(date: .abbreviated, time: .omitted))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Button { addStrengthSet() } label: { Label("添加一组", systemImage: "plus") }
                .disabled(selectedExerciseID == nil)
        }
        .task { loadPreviousPerformance() }
        .onChange(of: selectedExerciseID) { _, _ in loadPreviousPerformance() }
        Section("训练组") {
            ForEach($draft.strengthSets) { $set in
                VStack(alignment: .leading, spacing: 8) {
                    HStack { Text(set.exerciseName).font(.headline); Spacer(); Toggle("完成", isOn: $set.completed).labelsHidden() }
                    Picker("组类型", selection: $set.kind) { Text("热身").tag(StrengthSetKind.warmup); Text("工作").tag(StrengthSetKind.work); Text("递减").tag(StrengthSetKind.drop); Text("力竭").tag(StrengthSetKind.failure) }
                    switch set.metricMode {
                    case .weighted: OptionalDoubleField("重量（kg）", value: $set.weightKg); OptionalIntField("次数", value: $set.reps)
                    case .bodyweight: OptionalIntField("次数", value: $set.reps); OptionalDoubleField("额外负重（kg，可选）", value: $set.weightKg)
                    case .timed: OptionalIntField("时长（秒）", value: $set.durationSec)
                    case .distance: OptionalDoubleField("距离（米）", value: $set.distanceM); OptionalDoubleField("负重（kg，可选）", value: $set.weightKg)
                    }
                }
                .padding(.vertical, 6)
            }
            .onDelete { draft.strengthSets.remove(atOffsets: $0) }
            if draft.strengthSets.isEmpty { Text("选择动作并添加训练组。").foregroundStyle(.secondary) }
        }
    }

    @ViewBuilder private var cardioSection: some View {
        Section("运动类型") {
            Picker("类型", selection: $draft.cardioSubtype) { ForEach(CardioSubtype.allCases, id: \.self) { Text(cardioName($0)).tag($0) } }
            if draft.cardioSubtype == .other { TextField("运动名称", text: $draft.cardioCustomName) }
            Picker("场地", selection: $draft.locationType) { Text("未知").tag(LocationType.unknown); Text("室内").tag(LocationType.indoor); Text("室外").tag(LocationType.outdoor) }
            if [.run, .walk, .cycle].contains(draft.cardioSubtype) { OptionalDoubleField("距离（米）", value: $draft.cardioDistanceM) }
            if draft.cardioSubtype == .rope { OptionalIntField("次数", value: $draft.cardioCount) }
            OptionalIntField("平均心率（bpm，可选）", value: $draft.avgHeartRate)
            OptionalDoubleField("能量（kcal，可选）", value: $draft.energyKcal)
        }
    }

    private func addStrengthSet() {
        guard let id = selectedExerciseID, let exercise = environment.exercises.first(where: { $0.id == id }) else { return }
        draft.strengthSets.append(StrengthSetDraft(exerciseId: exercise.id, exerciseName: exercise.name, metricMode: exercise.metricMode, restSec: environment.settings.autoRestEnabled ? environment.settings.defaultRestSec : nil))
    }

    private func requestSwimMode(_ mode:SwimMode) {
        guard mode != draft.swimMode else{return}
        let hasCurrentData = draft.swimMode == .quick
            ? (draft.quickDistanceM != nil || draft.quickLongestM != nil || draft.quickEquipment != nil)
            : !draft.swimSets.isEmpty
        if hasCurrentData { pendingSwimMode=mode } else { applySwimMode(mode) }
    }

    private func applySwimMode(_ mode:SwimMode) {
        swimModeUndo=SwimModeBackup(mode:draft.swimMode,quickDistanceM:draft.quickDistanceM,quickLongestM:draft.quickLongestM,quickEquipment:draft.quickEquipment,sets:draft.swimSets)
        draft.swimMode=mode
        if mode == .quick { draft.swimSets=[] }
        else { draft.quickDistanceM=nil;draft.quickLongestM=nil;draft.quickEquipment=nil }
    }

    private func undoSwimModeChange() {
        guard let backup=swimModeUndo else{return}
        draft.swimMode=backup.mode;draft.quickDistanceM=backup.quickDistanceM;draft.quickLongestM=backup.quickLongestM;draft.quickEquipment=backup.quickEquipment;draft.swimSets=backup.sets
        swimModeUndo=nil
    }

    private func loadPreviousPerformance() {
        guard let selectedExerciseID else { previousPerformance = nil; return }
        do { previousPerformance = try environment.repository.latestStrengthPerformance(exerciseId: selectedExerciseID, excluding: draft.id) }
        catch { errorMessage = error.localizedDescription }
    }

    private func performanceText(_ value: StrengthPerformanceDTO) -> String {
        var parts: [String] = []
        if let weight = value.weightKg { parts.append("\(weight.formatted()) kg") }
        if let reps = value.reps { parts.append("\(reps) 次") }
        if let seconds = value.durationSec { parts.append("\(seconds) 秒") }
        if let distance = value.distanceM { parts.append("\(distance.formatted()) 米") }
        return parts.isEmpty ? "已完成" : parts.joined(separator: " × ")
    }

    private func save(completed: Bool) {
        isSaving = true
        defer { isSaving = false }
        draft.durationSec = calculatedDurationSec
        draft.movingSec = calculatedDurationSec > 0 ? calculatedDurationSec : nil
        draft.status = completed ? .completed : .draft
        draft.endAt = completed ? endTime : nil
        do { try environment.save(draft); dismiss() } catch { errorMessage = error.localizedDescription }
    }

    private var calculatedDurationSec:Int { WorkoutValidator.durationSeconds(from:draft.startAt,to:endTime) }

    private func startTimer() {
        isSaving=true; defer{isSaving=false}
        do { try environment.startTimer(draft); dismiss() } catch { errorMessage=error.localizedDescription }
    }

    private func saveTemplate() {
        do {
            try environment.supportingRepository.saveTemplate(name: templateName, note: draft.note, from: draft)
            templateSaved = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct SwimModeBackup {
    let mode:SwimMode
    let quickDistanceM:Double?
    let quickLongestM:Double?
    let quickEquipment:[SwimEquipment]?
    let sets:[SwimSetDraft]
}

private struct OptionalDoubleField: View {
    let title: String; @Binding var value: Double?; @State private var text: String
    init(_ title: String, value: Binding<Double?>) { self.title=title; _value=value; _text=State(initialValue:value.wrappedValue.map { String($0) } ?? "") }
    var body: some View { TextField(title, text:$text).keyboardType(.decimalPad).onChange(of:text) { _, new in value = new.isEmpty ? nil : Double(new.replacingOccurrences(of:",", with:".")) } }
}

private struct OptionalIntField: View {
    let title: String; @Binding var value: Int?; @State private var text: String
    init(_ title: String, value: Binding<Int?>) { self.title=title; _value=value; _text=State(initialValue:value.wrappedValue.map { String($0) } ?? "") }
    var body: some View { TextField(title, text:$text).keyboardType(.numberPad).onChange(of:text) { _, new in value = new.isEmpty ? nil : Int(new) } }
}

private struct ScorePicker: View {
    let title: String; @Binding var value: Int?
    var body: some View { Picker(title, selection:$value) { Text("未填写").tag(Int?.none); ForEach(1...5,id:\.self) { Text("\($0)").tag(Optional($0)) } } }
}

private func optionalInt(_ binding: Binding<Int?>, defaultValue: Int) -> Binding<Int> { Binding(get:{binding.wrappedValue ?? defaultValue}, set:{binding.wrappedValue=$0}) }
private func strokeName(_ value: SwimStroke) -> String { [SwimStroke.freestyle:"自由泳",.breaststroke:"蛙泳",.backstroke:"仰泳",.butterfly:"蝶泳",.mixed:"混合",.other:"其他"][value]! }
private func drillName(_ value: SwimDrill) -> String { [SwimDrill.full:"完整泳姿",.kick:"打腿",.singleArm:"单臂",.pull:"划手",.technique:"技术练习",.other:"其他"][value]! }
private func cardioName(_ value: CardioSubtype) -> String { [CardioSubtype.run:"跑步",.walk:"步行",.cycle:"骑行",.rope:"跳绳",.yoga:"瑜伽",.stretch:"拉伸",.ball:"球类",.other:"其他"][value]! }
