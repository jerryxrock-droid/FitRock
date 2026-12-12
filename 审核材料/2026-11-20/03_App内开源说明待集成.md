# App 内开源说明待集成

状态：仅供集成的材料，尚未修改 SettingsView。

建议入口：设置 → 开源与图片来源。

## MuscleMap
RockFit 使用 Melih Colpan 开发的 MuscleMap 代码及人体肌肉矢量路径，用于人体肌群选择和训练覆盖可视化。

项目：https://github.com/melihcolpan/MuscleMap

许可：MIT License。完整原文见本包 licenses/MuscleMap-LICENSE.txt。集成时应在 App 内展示完整文本或提供本地可阅读页面，不能仅放外链。

实际使用版本：待核验。不要把本包下载快照的上游 commit 当成项目实际引入版本。

## SQLite.swift
RockFit 使用 Stephen Celis 的 SQLite.swift 访问本机 SQLite 数据库。

项目：https://github.com/stephencelis/SQLite.swift
当前 Package.resolved：0.16.0 / 964c300fb0736699ce945c9edb56ecd62eba27a3。
完整原文见 licenses/SQLite.swift-LICENSE.txt。

## 训练图示说明
人体图用于解释动作关联肌群及已记录训练的覆盖情况，是示意映射，不代表肌肉力量、恢复状态或医学检查结果。

## 集成验收
- 保留第三方源文件中的版权声明。
- App离线时仍能阅读两个组件的完整许可。
- 文案不使用“所有图形自主原创”“没有第三方素材”等说法。
- 集成后从最终归档安装验证；文档存在不算完成。
