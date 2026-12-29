local B = butterflies3d
local MOD = B.MOD

-- =========================================================================
-- 1. GERADOR PROCEDURAL DE TEXTURAS 16x16 E MODELOS NODEBOX
-- =========================================================================
local function paint(fn, h)
	h = h or 16
	local data = {}
	for y = 0, h - 1 do
		for x = 0, 15 do
			local c = fn(x, y)
			local r, g, b, a = 0, 0, 0, 0
			if c then
				r = tonumber(c:sub(2, 3), 16)
				g = tonumber(c:sub(4, 5), 16)
				b = tonumber(c:sub(6, 7), 16)
				a = tonumber(c:sub(8, 9), 16) or 255
			end
			data[#data + 1] = string.char(r, g, b, a)
		end
	end
	return "[png:" .. core.encode_base64(core.encode_png(16, h, table.concat(data)))
end

local body_tex = paint(function(x, y)
	if (x == 5 or x == 10) and y == 6 then
		return "#18121e"
	end
	return y % 3 == 0 and "#4a332d" or "#2b1c19"
end)

local body_pollen_tex = paint(function(x, y)
	if (x == 5 or x == 10) and y == 6 then
		return "#18121e"
	end
	if (x * 7 + y * 13) % 9 < 2 then
		return "#fff066"
	end
	return y % 3 == 0 and "#4a332d" or "#2b1c19"
end)

local SPECIES = {
	monarch = {
		label = "Monarch Butterfly",
		border = "#16110e",
		vein = "#231914",
		dot = "#f4efe6",
		base = "#c95b12",
		shade = "#9e3f08",
		highlight = "#df7924",
	},
	morpho = {
		label = "Blue Morpho Butterfly",
		border = "#171412",
		vein = "#123456",
		dot = "#d9e8f2",
		base = "#1b6ca8",
		shade = "#124878",
		highlight = "#2e8bc0",
	},
	swallowtail = {
		label = "Swallowtail Butterfly",
		border = "#1b1915",
		vein = "#2a261e",
		dot = "#efe6c8",
		base = "#c7a94e",
		shade = "#9b7e32",
		highlight = "#dbc26e",
	},
}

local SPECIES_LIST = { "monarch", "morpho", "swallowtail" }

local function make_wing_tex(pal)
	local art = paint(function(x, y)
		local dx = math.abs(x - 7.5)
		local dy = math.abs(y - 7.5)
		local edge = dx * 0.92 + dy * 0.85

		if edge > 10.6 then
			return nil
		end
		if x == 0 or x == 15 or y == 0 or y == 15 or edge > 8.6 then
			if (x + y * 2) % 5 == 0 and edge > 9.1 and edge < 10.2 then
				return pal.dot
			end
			return pal.border
		end

		local angle = (math.atan2 or math.atan)(y - 7.5, dx + 0.5)
		if math.abs(math.sin(angle * 4.5)) < 0.16 then
			return pal.vein
		end

		if dx < 2.4 then
			return pal.shade
		elseif dx > 4.2 and dy < 4.5 then
			return pal.highlight
		end
		return pal.base
	end)
	return art .. "^[opacity:245"
end

local WING_POSES = {
	open = {
		{-12, 1.0, -1, -1, 1.35, 6},
		{1, 1.0, -1, 12, 1.35, 6},
		{-9, 1.0, -7, -1, 1.35, -1},
		{1, 1.0, -7, 9, 1.35, -1},
	},
	up = {
		{-8, 1.0, -1, -1, 10, 6},
		{1, 1.0, -1, 8, 10, 6},
		{-6, 1.0, -7, -1, 8, -1},
		{1, 1.0, -7, 6, 8, -1},
	},
	down = {
		{-10, -4, -1, -1, 1.0, 6},
		{1, -4, -1, 10, 1.0, 6},
		{-8, -3, -7, -1, 1.0, -1},
		{1, -3, -7, 8, 1.0, -1},
	},
	closed = {
		{-1.35, 1.0, -1, -1.0, 12, 6},
		{1.0, 1.0, -1, 1.35, 12, 6},
		{-1.35, 1.0, -7, -1.0, 9, -1},
		{1.0, 1.0, -7, 1.35, 9, -1},
	},
}

local function to_nodebox(boxes, oy)
	local out = {}
	for _, b in ipairs(boxes) do
		out[#out + 1] = {
			b[1] / 16, (b[2] + oy) / 16, b[3] / 16,
			b[4] / 16, (b[5] + oy) / 16, b[6] / 16,
		}
	end
	return { type = "fixed", fixed = out }
end

local BODY_BOXES = {
	{-1, -1, -5, 1, 1, 4},
	{-1, -1, 4, 1, 1, 6},
	{-2, 1, 5, -1, 4, 7},
	{1, 1, 5, 2, 4, 7},
}

for _, state in ipairs({
	{ suffix = "fly", oy = 0, pollen = false },
	{ suffix = "fly_pollen", oy = 0, pollen = true },
	{ suffix = "perch", oy = 0, pollen = false },
	{ suffix = "perch_pollen", oy = 0, pollen = true },
}) do
	core.register_node(MOD .. ":body_" .. state.suffix, {
		drawtype = "nodebox",
		node_box = to_nodebox(BODY_BOXES, state.oy),
		tiles = { state.pollen and body_pollen_tex or body_tex },
		paramtype = "light",
		groups = { not_in_creative_inventory = 1 },
		drop = "",
	})
end

for _, sp in ipairs(SPECIES_LIST) do
	local wtex = make_wing_tex(SPECIES[sp])
	for pose_name, boxes in pairs(WING_POSES) do
		core.register_node(MOD .. ":wings_" .. sp .. "_" .. pose_name, {
			drawtype = "nodebox",
			node_box = to_nodebox(boxes, 0),
			tiles = { wtex },
			use_texture_alpha = "blend",
			sunlight_propagates = true,
			paramtype = "light",
			groups = { not_in_creative_inventory = 1 },
			drop = "",
		})
	end
end

B.SPECIES = SPECIES
B.SPECIES_LIST = SPECIES_LIST
B.make_wing_tex = make_wing_tex
