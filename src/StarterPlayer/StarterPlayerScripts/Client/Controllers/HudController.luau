--!strict
--[[
	HudController: Bridges StateController, ProximityController, LaptopApi, and
	NotificationController into HudView using the ГСК-Тюнинг HudRenderModel.
]]

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local BasementConfig = require(ConfigFolder:WaitForChild("BasementConfig") :: ModuleScript)
local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)
local LevelConfig = require(ConfigFolder:WaitForChild("LevelConfig") :: ModuleScript)
local ProfileConfig = require(ConfigFolder:WaitForChild("ProfileConfig") :: ModuleScript)
local ShopConfig = require(ConfigFolder:WaitForChild("ShopConfig") :: ModuleScript)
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
	local now = os.time()
	local level = snapshot.level or 1
	local xp = snapshot.xp or 0
	local xpReq = LevelConfig.getXpForNextLevel(level)
	local levelBonuses = LevelConfig.getBonusesForLevel(level)

	local activeBuff = snapshot.cellarBuffs
	local preserveSpec = if activeBuff and activeBuff.activeId and (activeBuff.expiresAt or 0) > now
		then BasementConfig.getPreserve(activeBuff.activeId)
		else nil

	local shopLuck = 0
	local shopDiscount = 0
	local shopSpeed = 0
	local shopParts: { string } = {}
	if snapshot.activeShopBuffs then
		for _, buff in snapshot.activeShopBuffs do
			local rem = math.max(0, (buff.expiresAt or 0) - now)
			if rem > 0 then
				if buff.effectKind=="luck" then
					shopLuck=math.max(shopLuck,buff.value)
				elseif buff.effectKind == "rollDiscount" then
					shopDiscount = math.max(shopDiscount, buff.value or 0)
				elseif buff.effectKind == "autoRollSpeed" then
					shopSpeed = math.max(shopSpeed, buff.value or 0)
				end
				table.insert(shopParts, string.format("%s (%02d:%02d)", ShopConfig.describeEffect(buff.effectKind, buff.value), math.floor(rem / 60), rem % 60))
			end
		end
	end

	local preserveCostMult = if preserveSpec then preserveSpec.rollCostMultiplier else 1.0
	local costMult = math.max(0.35, (1 - levelBonuses.rollDiscount - shopDiscount) * preserveCostMult)
	local rollCost = EconomyConfig.getRollCost(selectedCount, costMult) or (EconomyConfig.ROLL_COST * selectedCount)
	local hasEnoughMoney = snapshot.balance >= rollCost

	local isNight = BasementConfig.isNightHour(Lighting.ClockTime)
	local bannerParts: { string } = {}
	local preserveBuffColor: Color3? = nil
	if isNight then
		table.insert(bannerParts, "НОЧЬ +35% УДАЧА")
		preserveBuffColor = Color3.fromRGB(132, 188, 255)
	end
	if preserveSpec and activeBuff then
		local remaining = math.max(0, activeBuff.expiresAt - now)
		table.insert(bannerParts, string.format("ЗАКАТКА: %s (%02d:%02d)", preserveSpec.shortHudLabel, math.floor(remaining / 60), remaining % 60))
		preserveBuffColor = preserveSpec.jarColor
	end
	if #shopParts > 0 then
		table.insert(bannerParts, "ЧАЙ: " .. table.concat(shopParts, ", "))
		if not preserveBuffColor then
			preserveBuffColor = Theme.Colors.Success
		end
	end
	local preserveBuffVisible = #bannerParts > 0
	local preserveBuffText = table.concat(bannerParts, "  ·  ")

	local collectionCount = #snapshot.plates
	local maxCollection = ProfileConfig.MAX_COLLECTION_SIZE
	local hasCollectionSpace = collectionCount < maxCollection

	local autoRollUnlocked = snapshot.unlocks.autoRoll and snapshot.upgrades.autoRoll >= 1
	local autoRollSpec = EconomyConfig.AUTO_ROLL_LEVELS[snapshot.upgrades.autoRoll]
	local baseInterval = if autoRollUnlocked and autoRollSpec then autoRollSpec.intervalSeconds else nil
	local preserveSpeedMult = if preserveSpec then preserveSpec.autoRollSpeedMultiplier else 1.0
	local speedMult = math.max(0.30, (1 - shopSpeed) * preserveSpeedMult)
	local autoRollIntervalSeconds = if baseInterval then math.max(0.35, baseInterval * speedMult) else nil

	local autoSellUnlocked = snapshot.unlocks.autoSell and snapshot.upgrades.autoSell >= 1
	local autoSellActive = autoSellUnlocked and snapshot.automation.autoSellEnabled

	HudView.render({
		plates = snapshot.plates,
		luck=(1+levelBonuses.luckBonus+shopLuck+(if preserveSpec then math.max(0,preserveSpec.rareWeightMultiplier-1) else 0)) * (if BasementConfig.isNightHour(BasementConfig.getMoscowClockTime()) then BasementConfig.NIGHT_LUCK_MULTIPLIER else 1),
		carPlateId=snapshot.carPlateId,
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
		preserveBuffVisible = preserveBuffVisible,
		preserveBuffText = preserveBuffText,
		preserveBuffColor = preserveBuffColor,
		level = level,
		xp = xp,
		xpForNextLevel = xpReq,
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

	-- Live 1s countdown ticker for active preserve buffs & night transition
	local lastNightState = BasementConfig.isNightHour(Lighting.ClockTime)
	task.spawn(function()
		while initialized do
			task.wait(1)
			local snap = StateController.getSnapshot()
			local currentNight = BasementConfig.isNightHour(Lighting.ClockTime)
			local nowSec = os.time()
			local hasActivePreserve = snap
				and snap.cellarBuffs
				and snap.cellarBuffs.activeId
				and (snap.cellarBuffs.expiresAt or 0) >= nowSec - 1
			local hasActiveShop = false
			if snap and snap.activeShopBuffs then
				for _, b in snap.activeShopBuffs do
					if (b.expiresAt or 0) >= nowSec - 1 then
						hasActiveShop = true
						break
					end
				end
			end
			if hasActivePreserve or hasActiveShop or currentNight ~= lastNightState then
				lastNightState = currentNight
				refreshHud()
			end
		end
	end)
end

return HudController
