# Dota 2 引擎兼容参考

适用于 wangzhetest 的四张在用地图。下列引擎行为在 Windows Workshop Tools 7052 上核对。升级后请按[联调步骤](workshop-validation.md)重新取样。前端与原生面板的边界见 [HUD 维护参考](panorama.md)。

## 新局、重载和重连

- 调整英雄池、KV、地图配置或引擎 HUD 皮肤后须新开对局。同一版本的 `script_reload` 可用于重绑事件、过滤器和同步任务。不要在旧版升级引导中途跨版本换脚本，旧引导可能没有新结算所需的扣款记录。此时无法从当前价格或余额可靠还原历史扣款。
- [生命周期](../game/dota_addons/wangzhetest/scripts/vscripts/mode/lifecycle.lua)按引擎状态常量推进。选人时按实际参战者建立路线，观众占用的玩家 ID 不算空路。准备期允许随机补选，进入游戏后再次检查已选、已分配和已登记的英雄。异步创建回调必须核对玩家、路线和对局阶段。
- 指挥官出生时只保留[本图技能](../game/dota_addons/wangzhetest/scripts/vscripts/config/commander_abilities.lua)。原生军团技能也可能使用相同前缀。免费传送卷轴在独立的回城槽，出生后还可能延迟到达。正式开战只解除开局锁，避免同时取消玩家付费重选的锁。
- 房间阶段的掉线可能早于建表。等选人分配路线后采样连接状态，仅按引擎确认的放弃记录回合。重连恢复控制、附属建筑归属和本队提示。跨版本、真实客户端断网和本地直接调用重连回调应分别记录。

## DataDriven 与引擎事件

| 现象 | 检查位置和约定 |
| --- | --- |
| 技能面板有价格，战斗伤害、距离或冷却为零 | 用 `AbilityValues` 存放数值，保持字段名和多级值顺序。旧 `AbilitySpecial` 的原始内容可读，不能证明 `GetLevelSpecialValueFor` 读到了同一值。等级索引从 0 起算，动态距离先学习到 1 级再查。 |
| 同一事件重复伤害、缺少治疗或少召唤 | 同一层的同名动作可能按最后一份参数执行多次。不同参数的动作分在独立目标作用域，刻意重复的相同动作应保持次数。改动前核对目标、阵营、动作顺序和随机调用顺序。 |
| 热载后回调失效 | 保留 `RunScript` 的文件路径、大小写和旧函数名。子模块可以已缓存，每次执行入口仍需在当前作用域绑定函数。见[入口测试](../scripts/tests/kv-bindings.lua)。 |
| 引导提前结束，或效果在死亡后仍然存在 | 记录本次施法的技能、目标和所有者。晚到的事件不能只按修饰器名称撤销新施法。用[游戏时间计时器](../game/dota_addons/wangzhetest/scripts/vscripts/core/schedule_game_time.lua)处理暂停和超时。 |
| 光环交接漏掉一次攻击，或移出范围后仍有增益 | 同名原生光环可先换施法者，下一帧才换技能句柄。F9 先查仍存在的原生光环，必要时向接替者取技能。可同时继承的 W2 两档抗性各自登记和释放。 |
| 反复换装会损失生命，或攻击叠层让上限加倍 | 设置基础生命前同时读取当前值、基础上限和总上限。装备与王者光环按[精确比例](../game/dota_addons/wangzhetest/scripts/vscripts/systems/health_bonus.lua)四舍五入。Q5 的临时上限和单次治疗独立结算。 |

## 经济和军备

[金币账本](../game/dota_addons/wangzhetest/scripts/vscripts/core/gold.lua)分开读写可靠和不可靠金币。`GetGold` 是两者的总额，不能把它加上奖励后直接写入其中一个账户。

[升级引导](../game/dota_addons/wangzhetest/scripts/vscripts/building/channel_cost.lua)开始时，当前版本已经扣除技能金币并启动冷却。通过检查才预占水晶或人口，结算时先取走记录。退款清除冷却，下一次真实付费会重新启动冷却。同帧收入可能恰好抵消费用，余额不能用作订单编号。该判据仅用于有正冷却的付费升级。雕像建造另走[人口预占和回滚](../game/dota_addons/wangzhetest/scripts/vscripts/building/construction.lua)。

[订单过滤器](../game/dota_addons/wangzhetest/scripts/vscripts/mode/filters.lua)以发令者和指挥官实际槽位核对物品。右键出售的 `units` 可以为空。成交前预留水晶，复核时仍持有原物则释放预扣。权杖切换阶段后用新实体继续核验。合成锁开启时允许有空位的主栏单买互补零件。原生商店可能先将卷轴放进背包，购买事件只将这张卷轴移入已解锁的空位。

8 系仅己方生效的被动军备（`item_armament_4/16/19/23/24/25/26/33`）改由 `Passive` 修饰器的 `OnCreated`/`OnDestroy`（`Mode 3/4` → [OwnerArmaments](../game/dota_addons/wangzhetest/scripts/vscripts/systems/owner_armaments.lua)）事件驱动维护。多档 `item_datadriven` 物品的隐藏被动修饰器须按档位区分名称（`modifier_armament_X` / `_level2` / `_level3`）：Source 2 在配方自动合成时会原地复用同名被动修饰器并替换技能句柄，不会触发旧档 `OnDestroy` 或新档 `OnCreated`。升档时先移除旧档子增益再挂新档，卸下时按活跃登记表与物品句柄保护同帧合成的新装备。核对实际加成时至少覆盖现有单位、新出兵、友方其他玩家、升级、出售、近战与远程限制以及攻击免疫单位（待命雇佣兵与反射镜像）。

## 资源加载与原生警告

引擎会单独读取两份补充配置。[中立物品](../game/dota_addons/wangzhetest/scripts/npc/npc_neutral_items_custom.txt)只保留空的 `neutral_items` 根节点，[语音规则](../game/dota_addons/wangzhetest/scripts/talker/response_rules_custom.txt)只含注释。缺文件会令 `DOTANeutralItems` 或 `CResponseSystem` 报错。不要复制原生表或新增掉落、语音规则来消除警告。原生表路径是 `scripts/npc/neutral_items.txt`，层级在 `neutral_tiers` 下。

[资源检查器](../scripts/verify-dota-resources.py)从本地 VPK 目录和官方物品表核对直接路径、佩饰模型、显式粒子和 [PopupNumbers](../game/dota_addons/wangzhetest/scripts/vscripts/core/popup_numbers.lua) 的跳字路径。`AbilityTextureName` 按技能和物品分开查找。除编译后的 Panorama 纹理，仍有图标依赖 `resource/flash3/images` 下的 PNG。

加 `--dependencies` 时，[依赖检查](../scripts/workshop/resource_links.py)读取 Source 2 版本 12 文件头和外部引用表 `RERL`。脚本和物品引用、Panorama 编译文件以及 [addoninfo.txt](../game/dota_addons/wangzhetest/addoninfo.txt) 中各地图的 VPK 是独立入口。地图内部的同名资源只对该图生效。报告的每条缺失链从入口指向一个无法解析的文件。引擎临时拼出的其他路径和声音事件名仍需实机验证。

`NOTE outside checked roots` 表示从上述入口没有找到引用链。旧粒子 `particles/sdm_hat.vpcf` 依赖缺失的 `models/hat/christmas_hats_002.vmdl`。如果重新启用该粒子，先恢复原模型并复查依赖和游戏画面。

遇到缺失先比较同版本、未挂载任何 addon 的本地 `dota` 地图和自定义新局。7052 两边都请求了缺失的投影圆环材质、迷你首领反伤粒子、`blueglow1`、玩家 0 和两个播报员图标。前者能追到原生 `scan_inner_edge` 和 `scan_outer_edge`。保留原始路径和日志，新增请求逐条追溯，避免在 addon 放同名资源覆盖全局效果。

模型和粒子已加载也可能报内部参数警告。[D3 升级兵](../game/dota_addons/wangzhetest/scripts/npc/kv/units/race_d.kv)的饰品 6914 引用 `zeus_arcana_chariot_c` 子粒子，其中两盏灯的半衰距离为 60，零亮度距离为 0。[G2 分支](../game/dota_addons/wangzhetest/scripts/npc/kv/units/race_g.kv)的育母蜘蛛模型会提示 `face_shrink`。移除饰品、模型或预载会影响外观或首次加载。

### 技能音效

声音事件和声音文件分别检查。旧事件失效时，控制台可能没有提示。[技能事件表](../content/dota_addons/wangzhetest/soundevents/wangzhe_abilities.vsndevts)用独立的 `WangZhe.` 前缀引用游戏内已有的六个音效文件，由[预载清单](../game/dota_addons/wangzhetest/scripts/vscripts/precache.lua)注册。施放和命中分别按原先的 `FireSound` 目标播放。无需打包音频。

核对路径、音量、音高、随机范围、衰减和混音组时使用[旧版英雄事件配置](https://github.com/SteamDatabase/GameTracking-Dota2/tree/627581e4b83ce371cbab8702c04faadbbd6ea805/game/dota/pak01_dir/soundevents/game_sounds_heroes)。同一文件在新版事件里可能具有不同音高或限流设置。建造成功提示 `challenge.success` 未找到可靠的原始播放配置，保留原调用。

Workshop Tools 7052 在本机只能读到 VPK 中的编译音效，未自动写入时长。事件表显式设置的 `vsnd_duration` 来自对应 `.vsnd_c` 的采样帧数除以采样率。更新游戏后用 `resourceinfo` 只读检查其 DATA 块里的 `m_sampleCount` 和 `m_nRate`。若原声长度有变，一并更新时长和编译产物。

### 战斗中的两类提示

- `Missing Attachment attach_attack1` 来自远程普攻。R4 三档的飞龙和雇佣兵 4 的食人魔有 `attach_hitloc`，没有普攻挂点。[R4 的追加弹道](../game/dota_addons/wangzhetest/scripts/vscripts/abilities/race_r.lua)已使用命中点。核查时从投射物过滤器区分 `is_attack`、来源和技能，再记录飞行时间、命中次数及伤害。给脚本弹道设置挂点不会改变原生普攻。
- `CDOTA_AttackRecordManager::RemoveRecord` 的索引 1023 警告可由 DataDriven 的 `CleaveAttack` 触发，原生地图单独调用 `DoCleaveAttack` 也会出现。没有副目标时仍可能报警。逐次比较主目标和侧面目标的扣血，并与卸下分裂、等待修饰器移除后的攻击对照。E6 要下正常攻击指令以覆盖 `OnAttackStart`。单独 `ApplyDamage` 即使扣血一致也缺少 `OnCleaveAttackLanded`，按圆形自行选敌还会改变命中边界。保留原生分裂。

### 脚本特效和技能继承

`CGameParticleManager` 的 `Unable to lookup attachment` 要单独查。[军备 32](../game/dota_addons/wangzhetest/scripts/vscripts/abilities/armaments.lua)的两级火焰在增益创建时采样受益兵的模型。有 `attach_attack1` 时跟随武器，缺少时保持原来的 `follow_origin`。由该兵身上对应装备者、对应物品的修饰器管理特效。不要改变[出兵时的装备筛选和掷骰](../game/dota_addons/wangzhetest/scripts/vscripts/systems/spawn_armaments.lua)或把粒子挂在指挥官身上。

隐藏分支 X8 吞噬和 E2_11 缝合可继承技能，模型挂点仍属于接收者。[被动特效](../game/dota_addons/wangzhetest/scripts/vscripts/abilities/passive_particles.lua)先检查当前模型，眼睛、翅膀和螺旋桨需要整组挂点。护甲与导弹保留反馈，依次回退到命中点和实体原点。常驻粒子由本次修饰器通过 `AddParticle` 管理，限时跳字在设置完控制点后释放索引。`RemoveAbility` 后旧被动仍可能收到事件，此时 `keys.ability` 可能为空。验证时要分别检查技能、修饰器和实体的生命周期。

Q5_10 的暗影之舞保留两层烟雾。[增益配置](../game/dota_addons/wangzhetest/scripts/npc/kv/abilities/race_q.kv)提供基础效果，[创建回调](../game/dota_addons/wangzhetest/scripts/vscripts/abilities/race_q.lua)把第二层交给一秒增益。控制点 0 至 2 跟随命中点，3 和 4 分别跟随左右眼。模型缺少哪一处挂点，只有该控制点跟随实体原点。把第二层挂在常驻被动上会令烟雾在增益结束后继续显示。

[X4 的治疗链](../game/dota_addons/wangzhetest/scripts/vscripts/abilities/race_x.lua)可能经过没有命中点的传送门、工人或建造占位模型。中继者先是上一段的终点，再是下一段的起点，两次都要查当前模型。直接跳过中继者会改变后续治疗的目标、次数和衰减。

### 施法定位实体

[烈酒](../game/dota_addons/wangzhetest/scripts/npc/kv/abilities/king_and_commander.kv)和[军备](../game/dota_addons/wangzhetest/scripts/npc/kv/items/armaments.kv)用 `CreateThinker` 放置不可见的 `npc_dota_thinker`。模型 `invisiblebox` 没有命中挂点。直接指向它的粒子控制点在 `follow_origin` 下保留 `"TARGET" ""`，顺序和数量决定控制点编号。烈酒的起点仍是船长的剑。进入 `ActOnTargets` 后，目标可能已经变成受益兵，不要批量替换命中挂点。

定位实体会在最后一个修饰器结束后由引擎回收。只限制技能效果的时长，永久的 `modifier_phased` 仍会留住实体。这里给无碰撞状态及只执行 `OnCreated` 的定位修饰器设置 40 秒上限，覆盖烈酒的完整增益并给音画收尾留出时间。持续型军备仍由原有 `%duration` 控制光环、伤害和结束事件。兵身上的独立增益不继承定位实体的回收时间。旗帜有单独的销毁回调，军备 36 的无碰撞状态属于召唤兵。
