# Card Rogue（Godot 4 战术卡牌肉鸽）

纯玩法驱动的 2D 6×3 站位战术卡牌肉鸽原型，使用 **Godot 4.8-stable（Forward+）** 从零构建，采用「纯规则核 + 数据层 + 表现层」三层解耦架构。当前公开仓库包含已验证可玩的**核心战斗系统、商业级动态战斗 UI、着色器、全套运行期美术与无头测试套件**。

## 核心玩法特性

- **2D 6×3 透视战场**：左侧 3×3 为玩家侧、右侧 3×3 为敌方侧（`tile = y × 6 + x`，`y=0` 后排 / `y=2` 前排）；四方向推拉位移、`pull_to_center` 向心聚拢、碰撞伤害、可爆燃铁桶/力场障壁与敌方红框攻击预警（2D 射程）。
- **40° 俯视战斗背景 + 逐图透视网格**：每张背景独立标定地面四角（`BG_GRID`），角色脚底锚定格心、带接触影与脚底护盾光环；顶部信息栏显示头像、名字、血条、弱点与意图，悬停后排单位时前排遮挡自动半透明。
- **三系元素切换与相变红利**：动能 / 热能 / 重力切换（付出 EP 成本，触发冲量/燃跃/塌缩等相变增益），形态牌随当前主元素切换分支效果。
- **7 种战场实景天象**：静稳、热浪、富氧、狂风、重压、寒潮、极光（含超频强化形态），通过着色器与双景深粒子层直接作用于整个战斗场景。
- **过载 / 临界 / 失控狂暴**：60% 进入临界增伤，满 100% 触发失控狂暴（全伤 ×2、全牌 -1 费，但碎盾且受伤 ×2）。
- **×100 整数确定性规则核**：所有核心结算可脱离 UI 在 `godot --headless` 下固定种子复现与批量模拟。
- **动态表现与自定义操纵台**：
  - `24×32` 细分网格角色着色器（锁脚不对称呼吸、披风风场、机甲活塞起伏、区域轮廓光与选择性 HDR 辉光）。
  - 残影前冲、凸四边形新月斩、折线电弧、星爆闪光与倾斜弹跳暴击数字。
  - 手绘锻铁黄铜 EP 反应炉、三向背光切态开关、立体堆叠抽/弃牌堆、八角结束回合铭牌、星盘天象仪与玻璃过载锅炉管。
  - 小丑牌式手牌 3D 倾角高光、闲置波浪与抽牌堆飞入发牌动画，以及 3 路程序化 PCM 音频（`SfxSynth`）。

## 环境要求与快速启动

- **Godot 4.8-stable**（支持 Forward+ 渲染）
- 克隆后直接运行主战斗界面（`res://src/ui/battle_screen.tscn`）：

```bash
git clone https://github.com/Dm4ever1997/card-rogue.git
cd card-rogue
godot --path .
```

首次用 Godot 编辑器打开或命令行运行 `--headless --import --quit` 会自动生成本地 `.godot/` 缓存。

## 操作说明

| 操作 | 按键 / 交互 |
| --- | --- |
| 出牌 / 瞄准 | 点击或拖拽卡牌至绿色高亮目标格（非指向牌上拖或点击） |
| 切换主元素 | `1` 动能 / `2` 热能 / `3` 重力 |
| 结束回合 | `E` 或点击右侧「结束回合」铭牌（进入弃牌阶段最多选 2 张弃掉） |
| 查阅完整牌组 | `D` 或点击顶部牌组图标 |
| 查看战斗结算日志 | `L` 或点击顶部日志图标 |
| 取消选中 / 关闭弹窗 | `Esc` 或鼠标右键 |

## 无头校验、测试与模拟

```bash
# 数据加载与完整性校验
godot --headless --path . --script res://tests/test_data_loader.gd

# 核心战斗规则与边界测试
godot --headless --path . --script res://tests/test_battle_core.gd

# 多分辨率 UI 布局与交互测试（1280×720 / 1536×720 / 1280×960）
godot --headless --path . --script res://tests/test_ui_layout.gd

# 无头战斗模拟脚本
godot --headless --path . --script res://src/sim/sim_runner.gd

# 实机 GPU 截图采集（可通过 CARD_ROGUE_SHOT_DIR 指定输出目录，默认 user://screenshots）
CARD_ROGUE_SHOT_DIR=./shots godot --path . --resolution 1280x720 --script res://tools/capture_screenshots.gd
```

## 目录结构

```text
card-rogue/
├── assets/art/          # 运行期美术资源（背景、45 张卡面、5 套卡框、16 单位立绘、4 件 HUD 部件）
├── data/                # 数据驱动 JSON 配置（卡牌、敌人、星象、地形、核心、模块、变异等）
├── docs/                # GDD、美术规范（ART_BIBLE.md）与机制说明文档
├── src/
│   ├── core/            # 纯确定性战斗规则核（零 UI 依赖）
│   ├── data_loader/     # JSON 读取与数据模型封装
│   ├── shaders/         # 场景氛围、动态单位网格、卡牌金属光泽、EP 炉与过载锅炉管着色器
│   ├── sim/             # 无头战斗策略 Bot 与批量模拟脚本
│   └── ui/              # 战斗舞台、手牌、VFX、自定义 HUD 组件与音频合成器
├── tests/               # 数据、核心规则与多分辨率 UI 自动化测试
├── tools/               # 抠图清理脚本（Swift/CoreGraphics）与实机截图脚本
└── project.godot
```

> 注：未完成的肉鸽外围系统（地图、商店、铁匠铺、事件、存档与进阶）暂未并入 `main`，以保证主分支开箱即玩且全部测试通过。

## 协作开发约定

- 建议通过功能分支 + Pull Request 合并到 `main`。
- 严格遵守 GDScript 2.0 静态类型声明（`project.godot` 已启用 `untyped_declaration` 与 `unsafe_property_access` 警告）。
- 保持 `src/core/` 纯逻辑与 `src/ui/` 解耦，数值维持 ×100 整数尺度。
- 修改 `src/shaders/` 中的 `canvas_item` 着色器时，在 `vertex()` 中捕获 `varying vec4 v_modulate = COLOR;`，避免直接乘 `COLOR` 导致 RGB 平方变暗。
- 提交 PR 前确保 `test_data_loader.gd`、`test_battle_core.gd`、`test_ui_layout.gd` 全部 `0 failed`。
