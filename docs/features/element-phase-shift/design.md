# Element phase shift

**Status:** designed · **Updated:** 2026-12-22 · [GDD](../../GDD.md)

将 3 系元素（动能 / 热能 / 重力）与卡牌三重归属（通用 / 形态 / 元素专属）结合「1 熵切换触发相变红利」机制：每次切换既是战术成本，也是触发连招的开关，从结构上拉开「单系专精改天」与「高频三相变奏」两条互补流派。

## Rules
1. **3 系核心元素：** 仅保留 `kinetic`（动能 · 弹珠撞击与连击）、`thermal`（热能 · 灼烧蔓延与氧火核爆）、`gravity`（重力 · 奇点吸拽与破盾压制）。每场战斗开始时默认激活初始核心芯片绑定的 `default_element`。
2. **卡牌三重归属（`scope`）：**
   - `universal`（通用牌）：任意主元素下皆可打出，数值固定，跳过元素倍率、弱点/抗性、星象倍率与临界元素增伤。
   - `form`（形态牌）：任意主元素下皆可打出，按当前主元素执行 `by_element[current_element]` 中的附加效果，并正常吃元素/克制/星象/临界系数。
   - `element`（元素专属牌）：仅当 `current_element == card.element` 时合法可打出；否则不可打出（UI 灰显并标注所需元素）。
3. **切换成本与合法性：** 玩家回合内默认花费 `1` EP 将主元素切换到任意**不同于当前**的元素。以下情况改为 `0` EP：当前星象为 `aurora`（极光）或 `prism_aurora`；持有 `phase_prism` 初始核心的每回合首次切换；或由带 `free: true` 的 `shift_element` Op 触发。
4. **相变红利（Phase Shift）：** 每次成功切换主元素后，本回合立即激活对应目标元素的单次/持续相变红利（重复切入同元素可刷新红利；极光天象下红利效果翻倍）：
   - **切入 `kinetic` → `momentum`（冲量）：** 本回合下 1 张带位移的牌位移距离 `+1`，且本回合所有碰撞伤害 `+100%`（即 ×200%）。
   - **切入 `thermal` → `flare`（燃跃）：** 立即结算 1 次场上所有敌人当前 `burn` 点燃伤害（不消耗回合数），且下 1 张攻击/形态牌命中时在目标脚下额外铺设 `fire`（2 回合）。
   - **切入 `gravity` → `collapse_shift`（塌缩）：** 下 1 张攻击/形态牌完全无视护盾，且场上所有 `gravity_well` / `singularity_well` 立即将相邻 1 格内敌人向井内吸拽 1 格。
5. **双元素折射（`tri_prism`）：** 若玩家本回合至少完成过 1 次主元素切换，打出带 `dual_element_resolve` 的形态牌时会依次执行「切换前元素」与「当前元素」的两套 `by_element` 附加效果（伤害本体只结算 1 次，按当前元素克制/星象计算）。

## Numbers
| Name | Value | Unit | What to watch in playtests |
|---|---|---|---|
| `shift_ep_cost` | 1 | EP | 单系专精与变奏流切换频率是否分化 |
| `momentum_push_bonus` | 1 | tiles | 切动能后连环撞墙是否爽快且不过强 |
| `momentum_collision_mult_pct` | 200 | % | 弹珠核心叠碰撞是否超模 |
| `flare_burn_trigger_pct` | 100 | % | 热能切态引爆节奏是否压过 `deflagration` |
| `flare_extra_fire_turns` | 2 | turns | 是否导致火格铺得过于廉价 |
| `collapse_pull_range` | 1 | tiles | 切重力瞬间吸怪进入红框外的解题感 |
| `aurora_bonus_mult` | 2 | × | 极光星象下变奏流爆发上限 |

## Interactions
- 与 [environment-tactics](../environment-tactics/design.md) 联动：相变红利可直接制造地面火格、拉动单位进入重力井或延长击退链条，进而触发异系地面反应。
- 与 [overload-overdrive](../overload-overdrive/design.md) 联动：`instant_shift` 免费触发双倍相变红利并加过载，构成拉爆狂暴的经典起手。

## Edge cases
- 试图切换到当前已经激活的同元素时视为非法操作，不扣 EP、不触发相变红利。
- 若被 Boss（如 `boss_arbiter`）施加 `lock_element` 状态，期间手动切换与卡牌 `shift_element` 均被阻止（仅不扣 EP），除非先清除状态或进入狂暴。
- 极端情况下切换后没有可打的牌，`shift_element` 的相变效果依然保留至本回合结束。

## History
- 2026-12-22: designed.
