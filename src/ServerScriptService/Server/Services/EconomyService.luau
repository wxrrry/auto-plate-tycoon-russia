--!strict
--[[
	EconomyService: Centralized, server-authoritative economy manager.
	All prices, roll costs, sell values, and upgrade costs are read strictly from
	EconomyConfig on the server; client-supplied prices are never accepted.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")
local PlatesFolder = Shared:WaitForChild("Plates")
local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local BasementConfig = require(ConfigFolder:WaitForChild("BasementConfig") :: ModuleScript)
local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)
local LevelConfig = require(ConfigFolder:WaitForChild("LevelConfig") :: ModuleScript)
local ShopConfig = require(ConfigFolder:WaitForChild("ShopConfig") :: ModuleScript)
local UpgradeConfig = require(ConfigFolder:WaitForChild("UpgradeConfig") :: ModuleScript)
local PlateEvaluator = require(PlatesFolder:WaitForChild("PlateEvaluator") :: ModuleScript)
local PlayerDataService = require(script.Parent:WaitForChild("PlayerDataService") :: ModuleScript)

type PlayerProfile = GameTypes.PlayerProfile
type ProfileSnapshot = GameTypes.ProfileSnapshot
type PlateRecord = GameTypes.PlateRecord
type UpgradeKind = GameTypes.UpgradeKind
type CellarBuffState = GameTypes.CellarBuffState
type ShopEffectKind = GameTypes.ShopEffectKind

export type CombinedEconomyModifiers = {
	rareLuckMultiplier: number,
	eliteLuckMultiplier: number,
	sellBonusMultiplier: number,
	rollCostMultiplier: number,
	autoRollSpeedMultiplier: number,
	wallIncomeMultiplier: number,
}

local EconomyService = {}

local function validatePositiveInt(value: unknown): number?
	if typeof(value) ~= "number" then
		return nil
	end
	local n = value :: number
	if n ~= n or math.abs(n) == math.huge then
		return nil
	end
	if n <= 0 or n ~= math.floor(n) then
		return nil
	end
	return n
end

--- Returns the player's current balance, or nil if their profile is not loaded/active.
function EconomyService.getBalance(player: Player): number?
	local snapshot = PlayerDataService.getProfileSnapshot(player)
	if not snapshot then
		return nil
	end
	return snapshot.balance
end

--- Checks whether the player has an active profile and at least `amount` currency.
function EconomyService.hasEnough(player: Player, amount: number): boolean
	local validAmount = validatePositiveInt(amount)
	if not validAmount then
		return false
	end
	local balance = EconomyService.getBalance(player)
	return balance ~= nil and balance >= validAmount
end

--- Returns active basement preserve buff spec if active and not expired, otherwise nil.
function EconomyService.getActivePreserveBuff(
	buffState: CellarBuffState?,
	now: number?
): BasementConfig.PreserveSpec?
	if not buffState or not buffState.activeId then
		return nil
	end
	local currentTime = now or os.time()
	if (buffState.expiresAt or 0) <= currentTime then
		return nil
	end
	return BasementConfig.getPreserve(buffState.activeId)
end

--- Collects currently active Tea Shop buffs deduplicated by `effectKind` (at most 1 per category).
function EconomyService.getActiveShopBuffsMap(
	buffs: { GameTypes.ActiveShopBuff }?,
	nowOverride: number?
): { [ShopEffectKind]: GameTypes.ActiveShopBuff }
	local result: { [ShopEffectKind]: GameTypes.ActiveShopBuff } = {}
	if typeof(buffs) ~= "table" then
		return result
	end
	local now = nowOverride or os.time()
	for _, entry in buffs do
		if typeof(entry) == "table" and (entry.expiresAt or 0) > now then
			local spec = ShopConfig.getItem(entry.itemId)
			if spec and spec.kind == "Buff" and spec.effectKind and typeof(spec.value) == "number" then
				local kind = spec.effectKind
				local prev = result[kind]
				if not prev or spec.value > prev.value or (spec.value == prev.value and entry.expiresAt > prev.expiresAt) then
					result[kind] = {
						itemId = spec.id,
						effectKind = kind,
						value = spec.value,
						expiresAt = entry.expiresAt,
					}
				end
			end
		end
	end
	return result
end

--- Computes combined economy modifiers stacking distinct sources:
--- Level Milestone Perks + Basement Preserve + Tea Shop Buffs (non-stacking within same Tea category).
function EconomyService.getCombinedModifiers(
	profile: PlayerProfile | ProfileSnapshot,
	nowOverride: number?
): CombinedEconomyModifiers
	local now = nowOverride or os.time()
	local levelBonuses = LevelConfig.getBonusesForLevel(profile.level or 1)
	local preserve = EconomyService.getActivePreserveBuff(profile.cellarBuffs, now)
	local shopBuffs = EconomyService.getActiveShopBuffsMap(profile.activeShopBuffs, now)

	local shopLuck = if shopBuffs.luck then shopBuffs.luck.value else 0
	local shopSell = if shopBuffs.sell then shopBuffs.sell.value else 0
	local shopDiscount = if shopBuffs.rollDiscount then shopBuffs.rollDiscount.value else 0
	local shopSpeed = if shopBuffs.autoRollSpeed then shopBuffs.autoRollSpeed.value else 0

	local preserveRareDelta = if preserve then math.max(0, preserve.rareWeightMultiplier - 1) else 0
	local preserveEliteDelta = if preserve then math.max(0, preserve.eliteWeightMultiplier - 1) else 0
	local preserveSell = if preserve then preserve.sellBonusMultiplier else 0
	local preserveCostMult = if preserve then preserve.rollCostMultiplier else 1.0
	local preserveSpeedMult = if preserve then preserve.autoRollSpeedMultiplier else 1.0
	local secondFloorWallBonus = if UpgradeConfig.isSecondFloorUnlocked(profile) then 0.25 else 0

	return {
		rareLuckMultiplier = math.max(1.0, 1 + levelBonuses.luckBonus + shopLuck + preserveRareDelta),
		eliteLuckMultiplier = math.max(1.0, 1 + levelBonuses.luckBonus + shopLuck + preserveEliteDelta),
		sellBonusMultiplier = math.max(0, levelBonuses.sellBonus + shopSell + preserveSell),
		rollCostMultiplier = math.max(0.35, (1 - levelBonuses.rollDiscount - shopDiscount) * preserveCostMult),
		autoRollSpeedMultiplier = math.max(0.30, (1 - shopSpeed) * preserveSpeedMult),
		wallIncomeMultiplier = math.max(1.0, 1 + levelBonuses.wallIncomeBonus + secondFloorWallBonus),
	}
end

--- Computes the authoritative cost of a roll batch of `rollCount` plates (with optional discount multiplier).
function EconomyService.getRollCost(rollCount: number, costMultiplier: number?): number?
	return EconomyConfig.getRollCost(rollCount, costMultiplier)
end

--- Computes the authoritative sell value for `rarityId` (applying auto-sell bonus if applicable).
function EconomyService.getPlateSellValue(rarityId: string, autoSellLevel: number?, isAutoSell: boolean?): number?
	return EconomyConfig.getPlateSellPrice(rarityId, autoSellLevel, isAutoSell, 0, 0)
end

--- Computes the authoritative sell price for a concrete PlateRecord, factoring in
--- evaluated rarity, quality score (variance + region + digits + match), auto-sell bonus, and preserve buff.
function EconomyService.getPlateSellPriceForRecord(
	plate: PlateRecord,
	autoSellLevel: number?,
	isAutoSell: boolean?,
	extraBonusMultiplier: number?
): (number?, string?)
	local eval = PlateEvaluator.evaluate(plate.letters, plate.digits, plate.region)
	local variance = if typeof(plate.priceVariance) == "number"
		then plate.priceVariance
		else EconomyConfig.getDeterministicVariance(plate.id)
	local price = EconomyConfig.getPlateSellPriceForPlate(
		eval.rarity,
		plate.letters,
		plate.digits,
		plate.region,
		variance,
		autoSellLevel,
		isAutoSell,
		extraBonusMultiplier
	)
	return price, eval.rarity
end

--- Credits the authoritative sell price for `plate` inside an already-open atomic profile mutation.
function EconomyService.applySaleCreditToProfile(
	profile: PlayerProfile,
	plate: PlateRecord,
	isAutoSell: boolean?
): (boolean, number?, string?)
	local mods = EconomyService.getCombinedModifiers(profile)
	local sellPrice = EconomyService.getPlateSellPriceForRecord(
		plate,
		profile.upgrades.autoSell,
		isAutoSell,
		mods.sellBonusMultiplier
	)
	if not sellPrice or sellPrice <= 0 then
		return false, nil, "InvalidSellPrice"
	end

	local nextBalance = math.min(EconomyConfig.MAX_BALANCE, profile.balance + sellPrice)
	local delta = nextBalance - profile.balance
	profile.balance = nextBalance
	profile.stats.totalEarned = math.min(EconomyConfig.MAX_BALANCE, profile.stats.totalEarned + delta)
	profile.stats.totalSold += 1
	return true, sellPrice, nil
end

--- Computes the authoritative cost of purchasing `targetLevel` of `upgradeKind`.
function EconomyService.getUpgradeCost(upgradeKind: UpgradeKind | string, targetLevel: number): number?
	return EconomyConfig.getUpgradeCost(upgradeKind, targetLevel)
end

--- Safely adds `amount` currency to the player's balance and updates `stats.totalEarned`.
function EconomyService.addMoney(player: Player, amount: number): (boolean, number?, string?)
	local validAmount = validatePositiveInt(amount)
	if not validAmount then
		return false, nil, "InvalidAmount"
	end

	local nextBalanceResult: number? = nil
	local ok, reason = PlayerDataService.updateProfile(player, function(profile: PlayerProfile): (boolean, string?)
		local nextBalance = math.min(EconomyConfig.MAX_BALANCE, profile.balance + validAmount)
		local delta = nextBalance - profile.balance
		profile.balance = nextBalance
		profile.stats.totalEarned = math.min(EconomyConfig.MAX_BALANCE, profile.stats.totalEarned + delta)
		nextBalanceResult = nextBalance
		return true, nil
	end)

	return ok, nextBalanceResult, reason
end

--- Atomically validates and deducts `amount` currency from the player's balance.
--- Guarantees the balance never drops below 0.
function EconomyService.spendMoney(player: Player, amount: number): (boolean, number?, string?)
	local validAmount = validatePositiveInt(amount)
	if not validAmount then
		return false, nil, "InvalidAmount"
	end

	local nextBalanceResult: number? = nil
	local ok, reason = PlayerDataService.updateProfile(player, function(profile: PlayerProfile): (boolean, string?)
		if profile.balance < validAmount then
			return false, "InsufficientFunds"
		end
		profile.balance -= validAmount
		profile.stats.totalSpent = math.min(EconomyConfig.MAX_BALANCE, profile.stats.totalSpent + validAmount)
		nextBalanceResult = profile.balance
		return true, nil
	end)

	return ok, nextBalanceResult, reason
end

--- Deducts the authoritative cost for `rollCount` rolls inside an already-open atomic profile mutation.
--- Keeps all balance/stats accounting inside EconomyService while enabling multi-step atomic transactions.
function EconomyService.applyRollSpendToProfile(profile: PlayerProfile, rollCount: number): (boolean, number?, string?)
	local mods = EconomyService.getCombinedModifiers(profile)
	local cost = EconomyConfig.getRollCost(rollCount, mods.rollCostMultiplier)
	if not cost then
		return false, nil, "InvalidRollCount"
	end
	if profile.balance < cost then
		return false, nil, "InsufficientFunds"
	end
	profile.balance -= cost
	profile.stats.totalSpent = math.min(EconomyConfig.MAX_BALANCE, profile.stats.totalSpent + cost)
	return true, cost, nil
end

--- Deducts the authoritative cost for `rollCount` rolls (1..MAX_MULTI_ROLL_LEVEL).
function EconomyService.chargeForRoll(player: Player, rollCount: number): (boolean, number?, string?)
	local cost = EconomyConfig.getRollCost(rollCount)
	if not cost then
		return false, nil, "InvalidRollCount"
	end
	return EconomyService.spendMoney(player, cost)
end

--- Credits the authoritative sell price for a plate of `rarityId` and updates sale stats.
--- Returns (ok, creditedAmount, newBalance, errorReason).
function EconomyService.creditForPlateSale(
	player: Player,
	rarityId: string,
	isAutoSell: boolean?
): (boolean, number?, number?, string?)
	if typeof(rarityId) ~= "string" or not EconomyConfig.RARITIES[rarityId] then
		return false, nil, nil, "InvalidRarity"
	end

	local creditedAmount: number? = nil
	local newBalanceResult: number? = nil

	local ok, reason = PlayerDataService.updateProfile(player, function(profile: PlayerProfile): (boolean, string?)
		local sellPrice = EconomyConfig.getPlateSellPrice(rarityId, profile.upgrades.autoSell, isAutoSell)
		if not sellPrice or sellPrice <= 0 then
			return false, "InvalidSellPrice"
		end

		local nextBalance = math.min(EconomyConfig.MAX_BALANCE, profile.balance + sellPrice)
		local delta = nextBalance - profile.balance
		profile.balance = nextBalance
		profile.stats.totalEarned = math.min(EconomyConfig.MAX_BALANCE, profile.stats.totalEarned + delta)
		profile.stats.totalSold += 1

		creditedAmount = sellPrice
		newBalanceResult = nextBalance
		return true, nil
	end)

	return ok, creditedAmount, newBalanceResult, reason
end

--- Deducts the authoritative cost for upgrading `upgradeKind` to `targetLevel` inside an atomic mutation.
function EconomyService.applyUpgradeSpendToProfile(
	profile: PlayerProfile,
	upgradeKind: UpgradeKind | string,
	targetLevel: number
): (boolean, number?, string?)
	local cost = EconomyConfig.getUpgradeCost(upgradeKind, targetLevel)
	if not cost or cost <= 0 then
		return false, nil, "InvalidUpgradeCost"
	end
	if profile.balance < cost then
		return false, nil, "InsufficientFunds"
	end
	profile.balance -= cost
	profile.stats.totalSpent = math.min(EconomyConfig.MAX_BALANCE, profile.stats.totalSpent + cost)
	return true, cost, nil
end

--- Deducts the authoritative cost for upgrading `upgradeKind` to `targetLevel`.
function EconomyService.chargeForUpgrade(
	player: Player,
	upgradeKind: UpgradeKind | string,
	targetLevel: number
): (boolean, number?, string?)
	local cost = EconomyConfig.getUpgradeCost(upgradeKind, targetLevel)
	if not cost then
		return false, nil, "InvalidUpgradeTarget"
	end
	return EconomyService.spendMoney(player, cost)
end

return EconomyService
