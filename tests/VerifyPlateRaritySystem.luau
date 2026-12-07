--!strict
--[[
	VerifyPlateRaritySystem: Standalone verification test suite for the Russian
	license plate rarity evaluator, generator, config rules, event exclusions,
	and economy safety invariants.
	Can be executed directly inside Roblox Studio (Command Bar / MCP execute_luau).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ConfigFolder = Shared:WaitForChild("Config")
local PlatesFolder = Shared:WaitForChild("Plates")

local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)
local PlateConfig = require(ConfigFolder:WaitForChild("PlateConfig") :: ModuleScript)
local PlateRarityConfig = require(ConfigFolder:WaitForChild("PlateRarityConfig") :: ModuleScript)
local PlateEvaluator = require(PlatesFolder:WaitForChild("PlateEvaluator") :: ModuleScript)
local PlateFormatter = require(PlatesFolder:WaitForChild("PlateFormatter") :: ModuleScript)

local ServerFolder = ServerScriptService:WaitForChild("Server")
local ServicesFolder = ServerFolder:WaitForChild("Services")
local PlateGenerator = require(ServicesFolder:WaitForChild("PlateGenerator") :: ModuleScript)

type TestCase = {
	letters: string,
	digits: string,
	region: string,
	expected: string,
	note: string,
}

local TEST_CASES: { TestCase } = {
	-- Mythic
	{ letters = "ААА", digits = "777", region = "777", expected = "Mythic", note = "Triple letters + triple digits + region match" },
	{ letters = "АМР", digits = "097", region = "97", expected = "Mythic", note = "Federal special АМР + native 97 + region match" },
	{ letters = "ЕКХ", digits = "777", region = "77", expected = "Mythic", note = "Federal special ЕКХ + native 77 + TOP_DIGITS 777" },
	{ letters = "КРА", digits = "095", region = "95", expected = "Mythic", note = "Regional special КРА + native 95 + region match" },
	{ letters = "АСК", digits = "001", region = "23", expected = "Mythic", note = "Regional special АСК + native 23 + TOP_DIGITS 001" },

	-- Legendary
	{ letters = "ААА", digits = "777", region = "77", expected = "Legendary", note = "Triple letters + triple digits (non-matching region)" },
	{ letters = "ААА", digits = "077", region = "77", expected = "Legendary", note = "Triple letters + region match" },
	{ letters = "АМР", digits = "777", region = "177", expected = "Legendary", note = "Special series + non-native region + TRIPLE_DIGITS" },
	{ letters = "АМР", digits = "500", region = "97", expected = "Legendary", note = "Special series + native region + HUNDREDS" },
	{ letters = "ЕКХ", digits = "005", region = "99", expected = "Legendary", note = "Special series + FIRST_TEN (non-TOP)" },
	{ letters = "КРА", digits = "177", region = "177", expected = "Legendary", note = "Special series + non-native region match" },

	-- Epic
	{ letters = "АМР", digits = "418", region = "77", expected = "Epic", note = "Special series + ordinary digits" },
	{ letters = "ЕКХ", digits = "101", region = "99", expected = "Epic", note = "Special series + mirror (non-matching region)" },
	{ letters = "ААА", digits = "005", region = "77", expected = "Epic", note = "Triple letters + FIRST_TEN" },
	{ letters = "МММ", digits = "400", region = "77", expected = "Epic", note = "Triple letters + HUNDREDS" },
	{ letters = "КМН", digits = "777", region = "777", expected = "Epic", note = "Ordinary letters + TRIPLE_DIGITS + region match" },
	{ letters = "ВОР", digits = "777", region = "77", expected = "Epic", note = "Folk series ВОР + TRIPLE_DIGITS" },
	{ letters = "ХАМ", digits = "001", region = "77", expected = "Epic", note = "Folk series ХАМ + FIRST_TEN" },
	{ letters = "ХАН", digits = "099", region = "99", expected = "Epic", note = "Folk series ХАН + region match" },

	-- Rare
	{ letters = "ААА", digits = "418", region = "77", expected = "Rare", note = "Triple letters + ordinary digits" },
	{ letters = "ААА", digits = "123", region = "77", expected = "Rare", note = "Triple letters + sequence digits" },
	{ letters = "ВТК", digits = "777", region = "77", expected = "Rare", note = "Ordinary letters + TRIPLE_DIGITS (no region match)" },
	{ letters = "ВТК", digits = "007", region = "77", expected = "Rare", note = "Ordinary letters + FIRST_TEN" },
	{ letters = "ВТК", digits = "002", region = "02", expected = "Rare", note = "Ordinary letters + FIRST_TEN takes precedence over regionMatch" },
	{ letters = "ВОР", digits = "418", region = "77", expected = "Rare", note = "Folk series ВОР + ordinary digits" },

	-- Uncommon
	{ letters = "АВК", digits = "101", region = "77", expected = "Uncommon", note = "Ordinary letters + MIRRORS (ABA, A!=B)" },
	{ letters = "АВК", digits = "252", region = "77", expected = "Uncommon", note = "Ordinary letters + MIRRORS 252" },
	{ letters = "АВК", digits = "123", region = "77", expected = "Uncommon", note = "Ordinary letters + SEQUENCES 123" },
	{ letters = "АВК", digits = "987", region = "77", expected = "Uncommon", note = "Ordinary letters + SEQUENCES 987" },
	{ letters = "АВК", digits = "300", region = "77", expected = "Uncommon", note = "Ordinary letters + HUNDREDS 300" },
	{ letters = "ЕРТ", digits = "178", region = "178", expected = "Uncommon", note = "Ordinary letters + isRegionMatch" },

	-- Common
	{ letters = "ВРК", digits = "418", region = "77", expected = "Common", note = "Ordinary letters + ordinary digits" },
	{ letters = "ААВ", digits = "112", region = "77", expected = "Common", note = "Double letters + double digits now strictly Common" },
	{ letters = "ВКМ", digits = "120", region = "77", expected = "Common", note = "Ordinary round-ten 120 now strictly Common" },
}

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

-- 1. Evaluate all explicit unit cases
for _, tc in TEST_CASES do
	check(
		PlateFormatter.isValidPlateParts(tc.letters, tc.digits, tc.region),
		`Valid plate parts for {tc.letters} {tc.digits} {tc.region}`
	)
	local actual = PlateEvaluator.evaluateRarity(tc.letters, tc.digits, tc.region)
	check(
		actual == tc.expected,
		`Expected {tc.expected} for {PlateFormatter.formatFull(tc.letters, tc.digits, tc.region)} ({tc.note}), got {actual}`
	)
end

-- 2. Verify predicate helpers directly
check(PlateRarityConfig.isTripleLetters("ААА") == true, "isTripleLetters(ААА)")
check(PlateRarityConfig.isTripleLetters("ААВ") == false, "isTripleLetters(ААВ)")
check(PlateRarityConfig.isMirror("101") == true, "isMirror(101)")
check(PlateRarityConfig.isMirror("808") == true, "isMirror(808)")
check(PlateRarityConfig.isMirror("111") == false, "isMirror(111) must be false when A==B")
check(PlateRarityConfig.isMirror("000") == false, "isMirror(000) must be false")
check(PlateRarityConfig.isSequence("123") == true, "isSequence(123)")
check(PlateRarityConfig.isSequence("987") == true, "isSequence(987)")
check(PlateRarityConfig.isRegionMatch("077", "77") == true, "isRegionMatch(077, 77)")
check(PlateRarityConfig.isRegionMatch("095", "95") == true, "isRegionMatch(095, 95)")
check(PlateRarityConfig.isRegionMatch("178", "178") == true, "isRegionMatch(178, 178)")
check(PlateRarityConfig.isRegionMatch("777", "77") == false, "isRegionMatch(777, 77) false")

-- 3. Verify deferred event special series are NOT active in the drop pool
check(PlateRarityConfig.ENABLE_EVENT_SPECIAL_SERIES == false, "Event series must be disabled")
local eventSeriesNames = { "ОСА", "ОМР", "ОАА", "ОКО", "ОСК", "ОТТ" }
for _, series in eventSeriesNames do
	check(PlateRarityConfig.isEventSpecialSeries(series) == true, `{series} registered in EVENT_SPECIAL_SERIES`)
	check(PlateRarityConfig.isSpecialSeries(series) == false, `{series} must NOT be active in ACTIVE_SPECIAL_SERIES`)
	check(PlateRarityConfig.EXCLUDED_ORDINARY_SERIES[series] == true, `{series} must be excluded from ordinary letter picks`)
end
check(PlateConfig.REGION_BY_CODE["95"] ~= nil, "Region 95 must exist in PlateConfig.REGIONS")
check(PlateConfig.REGION_BY_CODE["05"] ~= nil, "Region 05 must exist in PlateConfig.REGIONS")

-- 4. Verify auto-sell protection and economy weights / bounds / smart pricing
check(EconomyConfig.ROLL_COST == 1000, `ROLL_COST must be 1000, got {EconomyConfig.ROLL_COST}`)
check(EconomyConfig.STARTING_BALANCE == 5000, `STARTING_BALANCE must be 5000, got {EconomyConfig.STARTING_BALANCE}`)
check(EconomyConfig.BASE_GARAGE_INCOME_PER_SECOND == 5, "BASE_GARAGE_INCOME_PER_SECOND kept at 5")

local totalWeight = 0
local prevMax = 0
for _, rId in EconomyConfig.RARITY_ORDER do
	local spec = EconomyConfig.RARITIES[rId]
	check(spec ~= nil, `{rId} exists in EconomyConfig.RARITIES`)
	if spec then
		totalWeight += spec.weight
		check(spec.minSellPrice > prevMax, `{rId} minSellPrice ({spec.minSellPrice}) strictly exceeds previous tier max ({prevMax})`)
		check(spec.maxSellPrice > spec.minSellPrice, `{rId} max > min`)
		prevMax = spec.maxSellPrice
	end
end
check(math.abs(totalWeight - 100.0) < 1e-6, `Sum of weights must be 100.0, got {totalWeight}`)

check(EconomyConfig.RARITIES.Common.wallIncomePerSecond == 2, "Common wall income 2")
check(EconomyConfig.RARITIES.Uncommon.wallIncomePerSecond == 5, "Uncommon wall income 5")
check(EconomyConfig.RARITIES.Rare.wallIncomePerSecond == 15, "Rare wall income 15")
check(EconomyConfig.RARITIES.Epic.wallIncomePerSecond == 45, "Epic wall income 45")
check(EconomyConfig.RARITIES.Legendary.wallIncomePerSecond == 160, "Legendary wall income 160")
check(EconomyConfig.RARITIES.Mythic.wallIncomePerSecond == 500, "Mythic wall income 500")

-- Verify smart pricing monotonicity and strict [min, max] containment across all 6 tiers
for _, rId in EconomyConfig.RARITY_ORDER do
	local spec = EconomyConfig.RARITIES[rId]
	local pLow = EconomyConfig.getPlateBaseSellPrice(rId, "АВК", "418", "59", 0.0) :: number
	local pTopReg = EconomyConfig.getPlateBaseSellPrice(rId, "АВК", "418", "77", 0.0) :: number
	local pTopRegDigits = EconomyConfig.getPlateBaseSellPrice(rId, "АВК", "777", "77", 0.0) :: number
	local pFull = EconomyConfig.getPlateBaseSellPrice(rId, "ААА", "777", "777", 0.07) :: number
	check(pLow >= spec.minSellPrice and pLow <= spec.maxSellPrice, `{rId} pLow ({pLow}) within bounds`)
	check(pTopReg > pLow, `{rId} top region increases price ({pLow} -> {pTopReg})`)
	check(pTopRegDigits > pTopReg, `{rId} top digits increase price ({pTopReg} -> {pTopRegDigits})`)
	check(pFull >= pTopRegDigits and pFull <= spec.maxSellPrice, `{rId} full match high & bounded ({pFull})`)
end

local uncLow = EconomyConfig.getPlateBaseSellPrice("Uncommon", "АВК", "123", "59", 0.0) :: number
local uncHigh = EconomyConfig.getPlateBaseSellPrice("Uncommon", "ЕКР", "178", "178", 0.05) :: number
check(uncLow < EconomyConfig.ROLL_COST, `Base Uncommon ({uncLow}) should NOT cover 1000 roll cost`)
check(uncHigh >= EconomyConfig.ROLL_COST, `Top Uncommon with region match ({uncHigh}) can cover 1000 roll cost`)

for _, protectedId in { "Epic", "Legendary", "Mythic" } do
	local spec = EconomyConfig.RARITIES[protectedId]
	check(spec ~= nil, `{protectedId} exists in EconomyConfig.RARITIES`)
	check(spec and spec.autoSellAllowed == false, `{protectedId} must never allow autoSell`)
	for lvl = 0, EconomyConfig.MAX_AUTO_SELL_LEVEL do
		local lvlSpec = EconomyConfig.AUTO_SELL_LEVELS[lvl]
		check(lvlSpec ~= nil and lvlSpec.allowedRarities[protectedId] ~= true, `{protectedId} absent from AUTO_SELL_LEVELS[{lvl}]`)
	end
end

-- 5. Stress test PlateGenerator.generateForRarity across all 6 tiers (100 each = 600 plates)
local eventDropCount = 0
for _, rarityId in EconomyConfig.RARITY_ORDER do
	for idx = 1, 100 do
		local rec = PlateGenerator.generateForRarity(`test_{rarityId}_{idx}`, idx, rarityId :: any)
		check(PlateFormatter.isValidPlateParts(rec.letters, rec.digits, rec.region), `Generated valid parts for {rarityId}`)
		check(typeof(rec.priceVariance) == "number" and rec.priceVariance >= 0 and rec.priceVariance <= 0.07, `priceVariance in [0, 0.07]`)
		local price = EconomyConfig.getPlateBaseSellPrice(rec.rarity, rec.letters, rec.digits, rec.region, rec.priceVariance) :: number
		local spec = EconomyConfig.RARITIES[rec.rarity]
		check(price >= spec.minSellPrice and price <= spec.maxSellPrice, `Generated plate price {price} inside [{spec.minSellPrice}, {spec.maxSellPrice}]`)
		local eval = PlateEvaluator.evaluate(rec.letters, rec.digits, rec.region)
		check(
			eval.rarity == rarityId,
			`Generator/Evaluator mismatch for {rarityId}: got {eval.rarity} ({rec.letters} {rec.digits} {rec.region})`
		)
		check(rec.rarity == rarityId, `PlateRecord.rarity matches {rarityId}`)
		if PlateRarityConfig.isEventSpecialSeries(rec.letters) then
			eventDropCount += 1
		end
	end
end
check(eventDropCount == 0, `Event special series dropped during generation: {eventDropCount}`)

-- 6. Stress test random weighted roll batch (250 rolls)
local batch, nextSeq = PlateGenerator.generateBatch(1, 250, 1000, 1.0, 1.0)
check(#batch == 250 and nextSeq == 251, "generateBatch count and sequence integrity")
for _, rec in batch do
	local reEval = PlateEvaluator.evaluateRarity(rec.letters, rec.digits, rec.region)
	check(reEval == rec.rarity, `Batch plate {rec.id} matches evaluator ({rec.rarity} vs {reEval})`)
	check(not PlateRarityConfig.isEventSpecialSeries(rec.letters), `Batch plate {rec.id} is not event series`)
end

print(`[VerifyPlateRaritySystem] PASSED={passed}, FAILED={failed}`)
assert(failed == 0, `[VerifyPlateRaritySystem] {failed} checks failed!`)
