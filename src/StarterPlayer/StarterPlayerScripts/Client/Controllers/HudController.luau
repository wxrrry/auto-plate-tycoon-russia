--!strict
--[[
	HudController: Bridges StateController, ProximityController, LaptopApi, and
	NotificationController into HudView using the ГСК-Тюнинг HudRenderModel.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)
local ProfileConfig = require(ConfigFolder:WaitForChild("ProfileConfig") :: ModuleScript)
local UpgradeConfig = require(ConfigFolder:WaitForChild("UpgradeConfig") :: ModuleScript)

local ClientRoot = script.Parent.Parent
local UIFolder = ClientRoot:WaitForChild("UI")
local ViewsFolder = UIFolder:WaitForChild("Views")
local HudView = require(ViewsFolder:WaitForChild("HudView") :: ModuleScript)

local ControllersFolder = script.Parent
local LaptopApi = require(ControllersFolder:WaitForChild("LaptopApi") :: ModuleScript)
local NotificationController = require(ControllersFolder:WaitForChild("NotificationController") :: ModuleScript)
local ProximityController = require(ControllersFolder:WaitForChild("ProximityController") :: ModuleScript)
local StateController = require(ControllersFolder:WaitForChild("StateController") :: ModuleScript)

type ProfileSnapshot = GameTypes.ProfileSnapshot

local HudController = {}

local initialized = false
local teleportPending = false
local autoRollPending = false
local unsubState: (() -> ())? = nil
local unsubAutoRoll: (() -> ())? = nil
local unsubLastDrop: (() -> ())? = nil
local unsubNear: (() -> ())? = nil

local function computeHasAffordableUpgrade(snapshot: ProfileSnapshot): boolean
	for _, upgradeId in UpgradeConfig.UPGRADE_ORDER do
		local status = UpgradeConfig.getStatusForProfile(snapshot :: any, upgradeId)
		if status and not status.isMaxLevel and status.isUnlocked and status.nextCost ~= nil then
			if snapshot.balance >= status.nextCost then
				return true
			end
		end
	end
	return false
end

local function refreshHud()
	local snapshot: ProfileSnapshot? = StateController.getSnapshot()
	if not snapshot then
		return
	end

	local autoRollActive = StateController.isAutoRollActive()
	local lastDrop = StateController.getLastDrop()
	local isNearComputer = ProximityController.isNearComputer()
	local garageNumber = ProximityController.getGarageNumber()
	local hasOwnedGarage = garageNumber ~= nil and #garageNumber > 0

	local multiLevel = math.clamp(snapshot.upgrades.multiRoll, 1, EconomyConfig.MAX_MULTI_ROLL_LEVEL)
	local selectedCount = math.clamp(snapshot.automation.selectedRollCount, 1, multiLevel)
	local rollCost = EconomyConfig.getRollCost(selectedCount) or (EconomyConfig.ROLL_COST * selectedCount)
	local hasEnoughMoney = snapshot.balance >= rollCost

	local collectionCount = #snapshot.plates
	local maxCollection = ProfileConfig.MAX_COLLECTION_SIZE
	local hasCollectionSpace = collectionCount < maxCollection

	local autoRollUnlocked = snapshot.unlocks.autoRoll and snapshot.upgrades.autoRoll >= 1
	local autoRollSpec = EconomyConfig.AUTO_ROLL_LEVELS[snapshot.upgrades.autoRoll]
	local autoRollIntervalSeconds = if autoRollUnlocked and autoRollSpec
		then autoRollSpec.intervalSeconds
		else nil

	local autoSellUnlocked = snapshot.unlocks.autoSell and snapshot.upgrades.autoSell >= 1
	local autoSellActive = autoSellUnlocked and snapshot.automation.autoSellEnabled

	HudView.render({
		balance = snapshot.balance,
		garageNumber = garageNumber,
		hasOwnedGarage = hasOwnedGarage,
		collectionCount = collectionCount,
		maxCollection = maxCollection,
		autoRollActive = autoRollActive,
		autoRollUnlocked = autoRollUnlocked,
		autoRollIntervalSeconds = autoRollIntervalSeconds,
		autoSellActive = autoSellActive,
		autoSellUnlocked = autoSellUnlocked,
		isNearComputer = isNearComputer,
		hasAffordableUpgrade = computeHasAffordableUpgrade(snapshot),
		lastDrop = lastDrop,
		showLastDropWidget = snapshot.stats.totalRolled > 0,
		totalRolled = snapshot.stats.totalRolled,
		rollCost = rollCost,
		selectedRollCount = selectedCount,
		hasEnoughMoney = hasEnoughMoney,
		hasCollectionSpace = hasCollectionSpace,
		isActionBusy = teleportPending or autoRollPending or LaptopApi.isBusy(),
	})
end

local function handleTeleportClicked()
	if teleportPending then
		return
	end
	teleportPending = true
	refreshHud()

	task.spawn(function()
		local res = LaptopApi.teleportToGarage()
		teleportPending = false
		if res.ok then
			ProximityController.refresh()
			local garageNum = if typeof(res.garageNumber) == "string" and #(res.garageNumber :: string) > 0
				then (res.garageNumber :: string)
				else ProximityController.getGarageNumber()
			NotificationController.notifyTeleported(garageNum)
		else
			NotificationController.notifyErrorCode(tostring(res.error or "OperationFailed"))
		end
		refreshHud()
	end)
end

local function handleToggleAutoRoll()
	if autoRollPending then
		return
	end
	local snapshot = StateController.getSnapshot()
	if not snapshot then
		return
	end
	if not snapshot.unlocks.autoRoll or snapshot.upgrades.autoRoll < 1 then
		NotificationController.notifyErrorCode("AutoRollLocked")
		return
	end

	autoRollPending = true
	refreshHud()

	task.spawn(function()
		local nextEnabled = not StateController.isAutoRollActive()
		local res = LaptopApi.setAutoRollEnabled(nextEnabled)
		autoRollPending = false
		if not res.ok then
			NotificationController.notifyErrorCode(tostring(res.error or "OperationFailed"))
		end
		refreshHud()
	end)
end

--- Mounts HudView and subscribes to StateController and ProximityController updates.
function HudController.init()
	if initialized then
		return
	end
	initialized = true

	HudView.mount()
	HudView.setCallbacks({
		onTeleportClicked = handleTeleportClicked,
		onToggleAutoRoll = handleToggleAutoRoll,
	})

	unsubState = StateController.onStateChanged(function()
		refreshHud()
	end)
	unsubAutoRoll = StateController.onAutoRollStateChanged(function()
		refreshHud()
	end)
	unsubLastDrop = StateController.onLastDropChanged(function()
		refreshHud()
	end)
	unsubNear = ProximityController.onNearChanged(function()
		refreshHud()
	end)
end

return HudController
