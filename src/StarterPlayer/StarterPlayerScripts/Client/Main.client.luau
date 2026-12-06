--!strict
--[[
	Main client entry point: Initializes the unified notification bus, HUD,
	and authoritative state synchronization controller.
]]

local Players = game:GetService("Players")
local localPlayer = Players.LocalPlayer
localPlayer.CameraMinZoomDistance = 0.5
localPlayer.CameraMaxZoomDistance = 32
localPlayer:GetPropertyChangedSignal("CameraMaxZoomDistance"):Connect(function()
	if localPlayer.CameraMaxZoomDistance > 32 then
		localPlayer.CameraMaxZoomDistance = 32
	end
end)

local ControllersFolder = script.Parent:WaitForChild("Controllers")

local NotificationController = require(ControllersFolder:WaitForChild("NotificationController") :: ModuleScript)
local ProximityController = require(ControllersFolder:WaitForChild("ProximityController") :: ModuleScript)
local HudController = require(ControllersFolder:WaitForChild("HudController") :: ModuleScript)
local LaptopController = require(ControllersFolder:WaitForChild("LaptopController") :: ModuleScript)
local StateController = require(ControllersFolder:WaitForChild("StateController") :: ModuleScript)

NotificationController.init()
ProximityController.init()
HudController.init()
LaptopController.init()
StateController.init()
