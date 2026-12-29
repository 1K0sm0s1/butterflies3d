local B = butterflies3d
local MOD = B.MOD

-- =========================================================================
-- 4. ITENS DE INVENTARIO E INTEGRACAO OPCIONAL COM REDE EXISTENTE
-- =========================================================================
local NET_ITEMS = {
	["fireflies:bug_net"] = true,
	["mobs:net"] = true,
}

function B.is_holding_net(player)
	if not player or not player:is_player() then
		return false
	end
	local wield = player:get_wielded_item()
	return wield and NET_ITEMS[wield:get_name()] == true
end

for _, sp in ipairs(B.SPECIES_LIST) do
	local pal = B.SPECIES[sp]
	core.register_craftitem(MOD .. ":butterfly_" .. sp, {
		description = pal.label,
		inventory_image = B.make_wing_tex(pal),
		on_place = function(itemstack, placer, pointed_thing)
			if pointed_thing.type ~= "node" then
				return itemstack
			end
			local p = vector.new(pointed_thing.above)
			p.y = p.y + 0.35
			local obj = core.add_entity(p, MOD .. ":butterfly", core.serialize({
				species = sp,
				has_pollen = false,
				placed = true,
			}))
			if obj and placer and not core.is_creative_enabled(placer:get_player_name()) then
				itemstack:take_item()
			end
			return itemstack
		end,
	})
end
