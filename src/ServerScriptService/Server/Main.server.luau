--!strict
--[[
	Main server entry point: Initializes Remotes, sky/lighting, plateau,
	8-garage Russian cooperative (ГСК), player data persistence, garage ownership,
	and plate rolling.
]]

local Players = game:GetService("Players")
local StarterPlayer = game:GetService("StarterPlayer")

StarterPlayer.CameraMinZoomDistance = 0.5
StarterPlayer.CameraMaxZoomDistance = 32

local function applyCameraZoomLimits(player: Player)
	player.CameraMinZoomDistance = 0.5
	player.CameraMaxZoomDistance = 32
end

Players.PlayerAdded:Connect(applyCameraZoomLimits)
for _, player in Players:GetPlayers() do
	applyCameraZoomLimits(player)
end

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
local BasementService = require(script.Parent.Services.BasementService)
local ShopService = require(script.Parent.Services.ShopService)
local LeaderboardService = require(script.Parent.Services.LeaderboardService)
local LivingWorldService = require(script.Parent.World.LivingWorldService)

RemoteRegistry.init()
EnvironmentSetup.apply()
PlateauBuilder.build()

local garages = CooperativeBuilder.build()
for _, garage in garages do
	GarageOwnershipService.registerGarage(garage)
end

require(script.Parent.Services.LuckService).start(PlayerDataService,PlateInventoryService,RemoteRegistry.getEvent("LuckChanged"))
require(script.Parent.Services.VehicleService).start()
require(script.Parent.Services.MonetizationService).start()
PlayerDataService.start()
GarageOwnershipService.start()
PlateRollService.start()
PlateInventoryService.start()
GaragePlateService.start()
UpgradeService.start()
AutoRollService.start()
BasementService.start()
ShopService.start()
LeaderboardService.start()
LivingWorldService.start()
