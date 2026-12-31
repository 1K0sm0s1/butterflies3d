local B = butterflies3d
local MOD = B.MOD

-- =========================================================================
-- 3. ENTIDADES (ASAS E CORPO PRINCIPAL)
-- =========================================================================
local function sync_wings(self, pos)
	if not self._wing_obj or not self._wing_obj:get_luaentity() then
		return
	end
	local p = pos or self.object:get_pos()
	if p then
		self._wing_obj:set_pos(p)
	end
	self._wing_obj:set_velocity(self.object:get_velocity() or { x = 0, y = 0, z = 0 })
	self._wing_obj:set_yaw(self.object:get_yaw() or 0)
end

local function steer_and_sync(self, pos, target, speed, dtime)
	local dist = B.steer_towards(self, pos, target, speed, dtime)
	local vel = self.object:get_velocity()
	local base_yaw = (vel and (vel.x * vel.x + vel.z * vel.z) > 0.0001)
		and core.dir_to_yaw({ x = vel.x, y = 0, z = vel.z })
		or (self.object:get_yaw() or 0)
	self.object:set_yaw(base_yaw)
	sync_wings(self, pos)
	return dist
end

local function remove_butterfly(self)
	if self._wing_obj then
		self._wing_obj:remove()
		self._wing_obj = nil
	end
	self.object:remove()
end

core.register_entity(MOD .. ":wings", {
	initial_properties = {
		visual = "wielditem",
		visual_size = { x = 0.21, y = 0.21 },
		textures = { MOD .. ":wings_monarch_open" },
		use_texture_alpha = true,
		glow = 3,
		physical = false,
		pointable = false,
		static_save = false,
	},
	on_step = function(self)
		local owner = self._owner
		if not owner or not owner:get_luaentity() then
			self.object:remove()
		end
	end,
})

local function set_pose(self, perched, wing_pose)
	local pos = self.object:get_pos()
	if not pos then
		return
	end
	local body_node = MOD .. ":body_" .. (perched and "perch" or "fly") .. (self._has_pollen and "_pollen" or "")
	if self._last_body ~= body_node then
		self._last_body = body_node
		self.object:set_properties({ textures = { body_node } })
	end

	if not self._wing_obj or not self._wing_obj:get_luaentity() then
		local obj = core.add_entity(pos, MOD .. ":wings")
		if obj then
			obj:get_luaentity()._owner = self.object
			obj:set_yaw(self.object:get_yaw() or 0)
			obj:set_velocity(self.object:get_velocity() or { x = 0, y = 0, z = 0 })
			self._wing_obj = obj
		end
	end

	local wing_node = MOD .. ":wings_" .. self._species .. "_" .. wing_pose
	if self._wing_obj and self._wing_obj:get_luaentity() and self._last_wing ~= wing_node then
		self._last_wing = wing_node
		self._wing_obj:set_properties({ textures = { wing_node } })
	end
end

local function flap_slow(self, dtime, interval)
	self._flap_t = (self._flap_t or 0) + dtime
	if self._flap_t < interval then
		return
	end
	self._flap_t = 0
	self._flap_step = ((self._flap_step or 0) % 4) + 1
	local pose = (self._flap_step == 1 and "up")
		or (self._flap_step == 3 and "down")
		or "open"
	set_pose(self, false, pose)
end

core.register_entity(MOD .. ":butterfly", {
	initial_properties = {
		visual = "wielditem",
		visual_size = { x = 0.21, y = 0.21 },
		textures = { MOD .. ":body_fly" },
		collisionbox = { -0.11, -0.08, -0.11, 0.11, 0.12, 0.11 },
		selectionbox = { -0.15, -0.10, -0.15, 0.15, 0.15, 0.15 },
		physical = true,
		collide_with_objects = false,
		glow = 3,
	},

	get_staticdata = function(self)
		return core.serialize({
			species = self._species,
			has_pollen = self._has_pollen == true,
			placed = self._placed == true,
		})
	end,

	on_activate = function(self, staticdata)
		local data = (staticdata and staticdata ~= "") and core.deserialize(staticdata) or nil
		local pos = self.object:get_pos()

		if data and not data.placed and pos and B.nearest_player_dist(pos) > B.DESPAWN_RADIUS then
			self.object:remove()
			return
		end

		self._species = (data and data.species and B.SPECIES[data.species]) and data.species
			or B.SPECIES_LIST[math.random(#B.SPECIES_LIST)]
		self._has_pollen = data and data.has_pollen == true or false
		self._pollen_timer = self._has_pollen and (14 + math.random() * 8) or nil
		self._placed = data and data.placed == true or false
		self._recent = {}
		self._avoid_side = (math.random(2) == 1) and 1 or -1
		self._hops_left = 2 + math.random(2)
		self._despawn_t = 0
		self.object:set_armor_groups({ immortal = 1 })
		set_pose(self, false, "open")
	end,

	on_deactivate = function(self)
		if self._wing_obj then
			self._wing_obj:remove()
			self._wing_obj = nil
		end
	end,

	-- Captura apenas se o jogador segurar a rede existente (fireflies:bug_net ou mobs:net)
	on_punch = function(self, puncher)
		if not B.is_holding_net(puncher) then
			return
		end
		local inv = puncher:get_inventory()
		local item = ItemStack(MOD .. ":butterfly_" .. self._species)
		if inv and inv:room_for_item("main", item) then
			inv:add_item("main", item)
			remove_butterfly(self)
		end
	end,

	on_step = function(self, dtime)
		local pos = self.object:get_pos()
		if not pos then
			return
		end
		dtime = math.min(dtime, 0.1)

		if not self._placed then
			self._despawn_t = (self._despawn_t or 0) + dtime
			if self._despawn_t >= 4.0 then
				self._despawn_t = 0
				if B.nearest_player_dist(pos) > B.DESPAWN_RADIUS then
					remove_butterfly(self)
					return
				end
			end
		end

		if self._has_pollen and not (self._perching and self._perching > 0) then
			self._pollen_timer = (self._pollen_timer or 14) - dtime
			if self._pollen_timer <= 0 then
				self._has_pollen = false
				self._pollen_timer = nil
			end
		end

		local tod = core.get_timeofday() or 0.5
		local is_night = (tod < 0.23 or tod > 0.77)

		if is_night then
			self._cruise_target = nil
			if not self._target_flower or not B.is_flower_node(self._target_flower) then
				self._target_flower = B.find_next_flower(self, pos, 0, 14)
			end
			if self._target_flower then
				local perch = B.get_flower_perch_pos(self._target_flower)
				if steer_and_sync(self, pos, perch, 0.9, dtime) <= 0.30 then
					self.object:set_pos(perch)
					self.object:set_velocity({ x = 0, y = 0, z = 0 })
					sync_wings(self, perch)
					set_pose(self, true, "closed")
				else
					flap_slow(self, dtime, 0.20)
				end
				return
			end
			flap_slow(self, dtime, 0.24)
			self.object:set_velocity({ x = 0, y = 0, z = 0 })
			sync_wings(self, pos)
			return
		end

		if self._perching and self._perching > 0 then
			self._perching = self._perching - dtime
			self.object:set_velocity({ x = 0, y = 0, z = 0 })

			if self._target_flower then
				local perch = B.get_flower_perch_pos(self._target_flower)
				self.object:set_pos(perch)
				sync_wings(self, perch)
			else
				sync_wings(self, pos)
			end

			self._breathe_t = (self._breathe_t or 0) + dtime
			if self._breathe_t >= 0.85 then
				self._breathe_t = 0
				self._perch_open = not self._perch_open
			end
			set_pose(self, true, self._perch_open and "open" or "closed")

			if self._perching <= 0 then
				if self._target_flower then
					if self._has_pollen then
						B.try_pollinate_neighbor(self._target_flower)
						self._has_pollen = false
						self._pollen_timer = nil
					else
						self._has_pollen = true
						self._pollen_timer = 14 + math.random() * 8
					end
					B.remember_flower(self, self._target_flower)
				end
				self._perching = nil
				self._perch_open = false
				self._breathe_t = 0
				self._hops_left = (self._hops_left or 2) - 1

				if self._hops_left <= 0 then
					B.start_high_flight(self, pos)
				else
					local next_f = B.find_next_flower(self, pos, 1.5, 14)
					if next_f then
						self._target_flower = next_f
						self._seek_timeout = 10
					else
						B.start_high_flight(self, pos)
					end
				end
			end
			return
		end

		if self._cruise_target then
			self._cruise_timer = (self._cruise_timer or 5) - dtime
			flap_slow(self, dtime, 0.17)
			local dist = steer_and_sync(self, pos, self._cruise_target, 1.35, dtime)

			if dist <= 1.5 or self._cruise_timer <= 0 then
				self._cruise_target = nil
				local far_flower = B.find_next_flower(self, pos, 6, 26)
				if far_flower then
					self._target_flower = far_flower
					self._seek_timeout = 14
				else
					B.start_high_flight(self, pos)
				end
			end
			return
		end

		if self._target_flower then
			if not B.is_flower_node(self._target_flower) then
				self._target_flower = nil
				return
			end

			self._seek_timeout = (self._seek_timeout or 10) - dtime
			if self._seek_timeout <= 0 then
				B.start_high_flight(self, pos)
				return
			end

			local tip = B.get_flower_perch_pos(self._target_flower)
			flap_slow(self, dtime, 0.16)
			local speed = vector.distance(pos, tip) < 1.4 and 0.65 or 1.2
			if steer_and_sync(self, pos, tip, speed, dtime) <= 0.28 then
				self.object:set_pos(tip)
				self.object:set_velocity({ x = 0, y = 0, z = 0 })
				sync_wings(self, tip)
				self._perching = 2.6 + math.random() * 1.4
				self._perch_open = false
				self._breathe_t = 0
			end
			return
		end

		flap_slow(self, dtime, 0.19)
		self._wander_t = (self._wander_t or 0) - dtime
		if not self._wander_target or self._wander_t <= 0 then
			self._wander_t = 2.6 + math.random() * 2.0
			local yaw = math.random() * math.pi * 2
			self._wander_target = {
				x = pos.x + math.cos(yaw) * 6,
				y = pos.y + 0.4 + math.random() * 1.2,
				z = pos.z + math.sin(yaw) * 6,
			}
		end
		if steer_and_sync(self, pos, self._wander_target, 0.9, dtime) < 1.2 then
			self._wander_target = nil
		end

		self._seek_cooldown = (self._seek_cooldown or 2.5) + dtime
		if self._seek_cooldown >= 3.0 then
			self._seek_cooldown = 0
			local flower = B.find_next_flower(self, pos, 1.5, 16)
			if flower then
				self._target_flower = flower
				self._seek_timeout = 10
			else
				B.start_high_flight(self, pos)
			end
		end
	end,
})