# 《逆熵-候鸟》跨 Agent 开箱即用交接文档（HANDOFF）

> **最后更新**：2026-12-24（Wave 5 终版收口、探索手感升级、双难度 100 场模拟与全仓归档审计完成）  
> **适用对象**：任何即将接手开发、审阅、打包、数值调优或内容扩展的 AI Agent 与协作者。**通读本文件即可立即上手，无需翻找历史对话记录。**

---

## 1. 项目定位与不可违背的铁律

### 1.1 正式品牌与当前阶段边界
- **游戏正式名称**：**《逆熵-候鸟》**（英文副题 `NEGENTROPY : MIGRATORY BIRD`）。全仓所有用户可见 UI、窗口标题、`project.godot` 与打包产物均已统一去 `Card Rogue` 化（仅保留历史技术环境变量名 `CARD_ROGUE_PROLOGUE_STAGE`、`CARD_ROGUE_LAYOUT` 与仓库目录名 `card-rogue`）。
- **引擎版本**：**Godot 4.8-stable（Forward+）**，本机安装于 `/Applications/Godot.app`，CLI 软链 `/Users/lee/.local/bin/godot`。
- **品类红线（重要）**：本项目**不是**传统单局重开 / 永久死亡 / 肉鸽爬塔商店（Roguelike）游戏。后续大框架走向**永久解锁收藏、战前针对环境配卡、叙事推进与技能树养成**；当前阶段已完成并锁定：
  1. **2D 6×3 透视战术卡牌战斗核**（纯规则核 ×100 整数确定性结算 + 商业级战斗 UI、重做三元素 VFX 与 27 枚图标）；
  2. **序章《断光》v1.1 完整可玩主流程**（P1–P6 六张 3/4 俯视探索地图、双向物理互联、实时小地图 + `M` 全地图、12 条线索与 4 条结论线索板、4 处偶遇锚点 × 2 变体、P4 接线与 P5 终端 `417` 解谜、固定商店、7 号遗漏回收、4 必打 + 2 可选 2D 战斗桥接与 K-7 升空结局）。

### 1.2 叙事与设定红线
- **唯一叙事规格基线**：[`docs/PROLOGUE_SPEC_V1_1.md`](docs/PROLOGUE_SPEC_V1_1.md)（配图已归档至 `docs/prologue-spec-images/`），一致性审计见 [`docs/PROLOGUE_CONSISTENCY_AUDIT.md`](docs/PROLOGUE_CONSISTENCY_AUDIT.md)。
- **角色年龄铁律（2026-12-24 Sembo 修正）**：**417（17 岁）与 418（17 岁）同龄**（`data/prologue/config.json` 已锁定 `"character_ages": { "417": 17, "418": 17 }`）。全仓严禁再出现「418 为 26 岁」的旧背景表述。
- **严禁引入已作废旧稿**：绝不得出现「先遣队 / 第一批」、范恩为名单受害者、「哈尔登 / 沃斯」或未经授权的额外世界观/剧透对白。
- **自定义姓名占位符**：对白严禁硬编码「江渡 / 苏未晞 / 顾晚」，统一使用 `{hero}`、`{guide}` 由 `PrologueState.format_text()` 运行时替换。

### 1.3 硬件与执行纪律
- **绝对禁止在主人本机启动 GUI 窗口或 `.app`**：在开发主机上**严禁**运行不带 `--headless` 的 Godot 或打开任何 `.app` / GPU 截图！本机仅允许 `godot --headless`（测试、静态检查、无头模拟、无头导出）。所有实机 Metal GPU 画面冒烟与真机验收一律交由 `macmini` 节点执行。
- **×100 整数数值纪律**：生命、伤害、护盾、过载统一采用 ×100 整数尺度（如 6500 血、500 伤、过载上限 10000 = 100%），EP（熵）不放大（初始 4）。**先改文档与 `data/*.json`，再改代码**，严禁在脚本内硬编码偷改数值。
- **三层解耦**：`src/core/` 严禁引用任何 `Node` / UI / 音频类，确保可纯无头固定种子复现。
- **目录边界**：严禁触碰 `/Users/lee/Documents/Sembo Games` 以外的任何目录。

---

## 2. GitHub 仓库与分支全景

- **远端仓库**：`https://github.com/Dm4ever1997/card-rogue`
- **各分支定位**：
  - `main`（基线 `d30b07a`）：最初 1D 6 格战斗核与商业战斗 UI 快照。
  - `feature/2d-battle-grid`（基线 `4c4d066`）：2D 6×3 透视战场重构、全局 Z-index 层级、敌方顺序播报、近战追击 AI、`emp_field` 干扰场与 `move_to_tile` 双向换位体系。
  - `feature/prologue-map`（**当前主研发分支**，从 `4c4d066` 切出）：
    1. `b8ed756` — M0 底座：`survive_turns` 生存目标、外部战斗桥接模式、`PrologueData`/`PrologueState`/`PrologueBattleBridge` 与 6 套无头测试。
    2. `7559942` — 63 项序章美术资产、P1–P6 可玩探索世界、商业级 UI 弹窗、分区音频与 E2E 测试。
    3. `3defd3a` — 实机 GPU 视觉巡检精修（417/418 抠图、平滑径向光照、字体与 UI 边界）。
    4. `449e503` — Wave 1B 全盘一致性审计（418=17 岁对齐）、P1↔P6 双向物理互联、实时小地图 + `M` 全地图总览、初步去 `Card Rogue` 化。
    5. `51777f7` — Wave 2：集成品牌 Logo / `app_icon.icns` / 标题纹章、3 轨《逆熵》原版 BGM（`main_bgm.ogg` / `planet_ambient.ogg` / `intro_bgm.wav`）、27 枚 Mipmap 商业战斗与地图图标、重做 2D 三元素战斗特效与 6×3 无色环地面视觉、清零英文状态键泄漏与悬停提示框微裁、新增 `battle_vfx_showcase` 预设、归档规格配图与本交接文档。
    6. `17e2d72` — Wave 3–4：基于 `macmini` 实机 Metal GPU 12 画面验收完成商业质感精修（6 P1 + 7 P2 + 5 商业升级）：玩家多状态自动换行圆角胶囊（0 右裁切）、同帧多段护盾漂浮字 `28px` Y 轴错峰防叠字、过载条 `>=55%` 高对比深底胶囊、手牌基线上移 `12px` 与 `VfxLayer(24) < FannedHand(30)` Z-Index 单调序、单位深度锁定 `5+row` 与格内 `危 XXX`（右上）/ 地形标（左下）彻底分隅、敌方血条高对比加粗描边 + 小图标深底背板、选牌瞄准线精准锚定选中牌顶中心、火格丝带火焰与重力光束两端羽化、P1 径向蒸汽避让标记、P3 暖铜冷青锚钩盘绳地贴与 P3/P4 芯片缩放、P4 电梯铭牌避让双下箭头、合并顶部冗余绿血条、对话聚焦隐去重复小方头像并压暗顶部 HUD、设置页实时 `%` 与快捷键条、世界地图自动隐滚动条、全仓「战术演练」去 Demo 腔、标题页黄铜铆钉工业框、敌方悬停框智能锚定上方大门背景区，以及原创透明底 `assets/prologue/props/k7_liftoff.png`（`512×384`）K-7 升空动态尾焰结局原画。
    7. **Wave 5（当前最新）** — 清零最后 3 处视觉收口微瑕 + 探索/战斗高价值体验升级 + 双难度 100 场模拟与序章 6 战验证：
       - **视觉收口清零**：顶栏生存目标槽放宽至 `156px` 且关闭 `clip_text`（`生存目标：第 1~10 / 10 回合` 0 截断）；悬停中排 Boss 严格保持 `z_index = 5 + row` 绝不盖住前排炮台，改以高亮金边描边 + 柔和轮廓发光 + 轻微缩放呼吸 + 前排 32% 淡化呈现聚焦；标题页「序章 · 断光」铭牌左右内边距各 `+14px`（32px）宽敞框住首尾汉字。
       - **探索便利性与手感升级**：`M` 全地图右侧详情面板新增「前往此区域」一键 `0.25s` 淡入淡出快速传送并自动存档（未解锁区域置灰显示条件、P6 决战后锁定离开，保留全双向物理门洞/电梯）；点击右上角小地图画布或标题栏直达全地图；新增主角行走足尘微粒、`±6%` 脚步音高微变、就近 `[E]` 交互物体暖金呼吸柔光、以及可选鼠标左键按住寻向行走（自动避让 UI/模态/对话且 `WASD`/方向键完全优先）。
       - **「战术演练」双难度切换与模拟验证**：战术演练面板新增「标准模式（100%/100%）」与「逆熵高压（+35% 敌血 / +25% 敌攻）」切换器；`sim_runner.gd` 新增可选 `--hp-mult`、`--dmg-mult` 与 `--prologue` 验证参数（默认数值零改动）。

---

## 3. 三层架构与目录全景

```text
card-rogue-prologue/
├── project.godot                  # config/name="逆熵-候鸟", icon=res://assets/branding/app_icon.png, Autoload: PrologueState
├── HANDOFF.md                     # 本文件（跨 Agent 开箱即用总览）
├── README.md                      # 仓库入口说明
├── data/                          # 数据驱动 JSON（×100 整数尺度）
│   ├── cards.json                 # 47 张卡牌（动能/热能/重力/形态/通用/状态）
│   ├── elements.json              # 三系元素与相变红利
│   ├── enemies.json               # 敌人行动表与近战追击参数
│   ├── encounters.json            # 10 个标准遭遇 + 序章遭遇配置
│   ├── weathers.json / tiles.json / starter_cores.json / modules.json / mutations.json / obstacles.json / summons.json
│   └── prologue/                  # 序章《断光》完整数据表（config/areas/dialogues/clues/events/battles/shop.json）
├── assets/
│   ├── branding/                  # logo_emblem.png (512²), app_icon.png (1024²), app_icon.icns, title_banner_ornament.png (768×96)
│   ├── icons/                     # 27 枚 128×128 RGBA Mipmap 商业图标（3元素 + 5意图 + 11状态/地块 + 8地图标记）
│   ├── audio/bgm/                 # 《逆熵》原版 3 轨：main_bgm.ogg (240s), planet_ambient.ogg (20s), intro_bgm.wav (32s)
│   ├── fonts/                     # NotoSansSC-Regular.otf, NotoSansSC-Bold.otf (OFL 内置字体，杜绝 macOS 缺字)
│   ├── art/                       # 2D 战斗背景、45+ 卡面、5 套抠图卡框、16 单位立绘、4 件 HUD 部件
│   └── prologue/                  # 63 项序章专属资产（6 地图底图、12 立绘+头像、15 角色精灵、10 道具、4 图标、4 专属战斗背景）
├── src/
│   ├── core/                      # 纯确定性战斗规则核（BattleEngine, BattleState, BattleRng, CardInstance, GridSystem）
│   ├── data_loader/               # DataLoader, GameData
│   ├── sim/                       # 无头战斗模拟器与策略 Bot（sim_runner.gd, strategy_bot.gd）
│   ├── shaders/                   # 场景氛围、24×32 动态单位网格、卡面箔光、EP 反应炉、过载锅炉管着色器
│   ├── ui/                        # 2D 战斗表现层（BattleScreen, BattleStage, UnitToken, VfxLayer, ArenaJuice, FannedHand, CardView, ElementShiftConsole, EpReactorWidget, OverloadBoilerBar, SfxSynth, ArtRegistry, UiTheme 等）
│   └── prologue/                  # 序章《断光》完整模块
│       ├── state/                 # PrologueData, PrologueStateManager (Autoload: PrologueState)
│       ├── battle/                # PrologueBattleBridge（序章持久牌组/模块 ↔ BattleScreen 外部战斗桥接）
│       ├── audio/                 # PrologueAudio（BGM / Ambient / SFX 三总线 + 原版 3 轨无缝淡入淡出）
│       ├── world/                 # PrologueAreaBase + P1–P6 六区域脚本 + ProloguePlayerController + PrologueMapActor
│       ├── ui/                    # TitleOverlay, PrologueHud, MinimapWidget, WorldMapOverlay, DialogueBox, ClueBoard, WiringPuzzle, TerminalPuzzle, ShopRecovery, EndingOverlay 等
│       └── scenes/                # prologue_main.tscn / prologue_main.gd + areas/p1_pipe..p6_launch.tscn
├── tests/                         # 13 套无头自动化测试套件（SceneTree Runner，失败严格返回非零）
├── tools/                         # 实机截图脚本、Swift 抠图清理工具
└── docs/                          # PROLOGUE_SPEC_V1_1.md, prologue-spec-images/, PROLOGUE_CONSISTENCY_AUDIT.md, GDD.md, ART_BIBLE.md, features/
```

### 3.1 关键 Autoload、核心类与信号速查

| 类 / Autoload | 文件路径 | 职责与核心信号 / 接口 |
|---|---|---|
| `PrologueState` (`PrologueStateManager`) | `src/prologue/state/prologue_state.gd` | 全局序章存档与状态机（持久牌组 11→21/25 张、光铸点、12 线索、4 结论、偶遇变体、原子存档）；信号：`clue_added(clue_id, recovered)`、`save_completed(ok, path)`；方法：`can_transition(from, to)`、`format_text(raw)` |
| `PrologueData` | `src/prologue/state/prologue_data.gd` | 加载并 Schema 校验 `data/prologue/*.json` 与核心 `GameData` 的交叉引用 |
| `PrologueBattleBridge` | `src/prologue/battle/prologue_battle_bridge.gd` | 将序章持久牌组、模块、自定义战斗背景与生存目标注入 `BattleScreen`；信号：`battle_started`、`battle_finished(battle_id, outcome, final_state)`、`return_to_menu_requested` |
| `PrologueAudio` | `src/prologue/audio/prologue_audio.gd` | 三总线（`PrologueBgm` / `PrologueAmb` / `PrologueSfx`）+ 3 轨原版 BGM 0.8–1.2s 淡入淡出；无头校验接口：`get_bgm_track_info()` |
| `PrologueMinimapWidget` | `src/prologue/ui/minimap_widget.gd` | 右上角实时缩略小地图（真实可行走多边形轮廓 + 8 枚地图图标 + 折叠按钮）；信号：`world_map_requested` |
| `PrologueWorldMapOverlay` | `src/prologue/ui/world_map_overlay.gd` | 按 `M` 呼出夜城 5F→9F 垂直路线总览、双向物理通道状态、区域线索/战斗详情与已解锁区域一键快速传送；信号：`closed`、`fast_travel_requested(area_id)` |
| `BattleScreen` / `BattleStage` / `VfxLayer` | `src/ui/` | 2D 6×3 透视战场（`BG_GRID` 逐图地平线标定）、三元素差异化特效、六边形护盾涟漪/破盾晶格、无色环地面特效与中文状态栏 |

### 3.2 `CARD_ROGUE_PROLOGUE_STAGE` 全量预设取值表（零侵入跳转钩子）

启动 `prologue_main.tscn` 时设置环境变量 `CARD_ROGUE_PROLOGUE_STAGE=<key>` 即可确定性直达对应画面（正常游玩时为空，不产生任何残留状态）：

| 预设值 | 效果说明 |
|---|---|
| `title` | 品牌主标题页（`logo_emblem` + 金属金「逆熵 · 候鸟」+ `title_banner_ornament` + 417 立绘 + `intro_bgm.wav`） |
| `p1` / `p1_minimap` | P1 管廊起点 / 修补 1 漏点后中段小地图展示 |
| `p2` | P2 聚居区起点 |
| `p3` / `p3_clue_board` | P3 断桥东侧 / 打开线索板 S01 教学态 |
| `p4_market` / `p4_wiring` / `p4_shop` | P4 黑市仓探索 / 接线解谜弹窗 / 固定商店弹窗 |
| `p5_dock` / `p5_terminal` | P5 旧船坞探索 / CRT 终端密码 `417` 解谜弹窗 |
| `p6` / `p6_boss` | P6 发射台探索 / 直接切入 BOSS 凡恩 B04 战斗（生存 8 回合） |
| `world_map` | P4 进度下直接展开按 `M` 夜城全地图总览 |
| `battle_vfx_showcase` | **Wave 2 新增**：带 `fire` + `emp_field` + `gravity_well` + `oxygen` 地面特效、丰富中文状态增益与 `stat_*` 图标、且触发三元素/护盾/弱点交叉斩特效的 2D 实战展示画面 |
| `ending` | 序章《断光》K-7 升空通关结算页（含 `intro_bgm` + `planet_ambient`） |

---

## 4. 已完成内容与当前验证基线

- **美术与品牌资产**：64 项序章地图/角色/道具/战斗背景（含 Wave 4 原创 `k7_liftoff.png` 512×384 升空透明原画）+ 3 项品牌资产（`logo_emblem.png`、`app_icon.png`/`.icns`、`title_banner_ornament.png`）+ 27 枚 `128×128` Mipmap 商业战斗/地图图标（3 元素 + 5 意图 + 11 状态/资源/地块 + 8 地图标记），全部经 0 溢边质检。
- **原版音乐与音频架构**：无损还原《逆熵》试玩版原版 3 轨 BGM（`main_bgm.ogg` 240s / `planet_ambient.ogg` 20s / `intro_bgm.wav` 32s），与探索/战斗/标题/结尾四态联动并无缝淡入淡出。
- **玩法闭环**：P1↔P6 全双向物理通道（含 P3 断桥过桥后防软锁折返）+ `M` 全地图已解锁区域一键快速传送、点击小地图直达全图、鼠标左键按住寻向行走（`WASD`/方向键优先）与足尘/交互柔光反馈、4 必打 + 2 可选 2D 战斗、「战术演练」标准/逆熵高压双难度切换、重做三元素 VFX & 无色环地面特效、0 英文 `snake_case` 状态键泄漏、悬停中排 Boss 严守 `z_index = 5 + row` 与顶栏生存目标 0 截断。
- **自动化验证基线（Wave 5 终版）**：
  - **13 套无头测试**：累计 **1,800 passed, 0 failed**（0 `SCRIPT ERROR` / 0 内存泄漏），含 `test_data_loader`(122)、`test_battle_core`(198)、`test_ui_layout`(229)、`test_prologue_data`(249)、`test_prologue_state`(77)、`test_prologue_clues`(54)、`test_prologue_events`(80)、`test_prologue_battle_goal`(56)、`test_prologue_bridge`(98)、`test_prologue_scenes_and_ui`(222)、`test_prologue_e2e_flow`(63)、`test_prologue_worldmap_and_portals`(213)、`test_prologue_vfx_bgm_brand`(139)；
  - **全仓 `.gd` 严格静态编译与警告检查**：`0` Error / `0` Warning（检查完毕自动清理临时 `override.cfg`）；
  - **`check_godot_project.py` 资源/路径完整性检查**：`0 errors, 0 warnings`（346 files checked）；
  - **双档 100 场无头平衡模拟 + 序章 6 战验证**：全部 `0` 崩溃 / `0` 牌区不变量异常，详细统计见 §4.1。

### 4.1 双档 100 场无头平衡模拟与序章 6 战验证统计（Wave 5）

| 模拟档位 / 分组 | 场次 | 胜率 | 过关平均剩血 | 过关平均剩熵 | 平均回合数 | 崩溃 / 异常 |
|---|---:|---:|---:|---:|---:|---:|
| **标准模式（100% HP / 100% DMG）· ALL** | 100 | **98.0%** | 83.5% | 1.87 | 5.70 | 0 |
| └ 标准 · Bucket A（区域 1 初始牌组） | 64 | 100.0% | 88.5% | 1.84 | 4.61 | 0 |
| └ 标准 · Bucket B（区域 2–3 成型 Boss） | 36 | 94.4% | 74.0% | 1.91 | 7.76 | 0 |
| └ 标准 · Zone 3 Boss 仲裁者 | 12 | 83.3% | 65.8% | 1.50 | 8.90 | 0 |
| **逆熵高压（+35% 敌血 / +25% 敌攻）· ALL** | 100 | **95.0%** | 73.6% | 1.72 | 6.75 | 0 |
| └ 高压 · Bucket A（区域 1 初始牌组） | 64 | 96.9% | 85.9% | 2.02 | 5.24 | 0 |
| └ 高压 · Bucket B（区域 2–3 成型 Boss） | 36 | 91.7% | 50.5% | 1.15 | 9.58 | 0 |
| └ 高压 · Zone 3 Boss 仲裁者 | 12 | 83.3% | 46.2% | 0.90 | 11.50 | 0 |

**序章《断光》全 6 战无头 Bot 驱动验证（固定种子 + 20 变种子 = 126 场，0 崩溃）**：

| 战斗 ID | 名称 | 胜利目标 | 固定种子 | 固定种子结果 / 回合 / 剩血 | 20 场变种子胜率 / 均回合 / 均剩血 |
|---|---|---|---:|---|---|
| `B01` | 治安队核对组 | 歼灭全敌 | `39801` | 胜 / 2T / 93.8% | 100.0% / 2.80T / 92.8% |
| `B02` | 黑市地头蛇 | 歼灭全敌 | `39802` | 胜 / 3T / 83.8% | 100.0% / 3.25T / 96.2% |
| `O01` | 失控搬运机（可选） | 歼灭全敌 | `39811` | 胜 / 2T / 96.9% | 100.0% / 2.15T / 95.7% |
| `B03` | 船坞守卫机 | 歼灭全敌 | `39803` | 胜 / 4T / 90.8% | 100.0% / 4.80T / 86.8% |
| `O02` | 废弃巡逻机（可选） | 歼灭全敌 | `39812` | 胜 / 3T / 100.0% | 100.0% / 2.50T / 99.0% |
| `B04` | 凡恩清道机群 | 生存 8 回合 | `39804` | 胜 / 8T / 87.7% | 100.0% / 8.00T / 78.0% |

---

## 5. 常用命令手册（复制即用）

> ⚠️ 以下命令全部为**无头 CLI 命令**，严禁在开发主机去掉 `--headless`！

```bash
PROJ="/Users/lee/Documents/Sembo Games/card-rogue-prologue"
GODOT="/Users/lee/.local/bin/godot"

# 1. 首次或新增资产后重新导入缓存
"$GODOT" --headless --path "$PROJ" --import

# 2. 运行全部 13 套无头自动化测试
for t in \
  tests/test_data_loader.gd \
  tests/test_battle_core.gd \
  tests/test_ui_layout.gd \
  tests/test_prologue_data.gd \
  tests/test_prologue_state.gd \
  tests/test_prologue_clues.gd \
  tests/test_prologue_events.gd \
  tests/test_prologue_battle_goal.gd \
  tests/test_prologue_bridge.gd \
  tests/test_prologue_scenes_and_ui.gd \
  tests/test_prologue_e2e_flow.gd \
  tests/test_prologue_worldmap_and_portals.gd \
  tests/test_prologue_vfx_bgm_brand.gd; do
  echo "=== $t ==="
  "$GODOT" --headless --path "$PROJ" --script "res://$t" || exit 1
done

# 3. 检查全仓脚本编译（含 Autoload / class_name 注册）
"$GODOT" --headless --path "$PROJ" --script \
  "/Users/lee/.orca/bots/card-rogue-dev/.agents/skills/godot-gdscript/assets/check_scripts_compile.gd"

# 4. 校验场景、资源路径与 UID 完整性
python3 "/Users/lee/.orca/bots/card-rogue-dev/.agents/skills/godot-nodes-scenes/scripts/check_godot_project.py" "$PROJ"

# 5. 运行双档 100 场无头战斗平衡模拟与序章 6 战验证
"$GODOT" --headless --path "$PROJ" --script res://src/sim/sim_runner.gd -- --trials=100
"$GODOT" --headless --path "$PROJ" --script res://src/sim/sim_runner.gd -- --trials=100 --hp-mult=135 --dmg-mult=125
"$GODOT" --headless --path "$PROJ" --script res://src/sim/sim_runner.gd -- --prologue --trials=20

# 6. 生成 macOS .icns（修改 app_icon.png 后重生成）
ICONSET=$(mktemp -d)/app_icon.iconset && mkdir -p "$ICONSET"
for sz in 16 32 128 256 512; do
  sips -z $sz $sz "$PROJ/assets/branding/app_icon.png" --out "$ICONSET/icon_${sz}x${sz}.png" >/dev/null
  sips -z $((sz*2)) $((sz*2)) "$PROJ/assets/branding/app_icon.png" --out "$ICONSET/icon_${sz}x${sz}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$PROJ/assets/branding/app_icon.icns"

# 7. 无头导出 macOS .app 与校验签名
mkdir -p /tmp/build-nishang
"$GODOT" --headless --path "$PROJ" --export-release "macOS" /tmp/build-nishang/NiShang-HouNiao.app
codesign --verify --deep --strict /tmp/build-nishang/NiShang-HouNiao.app
```

---

## 6. 已知未完成项与接手建议路线图

1. **Wave 3–4 真机 Metal GPU 验收（macmini）**：在具备 Metal GPU 的 `macmini` 上运行全部 `CARD_ROGUE_PROLOGUE_STAGE` 预设（尤其是 `title`、`p1_minimap`、`world_map`、`battle_vfx_showcase`、`ending`），采集高清截图核对视觉、帧率与 BGM 混音听感。
2. **可选原版短音效补提（11 枚）**：原试玩版 PCK 内还有 11 枚轻量战斗/UI 短音效（`attack/burn/card/click/element/heal/hit/shield/turn/win/lose.wav`，已记录于 Wave 1A `manifest.json`），后续可按同一 QOA 解码管线评估替换或混搭程序化 `SfxSynth`。
3. **战斗数值与卡池平衡精调**：结合 100/500 场 `sim_runner.gd` 报告（目标胜率 55%–75%、过关剩血 ≤20%、BOSS 战 ≥8 回合），按「先改 `data/*.json` 再跑批验证」原则微调数值。
4. **后续章节与外围养成（火星线）**：序章结尾已预留「下一站：火星」接口；待主策划 Sembo 下发新版外围规格后，沿**永久卡库收藏 + 战前针对环境配卡 + 技能树养成**方向推进，严禁回退肉鸽爬塔模式。
5. **跨平台正式发行准备**：Windows 导出预设、macOS Developer ID 公证（Notarization）与 Steam/Itch 打包管线。

---

## 7. 关键踩坑提醒（务必避雷）

1. **macOS FreeType 空字体路径回退**：macOS 15 将 `PingFang` 移出了 `/System/Library/Fonts`，若用 `SystemFont` 会把空路径喂给 FreeType 导致汉字全变豆腐块或崩溃。全项目已强制使用内置 `res://assets/fonts/NotoSansSC-Regular.otf` / `Bold.otf` 并设置 `allow_system_fallback = false`（见 `UiTheme`），**切勿改回 `SystemFont`**。
2. **隐藏 `Label` 自动换行宽度 = 0 导致高度爆炸**：Godot 4 中 `PanelContainer` 包裹带 `AUTOWRAP_WORD_SMART` 的隐藏 `Label` 时，首次计算最小尺寸会以宽度 `0` 折行成几十行超高竖条。参见 `battle_screen.gd` `_build_floating_tooltip()`：用普通 `Control` 解耦并通过 `font.get_multiline_string_size()` 手动算高（并预留 `+16px` 底部安全留白）。
3. **QOA 解码与 Ogg 重封装**：Godot 4.8 原试玩版 PCK 中的 `.sample` 使用 `FORMAT_QOA` 压缩，不能直接调用 `save_to_wav()`；`.oggvorbisstr` 是 `OggPacketSequence` 需按 RFC 3533 重封装为标准 Ogg Vorbis 才能作为源资产导入。Wave 1A 已完成 3 轨标准还原，导入后务必确保 `.import` 中 `loop=true` 且代码里二次赋值 `loop = true`。
4. **2D 战斗背景地平线标定（`BG_GRID`）**：`BattleStage.BG_GRID` 为每张战斗背景独立标定了 6×3 透视地板四角；**任何新增或替换战斗背景图都必须同步校准其 `BG_GRID` 条目**，否则角色会悬空或踩进 UI。
5. **Shader `COLOR` 调制暗化**：在 `src/shaders/*.gdshader` 的 `canvas_item` 着色器中，必须在 `vertex()` 捕获 `varying vec4 v_modulate = COLOR;`，避免在 `fragment()` 中直接连乘 `COLOR` 导致 RGB 平方变暗。
6. **大包 Git Push（HTTP/1.1）**：本项目含高清 PNG 与 5MB Ogg 音轨，推送 GitHub 若遇 HTTP/2 `RPC failed / curl 55/92`，请临时加 `-c http.version=HTTP/1.1 -c http.postBuffer=524288000` 推送（注：本地开发 Worker 严禁擅自 `git push`，须由协调者统一发版）。
7. **无头测试退出码与 Hitstop**：Godot `--headless` 不会因 `SCRIPT ERROR` 自动返回非零，所有测试必须走 `SceneTree` Runner 计数并调用 `quit(1 if failed > 0 else 0)`；同时 `ArenaJuice.hit_stop()` 已在 headless 模式下自动旁路，避免测试卡死。
