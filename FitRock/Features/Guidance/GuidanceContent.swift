import Foundation

struct GuidanceSource: Identifiable {
    let id: String
    let title: String
    let url: URL
}

struct GuidanceLesson: Identifiable {
    let id: String
    let title: String
    let category: String
    let summary: String
    let paragraphs: [String]
    let action: String
    let sources: [GuidanceSource]
    let version = 1
    let updatedAt = "2026-09-24"

    var scope: String {
        sources.isEmpty ? "产品规则说明，不是运动处方。" : "一般成人教育，依据公开资料独立整理；未经个体评估，不替代专业指导。"
    }
}

enum GuidanceContent {
    static let acsm = GuidanceSource(id: "ACSM-2026", title: "ACSM · 2026 力量训练指南摘要", url: URL(string: "https://acsm.org/resistance-training-guidelines-update-2026/")!)
    static let who = GuidanceSource(id: "WHO-PA", title: "WHO · 身体活动", url: URL(string: "https://www.who.int/news-room/fact-sheets/detail/physical-activity")!)
    static let nutrition = GuidanceSource(id: "NIDDK-adults", title: "NIDDK · 成人健康习惯", url: URL(string: "https://www.niddk.nih.gov/health-information/weight-management/healthy-eating-physical-activity-for-life/health-tips-for-adults")!)
    static let sleep = GuidanceSource(id: "CDC-sleep", title: "CDC · 了解睡眠", url: URL(string: "https://www.cdc.gov/sleep/about/")!)

    // Original short-form educational copy. No third-party illustrations or exercise prescriptions.
    static let lessons: [GuidanceLesson] = [
        .init(id: "G1", title: "运动背景与训练记录", category: "入门", summary: "常跑步，不等于已经记录了腿部力量训练。",
              paragraphs: ["建档回答是你对运动生活的描述；训练记录是你实际保存的动作和组。两者分别保留。", "身体活动有多种形式。RockFit 不会把问卷里的跑步或球类运动自动换算成力量训练组，也不会因为没有记录就判断你没有运动。"], action: "核对档案中的常做运动；不要为了补齐评分添加没有做过的训练。", sources: [who]),
        .init(id: "G3", title: "先选能执行的安排", category: "入门", summary: "计划先适合生活，再谈复杂程度。",
              paragraphs: ["你的每周次数和单次时长是计划配置，不是必须完成的考核。请选择现实中愿意安排的时间。", "指导中的回答会先形成调整草稿。只有在训练管理确认后，才会更新默认偏好；已有训练和计划不会因此自动重写。"], action: "先确认下周实际能安排多少次，再查看待确认的偏好调整。", sources: []),
        .init(id: "G6", title: "App 的指导范围", category: "入门", summary: "资料和自评不能替代面对面评估。",
              paragraphs: ["RockFit 不通过问卷诊断疾病、损伤或姿势，也不对孕产、康复等情境提供专门处方。", "训练出现疼痛或异常不适时，不要依靠本页提示继续尝试；停止当前动作，必要时寻求医疗或合资格专业人员帮助。紧急情况及时联系当地急救服务。"], action: "不确定某个动作是否适合自己时，先寻求个体化指导，而不是通过评分决定。", sources: []),
        .init(id: "M1", title: "先认清器械设置", category: "动作准备", summary: "同名器械也可能有不同调节方式。",
              paragraphs: ["这里不提供通用于所有机型的座椅档位。开始前先阅读现场设备说明，确认调节位置和停止方式；不熟悉时请工作人员示范。", "动作库里的器械介绍用于查找信息，不是设备制造商手册，也不能证明当前设置适合你的身体。"], action: "先确认所用设备型号与现场说明是否对应。", sources: []),
        .init(id: "M2", title: "器械档位不是通用答案", category: "动作准备", summary: "别人的设置只能作线索，不能直接照搬。",
              paragraphs: ["不同品牌和机型的档位编号不具有统一含义。即使都显示第 3 档，也不能据此认为位置或阻力相同。", "需要记下设置时，同时记设备名称和型号；更换设备后重新核对说明或向现场工作人员确认。"], action: "下次更换器械时，重新确认设置，不直接沿用旧设备编号。", sources: []),
        .init(id: "M5", title: "看懂不等于动作合格", category: "动作准备", summary: "学习进度是自述，不是姿势检测。",
              paragraphs: ["本页的看过、已尝试和仍不确定，只记录你的学习感受。App 没有用摄像头或传感器判定动作是否规范。", "选择已尝试不会自动提高重量；选择仍不确定会让这项内容更容易再次出现。"], action: "遇到不清楚的环节就标记仍不确定，不需要为了完成进度勉强尝试。", sources: []),
        .init(id: "P2", title: "组数、次数与分钟", category: "训练安排", summary: "先确认记录单位，再输入数值。",
              paragraphs: ["重量动作记录重量与次数；时间型动作使用分钟小数，例如 1.5 表示一分半。两种单位不是同一类容量。", "建议组是待完成的安排，不是已经完成的事实。只有实际完成的组才应标记完成。"], action: "开始记录前查看动作输入单位；不要把秒数直接填进分钟框。", sources: []),
        .init(id: "P3", title: "建议重量为何可能为空", category: "训练安排", summary: "没有历史依据时，不假装知道你的能力。",
              paragraphs: ["没有可参考的已完成历史组时，计划中的重量可能没有建议值。界面的 0 不是建议负重，也不代表无需确认。", "历史重量只是记录参考，不保证适合今天；更换动作或器械后也不代表可以照搬。"], action: "没有把握时先寻求现场指导；不要为填满参数而猜一个重量。", sources: []),
        .init(id: "P6", title: "动作稳定与轮换", category: "训练安排", summary: "变化不是越多越好。",
              paragraphs: ["ACSM 的健康成人训练指南摘要强调规律参与和个体化安排，而不是为复杂而复杂。", "RockFit 的轮换设置决定动作选择偏好，不代表高变化一定更有效。想减少学习新动作的负担时，可以选择稳定轮换。"], action: "在计划偏好中选择自己愿意持续采用的轮换方式。", sources: [acsm]),
        .init(id: "A2", title: "替换动作，不照搬重量", category: "现场调整", summary: "训练同一部位，不等于负重可直接互换。",
              paragraphs: ["不同器械的结构和重量标记可能不同。替代动作也可能改变活动方式，所以不能把两个动作的重量数字直接当作等效能力。", "本 App 的覆盖映射用于理解训练涉及哪些肌群，不保证两个动作具有相同效果。"], action: "替换动作后重新核对参数，不直接套用上一动作的公斤数。", sources: []),
        .init(id: "A3", title: "实际时间比计划少", category: "现场调整", summary: "留下真实记录，不补填未做的组。",
              paragraphs: ["计划不是实际完成记录。需要提前结束时，保留真正完成的组即可。", "在指导中反馈希望下次更短，会产生默认时长调整建议；它不会追改本次训练，也不会自动压缩正在进行的训练。"], action: "结束后选择这条真实训练，反馈下次是否需要更短的安排。", sources: []),
        .init(id: "A5", title: "回答之后会改变什么", category: "现场调整", summary: "先看差异，再决定是否应用。",
              paragraphs: ["建档不会直接替换计划。调整预览会列出旧值、新值和回答来源。确认只更新相应的默认偏好。", "锁定动作、排除动作和避免部位不会被问卷清空。若相关偏好后来改过，旧建议会被阻止应用，需要重新确认。"], action: "在训练管理核对调整内容；不想采用时可在指导页放弃建议。", sources: []),
        .init(id: "N1", title: "从食物多样性开始", category: "饮食基础", summary: "先理解餐食组成，不急着找固定菜单。",
              paragraphs: ["一般健康饮食强调多类食物的搭配，而不是只依赖一种被称为健身食品的食物。蔬果、谷物以及不同蛋白质食物可组成多样化餐食。", "这是一项基础教育，不是根据你的病史、过敏或营养需求制定的食谱。"], action: "回想一顿平常的餐食包含哪些食物类别，不在这里给自己开限制性食谱。", sources: [nutrition]),
        .init(id: "N2", title: "别人的菜单不必照搬", category: "饮食基础", summary: "适合长期执行，比复制餐单更重要。",
              paragraphs: ["饮食需要因个人情况而异。网络上的训练餐单不能仅凭相同体重就直接套用。", "本页不提供热量处方、补剂剂量或疾病食谱；需要个体化饮食安排时，请咨询合资格专业人员。"], action: "先选一项想了解的饮食问题，需要个体方案时带着问题咨询。", sources: [nutrition]),
        .init(id: "S1", title: "睡眠不只有时长", category: "睡眠休息", summary: "质量与规律也值得关注。",
              paragraphs: ["CDC 的睡眠教育同时关注睡眠时长和质量。睡够某个小时数不代表每个人都会感觉精神充足。", "规律作息是可考虑的日常习惯；若经常睡不好或白天明显困倦，应咨询医疗专业人员。"], action: "选择一个可执行的作息小习惯，不用训练覆盖分判断睡眠好坏。", sources: [sleep]),
        .init(id: "S5", title: "覆盖分不是恢复分", category: "睡眠休息", summary: "肌群图不能测量你是否恢复。",
              paragraphs: ["覆盖分析依据已经记录的训练组与肌肉映射，不测量肌肉恢复程度。", "问卷里的主观感受也不是传感器测量。App 不会把睡眠回答换算为恢复百分比，或用它保证今天训练安全。"], action: "把覆盖图作为记录参考；身体不适时不要为了提高分数继续训练。", sources: []),
        .init(id: "R2", title: "记录一次学习反馈", category: "训练复盘", summary: "不确定也可以是有用的反馈。",
              paragraphs: ["你可以在指导中选择最近完成的真实训练，标记希望更短或仍不熟悉的动作。", "反馈只提出下一次的偏好建议；它不证明动作做错，也不会自动增加重量。删除指导资料不会删除训练记录。"], action: "回想最近一次训练，选择真正需要调整的地方；没有也不必填写。", sources: []),
        .init(id: "R5", title: "覆盖评分的边界", category: "训练复盘", summary: "分数反映记录口径，不是健康成绩。",
              paragraphs: ["覆盖分按最近 7 天记录的已完成非热身组估算肌肉覆盖。它不代表训练效果、姿势质量、疾病风险或身体恢复。", "没有记录、选择专项目标或正在休息，都可能影响分数。不要把追求高分当成额外训练的理由。"], action: "先核对实际记录，再结合自己的目标理解覆盖结果。", sources: [])
    ]
}
