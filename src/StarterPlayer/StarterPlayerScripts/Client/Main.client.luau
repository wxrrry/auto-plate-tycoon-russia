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
local BasementController = require(ControllersFolder:WaitForChild("BasementController") :: ModuleScript)
local ShopController = require(ControllersFolder:WaitForChild("ShopController") :: ModuleScript)
local ProfileController = require(ControllersFolder:WaitForChild("ProfileController") :: ModuleScript)
local StateController = require(ControllersFolder:WaitForChild("StateController") :: ModuleScript)
local MainMenuController = require(ControllersFolder:WaitForChild("MainMenuController") :: ModuleScript)
local AudioController = require(ControllersFolder:WaitForChild("AudioController") :: ModuleScript)

local function safeInit(name: string, fn: () -> ())
	local ok, err = xpcall(fn, debug.traceback)
	if not ok then
		warn(`[Main.client] {name}.init() failed:\n{err}`)
	end
end

safeInit("NotificationController", NotificationController.init)
safeInit("ProximityController", ProximityController.init)
safeInit("DriveController",function() require(ControllersFolder:WaitForChild("DriveController") :: ModuleScript).init() end)
safeInit("HudController", HudController.init)
safeInit("LaptopController", LaptopController.init)
safeInit("BasementController", BasementController.init)
safeInit("ShopController", ShopController.init)
safeInit("ProfileController", ProfileController.init)
safeInit("StateController", StateController.init)
safeInit("AudioController", AudioController.init)
safeInit("MainMenuController", MainMenuController.init)
