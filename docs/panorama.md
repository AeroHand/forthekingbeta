# 王者 HUD 维护参考

本页说明原生 HUD 和自定义面板各自负责什么、数据从哪里来，以及改动时最容易破坏的约定。联调顺序见[实机回归](workshop-validation.md)。Lua 模块边界见 [VScript 架构记录](../.agents/notes/implemented/architecture/2026-12-26-vscript-boundaries.md)。

## 原生界面边界

[地图入口](../game/dota_addons/wangzhetest/scripts/vscripts/addon_game_mode.lua)在各地图配置分支合流后对当前 GameMode 调用 [`SetForcedHUDSkin("default")`](https://docs.moddota.com/lua_server/#cdotabasegamemode)。它不改账号装扮。只有新建对局会经过这一初始化，单独重载 Panorama 无法验证它。若引擎没有这个方法，控制台会记录警告并保留原生 HUD，不能据此判定已统一皮肤。

[原生面板配置](../content/dota_addons/wangzhetest/panorama/scripts/custom_game/custom_ui_manifest.js)集中处理默认界面的功能开关。菜单、聊天、小地图、单位面板、技能、物品、金钱按钮与原生提示仍由 Dota 负责。使用新枚举时先检查当前客户端是否提供该值。

[商店适配](../content/dota_addons/wangzhetest/panorama/scripts/custom_game/native_shop.js)从当前面板向上寻找 `CustomUIRoot` 和 `Hud`。原生商店与自定义 HUD 位于不同子树，商店打开时给自定义根发布 `WzNativeShopOpen`。水晶窗口由 `WzCrystalShopOpen` 协调，网络统计通过 `WzNetGraph` 让工具栏下移。容器的显隐交给 CSS，避免子脚本写入 `.visible = true` 后覆盖避让规则。

只有识别到原生新手商店及四组军备行时，才用原生商品替代普通对战推荐。商店布局切换、商品行失效或关闭时撤销本插件设置的样式。升级 Dota 后如行结构失配，应先核对 [shops.txt](../game/dota_addons/wangzhetest/scripts/shops.txt) 和实际面板树，保留引擎的购买、搜索和物品提示。不能通过切换玩家的商店偏好解决问题。

水晶商店展开时按实际宽度和 `HUDFlipped` 为聊天留出空间。切换方向、关窗和热载时用 `ClearPropertyFromCode("margin")` 还原复合属性，单独清除左右边距会使聊天停在上次的位置。原生商店没有通用的关闭事件，每 0.2 秒检查一次缓存的面板状态。打开、重建或切换模式时，对晚到的商店根与商品行各尝试定位至多五次，成功即停。

结算时将 `VoiceChat` 移到已收起的物品栏区域，保留语音字幕，避免遮挡积分。退出或重新载入结算面板时还原边距。

[地基头像](../content/dota_addons/wangzhetest/panorama/scripts/custom_game/native_portrait.js)只在选中 `npc_dummy_build_base` 时覆盖没有可用模型的头像区。定位不到 `PortraitContainer` 或 `portraitHUD` 时保留原生面板。覆盖图不可点击，切换到雕像、出战单位或指挥官时隐藏。

## 数据与交互

| 界面 | 数据来源 | 显示与提交约定 |
| --- | --- | --- |
| 资源、指挥官 | `player_state/p_<PlayerID>` | 收入为基础加额外收入。工人字段沿用 `woker`。余额写入 `ShopButton` 下的 `GoldLabel`，定位失败才显示备用金币。 |
| 国王和计分板 | `scoreboard/meta` 与 `pos_<阵营位置>` | 位置 1–4 和 5–8 分属两队，不等于玩家 ID。根据 `showtoother` 控制对手统计。血量取自实际国王实体，升级等级和生命次数分开显示。 |
| 回合 | `round_state/current` | 客户端用游戏时间和服务端起点、周期推算进度，暂停时不能按墙钟继续倒计时。 |
| 水晶商店 | `crystal_shop/catalog` 与 `stock_<PlayerID>` | 只提交商品名和路线或强化类别。价格、门槛、补货、收入、强化上限归[服务端商店](../game/dota_addons/wangzhetest/scripts/vscripts/systems/crystal_shop.lua)判定。 |
| 开局重选 | 本地拥有并控制的地基和技能 | 只有地基仍在重选状态才显示选择提示。价格表由 KV 派生，仅用于显示。客户端不提交价格。 |
| 排行与结算 | 个人排名和 `end_screen_player_states` | [排名与结算](../game/dota_addons/wangzhetest/scripts/vscripts/mode/settlement.lua)不启用外部排名服务，不补造榜单。总积分仅向本人及观战者显示，是否展示积分列由本局数据决定。 |

### 自定义事件契约

| 方向 | 事件名 | 主要字段 | 说明 |
| --- | --- | --- | --- |
| C→S | `item_purchased` | `ItemName`, `Way` | 水晶商店购买佣兵或勤王大将，`Way=0` 为本路、`1..4` 为队内相对路线；服务端校验费用、库存与阶段。 |
| C→S | `boss_levelup` | `LevelUpType` | `attackdamage` / `health` / `healthregen`，服务端校验水晶、上限与阶段。 |
| C→S | `set_boss_controllable` | — | 请求接管己方国王控制权并短暂聚焦镜头。 |
| C→S | `reroll` | `Q..X`（`0\|1`） | 备战期免费自选槽位重随。 |
| C→S | `update_player_settings` | `show_damage_message` | 更新个人伤害飘字开关（`0\|1`）。 |
| S→C | `updatebosscontrollable` | `player`, `team` | 广播或重连补发国王控制者。 |
| S→C | `showmessage` | `Message`, `SoundName` | 下发提示文本或音效。 |
| S→C | `end_screen_player_states` | 并行数组与 `rank_mode` | 结算结果快照，客户端缓存以防面板晚到。 |

现有 NetTable 与事件线缆字段受 [nettable-sync.lua](../scripts/tests/nettable-sync.lua) 与 [verify-gameplay.lua](../scripts/verify-gameplay.lua) 对 `baa6c70` 的基线对比锁定，术语定义见 [GLOSSARY.md](../GLOSSARY.md)。历史线缆别名：`woker` 为采集者数量；`crystal` / `Lumber` / `lumber_cost` / `MVP_TotalLumer` 均指水晶；`player_state.income` 为额外收入、`scoreboard/pos_*.income` 为基础与额外之和；`Score` / `score` 为兵力（区别于 `ranking_score` 天梯积分）；`AllPlayers` / `PlayerS[pos]` 按战线位置 1–8 索引；`bossbool` / `boss1` / `boss2` / `bosslife1` / `bosslife2` 为国王可见性、实体索引与剩余生命。

重选提交前要确认八个槽位仍然可用。子布局单独热载失败时先隐藏整栏，保留本地选择，等待重新绑定。原生余额标签晚于资源面板加载时先有限重试，此后只在本地 HUD 变化时重查。连续的背包和选中事件合并到一次延迟查找，避免漏掉最后一次创建标签的事件。

计分板遮蔽属于显示规则。现有 NetTable 会复制到客户端，不能把隐藏列当作保密措施。涉及真正私有的数据应另行设计服务端协议。

顶部“强化”是两侧各自的攻击、生命与回复升级之和，和原生单位等级无关。指挥官等级与称号在资源栏。计分板和结算优先显示实际指挥官，已有 Steam 头像作为角标保留。缺少角色信息时回退到账号图像或原生占位图。

敌王进入战争迷雾后，客户端实体仍可能有效，但血量停在上次同步值。受伤的敌王连续两秒游戏时间没有血量变化时，[血条](../content/dota_addons/wangzhetest/panorama/scripts/custom_game/king_health_bar.js)会标注“上次记录”。它描述读数多久没变，不判断视野，不估算回血，也不向玩家额外同步隐藏值。血量变化即取消标注。满血、己方国王和观战视角不做此标注。

旁观者不占阵营位置。枚举对战者时跳过空号和非对战队伍，不能用人数作为玩家 ID 上界。观战和实时旁观入口均不开放玩家操作。国王控制只在收到本队的 `updatebosscontrollable` 后高亮。[玩家重连](../game/dota_addons/wangzhetest/scripts/vscripts/mode/lifecycle.lua)会恢复附属建筑归属，并向该玩家单独补发己方控制者。同帧的多个重连只扫描一次全图特效。

[窗口管理](../content/dota_addons/wangzhetest/panorama/scripts/custom_game/init.js)集中注册窗口、战场点击路由和键位。按住 J 查看，松开关闭，K 切换商店。Tools 跨局保留控制台命令名，英雄选择结束又会重建键位。每局只注册一组命令，阶段切换时重绑同一组。热更新通过面板保存的清理函数解除旧监听和计时器。关窗后停掉窗口专属工作，重新打开时先读当前快照。

结算是 Lua 动态创建的 HUD。[国王最后一次死亡](../game/dota_addons/wangzhetest/scripts/vscripts/systems/king_revival.lua)可能只有强制击杀后的下一帧检查能观察到。它和常规死亡事件汇合到 [OnKingKilled](../game/dota_addons/wangzhetest/scripts/vscripts/mode/entities.lua)，保证只结算一次。常驻脚本缓存本局结果，布局就绪后交给渲染函数，允许数据先于面板到达。重连错过一次性事件时保留退出入口，显示数据不可用。

星数按 [结算脚本](../content/dota_addons/wangzhetest/panorama/scripts/custom_game/end_screen.js) 中的本局人数和服务端 MVP 分值换算。是否展示积分取服务端最终的 `rank_mode`，还受参战人数、回合、测试模式和离场判定影响。维护显示时以实际下发数据和现有计算为准，修改计分规则需单独决定。

## 素材与排版

以 [manifest](../content/dota_addons/wangzhetest/panorama/layout/custom_game/custom_ui_manifest.xml) 为入口，布局、样式、脚本按同一功能名对应。动态子布局和加载页也要检查。每个 snippet 只保留一个根元素。样式先加载 `dotastyles.vcss_c`，再加载[公共主题](../content/dota_addons/wangzhetest/panorama/styles/custom_game/wangzhe_theme.css)和局部样式。跨文件复用类，`@define` 只在本文件使用。正文继承 Dota 字体回退链。

原生资源用已核实的 `s2r://` 路径。新增图像的可编辑来源放在 [regalia](../content/dota_addons/wangzhetest/panorama/images/custom_game/regalia/)，通过 `file://{images}/custom_game/regalia/…` 引用。图标保留透明通道，文字由本地化文件提供。自定义新词使用 `Wz` 前缀，避免与旧的资源语言包同名。两侧面板响应 `HUDFlipped`，布局按父面板的逻辑尺寸计算，测量时用 `actuallayoutwidth / actualuiscale_x` 换算。

商店入口和资源栏共用 `WzResourceColumn`。在 4∶3 下用较窄的列宽避开原生头像和物品栏。两者由不同布局定位，入口的底边距要加上资源栏的底边距、高度及少量像素取整余量。改动后分别测量左右翻转下 `ResourceDock`、`CrystalShop_Button` 与原生 `center_with_stats` 的边界。

强化光环的修饰器从 `images/spellicons/custom/bosslevelup.png` 解析图标。替换 `regalia/crown.png` 时同步更新此副本，两个路径都需要独立的编译纹理。
