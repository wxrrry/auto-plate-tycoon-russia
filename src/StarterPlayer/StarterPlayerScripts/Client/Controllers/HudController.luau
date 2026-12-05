--!strict
--[[
	HudController: Bridges StateController's authoritative server state into
	HudView, deriving all human-readable labels and status indicator states.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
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
	local rollCost = EconomyConfig.getRollCost(selectedCount) or (EconomyConfig.ROLL_COST * selectedCount)
	local hasEnoughMoney = snapshot.balance >= rollCost

	local placedCount = countMapEntries(snapshot.garageRackPlacements) + countMapEntries(snapshot.wallPlacements)

	-- Auto-roll status indicator
	local autoRollStatusText: string
	local autoRollStatusTone: "Active" | "Stopped" | "Warning" | "Locked"
	if not snapshot.unlocks.autoRoll or snapshot.upgrades.autoRoll < 1 then
		autoRollStatusText = "Автокрутка: требуется улучшение"
		autoRollStatusTone = "Locked"
	elseif autoRollActive then
		local spec = EconomyConfig.AUTO_ROLL_LEVELS[snapshot.upgrades.autoRoll]
		local interval = if spec and spec.intervalSeconds then spec.intervalSeconds else 4.0
		autoRollStatusText = string.format("Автокрутка: ВКЛ (×%d · %.1fс)", selectedCount, interval)
		autoRollStatusTone = "Active"
	elseif not hasEnoughMoney then
		autoRollStatusText = "Автокрутка остановлена: нет денег"
		autoRollStatusTone = "Warning"
	else
		autoRollStatusText = "Автокрутка: остановлена"
		autoRollStatusTone = "Stopped"
	end

	-- Auto-sell status indicator
	local autoSellStatusText: string
	local autoSellStatusTone: "Active" | "Stopped" | "Locked"
	if not snapshot.unlocks.autoSell or snapshot.upgrades.autoSell < 1 then
		autoSellStatusText = "Автопродажа: требуется улучшение"
		autoSellStatusTone = "Locked"
	elseif snapshot.automation.autoSellEnabled then
		local filterText = buildAutoSellFilterSummary(snapshot.automation.autoSellRarities)
		autoSellStatusText = `Автопродажа: АКТИВНА ({filterText})`
		autoSellStatusTone = "Active"
	else
		autoSellStatusText = "Автопродажа: выключена"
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
		placedHintText = `В гараже: {placedCount}`,
		rollPowerText = `Мощность: ×{selectedCount} (макс. ×{multiLevel})`,
		rollCostText = `{Theme.formatCurrency(rollCost)}`,
		multiRollLevelText = `Ур. {multiLevel}/{EconomyConfig.MAX_MULTI_ROLL_LEVEL}`,
		autoRollLevelText = autoRollLevelStr,
		autoSellLevelText = autoSellLevelStr,
		lowBalanceVisible = not hasEnoughMoney,
		lowBalanceText = `! Недостаточно денег (нужно {Theme.formatCurrency(rollCost)})`,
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
end

return HudController
