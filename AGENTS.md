# RockFit 健身训练 App

## 基本信息
- **平台**: iOS 16+
- **UI**: 中文, 深色主题 (Material Design)
- **技术栈**: SwiftUI + SQLite (Swift Package)

## Tab 结构 (4 Tab)
1. **日历** (HomeView) — 训练日历/历史
2. **训练** (RecordView) — 记录训练、动作搜索
3. **动作库** (ExerciseLibraryView) — 双模式：按肌肉 / 按器械
4. **统计** (StatsView) — 训练统计/图表

### 指导 (v2026-09-24)
- 保留 Tab tag 0/1/2/3，默认进入训练。指导从动作库右上角进入。
- `GuidanceStore` 使用可注入文件存储；文件原子写入并排除系统备份，不与 Workout SQLite 混写。
- 问卷产生偏好草稿，必须在训练管理确认；仅修改预览字段，过期草稿不得覆盖新选择。
- 18 项内容为保守一般教育和产品说明，无姿势诊断、动作处方、临床审核或原创唯一性声明。
- 自由训练、模板训练不增加必填问卷；指导从最近10次完成训练接收可选反馈。
- 教学版本、来源、学习状态可追溯；内容审查参考 `GUIDANCE_TAB_RESEARCH_2026-09-24.md`。

## 双模式动作库 (v2025-06-27+)

### 肌肉模式 (DB)
- 从 SQLite `exercises` 表加载
- MuscleMap 交互人体图谱选择肌群
- 教学内容来自 `ExerciseTeachingData.swift`

### 器械模式 (JSON)
- 从本地 JSON 数据加载，注册在 Xcode Resources
- 20 个健身房器械（中文名称 + 描述 + 调节方法 + 安全提示）
- `FlowLayout` 标签式展示目标肌群
- 26 个关联训练动作（含步骤 + 常见错误）

### 数据服务
- `LocalExerciseDataService` — 单例，从 Bundle 加载 JSON
- `equipments.json` — 20 个器械数据
- `exercises.json` — 26 个训练动作（关联到器械）
- `muscle_zh_map.json` — 肌肉名中英文映射

### 图片加载
- `exercises.json` 保留历史图片引用，但正式 target 不再打包公共动作照片
- 正式动作详情使用本地结构化文字、肌肉覆盖重点、步骤和常见错误
- `ExerciseImages/` 仅保留在仓库作为历史资源，不进入 App Store 二进制

## JSON 关联示意图
```
equipments.json ──exerciseIds──▶ exercises.json
     │                                │
     │ equipmentId                    │ images[]
     ▼                                ▼
EquipmentDetailView            ExerciseDetailView
  ├ 器械信息                      ├ 图片(Async加载)
  ├ 目标/辅助肌群 ──FlowLayout──▶  ├ 主练/辅助肌群
  ├ 使用前调节                      ├ 所需器械 ──▶ EquipmentDetailView
  ├ 安全提示                        ├ 动作步骤
  └ 相关动作列表                    └ 常见错误
```

## 核心数据模型
- DB 系: `Exercise` (含 unit), `Workout`, `WorkoutExercise`, `ExerciseSet`
- 模板系: `WorkoutTemplate`, `WorkoutTemplateExercise`, `WorkoutTemplateSet`
- 纪录系: `PersonalRecord`, `PersonalRecordEvent`
- JSON 系: `Equipment` (20 件), `ExerciseInfo` (26 个)

## 核心服务
- `DatabaseManager` — SQLite 单例
- Repository Protocols — `WorkoutRepository` / `ExerciseRepository` / `TemplateRepository` / `PersonalRecordRepository`
- `LocalExerciseDataService` — JSON 数据单例
- `ExerciseResourceValidator` — JSON/图片引用完整性校验
- `StatsCalculator` — 统计纯计算逻辑
- `PRService` — 个人记录评估
- `HapticManager` — 触觉反馈

## 自动测试
- `RockFitTests` — 业务单测、临时 SQLite 仓储测试、资源一致性测试
- `RockFitUITests` — 启动、Tab 导航、训练和动作库 UI 流程测试
- 本地编译测试：`xcodebuild build-for-testing -project RockFit.xcodeproj -scheme RockFit -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO`

## 功能扩展 (v2026-06-28+)
- 动作历史详情：从动作详情进入，展示训练次数、总组数、PR、最近记录和相关肌肉
- 肌肉热力图：统计页使用 MuscleMap `BodyView.heatmap` 展示具体肌肉训练量，支持近7/30/90天/全部
- 4周训练计划：统计页生成 PPL/全身/增肌/减脂计划，支持手动完成/跳过/调整
- HealthKit：可选读取体重、心率、活动能量用于推荐；无授权时基于本地训练历史推荐

## 文件结构 (新增部分)
```
RockFit/
├── Core/
│   ├── Models/
│   │   ├── Equipment.swift       # 器械模型
│   │   └── ExerciseInfo.swift    # JSON动作模型
│   └── Services/
│       └── LocalExerciseDataService.swift  # JSON数据加载
├── Features/ExerciseLibrary/
│   ├── EquipmentDetailView.swift  # 器械详情页
│   ├── ExerciseDetailView.swift   # 动作详情(双模式)
│   ├── ExerciseLibraryView.swift  # 动作库(双模式切换)
│   └── ExerciseLibraryViewModel.swift
├── Shared/
│   ├── FlowLayout.swift           # 标签环绕布局
│   └── AsyncExerciseImageView.swift  # 异步图片加载
└── Resources/
    ├── Data/                      # JSON数据(equipments/exercises/muscle_zh_map)
    └── ExerciseImages/            # 历史参考资源，正式 target 排除
```

## 开发规范
- 提交添加日期版本标签 `vYYYY-MM-DD`
- JSON 数据优先从 Bundle 加载（正式构建），本地路径仅开发回退
- 新器械/动作：更新 JSON、肌肉映射、步骤与常见错误；正式版本不依赖公共动作照片
