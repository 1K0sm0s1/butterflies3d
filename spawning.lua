local B = butterflies3d
local MOD = B.MOD

-- =========================================================================
-- 5. SPAWN NATURAL COM DIVERSIDADE DE ESPECIES
-- =========================================================================
core.register_abm({
	label = "Spawn butterflies near flowers",
	nodenames = { "group:flower" },
	neighbors = { "air" },
	interval = 20,
	chance = 45,
	action = function(pos)
		local tod = core.get_timeofday() or 0.5
		if tod < 0.25 or tod > 0.75 then
			return
		end
		local nearby = core.get_objects_inside_radius(pos, 24)
		local count = 0
		local used = {}
		for _, obj in ipairs(nearby) do
			local ent = obj:get_luaentity()
			if ent and ent.name == MOD .. ":butterfly" then
				count = count + 1
				if ent._species then
					used[ent._species] = true
				end
				if count >= #B.SPECIES_LIST then
					return
				end
			end
		end

		local available = {}
		for _, sp in ipairs(B.SPECIES_LIST) do
			if not used[sp] then
				available[#available + 1] = sp
			end
		end
		local chosen = (#available > 0)
			and available[math.random(#available)]
			or B.SPECIES_LIST[math.random(#B.SPECIES_LIST)]

		core.add_entity(
			{ x = pos.x, y = pos.y + 0.45, z = pos.z },
			MOD .. ":butterfly",
			core.serialize({ species = chosen, has_pollen = false, placed = false })
		)
	end,
})
