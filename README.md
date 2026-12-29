# AxmolFighter · 第三人称战斗 Demo

从学院的试衣间选人、换装，再穿过传送门挑战机械守卫。胜负都能返回学院。本仓提供可独立运行的 Godot 源码和所需资源，不需要服务器，也不包含预编译包。

## 从源码运行

1. 打开 **Godot 4.8 标准版**（非 .NET）。仅试玩不需要 Blender。
2. 在项目管理器导入 [project.godot](project.godot)，打开项目并等待资源导入完成。
3. 按 **F5** 运行项目，入口是 [main.tscn](main.tscn)。Mac 若将功能键用于系统控制，按 `fn` + `F5`。

## 操作

先点击游戏窗口。默认角色是神月：在学院按 `C` 打开试衣间，按 `Tab` 依次切换神月、LING、莉莉姆；从默认角色按两次即可选中莉莉姆。按 `Esc` 返回学院，保持初始镜头，按住 `W` 走向传送门。

| 场景 | 按键 |
| --- | --- |
| 学院、战斗 | `W/A/S/D` 或方向键相对镜头移动；右键拖动或 `Z/X` 转镜头，滚轮缩放，`R` 回到角色背后。 |
| 试衣间 | `1`–`6` 分别切换上衣、武器、领饰、发型、裤装／下装、鞋靴；`B` 预览底衣，`A/D` 转身，滚轮拉近，`R` 恢复全身，`C` 或 `Esc` 返回。 |
| 传送门、结算 | 靠近门按 `E` 进入副本；胜负结算后按 `Enter` 返回学院。 |
| 战斗 | `Tab` 锁定或解除锁定；`J` 四段普攻，`F` 冲斩，`空格` 闪避，`V` 震开近敌并强化直接伤害。 |
| 招式 | `Q` 翻页，`K/L/U/I` 施放当前页四招，共四页 **16 招**。悬停招式图标查看说明，换页不会重置冷却。 |
| 环视 | `F6` 暂停玩法并隐藏界面，`A/D` 环视，`Esc` 或 `F6` 退出。换装与结算时不可进入。 |

每人六个部位各有两款，共 64 种搭配；各自的搭配在本次运行内保留。三人共用招式，换武器不会改变命中范围。莉莉姆在学院和副本普通移动时悬浮，松开方向键后缓落；悬浮只改变画面，不改变战斗判定。第一次战斗可先锁定，再等守卫接近后连按 `J`；看到反击预警时配合方向键闪避。

## 源码测试与重放

在项目根目录运行。下面的 macOS `zsh` 示例使用指定的 Alice 工作卷隔离临时文件与用户目录；若路径不存在或不可写，不要照抄该路径。编辑器 F5 不依赖 Alice；在另一台机器运行测试命令时，可用该机独立、可写的工作目录和 Godot 4.8 标准版可执行文件。

```zsh
(
  GODOT=/Applications/Godot.app/Contents/MacOS/Godot
  base=/Volumes/Alice/OpencodeTmp
  mount | grep -Fq ' on /Volumes/Alice (' || exit 1
  [[ -d "$base" && -w "$base" && "${base:A}" == "$base" && "$(stat -f %d "$base")" == "$(stat -f %d /Volumes/Alice)" ]] || exit 1
  tmp=$(mktemp -d "$base/godot-check.XXXXXXXX") || exit 1
  export TMPDIR="$tmp" TMP="$tmp" TEMP="$tmp" HOME="$tmp" CFFIXED_USER_HOME="$tmp"
  "$GODOT" --headless --path . --import || exit 1
  for suite in session combat fx camera main hero wardrobe roster face posture; do
    "$GODOT" --headless --path . --script "res://tests/${suite}_test.gd" || exit 1
  done
  # 可选：需要图形桌面；只做无界面测试时删去下一行。
  "$GODOT" --path . --fixed-fps 60 --disable-vsync --script res://tests/playthrough.gd
)
```

十套测试覆盖会话、战斗、特效、镜头、主场景、角色、换装、选人、表情和姿态。重放自动注入键鼠输入，检查六轮战斗的命中、状态和胜负，产物写入 `TMPDIR`。重放时保持窗口可见，不要手动输入；固定帧率不用于性能评估。

## 可选：重建模型与导出

- **Blender 5.2.6 LTS**：将 `hero/` 中的 `build_hero.py`、`portrait.py`、`ling.py`、`lilim.py` 与 `art_source/ual1/UAL1_Standard.glb` 按原相对路径复制到独立工作目录，把 `TMPDIR`、`TMP`、`TEMP`、`HOME`、`CFFIXED_USER_HOME` 指向该目录。从副本根运行 `blender --background --factory-startup --python-exit-code 1 --python hero/build_hero.py`，再分别加 `-- ling`、`-- lilim` 运行。`blender` 换成实际可执行文件路径。脚本会覆盖脚本旁的同名 GLB；核对产物后再替换工程资源并重新导入。
- **Mac Apple Silicon 导出**：[tools/export_mac.zsh](tools/export_mac.zsh) 仅在 macOS 图形会话下使用。需要官方 Godot 4.8 标准版、匹配的官方导出模板 `macos.zip`，以及已挂载且可写的 `/Volumes/Alice/OpencodeTmp`；脚本不允许改用其他卷。运行 `GODOT_MAC_TEMPLATE=/绝对路径/macos.zip ./tools/export_mac.zsh build/mac-release`，输出目录须不存在。Godot 不在默认位置时用 `GODOT_APP` 指定。输出为本地临时签名、未公证的 ARM64 构建。

## 来源、许可与边界

- 跑步动作源来自 Quaternius UAL1 Standard；此处的 [CC0 1.0 声明](art_source/ual1/License.txt) 仅适用于随仓附带的 UAL1 动作源。
- 角色和场景为本 Demo 制作的三维资产，未附原始 Spine 素材。
- 神月和 LING 急停时脚步可能回跳；武器和衣物偶有穿插，校门附近部分机位可能遮挡腿部。自动测试不能代替画面和操作检查。
