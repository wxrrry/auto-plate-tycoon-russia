--!strict
--[[
	HudController: Bridges StateController's authoritative server state into
	HudView, deriving all human-readable labels and status indicator states.
]]

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local BasementConfig = require(ConfigFolder:WaitForChild("BasementConfig") :: ModuleScript)
local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)
local ProfileConfig = require(ConfigFolder:WaitForChild("ProfileConfig") :: ModuleScript)

local ClientRoot = script.Parent.Parent
local UIFolder = ClientRoot:WaitForChild("UI")
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)
local ViewsFolder = UIFolder:WaitForChild("Views")
local HudView = require(ViewsFolder:WaitForChild("HudView") :: ModuleScript)
local StateController = require(script.Parent:WaitForChild("StateController") :: ModuleScript)

type ProfileSnapshot = GameTypes.ProfileSnapshot

local HudController = {}

local initialized = false
local unsubState: (() -> ())? = nil
local unsubAutoRoll: (() -> ())? = nil

local function countMapEntries(tbl: { [string]: string }): number
	local n = 0
	for _ in tbl do
		n += 1
	end
	return n
end

local function buildAutoSellFilterSummary(rarities: { [string]: boolean }): string
	local names: { string } = {}
	for _, rarityId in EconomyConfig.RARITY_ORDER do
		if rarities[rarityId] == true then
			local spec = EconomyConfig.RARITIES[rarityId]
			table.insert(names, if spec then spec.displayName else rarityId)
		end
	end
	if #names == 0 then
		return "фильтр пуст"
	end
	return table.concat(names, ", ")
end

local function refreshHud()
	local snapshot: ProfileSnapshot? = StateController.getSnapshot()
	if not snapshot then
		return
	end

	local autoRollActive = StateController.isAutoRollActive()

	local multiLevel = math.clamp(snapshot.upgrades.multiRoll, 1, EconomyConfig.MAX_MULTI_ROLL_LEVEL)
	local selectedCount = math.clamp(snapshot.automation.selectedRollCount, 1, multiLevel)
	local now = os.time()
	local activeBuff = snapshot.cellarBuffs
	local preserveSpec = if activeBuff and activeBuff.activeId and (activeBuff.expiresAt or 0) > now
		then BasementConfig.getPreserve(activeBuff.activeId)
		else nil

	local costMult = if preserveSpec then preserveSpec.rollCostMultiplier else 1.0
	local rollCost = EconomyConfig.getRollCost(selectedCount, costMult) or (EconomyConfig.ROLL_COST * selectedCount)
	local hasEnoughMoney = snapshot.balance >= rollCost

	local placedCount = countMapEntries(snapshot.garageRackPlacements) + countMapEntries(snapshot.wallPlacements)
	local crateStoredCount = 0
	if snapshot.basementCrates then
		for _, crate in snapshot.basementCrates do
			crateStoredCount += #crate.plates
		end
	end

	local isNight = BasementConfig.isNightHour(Lighting.ClockTime)
	local preserveBuffVisible = false
	local preserveBuffText = ""
	local preserveBuffColor: Color3? = nil
	if preserveSpec and activeBuff then
		local remaining = math.max(0, activeBuff.expiresAt - now)
		local mins = math.floor(remaining / 60)
		local secs = remaining % 60
		preserveBuffVisible = true
		local nightTag = if isNight then "НОЧНАЯ УДАЧА +35%  ·  " else ""
		preserveBuffText = string.format("%sЗАКАТКА: %s (%02d:%02d)", nightTag, preserveSpec.shortHudLabel, mins, secs)
		preserveBuffColor = preserveSpec.jarColor
	elseif isNight then
		preserveBuffVisible = true
		preserveBuffText = "НОЧНАЯ УДАЧА: +35% к шансу редких, эпических и легендарных номеров (21:00–06:00)"
		preserveBuffColor = Color3.fromRGB(132, 188, 255)
	end

	-- Auto-roll status indicator
	local autoRollStatusText: string
	local autoRollStatusTone: "Active" | "Stopped" | "Warning" | "Locked"
	if not snapshot.unlocks.autoRoll or snapshot.upgrades.autoRoll < 1 then
		autoRollStatusText = "АВТО: ЗАКРЫТО"
		autoRollStatusTone = "Locked"
	elseif autoRollActive then
		local spec = EconomyConfig.AUTO_ROLL_LEVELS[snapshot.upgrades.autoRoll]
		local baseInterval = if spec and spec.intervalSeconds then spec.intervalSeconds else 4.0
		local speedMult = if preserveSpec then preserveSpec.autoRollSpeedMultiplier else 1.0
		local interval = math.max(0.45, baseInterval * speedMult)
		autoRollStatusText = string.format("АВТО: ×%d · %.1fс", selectedCount, interval)
		autoRollStatusTone = "Active"
	elseif not hasEnoughMoney then
		autoRollStatusText = "АВТО: НЕТ ДЕНЕГ"
		autoRollStatusTone = "Warning"
	else
		autoRollStatusText = "АВТО: СТОП"
		autoRollStatusTone = "Stopped"
	end

	-- Auto-sell status indicator
	local autoSellStatusText: string
	local autoSellStatusTone: "Active" | "Stopped" | "Locked"
	if not snapshot.unlocks.autoSell or snapshot.upgrades.autoSell < 1 then
		autoSellStatusText = "ПРОДАЖА: ЗАКР."
		autoSellStatusTone = "Locked"
	elseif snapshot.automation.autoSellEnabled then
		local filterText = buildAutoSellFilterSummary(snapshot.automation.autoSellRarities)
		autoSellStatusText = `ПРОДАЖА: {filterText}`
		autoSellStatusTone = "Active"
	else
		autoSellStatusText = "ПРОДАЖА: ВЫКЛ"
		autoSellStatusTone = "Stopped"
	end

	local autoRollLevelStr = if snapshot.upgrades.autoRoll >= 1
		then `Ур. {snapshot.upgrades.autoRoll}/{EconomyConfig.MAX_AUTO_ROLL_LEVEL}`
		else "Закрыто"
	local autoSellLevelStr = if snapshot.upgrades.autoSell >= 1
		then `Ур. {snapshot.upgrades.autoSell}/{EconomyConfig.MAX_AUTO_SELL_LEVEL}`
		else "Закрыто"

	HudView.render({
		balanceText = Theme.formatCurrency(snapshot.balance),
		collectionText = `{#snapshot.plates} / {ProfileConfig.MAX_COLLECTION_SIZE}`,
		placedHintText = if crateStoredCount > 0
			then `В гараже: {placedCount} · Ящики: {crateStoredCount}`
			else `В гараже: {placedCount}`,
		rollPowerText = `×{selectedCount} (макс. ×{multiLevel})`,
		rollCostText = `{Theme.formatCurrency(rollCost)} / крутка`,
		multiRollLevelText = `Ур. {multiLevel}/{EconomyConfig.MAX_MULTI_ROLL_LEVEL}`,
		autoRollLevelText = autoRollLevelStr,
		autoSellLevelText = autoSellLevelStr,
		lowBalanceVisible = not hasEnoughMoney,
		lowBalanceText = `! Недостаточно денег (нужно {Theme.formatCurrency(rollCost)})`,
		preserveBuffVisible = preserveBuffVisible,
		preserveBuffText = preserveBuffText,
		preserveBuffColor = preserveBuffColor,
		autoRollStatusText = autoRollStatusText,
		autoRollStatusTone = autoRollStatusTone,
		autoSellStatusText = autoSellStatusText,
		autoSellStatusTone = autoSellStatusTone,
	})
end

--- Mounts HudView and subscribes to StateController updates.
function HudController.init()
	if initialized then
		return
	end
	initialized = true

	HudView.mount()

	unsubState = StateController.onStateChanged(function()
		refreshHud()
	end)
	unsubAutoRoll = StateController.onAutoRollStateChanged(function()
		refreshHud()
	end)

	-- Live 1s countdown ticker for active preserve buffs & night transition
	local lastNightState = BasementConfig.isNightHour(Lighting.ClockTime)
	task.spawn(function()
		while initialized do
			task.wait(1)
			local snap = StateController.getSnapshot()
			local currentNight = BasementConfig.isNightHour(Lighting.ClockTime)
			local hasActiveBuff = snap
				and snap.cellarBuffs
				and snap.cellarBuffs.activeId
				and (snap.cellarBuffs.expiresAt or 0) >= os.time() - 1
			if hasActiveBuff or currentNight ~= lastNightState then
				lastNightState = currentNight
				refreshHud()
			end
		end
	end)
end

return HudController
