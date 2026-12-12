--!strict
--[[
	EconomyConfig: Centralized, frozen configuration of all economy parameters,
	rarity weights/bounds, smart quality-based plate pricing, and upgrades.
	Server services treat this module as the single source of truth.
]]

local PlateRarityConfig = require(script.Parent:WaitForChild("PlateRarityConfig") :: ModuleScript)

local EconomyConfig = {}

export type RarityEconomySpec = {
	id: string,
	displayName: string,
	weight: number,
	minSellPrice: number,
	maxSellPrice: number,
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

EconomyConfig.STARTING_BALANCE = 25000
EconomyConfig.MAX_BALANCE = 1_000_000_000_000

EconomyConfig.ROLL_COST = 1000
EconomyConfig.BASE_GARAGE_INCOME_PER_SECOND = 5

EconomyConfig.PRICE_BASE_SCORE = 0.15
EconomyConfig.PRICE_VARIANCE_MAX = 0.07
EconomyConfig.PRICE_TOP_REGION_BONUS = 0.30
EconomyConfig.PRICE_TOP_DIGITS_BONUS = 0.25
EconomyConfig.PRICE_REGION_MATCH_BONUS = 0.20

EconomyConfig.MAX_MULTI_ROLL_LEVEL = 5
EconomyConfig.MAX_AUTO_ROLL_LEVEL = 8
EconomyConfig.MAX_AUTO_SELL_LEVEL = 6

EconomyConfig.SLOTS_PER_RACK_SECTION = 25
EconomyConfig.MAX_RACK_SECTIONS = 5
EconomyConfig.MAX_WALL_SLOTS_LEVEL = 6
EconomyConfig.MAX_BASEMENT_LEVEL = 1
EconomyConfig.MAX_PRESERVES_LEVEL = 1
EconomyConfig.MAX_COLLECTION_CRATES_LEVEL = 4
EconomyConfig.MAX_SECOND_FLOOR_LEVEL = 1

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
		weight = 79.999445,
		minSellPrice = 820,
		maxSellPrice = 970,
		sellPrice = 895,
		wallIncomePerSecond = 2,
		autoSellAllowed = true,
	}),
	Uncommon = table.freeze({
		id = "Uncommon",
		displayName = "Необычный",
		weight = 19,
		minSellPrice = 850,
		maxSellPrice = 1300,
		sellPrice = 1075,
		wallIncomePerSecond = 5,
		autoSellAllowed = true,
	}),
	Rare = table.freeze({
		id = "Rare",
		displayName = "Редкий",
		weight = 1,
		minSellPrice = 18500,
		maxSellPrice = 36500,
		sellPrice = 27500,
		wallIncomePerSecond = 15,
		autoSellAllowed = true,
	}),
	Epic = table.freeze({
		id = "Epic",
		displayName = "Эпический",
		weight = 0.0005,
		minSellPrice = 1800000,
		maxSellPrice = 4200000,
		sellPrice = 3000000,
		wallIncomePerSecond = 45,
		autoSellAllowed = false,
	}),
	Legendary = table.freeze({
		id = "Legendary",
		displayName = "Легендарный",
		weight = 0.00005,
		minSellPrice = 14000000,
		maxSellPrice = 32000000,
		sellPrice = 23000000,
		wallIncomePerSecond = 160,
		autoSellAllowed = false,
	}),
	Mythic = table.freeze({
		id = "Mythic",
		displayName = "Мифический",
		weight = 0.000005,
		minSellPrice = 95000000,
		maxSellPrice = 210000000,
		sellPrice = 152500000,
		wallIncomePerSecond = 500,
		autoSellAllowed = false,
	}),
}
EconomyConfig.RARITIES = table.freeze(RARITIES)

-- One allocation for server rolls and displayed odds. At x1 the top three
-- bands occupy exactly 5000, 500 and 50 equally likely integers.
EconomyConfig.DRAW_SIZE = 1000000000
function EconomyConfig.drawCounts(rare:number?,elite:number?):{[string]:number}
	local counts:{[string]:number}={}
	local remaining=EconomyConfig.DRAW_SIZE
	for rank=6,2,-1 do
		local id=RARITY_ORDER[rank]
		local factor=if rank>=4 then elite elseif rank==3 then rare else 1
		local multiplier=if factor and factor>0 then factor else 1
		local n=math.min(remaining,math.round(RARITIES[id].weight*10000000*multiplier))
		counts[id]=n
		remaining-=n
	end
	counts.Common=remaining
	return counts
end

function EconomyConfig.drawTier(value:number,counts:{[string]:number}):string
	for rank=6,2,-1 do
		local id=RARITY_ORDER[rank]
		if value<=counts[id] then return id end
		value-=counts[id]
	end
	return "Common"
end

local MULTI_ROLL_LEVELS: { [number]: MultiRollLevelSpec } = {
	[1] = table.freeze({ level = 1, count = 1, cost = 0 }),
	[2] = table.freeze({ level = 2, count = 2, cost = 15000 }),
	[3] = table.freeze({ level = 3, count = 3, cost = 60000 }),
	[4] = table.freeze({ level = 4, count = 4, cost = 460000 }),
	[5] = table.freeze({ level = 5, count = 5, cost = 3200000 }),
}
EconomyConfig.MULTI_ROLL_LEVELS = table.freeze(MULTI_ROLL_LEVELS)

local AUTO_ROLL_LEVELS: { [number]: AutoRollLevelSpec } = {
	[0] = table.freeze({ level = 0, intervalSeconds = nil, cost = 0 }),
	[1] = table.freeze({ level = 1, intervalSeconds = 4.0, cost = 18500 }),
	[2] = table.freeze({ level = 2, intervalSeconds = 3.0, cost = 50000 }),
	[3] = table.freeze({ level = 3, intervalSeconds = 2.2, cost = 120000 }),
	[4] = table.freeze({ level = 4, intervalSeconds = 1.6, cost = 300000 }),
	[5] = table.freeze({ level = 5, intervalSeconds = 1.1, cost = 950000 }),
	[6] = table.freeze({ level = 6, intervalSeconds = 0.95, cost = 3600000 }),
	[7] = table.freeze({ level = 7, intervalSeconds = 0.80, cost = 14000000 }),
	[8] = table.freeze({ level = 8, intervalSeconds = 0.65, cost = 96000000 }),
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
		cost = 8500,
	}),
	[2] = table.freeze({
		level = 2,
		bonusMultiplier = 0.10,
		allowedRarities = table.freeze({ Common = true, Uncommon = true, Rare = true }),
		cost = 65000,
	}),
	[3] = table.freeze({
		level = 3,
		bonusMultiplier = 0.20,
		allowedRarities = table.freeze({ Common = true, Uncommon = true, Rare = true }),
		cost = 400000,
	}),
	[4] = table.freeze({level=4, bonusMultiplier=0.25, cost=2150000,
		allowedRarities=table.freeze({Common=true, Uncommon=true, Rare=true})}),
	[5] = table.freeze({level=5, bonusMultiplier=0.3, cost=9200000,
		allowedRarities=table.freeze({Common=true, Uncommon=true, Rare=true})}),
	[6] = table.freeze({level=6, bonusMultiplier=0.36, cost=72000000,
		allowedRarities=table.freeze({Common=true, Uncommon=true, Rare=true})}),
}
EconomyConfig.AUTO_SELL_LEVELS = table.freeze(AUTO_SELL_LEVELS)

local RACK_SECTION_LEVELS: { [number]: { level: number, sections: number, slots: number, cost: number } } = {
	[1] = table.freeze({ level = 1, sections = 1, slots = 25, cost = 0 }),
	[2] = table.freeze({ level = 2, sections = 2, slots = 50, cost = 12000 }),
	[3] = table.freeze({ level = 3, sections = 3, slots = 75, cost = 35000 }),
	[4] = table.freeze({ level = 4, sections = 4, slots = 100, cost = 315000 }),
	[5] = table.freeze({ level = 5, sections = 5, slots = 125, cost = 1750000 }),
}
EconomyConfig.RACK_SECTION_LEVELS = table.freeze(RACK_SECTION_LEVELS)

local WALL_SLOT_LEVELS: { [number]: { level: number, slots: number, cost: number } } = {
	[1] = table.freeze({ level = 1, slots = 1, cost = 0 }),
	[2] = table.freeze({ level = 2, slots = 2, cost = 10000 }),
	[3] = table.freeze({ level = 3, slots = 3, cost = 25000 }),
	[4] = table.freeze({ level = 4, slots = 4, cost = 60000 }),
	[5] = table.freeze({ level = 5, slots = 5, cost = 620000 }),
	[6] = table.freeze({ level = 6, slots = 6, cost = 2650000 }),
}
EconomyConfig.WALL_SLOT_LEVELS = table.freeze(WALL_SLOT_LEVELS)

local BASEMENT_LEVELS: { [number]: { level: number, cost: number } } = {
	[0] = table.freeze({ level = 0, cost = 0 }),
	[1] = table.freeze({ level = 1, cost = 45000 }),
}
EconomyConfig.BASEMENT_LEVELS = table.freeze(BASEMENT_LEVELS)

local PRESERVES_LEVELS: { [number]: { level: number, cost: number } } = {
	[0] = table.freeze({ level = 0, cost = 0 }),
	[1] = table.freeze({ level = 1, cost = 30000 }),
}
EconomyConfig.PRESERVES_LEVELS = table.freeze(PRESERVES_LEVELS)

local COLLECTION_CRATE_LEVELS: { [number]: { level: number, crates: number, cost: number } } = {
	[0] = table.freeze({ level = 0, crates = 0, cost = 0 }),
	[1] = table.freeze({ level = 1, crates = 1, cost = 20000 }),
	[2] = table.freeze({ level = 2, crates = 2, cost = 45000 }),
	[3] = table.freeze({ level = 3, crates = 3, cost = 95000 }),
	[4] = table.freeze({ level = 4, crates = 4, cost = 1350000 }),
}
EconomyConfig.COLLECTION_CRATE_LEVELS = table.freeze(COLLECTION_CRATE_LEVELS)

local SECOND_FLOOR_LEVELS: { [number]: { level: number, cost: number } } = {
	[0] = table.freeze({ level = 0, cost = 0 }),
	[1] = table.freeze({ level = 1, cost = 4500000 }),
}
EconomyConfig.SECOND_FLOOR_LEVELS = table.freeze(SECOND_FLOOR_LEVELS)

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

--- Computes a deterministic spread value in [0.0, PRICE_VARIANCE_MAX] from `seedText`
--- so legacy saved plates without a stored `priceVariance` always keep one stable price.
function EconomyConfig.getDeterministicVariance(seedText: string): number
	if typeof(seedText) ~= "string" or #seedText == 0 then
		return 0
	end
	local hash = 5381
	for i = 1, #seedText do
		local b = string.byte(seedText, i)
		hash = (hash * 33 + b) % 1_000_003
	end
	local steps = math.round(EconomyConfig.PRICE_VARIANCE_MAX * 10000)
	if steps <= 0 then
		return 0
	end
	return (hash % (steps + 1)) / 10000
end

--- Evaluates a plate's quality score inside [0.0, 1.0] based on variance, top region,
--- iconic digits (001/007/777/999), and digits-to-region match.
function EconomyConfig.computePlateQualityScore(
	letters: string,
	digits: string,
	region: string?,
	varianceOverride: number?
): number
	local variance: number
	if typeof(varianceOverride) == "number" and varianceOverride == varianceOverride and math.abs(varianceOverride) ~= math.huge then
		variance = math.clamp(varianceOverride, 0, EconomyConfig.PRICE_VARIANCE_MAX)
	else
		variance = EconomyConfig.getDeterministicVariance(`{letters}:{digits}:{region or ""}`)
	end

	local score = EconomyConfig.PRICE_BASE_SCORE + variance
	if PlateRarityConfig.isTopPriceRegion(region) then
		score += EconomyConfig.PRICE_TOP_REGION_BONUS
	end
	if PlateRarityConfig.isTopDigits(digits) then
		score += EconomyConfig.PRICE_TOP_DIGITS_BONUS
	end
	if PlateRarityConfig.isRegionMatch(digits, region) then
		score += EconomyConfig.PRICE_REGION_MATCH_BONUS
	end
	return math.clamp(score, 0, 1)
end

--- Computes the strict base sell price inside [minSellPrice, maxSellPrice] for `rarityId`,
--- rounded cleanly (to 10s below 10k or 100s from 10k+) and clamped within tier bounds.
function EconomyConfig.getPlateBaseSellPrice(
	rarityId: string,
	letters: string,
	digits: string,
	region: string?,
	varianceOverride: number?
): number?
	local spec = RARITIES[rarityId]
	if not spec then
		return nil
	end

	local minP = spec.minSellPrice
	local maxP = spec.maxSellPrice
	local score = EconomyConfig.computePlateQualityScore(letters, digits, region, varianceOverride)
	local raw = math.floor(minP + (maxP - minP) * score)
	local step = if minP >= 10000 then 100 else 10
	local rounded = math.round(raw / step) * step
	return math.clamp(rounded, minP, maxP)
end

--- Computes the final sell price for a concrete plate, keeping base price strictly in [min, max]
--- and applying optional AutoSell / Cellar Preserve bonus multipliers on top.
function EconomyConfig.getPlateSellPriceForPlate(
	rarityId: string,
	letters: string,
	digits: string,
	region: string?,
	varianceOverride: number?,
	autoSellLevel: number?,
	isAutoSell: boolean?,
	extraBonusMultiplier: number?
): number?
	local spec = RARITIES[rarityId]
	if not spec then
		return nil
	end
	local price = EconomyConfig.getPlateBaseSellPrice(rarityId, letters, digits, region, varianceOverride)
	if not price then
		return nil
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

--- Computes a rarity-level reference sell price (uses tier midpoint `sellPrice` when no plate details are given).
function EconomyConfig.getPlateSellPrice(
	rarityId: string,
	autoSellLevel: number?,
	isAutoSell: boolean?,
	_traitBonusCount: number?,
	extraBonusMultiplier: number?
): number?
	local spec = RARITIES[rarityId]
	if not spec then
		return nil
	end
	local price = spec.sellPrice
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
local equipment: {[string]: {costs:{number}, values:{number}}} = {
	scanner = {costs={32000,185000,980000,6800000,42000000}, values={2,4,7,10,15}},
	supply = {costs={45000,240000,1250000,12500000,58000000}, values={2,4,6,8,10}},
	appraisal = {costs={85000,420000,2100000,21500000,89000000}, values={3,6,9,12,16}},
	contracts = {costs={120000,650000,3200000,28500000,125000000}, values={10,20,35,55,80}},
}
EconomyConfig.EQUIPMENT = table.freeze(equipment)
function EconomyConfig.equipmentBonus(profile:any, id:string):number
	return (equipment[id].values[(profile.upgrades and profile.upgrades[id]) or 0] or 0)/100
end

function EconomyConfig.getUpgradeCost(upgradeKind: string, targetLevel: number): number?
	if typeof(targetLevel) ~= "number" or targetLevel ~= math.floor(targetLevel) then
		return nil
	end
	if equipment[upgradeKind] then return equipment[upgradeKind].costs[targetLevel] end
	if upgradeKind == "multiRoll" then
		local spec = MULTI_ROLL_LEVELS[targetLevel]
		return if spec and targetLevel >= 2 then spec.cost else nil
	elseif upgradeKind == "autoRoll" then
		local spec = AUTO_ROLL_LEVELS[targetLevel]
		return if spec and targetLevel >= 1 then spec.cost else nil
	elseif upgradeKind == "autoSell" then
		local spec = AUTO_SELL_LEVELS[targetLevel]
		return if spec and targetLevel >= 1 then spec.cost else nil
	elseif upgradeKind == "rackSections" then
		local spec = RACK_SECTION_LEVELS[targetLevel]
		return if spec and targetLevel >= 2 then spec.cost else nil
	elseif upgradeKind == "wallSlots" then
		local spec = WALL_SLOT_LEVELS[targetLevel]
		return if spec and targetLevel >= 2 then spec.cost else nil
	elseif upgradeKind == "basement" then
		local spec = BASEMENT_LEVELS[targetLevel]
		return if spec and targetLevel >= 1 then spec.cost else nil
	elseif upgradeKind == "preserves" then
		local spec = PRESERVES_LEVELS[targetLevel]
		return if spec and targetLevel >= 1 then spec.cost else nil
	elseif upgradeKind == "collectionCrates" then
		local spec = COLLECTION_CRATE_LEVELS[targetLevel]
		return if spec and targetLevel >= 1 then spec.cost else nil
	elseif upgradeKind == "secondFloor" then
		local spec = SECOND_FLOOR_LEVELS[targetLevel]
		return if spec and targetLevel >= 1 then spec.cost else nil
	end
	return nil
end

return table.freeze(EconomyConfig)
