--!strict
--[[
	ProfileController: Connects the left-side HUD "Профиль" button to the
	Russian Passport Profile modal (`PassportWindow`), keeping identity, level,
	balance, and account statistics synchronized live with StateController.
]]

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local UserInputService = game:GetService("UserInputService")

local ControllersFolder = script.Parent
local NotificationController = require(ControllersFolder:WaitForChild("NotificationController") :: ModuleScript)
local ProximityController = require(ControllersFolder:WaitForChild("ProximityController") :: ModuleScript)
local StateController = require(ControllersFolder:WaitForChild("StateController") :: ModuleScript)

local UIRoot = ControllersFolder.Parent:WaitForChild("UI")
local BasementWindow = require(UIRoot:WaitForChild("Basement"):WaitForChild("BasementWindow") :: ModuleScript)
local LaptopWindow = require(UIRoot:WaitForChild("Laptop"):WaitForChild("LaptopWindow") :: ModuleScript)
local PassportWindow = require(UIRoot:WaitForChild("Profile"):WaitForChild("PassportWindow") :: ModuleScript)
local ShopWindow = require(UIRoot:WaitForChild("Shop"):WaitForChild("ShopWindow") :: ModuleScript)
local HudView = require(UIRoot:WaitForChild("Views"):WaitForChild("HudView") :: ModuleScript)

local ProfileController = {}

local localPlayer = Players.LocalPlayer
local initialized = false
local connections: { RBXScriptConnection } = {}

local function renderFromState()
	local snapshot = StateController.getSnapshot()
	if not snapshot then
		return
	end
	PassportWindow.render(snapshot, ProximityController.getGarageNumber())
end

--- Opens the player's Russian Passport profile modal if no other blocking modal is open.
function ProfileController.open()
	if PassportWindow.isOpen() then
		return
	end
	if LaptopWindow.isOpen() or ShopWindow.isOpen() or BasementWindow.isOpen() then
		return
	end
	if not StateController.getSnapshot() then
		NotificationController.push("OperationError", "Загрузка профиля", "Подождите пару секунд, данные профиля ещё загружаются.")
		return
	end
	renderFromState()
	PassportWindow.open()
end

--- Closes the passport profile modal if currently open.
function ProfileController.close()
	if PassportWindow.isOpen() then
		PassportWindow.close()
	end
end

--- Toggles the passport profile modal open/closed.
function ProfileController.toggle()
	if PassportWindow.isOpen() then
		ProfileController.close()
	else
		ProfileController.open()
	end
end

--- Initializes PassportWindow, HUD quick tile hook, and live state listeners.
function ProfileController.init()
	if initialized then
		return
	end
	initialized = true

	PassportWindow.mount({
		onCloseRequested = function()
			ProfileController.close()
		end,
	})

	HudView.setCallbacks({
		onProfileClicked = function()
			ProfileController.toggle()
		end,
	})

	StateController.onStateChanged(function()
		if PassportWindow.isOpen() then
			renderFromState()
		end
	end)

	ProximityController.onNearChanged(function()
		if PassportWindow.isOpen() then
			renderFromState()
		end
	end)

	table.insert(
		connections,
		ProximityPromptService.PromptTriggered:Connect(function(_prompt: ProximityPrompt, triggerPlayer: Player)
			if triggerPlayer == localPlayer and PassportWindow.isOpen() then
				ProfileController.close()
			end
		end)
	)

	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
			if gameProcessed then
				return
			end
			if
				PassportWindow.isOpen()
				and (
					input.KeyCode == Enum.KeyCode.Escape
					or input.KeyCode == Enum.KeyCode.Backspace
					or input.KeyCode == Enum.KeyCode.Tab
				)
			then
				ProfileController.close()
			end
		end)
	)

	table.insert(
		connections,
		localPlayer.CharacterAdded:Connect(function()
			ProfileController.close()
		end)
	)
end

return ProfileController
