# Card Rogue — Game Design Document

**Version:** 0.2 · **Updated:** 2026-12-22 · [Features](#feature-index) · [Decisions](#decisions) · [Change log](#change-log)

## Summary
《Card Rogue》是一款纯玩法驱动的构筑爽杀型回合制卡牌肉鸽游戏，玩家从 4 枚初始核心芯片中择一开局，在 3 个区域约 13 个节点（20~30 分钟）内持续抓取卡牌、变异词条与核心模块。战斗融合「1 熵切态触发相变」「4 格星象时间轴改写与超频重叠」「共享 2D 6×3 站位与地面反应」「狂野过载狂暴」四大机制，通过手牌保留与主动弃牌规划多米诺连招清场。单局以击败区域 3 终局 Boss 通关，或生命归零失败结束并解锁进阶难度。

| | |
|---|---|
| Genre and camera | 2D 回合制构筑卡牌（40° 俯视 6×3 透视战场：左 3×3 我方 / 右 3×3 敌方） |
| Audience | 偏好高协同构筑、空间连锁与风险博弈的核心卡牌肉鸽玩家 |
| Platforms and input | PC（桌面端），鼠标点击/拖拽出牌与键盘快捷键 |
| Session | 单局约 20~30 分钟（3 区域 / 13 节点） |
| Engine | Godot 4.8-stable（GDScript 强类型；纯规则核与 UI 解耦，支持 headless 无头模拟） |
| Scope | 原型与垂直切片重构：先完成规则核与无头平衡模拟，再接入战斗 UI 与完整单局流程 |
| References | 《怪物火车》《小丑牌》的滚雪球乘区与变异词条；《杀戮尖塔》的明牌意图与三选一肉鸽闭环；《陷阵之志》的网格推拉碰撞与攻击红框预警 |

## Pillars
1. **爽杀引擎构筑（B 档爽感）。** 前期保留资源规划压力，中后期靠卡牌变异词条、核心模块与环境乘区滚出破格连招；排除纯抠血算术与无限拖回合回血。
2. **1 熵切态即相变。** 主元素切换付出 1 熵成本，切换瞬间触发当前元素的相变红利并解锁对应元素专属牌；排除“每回合免费无代价任切元素”的万金油做题手感。
3. **天地双层环境改写与重叠。** 天层星象（当前 + 后 3 回合明牌）与地层 18 格（6×3）标记皆可被卡牌主动改写、同系升阶超频与异系重叠反应；排除“新标记直接覆盖旧标记”的浪费设计。
4. **狂野过载走钢丝。** 过载条（0%~100%）鼓励卡在 60%~99% 临界区贪倍率，或故意拉爆 100% 触发「失控狂暴」爆发清场；排除“过载跳过下回合罚站”的心流打断。

## Core loop
```
选初始核心芯片 → 区域节点推进（普通/精英/商店/改装台/Boss） → 战斗内切态/铺场/碰撞/狂暴清屏 → 三选一抓卡/变异/模块/删牌提纯 → 迎接机制 Boss
```
- **Seconds:** 观察 4 格星象与地面红框预警 → 决定是否花 1 熵切态吃相变红利 → 按 Op 管线打出增幅/地形/位移碰撞/爆发牌 → 回合末主动弃 0~2 张保留核心手牌（见 [combat-pipeline](features/combat-pipeline/design.md)、[element-phase-shift](features/element-phase-shift/design.md)、[environment-tactics](features/environment-tactics/design.md)、[overload-overdrive](features/overload-overdrive/design.md)）。
- **Minutes:** 击败战斗/精英获取卡牌、变异词条或核心模块，在商店删牌提纯并在改装台复制神牌（见 [run-and-builds](features/run-and-builds/design.md)）。
- **Session and between sessions:** 3 区域 13 节点完成 20~30 分钟冲刺；通关后解锁进阶难度阶梯（Ascension 1~10）与固定种子复现挑战。

## Feature index

| Feature | Status | Scope | Summary | Docs |
|---|---|---|---|---|
| Combat pipeline | designed | MVP | 5 阶段固定结算管线、×100 整数尺度、统一 Op 解释器队列、手牌保留与弃 0~2 张 | [design](features/combat-pipeline/design.md) |
| Element phase shift | designed | MVP | 3 系元素（动/热/重）、卡牌三重归属、1 熵切换与相变红利联动 | [design](features/element-phase-shift/design.md) |
| Overload and overdrive | designed | MVP | 0~10000 过载条、60%~99% 临界增伤、100% 失控狂暴爆发与碎盾反噬 | [design](features/overload-overdrive/design.md) |
| Environment tactics | designed | MVP | 4 格明牌星象与超频重叠、共享 2D 6×3 站位、四方向牛顿摆撞击、向心聚拢、红框预警与地面反应 | [design](features/environment-tactics/design.md) |
| Run and builds | designed | MVP | 3 区域 13 节点、4 初始核心芯片、6+1 流派引擎、10 变异词条、16 核心模块与进阶阶梯 | [design](features/run-and-builds/design.md) |

## Milestones
1. **M1, 规格与数据层:** 完成 6 份机制规格文档、9 份 ×100 整数 JSON 数据表、强类型 DataLoader 与 Schema 校验测试 · done when: `check_docs.py` 零报错且 `godot --headless` 导入、编译检查与 `test_data_loader.gd` 全通过。
2. **M2, 纯规则核与无头模拟:** 完成无 UI 依赖的 `src/core`（RefCounted）与 `src/sim` 策略 Bot 批跑工具 · done when: 4 套初始核心固定种子复现哈希一致、卡池守恒与死循环上限单测通过，50 场模拟输出胜率/剩血/剩熵/回合数基线。
3. **M3, 战斗垂直切片:** 完成 Godot 4 战斗场景（6×3 透视地板红框、4 格星象条、过载狂暴反馈、切态相变、手牌拖拽与弃牌选择） · done when: 可在编辑器或运行窗完整手打一局区域 1~Boss 战斗且无 `SCRIPT ERROR`。
4. **M4, 完整 3 区域单局闭环:** 接入节点地图、星象倾向分支、商店/改装台/变异复制、Boss 轮换与进阶难度 · done when: 完整跑通 20~30 分钟 3 区域单局并支持存档断点与种子复现。

## Decisions

| ID | Date | Decision | Alternatives considered | Why | Affects |
|---|---|---|---|---|---|
| D-001 | 2026-12-22 | 完全剥离世界观、剧情、台词与横版探索，从零用 Godot 4.8 重构纯玩法卡牌肉鸽 | 搬运原资料包剧情与探索流程 | 聚焦核心构筑与战斗验证，避免无关资产耦合 | [combat-pipeline](features/combat-pipeline/design.md) |
| D-002 | 2026-12-22 | 体验定位取 B 档：构筑爽杀偏多（前紧后爽、引擎滚雪球） | A 精算压迫；C 均衡型 | 优先满足上瘾与高差异化构筑爆发感 | [run-and-builds](features/run-and-builds/design.md) |
| D-003 | 2026-12-22 | 首期收束为 3 系元素（动能 / 热能 / 重力）做深 | 4 系（+电磁）；原案 7 系 | 防止卡池稀释与机制撞车（如动能/气压重复击退） | [element-phase-shift](features/element-phase-shift/design.md) |
| D-004 | 2026-12-22 | 单局时长目标 20~30 分钟（3 区域 / 13 节点） | 8~12 战极简循环；60 分钟长局 | 匹配高复玩肉鸽节奏，让区域 2 起飞与区域 3 爽杀清晰分段 | [run-and-builds](features/run-and-builds/design.md) |
| D-005 | 2026-12-22 | 主元素切换默认耗 1 熵，切换触发相变红利，并支持天地双层环境改写与重叠 | 免费任切；纯涨过载切换；新标记覆盖旧标记 | 解决免费乱切导致万金油做题的问题，拉开单系专精与跨系变奏流派 | [element-phase-shift](features/element-phase-shift/design.md), [environment-tactics](features/environment-tactics/design.md) |
| D-006 | 2026-12-22 | 共享 1D 6 格站位（`0..5`），纯卡牌驱动位移（不送免费步）（2026-12-23 由 D-010 升级为 2D 6×3） | 我方固定左侧；每回合免费走 1 格 | 保持“一切靠打牌解决”的纯粹感，最大化反冲/撞墙/友军误伤交互 | [environment-tactics](features/environment-tactics/design.md) |
| D-007 | 2026-12-22 | 重做过载为「0~100% 临界增伤 + 拉爆进入狂野失控狂暴」 | 保留旧稳定度罚站机制；首期砍掉过载 | 消除罚站打断心流，把惩罚改造成高风险爆发与自爆流引擎 | [overload-overdrive](features/overload-overdrive/design.md) |
| D-008 | 2026-12-22 | 开局 4 选 1 初始核心芯片（自带被动 + 10 张起手牌），所有战斗内回血卡强制 `exhaust: true` | 白板起手；无限可用回血卡 | 开局 1 分钟建立流派手感与复玩差异；杜绝留残血怪无限拖回合奶满 | [run-and-builds](features/run-and-builds/design.md), [combat-pipeline](features/combat-pipeline/design.md) |
| D-009 | 2026-12-22 | 基于首轮 1,400 场无头模拟结果，将玩家基础生命回调至 `6500`、抬升敌人攻防曲线、修正重力井内已锚定目标被重复拉拽无限触发超重弹珠的漏洞并设坍缩上限 4 层、降低 `instant_shift` 过载至 10% | 保持 `10000` 血量与旧锚定逻辑 | 首轮基线显示整体偏松、`singularity` 无限触发超重弹珠、`phase_prism` 过载误自爆 | [combat-pipeline](features/combat-pipeline/design.md), [environment-tactics](features/environment-tactics/design.md), [run-and-builds](features/run-and-builds/design.md) |
| D-010 | 2026-12-23 | 战场升级为 2D 6×3（左 3×3 我方 / 右 3×3 敌方，`tile = y×6+x`），四方向位移 + `pull_to_center`，40° 俯视背景逐图标定透视网格，顶部信息栏承担常驻血条/意图 | 维持 1D 6 格横排；单张通用网格不随背景标定 | 横排 6 格纵深不足、遮挡与站位决策单薄；纵深排位让躲红框/聚怪/友伤更有空间 | [environment-tactics](features/environment-tactics/design.md), [combat-pipeline](features/combat-pipeline/design.md), [CHANGELOG](CHANGELOG-2026-12-23-2d-grid.md) |
| D-011 | 2026-12-23 | 建立全局 UI Z-Index 分层表（舞台 0..10 / HUD 20..35 / VFX 45 / 悬停 55 / 模态 80..100）、敌人逐名串行演播、近战 2D 越线追击 AI、`emp_field` 干扰场与 `move_to_tile` 双向换位卡池 | 敌人同步瞬间结算；近战原地挥空；仅靠后退牌 | 修复结算穿层与悬停黑框、杜绝主角后退无敌、迫使玩家主动换位并形成进退闭环 | [combat-pipeline](features/combat-pipeline/design.md), [environment-tactics](features/environment-tactics/design.md) |

## Open questions
- **Assumptions to confirm:**
  - `[ASSUMPTION]` 默认玩家基础生命 `6500`、基础熵上限 `4`、初始站位格 `7`（x=1, y=1 中排中间）、单场战斗无护盾硬上限（见 [combat-pipeline](features/combat-pipeline/design.md) 与 [environment-tactics](features/environment-tactics/design.md)）。
  - `[ASSUMPTION]` 狂野狂暴触发后，本回合全牌减 1 费（最低 0）且造成伤害 ×200%，但护盾清零且下回合开始前禁获盾、敌方回合受伤 ×200%、回合末洗入 1 张 `overheat_residue`。
  - `[ASSUMPTION]` 碰撞基础伤害设为 `400`，超导弹射轨每次额外滑动 +1 格并附加撞击伤（待 M2 无头模拟验证数值区间）。
- **Risks:**
  - **纯卡牌位移卡手风险：** 若起手/抽牌缺少位移牌，玩家可能无法躲避红框。缓解：每套起手固定至少 3~4 张位移/推拉牌 + 手牌保留托底，并在 M2 无头模拟中统计“因无位移吃满红框”比例。
  - **三相变奏或弹珠回熵无限循环风险：** 切态/碰撞回熵可能导致单回合无限出牌。缓解：统一 Op 队列设深度上限 `100`，关键回熵模块设每回合触发上限（如每回合 2 次），待 M2 模拟压力测试。
  - **失控狂暴数值过强或暴毙率过高风险：** 在 M2 用 4 套核心策略 Bot 跑 50/500 场核对胜率（目标 55%~75%，中后期成型局允许多回合爽杀）、剩余血量与狂暴触发率。

## Change log
**0.1 (2026-12-22):** 首版定稿，完成 5 份核心机制 design.md 与 D-001~D-008 决策记录。
**0.2 (2026-12-22):** 首轮平衡校准（D-009），同步调整基础血量、重力井锚定颤伤与 10 种敌人数值。
**0.3 (2026-12-23):** 2D 6×3 透视战场重构（D-010），见 [CHANGELOG-2026-12-23-2d-grid](CHANGELOG-2026-12-23-2d-grid.md)。
**0.4 (2026-12-23):** 2D 战场两批升级（D-011）：全局 UI Z-Index 分层、敌人逐名串行演播、近战 2D 追击 AI、`emp_field` 干扰场与 `move_to_tile` / `tactical_dash` / `forward_lunge` 双向位移闭环。
