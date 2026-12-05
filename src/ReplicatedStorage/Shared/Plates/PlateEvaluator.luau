--!strict
--[[
	PlateEvaluator: Deterministic, extensible rule-based rarity evaluator for
	Russian civilian license plates. Computes rarity strictly from the combination's
	letter, digit, and pattern traits.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")
local PlatesFolder = Shared:WaitForChild("Plates")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local PlateConfig = require(ConfigFolder:WaitForChild("PlateConfig") :: ModuleScript)
local PlateFormatter = require(PlatesFolder:WaitForChild("PlateFormatter") :: ModuleScript)

export type RarityId = GameTypes.RarityId

export type PlateTraits = {
	tripleLetters: boolean,
	symmetricLetters: boolean,
	doubleLetters: boolean,
	tripleDigits: boolean,
	mirrorDigits: boolean,
	sequenceDigits: boolean,
	lowNumber: boolean,
	iconicNumber: boolean,
	roundHundreds: boolean,
	roundTens: boolean,
	doubleDigits: boolean,
}

export type EvaluationResult = {
	rarity: RarityId,
	traits: PlateTraits,
	tags: { string },
}

local PlateEvaluator = {}

local function extractTraits(letters: string, digits: string): PlateTraits
	local chars = PlateFormatter.splitLetters(letters)
	local l1 = chars[1] or ""
	local l2 = chars[2] or ""
	local l3 = chars[3] or ""

	local d1 = string.sub(digits, 1, 1)
	local d2 = string.sub(digits, 2, 2)
	local d3 = string.sub(digits, 3, 3)

	local tripleLetters = (l1 ~= "" and l1 == l2 and l2 == l3)
	local symmetricLetters = (not tripleLetters) and (l1 ~= "" and l1 == l3)
	local doubleLetters = (not tripleLetters) and (l1 == l2 or l2 == l3 or l1 == l3)

	local tripleDigits = (d1 ~= "" and d1 == d2 and d2 == d3)
	local mirrorDigits = (not tripleDigits) and (d1 ~= "" and d1 == d3)
	local sequenceDigits = PlateConfig.SEQUENTIAL_DIGITS[digits] == true

	local num = tonumber(digits) or 0
	local lowNumber = (num >= 1 and num <= 9)
	local iconicNumber = (digits == "001" or digits == "007" or digits == "777")
	local roundHundreds = (num >= 100 and num % 100 == 0)
	local roundTens = (num >= 10 and num < 100 and num % 10 == 0)
	local doubleDigits = (not tripleDigits) and (not lowNumber) and (d1 == d2 or d2 == d3)

	return {
		tripleLetters = tripleLetters,
		symmetricLetters = symmetricLetters,
		doubleLetters = doubleLetters,
		tripleDigits = tripleDigits,
		mirrorDigits = mirrorDigits,
		sequenceDigits = sequenceDigits,
		lowNumber = lowNumber,
		iconicNumber = iconicNumber,
		roundHundreds = roundHundreds,
		roundTens = roundTens,
		doubleDigits = doubleDigits,
	}
end

local function collectTraitTags(t: PlateTraits): { string }
	local tags: { string } = {}
	if t.tripleLetters then
		table.insert(tags, "Три одинаковые буквы")
	elseif t.symmetricLetters then
		table.insert(tags, "Симметричные буквы")
	elseif t.doubleLetters then
		table.insert(tags, "Парные буквы")
	end

	if t.tripleDigits then
		table.insert(tags, "Три одинаковые цифры")
	elseif t.mirrorDigits then
		table.insert(tags, "Зеркальные цифры")
	elseif t.sequenceDigits then
		table.insert(tags, "Красивая последовательность")
	elseif t.lowNumber then
		table.insert(tags, "Первая десятка (001–009)")
	elseif t.roundHundreds then
		table.insert(tags, "Круглая сотня")
	elseif t.roundTens then
		table.insert(tags, "Круглый десяток")
	elseif t.doubleDigits then
		table.insert(tags, "Парные цифры")
	end

	return tags
end

type RarityRule = {
	rarity: RarityId,
	matches: (letters: string, digits: string, t: PlateTraits) -> boolean,
}

-- Ordered from highest tier to lowest tier; add new rules or adjust predicates cleanly here.
local RARITY_RULES: { RarityRule } = {
	{
		rarity = "Legendary",
		matches = function(letters: string, _digits: string, t: PlateTraits): boolean
			if t.tripleLetters and (t.tripleDigits or t.iconicNumber) then
				return true
			end
			if t.tripleDigits and t.doubleLetters then
				local chars = PlateFormatter.splitLetters(letters)
				if chars[1] == chars[3] or chars[2] == chars[3] then
					return true
				end
			end
			return false
		end,
	},
	{
		rarity = "Epic",
		matches = function(_letters: string, _digits: string, t: PlateTraits): boolean
			if t.tripleDigits or t.tripleLetters then
				return true
			end
			if t.lowNumber and t.doubleLetters then
				return true
			end
			return false
		end,
	},
	{
		rarity = "Rare",
		matches = function(_letters: string, _digits: string, t: PlateTraits): boolean
			if t.mirrorDigits or t.sequenceDigits or t.lowNumber then
				return true
			end
			if (t.roundHundreds or t.roundTens) and t.doubleLetters then
				return true
			end
			return false
		end,
	},
	{
		rarity = "Uncommon",
		matches = function(_letters: string, _digits: string, t: PlateTraits): boolean
			return t.roundHundreds or t.roundTens or t.doubleDigits or t.doubleLetters
		end,
	},
}

--- Evaluates the rarity and matched traits of a Russian plate combination.
function PlateEvaluator.evaluate(letters: string, digits: string, _region: string?): EvaluationResult
	local traits = extractTraits(letters, digits)
	local tags = collectTraitTags(traits)

	local resolvedRarity: RarityId = "Common"
	for _, rule in RARITY_RULES do
		if rule.matches(letters, digits, traits) then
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

return table.freeze(PlateEvaluator)
