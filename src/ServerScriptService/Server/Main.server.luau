--!strict
--[[
	Main server entry point: Initializes the sky/lighting, builds the plateau,
	builds the 8-garage Russian cooperative (ГСК), and starts garage ownership.
]]

local EnvironmentSetup = require(script.Parent.World.EnvironmentSetup)
local PlateauBuilder = require(script.Parent.World.PlateauBuilder)
local CooperativeBuilder = require(script.Parent.World.CooperativeBuilder)
local GarageOwnershipService = require(script.Parent.Services.GarageOwnershipService)

EnvironmentSetup.apply()
PlateauBuilder.build()

local garages = CooperativeBuilder.build()
for _, garage in garages do
	GarageOwnershipService.registerGarage(garage)
end

GarageOwnershipService.start()
