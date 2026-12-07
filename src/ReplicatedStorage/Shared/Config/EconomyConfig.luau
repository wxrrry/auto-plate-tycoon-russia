--!strict
--[[
	EconomyConfig: Centralized, frozen configuration of all approved economy
	and progression parameters for Stage 1 Core Loop.
	Server services treat this module as the single source of truth.
]]

local EconomyConfig = {}

export type RarityEconomySpec = {
	id: string,
	displayName: string,
	weight: number,
	sellPrice: number,
	wallIncomePerSecond: number,
	autoSellAllowed: boolean,
}

export type MultiRollLevelSpec = {
	level: number,
	count: number,
	cost: number,
}

export type AutoRollLevelSpec = {
	level: number,
	intervalSeconds: number?,
	cost: number,
}

export type AutoSellLevelSpec = {
	level: number,
	bonusMultiplier: number,
	allowedRarities: { [string]: boolean },
	cost: number,
}

EconomyConfig.CURRENCY_NAME = "Рубли"
EconomyConfig.CURRENCY_SYMBOL = "₽"

EconomyConfig.STARTING_BALANCE = 1000
EconomyConfig.MAX_BALANCE = 1_000_000_000_000

EconomyConfig.ROLL_COST = 100
EconomyConfig.BASE_GARAGE_INCOME_PER_SECOND = 5

EconomyConfig.MAX_MULTI_ROLL_LEVEL = 5
EconomyConfig.MAX_AUTO_ROLL_LEVEL = 5
EconomyConfig.MAX_AUTO_SELL_LEVEL = 3

local RARITY_ORDER: { string } = {
	"Common",
	"Uncommon",
	"Rare",
	"Epic",
	"Legendary",
	"Mythic",
}
EconomyConfig.RARITY_ORDER = table.freeze(RARITY_ORDER)

EconomyConfig.RARITY_RANK = table.freeze({
	Common = 1,
	Uncommon = 2,
	Rare = 3,
	Epic = 4,
	Legendary = 5,
	Mythic = 6,
})

local RARITIES: { [string]: RarityEconomySpec } = {
	Common = table.freeze({
		id = "Common",
		displayName = "Обычный",
		weight = 70.0,
		sellPrice = 35,
		wallIncomePerSecond = 2,
		autoSellAllowed = true,
	}),
	Uncommon = table.freeze({
		id = "Uncommon",
		displayName = "Необычный",
		weight = 20.0,
		sellPrice = 75,
		wallIncomePerSecond = 5,
		autoSellAllowed = true,
	}),
	Rare = table.freeze({
		id = "Rare",
		displayName = "Редкий",
		weight = 7.0,
		sellPrice = 160,
		wallIncomePerSecond = 15,
		autoSellAllowed = true,
	}),
	Epic = table.freeze({
		id = "Epic",
		displayName = "Эпический",
		weight = 2.3,
		sellPrice = 450,
		wallIncomePerSecond = 45,
		autoSellAllowed = false,
	}),
	Legendary = table.freeze({
		id = "Legendary",
		displayName = "Легендарный",
		weight = 0.6,
		sellPrice = 1800,
		wallIncomePerSecond = 160,
		autoSellAllowed = false,
	}),
	Mythic = table.freeze({
		id = "Mythic",
		displayName = "Мифический",
		weight = 0.1,
		sellPrice = 6500,
		wallIncomePerSecond = 500,
		autoSellAllowed = false,
	}),
}
EconomyConfig.RARITIES = table.freeze(RARITIES)

local MULTI_ROLL_LEVELS: { [number]: MultiRollLevelSpec } = {
	[1] = table.freeze({ level = 1, count = 1, cost = 0 }),
	[2] = table.freeze({ level = 2, count = 2, cost = 1500 }),
	[3] = table.freeze({ level = 3, count = 3, cost = 6000 }),
	[4] = table.freeze({ level = 4, count = 4, cost = 20000 }),
	[5] = table.freeze({ level = 5, count = 5, cost = 65000 }),
}
EconomyConfig.MULTI_ROLL_LEVELS = table.freeze(MULTI_ROLL_LEVELS)

local AUTO_ROLL_LEVELS: { [number]: AutoRollLevelSpec } = {
	[0] = table.freeze({ level = 0, intervalSeconds = nil, cost = 0 }),
	[1] = table.freeze({ level = 1, intervalSeconds = 4.0, cost = 2500 }),
	[2] = table.freeze({ level = 2, intervalSeconds = 3.0, cost = 5000 }),
	[3] = table.freeze({ level = 3, intervalSeconds = 2.2, cost = 12000 }),
	[4] = table.freeze({ level = 4, intervalSeconds = 1.6, cost = 30000 }),
	[5] = table.freeze({ level = 5, intervalSeconds = 1.1, cost = 75000 }),
}
EconomyConfig.AUTO_ROLL_LEVELS = table.freeze(AUTO_ROLL_LEVELS)

local AUTO_SELL_LEVELS: { [number]: AutoSellLevelSpec } = {
	[0] = table.freeze({
		level = 0,
		bonusMultiplier = 0,
		allowedRarities = table.freeze({}),
		cost = 0,
	}),
	[1] = table.freeze({
		level = 1,
		bonusMultiplier = 0,
		allowedRarities = table.freeze({ Common = true, Uncommon = true }),
		cost = 3500,
	}),
	[2] = table.freeze({
		level = 2,
		bonusMultiplier = 0.10,
		allowedRarities = table.freeze({ Common = true, Uncommon = true, Rare = true }),
		cost = 12000,
	}),
	[3] = table.freeze({
		level = 3,
		bonusMultiplier = 0.20,
		allowedRarities = table.freeze({ Common = true, Uncommon = true, Rare = true }),
		cost = 40000,
	}),
}
EconomyConfig.AUTO_SELL_LEVELS = table.freeze(AUTO_SELL_LEVELS)

--- Calculates roll cost for `rollCount` (returns nil if invalid), applying optional buff discount.
function EconomyConfig.getRollCost(rollCount: number, costMultiplier: number?): number?
	if typeof(rollCount) ~= "number" or rollCount ~= math.floor(rollCount) then
		return nil
	end
	if rollCount < 1 or rollCount > EconomyConfig.MAX_MULTI_ROLL_LEVEL then
		return nil
	end
	local mult = if typeof(costMultiplier) == "number" and costMultiplier > 0 then costMultiplier else 1.0
	return math.max(1, math.round(EconomyConfig.ROLL_COST * rollCount * mult))
end

EconomyConfig.TRAIT_BONUS_PER_TAG = 0.05
EconomyConfig.MAX_TRAIT_BONUS = 0.15

--- Computes the integer sell price for a plate of `rarityId`, optionally accounting
--- for combination trait bonus (up to +15%), auto-sell level bonus, and extra cellar buff bonus.
function EconomyConfig.getPlateSellPrice(
	rarityId: string,
	autoSellLevel: number?,
	isAutoSell: boolean?,
	traitBonusCount: number?,
	extraBonusMultiplier: number?
): number?
	local spec = RARITIES[rarityId]
	if not spec then
		return nil
	end
	local price = spec.sellPrice
	if typeof(traitBonusCount) == "number" and traitBonusCount > 0 then
		local bonus = math.min(EconomyConfig.MAX_TRAIT_BONUS, math.floor(traitBonusCount) * EconomyConfig.TRAIT_BONUS_PER_TAG)
		price = math.round(price * (1 + bonus))
	end
	if isAutoSell and spec.autoSellAllowed and typeof(autoSellLevel) == "number" then
		local clampedLevel = math.clamp(math.floor(autoSellLevel), 0, EconomyConfig.MAX_AUTO_SELL_LEVEL)
		local levelSpec = AUTO_SELL_LEVELS[clampedLevel]
		if levelSpec and levelSpec.bonusMultiplier > 0 then
			price = math.round(price * (1 + levelSpec.bonusMultiplier))
		end
	end
	if typeof(extraBonusMultiplier) == "number" and extraBonusMultiplier > 0 then
		price = math.round(price * (1 + extraBonusMultiplier))
	end
	return price
end

--- Returns the cost for purchasing `targetLevel` of `upgradeKind`, or nil if invalid.
function EconomyConfig.getUpgradeCost(upgradeKind: string, targetLevel: number): number?
	if typeof(targetLevel) ~= "number" or targetLevel ~= math.floor(targetLevel) then
		return nil
	end
	if upgradeKind == "multiRoll" then
		local spec = MULTI_ROLL_LEVELS[targetLevel]
		return if spec and targetLevel >= 2 then spec.cost else nil
	elseif upgradeKind == "autoRoll" then
		local spec = AUTO_ROLL_LEVELS[targetLevel]
		return if spec and targetLevel >= 1 then spec.cost else nil
	elseif upgradeKind == "autoSell" then
		local spec = AUTO_SELL_LEVELS[targetLevel]
		return if spec and targetLevel >= 1 then spec.cost else nil
	end
	return nil
end

return table.freeze(EconomyConfig)
