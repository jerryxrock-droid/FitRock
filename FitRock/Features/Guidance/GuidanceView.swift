import SwiftUI

struct GuidanceView: View {
    @StateObject private var store = GuidanceStore()
    @State private var selection = 0
    @State private var search = ""
    @State private var category = "全部"
    @State private var bookmarksOnly = false
    @State private var showQuestionnaire = false
    @State private var proposalToReview: GuidanceProposal?
    @State private var preferences = UserDefaultsTrainingPlanPreferencesStore.shared.load()

    private var lessons: [GuidanceLesson] {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return GuidanceContent.lessons.filter {
            (category == "全部" || $0.category == category) &&
            (!bookmarksOnly || store.state.bookmarks.contains($0.id)) &&
            (query.isEmpty || ($0.title + $0.summary + $0.category).localizedCaseInsensitiveContains(query))
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("指导内容", selection: $selection) {
                Text("为你").tag(0)
                Text("知识").tag(1)
            }
            .pickerStyle(.segmented)
            .padding()

            if !store.canEdit {
                VStack(spacing: 16) {
                    Text("指导资料暂不可用")
                    Text(store.error ?? "请重试。").foregroundColor(.secondary)
                    Button("重新读取") { store.reload() }
                }.padding()
                Spacer()
            } else if selection == 0 {
                forYou
            } else {
                knowledge
            }
        }
        .background(Theme.Colors.background)
        .navigationTitle("指导")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                NavigationLink {
                    GuidanceProfileView(store: store)
                } label: {
                    Image(systemName: "person.crop.circle")
                }
                .accessibilityLabel("我的训练档案")
                .disabled(!store.canEdit)
            }
        }
        .sheet(isPresented: $showQuestionnaire) { GuidanceQuestionnaireView(store: store) }
        .sheet(item: $proposalToReview, onDismiss: refresh) { proposal in
            TrainingManagementView(initialTab: .plan, guidanceProposal: proposal)
        }
        .onAppear(perform: refresh)
        .alert("指导资料未保存", isPresented: Binding(get: { store.canEdit && store.error != nil }, set: { if !$0 { store.error = nil } })) {
            Button("确定", role: .cancel) { store.error = nil }
        } message: { Text(store.error ?? "") }
    }

    private var forYou: some View {
        List {
            if store.state.profile == nil {
                Section {
                    Button { showQuestionnaire = true } label: {
                        Label("建立训练档案", systemImage: "list.clipboard")
                    }.accessibilityIdentifier("guidance-start-profile")
                    Text("未建档也可以浏览知识和开始训练。")
                        .font(.caption).foregroundColor(.secondary)
                }
            }
            if let proposal = store.state.proposal, !proposal.isAlreadyApplied(to: preferences) {
                Section("待确认调整") {
                    Text(proposal.sourceDescription).font(.subheadline).foregroundColor(.secondary)
                    ForEach(proposal.fields, id: \.self) { field in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(field.title)
                            Text("\(field.value(in: proposal.before)) → \(field.value(in: proposal.after))")
                                .font(.subheadline).foregroundColor(Theme.Colors.accent)
                        }
                    }
                    Button("查看依据与调整") { proposalToReview = proposal }
                        .accessibilityIdentifier("guidance-review-proposal")
                    Button("放弃这份建议", role: .destructive) { store.discardProposal() }
                }
            }
            Section("当前学习") {
                let suggestions = GuidanceRecommendationEngine.suggestions(state: store.state)
                if suggestions.isEmpty {
                    Text("当前没有待学习建议").foregroundColor(.secondary)
                    Button("浏览知识") { selection = 1 }
                }
                ForEach(suggestions.prefix(3)) { suggestion in
                    NavigationLink {
                        GuidanceLessonView(lesson: suggestion.lesson, reason: suggestion.reason, store: store)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            GuidanceLessonLabel(lesson: suggestion.lesson, status: store.state.learning[suggestion.id]?.status)
                            Text(suggestion.reason).font(.caption).foregroundColor(.secondary)
                        }
                    }
                }
            }
            Section("训练反馈") {
                NavigationLink {
                    GuidanceWorkoutList(store: store)
                } label: {
                    Label("回顾最近训练", systemImage: "text.bubble")
                }
                NavigationLink {
                    GuidanceLearningHistoryView(store: store)
                } label: {
                    Label("学习记录", systemImage: "clock.arrow.circlepath")
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
    }

    private var knowledge: some View {
        List {
            Section {
                TextField("搜索知识", text: $search)
                    .accessibilityIdentifier("guidance-search")
                Picker("分类", selection: $category) {
                    ForEach(["全部", "入门", "动作准备", "训练安排", "现场调整", "饮食基础", "睡眠休息", "训练复盘"], id: \.self) { Text($0).tag($0) }
                }
                Toggle("仅看收藏", isOn: $bookmarksOnly)
            }
            Section {
                if lessons.isEmpty { Text("没有符合条件的内容").foregroundColor(.secondary) }
                ForEach(lessons) { lesson in
                    NavigationLink {
                        GuidanceLessonView(lesson: lesson, reason: nil, store: store)
                    } label: {
                        GuidanceLessonLabel(lesson: lesson, status: store.state.learning[lesson.id]?.status)
                    }
                }
            } footer: {
                Text("一般教育与产品规则说明，不提供疾病、康复或个体营养处方。")
            }
        }
        .scrollContentBackground(.hidden)
    }

    private func refresh() {
        store.reload()
        preferences = UserDefaultsTrainingPlanPreferencesStore.shared.load()
        if let proposal = store.state.proposal, proposal.isAlreadyApplied(to: preferences) {
            store.discardProposal()
        }
    }
}

struct GuidanceLessonLabel: View {
    let lesson: GuidanceLesson
    let status: GuidanceLearningStatus?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(lesson.title).foregroundColor(Theme.Colors.textPrimary)
            Text(lesson.summary).font(.subheadline).foregroundColor(.secondary)
            Text(lesson.category + (status.map { " · \($0.rawValue)" } ?? ""))
                .font(.caption).foregroundColor(Theme.Colors.accent)
        }.padding(.vertical, 4)
    }
}

struct GuidanceLessonView: View {
    let lesson: GuidanceLesson
    let reason: String?
    @ObservedObject var store: GuidanceStore

    var body: some View {
        List {
            if let reason {
                Section("推荐依据") { Text(reason) }
            }
            Section {
                Text(lesson.summary).font(.headline)
                ForEach(lesson.paragraphs, id: \.self) { Text($0).lineSpacing(5) }
            }
            Section("一个小行动") { Text(lesson.action).lineSpacing(5) }
            Section {
                ForEach(GuidanceLearningStatus.allCases, id: \.self) { status in
                    Button {
                        store.setStatus(status, for: lesson)
                    } label: {
                        HStack {
                            Text(status.rawValue)
                            Spacer()
                            if store.state.learning[lesson.id]?.status == status { Image(systemName: "checkmark") }
                        }
                    }
                    .accessibilityIdentifier("guidance-status-\(status.rawValue)")
                }
            } header: { Text("我的学习感受") } footer: { Text("自述学习进度，不代表动作合格或已掌握。") }
            Section("来源与适用范围") {
                Text(lesson.scope).font(.subheadline).foregroundColor(.secondary)
                ForEach(lesson.sources) { source in Link(source.title, destination: source.url) }
                Text("RockFit 编辑整理 · v\(lesson.version) · \(lesson.updatedAt)")
                    .font(.caption).foregroundColor(.secondary)
            }
        }
        .navigationTitle(lesson.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button { store.toggleBookmark(lesson.id) } label: {
                Image(systemName: store.state.bookmarks.contains(lesson.id) ? "bookmark.fill" : "bookmark")
            }
            .accessibilityLabel(store.state.bookmarks.contains(lesson.id) ? "取消收藏" : "收藏内容")
        }
    }
}

struct GuidanceLearningHistoryView: View {
    @ObservedObject var store: GuidanceStore

    var body: some View {
        List {
            if store.state.learning.isEmpty { Text("暂无学习记录").foregroundColor(.secondary) }
            ForEach(GuidanceContent.lessons.filter { store.state.learning[$0.id] != nil }) { lesson in
                NavigationLink {
                    GuidanceLessonView(lesson: lesson, reason: nil, store: store)
                } label: { GuidanceLessonLabel(lesson: lesson, status: store.state.learning[lesson.id]?.status) }
            }
        }
        .navigationTitle("学习记录")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct GuidanceProfileView: View {
    @ObservedObject var store: GuidanceStore
    @State private var showEditor = false
    @State private var showDelete = false
    @State private var preferences = UserDefaultsTrainingPlanPreferencesStore.shared.load()

    var body: some View {
        List {
            Section("自述运动背景") {
                if let profile = store.state.profile {
                    Text(profile.sports.isEmpty ? "未填写常做运动" : profile.sports.joined(separator: "、"))
                    Text("动作熟悉度：\(profile.experience?.rawValue ?? "未填写")")
                    Text("学习兴趣：\(profile.interest?.rawValue ?? "未填写")")
                    Text(profile.updatedAt, style: .date).font(.caption).foregroundColor(.secondary)
                } else { Text("尚未建档").foregroundColor(.secondary) }
                Button("填写或更新档案") { showEditor = true }
            }
            Section("当前计划偏好") {
                ForEach(GuidancePreferenceField.allCases, id: \.self) { field in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(field.title).font(.caption).foregroundColor(.secondary)
                        Text(field.value(in: preferences))
                    }
                }
            }
            Section {
                Button("删除指导资料", role: .destructive) { showDelete = true }
            } footer: {
                Text("指导资料保存在本机并排除系统备份。删除会清除问卷档案、学习记录、收藏、反馈和待确认建议；不删除训练、模板，也不撤销已确认的计划偏好。")
            }
        }
        .navigationTitle("我的训练档案")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showEditor) { GuidanceQuestionnaireView(store: store) }
        .onAppear { preferences = UserDefaultsTrainingPlanPreferencesStore.shared.load() }
        .alert("删除指导资料？", isPresented: $showDelete) {
            Button("取消", role: .cancel) { }
            Button("删除", role: .destructive) { store.deletePersonalData() }
        } message: { Text("真实训练记录、模板和已确认的计划偏好都会保留。") }
    }
}
