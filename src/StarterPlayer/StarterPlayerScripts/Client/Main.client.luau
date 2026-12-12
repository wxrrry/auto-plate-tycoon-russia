--!strict
--[[
	Main client entry point: Configures camera zoom limits and initializes client systems.
]]

local Players = game:GetService("Players")

local localPlayer = Players.LocalPlayer
localPlayer.CameraMaxZoomDistance = 22
localPlayer.CameraMinZoomDistance = 0.5
