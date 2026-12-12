--!strict
--[[
	VerifyStage2Economy: Verification suite for Stage 2 systems:
	1. LevelConfig: monotonic XP curve, multi-level-up handling, cumulative perks, roll/ticket XP.
	2. ShopConfig: 2h 13m restock interval, ticket rarity guard (only Epic/Legendary/Mythic),
	   anti-arbitrage ticket pricing > tier average sell price, 100 restock RNG invariants.
	3. ShopService.applyBuffToList: same-category extension/upgrade, weaker-tier rejection
	   ("StrongerBuffActive"), and coexistence of distinct effectKinds.
	4. EconomyService.getCombinedModifiers: stacking Level Perks + Preserve + Tea Shop buffs
	   and rollCostMultiplier >= 0.35 floor.
	5. LeaderboardService.computeCollectionScore: sums garage plates and basement crates.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ConfigFolder = Shared:WaitForChild("Config")
local TypesFolder = Shared:WaitForChild("Types")

local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)
local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local LevelConfig = require(ConfigFolder:WaitForChild("LevelConfig") :: ModuleScript)
local Calendar=require(ConfigFolder.ClubProgression)
local Basement=require(ConfigFolder.BasementConfig)
local ShopConfig = require(ConfigFolder:WaitForChild("ShopConfig") :: ModuleScript)

local ServerFolder = ServerScriptService:WaitForChild("Server")
local ServicesFolder = ServerFolder:WaitForChild("Services")

local EconomyService = require(ServicesFolder:WaitForChild("EconomyService") :: ModuleScript)
local LeaderboardService = require(ServicesFolder:WaitForChild("LeaderboardService") :: ModuleScript)
local DriveProgress=require(ServicesFolder.DriveProgress)
local ShopService = require(ServicesFolder:WaitForChild("ShopService") :: ModuleScript)

type ProfileSnapshot = GameTypes.ProfileSnapshot

local passed = 0
local failed = 0

local function check(cond: boolean, msg: string)
	if cond then
		passed += 1
	else
		failed += 1
		warn(`[FAIL] {msg}`)
	end
end

local function approxEqual(a: number, b: number, eps: number?): boolean
	return math.abs(a - b) <= (eps or 1e-6)
end

-- 1. LevelConfig: monotonic XP curve
local prevReq = LevelConfig.getXpForNextLevel(1)
check(prevReq > 0, "Level 1 XP requirement must be positive")
for lvl = 2, 100 do
	local req = LevelConfig.getXpForNextLevel(lvl)
	check(req > prevReq, `XP requirement must be strictly increasing at level {lvl}: {req} vs {prevReq}`)
	prevReq = req
end

-- LevelConfig: applyXp multi-level-up & milestones
do
	local bigXp = LevelConfig.getXpForNextLevel(1)
		+ LevelConfig.getXpForNextLevel(2)
		+ LevelConfig.getXpForNextLevel(3)
		+ LevelConfig.getXpForNextLevel(4)
		+ LevelConfig.getXpForNextLevel(5)
		+ 42
	local nextLvl, remXp, unlocked = LevelConfig.applyXp(1, 0, bigXp)
	check(nextLvl == 6, `Multi-level applyXp expected level 6, got {nextLvl}`)
	check(remXp == 42, `Multi-level applyXp expected remainder 42 XP, got {remXp}`)
	check(#unlocked == 1 and unlocked[1].level == 5, "Milestone level 5 must unlock on multi-level-up")

	local b1 = LevelConfig.getBonusesForLevel(1)
	check(approxEqual(b1.luckBonus, 0) and approxEqual(b1.sellBonus, 0) and approxEqual(b1.rollDiscount, 0) and approxEqual(b1.wallIncomeBonus, 0), "Level 1 has zero perks")

	local b5 = LevelConfig.getBonusesForLevel(5)
	check(approxEqual(b5.sellBonus, 0.02), "Level 5 sellBonus == 0.02")

	local b10 = LevelConfig.getBonusesForLevel(10)
	check(approxEqual(b10.sellBonus, 0.02) and approxEqual(b10.luckBonus, 0.01), "Level 10 cumulative perks")

	local b20 = LevelConfig.getBonusesForLevel(20)
	check(approxEqual(b20.luckBonus, 0.025) and approxEqual(b20.rollDiscount, 0.02), "Level 20 cumulative perks")

	local b50 = LevelConfig.getBonusesForLevel(50)
	check(
		approxEqual(b50.luckBonus, 0.05)
			and approxEqual(b50.sellBonus, 0.05)
			and approxEqual(b50.rollDiscount, 0.05)
			and approxEqual(b50.wallIncomeBonus, 0.05),
		"Level 50 cumulative perks"
	)

	local b100 = LevelConfig.getBonusesForLevel(100)
	check(
		approxEqual(b100.luckBonus, 0.08)
			and approxEqual(b100.sellBonus, 0.10)
			and approxEqual(b100.rollDiscount, 0.05)
			and approxEqual(b100.wallIncomeBonus, 0.05),
		"Level 100 cumulative perks"
	)

	check(LevelConfig.getNextMilestone(100) == nil, "No next milestone after level 100")
	check(LevelConfig.getTicketXpGain("Mythic") == 1010, "Mythic ticket XP gain == 1010")
end

-- 2. ShopConfig: restock interval, ticket anti-arbitrage pricing, no low-tier tickets, 100 restock simulations
do
	check(ShopConfig.RESTOCK_INTERVAL_SECONDS == 7980, "RESTOCK_INTERVAL_SECONDS must be 7980 (2h 13m)")

	local ticketRarities: { [string]: boolean } = {}
	for _, itemId in ShopConfig.ITEM_ORDER do
		local spec = ShopConfig.getItem(itemId)
		check(spec ~= nil, `Spec exists for {itemId}`)
		if spec and spec.kind == "Ticket" then
			local target = spec.targetRarity :: string
			ticketRarities[target] = true
			check(
				target == "Epic" or target == "Legendary" or target == "Mythic",
				`Only Epic/Legendary/Mythic tickets allowed, found {target}`
			)
			local raritySpec = EconomyConfig.RARITIES[target]
			check(raritySpec ~= nil, `EconomyConfig rarity exists for {target}`)
			if raritySpec then
				local avgSell = (raritySpec.minSellPrice + raritySpec.maxSellPrice) / 2
				check(
					spec.price > avgSell,
					`Ticket {spec.id} price ({spec.price}) must exceed {target} avg sell price ({avgSell})`
				)
			end
		end
	end
	check(
		not ticketRarities.Common and not ticketRarities.Uncommon and not ticketRarities.Rare,
		"No Common/Uncommon/Rare tickets in ShopConfig"
	)

	for seed = 1, 100 do
		local offers = ShopConfig.generateRestockOffers(Random.new(seed))
		check(#offers >= ShopConfig.MIN_OFFERS_PER_RESTOCK, `Restock seed {seed} has >= MIN_OFFERS_PER_RESTOCK`)
		for _, offer in offers do
			local spec = ShopConfig.getItem(offer.itemId)
			check(spec ~= nil, `Offer {offer.itemId} has spec`)
			if spec then
				check(
					offer.stock >= spec.minStock and offer.stock <= spec.maxStock and offer.stock == offer.maxStock,
					`Offer {offer.itemId} stock {offer.stock} within [{spec.minStock}..{spec.maxStock}]`
				)
				check(offer.price == spec.price, `Offer {offer.itemId} price matches spec`)
			end
		end
	end
end

-- 3. ShopService.applyBuffToList: extend equal, upgrade stronger, reject weaker, coexist distinct kinds
do
	local now = 1_700_000_000
	local luck1 = ShopConfig.getItem("tea_luck_1") :: ShopConfig.ShopItemSpec
	local luck2 = ShopConfig.getItem("tea_luck_2") :: ShopConfig.ShopItemSpec
	local sell1 = ShopConfig.getItem("tea_sell_1") :: ShopConfig.ShopItemSpec

	local ok1, list1, err1 = ShopService.applyBuffToList({}, luck1, now)
	check(ok1 and err1 == nil and #list1 == 1, "Initial luck1 buff applied")
	check(list1[1].expiresAt == now + 300 and approxEqual(list1[1].value, 0.5), "Initial luck1 expiresAt & value")

	local okEq, listEq, errEq = ShopService.applyBuffToList(list1, luck1, now + 60)
	check(okEq and errEq == nil and #listEq == 1, "Equal luck1 extends without stacking count")
	check(listEq[1].expiresAt == now + 600 and approxEqual(listEq[1].value, 0.5), "Equal luck1 extends duration & keeps 0.5 value")

	local okCap, listCap, _ = ShopService.applyBuffToList(
		{ { itemId = "tea_luck_1", effectKind = "luck", value = 0.5, expiresAt = now + 1700 } },
		luck1,
		now
	)
	check(okCap and listCap[1].expiresAt == now + ShopConfig.MAX_BUFF_EXTENSION_SECONDS, "Extension respects MAX_BUFF_EXTENSION_SECONDS cap")

	local okUp, listUp, errUp = ShopService.applyBuffToList(list1, luck2, now + 10)
	check(okUp and errUp == nil and #listUp == 1, "Stronger luck2 upgrades luck1")
	check(listUp[1].itemId == "tea_luck_2" and approxEqual(listUp[1].value, 1.0), "Upgraded entry holds luck2 value")

	local okWeak, listWeak, errWeak = ShopService.applyBuffToList(listUp, luck1, now + 20)
	check(not okWeak and errWeak == "StrongerBuffActive", "Weaker luck1 rejected with StrongerBuffActive")
	check(#listWeak == 1 and listWeak[1].itemId == "tea_luck_2", "Rejected weaker buff preserves listUp")

	local okCo, listCo, errCo = ShopService.applyBuffToList(listUp, sell1, now + 20)
	check(okCo and errCo == nil and #listCo == 2, "Distinct effectKind sell1 coexists with luck2")
end

-- 4. EconomyService.getCombinedModifiers: Level + Preserve + Tea Shop stacking & discount floor
do
	local now = 1_700_000_000
	local mockProfile: ProfileSnapshot = {
		dataVersion = 2,
		drive=DriveProgress.clean(nil),
		luckInfo={},
		balance = 50_000,
		xp = 100,
		level = 50,
		plates = {},
		garageRackPlacements = {},
		wallPlacements = {},
		upgrades = { multiRoll = 1, autoRoll = 1, autoSell = 1 },
		unlocks = { autoRoll = false, autoSell = false },
		automation = { selectedRollCount = 1, autoSellEnabled = false, autoSellRarities = {} },
		achievements = {},
		stats = {
			totalRolled = 0,
			totalEarned = 0,
			totalSpent = 0,
			totalSold = 0,
			createdAt = now,
			lastLoginAt = now,
		},
		cellarBuffs = {
			activeId = "compote", -- -20% rollCost (0.8), 0.8 autoRollSpeed
			expiresAt = now + 120,
			cooldowns = {},
		},
		basementCrates = {},
		shopInventory = {},
		activeShopBuffs = {
			{ itemId = "tea_luck_2", effectKind = "luck", value = 1.0, expiresAt = now + 120 },
			{ itemId = "tea_sell_1", effectKind = "sell", value = 0.25, expiresAt = now + 120 },
			{ itemId = "tea_discount_2", effectKind = "rollDiscount", value = 0.30, expiresAt = now + 120 },
			{ itemId = "tea_speed_2", effectKind = "autoRollSpeed", value = 0.35, expiresAt = now + 120 },
		},
	}

	local mods = EconomyService.getCombinedModifiers(mockProfile, now)
	-- Level 50: luckBonus=0.05, sellBonus=0.05, rollDiscount=0.05, wallIncomeBonus=0.05
	local night=if Basement.isNightHour(((now+10800)%86400)/3600) then Basement.NIGHT_LUCK_MULTIPLIER else 1
	local season=Calendar.season(now)
	local expected=(2.05+Calendar.seasons[season].luck)*night
	check(approxEqual(mods.rareLuckMultiplier,expected), "Combined tea, level, season and night mismatch")
	check(approxEqual(mods.sellBonusMultiplier, 0.30), `Combined sellBonus expected 0.30, got {mods.sellBonusMultiplier}`)
	check(approxEqual(mods.rollCostMultiplier, (1 - 0.05 - 0.30) * 0.8), `Combined rollCostMultiplier mismatch: {mods.rollCostMultiplier}`)
	check(approxEqual(mods.autoRollSpeedMultiplier, (1 - 0.35) * 0.8), `Combined autoRollSpeedMultiplier mismatch: {mods.autoRollSpeedMultiplier}`)
	check(approxEqual(mods.wallIncomeMultiplier, 1.05), `Combined wallIncomeMultiplier mismatch: {mods.wallIncomeMultiplier}`)

	-- Verify rollCostMultiplier >= 0.35 safety floor when stacking max discount sources
	mockProfile.level = 100
	mockProfile.cellarBuffs.activeId = "compote"
	local flooredMods = EconomyService.getCombinedModifiers(mockProfile, now)
	check(flooredMods.rollCostMultiplier >= 0.35, `rollCostMultiplier floor check: {flooredMods.rollCostMultiplier}`)
end

-- 5. LeaderboardService.computeCollectionScore across garage + crates
do
	local now = 1_700_000_000
	local profile: ProfileSnapshot = {
		dataVersion = 2,
		drive=DriveProgress.clean(nil),
		luckInfo={},
		balance = 0,
		xp = 0,
		level = 1,
		plates = {
			{ id = "1", letters = "ААА", digits = "001", region = "77", rarity = "Common", rolledAt = now }, -- +1
			{ id = "2", letters = "АМР", digits = "001", region = "77", rarity = "Epic", rolledAt = now }, -- +60
		},
		garageRackPlacements = {},
		wallPlacements = {},
		upgrades = { multiRoll = 1, autoRoll = 0, autoSell = 0 },
		unlocks = { autoRoll = false, autoSell = false },
		automation = { selectedRollCount = 1, autoSellEnabled = false, autoSellRarities = {} },
		achievements = {},
		stats = {
			totalRolled = 2,
			totalEarned = 0,
			totalSpent = 0,
			totalSold = 0,
			createdAt = now,
			lastLoginAt = now,
		},
		cellarBuffs = { activeId = nil, expiresAt = 0, cooldowns = {} },
		basementCrates = {
			["1"] = {
				rule = { kind = "Any", value = "" },
				plates = {
					{ id = "3", letters = "АМР", digits = "097", region = "97", rarity = "Mythic", rolledAt = now }, -- +1200
					{ id = "4", letters = "ВТК", digits = "777", region = "77", rarity = "Rare", rolledAt = now }, -- +15
				},
			},
			["2"] = {
				rule = { kind = "Any", value = "" },
				plates = {
					{ id = "5", letters = "КРА", digits = "177", region = "177", rarity = "Legendary", rolledAt = now }, -- +250
				},
			},
		},
		shopInventory = {},
		activeShopBuffs = {},
	}
	local score = LeaderboardService.computeCollectionScore(profile)
	check(score == 1 + 60 + 1200 + 15 + 250, `Collection score expected 1526, got {score}`)
end

print(`[VerifyStage2Economy] TOTAL PASSED={passed} FAILED={failed}`)
assert(failed == 0, `VerifyStage2Economy failed with {failed} assertion(s)`)
