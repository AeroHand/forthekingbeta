return {
	-- 单项表示左右使用相同技能，双项按光明、黑暗排列。
	kingSkills = {
		[10] = {"jn_king_10"},
		[20] = {"jn_king_20_left", "jn_king_20_right"},
		[30] = {"jn_king_30_left", "jn_king_30_right"},
		[40] = {"jn_king_40"},
		[50] = {"jn_king_50"},
		[60] = {"jn_king_60"},
		[70] = {"jn_king_70_left", "jn_king_70_right"},
	},
	excludedBuildings = {
		npc_unit_Q3_2z = true,
		npc_unit_R8_00_RT = true,
		npc_unit_R8_10_RT = true,
	},
	guardAbilities = {
		npc_unit_huweidui_left_BZ = {"jn_hwd_shanbi"},
		npc_unit_huweidui_right_BZ = {"jn_hwd_shanbi"},
	},
	facilityUnits = {
		npc_dummy_build_base = true,
		npc_dummy_lib = true,
		npc_dummy_pig = true,
		npc_dummy_gushoubei = true,
		npc_dummy_banner = true,
		npc_unit_R8_00_RT = true,
		npc_unit_R8_10_RT = true,
		npc_unit_Q3_2z = true,
	},
}
