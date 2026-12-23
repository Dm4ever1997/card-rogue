# 《逆熵-候鸟》（Godot 4）

科幻战术卡牌策略与 3/4 俯视叙事探索游戏，使用 **Godot 4.8-stable（Forward+）** 从零构建，严格遵循「纯规则核 + 数据层 + 表现层」三层解耦架构。

> **协作者 / AI Agent 接手请先阅读：[`HANDOFF.md`](HANDOFF.md)**（涵盖项目铁律、三层架构、全量预设钩子、命令手册与踩坑指南，一文即可上手）。

## 当前版本亮点（`feature/prologue-map`）

- **序章《断光》v1.1 完整可玩**：P1 管廊 → P2 聚居区 → P3 断桥 → P4 黑市仓 → P5 旧船坞 → P6 发射台，6 张 1920×1080 3/4 俯视探索场景、全双向物理通道、点击小地图直达 `M` 夜城垂直全地图总览与已解锁区域一键快速传送；支持 `WASD`/方向键优先与可选鼠标左键按住寻向行走、足尘粒子、`±6%` 脚步音高微变及就近交互柔光呼吸。
- **叙事解谜与养成闭环**：12 条线索与 4 条结论的线索板拼合、4 处偶遇锚点 × 2 变体、P4 配电箱接线、P5 CRT 终端 `417` 解谜、固定商店兑换、7 号遗漏线索免费回收、持久牌组成长（11→21/25 张）与 K-7 升空结局。
- **2D 6×3 透视战术战斗核 & 战术演练**：三系元素切换（动能 / 热能 / 重力）与相变红利、7 种实景天象、过载 / 临界 / 失控狂暴、2D 四方向推拉碰撞与近战追击 AI、`fire` / `lava` / `gravity_well` / `oxygen` / `emp_field` 无色环地面特效、三元素差异化攻击特效、六边形护盾涟漪与破盾碎片反馈；「战术演练」内置**标准模式**与**逆熵高压（+35% 敌血 / +25% 敌攻）**双难度切换。
- **完整品牌与视听集成**：专属《逆熵-候鸟》金属徽章 Logo、标题纹章、黄铜铆钉菜单框、`app_icon.icns` 与专属 `k7_liftoff.png` K-7 升空原画；无损还原《逆熵》原版 3 轨背景音乐（`main_bgm.ogg` / `planet_ambient.ogg` / `intro_bgm.wav`）与三总线动态淡入淡出；全套 27 枚 `128×128` Mipmap 商业战斗与地图图标与全套商业战斗/UI 精修。

## 环境要求与快速运行

- **Godot 4.8-stable**（支持 Forward+ 渲染）
- 首次导入与启动：

```bash
# 1. 无头初始化资源导入缓存（.godot/）
godot --headless --path . --import

# 2. 在具备 GPU 环境的机器上启动主流程（序章《断光》+ 战术演练）
godot --path .

# 3. 可选：通过环境变量直达指定阶段（详见 HANDOFF.md §3.2）
CARD_ROGUE_PROLOGUE_STAGE=battle_vfx_showcase godot --path .
```

## 无头测试与验证

```bash
# 核心规则、数据、UI 布局与序章全链路无头测试（共 13 套）
godot --headless --path . --script res://tests/test_data_loader.gd
godot --headless --path . --script res://tests/test_battle_core.gd
godot --headless --path . --script res://tests/test_ui_layout.gd
godot --headless --path . --script res://tests/test_prologue_e2e_flow.gd
godot --headless --path . --script res://tests/test_prologue_worldmap_and_portals.gd
godot --headless --path . --script res://tests/test_prologue_vfx_bgm_brand.gd

# 双档 100 场无头平衡模拟（标准 / 逆熵高压）与序章 6 战验证
godot --headless --path . --script res://src/sim/sim_runner.gd -- --trials=100
godot --headless --path . --script res://src/sim/sim_runner.gd -- --trials=100 --hp-mult=135 --dmg-mult=125
godot --headless --path . --script res://src/sim/sim_runner.gd -- --prologue --trials=20
```

更多目录全景、信号接口、macOS 无头打包流程与协作规范，请参阅 [**`HANDOFF.md`**](HANDOFF.md) 与 [`docs/PROLOGUE_SPEC_V1_1.md`](docs/PROLOGUE_SPEC_V1_1.md)。
