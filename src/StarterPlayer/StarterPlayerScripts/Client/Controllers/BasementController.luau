--!strict
--[[
	BasementController: Discovers the player's owned garage basement prompts
	(CellarPreservesPrompt & CollectionCrate_1..4 CratePrompts), opens BasementWindow
	safely, dispatches preserve & crate RPCs via LaptopApi, and updates HUD/toasts.
]]

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local PlatesFolder = Shared:WaitForChild("Plates")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local PlateFormatter = require(PlatesFolder:WaitForChild("PlateFormatter") :: ModuleScript)

local ControllersFolder = script.Parent
local StateController = require(ControllersFolder:WaitForChild("StateController") :: ModuleScript)
local NotificationController = require(ControllersFolder:WaitForChild("NotificationController") :: ModuleScript)
local LaptopApi = require(ControllersFolder:WaitForChild("LaptopApi") :: ModuleScript)

local UIRoot = ControllersFolder.Parent:WaitForChild("UI")
local LaptopFolder = UIRoot:WaitForChild("Laptop")
local LaptopWindow = require(LaptopFolder:WaitForChild("LaptopWindow") :: ModuleScript)
local BasementFolder = UIRoot:WaitForChild("Basement")
local BasementWindow = require(BasementFolder:WaitForChild("BasementWindow") :: ModuleScript)

type CrateRuleKind = GameTypes.CrateRuleKind
type BasementTab = BasementWindow.BasementTab

local BasementController = {}

local localPlayer = Players.LocalPlayer
local initialized = false
local ownedGarageNumber: string? = nil
local actionLock = false
local controlsDisabled = false
local trackedGarages: { [Model]: boolean } = {}
local boundPrompts: { [ProximityPrompt]: boolean } = {}
local connections: { RBXScriptConnection } = {}

local function getControlsObject(): any?
	local playerScripts = localPlayer:FindFirstChild("PlayerScripts")
	if not playerScripts then
		return nil
	end
	local playerModule = playerScripts:FindFirstChild("PlayerModule")
	if not playerModule or not playerModule:IsA("ModuleScript") then
		return nil
	end
	local ok, mod = pcall(require, playerModule)
	if not ok or typeof(mod) ~= "table" then
		return nil
	end
	local getControls = (mod :: any).GetControls
	if typeof(getControls) ~= "function" then
		return nil
	end
	local okCtrl, controls = pcall(getControls, mod)
	return if okCtrl then controls else nil
end

local function setCharacterControlsEnabled(enabled: boolean)
	local controls = getControlsObject()
	if controls then
		if enabled and controlsDisabled then
			pcall(function()
				controls:Enable()
			end)
			controlsDisabled = false
		elseif not enabled and not controlsDisabled then
			pcall(function()
				controls:Disable()
			end)
			controlsDisabled = true
		end
	end
	ProximityPromptService.Enabled = enabled
end

local function extractGarageNumber(garage: Model): string
	local num = string.match(garage.Name, "Garage_(%d+)")
	return num or garage.Name
end

local function isOwnedByLocalPlayer(garage: Model): boolean
	return garage:GetAttribute("OwnerUserId") == localPlayer.UserId
end

local function renderFromState()
	local snapshot = StateController.getSnapshot()
	if snapshot then
		BasementWindow.render(snapshot, actionLock or LaptopApi.isBusy())
	end
end

local function reportApiError(errorCode: string?)
	local code = errorCode or "OperationFailed"
	NotificationController.notifyErrorCode(code)
	if code == "NotInOwnBasement" then
		BasementWindow.showStatusMessage("Вы вышли из подвала своего гаража.", true)
	elseif code == "InsufficientFunds" then
		BasementWindow.showStatusMessage("Недостаточно рублей для активации закатки.", true)
	elseif code == "PreserveOnCooldown" then
		BasementWindow.showStatusMessage("Эта закатка ещё настаивается — выберите другую или подождите.", true)
	elseif code == "CrateFull" then
		BasementWindow.showStatusMessage("В ящике уже максимум 100 номеров.", true)
	elseif code == "CrateRuleMismatch" then
		BasementWindow.showStatusMessage("Этот номер не подходит под серию ящика.", true)
	elseif code == "CollectionFull" then
		BasementWindow.showStatusMessage("Верхняя коллекция (200) переполнена — освободите место.", true)
	else
		BasementWindow.showStatusMessage(`Ошибка: {code}`, true)
	end
end

local function runExclusiveAction(worker: () -> ())
	if actionLock or LaptopApi.isBusy() then
		return
	end
	actionLock = true
	renderFromState()
	task.spawn(function()
		local ok, err = pcall(worker)
		if not ok then
			warn(`[BasementController] Action error: {err}`)
		end
		actionLock = false
		renderFromState()
	end)
end

--- Opens the Basement UI window for `garage` on either Preserves or a specific Crate.
function BasementController.openForGarage(garage: Model, tab: BasementTab, crateIndex: number?)
	if BasementWindow.isOpen() or LaptopWindow.isOpen() then
		return
	end
	if not isOwnedByLocalPlayer(garage) then
		NotificationController.notifyErrorCode("NotInOwnBasement", "Доступ разрешён только в подвале своего гаража.")
		return
	end
	if not StateController.getSnapshot() then
		NotificationController.push("OperationError", "Загрузка профиля", "Подождите пару секунд, профиль ещё загружается.")
		return
	end

	ownedGarageNumber = extractGarageNumber(garage)
	setCharacterControlsEnabled(false)
	BasementWindow.open(tab, crateIndex, ownedGarageNumber)
	renderFromState()
end

function BasementController.close()
	if BasementWindow.isOpen() then
		BasementWindow.close()
	end
	setCharacterControlsEnabled(true)
end

local function findGarageAncestor(inst: Instance): Model?
	local curr: Instance? = inst.Parent
	while curr do
		if curr:IsA("Model") and string.match(curr.Name, "^Garage_%d+$") then
			return curr
		end
		curr = curr.Parent
	end
	return nil
end

local function handlePromptTriggered(prompt: ProximityPrompt, triggerPlayer: Player)
	if triggerPlayer ~= localPlayer then
		return
	end
	if prompt.Name ~= "CellarPreservesPrompt" and prompt.Name ~= "CratePrompt" then
		return
	end
	local garage = findGarageAncestor(prompt)
	if not garage then
		return
	end
	if prompt.Name == "CellarPreservesPrompt" then
		BasementController.openForGarage(garage, "Preserves", nil)
	elseif prompt.Name == "CratePrompt" then
		local crateIdxAttr = prompt:GetAttribute("CrateIndex")
		local crateIdx = if typeof(crateIdxAttr) == "number" then crateIdxAttr else 1
		BasementController.openForGarage(garage, "Crates", crateIdx)
	end
end

local function bindBasementPrompt(garage: Model, prompt: ProximityPrompt)
	if boundPrompts[prompt] then
		prompt.Enabled = isOwnedByLocalPlayer(garage)
		return
	end
	boundPrompts[prompt] = true

	local function syncOwnerFlag()
		prompt.Enabled = isOwnedByLocalPlayer(garage)
	end
	syncOwnerFlag()

	table.insert(
		connections,
		garage:GetAttributeChangedSignal("OwnerUserId"):Connect(syncOwnerFlag)
	)
end

local function scanGarageForBasementPrompts(garage: Model)
	for _, desc in garage:GetDescendants() do
		if desc:IsA("ProximityPrompt") and (desc.Name == "CellarPreservesPrompt" or desc.Name == "CratePrompt") then
			bindBasementPrompt(garage, desc)
		end
	end
end

local function trackGarageModel(garage: Model)
	if trackedGarages[garage] or not string.match(garage.Name, "^Garage_%d+$") then
		return
	end
	trackedGarages[garage] = true
	scanGarageForBasementPrompts(garage)
	table.insert(
		connections,
		garage.DescendantAdded:Connect(function(desc: Instance)
			if desc:IsA("ProximityPrompt") and (desc.Name == "CellarPreservesPrompt" or desc.Name == "CratePrompt") then
				bindBasementPrompt(garage, desc)
			end
		end)
	)
end

--- Mounts BasementWindow, binds state & prompt discovery in GarageCooperative.
function BasementController.init()
	if initialized then
		return
	end
	initialized = true

	BasementWindow.mount({
		onCloseRequested = function()
			BasementController.close()
		end,
		onActivatePreserve = function(preserveId: string)
			runExclusiveAction(function()
				local res = LaptopApi.activatePreserve(preserveId)
				if res.ok then
					NotificationController.notifyPreserveActivated(preserveId)
					BasementWindow.showStatusMessage("Закатка активирована! Таймер отображается на панели снизу.", false)
				else
					reportApiError(res.error)
				end
			end)
		end,
		onStorePlate = function(crateIndex: number, plateId: string, ruleKind: CrateRuleKind?)
			runExclusiveAction(function()
				local res = LaptopApi.storePlateInCrate(crateIndex, plateId, ruleKind)
				if res.ok then
					local moved = (res.movedCount or 1) :: number
					local count = (res.crateCount or 1) :: number
					NotificationController.notifyCrateStored(crateIndex, moved, count)
					BasementWindow.showStatusMessage(`Номер убран в ящик №{crateIndex} ({count}/100).`, false)
				else
					reportApiError(res.error)
				end
			end)
		end,
		onStoreMatching = function(crateIndex: number)
			runExclusiveAction(function()
				local res = LaptopApi.storeMatchingInCrate(crateIndex)
				if res.ok then
					local moved = (res.movedCount or 0) :: number
					local count = (res.crateCount or 0) :: number
					NotificationController.notifyCrateStored(crateIndex, moved, count)
					BasementWindow.showStatusMessage(`Убрано подходящих номеров: {moved} (в ящике {count}/100).`, false)
				else
					reportApiError(res.error)
				end
			end)
		end,
		onWithdrawPlate = function(crateIndex: number, plateId: string)
			runExclusiveAction(function()
				local res = LaptopApi.withdrawPlateFromCrate(crateIndex, plateId)
				if res.ok then
					local p = res.plate :: GameTypes.PlateRecord?
					local pText = if p then PlateFormatter.formatFull(p.letters, p.digits, p.region) else "Номер"
					NotificationController.notifyCrateWithdrawn(crateIndex, pText)
					BasementWindow.showStatusMessage(`{pText} возвращён на склад.`, false)
				else
					reportApiError(res.error)
				end
			end)
		end,
	})

	StateController.onStateChanged(function()
		renderFromState()
	end)

	table.insert(
		connections,
		ProximityPromptService.PromptTriggered:Connect(handlePromptTriggered)
	)

	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
			if gameProcessed then
				return
			end
			if BasementWindow.isOpen() and (input.KeyCode == Enum.KeyCode.Tab or input.KeyCode == Enum.KeyCode.Backspace) then
				BasementController.close()
			end
		end)
	)

	table.insert(
		connections,
		localPlayer.CharacterRemoving:Connect(function()
			if BasementWindow.isOpen() or controlsDisabled then
				BasementController.close()
			end
		end)
	)

	-- Live 1s timer loop for open Preserve cards
	task.spawn(function()
		while initialized do
			task.wait(1)
			BasementWindow.tickTimers()
		end
	end)

	task.spawn(function()
		local coopFolder = Workspace:WaitForChild("GarageCooperative", 30)
		if not coopFolder then
			return
		end
		for _, child in coopFolder:GetChildren() do
			if child:IsA("Model") then
				trackGarageModel(child)
			end
		end
		table.insert(
			connections,
			coopFolder.ChildAdded:Connect(function(child: Instance)
				if child:IsA("Model") then
					trackGarageModel(child)
				end
			end)
		)
	end)
end

return BasementController
