# Environment tactics

**Status:** designed · **Updated:** 2026-12-22 · [GDD](../../GDD.md)

定义「天层星象时间轴（4 格明牌 + 超频重叠）」与「地层共享 2D 6×3 站位（纯卡牌四方向位移 + 牛顿摆碰撞 + 向心聚拢 + 地面标记升阶与反应）」，让每张牌既能打数值，也能重塑战场规则。

## Rules
### 天层：4 格星象时间轴
1. 每场战斗依据当前区域 `weather_pool` 权重洗出 `12` 张星象袋（耗尽重洗），UI 始终预报**当前 + 后 3 回合**（共 4 格）。
2. 每回合开始前推进至下一格星象；若 `lock_turns > 0`，保持当前星象不变并扣减锁定回合数。
3. **改写与超频重叠：** 使用 `rewrite_weather` 改写指定槽位时：
   - 若目标槽位已是**同一种基础星象**（如已是 `heatwave` 再打入 `heatwave`），触发**超频升阶**为对应的 `overclock_id`（如 `solar_storm`，热能 `×300%` 并附带点火溅射），持续 `2` 回合。
   - 若为不同基础星象，直接改写目标槽位为新星象（若同时持有 `weather_harmonizer` 模块，则额外保留原星象增益 1 回合）。
4. **7 种基础星象（与超频态）均带双向机制：** 涵盖 `calm`（多抽牌）、`heatwave`（热能 ×2 / 全场灼烧 + 过载）、`rich_oxygen`（热能 ×1.5 / 火格持续 +1 / 遇火爆燃）、`gale`（动能 ×2 + 碰撞溅射 / 获盾 -30%）、`heavy_gravity`（重力 ×2 + 位移翻倍 / 出牌 +10% 过载）、`cold_snap`（热能 ×0.5 + 熵上限 -1 / 出牌 -15% 过载降温）、`aurora`（0 熵切态 + 相变红利翻倍）。

### 地层：共享 2D 6×3 战场（`0..17`）
1. **实体占格：** 玩家、敌人与障碍物（`force_wall`、`barrel`）共享 `grid_width 6 × grid_height 3 = 18` 格，编号 `tile = y × 6 + x`；`x = 0..2` 为玩家侧 3×3、`x = 3..5` 为敌方侧 3×3；`y = 0` 后排、`y = 2` 前排。玩家默认站 `tile 7`（x=1, y=1）。常规单位占 `1` 格，巨型 Boss（如 `boss_sweeper`）占**同一行**相邻 `2` 格（不得跨行，数据加载器校验）；轨道召唤物（最多 `2` 个）悬浮不占地面格。
2. **纯卡牌四方向位移与自由换位：** 玩家没有每回合免费移动步数，必须依靠 `move_self` / `move_to_tile` / `push` / `pull` / `pull_to_center` 调整站位或挪开敌人。默认 `push` 远离玩家、`pull` 朝向玩家（主轴方向，平局取横向），可选 `direction: left/right/up/down`；`move_self` 不指定方向时 `delta > 0` 朝最近敌人、`delta < 0` 远离最近敌人；`move_to_tile` 允许玩家点选曼哈顿距离 `1..max_steps` 内任意空位实现 2D 自由换位，且主动前压靠近最近敌人时可触发 `forward_bonus_dmg_pct`（如 `tactical_dash` +25% 伤）。三套及以上起手核心卡组共享 `pulse` / `forward_lunge`（前冲不击退）/ `backdraft` / `tactical_dash` / `hard_shell` / `phase_blink` 双向进退闭环。
   - **向心聚拢 `pull_to_center`：** 以 `center`（`target_tile` 选格 / `player` / `enemy_tile`）为中心，把曼哈顿 `radius` 内的敌人逐格朝中心拖拽至多 `steps` 步，绝不越过中心；被占格挡住时双方各吃一次聚拢碰撞伤。「微型重力井」= 铺重力井 + 半径 1 内敌人向井心拖 1 格（入井触发超重弹珠）。
3. **3 档射程（曼哈顿距离）：** `close`（距玩家 `1..3`，中排中央可够到整列敌方前沿）、`mid`（`1..5`，中排中央可够到全部敌方格）、`global`（任意格，含铺地/障碍/召唤/天象/终结技）。AOE 牌默认命中全体敌方或指定方向整排。
4. **牛顿摆连环撞击：**
   - 位移按 `1` 格一步推进；每踏入一格立刻触发该格的地面效果（`fire` / `lava` 灼烧、`gravity_well` / `singularity_well` 急停并吃压伤、`accel_rail` / `hyper_rail` 额外同向滑行 `1` 或 `2` 格）。
   - 撞到战场四边边界墙（`x < 0`、`x > 5`、`y < 0`、`y > 2`；行尾不会绕到下一行）：停止，吃 `400` 撞墙伤。2 格宽 Boss 以整体占格检测前沿格。
   - 撞到其他单位或障碍物：双方各吃 `400` 碰撞伤（`iron_barrel` 铁桶受撞会额外碎裂并造成范围爆伤），剩余位移格数**顺延传递给被撞单位**继续推动。
   - `anchor_self` 或 `gravity_well` 免疫位移时，急停并只吃单次撞击伤。
5. **红框攻击预警、近战 2D 追击与友军误伤：** 敌人行动表的 `range_pattern` 在玩家回合内提前以红框标注对应目标格（2D）：`front_N`（朝玩家一侧、距前沿格曼哈顿 ≤ N 的格）、`line_left`（本排直线贯穿至障碍）、`global_player`、`player_and_adj`（玩家格 + 四邻域）、`locked_tiles`、`tiles_0_1_2` / `tiles_0_1_2_3`（玩家所在排的前 3/4 格）、`row`（自身整排）、`player_row`、`player_col`、`all`。
   - **近战 2D 越线追击（防退后无敌）：** 为近战/短距敌人（`riot_unit` 1 步/+250 盾、`raider_unit` 1 步/+200 盾、`hound_unit` 2 步/+250 盾、`steam_walker` 1 步/+300 盾、`rail_enforcer` 1 步/+250 盾、`boss_sweeper` 1 步/+400 盾）配置追击参数。回合初若其排定的近战红框未覆盖玩家且未被定身，意图切换为明牌「前压追击」（预告落点箭头 + 追击盾，允许越过中线进入 `x = 0..2`，遵守占位与 2 格 Boss 同行约束），执行时沿 2D 最短路径前压并保留原攻击等待下回合近身重击；若回合初已在射程内而玩家本回合主动躲避/击退，则该次攻击正常 `dodged`，下回合再转入追击。
6. **地面标记升阶、异系反应与敌方场地 DEBUFF：**
   - **干扰场 `emp_field`（持续 2 回合，新替旧）：** 我方回合初站在 `emp_field` 上时可用 EP `-1`（至少保留 `1` EP 防死锁）且本回合受击易伤 `+20%`；双向生效：敌人站在 `emp_field` 上（如被推/拉入）受击同样易伤 `+20%`。代表性敌人攻击留地形：`raider_unit` 投掷扳手、`rail_enforcer` 磁轨贯穿、`boss_arbiter` 锁态裁决在目标/玩家落点留 `emp_field`（2T）；`steam_walker` 喷涌蒸汽、`mortar_unit` 重炮落点、`boss_smelter` 热涌覆写在落点留 `fire`（2T）。
   - **同系重叠升阶：** `fire + fire → lava`（真伤翻倍且回合初向四邻域蔓延 `fire`）；`gravity_well + gravity_well → singularity_well`（回合初把四邻域敌人吸近 1 格 + 无视护盾压伤）；`oxygen + oxygen` 刷新持续并提高爆燃倍率；`accel_rail + accel_rail → hyper_rail`（额外滑行 +2 格并附加撞击伤）。
   - **异系重叠反应：**
     - `fire ∩ oxygen` → **爆燃（`deflagration`）**：立刻对格上单位与四邻域相邻格结算高额无视护盾火伤并消耗氧气（同一 2 格单位只结算一次）；
     - `fire ∩ gravity_well` → **熔核囚笼（`molten_cage`）**：同时保留禁位移与灼烧，且灼烧伤害每回合递增 `200`；
     - 燃烧单位被动能位移 → **火势助推（`ember_trail`）**：沿途每格铺设 `fire`，撞到其他单位时将燃烧层数传染给对方；
     - 单位被推入/拉入重力井或奇点井 → **超重弹珠（`heavy_pinball`）**：碰撞伤 `×150%` 并附加 `weaken` 1 回合；若单位**已锚定在井内**再次被推/拉，则不触发超重弹珠与免费虚弱，改为触发 **锚定震颤（`anchor_tremor`）**：造成 `250` 直接伤害。

## Numbers
| Name | Value | Unit | What to watch in playtests |
|---|---|---|---|
| `grid_width` × `grid_height` | 6 × 3 | tiles | 左右各 3×3 是否足够躲红框与聚怪 |
| `grid_size` | 18 | tiles (`0..17`) | 必须等于 `grid_width × grid_height`（加载器校验） |
| `player_start_tile` | 7 | tile (x=1, y=1) | 默认站位手感 |
| 默认敌人站位 | 9 / 15，铁桶 16 | tiles | 临时初值，待实机手感调整 |
| `range close / mid` | 3 / 5 | Manhattan | 2D 射程是否过宽/过窄 |
| `weather_bag_size` | 12 | cards | 星象循环多样性 |
| `weather_forecast_slots` | 4 | slots (当前+3) | 预报窗是否足以规划 2 回合蓄牌爆发 |
| `collision_base_dmg` | 400 | dmg (×100) | 弹珠连撞与普通攻击牌的性价比 |
| `fire_dot_dmg` | 400 | dmg (×100) | 地面火格是否具备明显威慑 |
| `lava_dot_dmg` | 800 | dmg (×100) | 叠火升阶熔岩格的爽感 |
| `singularity_well_dmg` | 400 | dmg (×100) | 奇点井每回合自动挤压清杂兵效率 |
| `deflagration_dmg` | 1000 | dmg (×100) | 氧火反应清场威力 |
| `molten_cage_escalate` | 200 | dmg/turn (×100) | 囚笼持续叠加收益 |

## Edge cases
- 巨型 2 格 Boss 占 `[a, a+1]`，移动与碰撞必须作为一个整体检测边界与占用；无法穿过玩家或其他敌人。
- 玩家拉动或击退敌人造成连锁碰撞时，设置单次位移链最大步数（如 `12` 步）防止 `accel_rail` 对向往返死循环。
- 铁桶（`barrel`）被击碎时立刻从格子移除并触发爆炸伤害，随后该格变为空格可通行。

## History
- 2026-12-22: designed.
- 2026-12-22: 明确超重弹珠仅在“位移入井”时触发（`150%` 碰撞伤 + 虚弱），已锚定在井内改触发 `anchor_tremor` `250` 伤害（D-009）。
- 2026-12-23: 升级为 2D 6×3 战场（四方向位移、`pull_to_center`、2D 射程与红框、曼哈顿/四邻域反应），见 D-010。
- 2026-12-23: 补齐近战 2D 越线追击 AI、`emp_field` 跨回合双向 DEBUFF 与 `move_to_tile` / `tactical_dash` / `forward_lunge` 双向位移闭环（D-011）。
