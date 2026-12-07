--!strict
--[[
	PlateEvaluator: Deterministic, strict top-down rule-based rarity evaluator for
	Russian license plates (GOST R 50577).
	Evaluation order: Mythic -> Legendary -> Epic -> Rare -> Uncommon -> Common.
	First matching tier is returned immediately with zero overlap.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local PlateRarityConfig = require(ConfigFolder:WaitForChild("PlateRarityConfig") :: ModuleScript)

export type RarityId = GameTypes.RarityId

export type PlateTraits = {
	tripleLetters: boolean,
	specialSeries: boolean,
	nativeSpecialRegion: boolean,
	folkSeries: boolean,
	ordinaryLetters: boolean,
	topDigits: boolean,
	tripleDigits: boolean,
	firstTen: boolean,
	roundHundreds: boolean,
	mirrorDigits: boolean,
	sequenceDigits: boolean,
	regionMatch: boolean,
	tripleZero: boolean,
}

export type EvaluationResult = {
	rarity: RarityId,
	traits: PlateTraits,
	tags: { string },
}

local PlateEvaluator = {}

local function extractTraits(letters: string, digits: string, region: string?): PlateTraits
	local tripleLetters = PlateRarityConfig.isTripleLetters(letters)
	local specialSeries = PlateRarityConfig.isSpecialSeries(letters)
	local nativeSpecialRegion = PlateRarityConfig.isNativeSpecialRegion(letters, region)
	local folkSeries = PlateRarityConfig.isFolkSeries(letters)
	local ordinaryLetters = (not tripleLetters) and (not specialSeries) and (not folkSeries)

	local topDigits = PlateRarityConfig.isTopDigits(digits)
	local tripleDigits = PlateRarityConfig.isTripleDigits(digits)
	local firstTen = PlateRarityConfig.isFirstTen(digits)
	local roundHundreds = PlateRarityConfig.isRoundHundreds(digits)
	local mirrorDigits = PlateRarityConfig.isMirror(digits)
	local sequenceDigits = PlateRarityConfig.isSequence(digits)
	local regionMatch = PlateRarityConfig.isRegionMatch(digits, region)
	local tripleZero = (digits == "000")

	return {
		tripleLetters = tripleLetters,
		specialSeries = specialSeries,
		nativeSpecialRegion = nativeSpecialRegion,
		folkSeries = folkSeries,
		ordinaryLetters = ordinaryLetters,
		topDigits = topDigits,
		tripleDigits = tripleDigits,
		firstTen = firstTen,
		roundHundreds = roundHundreds,
		mirrorDigits = mirrorDigits,
		sequenceDigits = sequenceDigits,
		regionMatch = regionMatch,
		tripleZero = tripleZero,
	}
end

local function collectTraitTags(t: PlateTraits): { string }
	local tags: { string } = {}

	if t.specialSeries then
		if t.nativeSpecialRegion then
			table.insert(tags, "Спецсерия (родной регион)")
		else
			table.insert(tags, "Спецсерия")
		end
	elseif t.folkSeries then
		table.insert(tags, "Народная серия")
	elseif t.tripleLetters then
		table.insert(tags, "Три одинаковые буквы")
	end

	if t.tripleZero and PlateRarityConfig.ALLOW_TRIPLE_ZERO then
		table.insert(tags, "Нули 000")
	elseif t.tripleDigits then
		table.insert(tags, "Три одинаковые цифры")
	elseif t.firstTen then
		table.insert(tags, "Первая десятка (001–009)")
	elseif t.roundHundreds then
		table.insert(tags, "Круглая сотня")
	elseif t.mirrorDigits then
		table.insert(tags, "Зеркальные цифры")
	elseif t.sequenceDigits then
		table.insert(tags, "Лесенка")
	end

	if t.topDigits and (t.specialSeries or t.tripleLetters) then
		table.insert(tags, "Топовые цифры")
	end

	if t.regionMatch then
		table.insert(tags, "Совпадение с регионом")
	end

	return tags
end

type RarityRule = {
	rarity: RarityId,
	matches: (t: PlateTraits) -> boolean,
}

-- Strict top-down priority: Mythic -> Legendary -> Epic -> Rare -> Uncommon -> Common
local RARITY_RULES: { RarityRule } = {
	{
		rarity = "Mythic",
		matches = function(t: PlateTraits): boolean
			if PlateRarityConfig.ALLOW_TRIPLE_ZERO and t.tripleZero and (t.specialSeries or t.tripleLetters) then
				return true
			end
			if t.tripleLetters and t.tripleDigits and t.regionMatch then
				return true
			end
			if t.specialSeries and t.nativeSpecialRegion and (t.topDigits or t.regionMatch) then
				return true
			end
			return false
		end,
	},
	{
		rarity = "Legendary",
		matches = function(t: PlateTraits): boolean
			if t.tripleLetters and t.tripleDigits then
				return true
			end
			if t.tripleLetters and t.regionMatch then
				return true
			end
			if t.specialSeries and (t.tripleDigits or t.firstTen or t.roundHundreds or t.regionMatch) then
				return true
			end
			return false
		end,
	},
	{
		rarity = "Epic",
		matches = function(t: PlateTraits): boolean
			if t.specialSeries then
				return true
			end
			if t.tripleLetters and (t.firstTen or t.roundHundreds) then
				return true
			end
			if t.ordinaryLetters and t.tripleDigits and t.regionMatch then
				return true
			end
			if t.folkSeries and (t.tripleDigits or t.firstTen or t.regionMatch) then
				return true
			end
			return false
		end,
	},
	{
		rarity = "Rare",
		matches = function(t: PlateTraits): boolean
			if t.tripleLetters then
				return true
			end
			if t.ordinaryLetters and (t.tripleDigits or t.firstTen) then
				return true
			end
			if t.folkSeries then
				return true
			end
			return false
		end,
	},
	{
		rarity = "Uncommon",
		matches = function(t: PlateTraits): boolean
			if not t.ordinaryLetters then
				return false
			end
			return t.mirrorDigits or t.sequenceDigits or t.roundHundreds or t.regionMatch
		end,
	},
}

--- Evaluates the rarity and matched traits of a Russian plate combination top-down.
function PlateEvaluator.evaluate(letters: string, digits: string, region: string?): EvaluationResult
	local traits = extractTraits(letters, digits, region)
	local tags = collectTraitTags(traits)

	local resolvedRarity: RarityId = "Common"
	for _, rule in RARITY_RULES do
		if rule.matches(traits) then
			resolvedRarity = rule.rarity
			break
		end
	end

	return {
		rarity = resolvedRarity,
		traits = traits,
		tags = tags,
	}
end

--- Convenience helper returning only the resolved RarityId.
function PlateEvaluator.evaluateRarity(letters: string, digits: string, region: string?): RarityId
	return PlateEvaluator.evaluate(letters, digits, region).rarity
end

return table.freeze(PlateEvaluator)
