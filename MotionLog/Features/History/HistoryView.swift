import SwiftUI

struct HistoryView: View {
    @Bindable var environment: AppEnvironment
    @State private var search = ""
    @State private var filter: SportType?
    @State private var dateFilterEnabled = false
    @State private var selectedDate = Date()
    @State private var addingType: SportType?
    @State private var deletionTarget: WorkoutSummary?
    @State private var errorMessage: String?

    private var records: [WorkoutSummary] {
        environment.completedWorkouts.filter { record in
            (filter == nil || record.type == filter) &&
            (!dateFilterEnabled || Calendar.current.isDate(record.startAt, inSameDayAs: selectedDate)) &&
            (search.isEmpty || record.title.localizedCaseInsensitiveContains(search) || (record.venue ?? "").localizedCaseInsensitiveContains(search) || record.note.localizedCaseInsensitiveContains(search))
        }
    }

    private var drafts: [WorkoutSummary] {
        environment.drafts.filter { record in
            (filter == nil || record.type == filter) &&
            (!dateFilterEnabled || Calendar.current.isDate(record.startAt, inSameDayAs: selectedDate)) &&
            (search.isEmpty || record.title.localizedCaseInsensitiveContains(search) || (record.venue ?? "").localizedCaseInsensitiveContains(search) || record.note.localizedCaseInsensitiveContains(search))
        }
    }

    var body: some View {
        List {
            Section("筛选") {
                Picker("运动类型", selection: $filter) {
                    Text("全部").tag(SportType?.none)
                    ForEach(SportType.allCases) { Text($0.title).tag(Optional($0)) }
                }
                .pickerStyle(.segmented)
                Toggle("按日期筛选", isOn: $dateFilterEnabled)
                if dateFilterEnabled {
                    DatePicker("选择日期", selection: $selectedDate, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                    Button("清除日期筛选") { dateFilterEnabled = false }
                }
            }

            if records.isEmpty && drafts.isEmpty {
                ContentUnavailableView.search(text: search)
            }
            if !drafts.isEmpty {
                Section("草稿") {
                    ForEach(drafts) { workout in
                        NavigationLink { WorkoutDetailView(environment: environment, workoutID: workout.id) } label: { WorkoutSummaryRow(workout: workout) }
                            .swipeActions { Button(role: .destructive) { deletionTarget = workout } label: { Label("删除", systemImage: "trash") } }
                    }
                }
            }
            if !records.isEmpty {
                Section("已完成") {
                ForEach(records) { workout in
                    NavigationLink { WorkoutDetailView(environment: environment, workoutID: workout.id) } label: { WorkoutSummaryRow(workout: workout) }
                        .swipeActions {
                            Button(role: .destructive) { deletionTarget = workout } label: { Label("删除", systemImage: "trash") }
                        }
                }
                }
            }
        }
        .navigationTitle("记录")
        .searchable(text: $search, prompt: "搜索标题、场馆或备注")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu { ForEach(SportType.allCases) { type in Button { addingType = type } label: { Label(type.title, systemImage: type.symbol) } } } label: { Label("新增记录", systemImage: "plus") }
            }
        }
        .sheet(item: $addingType) { type in NavigationStack { WorkoutEditorView(environment: environment, draft: environment.newDraft(type:type)) } }
        .confirmationDialog("确认删除这条记录？", isPresented: Binding(get: { deletionTarget != nil }, set: { if !$0 { deletionTarget = nil } }), titleVisibility: .visible) {
            Button("删除", role: .destructive) {
                guard let id = deletionTarget?.id else { return }
                do { try environment.delete(id) } catch { errorMessage = error.localizedDescription }
                deletionTarget = nil
            }
            Button("取消", role: .cancel) { deletionTarget = nil }
        }
        .alert("操作失败", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) { Button("好", role: .cancel) {} } message: { Text(errorMessage ?? "未知错误") }
    }
}

struct WorkoutDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var environment: AppEnvironment
    let workoutID: UUID
    @State private var draft: WorkoutDraft?
    @State private var editDraft: WorkoutDraft?
    @State private var errorMessage: String?
    @State private var confirmDelete = false

    var body: some View {
        Group {
            if let draft {
                List {
                    Section("概览") {
                        LabeledContent("运动", value: draft.type.title)
                        LabeledContent("开始", value: draft.startAt.formatted(date:.long, time:.shortened))
                        LabeledContent("总时长", value:draft.durationSec.durationText)
                        if let moving=draft.movingSec { LabeledContent("运动时长", value:moving.durationText) }
                        if !draft.venue.isEmpty { LabeledContent("场馆", value:draft.venue) }
                        if let rpe=draft.rpe { LabeledContent("RPE", value:"\(rpe)") }
                    }
                    sportDetails(draft)
                    if draft.type == .swim && draft.status == .completed { CourseAssociationSection(environment:environment,workoutID:workoutID) }
                    if !draft.note.isEmpty { Section("备注") { Text(draft.note) } }
                }
            } else {
                ProgressView("读取记录…")
            }
        }
        .navigationTitle(draft?.title.isEmpty == false ? draft!.title : (draft?.type.title ?? "训练详情"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement:.topBarTrailing) {
                Button("复制", systemImage:"doc.on.doc") { if let draft { editDraft = copied(draft) } }.disabled(draft == nil)
                Menu {
                    Button("编辑", systemImage:"pencil") { editDraft=draft }
                    Button("删除", systemImage:"trash", role:.destructive) { confirmDelete=true }
                } label: { Label("更多操作", systemImage:"ellipsis.circle") }
            }
        }
        .task { load() }
        .sheet(item:$editDraft, onDismiss:load) { item in NavigationStack { WorkoutEditorView(environment:environment, draft:item) } }
        .confirmationDialog("删除后无法撤销", isPresented:$confirmDelete, titleVisibility:.visible) {
            Button("删除记录", role:.destructive) { do { try environment.delete(workoutID); dismiss() } catch { errorMessage=error.localizedDescription } }
            Button("取消", role:.cancel) {}
        }
        .alert("操作失败", isPresented:Binding(get:{errorMessage != nil},set:{if !$0{errorMessage=nil}})) { Button("好",role:.cancel){} } message:{Text(errorMessage ?? "未知错误")}
    }

    @ViewBuilder private func sportDetails(_ item:WorkoutDraft) -> some View {
        switch item.type {
        case .swim:
            let metrics=MetricCalculator.swim(draft:item)
            Section("游泳") {
                LabeledContent("总距离",value:metrics.distanceM.distanceText)
                LabeledContent("配速",value:metrics.paceSecPer100M.map{paceText($0)} ?? "—")
                LabeledContent("配对覆盖",value:metrics.pairedDistanceM > 0 ? metrics.pairedDistanceM.distanceText : "—")
                LabeledContent("最长无辅助",value:metrics.longestUnassistedM?.distanceText ?? "—")
                if item.swimMode == .sets { ForEach(Array(item.swimSets.enumerated()),id:\.element.id) { index,set in Text("第 \(index+1) 组 · \(set.completedRepeats)×\(set.repDistanceM.formatted())m · \(set.effectiveDistanceM.formatted())m") } }
            }
        case .strength:
            let metrics=MetricCalculator.strength(sets:item.strengthSets)
            Section("力量") {
                LabeledContent("已完成组",value:"\(metrics.completedSetCount)")
                LabeledContent("工作量",value:"\(metrics.workVolumeKg.formatted()) kg")
                LabeledContent("热身量",value:"\(metrics.warmupVolumeKg.formatted()) kg")
                LabeledContent("最大重量",value:metrics.maxWeightKg.map{"\($0.formatted()) kg"} ?? "—")
                ForEach(item.strengthSets) { set in Text("\(set.exerciseName) · \(setDescription(set))") }
            }
        case .cardio:
            let metrics=MetricCalculator.cardio(subtype:item.cardioSubtype,distanceM:item.cardioDistanceM,count:item.cardioCount,movingSec:item.movingSec)
            Section("有氧") {
                if let distance=item.cardioDistanceM { LabeledContent("距离",value:distance.distanceText) }
                if let pace=metrics.paceSecPerKm { LabeledContent("配速",value:paceTextPerKM(pace)) }
                if let speed=metrics.speedKmPerHour { LabeledContent("速度",value:String(format:"%.1f km/h",speed)) }
                if let rate=metrics.countPerMinute { LabeledContent("频率",value:String(format:"%.0f 次/分钟",rate)) }
            }
        }
    }

    private func load() { do { draft=try environment.repository.fetchDraft(id:workoutID) } catch { errorMessage=error.localizedDescription } }
    private func copied(_ source:WorkoutDraft) -> WorkoutDraft {
        var copy = source
        copy.id = UUID()
        copy.status = .draft
        copy.startAt = Date()
        copy.endAt = nil
        copy.source = .manual
        copy.swimSets=copy.swimSets.map{var set=$0;set.id=UUID();set.completedRepeats=0;set.actualDistanceM=nil;set.movingSec=nil;set.longestContinuousM=nil;return set}
        copy.strengthSets=copy.strengthSets.map{var set=$0;set.id=UUID();set.completed=false;return set}
        return copy
    }
    private func paceText(_ seconds:Double)->String { let value=Int(seconds.rounded()); return String(format:"%d:%02d/100m",value/60,value%60) }
    private func paceTextPerKM(_ seconds:Double)->String { let value=Int(seconds.rounded()); return String(format:"%d:%02d/km",value/60,value%60) }
    private func setDescription(_ set:StrengthSetDraft)->String { switch set.metricMode {case .weighted:"\((set.weightKg ?? 0).formatted())kg × \(set.reps ?? 0)";case .bodyweight:"\(set.reps ?? 0) 次";case .timed:"\(set.durationSec ?? 0) 秒";case .distance:"\((set.distanceM ?? 0).formatted()) 米"} }
}

private struct CourseAssociationSection:View {
    @Bindable var environment:AppEnvironment;let workoutID:UUID;@State private var lesson:CourseLessonDTO?;@State private var packs:[CoursePackDTO]=[];@State private var selectedPack:UUID?;@State private var lessonNo:Int?;@State private var note="";@State private var error:String?
    var body:some View{Section("学泳课程"){if let lesson{LabeledContent("课程包",value:packs.first{$0.id == lesson.packId}?.name ?? "课程包");LabeledContent("课号",value:"第 \(lesson.lessonNo) 节");if !lesson.note.isEmpty{Text(lesson.note)};Button("取消课程关联",role:.destructive){perform{try environment.supportingRepository.unlinkCourse(workoutId:workoutID)}}}else if packs.isEmpty{Text("没有可用课程包，可在“我的－学泳课程”中添加。 ").foregroundStyle(.secondary)}else{Picker("课程包",selection:$selectedPack){ForEach(packs.filter{$0.remaining > 0}){Text("\($0.name) · 剩余 \($0.remaining)").tag(Optional($0.id))}};OptionalLessonNumber(value:$lessonNo);TextField("课程备注（可选）",text:$note);Button("关联课程"){guard let selectedPack else{return};perform{try environment.supportingRepository.linkCourse(packId:selectedPack,workoutId:workoutID,lessonNo:lessonNo,note:note)}}.disabled(selectedPack == nil)}}.task{load()}.alert("课程操作失败",isPresented:Binding(get:{error != nil},set:{if !$0{error=nil}})){Button("返回",role:.cancel){}}message:{Text(error ?? "未知错误")}}
    private func load(){do{packs=try environment.supportingRepository.coursePacks().filter{!$0.archived};lesson=try environment.supportingRepository.courseLesson(workoutId:workoutID);if selectedPack == nil{selectedPack=packs.first{$0.remaining > 0}?.id}}catch{self.error=error.localizedDescription}}
    private func perform(_ work: () throws -> Void) { do { try work(); load() } catch { self.error = error.localizedDescription } }
}
private struct OptionalLessonNumber:View{@Binding var value:Int?;@State private var text="";init(value:Binding<Int?>){_value=value;_text=State(initialValue:value.wrappedValue.map { String($0) } ?? "")};var body:some View{TextField("课号（留空自动选择）",text:$text).keyboardType(.numberPad).onChange(of:text){_,new in value=new.isEmpty ? nil:Int(new)}}}
