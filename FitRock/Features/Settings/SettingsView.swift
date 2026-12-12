import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var appState: AppState

    var body: some View {
        ZStack {
            Theme.Colors.background.ignoresSafeArea()

            List {
                Section {
                    Button {
                        appState.replayOnboarding()
                    } label: {
                        HStack {
                            Label("查看新手引导", systemImage: "sparkles")
                                .foregroundColor(Theme.Colors.textPrimary)
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundColor(Theme.Colors.textMuted)
                        }
                    }
                    .listRowBackground(Theme.Colors.surface)
                } header: {
                    Text("帮助")
                        .foregroundColor(Theme.Colors.textMuted)
                }

                Section {
                    NavigationLink(destination: PrivacyConsentView(onAccept: { }, showsAcceptAction: false, embedsInNavigation: false)) {
                        Label("重新查看隐私条款", systemImage: "doc.text.magnifyingglass")
                            .foregroundColor(Theme.Colors.textPrimary)
                    }
                    .listRowBackground(Theme.Colors.surface)

                    NavigationLink(destination: PrivacyAndHealthDataView()) {
                        Label("隐私与数据", systemImage: "lock.shield")
                            .foregroundColor(Theme.Colors.textPrimary)
                    }
                    .listRowBackground(Theme.Colors.surface)

                    NavigationLink(destination: TrainingDisclaimerView()) {
                        Label("训练免责声明", systemImage: "exclamationmark.triangle")
                            .foregroundColor(Theme.Colors.textPrimary)
                    }
                    .listRowBackground(Theme.Colors.surface)

                    NavigationLink(destination: OpenSourceLicensesView()) {
                        Label("开源与图片来源", systemImage: "curlybraces.square")
                            .foregroundColor(Theme.Colors.textPrimary)
                    }
                    .listRowBackground(Theme.Colors.surface)
                } header: {
                    Text("上架合规")
                        .foregroundColor(Theme.Colors.textMuted)
                }

                Section {
                    NavigationLink(destination: TrainingStageHistoryView()) {
                        Label("阶段历史与训练感受", systemImage: "flag.checkered")
                            .foregroundColor(Theme.Colors.textPrimary)
                    }
                    .listRowBackground(Theme.Colors.surface)
                    NavigationLink(destination: RockFitDifferenceView()) {
                        Label("RockFit 肌衡的核心", systemImage: "scope")
                            .foregroundColor(Theme.Colors.textPrimary)
                    }
                    .listRowBackground(Theme.Colors.surface)

                    HStack {
                        Text("版本")
                            .foregroundColor(Theme.Colors.textPrimary)
                        Spacer()
                        Text(appVersionText)
                            .foregroundColor(Theme.Colors.textMuted)
                    }
                    .listRowBackground(Theme.Colors.surface)
                } header: {
                    Text("关于")
                        .foregroundColor(Theme.Colors.textMuted)
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
        }
        .navigationTitle("设置")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var appVersionText: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "3"
        return "\(version) (\(build))"
    }
}

struct RockFitDifferenceView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                complianceCard(
                    title: "目标驱动的训练阶段",
                    icon: "scope",
                    text: "选择目标、经验、时间和环境，确认本阶段安排；记录完成情况，再由你主动评估和确认下一阶段。"
                )

                complianceCard(
                    title: "正背肌肉覆盖",
                    icon: "figure.strengthtraining.traditional",
                    text: "最近训练量会映射到正面和背面具体肌肉，用于发现偏重、遗漏以及训练后的覆盖变化。"
                )

                complianceCard(
                    title: "本地优先",
                    icon: "internaldrive",
                    text: "不要求账号，不上传训练记录。重量、次数、时长、覆盖分析、模板、计划和 PR 默认保存在本机。"
                )

                complianceCard(
                    title: "评估后再调整",
                    icon: "arrow.right.circle",
                    text: "执行分只描述已结束周的真实训练完成情况，不判断减脂或增肌效果。下一阶段先预览，确认后才更新当前计划。"
                )
            }
            .padding()
        }
        .background(Theme.Colors.background)
        .navigationTitle("RockFit 肌衡")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct PrivacyConsentView: View {
    let onAccept: () -> Void
    var showsAcceptAction = true
    var embedsInNavigation = true

    @State private var hasCheckedAgreement = false

    var body: some View {
        Group {
            if embedsInNavigation {
                NavigationStack {
                    content
                }
            } else {
                content
            }
        }
    }

    private var content: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                    VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
                        Image(systemName: "checkmark.shield")
                            .font(.system(size: 40, weight: .semibold))
                            .foregroundColor(Theme.Colors.accent)
                        Text("隐私政策与训练免责声明")
                            .font(Theme.Fonts.title)
                            .foregroundColor(Theme.Colors.textPrimary)
                        Text("请阅读并同意以下条款后继续使用 RockFit。")
                            .font(Theme.Fonts.body)
                            .foregroundColor(Theme.Colors.textMuted)
                            .lineSpacing(4)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    complianceCard(
                        title: "隐私政策摘要",
                        icon: "lock.shield",
                        text: "RockFit 不需要账号。训练记录、模板、计划和个人纪录默认保存在本机。当前版本不接入第三方广告 SDK，不使用健康数据做广告、追踪、画像或出售。"
                    )


                    complianceCard(
                        title: "训练免责声明摘要",
                        icon: "exclamationmark.triangle",
                        text: "训练计划、肌肉热力图和动作建议仅作为一般健身记录与训练参考，不构成医疗建议。训练中出现疼痛、胸闷、头晕等异常应立即停止。"
                    )

                    VStack(spacing: Theme.Spacing.sm) {
                        NavigationLink(destination: PrivacyAndHealthDataView()) {
                            settingsLinkRow(title: "查看完整隐私政策", icon: "doc.text")
                        }

                        NavigationLink(destination: TrainingDisclaimerView()) {
                            settingsLinkRow(title: "查看完整训练免责声明", icon: "doc.plaintext")
                        }
                    }
                }
                .padding()
            }

            if showsAcceptAction {
                VStack(spacing: Theme.Spacing.md) {
                    Button {
                        hasCheckedAgreement.toggle()
                    } label: {
                        HStack(alignment: .top, spacing: Theme.Spacing.sm) {
                            Image(systemName: hasCheckedAgreement ? "checkmark.square.fill" : "square")
                                .foregroundColor(hasCheckedAgreement ? Theme.Colors.accent : Theme.Colors.textMuted)
                            Text("我已阅读并同意隐私政策和训练免责声明")
                                .font(Theme.Fonts.body)
                                .foregroundColor(Theme.Colors.textPrimary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("privacy-consent-checkbox")

                    Button(action: onAccept) {
                        Text("同意并继续")
                            .font(Theme.Fonts.headline)
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(hasCheckedAgreement ? Theme.Colors.accent : Theme.Colors.textMuted.opacity(0.35))
                            .cornerRadius(Theme.CornerRadius.medium)
                    }
                    .disabled(!hasCheckedAgreement)
                }
                .padding()
                .background(Theme.Colors.background)
            }
        }
        .background(Theme.Colors.background)
        .navigationTitle("隐私条款")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct PrivacyAndHealthDataView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                Link("公开隐私政策", destination: URL(string: "https://jerryxrock-droid.github.io/FitRock/privacy.html")!)
                Link("联系与技术支持", destination: URL(string: "https://jerryxrock-droid.github.io/FitRock/support.html")!)
                complianceCard(title: "数据保留与删除", icon: "trash", text: "训练记录保留至你在日历页删除；模板可在训练管理中删除，停用计划会移除当前计划。卸载 App 可删除本机应用数据，系统备份中的数据需在 iOS 备份设置中管理。")
                complianceCard(title: "目标与阶段资料", icon: "target", text: "目标与计划偏好、已结束计划保存在本机。手动评估快照、可选训练感受和手动体重记录单独保存在本机文件并排除系统备份，不上传服务器。可在阶段历史中删除评估、已结束计划、感受和手动体重记录，不删除真实训练或当前计划。")
                complianceCard(title: "指导资料", icon: "book.closed", text: "可选的问卷档案、学习记录、收藏和训练反馈保存在本机文件中，并排除系统备份。可在指导页的我的训练档案中删除；删除不影响训练记录或已确认的计划偏好。阅读来源链接时会打开对应机构的网站。")
                complianceCard(
                    title: "本地优先",
                    icon: "iphone",
                    text: "RockFit 不需要账号。训练记录、模板、计划和个人纪录保存在本机数据库、偏好设置或资料文件中。"
                )



                complianceCard(
                    title: "不用于广告",
                    icon: "hand.raised",
                    text: "RockFit 不使用健康数据做广告、追踪、画像或出售。当前版本不接入第三方广告 SDK。"
                )
            }
            .padding()
        }
        .background(Theme.Colors.background)
        .navigationTitle("隐私与数据")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct TrainingDisclaimerView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                complianceCard(
                    title: "训练建议性质",
                    icon: "figure.strengthtraining.traditional",
                    text: "RockFit 提供的训练计划、肌肉热力图和动作建议仅作为一般健身记录与训练参考，不构成医疗建议、诊断或治疗方案。"
                )

                complianceCard(
                    title: "量力而行",
                    icon: "speedometer",
                    text: "开始新计划、增加重量或改变训练频率前，请根据自己的经验、恢复状态和身体反应调整强度。"
                )

                complianceCard(
                    title: "必要时咨询专业人士",
                    icon: "person.crop.circle.badge.questionmark",
                    text: "如果你有受伤、慢性疾病、心血管风险、孕期或其他健康顾虑，请先咨询医生、物理治疗师或合格教练。训练中出现疼痛、胸闷、头晕等异常应立即停止。"
                )
            }
            .padding()
        }
        .background(Theme.Colors.background)
        .navigationTitle("训练免责声明")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct OpenSourceLicensesView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.md) {
                license("MuscleMap", author: "Melih Colpan", file: "MuscleMap-LICENSE",
                    description: "用于人体肌群选择和覆盖可视化。包含第三方人体矢量路径与渲染组件，保留原作者版权声明。")
                license("SQLite.swift", author: "Stephen Celis", file: "SQLite.swift-LICENSE",
                    description: "用于本机数据库访问，当前锁定版本为0.16.0。")
                complianceCard(title: "本地动作教学", icon: "text.book.closed",
                    text: "正式版本不打包历史公共动作照片。动作说明以本地结构化文字呈现。人体图仅为训练记录映射示意，不测量肌肉力量或恢复。")
            }.padding()
        }
        .background(Theme.Colors.background)
        .navigationTitle("开源与图片来源").navigationBarTitleDisplayMode(.inline)
    }

    private func license(_ title: String, author: String, file: String, description: String) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            Text("作者：\(author) · MIT License").font(.caption).foregroundColor(Theme.Colors.textSecondary)
            Text(description).font(.subheadline)
            NavigationLink("阅读完整许可") {
                ScrollView {
                    Text(licenseText(file)).font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled).padding()
                }.navigationTitle(title)
            }
        }.padding().frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.Colors.surface).cornerRadius(Theme.CornerRadius.medium)
    }

    private func licenseText(_ file: String) -> String {
        guard let url = Bundle.main.url(forResource: file, withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return "许可文件暂不可用，请联系技术支持。" }
        return text
    }
}

func complianceCard(title: String, icon: String, text: String) -> some View {
    VStack(alignment: .leading, spacing: Theme.Spacing.sm) {
        HStack(spacing: Theme.Spacing.sm) {
            Image(systemName: icon)
                .foregroundColor(Theme.Colors.accent)
            Text(title)
                .font(Theme.Fonts.headline)
                .foregroundColor(Theme.Colors.textPrimary)
        }

        Text(text)
            .font(Theme.Fonts.body)
            .foregroundColor(Theme.Colors.textSecondary)
            .lineSpacing(4)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding()
    .background(Theme.Colors.surface)
    .cornerRadius(Theme.CornerRadius.medium)
}

private func settingsLinkRow(title: String, icon: String) -> some View {
    HStack {
        Label(title, systemImage: icon)
            .font(Theme.Fonts.body)
            .foregroundColor(Theme.Colors.textPrimary)
        Spacer()
        Image(systemName: "chevron.right")
            .font(.caption)
            .foregroundColor(Theme.Colors.textMuted)
    }
    .padding()
    .background(Theme.Colors.surface)
    .cornerRadius(Theme.CornerRadius.small)
}

#Preview {
    NavigationStack {
        SettingsView()
    }
    .environmentObject(AppState())
}
