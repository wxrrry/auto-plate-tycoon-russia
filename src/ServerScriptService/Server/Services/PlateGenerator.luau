--!strict
--[[
	PlateGenerator: Server-only Russian civilian license plate generator.
	Selects target rarity by weighted probabilities from EconomyConfig, builds a
	valid civilian combination matching that rarity tier (excluding Stage 4 special
	series), and verifies the final result with PlateEvaluator.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")
local PlatesFolder = Shared:WaitForChild("Plates")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)
local PlateConfig = require(ConfigFolder:WaitForChild("PlateConfig") :: ModuleScript)
local PlateEvaluator = require(PlatesFolder:WaitForChild("PlateEvaluator") :: ModuleScript)
local PlateFormatter = require(PlatesFolder:WaitForChild("PlateFormatter") :: ModuleScript)

export type PlateRecord = GameTypes.PlateRecord
export type RarityId = GameTypes.RarityId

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
for _, reg in PlateConfig.REGIONS do
	TOTAL_REGION_WEIGHT += reg.weight
end

local SEQUENTIAL_LIST: { string } = {}
for seq, _ in PlateConfig.SEQUENTIAL_DIGITS do
	table.insert(SEQUENTIAL_LIST, seq)
end

local MAX_PATTERN_ATTEMPTS = 24

local function randomLetter(): string
	local letters = PlateConfig.ALLOWED_LETTERS
	return letters[rng:NextInteger(1, #letters)]
end

local function randomDistinctLetters(): string
	local l1 = randomLetter()
	local l2 = randomLetter()
	while l2 == l1 do
		l2 = randomLetter()
	end
	local l3 = randomLetter()
	while l3 == l1 or l3 == l2 do
		l3 = randomLetter()
	end
	return l1 .. l2 .. l3
end

local function randomPairLetters(): string
	local a = randomLetter()
	local b = randomLetter()
	while b == a do
		b = randomLetter()
	end
	local mode = rng:NextInteger(1, 3)
	if mode == 1 then
		return a .. a .. b
	elseif mode == 2 then
		return b .. a .. a
	else
		return a .. b .. a
	end
end

local function randomTripleLetters(): string
	local a = randomLetter()
	return a .. a .. a
end

local function pickValidLetters(generatorFn: () -> string): string
	for _ = 1, 16 do
		local candidate = generatorFn()
		if not PlateConfig.EXCLUDED_SPECIAL_SERIES[candidate] then
			return candidate
		end
	end
	return "АВК"
end

local function pickRegionCode(): string
	local roll = rng:NextNumber(0, TOTAL_REGION_WEIGHT)
	local accum = 0
	for _, reg in PlateConfig.REGIONS do
		accum += reg.weight
		if roll <= accum then
			return reg.code
		end
	end
	return PlateConfig.REGIONS[1].code
end

local function formatDigits(num: number): string
	return string.format("%03d", num)
end

local function buildCandidateForRarity(targetRarity: RarityId): (string, string, string)
	local region = pickRegionCode()

	if targetRarity == "Legendary" then
		local variant = rng:NextInteger(1, 3)
		if variant == 1 then
			local d = rng:NextInteger(1, 9)
			return pickValidLetters(randomTripleLetters), `{d}{d}{d}`, region
		elseif variant == 2 then
			local iconic = if rng:NextInteger(1, 2) == 1 then "001" else "007"
			return pickValidLetters(randomTripleLetters), iconic, region
		else
			local d = rng:NextInteger(1, 9)
			local a = randomLetter()
			local b = randomLetter()
			while b == a do
				b = randomLetter()
			end
			local letters = if rng:NextInteger(1, 2) == 1 then (a .. b .. a) else (b .. a .. a)
			if PlateConfig.EXCLUDED_SPECIAL_SERIES[letters] then
				letters = "АКА"
			end
			return letters, `{d}{d}{d}`, region
		end
	elseif targetRarity == "Epic" then
		local variant = rng:NextInteger(1, 3)
		if variant == 1 then
			local d = rng:NextInteger(1, 9)
			return pickValidLetters(randomDistinctLetters), `{d}{d}{d}`, region
		elseif variant == 2 then
			-- 3 identical letters with ordinary non-triple/non-iconic digits
			local d1 = rng:NextInteger(1, 9)
			local d2 = rng:NextInteger(0, 9)
			local d3 = rng:NextInteger(1, 9)
			while d1 == d2 and d2 == d3 do
				d2 = rng:NextInteger(0, 9)
			end
			return pickValidLetters(randomTripleLetters), `{d1}{d2}{d3}`, region
		else
			local low = rng:NextInteger(1, 9)
			return pickValidLetters(randomPairLetters), formatDigits(low), region
		end
	elseif targetRarity == "Rare" then
		local variant = rng:NextInteger(1, 4)
		if variant == 1 then
			local a = rng:NextInteger(1, 9)
			local b = rng:NextInteger(0, 9)
			while b == a do
				b = rng:NextInteger(0, 9)
			end
			local letters = if rng:NextInteger(1, 2) == 1
				then pickValidLetters(randomDistinctLetters)
				else pickValidLetters(randomPairLetters)
			return letters, `{a}{b}{a}`, region
		elseif variant == 2 then
			local seq = SEQUENTIAL_LIST[rng:NextInteger(1, #SEQUENTIAL_LIST)]
			local letters = if rng:NextInteger(1, 2) == 1
				then pickValidLetters(randomDistinctLetters)
				else pickValidLetters(randomPairLetters)
			return letters, seq, region
		elseif variant == 3 then
			local low = rng:NextInteger(1, 9)
			return pickValidLetters(randomDistinctLetters), formatDigits(low), region
		else
			local roundNum = rng:NextInteger(1, 9) * 100
			return pickValidLetters(randomPairLetters), formatDigits(roundNum), region
		end
	elseif targetRarity == "Uncommon" then
		local variant = rng:NextInteger(1, 3)
		if variant == 1 then
			local digits = if rng:NextInteger(1, 2) == 1
				then formatDigits(rng:NextInteger(1, 9) * 100)
				else formatDigits(rng:NextInteger(1, 9) * 10)
			return pickValidLetters(randomDistinctLetters), digits, region
		elseif variant == 2 then
			local a = rng:NextInteger(1, 9)
			local b = rng:NextInteger(0, 9)
			while b == a do
				b = rng:NextInteger(0, 9)
			end
			local digits = if rng:NextInteger(1, 2) == 1 then `{a}{a}{b}` else `{b}{a}{a}`
			local digitsNum = tonumber(digits)
			if not digitsNum or digitsNum < 10 then
				digits = `{a}{a}{b}`
			end
			return pickValidLetters(randomDistinctLetters), digits, region
		else
			-- Pair letters with ordinary digits
			local d1 = rng:NextInteger(1, 9)
			local d2 = rng:NextInteger(0, 9)
			while d2 == d1 do
				d2 = rng:NextInteger(0, 9)
			end
			local d3 = rng:NextInteger(1, 9)
			while d3 == d1 or d3 == d2 do
				d3 = rng:NextInteger(1, 9)
			end
			return pickValidLetters(randomPairLetters), `{d1}{d2}{d3}`, region
		end
	else
		-- Common: distinct letters and non-pattern digits
		local d1 = rng:NextInteger(1, 9)
		local d2 = rng:NextInteger(0, 9)
		while d2 == d1 do
			d2 = rng:NextInteger(0, 9)
		end
		local d3 = rng:NextInteger(1, 9)
		while d3 == d1 or d3 == d2 do
			d3 = rng:NextInteger(1, 9)
		end
		return pickValidLetters(randomDistinctLetters), `{d1}{d2}{d3}`, region
	end
end

local FALLBACK_PLATES: { [RarityId]: { letters: string, digits: string, region: string } } = {
	Common = { letters = "ВРК", digits = "418", region = "77" },
	Uncommon = { letters = "АМН", digits = "300", region = "77" },
	Rare = { letters = "КСТ", digits = "505", region = "177" },
	Epic = { letters = "ВМР", digits = "777", region = "777" },
	Legendary = { letters = "ААА", digits = "777", region = "77" },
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
			elseif rarityId == "Epic" or rarityId == "Legendary" then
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

--- Generates a single valid Russian civilian PlateRecord with server-verified rarity.
function PlateGenerator.generateOne(
	plateId: string,
	rolledAt: number,
	rareMultiplier: number?,
	eliteMultiplier: number?
): PlateRecord
	local targetRarity = PlateGenerator.rollRarity(rareMultiplier, eliteMultiplier)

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
		finalRegion = pickRegionCode()
	end

	local verifiedEval = PlateEvaluator.evaluate(finalLetters, finalDigits, finalRegion)
	return {
		id = plateId,
		text = PlateFormatter.formatMain(finalLetters, finalDigits),
		letters = finalLetters,
		digits = finalDigits,
		region = finalRegion,
		rarity = verifiedEval.rarity,
		rolledAt = rolledAt,
		locked = false,
		placement = nil,
	}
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
