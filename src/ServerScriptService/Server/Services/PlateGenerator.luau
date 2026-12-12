--!strict
--[[
	PlateGenerator: Server-only Russian license plate generator.
	Rolls a target rarity from EconomyConfig weights (with cellar/night luck multipliers),
	synthesizes a matching combination using PlateRarityConfig rules, and verifies that
	PlateEvaluator.evaluate(letters, digits, region).rarity == targetRarity.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")
local PlatesFolder = Shared:WaitForChild("Plates")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)
local PlateConfig = require(ConfigFolder:WaitForChild("PlateConfig") :: ModuleScript)
local PlateRarityConfig = require(ConfigFolder:WaitForChild("PlateRarityConfig") :: ModuleScript)
local PlateEvaluator = require(PlatesFolder:WaitForChild("PlateEvaluator") :: ModuleScript)
local PlateFormatter = require(PlatesFolder:WaitForChild("PlateFormatter") :: ModuleScript)

export type PlateRecord = GameTypes.PlateRecord
export type RarityId = GameTypes.RarityId

type RegionMatchEntry = {
	code: string,
	digits: string,
}

local Progression=require(ConfigFolder.ClubProgression)
local PlateGenerator = {}

local rng = Random.new()

local TOTAL_RARITY_WEIGHT = 0
for _, rarityId in EconomyConfig.RARITY_ORDER do
	local spec = EconomyConfig.RARITIES[rarityId]
	if spec then
		TOTAL_RARITY_WEIGHT += spec.weight
	end
end

local TOTAL_REGION_WEIGHT = 0
local REGION_MATCH_POOL: { RegionMatchEntry } = {}
local TRIPLE_DIGIT_REGION_POOL: { RegionMatchEntry } = {}
local NON_TRIPLE_REGION_MATCH_POOL: { RegionMatchEntry } = {}
local UNCOMMON_REGION_MATCH_POOL: { RegionMatchEntry } = {}

for _, reg in PlateConfig.REGIONS do
	TOTAL_REGION_WEIGHT += reg.weight
	local regNum = tonumber(reg.code)
	if regNum and regNum >= PlateConfig.MIN_DIGITS and regNum <= PlateConfig.MAX_DIGITS then
		local digitsStr = string.format("%03d", regNum)
		local entry: RegionMatchEntry = { code = reg.code, digits = digitsStr }
		table.insert(REGION_MATCH_POOL, entry)
		if PlateRarityConfig.isTripleDigits(digitsStr) then
			table.insert(TRIPLE_DIGIT_REGION_POOL, entry)
		else
			table.insert(NON_TRIPLE_REGION_MATCH_POOL, entry)
			if not PlateRarityConfig.isFirstTen(digitsStr) then
				table.insert(UNCOMMON_REGION_MATCH_POOL, entry)
			end
		end
	end
end

local MAX_PATTERN_ATTEMPTS = 24

local function randomFromList<T>(list: { T }): T
	return list[rng:NextInteger(1, #list)]
end

local function randomLetter(): string
	return randomFromList(PlateConfig.ALLOWED_LETTERS)
end

local function randomTripleLetters(): string
	local a = randomLetter()
	return a .. a .. a
end

local function randomOrdinaryLetters(): string
	for _ = 1, 32 do
		local l1 = randomLetter()
		local l2 = randomLetter()
		local l3 = randomLetter()
		if not (l1 == l2 and l2 == l3) then
			local candidate = l1 .. l2 .. l3
			if not PlateRarityConfig.EXCLUDED_ORDINARY_SERIES[candidate] then
				return candidate
			end
		end
	end
	return "ВРК"
end

local function pickRegionCode(avoidMatchDigits: string?, avoidRegionSet: { [string]: boolean }?): string
	for _ = 1, 24 do
		local roll = rng:NextNumber(0, TOTAL_REGION_WEIGHT)
		local accum = 0
		local chosen = PlateConfig.REGIONS[1].code
		for _, reg in PlateConfig.REGIONS do
			accum += reg.weight
			if roll <= accum then
				chosen = reg.code
				break
			end
		end

		local matchBad = avoidMatchDigits ~= nil and PlateRarityConfig.isRegionMatch(avoidMatchDigits, chosen)
		local setBad = avoidRegionSet ~= nil and avoidRegionSet[chosen] == true
		if not matchBad and not setBad then
			return chosen
		end
	end

	for _, reg in PlateConfig.REGIONS do
		local matchBad = avoidMatchDigits ~= nil and PlateRarityConfig.isRegionMatch(avoidMatchDigits, reg.code)
		local setBad = avoidRegionSet ~= nil and avoidRegionSet[reg.code] == true
		if not matchBad and not setBad then
			return reg.code
		end
	end
	return PlateConfig.REGIONS[1].code
end

local function randomMirrorDigits(): string
	for _ = 1, 24 do
		local a = rng:NextInteger(0, 9)
		local b = rng:NextInteger(0, 9)
		if a ~= b then
			return `{a}{b}{a}`
		end
	end
	return "505"
end

local function randomCommonDigits(avoidRegion: string?): string
	for _ = 1, 64 do
		local num = rng:NextInteger(10, 998)
		local digits = string.format("%03d", num)
		if
			not PlateRarityConfig.isTripleDigits(digits)
			and not PlateRarityConfig.isFirstTen(digits)
			and not PlateRarityConfig.isRoundHundreds(digits)
			and not PlateRarityConfig.isMirror(digits)
			and not PlateRarityConfig.isSequence(digits)
			and not PlateRarityConfig.isRegionMatch(digits, avoidRegion)
		then
			return digits
		end
	end
	return "418"
end

local function randomRareTripleLetterDigits(avoidRegion: string?): string
	-- Rare allows any digits except TRIPLE_DIGITS, FIRST_TEN, HUNDREDS, "000", or regionMatch
	for _ = 1, 48 do
		local num = rng:NextInteger(10, 998)
		local digits = string.format("%03d", num)
		if
			not PlateRarityConfig.isTripleDigits(digits)
			and not PlateRarityConfig.isFirstTen(digits)
			and not PlateRarityConfig.isRoundHundreds(digits)
			and not PlateRarityConfig.isRegionMatch(digits, avoidRegion)
		then
			return digits
		end
	end
	return "418"
end

local function buildCandidateForRarity(targetRarity: RarityId): (string, string, string)
	if targetRarity == "Mythic" then
		if PlateRarityConfig.ALLOW_TRIPLE_ZERO and rng:NextInteger(1, 8) == 1 then
			local letters = if rng:NextInteger(1, 2) == 1
				then randomTripleLetters()
				else randomFromList(PlateRarityConfig.ACTIVE_SPECIAL_SERIES_LIST)
			return letters, "000", pickRegionCode()
		end

		if #TRIPLE_DIGIT_REGION_POOL > 0 and rng:NextInteger(1, 3) == 1 then
			local entry = randomFromList(TRIPLE_DIGIT_REGION_POOL)
			return randomTripleLetters(), entry.digits, entry.code
		end

		local series = randomFromList(PlateRarityConfig.ACTIVE_SPECIAL_SERIES_LIST)
		local nativeRegions = PlateRarityConfig.getSpecialSeriesNativeRegions(series)
		local nativeRegion = if nativeRegions and #nativeRegions > 0
			then randomFromList(nativeRegions)
			else "77"
		local nativeNum = tonumber(nativeRegion)
		if rng:NextInteger(1, 2) == 1 or not nativeNum then
			return series, randomFromList(PlateRarityConfig.TOP_DIGITS_LIST), nativeRegion
		else
			return series, string.format("%03d", nativeNum), nativeRegion
		end
	elseif targetRarity == "Legendary" then
		local variant = rng:NextInteger(1, 3)
		if variant == 1 then
			local digits = randomFromList(PlateRarityConfig.TRIPLE_DIGITS_LIST)
			return randomTripleLetters(), digits, pickRegionCode(digits)
		elseif variant == 2 and #NON_TRIPLE_REGION_MATCH_POOL > 0 then
			local entry = randomFromList(NON_TRIPLE_REGION_MATCH_POOL)
			return randomTripleLetters(), entry.digits, entry.code
		else
			local series = randomFromList(PlateRarityConfig.ACTIVE_SPECIAL_SERIES_LIST)
			local nativeSet = PlateRarityConfig.ACTIVE_SPECIAL_REGION_SETS[series]
			local sub = rng:NextInteger(1, 4)
			if sub == 1 then
				-- Non-native region + TRIPLE_DIGITS / FIRST_TEN / HUNDREDS
				local bucket = rng:NextInteger(1, 3)
				local digits = if bucket == 1
					then randomFromList(PlateRarityConfig.TRIPLE_DIGITS_LIST)
					elseif bucket == 2 then randomFromList(PlateRarityConfig.FIRST_TEN_LIST)
					else randomFromList(PlateRarityConfig.HUNDREDS_LIST)
				return series, digits, pickRegionCode(nil, nativeSet)
			elseif sub == 2 and #REGION_MATCH_POOL > 0 then
				-- Non-native region + isRegionMatch
				local region = pickRegionCode(nil, nativeSet)
				local regNum = tonumber(region) or 199
				return series, string.format("%03d", regNum), region
			else
				-- Native region + HUNDREDS or non-TOP TRIPLE_DIGITS/FIRST_TEN (and no regionMatch)
				local nativeRegions = PlateRarityConfig.getSpecialSeriesNativeRegions(series)
				local nativeRegion = if nativeRegions and #nativeRegions > 0
					then randomFromList(nativeRegions)
					else "77"
				local kind = rng:NextInteger(1, 3)
				local digits = if kind == 1
					then randomFromList(PlateRarityConfig.HUNDREDS_LIST)
					elseif kind == 2 then randomFromList(PlateRarityConfig.FIRST_TEN_LIST)
					else randomFromList(PlateRarityConfig.TRIPLE_DIGITS_LIST)
				if PlateRarityConfig.isTopDigits(digits) or PlateRarityConfig.isRegionMatch(digits, nativeRegion) then
					digits = "500"
				end
				return series, digits, nativeRegion
			end
		end
	elseif targetRarity == "Epic" then
		local variant = rng:NextInteger(1, 4)
		if variant == 1 then
			local series = randomFromList(PlateRarityConfig.ACTIVE_SPECIAL_SERIES_LIST)
			local region = pickRegionCode()
			local digits = randomRareTripleLetterDigits(region)
			return series, digits, region
		elseif variant == 2 then
			local digits = if rng:NextInteger(1, 2) == 1
				then randomFromList(PlateRarityConfig.FIRST_TEN_LIST)
				else randomFromList(PlateRarityConfig.HUNDREDS_LIST)
			return randomTripleLetters(), digits, pickRegionCode(digits)
		elseif variant == 3 and #TRIPLE_DIGIT_REGION_POOL > 0 then
			local entry = randomFromList(TRIPLE_DIGIT_REGION_POOL)
			return randomOrdinaryLetters(), entry.digits, entry.code
		else
			local folk = randomFromList(PlateRarityConfig.FOLK_SERIES_LIST)
			local mode = rng:NextInteger(1, 3)
			if mode == 1 then
				return folk, randomFromList(PlateRarityConfig.TRIPLE_DIGITS_LIST), pickRegionCode()
			elseif mode == 2 then
				return folk, randomFromList(PlateRarityConfig.FIRST_TEN_LIST), pickRegionCode()
			else
				local entry = randomFromList(REGION_MATCH_POOL)
				return folk, entry.digits, entry.code
			end
		end
	elseif targetRarity == "Rare" then
		local variant = rng:NextInteger(1, 4)
		if variant == 1 then
			local region = pickRegionCode()
			return randomTripleLetters(), randomRareTripleLetterDigits(region), region
		elseif variant == 2 then
			local digits = randomFromList(PlateRarityConfig.TRIPLE_DIGITS_LIST)
			return randomOrdinaryLetters(), digits, pickRegionCode(digits)
		elseif variant == 3 then
			return randomOrdinaryLetters(), randomFromList(PlateRarityConfig.FIRST_TEN_LIST), pickRegionCode()
		else
			local folk = randomFromList(PlateRarityConfig.FOLK_SERIES_LIST)
			local region = pickRegionCode()
			return folk, randomRareTripleLetterDigits(region), region
		end
	elseif targetRarity == "Uncommon" then
		local variant = rng:NextInteger(1, 4)
		if variant == 1 then
			return randomOrdinaryLetters(), randomMirrorDigits(), pickRegionCode()
		elseif variant == 2 then
			return randomOrdinaryLetters(), randomFromList(PlateRarityConfig.SEQUENCES_LIST), pickRegionCode()
		elseif variant == 3 then
			return randomOrdinaryLetters(), randomFromList(PlateRarityConfig.HUNDREDS_LIST), pickRegionCode()
		else
			local entry = randomFromList(UNCOMMON_REGION_MATCH_POOL)
			return randomOrdinaryLetters(), entry.digits, entry.code
		end
	else
		local region = pickRegionCode()
		return randomOrdinaryLetters(), randomCommonDigits(region), region
	end
end

local FALLBACK_PLATES: { [RarityId]: { letters: string, digits: string, region: string } } = {
	Common = { letters = "ВРК", digits = "418", region = "77" },
	Uncommon = { letters = "АМН", digits = "300", region = "77" },
	Rare = { letters = "КСТ", digits = "777", region = "77" },
	Epic = { letters = "ВМР", digits = "418", region = "77" },
	Legendary = { letters = "ААА", digits = "777", region = "77" },
	Mythic = { letters = "ААА", digits = "777", region = "777" },
}

--- Picks a target rarity tier based on configured drop weights and optional basement luck multipliers.
function PlateGenerator.rollRarity(rareMultiplier: number?, eliteMultiplier: number?): RarityId
	local rareMult = if typeof(rareMultiplier) == "number" and rareMultiplier > 0 then rareMultiplier else 1.0
	local eliteMult = if typeof(eliteMultiplier) == "number" and eliteMultiplier > 0 then eliteMultiplier else 1.0

	if rareMult == 1.0 and eliteMult == 1.0 then
		local roll = rng:NextNumber(0, TOTAL_RARITY_WEIGHT)
		local accum = 0
		for _, rarityId in EconomyConfig.RARITY_ORDER do
			local spec = EconomyConfig.RARITIES[rarityId]
			if spec then
				accum += spec.weight
				if roll <= accum then
					return rarityId :: RarityId
				end
			end
		end
		return "Common"
	end

	local scaledWeights: { { id: string, weight: number } } = {}
	local totalWeight = 0
	for _, rarityId in EconomyConfig.RARITY_ORDER do
		local spec = EconomyConfig.RARITIES[rarityId]
		if spec then
			local w = spec.weight
			if rarityId == "Rare" then
				w *= rareMult
			elseif rarityId == "Epic" or rarityId == "Legendary" or rarityId == "Mythic" then
				w *= eliteMult
			end
			totalWeight += w
			table.insert(scaledWeights, { id = rarityId, weight = w })
		end
	end

	local roll = rng:NextNumber(0, totalWeight)
	local accum = 0
	for _, entry in scaledWeights do
		accum += entry.weight
		if roll <= accum then
			return entry.id :: RarityId
		end
	end
	return "Common"
end

--- Generates a valid Russian PlateRecord targeting an explicit `targetRarity` tier.
function PlateGenerator.generateForRarity(
	plateId: string,
	rolledAt: number,
	targetRarity: RarityId
): PlateRecord
	local finalLetters = ""
	local finalDigits = ""
	local finalRegion = ""
	local matched = false

	for _ = 1, MAX_PATTERN_ATTEMPTS do
		local letters, digits, region = buildCandidateForRarity(targetRarity)
		if PlateFormatter.isValidPlateParts(letters, digits, region) then
			local eval = PlateEvaluator.evaluate(letters, digits, region)
			if eval.rarity == targetRarity then
				finalLetters = letters
				finalDigits = digits
				finalRegion = region
				matched = true
				break
			end
		end
	end

	if not matched then
		local fb = FALLBACK_PLATES[targetRarity] or FALLBACK_PLATES.Common
		finalLetters = fb.letters
		finalDigits = fb.digits
		finalRegion = fb.region
	end

	local verifiedEval = PlateEvaluator.evaluate(finalLetters, finalDigits, finalRegion)
	local priceVariance = math.round(rng:NextNumber(0, EconomyConfig.PRICE_VARIANCE_MAX) * 10000) / 10000
	return {
		id = plateId,
		text = PlateFormatter.formatMain(finalLetters, finalDigits),
		letters = finalLetters,
		digits = finalDigits,
		region = finalRegion,
		rarity = verifiedEval.rarity,
		luck=Progression.plateLuck[verifiedEval.rarity],
		priceVariance = priceVariance,
		rolledAt = rolledAt,
		locked = false,
		placement = nil,
	}
end

--- Generates a single valid Russian PlateRecord with server-verified rarity.
function PlateGenerator.generateOne(
	plateId: string,
	rolledAt: number,
	rareMultiplier: number?,
	eliteMultiplier: number?
): PlateRecord
	local targetRarity = PlateGenerator.rollRarity(rareMultiplier, eliteMultiplier)
	return PlateGenerator.generateForRarity(plateId, rolledAt, targetRarity)
end

--- Generates `count` independent PlateRecords starting from sequence `startSeq`.
--- Returns (records, nextSeqAfterBatch).
function PlateGenerator.generateBatch(
	startSeq: number,
	count: number,
	rolledAt: number,
	rareMultiplier: number?,
	eliteMultiplier: number?
): ({ PlateRecord }, number)
	local records: { PlateRecord } = {}
	local seq = startSeq
	for _ = 1, count do
		local plateId = `p_{seq}`
		seq += 1
		table.insert(records, PlateGenerator.generateOne(plateId, rolledAt, rareMultiplier, eliteMultiplier))
	end
	return records, seq
end

return PlateGenerator
