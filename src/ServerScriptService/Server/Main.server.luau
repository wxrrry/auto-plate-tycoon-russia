--!strict
--[[
	Main server entry point: Initializes Remotes, sky/lighting, plateau,
	8-garage Russian cooperative (ГСК), player data persistence, garage ownership,
	and plate rolling.
]]

local RemoteRegistry = require(script.Parent.Net.RemoteRegistry)
local EnvironmentSetup = require(script.Parent.World.EnvironmentSetup)
local PlateauBuilder = require(script.Parent.World.PlateauBuilder)
local CooperativeBuilder = require(script.Parent.World.CooperativeBuilder)
local PlayerDataService = require(script.Parent.Services.PlayerDataService)
local GarageOwnershipService = require(script.Parent.Services.GarageOwnershipService)
local PlateRollService = require(script.Parent.Services.PlateRollService)
local PlateInventoryService = require(script.Parent.Services.PlateInventoryService)
local GaragePlateService = require(script.Parent.Services.GaragePlateService)
local UpgradeService = require(script.Parent.Services.UpgradeService)
local AutoRollService = require(script.Parent.Services.AutoRollService)

RemoteRegistry.init()
EnvironmentSetup.apply()
PlateauBuilder.build()

local garages = CooperativeBuilder.build()
for _, garage in garages do
	GarageOwnershipService.registerGarage(garage)
end

PlayerDataService.start()
GarageOwnershipService.start()
PlateRollService.start()
PlateInventoryService.start()
GaragePlateService.start()
UpgradeService.start()
AutoRollService.start()
