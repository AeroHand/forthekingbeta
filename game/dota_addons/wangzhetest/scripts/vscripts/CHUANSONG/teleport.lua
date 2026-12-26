-- Thin map-trigger entry shim required by .vmap/.vpk entities.
-- Business logic lives in systems/portal_teleport.lua.
local portalTeleport = require("systems/portal_teleport")

OnStartLeft = portalTeleport.OnStartLeft
OnStartRight = portalTeleport.OnStartRight
StopHero = portalTeleport.StopHero
order_portal_player = portalTeleport.order_portal_player
order_portal_player2 = portalTeleport.order_portal_player2
