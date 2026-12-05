--!strict
--[[
	Main client entry point: Initializes the unified notification bus, HUD,
	and authoritative state synchronization controller.
]]

local ControllersFolder = script.Parent:WaitForChild("Controllers")

local NotificationController = require(ControllersFolder:WaitForChild("NotificationController") :: ModuleScript)
local HudController = require(ControllersFolder:WaitForChild("HudController") :: ModuleScript)
local LaptopController = require(ControllersFolder:WaitForChild("LaptopController") :: ModuleScript)
local StateController = require(ControllersFolder:WaitForChild("StateController") :: ModuleScript)

NotificationController.init()
HudController.init()
LaptopController.init()
StateController.init()
