# Agent Note: 用稳定的 VScript 入口隔离模块和引擎作用域
Status: implemented

## Problem

地图入口、DataDriven 的 RunScript、客户端和服务端并不共享同一个脚本作用域。只把函数移动到子文件并调用 require，可能在模块已缓存时丢失当前作用域的回调。战斗期间改动函数名、重排随机调用或复用已发送的数据也会改变游戏行为。

## Decision

保留 [地图入口](../../../../game/dota_addons/wangzhetest/scripts/vscripts/addon_game_mode.lua) 以及 `abilities.lua`、`building.lua` 与地图触发器入口 `CHUANSONG/teleport.lua`（转发至 `systems/portal_teleport.lua`）。少量独立的 KV 回调已迁往 `abilities/combat_callbacks.lua` 与 `systems/king_revival.lua`。地图入口把 mode 模块的方法绑定到地图自己的类。abilities 和 building 的子模块返回回调，旧入口按原顺序显式绑定。`config/tech_tree.lua`（由 `mode/player_setup.lua` 引入）必须先于 `building.lua` 创建 `building_tech`。服务端与客户端分别注册强化光环，客户端不执行购买或加成结算。

静态映射放在 config，跨玩法的玩家位置和网络同步放在 core，单位创建和伤害处理放在 systems。技能执行采用原有 DataDriven 定义。按单位名直接取技能列表，保留列表内部顺序。只复用未向引擎提交的临时表，已发送对象和比较缓存保持独立。

建造在校验前预占人口。取消、替换、出售和创建失败可能在同一帧交错。[建造模块](../../../../game/dota_addons/wangzhetest/scripts/vscripts/building/construction.lua)持有预占和退款标志，[替换模块](../../../../game/dota_addons/wangzhetest/scripts/vscripts/systems/build_swap.lua)复用相同的技能归属检查。已取消的预占不能再次退款，来自其他技能的迟到回调不能结束当前建造。热载前已经开始的施法可能没有预占记录。

## Alternatives considered

逐项改写 KV 的 ScriptFile 会扩大迁移范围。让模块加载时只写一次全局函数无法保证重复进入 RunScript 的绑定。把所有索敌结果缓存到下一帧会忽略期间的召唤、死亡和换兵。

## Consequences

新增回调时同步维护兼容入口。运行 [等价检查](../../../../scripts/verify-gameplay.lua) 需要 Lua 5.3 及本地基线提交 baa6c70。该检查覆盖装配、重选、结算和映射，无法模拟引擎施法和客户端修饰器。改动入口后必须新开测试局，检查地基施法、中断、升级、跨回合出售和光环显示。

[中断回归](../../../../scripts/tests/build-rollback.lua)覆盖旧技能回调、双重校验、失败重试和出售。事件只提供技能句柄，同一技能连续施放时，无法仅靠该句柄区分不同次施法的回调。
