--!strict
--[[
	Shared: Root module exposing shared types, configurations, plate helpers,
	and network schemas for both server and client.
]]

local Shared = {
	Types = script:WaitForChild("Types"),
	Config = script:WaitForChild("Config"),
	Plates = script:WaitForChild("Plates"),
	Net = script:WaitForChild("Net"),
}

return table.freeze(Shared)
