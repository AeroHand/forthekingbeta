# 在 Workshop Tools 回归战斗和 HUD

从干净的新局验证[引擎兼容性](engine-compatibility.md)和 [HUD 与数据约定](panorama.md)，再把同一套源文件对应的编译资源带回仓库。需要可运行 wangzhetest 的 Dota 2 Workshop Tools、Git、Node.js、Python 3、Lua 5.3 及 luac。等价测试会读取 Git 历史，浅克隆需确认本地有 `baa6c70` 和 `eb742a4`。

## 1. 核对工作目录

在仓库根目录运行以下 PowerShell 命令。把 `$dota` 改成本机实际 Steam 库路径。

```powershell
$dota = 'E:\SteamLibrary\steamapps\common\dota 2 beta'
$addon = 'dota_addons\wangzhetest'
git status --short --branch
git log -n 10 --oneline
Get-Item "$dota\content\$addon", "$dota\game\$addon" | Format-List FullName,LinkType,Target
node scripts/verify-all.mjs
python -B scripts/verify-dota-resources.py "$dota" --dependencies
```

依赖检查把仓库的编译文件和地图与指定安装目录中的原生资源一起读取。出现 `FAIL` 时，沿输出的路径从右向左排查缺失文件和引用者。另查[未接入资源的提示](engine-compatibility.md#资源加载与原生警告)。日常只查直接引用时可以省略 `--dependencies`。

两棵目录都要核对。联接指向本仓库时直接编辑仓库。若是独立副本，先比较源端、目标端和上次同步的哈希。传入有改动的源码、脚本、资源和本地化文件，保留目标端独有的工作。避免把旧的 `game` 编译产物反向覆盖 Tools 的新输出。若改过建造费用，用 `python scripts/verify-panorama.py --write-prices` 更新显示价格并审查差异。

默认 KV 检查比较工作区和 HEAD。修改技能事件或数值后，用 `node scripts/verify-kv-split.mjs --contracts` 单查契约并审查预期差异。需要复查旧字段迁移时，运行 `node scripts/verify-kv-split.mjs --from eb742a4 --to a04309c`。这两个提交之间可以逐项对比有序动作、重名键和每级数值。后续修复已调整部分动作的目标作用域。

## 2. 新建本地测试局

用 Dota MCP 的 `dota_status` 和 VConsole 的 `status` 确认当前 Addon 和地图。若状态为 unknown，结合加载的 spawngroup、服务端 `GetMapName()` 与 `GameRules:State_Get()` 判定。先保留他人正在使用的局。在 Tools 菜单运行以下命令。

```text
dota_launch_custom_game wangzhetest testmode
```

在 VConsole 检查 `OnForcedHUDSkinChanged`、`Runtime Error`、`PanoramaScript` 和缺失资源。选将后在 Panorama Debugger 比较原生头像、小地图和自定义根的位置。检查是否仍显示装扮皮肤和第二套顶栏。截图前把鼠标移离窗口边缘，等开局镜头解锁，确认边缘滚动没有把视角移出战场。保留一张没有打开工具窗的截图。重新进入新局再检查一次。若有另一台装有 HUD 皮肤的客户端，记录它进入前、局内、实断重连和离局后的状态。

Tools 运行时让引擎按依赖更新素材。不要与运行中的 Dota 并发写同一批资源，也不要对布局树做强制递归编译。只在自己可结束的测试局用 `dota_disconnect` 退回菜单。

## 3. 检查交互和可见性

- 记录开战前后的地基眩晕、金币分账和已解锁槽位。重载两次，比较路线、指挥官实体、回合和王命。付费升级依次测试资源不足、打断、重试和成功，确认只扣退一次。
- 在原生商店分别先买部件、先买卷轴，覆盖背包落位、满栏升级与合成锁。右键出售前后对比水晶、金币、近远程友军的属性和光环。国王升级后换装，检查当前生命与总上限的比例。
- 选到 G3 和 Q7 时，各造一座 G3 初级雕像和 Q7 的 21 分支雕像。用先知的圣礼覆盖两座雕像，应有两名 G3 和四名 Q7。核对六个召唤物都没有击杀赏金、到时离场，雕像仍在。
- 在准备期修改选择并确认，切换地基、雕像和指挥官，检查技能和头像。建造后分别取消、升级、出售，比较金币、人口和积分。
- 按住 J 并松开，用 K 打开水晶商店，依次检查雇佣路线、将领补货、强化上限和余额不足。打开原生军备商店，再打开设置和排行。检查互斥、鼠标提示和战场点击。切换小地图方向后重新开关商店，聊天应恢复原位。
- 暂停数秒并恢复，比较倒计时和补货。切换国王控制者并重连，核对本队控制提示、附属建筑和资源。触发最后一条命的结算，检查只出现一张表，J/K 不能重新打开窗口，离开按钮能返回菜单。
- 用相同入口切换 `1v1`、`2v2` 和 `3v3`。多人局加入旁观者或机器人，检查每个参战者的线路与阵营，对比对方数据开放前后的表格。没有排行服务时应见空状态。
- 记录客户端实际尺寸和 HUD 根节点宽高。至少比较 720p、1366×768、1600×900、1080p、1440p、16∶10、4∶3、21∶9、大地图和网络统计。只调整面板尺寸或替换标签的测试应单列，不能代替客户端分辨率和语言切换。

## 4. 验证交付资源

使用无探针、无临时开局延时的仓库源码再进一局，打开各动态布局至结算。独立目录先检查 Tools 的实际输出。

```powershell
python scripts/verify-panorama.py --compiled "$dota\game\$addon\panorama"
```

该检查验证引用路径、Source 2 资源头和数据块，并逐个比较已引用 JS 的源码与编译内容。它不能判断纹理是否清晰或 CSS 是否正确显示。若提示 `compiled JS differs from source`，核对 Steam 源文件、热载状态和临时探针。对于 XML、CSS 和图片，另查 Tools 编译记录和游戏截图。

独立目录只回收本次修改对应的产物，保留其他文件。回到仓库运行 `node scripts/verify-all.mjs --compiled` 和 `git diff --check`。使用 `git diff --cached --stat` 复核暂存范围，分别记录实机、离线回放和未覆盖的场景。

## Dota 更新后复测数值和出兵（可选）

这两项检查会创建临时单位，交战会影响战场和经济。只用可结束的本地机器人局。脚本在仓库的 [scripts/workshop](../scripts/workshop/) 下，正常运行地图时不会加载。

1. 在 Windows 同步独立测试副本，回到 Tools 菜单。运行 `python scripts/workshop/probes.py "$dota" stage`，确认输出 `STAGED`。工具在副本入口末尾追加带校验的测试代码，拒绝目录联接、硬链接或与仓库不同的入口。写入与还原都需独占入口，如果文件正被其他进程占用，保留对方工作，等其释放后再试。工具不负责同步其他脚本和 KV。
2. 新开单人 `testmode`。正式开战后通过 `dota_run_lua` 调用 `GameRules:VerifyWzValues()`。控制台的 `[WZ_VALUES]` 依次报告结果、唯一条目、分级读数、费用与距离读数、错误数。按名称读取会合并两条同值的 `jn_E3_00`。配方总价包含前置物品，施法距离在学会技能后读取。
3. 回到菜单，新开 `1v1`、`2v2` 或 `3v3`。测试脚本把组队阶段延至 24 秒，此时在 VConsole 输入 `dota_bot_populate`。确认只有自己一名真人，选将并等双方指挥官就绪后调用 `GameRules:VerifyWzWaves()`。每批双方各最多 10 种单位，顺序相反，每隔 13 秒游戏时间换一批。`[WZ_WAVES]` 依次报告结果、种类、创建数、已学技能数、错误数。
4. 在 7052 与当前配置下，参考输出分别为 `PASS 579 1341 695 0` 和 `PASS 196 392 518 0`。缺少终止行、`blocked`、`ABORT`、`EMPTY` 和 `FAIL` 都不能判通过。出兵通过只代表主单位和初始技能检查成功。另查同局的 `Script Runtime Error` 和战斗日志，并按第 3 节验证正常购买、额外出兵和技能实际效果。
5. 退回菜单运行 `python scripts/workshop/probes.py "$dota" restore`，再运行不带动作的 `python scripts/workshop/probes.py "$dota"`，应为 `CLEAN`。如果校验失败，保留副本并人工比较入口。还原后按第 4 节另开干净局验收。

出兵时还会按兵种在一侧检查一次初始远程模型。`missing attach_attack1` 行给出单位名、模型和命中挂点编号，末尾的 `ranged … missing …` 分别统计远程兵种数和缺普攻挂点的兵种数。将清单与本局真实发射警告逐项比对。未发射、战斗中换模型、继承技能或脚本弹道要另测，见[战斗提示与对照](engine-compatibility.md#战斗中的两类提示)。

## 区分军备火焰和普攻弹道（可选）

单人 `testmode` 里分别给指挥官装备一级、二级军备 32。用 R4 的三档雕像出兵，另用有武器挂点的 R2 对照。军备按概率触发，先确认兵身上有 `modifier_armament_32_buff`，再看火焰、攻击和移除增益后的清理。只统计确实触发的样本。R4 普攻飞出时可能仍有原生投射物提示，创建火焰时不应有[脚本挂点错误](engine-compatibility.md#脚本特效和技能继承)。

单独检查特效时，可让该物品对测试兵直接调用 `ApplyDataDrivenModifier`，依次施加上述增益和 `modifier_armament_32_buff_crit`。移除前者应同时清掉火焰和后者。直接施加只覆盖修饰器及特效，不能验证自然触发率或判断哪些兵种会获得军备。

## 验证施法位置和回收（可选）

在单人 `testmode` 的空地布置一名友军和距离不同的敌兵。每次施放前后用 `Entities:FindAllByClassnameWithin("npc_dota_thinker", point, 120)` 对照定位实体，记住本次新增的句柄。按[定位实体的寿命](engine-compatibility.md#施法定位实体)等待游戏时间超过 40 秒，确认该句柄失效。暂停期间不计时。

- 船长施放烈酒，检查剑到落点的特效、范围内外的友军、指挥官技能换回及增益结束时间。
- 光明石和辉耀分别检查落点、致盲和最后一次伤害。用零回复、零魔抗的普通敌兵测辉耀，范围内应累计扣 400 点。军备 10 需要选中敌方单位，而非指定地面位置。
- 军备 9 的攻速增益在定位实体消失后仍应存在。还要检查范围光环的余效、雷暴施法后出售或升级，以及剑刃风暴的收尾音。
- 沿直线依次放置花仙、友军甲、友方传送门和友军乙，间距依次为 600、350、350。隔离其他友军。两名友军均用无自行回复的 `npc_unit_Q5_10_PZ`，生命设为 180/720。首跳需要 650 范围内生命高于 5% 且不超过 70% 的普通友军，后续每跳只在上一位受益者的 500 范围内选取。
  让法力足够、冷却就绪的花仙正常普攻附近敌兵。确认特效经过传送门，甲、乙生命分别回到 480 和 372。换成圣莲应为 580 和 436。将传送门换成工人、建造占位模型分别复测。核对冷却及控制台的挂点提示。

## 复查技能声音（可选）

修改[技能事件表](engine-compatibility.md#技能音效)后，在 Tools 检查 `soundevents/wangzhe_abilities.vsndevts_c` 已更新，再开新局。选将完成后，用服务器 Lua 查询 `PlayerResource:GetSelectedHeroEntity(0):GetSoundDuration("WangZhe.Weave", "")`。7052 的绑定要求传第二个字符串，传模型名却会报警。用空串时应返回正时长。返回负值时先检查预载和编译结果。

先记录 `log_dumpchannels` 中的 `SoundOperatorSystem` 级别和 `snd_sos_show_soundevent_start` 当前值。短时开启 `log_verbosity SoundOperatorSystem max` 和 `snd_sos_show_soundevent_start true`。按[音效用例](../scripts/tests/ability-sounds.py)触发船长烈酒及 F2、F8、G4、W2 的技能。对照 `Start Sound Event: WangZhe.`、施法位置、受影响单位和原有增益。测试结束立即恢复两个原值。时长只能证明引擎解析到了事件。声道、距离衰减和多单位同时播放的听感需要在客户端另验。

## 单独复测技能继承（可选）

两组均为 Tools 单独生成的隐藏分支，不能从正常选兵入口进入。在本地单人 `testmode` 选一块空地，避开正常出兵的路线。用 `CreateUnitByName` 创建独立单位，再用 `AbilityManager:AddAndSet` 赋予下列指定技能。分别检查施法者是否学会了原技能、修饰器层数、控制台的 `Unable to lookup attachment` 和 `Script Runtime Error`。

- X8 有升级定义，但未加入初始兵种池。给 `npc_unit_X8_00_LH` 配置 `jn_X8_00a`。在 500 范围内只放一名敌兵，依次用带 `jn_E4_10` 的 E4、带 `jn_G3_00a` 的 G3 和带 `jn_R6_00` 的 R6 测试，每次另起一组。让 X8 施放吞噬。目标应死亡，X8 应获得对应技能，在缺少挂点时仍保留护甲反馈。
- 缝合属于[当前科技树](../game/dota_addons/wangzhetest/scripts/vscripts/config/tech_tree.lua)未开放的 E2_11 分支，仅用于 Tools 兼容测试。先放带 `jn_E4_10` 的 `npc_unit_E4_10_SS`，再在 300 范围内生成同队的 `npc_unit_E2_11_BS`，赋予 `jn_E2_11`。等 0.1 秒的缝合动作完成后确认已获得活性护甲。用低伤害敌兵攻击，护甲应每五次受击增加一层，六层封顶。此测试不需要改动科技树。
- 分别让两种接收者继承 `npc_unit_Q5_10_PZ` 的 `jn_Q5_10`，另留一只原兵作对照。继承完成后将三者生命调至各自上限的 12%，让低伤害敌兵各普攻一次。确认烟雾、回血和攻击免疫同时出现，一秒后增益结束，烟雾消散。保留原有冷却，再将三者生命降到 12% 后各受击一次，确认均未重触发。检查控制台是否出现 `attach_eyeL` 或 `attach_eyeR` 查询失败。

## 复测网络同步开销（可选）

统一检查会对比 [NetTableSync](../scripts/tests/nettable-sync.lua) 和 `baa6c70` 的写表内容、顺序、缓存及已发送对象，覆盖重连、热载和回调重入。要测量开销，在仓库根目录运行 `lua scripts/tests/nettable-sync.lua --benchmark`。脚本模拟六名玩家，交替运行两个版本，分别报告数据不变、部分变化、全部变化时每次调用的耗时和堆增长中位数。采样时暂停 Lua 垃圾回收，读写次数来自模拟接口。不要用这些数字推算专服 CPU、网络带宽或画面帧率。
