--!strict
--[[
	BasementConfig: Single source of truth for Garage Basement mechanics:
	1) Lucky Preserves ("Закатки удачи") temporary roll/sell/luck buffs.
	2) Collector Crates ("Ящики коллекций", up to 100 plates each, locked to 1 series/criterion).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")
local PlatesFolder = Shared:WaitForChild("Plates")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local PlateConfig = require(ConfigFolder:WaitForChild("PlateConfig") :: ModuleScript)
local PlateFormatter = require(PlatesFolder:WaitForChild("PlateFormatter") :: ModuleScript)

export type PlateRecord = GameTypes.PlateRecord
export type CrateRuleKind = GameTypes.CrateRuleKind
export type CrateRule = GameTypes.CrateRule

export type PreserveSpec = {
	id: string,
	title: string,
	subtitle: string,
	effectSummary: string,
	shortHudLabel: string,
	jarColor: Color3,
	cost: number,
	durationSeconds: number,
	cooldownSeconds: number,
	rareWeightMultiplier: number,
	eliteWeightMultiplier: number,
	rollCostMultiplier: number,
	autoRollSpeedMultiplier: number,
	sellBonusMultiplier: number,
}

local BasementConfig = {}

BasementConfig.MAX_CRATES = 4
BasementConfig.MAX_PLATES_PER_CRATE = 100

BasementConfig.NIGHT_START_HOUR = 21
BasementConfig.NIGHT_END_HOUR = 6
BasementConfig.NIGHT_LUCK_MULTIPLIER = 1.35

--- Returns current Moscow Time (UTC+3) as fractional hours [0..24).
function BasementConfig.getMoscowClockTime(): number
	local mskSeconds = (os.time() + 3 * 3600) % 86400
	return mskSeconds / 3600
end

--- Returns true when `clockHour` falls in the nighttime luck window (21:00 - 06:00).
function BasementConfig.isNightHour(clockHour: number): boolean
	return clockHour >= BasementConfig.NIGHT_START_HOUR or clockHour < BasementConfig.NIGHT_END_HOUR
end

local PRESERVE_ORDER: { string } = {
	"cucumbers",
	"compote",
	"jam",
	"mushroom",
}
BasementConfig.PRESERVE_ORDER = table.freeze(PRESERVE_ORDER)

local PRESERVES: { [string]: PreserveSpec } = {
	cucumbers = table.freeze({
		id = "cucumbers",
		title = "Хрустящие огурчики",
		subtitle = "Бабушкин рецепт удачи",
		effectSummary = "+60% шанс выпадения редких, эпических и легендарных номеров",
		shortHudLabel = "Огурчики · +60% удача",
		jarColor = Color3.fromRGB(76, 158, 72),
		cost = 2500,
		durationSeconds = 180,
		cooldownSeconds = 240,
		rareWeightMultiplier = 1.6,
		eliteWeightMultiplier = 1.6,
		rollCostMultiplier = 1.0,
		autoRollSpeedMultiplier = 1.0,
		sellBonusMultiplier = 0,
	}),
	compote = table.freeze({
		id = "compote",
		title = "Вишнёвый компот ГСК",
		subtitle = "Топливо для ночных круток",
		effectSummary = "-20% стоимость каждой крутки и ускорение автокрутки на 20%",
		shortHudLabel = "Компот · -20% цена / турбо",
		jarColor = Color3.fromRGB(196, 48, 68),
		cost = 4000,
		durationSeconds = 180,
		cooldownSeconds = 240,
		rareWeightMultiplier = 1.0,
		eliteWeightMultiplier = 1.0,
		rollCostMultiplier = 0.8,
		autoRollSpeedMultiplier = 0.8,
		sellBonusMultiplier = 0,
	}),
	jam = table.freeze({
		id = "jam",
		title = "Малиновое варенье",
		subtitle = "Сладкая наценка перекупа",
		effectSummary = "+25% к цене продажи любых номеров (ручной и автопродажи)",
		shortHudLabel = "Варенье · +25% продажа",
		jarColor = Color3.fromRGB(204, 62, 118),
		cost = 3000,
		durationSeconds = 180,
		cooldownSeconds = 240,
		rareWeightMultiplier = 1.0,
		eliteWeightMultiplier = 1.0,
		rollCostMultiplier = 1.0,
		autoRollSpeedMultiplier = 1.0,
		sellBonusMultiplier = 0.25,
	}),
	mushroom = table.freeze({
		id = "mushroom",
		title = "Царские грузди",
		subtitle = "Золотая закатка коллекционера",
		effectSummary = "×2.4 шанс на Эпические и Легендарные + ×1.5 на Редкие номера",
		shortHudLabel = "Грузди · ×2.4 элит. удача",
		jarColor = Color3.fromRGB(232, 174, 58),
		cost = 9000,
		durationSeconds = 150,
		cooldownSeconds = 360,
		rareWeightMultiplier = 1.5,
		eliteWeightMultiplier = 2.4,
		rollCostMultiplier = 1.0,
		autoRollSpeedMultiplier = 1.0,
		sellBonusMultiplier = 0,
	}),
}
BasementConfig.PRESERVES = table.freeze(PRESERVES)

BasementConfig.CRATE_RULE_ORDER = table.freeze({
	"Region",
	"Letters",
	"Digits",
	"TripleLetters",
	"TripleDigits",
})

--- Returns the preserve config for `preserveId`, or nil if unknown.
function BasementConfig.getPreserve(preserveId: string?): PreserveSpec?
	if typeof(preserveId) ~= "string" then
		return nil
	end
	return PRESERVES[preserveId]
end

--- Returns true when `letters` consists of 3 identical Cyrillic letters (e.g. "ААА").
function BasementConfig.isTripleLetters(letters: string): boolean
	local chars = PlateFormatter.splitLetters(letters)
	return #chars == 3 and chars[1] ~= "" and chars[1] == chars[2] and chars[2] == chars[3]
end

--- Returns true when `digits` consists of 3 identical digits (e.g. "777").
function BasementConfig.isTripleDigits(digits: string): boolean
	if #digits ~= 3 then
		return false
	end
	local d1 = string.sub(digits, 1, 1)
	local d2 = string.sub(digits, 2, 2)
	local d3 = string.sub(digits, 3, 3)
	return d1 ~= "" and d1 == d2 and d2 == d3
end

--- Validates that a persisted or client-requested CrateRule has a well-formed kind and value.
function BasementConfig.isValidRule(rule: unknown): boolean
	if typeof(rule) ~= "table" then
		return false
	end
	local r = rule :: { [string]: unknown }
	local kind = r.kind
	local value = r.value
	if typeof(kind) ~= "string" or typeof(value) ~= "string" then
		return false
	end

	if kind == "Region" then
		return PlateConfig.REGION_BY_CODE[value] ~= nil
	elseif kind == "Letters" then
		local chars = PlateFormatter.splitLetters(value)
		if #chars ~= 3 then
			return false
		end
		for _, ch in chars do
			if not PlateConfig.ALLOWED_LETTER_SET[ch] then
				return false
			end
		end
		return true
	elseif kind == "Digits" then
		return string.match(value, "^%d%d%d$") ~= nil
	elseif kind == "Any" or kind == "TripleLetters" or kind == "TripleDigits" then
		return value == "*"
	end

	return false
end

--- Derives a validated CrateRule of `ruleKind` directly from `plate` (returns nil if incompatible).
function BasementConfig.buildRuleFromPlate(ruleKind: CrateRuleKind | string, plate: PlateRecord): (CrateRule?, string?)
	if ruleKind == "Any" then
		return { kind = "Any", value = "*" }, nil
	elseif ruleKind == "Region" then
		if PlateConfig.REGION_BY_CODE[plate.region] then
			return { kind = "Region", value = plate.region }, nil
		end
		return nil, "InvalidPlateRegion"
	elseif ruleKind == "Letters" then
		local chars = PlateFormatter.splitLetters(plate.letters)
		if #chars == 3 then
			return { kind = "Letters", value = plate.letters }, nil
		end
		return nil, "InvalidPlateLetters"
	elseif ruleKind == "Digits" then
		if string.match(plate.digits, "^%d%d%d$") then
			return { kind = "Digits", value = plate.digits }, nil
		end
		return nil, "InvalidPlateDigits"
	elseif ruleKind == "TripleLetters" then
		if BasementConfig.isTripleLetters(plate.letters) then
			return { kind = "TripleLetters", value = "*" }, nil
		end
		return nil, "PlateNotTripleLetters"
	elseif ruleKind == "TripleDigits" then
		if BasementConfig.isTripleDigits(plate.digits) then
			return { kind = "TripleDigits", value = "*" }, nil
		end
		return nil, "PlateNotTripleDigits"
	end
	return nil, "InvalidCrateRuleKind"
end

--- Returns true if `plate` satisfies the collection `rule` of a crate.
function BasementConfig.doesPlateMatchRule(plate: PlateRecord, rule: CrateRule): boolean
	if rule.kind == "Any" then
		return true
	elseif rule.kind == "Region" then
		return plate.region == rule.value
	elseif rule.kind == "Letters" then
		return plate.letters == rule.value
	elseif rule.kind == "Digits" then
		return plate.digits == rule.value
	elseif rule.kind == "TripleLetters" then
		return BasementConfig.isTripleLetters(plate.letters)
	elseif rule.kind == "TripleDigits" then
		return BasementConfig.isTripleDigits(plate.digits)
	end
	return false
end

--- Returns (shortBadgeText, fullDescriptionText) for a crate rule (or empty slot text if nil).
function BasementConfig.describeRule(rule: CrateRule?): (string, string)
	if not rule then
		return "ПУСТОЙ", "Критерий не задан · выберите первый номер"
	end
	if rule.kind == "Any" then
		return "КОЛЛЕКЦИЯ", "Любые убранные номера коллекции"
	elseif rule.kind == "Region" then
		local regName = PlateFormatter.getRegionName(rule.value)
		return `РЕГИОН {rule.value}`, `Только 1 регион: {rule.value} ({regName})`
	elseif rule.kind == "Letters" then
		return `СЕРИЯ {rule.value}`, `Только 3 буквы: {rule.value}`
	elseif rule.kind == "Digits" then
		return `ЦИФРЫ {rule.value}`, `Только 3 цифры: {rule.value}`
	elseif rule.kind == "TripleLetters" then
		return "3 ОДИН. БУКВЫ", "Любые номера с 3 одинаковыми буквами (ААА, ВВВ...)"
	elseif rule.kind == "TripleDigits" then
		return "3 ОДИН. ЦИФРЫ", "Любые номера с 3 одинаковыми цифрами (111..999)"
	end
	return "КОЛЛЕКЦИЯ", "Пользовательская коллекция"
end

return table.freeze(BasementConfig)
