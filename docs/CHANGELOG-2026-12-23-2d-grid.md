# Card Rogue · 2D 战场重构说明（2026-12-23）

> 给协作者看：这一轮把战斗从 **1D 6 格** 升级成了 **2D 6×3**，并围绕 40° 俯视重做了背景、网格、角色站位和顶部信息栏。下面按「规则 / 表现 / 数据 / 测试 / 注意事项」列清楚。

- 分支：`feature/stage-layout-options`
- 基线：`c8db39a`（`main` 的初始提交）
- 本轮提交（11 个，按时间）：
  - `17afee2` 2D 6×3 网格、45° 舞台、`pull_to_center`
  - `76f4963` 舞台增加后排/中排/前排标签
  - `c5c4090` 行标签可读性
  - `f7f7d9c` 45° 背景、接地阴影、布局档位
  - `e32163a` 默认使用 C 布局
  - `2f946ac` 遭遇战分散站位、深度排序与遮挡淡化
  - `6cdbc61` 抬高视角、悬停遮挡淡化、单位详情面板
  - `e00452a` 每张背景独立透视网格、脚底锚定、敌人自然站位
  - `b192873` 血条/弱点/意图移到顶部信息栏，隐藏角色头顶 HUD
  - `6506220` 重画 40° 俯视背景、重新标定网格、顶部信息栏
  - `04e9d89` 更俯视的网格、脚底护盾环、顶部信息栏间距
- 改动规模：29 个文件，约 +1693 / -395；4 张新背景约 21 MB。

---

## 1. 规则层

### 1.1 网格从 1D 6 格改为 2D 6×3

- 网格尺寸：`grid_width = 6`，`grid_height = 3`，`grid_size = 18`。
- 左侧 `x=0..2` 是玩家侧 3×3，右侧 `x=3..5` 是敌方侧 3×3。
- 编号规则：`tile = y × 6 + x`；`y=0` 后排，`y=2` 前排。
- 2 格宽 Boss 改为「同一行占相邻 2 格」，不再跨行。
- 玩家默认站位：`x=1, y=1`，即 tile 7（中排中间）。

涉及文件：

- `src/core/battle_state.gd`：新增 `grid_width` / `grid_height`，`init_empty_tiles(width, height)`，`get_entity_at_tile` 按 2D 行/列匹配。
- `src/core/grid_system.gd`：新增 2D 辅助函数：
  - `tile_of` / `xy_of` / `step` / `manhattan` / `are_adjacent`
  - `neighbors4` / `tiles_in_radius`
  - `enemy_footprint` / `enemy_distance_to_tile` / `can_place_footprint`
  - `direction_to` / `direction_away` / `direction_toward`
  - `displace_unit_dir`
- `src/data_loader/data_loader.gd`：校验 `grid_size == grid_width * grid_height`；遭遇战占格校验按行检查，防止 2 格宽 Boss 越界。

### 1.2 位移改为四方向

- `displace_unit` 保留为横向兼容接口，内部转调 `displace_unit_dir`。
- `push` / `pull`：
  - 默认 `push` 远离玩家、`pull` 朝向玩家。
  - 支持可选 `direction`：`left` / `right` / `up` / `down`。
  - 多目标按到玩家距离排序，保持连锁推动顺序。
- `move_self`：
  - 支持可选 `direction`。
  - 不指定方向时，`delta > 0` 朝最近敌人、`delta < 0` 远离最近敌人。
- 碰撞、撞墙、连锁传递、地面效果（火/熔岩/重力井/加速轨）都按行进方向逐步结算；2 格宽 Boss 整体检测占用。
- 敌人意图的射程改为 2D 距离；新增/保留的模式：
  - `front_N`、`line_left`、`global_player`、`player_and_adj`、`locked_tiles`
  - `tiles_0_1_2`、`tiles_0_1_2_3`、`all`
  - 新增 `row`（同排整行）、`player_row`、`player_col`。
- 火焰蔓延、爆燃、重力井吸附、过载冲击波、AOE 等全部按曼哈顿距离/四邻域计算。

### 1.3 新增 `pull_to_center`

新 op：把指定中心格一定半径内的敌人朝中心拖拽。

```json
{ "op": "pull_to_center", "center": "target_tile", "radius": 1, "steps": 1, "target": "all_enemies" }
```

- `center`：`target_tile`（需要选格）、`player`、`enemy_tile`。
- `radius`：曼哈顿距离半径。
- `steps`：最多拖拽几步；不会越过中心。
- `target`：`all_enemies` 或 `enemy`。
- 已在 `cards.json` 的 `official_ops` 注册。
- 「微型重力井」`micro_well` 已改成：铺重力井 + 范围内敌人向井心拖拽 1 格。

### 1.4 数据改动

- `data/tiles.json`：`grid_size: 6` 改为 `grid_width: 6` / `grid_height: 3` / `grid_size: 18`；描述里的「左右」改为「周围/四周」。
- `data/encounters.json`：所有 10 场遭遇战重新站位：
  - 玩家：tile 7。
  - 第一个敌人：tile 9；第二个敌人：tile 15。
  - 障碍物：tile 16。
  - 注意：这是为了适配 2D 布局的初始值，后续还要按实际手感调。
- `data/cards.json`：`official_ops` 增加 `pull_to_center`；`micro_well` 效果改为聚拢。

---

## 2. 表现层

### 2.1 背景重画（4 张）

- 新增/替换为 40° 俯视机位的战斗背景，画面上方约 1/4 是管廊/设施，下方约 3/4 是连续铆接钢板地面：
  - `assets/art/backgrounds/bg_zone1_dock_2d.png`
  - `assets/art/backgrounds/bg_zone2_smelter_2d.png`
  - `assets/art/backgrounds/bg_zone2_gale_shaft_2d.png`
  - `assets/art/backgrounds/bg_zone3_arbiter_2d.png`
- 生成方式：用原来的 4 张背景作为参考图，通过 Seedream 5.5 重画成 40° 俯视；保持原来的画风、配色、光源和场景元素。
- 新背景都带 `.import` 文件，已提交。
- 旧背景 `bg_zone*_2d` 之前那版（正面视角）已删除；旧 `bg_zone1_dock.png` 等仍保留，但不再被引用。

### 2.2 每张背景独立的透视网格

- `src/ui/battle_stage.gd` 顶部新增 `BG_GRID`：每张背景一组地面四角 + 行边界：
  - `tl` / `tr` / `bl` / `br`（归一化到背景图）
  - `v`：三排的纵向边界（0 / 0.34 / 0.68 / 1.0 一类）
- 运行时按背景图的缩放与裁切把归一化坐标映射到屏幕，再算 18 格。
- 角色脚底锚定到格子中心；2 格宽 Boss 取两格中点。
- 四张背景的参数是手工标定的；换背景图后**必须同步改 `BG_GRID`**。
- 当前默认布局档位是 `C`（`CARD_ROGUE_LAYOUT` 可切 `A` / `B` / `C`）。
- 行标签：舞台左侧显示「后排 / 中排 / 前排」。

### 2.3 角色与接地

- 角色尺寸缩小，后排更小（`row_scale_min` / `token_scale` 在 `_layout_profile()` 里）。
- 角色脚底直接落在格子中心，不再在脚下压一块台面。
- 阴影：脚底接触影 + 多层柔和环境影 + 朝右下的长投影，对齐靴底。
- 护盾从六边形气泡改为脚底光环，不遮挡角色身体。
- 角色头顶不再画血条、意图框；血条/意图信息统一移到顶部信息栏。

### 2.4 悬停遮挡处理

- 鼠标悬停某个单位时：
  - 该单位置顶、保持不透明。
  - 同一列前方排的阻挡单位自动降到约 32% 透明度。
  - 移开后恢复。
- 点击判定优先命中角色立绘（立绘高于格子），再命中格子。
- 悬停信息面板显示：生命/护盾、下回合行动、攻击范围、是否可误伤友军、站位（x/y）、弱点/抗性、状态等；目标在屏幕右侧时面板翻到左侧。
- 之前「按前后位置直接永久淡化」的逻辑已移除，避免为了避遮挡而一直半透明。

### 2.5 顶部单位信息栏

- 新增顶部信息栏（`battle_screen.gd`）：
  - **左侧玩家面板**：核心名、生命条、护盾、过载、闪避、站位、状态、元素锁定、相变等。
  - **右侧敌人面板**：每个敌人一行——名字、血条、血量数字、弱点/抗性、当前意图（伤害/护盾/行动名）。
- 角色身上的 HUD 隐藏；顶部信息栏是唯一常驻血条来源。
- 待办（用户已提，下一轮做）：**顶部信息栏补头像和名字**。
- 注意：顶部信息栏占用约 `58..166` 的纵向空间；`_summon_holder` 已下移到 y=170 避让。

---

## 3. 文档更新

- `README.md`：1D 6 格 → 2D 6×3、45° 透视。
- `docs/GDD.md`：Grid / camera、Pillars、Feature index、M3、D-006 历史、新增 D-010。
- `docs/features/environment-tactics/design.md`：地层规则改为 2D 6×3、四方向位移、`pull_to_center`、数字表。
- `docs/features/combat-pipeline/design.md`：`move_self` / `push` / `pull` 参数、新增 `pull_to_center`。
- `docs/ART_BIBLE.md`：战斗背景规格改为 45° 斜俯视 + 大面积地面。

---

## 4. 测试与导出

### 测试（全部通过）

- `godot --headless --path . --script res://tests/test_data_loader.gd` → **116 passed**
- `godot --headless --path . --script res://tests/test_battle_core.gd` → **97 passed**
- `godot --headless --path . --script res://tests/test_ui_layout.gd` → **118 passed**

本轮新增/修改的测试：

- `test_battle_core.gd` 新增 `test_2d_grid_and_center_pull`：坐标、曼哈顿距离、纵向位移、`pull_to_center` 聚拢。
- `test_data_loader.gd` 的 Boss 重叠测试改用 tile 9/10。
- `test_ui_layout.gd`：18 格断言、悬停淡化断言、tooltip 含站位与攻击范围断言。

### 导出

```powershell
$env:APPDATA='D:\DSH\逆熵\原型\.appdata'
$env:LOCALAPPDATA='D:\DSH\逆熵\原型\.appdata\Local'
$env:TEMP='D:\DSH\逆熵\原型\.appdata\Temp'
$env:TMP='D:\DSH\逆熵\原型\.appdata\Temp'
godot --headless --path 'D:\DSH\CardRogue' --export-release 'Windows Desktop' 'D:\DSH\CardRogue\build\CardRogue.exe'
```

- 导出后 Godot 会重写一批 `*.import` 元数据；**只还原 `.import`，不要 `git restore .`**：
  ```powershell
  git -C D:\DSH\CardRogue restore -- '*.import'
  ```
- 本轮中途曾误用 `git restore .` 把源码改动全部还原，后来重新补回；这个坑不要再踩。
- `build/`、`启动游戏.bat`、`打开工程.bat` 都在 `.git/info/exclude` 里，不进仓库。
- `export_presets.cfg` 被 `.gitignore` 忽略，本地导出用。

---

## 5. 注意事项（重要）

1. **还没有 push**。分支 `feature/stage-layout-options` 只在本地；需要先让仓库 owner 把协作者加进 GitHub（Settings → Collaborators），再 push：
   ```powershell
   git -C D:\DSH\CardRogue push -u origin feature/stage-layout-options
   ```
2. **背景和网格是绑定的**。换背景图必须改 `battle_stage.gd` 里的 `BG_GRID` 四角/行边界；否则角色又会「飘」或踩不到地面。
3. **保持角色站在地上**。脚底锚定在格子中心是这一轮的核心约定；后续加名字、头像、状态图标时不要改 token 底部对齐，也不要在脚下再叠一块台面。
4. **顶部信息栏待补头像和名字**。目前只有文字/血条/弱点/意图；用户要求下一步加上角色名字和头像（玩家侧、敌人侧都要）。
5. **默认敌人站位还是临时的**（9 / 15 / 铁桶 16）。按新透视和实际手感还要再调；之前「强制分散站位」的思路已放弃。
6. **四张背景的透视参数是手工标定的**，熔炉和大教堂可能需要实机微调；调完记得重新截图确认。
7. **背景文件较大**（约 5 MB × 4）。如果 GitHub 仓库体积敏感，建议确认是否走 Git LFS；本轮是直接提交 PNG。
8. **新 op 要同步注册**：任何新 op 必须加进 `cards.json` 的 `official_ops`，并补数据/核心测试；`data_loader` 会校验未知 op。
9. **GDScript 强类型警告**：`project.godot` 开启了 `untyped_declaration` / `unsafe_property_access`，新代码要保持类型声明。
10. **未完成项**（不要误以为已做）：
    - 完整肉鸽外围（地图、商店、铁匠铺、事件、存档、进阶）
    - 顶部信息栏的头像和名字
    - 背景透视最终微调
    - 敌人默认站位的最终版本
    - 新的 2D 规则下 1,400 场平衡模拟尚未重跑

---

## 6. 文件清单

修改：

- `README.md`
- `data/cards.json`
- `data/encounters.json`
- `data/tiles.json`
- `docs/ART_BIBLE.md`
- `docs/GDD.md`
- `docs/features/combat-pipeline/design.md`
- `docs/features/environment-tactics/design.md`
- `src/core/battle_engine.gd`
- `src/core/battle_state.gd`
- `src/core/grid_system.gd`
- `src/data_loader/data_loader.gd`
- `src/sim/strategy_bot.gd`
- `src/ui/art_registry.gd`
- `src/ui/battle_screen.gd`
- `src/ui/battle_stage.gd`
- `src/ui/card_view.gd`
- `src/ui/unit_token.gd`
- `tests/test_battle_core.gd`
- `tests/test_data_loader.gd`
- `tests/test_ui_layout.gd`

新增：

- `assets/art/backgrounds/bg_zone1_dock_2d.png`（及 `.import`）
- `assets/art/backgrounds/bg_zone2_smelter_2d.png`（及 `.import`）
- `assets/art/backgrounds/bg_zone2_gale_shaft_2d.png`（及 `.import`）
- `assets/art/backgrounds/bg_zone3_arbiter_2d.png`（及 `.import`）
- 本说明文档

---

## 7. 一句话版本

战斗从 1D 6 格改成 2D 6×3（每侧 3×3），四方向推拉 + 新增聚拢；背景重画成 40° 俯视，每张背景独立透视网格，角色脚底踩在格子上并带接触影；血条/弱点/意图移到顶部左右信息栏，悬停后排时前排自动半透明并显示详情。测试 116/97/118 全过。下一步补顶部信息栏的头像和名字，并保持角色站在地上。


---

## 8. 本仓库落地记录（`feature/2d-battle-grid`，2026-12-23）

> 上文为协作者原始说明的归档；以下记录本分支（基于 `main` + 本地 v3 音画/字体快照）实际落地的差异与补充。

- **分支与基线**：`feature/2d-battle-grid`，先提交 `chore: snapshot local v3 battle, audio & font fixes before 2D 6x3 refactor`（v3 立体声 `SfxSynth`、开局动画、受击/溶解 VFX、内置 `NotoSansSC`、HiDPI `WindowFit`），再在其上做 2D 重构；肉鸽外围草稿（地图/商店/铁匠铺/事件/存档/进阶）未纳入。
- **背景生成方式**：4 张 40° 俯视背景由 Nano Banana（`image-generator`）以旧背景为参考重绘（非 Seedream 5.5），输出 1344×756 后 LANCZOS 放大为 1672×941 PNG；构图为上方约 1/3 设施、下方约 2/3 连续钢板地面（比原定 1/4 : 3/4 略高）。如需换成 Seedream 原图，必须同步重标定 `BG_GRID`。
- **`BG_GRID` 标定值**（归一化到背景图，`v = [0, 0.30, 0.63, 1.0]`）：dock `tl/tr y=0.39, x 0.10..0.90`；smelter `y=0.445`；gale `y=0.465`；arbiter `y=0.43, x 0.12..0.88`；四张前沿均为 `y=0.665`（x 0.03..0.97 / arbiter 0.04..0.96）。离线 PIL 叠加预览确认：18 格全部落在钢板地面、不上墙、不出画，1280×720 下位于顶部信息栏（y≤166）与底部手牌台（y≥484）之间；超宽屏背景纵向裁切时运行时自动压缩纵深保证前排可见。
- **2D 射程**：卡牌射程按曼哈顿距离：`close ≤ 3`、`mid ≤ 5`；敌方 `front_N` 解释为「朝玩家一侧、距前沿格曼哈顿 ≤ N」，`tiles_0_1_2(_3)` 解释为「玩家所在排的前 3/4 格」。
- **顶部信息栏头像与名字（原待办已完成）**：左侧玩家面板 = 头像 + `417 · <核心名>` + 血条 + 盾/过载/闪避/站位 + 元素/相变/元素锁定/状态；右侧每个敌人一行 = 头像 + 名字 + 弱点/抗性 + 当前意图（攻/盾/行动名）+ 血条与血量数字（含护盾）。头像取立绘顶部方形裁切（`ArtRegistry.get_unit_avatar`）。
- **测试**：`test_data_loader` 119、`test_battle_core` 144（含 `test_2d_grid_and_center_pull`）、`test_ui_layout` 155 全过；全部 34 个 GDScript 以「警告视为错误」的临时 `override.cfg` 严格检查 0 错 0 警。
- **2D 平衡模拟（1,400 场，`src/sim/sim_runner.gd`）**：全体胜率 93.4%（1D 基线 89.1%）、过关平均剩血 80.9%（78.7%）、剩熵 1.75（1.73）、平均回合 5.78（6.61）；Boss 战胜率 88.6%、平均 7.70 回合。仍明显偏松，未达 55%~75% / 剩血 ≤20% / 剩熵 ≤1 / Boss ≥8 回合的验收线（1D 基线同样未达），需后续按数据调敌人数值与默认站位。
