--!strict
--[[
	UpgradeConfig: Expandable, data-driven definitions for all equipment and
	automation upgrades. Reads authoritative costs and parameters from EconomyConfig
	so there is a single economic source of truth.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)

export type UpgradeKind = GameTypes.UpgradeKind
export type PlayerProfile = GameTypes.PlayerProfile

export type UnlockRequirement = {
	upgradeId: UpgradeKind,
	minLevel: number,
}

export type UpgradeDefinition = {
	id: UpgradeKind,
	title: string,
	description: string,
	minLevel: number,
	maxLevel: number,
	unlockRequirement: UnlockRequirement?,
	describeLevel: (level: number) -> string,
}

export type UpgradeStatusInfo = {
	id: UpgradeKind,
	title: string,
	description: string,
	currentLevel: number,
	maxLevel: number,
	isMaxLevel: boolean,
	isUnlocked: boolean,
	nextLevel: number?,
	nextCost: number?,
	currentEffectText: string,
	nextEffectText: string?,
}

local UpgradeConfig = {}

local UPGRADE_ORDER: { UpgradeKind } = {
	"multiRoll",
	"autoRoll",
	"autoSell",
}
UpgradeConfig.UPGRADE_ORDER = table.freeze(UPGRADE_ORDER)

local DEFINITIONS: { [UpgradeKind]: UpgradeDefinition } = {
	multiRoll = table.freeze({
		id = "multiRoll" :: UpgradeKind,
		title = "Мультикрутка",
		description = "Увеличивает максимальное количество одновременно получаемых номеров за одну операцию.",
		minLevel = 1,
		maxLevel = EconomyConfig.MAX_MULTI_ROLL_LEVEL,
		unlockRequirement = nil,
		describeLevel = function(level: number): string
			local spec = EconomyConfig.MULTI_ROLL_LEVELS[level]
			local count = if spec then spec.count else 1
			return `{count} ном. за крутку ({EconomyConfig.ROLL_COST * count} {EconomyConfig.CURRENCY_SYMBOL})`
		end,
	}),
	autoRoll = table.freeze({
		id = "autoRoll" :: UpgradeKind,
		title = "Автокрутка",
		description = "Разблокирует автоматическую крутку номеров в активной сессии и ускоряет интервал циклов.",
		minLevel = 0,
		maxLevel = EconomyConfig.MAX_AUTO_ROLL_LEVEL,
		unlockRequirement = nil,
		describeLevel = function(level: number): string
			if level <= 0 then
				return "Заблокировано"
			end
			local spec = EconomyConfig.AUTO_ROLL_LEVELS[level]
			local interval = if spec and spec.intervalSeconds then spec.intervalSeconds else 4.0
			return string.format("Активна · интервал %.1f сек", interval)
		end,
	}),
	autoSell = table.freeze({
		id = "autoSell" :: UpgradeKind,
		title = "Автопродажа",
		description = "Разблокирует автоматическую продажу новых номеров по фильтру редкостей и повышает скупку.",
		minLevel = 0,
		maxLevel = EconomyConfig.MAX_AUTO_SELL_LEVEL,
		unlockRequirement = nil,
		describeLevel = function(level: number): string
			if level <= 0 then
				return "Заблокировано"
			elseif level == 1 then
				return "Фильтр: Обычные и Необычные"
			else
				local spec = EconomyConfig.AUTO_SELL_LEVELS[level]
				local pct = if spec then math.round(spec.bonusMultiplier * 100) else 0
				return `Фильтр: до Редких · +{pct}% к автопродаже`
			end
		end,
	}),
}
UpgradeConfig.DEFINITIONS = table.freeze(DEFINITIONS)

--- Checks whether an upgrade's unlock prerequisite is satisfied for `profile`.
function UpgradeConfig.meetsRequirement(profile: PlayerProfile, def: UpgradeDefinition): boolean
	if not def.unlockRequirement then
		return true
	end
	local req = def.unlockRequirement
	local currentReqLevel = (profile.upgrades :: { [string]: number })[req.upgradeId] or 0
	return currentReqLevel >= req.minLevel
end

--- Builds a read-only status summary for a given upgrade and player profile.
function UpgradeConfig.getStatusForProfile(profile: PlayerProfile, upgradeId: UpgradeKind): UpgradeStatusInfo?
	local def = DEFINITIONS[upgradeId]
	if not def then
		return nil
	end

	local currentLevel = (profile.upgrades :: { [string]: number })[upgradeId] or def.minLevel
	currentLevel = math.clamp(currentLevel, def.minLevel, def.maxLevel)

	local isMax = currentLevel >= def.maxLevel
	local isUnlocked = UpgradeConfig.meetsRequirement(profile, def)
	local nextLevel: number? = if isMax then nil else currentLevel + 1
	local nextCost: number? = if nextLevel then EconomyConfig.getUpgradeCost(upgradeId, nextLevel) else nil

	return {
		id = upgradeId,
		title = def.title,
		description = def.description,
		currentLevel = currentLevel,
		maxLevel = def.maxLevel,
		isMaxLevel = isMax,
		isUnlocked = isUnlocked,
		nextLevel = nextLevel,
		nextCost = nextCost,
		currentEffectText = def.describeLevel(currentLevel),
		nextEffectText = if nextLevel then def.describeLevel(nextLevel) else nil,
	}
end

return table.freeze(UpgradeConfig)
