local B = butterflies3d

-- =========================================================================
-- 2. NAVEGACAO INTELIGENTE (LEQUE DE SONDAS), DISPERSAO E POLINIZACAO
-- =========================================================================
B.DESPAWN_RADIUS = 38

local last_pollination_by_cell = {}
local POLLINATION_COOLDOWN = 180

function B.nearest_player_dist(pos)
	local best = math.huge
	for _, player in ipairs(core.get_connected_players()) do
		local ppos = player:get_pos()
		if ppos then
			local d = vector.distance(pos, ppos)
			if d < best then
				best = d
			end
		end
	end
	return best
end

local function is_obstacle_at(p)
	local name = core.get_node(p).name
	if name == "air" or name == "ignore" then
		return false
	end
	local def = core.registered_nodes[name]
	if not def then
		return false
	end
	if def.walkable then
		return true
	end
	if def.liquidtype and def.liquidtype ~= "none" then
		return true
	end
	return false
end

local function ray_clearance(origin, dir, max_dist)
	local step = 0.55
	local d = step
	while d <= max_dist do
		local p = {
			x = origin.x + dir.x * d,
			y = origin.y + dir.y * d,
			z = origin.z + dir.z * d,
		}
		if is_obstacle_at(p) then
			return d - step
		end
		d = d + step
	end
	return max_dist
end

local function rotate_dir(dir, yaw_offset, pitch_offset)
	local h = math.sqrt(dir.x * dir.x + dir.z * dir.z)
	local base_yaw = (math.atan2 or math.atan)(dir.z, dir.x) + yaw_offset
	local base_pitch = (math.atan2 or math.atan)(dir.y, math.max(h, 0.001)) + pitch_offset
	if base_pitch > 0.85 then
		base_pitch = 0.85
	elseif base_pitch < -0.75 then
		base_pitch = -0.75
	end
	local cp = math.cos(base_pitch)
	return {
		x = math.cos(base_yaw) * cp,
		y = math.sin(base_pitch),
		z = math.sin(base_yaw) * cp,
	}
end

function B.is_flower_node(pos)
	local name = core.get_node(pos).name
	return core.get_item_group(name, "flower") > 0
end

local function is_flowerbed_node(name)
	return name:sub(1, 11) == "flowerbeds:"
end

local function pos_key(p)
	return math.floor(p.x + 0.5) .. "," .. math.floor(p.y + 0.5) .. "," .. math.floor(p.z + 0.5)
end

function B.remember_flower(self, flower_pos)
	self._recent = self._recent or {}
	self._recent[#self._recent + 1] = pos_key(flower_pos)
	while #self._recent > 6 do
		table.remove(self._recent, 1)
	end
end

local function was_recently_visited(self, flower_pos)
	if not self._recent then
		return false
	end
	local k = pos_key(flower_pos)
	for _, rk in ipairs(self._recent) do
		if rk == k then
			return true
		end
	end
	return false
end

function B.get_flower_perch_pos(flower_pos)
	local node = core.get_node(flower_pos)
	local def = core.registered_nodes[node.name]
	local top_y = 0.05
	local cx, cz = 0, 0

	if def and def.selection_box and def.selection_box.type == "fixed" and def.selection_box.fixed then
		local fixed = def.selection_box.fixed
		local boxes = (type(fixed[1]) == "table") and fixed or { fixed }
		local max_y = -0.5
		local sum_x, sum_z, count = 0, 0, 0
		for _, b in ipairs(boxes) do
			if b[5] and b[5] > max_y then
				max_y = b[5]
			end
			if b[1] and b[4] and b[3] and b[6] then
				sum_x = sum_x + (b[1] + b[4]) * 0.5
				sum_z = sum_z + (b[3] + b[6]) * 0.5
				count = count + 1
			end
		end
		top_y = max_y
		if count > 0 then
			cx = sum_x / count
			cz = sum_z / count
		end
	end

	local scale = (def and def.visual_scale) or 1.0
	local adjusted_y = -0.5 + (top_y + 0.5) * scale * 0.82

	return {
		x = flower_pos.x + cx,
		y = flower_pos.y + adjusted_y + 0.03,
		z = flower_pos.z + cz,
	}
end

local function is_flower_claimed_by_other(self, flower_pos)
	local target_key = pos_key(flower_pos)
	local objs = core.get_objects_inside_radius(flower_pos, 18)
	for _, obj in ipairs(objs) do
		if obj ~= self.object then
			local ent = obj:get_luaentity()
			if ent and ent.name == B.MOD .. ":butterfly" then
				if ent._target_flower and pos_key(ent._target_flower) == target_key then
					return true
				end
				local opos = obj:get_pos()
				if opos and vector.distance(opos, flower_pos) < 0.75 then
					return true
				end
			end
		end
	end
	return false
end

function B.find_next_flower(self, pos, min_dist, max_dist)
	local r = max_dist or 14
	local minp = { x = pos.x - r, y = pos.y - 8, z = pos.z - r }
	local maxp = { x = pos.x + r, y = pos.y + 8, z = pos.z + r }
	local flowers = core.find_nodes_in_area(minp, maxp, { "group:flower" })
	if #flowers == 0 then
		return nil
	end

	local cur_below = core.get_node({
		x = math.floor(pos.x + 0.5),
		y = math.floor(pos.y - 0.6),
		z = math.floor(pos.z + 0.5),
	}).name
	local cur_is_bed = is_flowerbed_node(cur_below)
	local req_min = min_dist or 0.6
	local floor_dist = (req_min >= 4) and req_min or 0.6

	local candidates = {}
	for _, f in ipairs(flowers) do
		if not was_recently_visited(self, f) and not is_flower_claimed_by_other(self, f) then
			local d = vector.distance(pos, f)
			if d >= floor_dist then
				local below = core.get_node({ x = f.x, y = f.y - 1, z = f.z }).name
				local same_bed_bonus = (cur_is_bed and d <= 2.5 and is_flowerbed_node(below)) and -0.9 or 0
				candidates[#candidates + 1] = { pos = f, score = d + same_bed_bonus }
			end
		end
	end

	if #candidates == 0 then
		return nil
	end

	table.sort(candidates, function(a, b)
		return a.score < b.score
	end)
	local pick_limit = math.min(4, #candidates)
	return candidates[math.random(pick_limit)].pos
end

local function find_ground_y(pos)
	for dy = 0, 24 do
		local below = core.get_node({ x = pos.x, y = pos.y - dy, z = pos.z }).name
		if below ~= "air" and below ~= "ignore" then
			return pos.y - dy + 1
		end
	end
	return pos.y
end

local function too_close_to_other_cruise(self, cand)
	local objs = core.get_objects_inside_radius(cand, 4.5)
	for _, obj in ipairs(objs) do
		if obj ~= self.object then
			local ent = obj:get_luaentity()
			if ent and ent.name == B.MOD .. ":butterfly" and ent._cruise_target then
				if vector.distance(ent._cruise_target, cand) < 4.5 then
					return true
				end
			end
		end
	end
	return false
end

function B.start_high_flight(self, pos)
	local ground_y = find_ground_y(pos)
	local target_y = ground_y + 1.8 + math.random() * 1.6
	local nearby = core.find_nodes_in_area(
		{ x = pos.x - 16, y = ground_y - 4, z = pos.z - 16 },
		{ x = pos.x + 16, y = ground_y + 6, z = pos.z + 16 },
		{ "group:flower" }
	)

	local best_target = nil
	local best_score = -999

	for _ = 1, 10 do
		local cand
		if #nearby > 0 and math.random(3) ~= 1 then
			local f = nearby[math.random(#nearby)]
			local yaw = math.random() * math.pi * 2
			local r = 1.5 + math.random() * 3.5
			cand = {
				x = f.x + math.cos(yaw) * r,
				y = math.max(f.y + 1.0, target_y),
				z = f.z + math.sin(yaw) * r,
			}
		else
			local yaw = math.random() * math.pi * 2
			local dist = 5 + math.random() * 5
			cand = {
				x = pos.x + math.cos(yaw) * dist,
				y = target_y,
				z = pos.z + math.sin(yaw) * dist,
			}
		end

		local delta = vector.subtract(cand, pos)
		local len = math.max(vector.length(delta), 0.001)
		local dir = { x = delta.x / len, y = delta.y / len, z = delta.z / len }
		local clear = ray_clearance(pos, dir, 6.0)
		local crowd_penalty = too_close_to_other_cruise(self, cand) and -6 or 0
		local score = clear + (is_obstacle_at(cand) and -3 or 2) + crowd_penalty
		if score > best_score then
			best_score = score
			best_target = cand
		end
	end

	self._target_flower = nil
	self._cruise_target = best_target
	self._cruise_timer = 3.2 + math.random() * 3.8
	self._hops_left = 1 + math.random(3)
end

function B.try_pollinate_neighbor(flower_pos)
	local now = core.get_gametime() or 0
	local cell = math.floor(flower_pos.x / 8) .. "," .. math.floor(flower_pos.z / 8)
	if last_pollination_by_cell[cell] and (now - last_pollination_by_cell[cell]) < POLLINATION_COOLDOWN then
		return
	end
	if math.random(40) ~= 1 then
		return
	end

	local flower_name = core.get_node(flower_pos).name
	if core.get_item_group(flower_name, "flower") == 0 then
		return
	end
	local nearby_flowers = core.find_nodes_in_area(
		{ x = flower_pos.x - 5, y = flower_pos.y - 2, z = flower_pos.z - 5 },
		{ x = flower_pos.x + 5, y = flower_pos.y + 2, z = flower_pos.z + 5 },
		{ "group:flower" }
	)
	if #nearby_flowers >= 4 then
		return
	end

	local other_species = {}
	local seen = { [flower_name] = true }
	for _, fpos in ipairs(nearby_flowers) do
		local fname = core.get_node(fpos).name
		if not seen[fname] then
			seen[fname] = true
			other_species[#other_species + 1] = fname
		end
	end

	local bed_spots = {}
	for dy = -1, 1 do
		for dx = -2, 2 do
			for dz = -2, 2 do
				if dx ~= 0 or dy ~= 0 or dz ~= 0 then
					local cand = {
						x = flower_pos.x + dx,
						y = flower_pos.y + dy,
						z = flower_pos.z + dz,
					}
					if core.get_node(cand).name == "air" then
						local below = core.get_node({ x = cand.x, y = cand.y - 1, z = cand.z }).name
						if is_flowerbed_node(below) then
							bed_spots[#bed_spots + 1] = cand
						end
					end
				end
			end
		end
	end

	if #bed_spots > 0 then
		if #other_species == 0 then
			return
		end
		local chosen = other_species[math.random(#other_species)]
		core.set_node(bed_spots[math.random(#bed_spots)], { name = chosen })
		last_pollination_by_cell[cell] = now
		return
	end

	local cand = {
		x = flower_pos.x + math.random(-2, 2),
		y = flower_pos.y,
		z = flower_pos.z + math.random(-2, 2),
	}
	if core.get_node(cand).name ~= "air" then
		return
	end
	local below = core.get_node({ x = cand.x, y = cand.y - 1, z = cand.z }).name
	if core.get_item_group(below, "soil") > 0 then
		core.set_node(cand, { name = flower_name })
		last_pollination_by_cell[cell] = now
	end
end

local PROBE_OFFSETS = {
	{ 0.00,  0.00,  0.00 },
	{ 0.45,  0.00, -0.15 },
	{-0.45,  0.00, -0.15 },
	{ 0.90,  0.00, -0.35 },
	{-0.90,  0.00, -0.35 },
	{ 0.00,  0.48, -0.20 },
	{ 0.55,  0.42, -0.35 },
	{-0.55,  0.42, -0.35 },
	{ 1.45,  0.15, -0.60 },
	{-1.45,  0.15, -0.60 },
	{ 2.50,  0.25, -0.90 },
}

function B.steer_towards(self, pos, target, speed, dtime)
	local dx = target.x - pos.x
	local dy = target.y - pos.y
	local dz = target.z - pos.z
	local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
	if dist < 0.01 then
		return 0
	end

	local desired = { x = dx / dist, y = dy / dist, z = dz / dist }
	local look_dist = math.min(2.6, math.max(1.1, dist))
	local side_bias = self._avoid_side or 1

	local steer_dir = desired
	if ray_clearance(pos, desired, look_dist) < look_dist - 0.15 then
		local best_dir = nil
		local best_score = -999
		for _, pr in ipairs(PROBE_OFFSETS) do
			local cand = rotate_dir(desired, pr[1] * side_bias, pr[2])
			local clear = ray_clearance(pos, cand, 3.2)
			local align = cand.x * desired.x + cand.y * desired.y + cand.z * desired.z
			local score = clear * 1.45 + align * 0.65 + pr[3]
			if score > best_score then
				best_score = score
				best_dir = cand
			end
		end
		if best_dir then
			steer_dir = best_dir
		end
	end

	self._stuck_check = (self._stuck_check or 0) + dtime
	if self._stuck_check >= 0.40 then
		self._stuck_check = 0
		if self._last_pos and vector.distance(pos, self._last_pos) < 0.14 then
			self._avoid_side = -side_bias
			steer_dir = rotate_dir(desired, 1.8 * self._avoid_side, 0.55)
		end
		self._last_pos = vector.new(pos)
	end

	local prev = self._smooth_dir or steer_dir
	local blend = math.min(1, dtime * 6.5)
	local sx = prev.x + (steer_dir.x - prev.x) * blend
	local sy = prev.y + (steer_dir.y - prev.y) * blend
	local sz = prev.z + (steer_dir.z - prev.z) * blend
	local slen = math.sqrt(sx * sx + sy * sy + sz * sz)
	if slen > 0.001 then
		sx, sy, sz = sx / slen, sy / slen, sz / slen
	end
	self._smooth_dir = { x = sx, y = sy, z = sz }

	self._glide_t = (self._glide_t or math.random() * 6) + dtime * 3.2
	local flutter_y = (dist > 0.9) and (math.sin(self._glide_t) * 0.18) or 0

	self.object:set_yaw(core.dir_to_yaw({ x = sx, y = 0, z = sz }))
	self.object:set_velocity({
		x = sx * speed,
		y = sy * speed + flutter_y,
		z = sz * speed,
	})

	return dist
end