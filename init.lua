-- Standalone Butterflies 3D mod (zero external mod dependencies, zero external PNGs)
-- All textures are generated pixel-by-pixel via core.encode_png + core.encode_base64.

butterflies3d = {
	MOD = "butterflies3d",
}

local modpath = core.get_modpath(butterflies3d.MOD)

dofile(modpath .. "/procedural.lua")
dofile(modpath .. "/navigation.lua")
dofile(modpath .. "/entity.lua")
dofile(modpath .. "/items.lua")
dofile(modpath .. "/spawning.lua")
