# Combat pipeline

**Status:** designed · **Updated:** 2026-12-22 · [GDD](../../GDD.md)

定义回合制卡牌战斗的数值尺度、牌区规则、5 阶段固定结算管线、伤害公式与统一 Op 解释器词汇表。该模块是纯规则核（`src/core`）的根基，保证无 UI、可固定种子完整复现。

## Rules
1. **数值尺度：** 生命、伤害、护盾、过载值、持续伤害均采用 `×100` 整数尺度（允许 `50` 的整倍数用于百分比折算前基数）；熵（EP）与费用采用小整数（常规 0~8）；百分比系数直接存整数（如 `150` 表示 150%）。
2. **牌区与洗牌：** 每张卡牌实例拥有全局唯一 `instance_id`，任意时刻只属于一个牌区（`draw_pile` / `hand` / `limbo` / `discard_pile` / `exhaust_pile`）。洗牌必须使用独立 `RandomNumberGenerator` 实例执行 Fisher-Yates 洗牌（`randi_range(0, i)` 含上界）。
3. **打出原子性与 Limbo 区：** 出牌前先校验合法性（费用、归属、目标与射程、召唤上限）；校验通过后一次性扣费并将牌移入 `limbo` 区，按 FIFO 队列顺序执行 `ops` 与触发器（单次出牌队列最大执行上限 `100` 步，超限立即截断并写日志），结算完成后再移入 `discard_pile` 或 `exhaust_pile`（避免抽牌效果把自己洗回牌堆）。
4. **5 阶段固定回合管线：**
   1. **回合开始：** 推进 4 格星象队列（第 1 回合取队首；后续回合移至下一格）→ 结算地面标记（火/熔岩真伤、奇点井吸附与压伤等）→ 轨道召唤物按入场顺序自动执行 → 回复 EP 至当前上限并叠加已就绪的电容储存 EP（并解除上一回合的狂暴禁盾）→ 抽牌（第 1 回合抽 `5` 张，后续每回合抽 `3` 张，达手牌上限 `10` 立即停止抽牌）。
   2. **玩家操作：** 可任意次支付切换成本切换主元素（见 [element-phase-shift](../element-phase-shift/design.md)）或打出合法手牌；每次出牌按 Op 列表顺序结算（推荐数据编排顺序：增幅/状态 → 伤害/位移 → 地面/星象 → 抽牌/回熵 → 护盾）。
   3. **结束回合（主动弃牌）：** 玩家从剩余手牌中选择 `0`~`2` 张弃掉（可触发带 `vent_discard` 变异的弃牌效果），其余手牌全部保留至下回合。
   4. **敌方行动：** 规则核保持纯同步执行，按 `tile` 顺序为每名敌人输出 `enemy_action_start` / `enemy_move` / `enemy_attack` / `enemy_shield` / `tile_placed` / `enemy_action_end` 事件边界与增量快照，全部结束后发 `eot_settlement` 与 `turn_start`；表现层进入 `ui_mode = "enemy_turn"` 逐名串行演播（每名约 `0.5~0.7s`，支持 Space/Enter/点击加速，协程由 `_playback_generation` 保护）。若回合初近战敌人的攻击红框无法覆盖玩家且配置了 `pursuit_steps > 0`（未被定身），意图锁定为明牌「前压追击」并沿 2D 最短路径越过中线推进 + 获得追击护盾，保留 `action_index` 使下回合立刻近身重击；若回合初已在射程内而玩家本回合主动躲开/击退，则该次攻击正常 `dodged` 落空。
   5. **回合末结算：** 结算单位身上的点燃等持续伤害 → 若本回合触发了失控狂暴，过载归零并洗入 1 张 `overheat_residue` 到弃牌堆（若 `overheat_residue` 留在手中则造成自伤 `400`）→ 衰减星象锁、地面标记持续回合、敌我状态与临时增幅回合数。
5. **统一伤害公式：**
   - `universal`（通用牌）伤害：`floor(base * overdrive_out_pct / 100 * buff_pct / 100)`，**跳过**元素系数、弱点/抗性、星象系数与临界元素增伤。
   - `form` / `element`（非通用牌）伤害：`floor(base * elem_pct / 100 * weak_resist_pct / 100 * weather_pct / 100 * crit_pct / 100 * overdrive_out_pct / 100 * buff_pct / 100)`。
   - 目标承伤阶段：先计算破盾/穿盾（`sunder` 扣减等效护盾、`pierce_percent` 无视百分比护盾、`ignore_shield` 完全无视护盾），再乘目标易伤（如坍缩、白炽、狂暴敌方回合受伤 ×200%），先扣护盾再扣生命。
6. **回血消耗纪律：** 所有包含 `heal` Op 的战斗卡牌必须设置 `exhaust: true`，防止留残血小怪无限拖回合恢复满血。

## Numbers
| Name | Value | Unit | What to watch in playtests |
|---|---|---|---|
| `player_base_hp` | 6500 | hp (×100) | 区域 1~3 平均战损是否保持紧迫感 |
| `player_base_ep_max` | 4 | EP | 配合切态 1 熵与回熵牌是否卡手 |
| `starter_deck_size` | 10 | cards | 开局 2 回合循环效率 |
| `draw_turn_1` | 5 | cards | 第 1 回合是否稳定摸到位移+反应组件 |
| `draw_per_turn` | 3 | cards | 保留机制下是否容易爆手牌上限 |
| `hand_cap` | 10 | cards | 抽牌溢出停止触发频率 |
| `max_manual_discard` | 2 | cards | 每回合滤牌速度与泄放变异收益 |
| `max_summons` | 2 | summons | 轨道召唤物数量上限 |
| `max_queue_steps` | 100 | ops | 防止无限回熵/触发器死循环 |
| `weak_mult_pct` | 150 | % | 弱点打击反馈是否明确 |
| `resist_mult_pct` | 50 | % | 抗性是否逼出切态或破防 |
| `shield_cap` | 0 (无上限) | shield (×100) | 废除旧版 2000 硬上限，观察叠盾流强度 |

## Official Op vocabulary
| Op | Core parameters | Effect summary |
|---|---|---|
| `damage` | `value`, `target`, `hits`, `pierce_pct`, `sunder`, `ignore_shield`, `bonus_if_burning_pct`, `bonus_if_no_shield_pct`, `bonus_if_displaced_pct`, `bonus_if_in_well_pct`, `bonus_per_element_played` | 造成伤害并按规则计算公式与护盾 |
| `shield` | `value` | 玩家获盾（狂暴禁盾期间失效） |
| `dodge` | `value` | 获得闪避层数，抵消下一次敌方攻击 |
| `heal` | `value` / `percent` | 回复生命（所在卡牌必须 `exhaust: true`） |
| `gain_ep` | `value` | 当前回合回复 EP（可临时超出上限） |
| `draw` | `value` | 抽牌至手牌上限 |
| `next_cost_minus` | `value`, `scope_filter` | 下张匹配卡牌费用减免 |
| `next_damage_bonus_pct` | `value`, `scope_filter` | 下张匹配攻击牌增伤百分比 |
| `capacitor_arm` | `turns`, `bonus_pct` | 开启余熵电容，记录未用 EP 并在到期回合初释放 |
| `add_overload` | `value` | 增加过载值（达 10000 触发狂野狂暴） |
| `vent_overload` | `mode`, `ratio_pct` | 清空当前过载并按比例转为护盾/炮击伤害/EP |
| `self_damage` | `value`, `ignore_shield` | 造成自伤（用于背水/过热残渣） |
| `shift_element` | `element`, `free`, `double_bonus` | 切换主元素，可指定免费或双倍相变红利 |
| `dual_element_resolve` | `value` | 若本回合切过态，使形态牌依次结算前后双元素效果 |
| `move_self` | `delta`, `direction?` | 玩家在 6×3 战场位移；无 `direction` 时 `delta>0` 朝最近敌人、`delta<0` 远离最近敌人；`direction`=`left/right/up/down` 时沿该方向（负 delta 反向） |
| `move_to_tile` | `max_steps`, `forward_bonus_dmg_pct?` | 玩家选曼哈顿距离 `1..max_steps` 内的任意空位 2D 自由换位；若移动后距最近敌人更近，本回合下张攻击牌伤害增加 `forward_bonus_dmg_pct%`（如 `tactical_dash` 战术滑步） |
| `push` | `value`, `target`, `direction?` | 将目标远离玩家击退（或沿指定方向），多目标远→近结算并触发牛顿摆碰撞 |
| `pull` | `value`, `target`, `direction?` | 将目标朝玩家拉近（或沿指定方向），多目标近→远结算并触发牛顿摆碰撞 |
| `pull_to_center` | `center`, `radius`, `steps`, `target` | `center`=`target_tile`(需选格)/`player`/`enemy_tile`；把曼哈顿 `radius` 内敌人逐格向中心拖拽至多 `steps` 步、不越过中心；`target`=`all_enemies`/`enemy` |
| `spawn_obstacle` | `obstacle_id`, `turns`, `target` | 在空格生成力场墙或铁桶障碍 |
| `place_tile` | `tile_id`, `turns`, `target` | 铺设地面标记（同系升阶、异系反应） |
| `apply_status` | `status`, `value`, `turns`, `target` | 附加状态（`burn`, `weaken`, `vulnerable`, `collapse`, `no_shield`, `anchor_self`, `burn_mult_turn`, `next_thermal_extra_turn` 等） |
| `detonate_burn` | `mult_pct`, `target` | 引爆目标剩余点燃总量并清除（富氧下翻倍） |
| `spread_burn` | `range_tiles`, `target` | 将目标点燃扩散至相邻或全体敌人 |
| `strip_shield` | `value`, `all` | 剥除目标护盾（`value: -1` 表示清空） |
| `rewrite_weather` | `weather_id`, `slot_offset`, `turns` | 改写星象槽；同象自动超频升阶 |
| `lock_weather` | `turns` | 锁定当前星象持续指定回合 |
| `advance_weather` | `steps` | 提前推进星象队列 |
| `summon` | `summon_id`, `turns` | 召唤轨道单位（超过 2 个时替换最早入场者） |
| `dismantle_summon` | `draw`, `gain_ep` | 拆解最早召唤物换取抽牌与 EP |

## Edge cases
- 玩家在出牌过程中将自身血量降到 `<= 0`（如背水），立即终止队列并判负。
- 目标在多段攻击（`hits > 1`）中途死亡时，剩余段数自动 fizzle，不崩溃、不错误触发死后重复计算。
- 队列步数超过 `100` 时立即清空剩余待执行队列并记录 `TRIGGER_LOOP_CAP`。
- `overheat_residue` 强制 `uncollectible: true` 且 `exhaust: true`，仅由狂暴回合末洗入。
- 手牌已达 `10` 张时抽牌直接停抽，多余牌留在 `draw_pile` 顶部不烧毁。

## Open questions
- `[ASSUMPTION]` 无护盾硬上限（`shield_cap = 0`）若在 M2 模拟中导致龟缩流过于安全，可按回合末衰减百分比调整而非加死上限。

## Global UI Z-Index hierarchy
- **舞台内部（`_arena_panel.z_index = 0`）：** 背景 `0` → 背后氛围 `1` → 网格与红框 `2` → 地面特效/干扰场 `3` → 召唤物 `4` → 单位 `5..7`（按排深）→ 行动中敌人 `8` → 悬停单位 `9` → 前景氛围粒子 `10`。
- **常驻 HUD 与手牌（`20..35`）：** 顶部栏与左右单位信息卡 `20`、临时提示条 `22`、底部控制台与扇形手牌 `25`（卡牌相对 `0..10`，悬停后总层级 `<= 35`）、`CardPreviewPopup = 35`。
- **瞬时演出与悬停详情：** `VfxLayer = 45`、`_tooltip_panel = 55`。
- **全屏模态浮层（`BattleScreen` 直接子节点，根节点 `z_index = 0`）：** `_pile_viewer = 80`、`_log_overlay = 85`、`_settings_overlay = 90`、`_setup_overlay = 95`、`_result_overlay = 100`。

## History
- 2026-12-22: designed.
- 2026-12-22: `player_base_hp` 从 `10000` 校准为 `6500`（D-009）。
- 2026-12-23: `move_self` / `push` / `pull` 支持 2D 方向，新增 `pull_to_center`（D-010）。
- 2026-12-23: 新增全局 UI Z-Index 分层表、敌人依次串行演播事件边界、`move_to_tile` Op 与追击 AI 结算规则（D-011）。
