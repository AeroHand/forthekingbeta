if PlayerCalc == nil then
	PlayerCalc = class({})
end

function PlayerCalc:GetPlayerByPosition(i_player_position)
	return PlayerS[i_player_position].player
end
function PlayerCalc:SetPlayerIDPosition(i_player_id,i_player_position)
	PlayerCalc[i_player_id]=i_player_position
end
function PlayerCalc:GetPlayerIDByPosition(i_player_position)
	return PlayerS[i_player_position].playerid
end

function PlayerCalc:GetPlayerPositionByID(i_player_id)
	if type(i_player_id) ~= "number" or i_player_id < 0 then return nil end
	-- InitPlayer 建立双向映射。兼容热载入前尚未建立索引的局。
	local position = PlayerCalc[i_player_id]
	if position and PlayerS[position] and PlayerS[position].playerid == i_player_id then
		return position
	end
	for _, PlayerPosition in pairs(AllPlayers) do
		if PlayerCalc:GetPlayerIDByPosition(PlayerPosition) == i_player_id then
			return PlayerPosition
		end
	end
	-- 观战者和未分配的席位本来就没有路线。
	return nil
end
