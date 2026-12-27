-- KV RunScript 与 addon_game_mode 共用入口，在当前脚本作用域按原顺序绑定回调。
-- building_tech 由先加载的 config/tech_tree.lua（经 mode/player_setup.lua）创建，不能在此重建科技树。
local construction = require("building/construction")
building_tech.ApplyTechSkills = construction.ApplyTechSkills
buildbuilding = construction.buildbuilding
conditions = construction.conditions
CancelBuild = construction.CancelBuild
Xconditions = construction.Xconditions

local upgrades = require("building/upgrades")
UpTechLevelStart1 = upgrades.startResearch
UpTechLevelSuccess1 = upgrades.UpTechLevelSuccess1
UpTechLevelCancel1 = upgrades.cancelUpgrade
UpTechLevelStart2 = upgrades.startResearch
UpTechLevelSuccess2 = upgrades.UpTechLevelSuccess2
UpTechLevelCancel2 = upgrades.cancelUpgrade
UpFoodStart = upgrades.UpFoodStart
UpFoodSuccess = upgrades.UpFoodSuccess
UpFoodCancel = upgrades.cancelUpgrade
UpTechStart = upgrades.UpTechStart
UpTechCancel = upgrades.cancelUpgrade
UpTechSuccess = upgrades.UpTechSuccess

local sale = require("building/sale")
SaleBuild = sale.SaleBuild
UpFarmerStart = upgrades.UpFarmerStart
UpFarmerCancel = upgrades.UpFarmerCancel
UpFarmerSuccess = upgrades.UpFarmerSuccess

local commander = require("building/commander")
fangkabing = commander.fangkabing

local reroll = require("building/reroll")
ReRollBuildsStart = reroll.ReRollBuildsStart
GetRandomBuild = reroll.GetRandomBuild
ReRollBuilds = reroll.ReRollBuilds
ReRollCancel = reroll.ReRollCancel

zhenya = commander.zhenya
NiCeStart = sale.NiCeStart
NiCeSuccess = sale.NiCeSuccess
NiCeCancel = sale.NiCeCancel
gushouStart = commander.gushouStart
gushou = commander.gushou
gushouCancel = commander.gushouCancel
RemoveX = reroll.RemoveX

local banner = require("building/banner")
bannaer_remanaStart = banner.bannaer_remanaStart
bannaer_remanaCancel = banner.bannaer_remanaCancel
bannaer_remanaSuccess = banner.bannaer_remanaSuccess
banner_haste = banner.banner_haste
banner_lvlupStart = banner.banner_lvlupStart
banner_lvlupCancel = banner.banner_lvlupCancel
banner_lvlupSuccess = banner.banner_lvlupSuccess

liejiu = commander.liejiu
legion_shengli = commander.legion_shengli
hex_conditions = construction.hex_conditions
hex_build = construction.hex_build
