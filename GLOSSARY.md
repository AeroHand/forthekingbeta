# For The King（战就战）

《战就战》（For The King / `wangzhetest`）是一张双阵营对抗的 Dota 2 自定义战术推演地图。本术语表定义所有核心领域概念的标准名称，消除代码、KV 与 UI 之间的历史歧义。

## 阵营与战场

**Faction（阵营：光明卫队 / 黑暗兵团）**:
对局的对抗双方。光明卫队位于地图左侧（**Lane Position** 1–4），黑暗兵团位于右侧（5–8）。
_Avoid_: Left/Right Team, Team1/Team2

**Lane Position（战线位置 1–8）**:
地图上的 8 条独立出兵路线席位，决定玩家的建造区、对位对手（`±4`）与传送门归属；独立于引擎玩家编号。
_Avoid_: PlayerID, Road, Way（仅用于雇佣兵相对路选参）

**King（王者：光明圣父 / 地狱魔主）**:
双方阵营的核心首领单位，拥有按参战人数决定的多条免死生命，全部耗尽后阵亡即判本方战败。
_Avoid_: Boss

**Royal Guard（亲卫队 / 护卫队）**:
每 **Round** 在双王战场自动生成并推进的基础阵营卫兵，享受己方 **King Enhancement**。
_Avoid_: Huweidui, Creep

**Commander（指挥官）**:
玩家操控的英雄单位，负责在建造区施放战术技能与佩戴 **Armament**，不得越界进入前线战场。
_Avoid_: Hero（泛指时易与通用英雄概念混淆）

## 建造与出兵

**Effigy Base（雕像地基）**:
玩家建造区内的固定空槽实体，用于建造初始 **Troop Effigy** 或改建为固守碑。
_Avoid_: Build, Base, Foundation

**Troop Effigy（兵种雕像）**:
建造在 **Effigy Base** 上的固定建筑单位，不移动不攻击，每 **Round** 自动生成对应出战部队，可升级、折价出售或通过 **Full-Price Reclaim** 回收。
_Avoid_: NewBuild, Building, Statue

**Troop Slot（兵种槽位 Q/W/E/D/F/G/R/X）**:
每位玩家开局从 8 个兵种池各随机分配 1 个基础兵种组成的出兵列表；其中 `X` 为高 **Troops** 门槛的一次性高级槽位。
_Avoid_: BuildTable, AllTypes, Race

**Build Reroll（更换兵种列表 / 重随）**:
在备战期免费自选重随或在局内消耗 **Crystal** 重新随机 **Troop Slot** 的操作。
_Avoid_: Reroll（不区分开局重随与局内重随）

**Round（回合 / 波次）**:
每 38 秒触发一次的核心对局节拍，统一结算 **Round Income**、折半上回合新建 **Troop Effigy** 售价、全线出兵与 **Royal Guard** 刷新。
_Avoid_: Wave（单独指代回合时）

## 经济、科技与商店

**Gold（金币）**:
用于建造与升级 **Troop Effigy**、购买 **Armament** 及部分 **Mercenary** 的主要货币。

**Round Income（回合收入：Base Income / Extra Income）**:
每 **Round** 发放的 **Gold** 收入，由随回合递增的 **Base Income** 与购买 **Mercenary** / **King Enhancement** 累加的 **Extra Income** 组成。
_Avoid_: Income（易混淆单指额外收入还是总收入）

**Crystal（水晶）**:
第二核心资源，由 **Crystal Collector** 每 7 秒采集产出，用于提升 **Population**、升级 **Harvest Efficiency** 与 **Combat Research**、招募 **Mercenary** / **Duty General**、强化 **King** 及出售 **Armament**。
_Avoid_: Lumber, Lumer, Source

**Crystal Collector（水晶采集者）**:
占 1 点 **Population** 的非战斗采集单位（上限 8 名），每 7 秒按基础产量与 **Harvest Efficiency** 为玩家产出 **Crystal**。
_Avoid_: Farmer, Worker, Woker

**Harvest Efficiency（采集效率）**:
提升每名 **Crystal Collector** 单次产量的研究等级（上限 16 级）。
_Avoid_: Tech（极易与 **Combat Research** 混淆）

**Combat Research（作战研究）**:
玩家的阶段科技（0→1→2 阶），用于解锁高阶人口/采集上限、解除 **Armament** 封印槽，并在 2 阶完成时赠予一次 **Full-Price Reclaim**。
_Avoid_: TechLevel, Lib

**Population（人口 / 食物上限）**:
限制玩家可同时拥有的 **Troop Effigy** 与 **Crystal Collector** 总容量（上限 288）。
_Avoid_: Food, CurFood, FullFood, Pig

**Troops（兵力）**:
玩家场上现存全部 **Troop Effigy** 累计投入的 **Gold** 总值，用作解锁 **Armament** 槽位、高阶科技、固守与 **Duty General** 的战力门槛。
_Avoid_: Score（极易与天梯排位积分混淆）

**Mercenary（雇佣兵）**:
在水晶商店中限量招募的额外进攻单位，永久增加购买者的 **Extra Income**，于下回合延迟 1 秒经指定己方 **Lane Position** 传送门参战。
_Avoid_: Hire, NewHire

**Duty General（勤王大将）**:
满足高 **Troops** 门槛后在水晶商店征召的强力援军，直接传送至王者战场并享受 **King Enhancement**。
_Avoid_: General（易与历史工具类 `BTFGeneral` 混淆）

**King Enhancement（王者强化）**:
消耗 **Crystal** 永久提升己方 **King**、**Royal Guard** 与 **Duty General** 的攻击、生命或回血（各上限 20 级），并增加出资玩家的 **Extra Income**。
_Avoid_: BossLevelup, BossUpgrade

**Armament（军备）**:
由 **Commander** 购买和佩戴的团队光环/被动装备，同系全队唯一，出售消耗 300 **Crystal**。
_Avoid_: Arms, Item

## 战术与战斗规则

**Breakthrough & Firm Defense（防线突破与固守）**:
存活部队冲破敌方战线传送门进入王者战场并获得赏金为 **Breakthrough**；**Commander** 建造固守碑改变突破赏金与残血机制为 **Firm Defense**。
_Avoid_: FirstBlood（用于首破赏金时）, Abhere, Gushou

**Full-Price Reclaim（原价出售 / 回收）**:
**Commander** 或 2 阶 **Combat Research** 获得的一次性能力，按 100% 投入全额退还单座 **Troop Effigy**。
_Avoid_: NiCe

**Attack/Armor Matrix（攻防克制矩阵）**:
6 种攻击类型（普通/穿刺/魔法/攻城/混乱/神授）对 6 种护甲类型（轻/中/重/城/无/神授）的伤害倍率规则。
_Avoid_: AandD, Gongfang

## 历史协议保留词

以下线缆字段与回调名受基线测试（`baa6c70` / `eb742a4`）或现有客户端/KV 契约锁定，重构前暂保留原拼写，阅读时按右列含义理解：

- `woker`（NetTable）→ **Crystal Collector** 数量
- `crystal` / `Lumber` / `lumber_cost` / `MVP_TotalLumer` → **Crystal**
- `player_state.income` vs `scoreboard/pos_*.income` → 前者为 **Extra Income**，后者为 **Base Income + Extra Income**
- `Score` / `score` → **Troops**（区别于 `ranking_score` 天梯积分）
- `AllPlayers` / `PlayerS[pos]` → 按 **Lane Position**（1–8）索引，非 `PlayerID`
- `bossbool` / `boss1` / `boss2` / `bosslife1` / `bosslife2` → **King** 可见性、实体索引与剩余生命
