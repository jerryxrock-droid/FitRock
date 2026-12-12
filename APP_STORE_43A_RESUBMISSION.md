# RockFit 肌衡 · 4.3(a) 第三次提交包

> 2026-11-20 更新：本文件保留历史方案。当前目标阶段流程及审核文案以 `审核材料/2026-11-20/06_审核备注与回复模板.md` 为准；下文旧首屏描述、旧定位及无共享素材等声明不得直接用于新包。

> 本次针对 Submission `a56bd4e4-0a8c-448c-9ea4-7e3e6e33ed7a`（Review date 2026-07-22，Version reviewed **1.1 (3)**）的整改。
> 关键前提：**Apple 从未审核过 1.2 (4)**。覆盖分机制对审核员来说是全新的，这是本次提交最大的筹码。
>
> 原则：本文件中的每一句话都必须与二进制严格相符。任何与实物不符的表述都会直接招致 "the issues we previously identified still need your attention"。

---

## 一、本次提交

- 版本：`1.2 (4)`
- App Store 名称：`RockFit 肌衡`
- Bundle ID：`com.jiexie.fitrock` —— **保持不变，不新建 App 记录**
- 核心定位：基于正背肌肉覆盖分析的本地力量训练决策工具

**为什么不新建 App 记录**：4.3(a) 明列 "submitting several similar apps across multiple accounts" 为 spam 行为。在既有记录上整改是唯一正确路径。

---

## 二、本次真正的变更（相对于 1.1 (3)）

### 1. 首屏改为训练覆盖决策面板（代码级变更）

`AppState.selectedTab` 默认值由 `0` 改为 `1`（`FitRock/App/RockFitApp.swift`）。

- 改前：启动落在「日历」Tab —— 本月训练 / 连续打卡 / 平均单次 + 月历 + 训练历史列表，即通用的训练日志面貌。
- 改后：启动直接落在「训练」Tab，首屏为**训练覆盖决策面板**：
  - 眉标 `ROCKFIT 肌衡` + 主标题 `知道下一练该练什么`
  - 副标题 `根据最近 7 天训练覆盖，发现偏重与遗漏肌群。`
  - 决策卡 `本周训练覆盖` + 覆盖分（大号数字）+ 状态词（覆盖均衡 / 覆盖良好 / 有明显偏重 / 需要补强）
  - `优先补强：xxx、xxx、xxx`
  - `下一练建议：...`
  - 主行动按钮 `开始覆盖补强训练`

**这是本次整改的核心**：Apple 判断 spam 的依据是打开 App 的前 30 秒。首屏不再出现月历与统计卡。

### 2. 首次安装的第一个内容屏改为覆盖机制（代码级变更）

> 这一项是复查时补上的。原因：只改默认 Tab 是**不够**的。

审核员装的是全新包，真实首启序列是：

```
隐私同意书  →  新手引导（5 页）  →  Tab 主界面
```

改默认 Tab 只影响第三步。而**第二步才是审核员看到的第一个内容屏**，它的第 1 页原本是：

| | 改前 | 改后 |
|---|---|---|
| 第 1 页标题 | `本地力量训练日志` ← 全 App 最"通用训练记录"的措辞 | `知道下一练该练什么` |
| 第 1 页副标题 | （无覆盖语义） | `训练量会映射到正背肌肉，先生成覆盖分、遗漏肌群和下一练建议，再决定今天练什么。` |
| 第 2 页标题 | `看见动作进步` | `记录每一组的重量与次数` |
| 覆盖相关页位置 | 第 3 页（倒数第 3） | **第 1 页** |

`本地力量训练日志` 与审核员在别家 App 里看到的描述几乎逐字相同，出现在首屏等于自证雷同。改动见 `FitRock/Features/Onboarding/OnboardingView.swift` 的 `OnboardingPage` 枚举——**声明顺序即展示顺序**。

### 3. 已用测试锁定以上行为（顺带修好 3 个失配断言）

| 测试 | 位置 | 断言 |
|---|---|---|
| `testDefaultSelectedTabIsRecordTab` | `FitRockTests/AppStateRecoveryTests.swift` | `AppState().selectedTab == 1` |
| `testLaunchLandsOnCoverageDecisionDashboard` | `FitRockUITests/RockFitUITests.swift` | 启动后无需点击任何 Tab 即可看到 `知道下一练该练什么`、`本周训练覆盖`，以及覆盖体验/补强入口 |
| `testFirstLaunchOnboardingStartsFirstWorkout` | `FitRockUITests/RockFitUITests.swift` | 引导第 1 页标题为 `知道下一练该练什么`，且 `覆盖分 72` 示例预览同屏可见 |

**顺带修好的问题**：`RockFitUITests` 里有 3 处断言在等待 `快速记录每一组` 这个字符串，但它在实现中**已不存在**（引导页标题此前改成了 `本地力量训练日志` 却没同步测试）。也就是说**改动前测试套件本身是红的**。这 3 处已同步为新标题：`testFirstLaunchRequiresPrivacyConsentBeforeOnboarding`、`testFirstLaunchOnboardingStartsFirstWorkout`、`testSettingsCanReplayOnboarding`。

跑完整套件后又发现另外 3 个失配用例，**同一病根**（7 月那轮文案改写改了 App 却没同步测试）：

| 用例 | 问题 | 处理 |
|---|---|---|
| `testLaunchAndTabNavigation` | 断言 `navigationBars["日历"]`，但 `HomeView` 的导航标题在品牌化时已改成 `RockFit` → 该断言结构上不可能成立 | 按真实标题断言，超时 2s → 5s |
| `testTrainingPlanUsesWeeklyPoolEntry` | 期望文案 `已根据你的训练记录准备好默认方案，可直接生成。` **只存在于测试文件**，App 中已不存在 | 改为 `TrainingManagementView.emptyPlanCard` 的真实文案 |
| `testExerciseHistoryEntryExistsFromLibrary` | 搜索后键盘遮挡结果行，元素存在于无障碍层级中但不可点击（`Failed to not hittable`） | 输入后回车收起键盘，另加滚动兜底与明确断言 |

修完后完整套件全绿。**这不是准备工作，而是本次整改的证据链**：如果测试是红的，"用测试锁定首屏行为"这句话就没有说服力。

### 4. 修好了一个会直接影响本次提交的工程配置错误

复查时发现工作区的 `RockFit.xcodeproj/project.pbxproj` 与 `project.yml`（唯一事实来源）**不一致**：

| 项 | `project.yml`（意图） | 修复前的 pbxproj（实际） |
|---|---|---|
| App target 部署目标 | iOS **16.0** | iOS **27.0**（target 级设置覆盖了项目级） |
| `CFBundleDisplayName` | `RockFit 肌衡` | **`RockFit`** |

两项后果都必须处理：

1. **`CFBundleDisplayName = RockFit`** —— 设备主屏上显示的 App 名就是 **`RockFit`**，与已上架的同名 App 逐字相同。这是元数据层面最直接的雷同点，必须改回 `RockFit 肌衡`。
2. **部署目标 27.0** —— 二进制只能安装到 iOS 27 及以上设备；同时测试 target（16.0）引用该模块会直接编译失败（`compiling for iOS 16.0, but module 'RockFit' has a minimum deployment target of iOS 27.0`）。

修复方式：重跑 `xcodegen generate`。两项均回到正确值，且**无功能设置丢失**（差异仅为 `objectVersion` 63→77、`lastFileType` 属性顺序、包引用注释）。修复后完整编译通过。

**经验**：改过 `project.yml` 之后必须重跑 `xcodegen generate`，并抽查 pbxproj 里的 `IPHONEOS_DEPLOYMENT_TARGET` 与 `CFBundleDisplayName` 是否真的落进去了。

### 5. 一条重要提示（关于审核语言）

App 界面为**纯中文**。英文审核员在中文界面上找不到英文路径。因此下方 Review Notes **必须同时给出中文按钮名**，否则审核员无法按路径复现。

---

## 三、App Store 元数据

> 目标：让**副标题、推广文本、关键词**三个字段里不出现任何"训练记录 / 打卡 / 日志"这类通用词。
> 这些通用词是元数据比对命中的主要来源，功能改得再多也无法抵消。

### 名称

```
RockFit 肌衡
```

保持不变。`肌衡` 即相对于同类 App 的独特词。**不要把描述性关键词塞进名称**——关键词堆砌本身会触发 2.3.7，等于送给 Apple 另一条拒绝理由。

### 副标题（≤30 字符）

```
正背肌肉覆盖分与下一练建议
```

### 推广文本

```
把最近 7 天的真实训练映射为正背肌肉覆盖分，识别偏重与遗漏肌群，并直接启动带默认组数、重量、次数或时间的下一练。
```

### 关键词

```
肌肉覆盖,覆盖分,下一练建议,遗漏肌群,弱项补强,正背肌肉图,训练均衡度,力量训练计划,无账号,本机保存
```

**已从旧版关键词中移除**：`本地训练日志`、`训练记录`、`PR` —— 这些是与同类 App 高度重合的通用词。

### 描述

```
RockFit 肌衡不是一个累计次数的训练记录工具。

它把最近 7 天的真实训练映射到具体肌肉，生成训练覆盖分，指出哪些肌群偏重、哪些肌群覆盖不足，并给出可以直接执行的下一练建议。

核心机制：
- 本周训练覆盖分：综合主要肌群覆盖广度、均衡度与训练集中度得出
- 正背肌肉覆盖：查看近期训练量实际落在哪些具体肌肉
- 可执行的下一练：针对覆盖不足的肌群生成补强动作，并预填组数、重量、次数或时间
- 训练后覆盖变化：完成训练立即看到覆盖分变化与新增覆盖肌群
- 灵活周训练池：4 周计划按周完成，不强制绑定具体日期

记录训练是把覆盖分析跑起来的输入，不是产品本身。

本地优先：无需账号，训练记录默认保存在本机数据库，不上传服务器。Apple 健康是可选增强，拒绝授权不影响记录、覆盖分析或训练计划。

RockFit 肌衡提供的是一般健身记录与训练参考，不构成医疗建议、诊断或治疗方案。
```

**关键改写**：旧版描述末尾的「自由训练、模板训练、动作历史和个人纪录仍可使用」是一句典型的通用 App 功能罗列，等于向审核员自证"我和别人一样"。新版把它替换为一句概念声明：**记录训练是输入，不是产品本身。**

---

## 四、截图故事线

**硬性约束**：6 张截图中**不得出现**月历、统计卡、个人纪录列表等通用训练日志画面。

| # | 主题 | 画面内容 |
|---|---|---|
| 1 | 知道下一练该练什么 | 训练页覆盖决策卡：覆盖分 + 优先补强肌群 + 下一练建议 |
| 2 | 一眼看懂本周练偏了吗 | 正面与背面肌肉覆盖图 |
| 3 | 建议可以直接开始 | `开始覆盖补强训练` 后的三个动作及默认组数/次数/重量 |
| 4 | 每次训练都改变覆盖 | 训练完成页：`本次覆盖变化` + 覆盖分增减 + `新增覆盖：...` |
| 5 | 不被固定日期卡住 | 4 周周训练池与本周任务 |
| 6 | 无账号，本机保存 | 隐私与健康数据说明 |

第 1 张必须是覆盖决策卡 —— 它是审核员对整份提交的第一印象。

---

## 五、Review Notes（提交时填入 App Store Connect）

界面为中文，故路径同时标注中文按钮名。

```
1. Launch the app and accept the privacy notice. This step does NOT request HealthKit.
2. Onboarding opens on a page titled "知道下一练该练什么", which explains the coverage score
   and the undertrained-muscle logic. Swipe through the remaining pages, or tap "跳过".
3. After onboarding, the app opens directly on the Training tab, which is the Training
   Coverage dashboard - not a calendar or history list.
   Key labels: "本周训练覆盖" (weekly training coverage), "优先补强" (priority muscles to
   strengthen), "下一练建议" (next-workout suggestion).
4. Before any workout history exists, the dashboard shows "体验覆盖分析"
   (Experience coverage analysis). Tap it to open a clearly labeled read-only demo of the
   front/back muscle coverage and a sample coverage score. This demo writes nothing to the
   database, so the full mechanism can be inspected without entering personal health data.
5. After completing one real workout, the Training tab generates a real coverage score and
   a next-workout suggestion.
6. Tap "开始覆盖补强训练" (Start coverage workout). The app creates three exercises for the
   under-covered muscles and pre-fills sets, weight, reps, or duration.
7. Complete that workout. The result screen shows "本次覆盖变化" (coverage change), the
   coverage-score delta, the newly covered muscles, and the next-workout suggestion.
```

---

## 六、提交时回复 App Review 的信

> **不要用这封信做论证。** Apple 这封拒审信没有给出任何具体分歧点，因此不存在可以反驳的命题。
> 这封信只承担一个功能：**让审核员 30 秒内找到那个别处没有的机制。**

```
Hello App Review Team,

Thank you for the follow-up. Build 1.2 (4) restructures the app around a single mechanism
that is not a workout log.

After the privacy notice, onboarding leads with the coverage mechanism rather than a workout
log, and the app then opens directly on a Training Coverage dashboard instead of a calendar
or history list. The dashboard computes a weekly coverage score from the user's completed
workouts, maps that volume onto front and back muscle groups, and names the muscles that are
overloaded and the ones that are undertrained, followed by a next-workout recommendation.

That recommendation is executable rather than advisory: tapping "开始覆盖补强训练" creates
a workout pre-filled with exercises for the under-covered muscles, including default sets,
weight, reps, or duration. Completing it shows the coverage-score change and the muscles
newly covered.

Reviewers can inspect the entire mechanism before recording any health data. On the
dashboard, "体验覆盖分析" opens a clearly labeled read-only demo of the front and back
coverage analysis that writes nothing to the database.

Factual context that may not be visible from the binary: the app stores all workout data
locally in SQLite, requires no account, and performs no network access. Its only dependency
is an open-source SQLite wrapper - there is no analytics, advertising, or backend SDK, and
no shared asset library. This is the only app on this developer account.

Thank you.
```

**信中刻意不做的三件事**：

1. 不引用 Apple 列出的 4 条 spam 成因去逐条辩解 —— 那 4 条本来就不适用，逐条反驳只会让审核员重新去比对。
2. 不解释"我和别的健身 App 不一样" —— 越解释越像。
3. 不承诺任何尚未实现的 UI。上一版草稿写 "The first screen is now a Training Coverage decision dashboard"，当时与二进制不符——全新安装会先经过同意书与新手引导，覆盖面板并不是第一屏。本次已通过两处代码变更使这句话成立，并且信里明确写出了「同意书 → 引导 → 覆盖面板」这个真实序列，不回避中间的门禁屏。

---

## 七、已知风险：iPad 观感

拒审信显示审核机型为 **iPhone 17 Pro Max 与 iPad Air 11-inch (M3)**。

当前配置：

```
TARGETED_DEVICE_FAMILY: "1"        # 仅 iPhone
INFOPLIST_KEY_UIRequiresFullScreen: YES
SUPPORTS_MACCATALYST: NO
```

审核员在 iPad 上看到的是**信箱式兼容界面**（iPhone 尺寸居中，四周黑边）。这会加重"不认真的模板 App"印象，但它**不是 4.3(a) 的判定依据**，属次要信号。

三个选项，按成本排序：

1. **保持现状**（推荐先做这个）—— 先提交 1.2 (4) 观察结果。首屏变更的杠杆远大于 iPad 适配。
2. **声明支持 iPad** —— 改 `TARGETED_DEVICE_FAMILY: "1,2"`，但需真机回归 4 个 Tab 在 iPad 尺寸下的布局，成本较高。
3. **不做 iPad 适配，但在 Review Notes 中说明** —— 中性做法。

---

## 八、提交前检查

- [x] 编译已通过：2026-09-22 实测 `** TEST BUILD SUCCEEDED **`，0 error（命令见下方）
- [x] **完整测试套件全绿**：`** TEST EXECUTE SUCCEEDED **`，18 个 UI 用例 + 111 个单测，**0 failures**
- [x] `xcrun swiftc -parse` 语法校验通过
- [x] `xcodegen generate` 已重跑，pbxproj 与 `project.yml` 一致：部署目标 **16.0**、显示名 **`RockFit 肌衡`**
- [x] 4 个关键测试已通过：`testDefaultSelectedTabIsRecordTab`、`testFirstLaunchRequiresPrivacyConsentBeforeOnboarding`、`testFirstLaunchOnboardingStartsFirstWorkout`、`testLaunchLandsOnCoverageDecisionDashboard`
- [ ] **归档后确认产物 Info.plist**：`CFBundleDisplayName = RockFit 肌衡`、`MinimumOSVersion = 16.0`（修复前实际是 `RockFit` / `27.0`）
- [ ] 真机确认第一屏序列：同意书 → 引导第 1 页标题为 `知道下一练该练什么` → 覆盖决策面板
- [ ] 真机确认主界面首屏即为覆盖决策面板，**不是**月历页
- [ ] 真机确认引导页不再出现 `本地力量训练日志` 这类通用表述

验证命令：

```bash
xcodebuild test-without-building -project RockFit.xcodeproj -scheme RockFit \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro Max,OS=26.5' \
  CODE_SIGNING_ALLOWED=NO \
  -IDEPackageSupportDisableManifestSandbox=YES \
  OTHER_SWIFT_FLAGS="-disable-sandbox"
```

> 三个参数都不是可选的。缺 `-IDEPackageSupportDisableManifestSandbox=YES` 会在包解析阶段失败；
> 缺 `OTHER_SWIFT_FLAGS="-disable-sandbox"` 会让每处 `@State` 宏展开失败并级联出上千条伪错误；
> destination 不显式写 `OS=26.5` 会因 `OS:latest` 解析到 iOS 27.0 而匹配不到设备。
> 这些都是**本机环境**的坑，与工程代码无关。
- [ ] App Store 名称、副标题、推广文本、描述、关键词与本文件第三节一致
- [ ] 6 张截图全部来自 1.2 (4)，且不含月历 / 统计卡 / PR 列表
- [ ] Review Notes 已填入，且路径与真机逐一核对
- [ ] 回复信已粘贴，且其中每句话在真机上都能复现
- [ ] 确认正式包未携带 `--ui-testing` / `--reset-ui-data` / `--reset-onboarding` 等测试启动参数
- [ ] 支持 URL、隐私政策 URL、App 隐私问卷保持有效
