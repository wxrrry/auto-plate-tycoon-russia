--!strict
--[[
	PlateRarityConfig: Centralized Russian license plate rarity dictionaries,
	special/folk series tables, event-reserved series (disabled until event),
	color tokens, and reusable pure predicate helpers.
]]

local PlateRarityConfig = {}

PlateRarityConfig.ALLOW_TRIPLE_ZERO = false
-- SPb event special series (ОСА, ОМР, ОАА, ОКО, ОСК, ОТТ) stay excluded from drop pool until enabled.
PlateRarityConfig.ENABLE_EVENT_SPECIAL_SERIES = false

local RARITY_ORDER: { string } = {
	"Common",
	"Uncommon",
	"Rare",
	"Epic",
	"Legendary",
	"Mythic",
}
PlateRarityConfig.RARITY_ORDER = table.freeze(RARITY_ORDER)

local RARITY_RANK: { [string]: number } = {
	Common = 1,
	Uncommon = 2,
	Rare = 3,
	Epic = 4,
	Legendary = 5,
	Mythic = 6,
}
PlateRarityConfig.RARITY_RANK = table.freeze(RARITY_RANK)

PlateRarityConfig.RARITY_COLORS = table.freeze({
	Common = Color3.fromRGB(148, 156, 168),
	Uncommon = Color3.fromRGB(76, 175, 112),
	Rare = Color3.fromRGB(64, 148, 238),
	Epic = Color3.fromRGB(168, 92, 236),
	Legendary = Color3.fromRGB(246, 188, 44),
	Mythic = Color3.fromRGB(245, 62, 92),
})

local FEDERAL_SPECIAL_SERIES: { [string]: { string } } = {
	["АМР"] = table.freeze({ "97", "77" }),
	["ЕКХ"] = table.freeze({ "77", "99", "97", "177", "197", "777" }),
	["АОО"] = table.freeze({ "77" }),
	["ВОО"] = table.freeze({ "77" }),
	["МОО"] = table.freeze({ "77" }),
	["СОО"] = table.freeze({ "77" }),
	["АМО"] = table.freeze({ "77", "50", "99" }),
	["АММ"] = table.freeze({ "77", "99", "50", "90" }),
	["КМР"] = table.freeze({ "77", "97", "99" }),
	["ММР"] = table.freeze({ "77", "97", "99" }),
	["ВМР"] = table.freeze({ "77", "97", "99" }),
	["РМР"] = table.freeze({ "77", "97", "99" }),
	["ТМР"] = table.freeze({ "77", "97", "99" }),
	["СКР"] = table.freeze({ "77", "97", "197" }),
	["САС"] = table.freeze({ "77" }),
}
PlateRarityConfig.FEDERAL_SPECIAL_SERIES = table.freeze(FEDERAL_SPECIAL_SERIES)

local REGIONAL_SPECIAL_SERIES: { [string]: { string } } = {
	["КРА"] = table.freeze({ "95" }),
	["АСК"] = table.freeze({ "23", "93", "123" }),
}
PlateRarityConfig.REGIONAL_SPECIAL_SERIES = table.freeze(REGIONAL_SPECIAL_SERIES)

-- Prepared for a future Saint Petersburg event; excluded from active drop pool while ENABLE_EVENT_SPECIAL_SERIES = false.
local SPB_EVENT_REGIONS = table.freeze({ "78", "98", "178" })
local EVENT_SPECIAL_SERIES: { [string]: { string } } = {
	["ОСА"] = SPB_EVENT_REGIONS,
	["ОМР"] = SPB_EVENT_REGIONS,
	["ОАА"] = SPB_EVENT_REGIONS,
	["ОКО"] = SPB_EVENT_REGIONS,
	["ОСК"] = SPB_EVENT_REGIONS,
	["ОТТ"] = SPB_EVENT_REGIONS,
}
PlateRarityConfig.EVENT_SPECIAL_SERIES = table.freeze(EVENT_SPECIAL_SERIES)

local FOLK_SERIES: { [string]: boolean } = {
	["ВОР"] = true,
	["ХАМ"] = true,
	["ХАН"] = true,
}
PlateRarityConfig.FOLK_SERIES = table.freeze(FOLK_SERIES)
PlateRarityConfig.FOLK_SERIES_LIST = table.freeze({ "ВОР", "ХАМ", "ХАН" })

local ACTIVE_SPECIAL_SERIES: { [string]: { string } } = {}
local ACTIVE_SPECIAL_REGION_SETS: { [string]: { [string]: boolean } } = {}
local ACTIVE_SPECIAL_SERIES_LIST: { string } = {}
local EVENT_SPECIAL_REGION_SETS: { [string]: { [string]: boolean } } = {}
local EXCLUDED_ORDINARY_SERIES: { [string]: boolean } = {}

local function registerSpecialGroup(source: { [string]: { string } }, addToActive: boolean, targetRegionSets: { [string]: { [string]: boolean } }?)
	for series, regions in source do
		EXCLUDED_ORDINARY_SERIES[series] = true
		local regionSet: { [string]: boolean } = {}
		for _, regCode in regions do
			regionSet[regCode] = true
		end
		table.freeze(regionSet)
		if targetRegionSets then
			targetRegionSets[series] = regionSet
		end
		if addToActive then
			ACTIVE_SPECIAL_SERIES[series] = regions
			ACTIVE_SPECIAL_REGION_SETS[series] = regionSet
			table.insert(ACTIVE_SPECIAL_SERIES_LIST, series)
		end
	end
end

registerSpecialGroup(FEDERAL_SPECIAL_SERIES, true, nil)
registerSpecialGroup(REGIONAL_SPECIAL_SERIES, true, nil)
registerSpecialGroup(EVENT_SPECIAL_SERIES, PlateRarityConfig.ENABLE_EVENT_SPECIAL_SERIES, EVENT_SPECIAL_REGION_SETS)

for series, _ in FOLK_SERIES do
	EXCLUDED_ORDINARY_SERIES[series] = true
end

table.sort(ACTIVE_SPECIAL_SERIES_LIST)

PlateRarityConfig.ACTIVE_SPECIAL_SERIES = table.freeze(ACTIVE_SPECIAL_SERIES)
PlateRarityConfig.ACTIVE_SPECIAL_SERIES_LIST = table.freeze(ACTIVE_SPECIAL_SERIES_LIST)
PlateRarityConfig.ACTIVE_SPECIAL_REGION_SETS = table.freeze(ACTIVE_SPECIAL_REGION_SETS)
PlateRarityConfig.EVENT_SPECIAL_REGION_SETS = table.freeze(EVENT_SPECIAL_REGION_SETS)
PlateRarityConfig.EXCLUDED_ORDINARY_SERIES = table.freeze(EXCLUDED_ORDINARY_SERIES)

local function makeOrderedSet(items: { string }): ({ [string]: boolean }, { string })
	local set: { [string]: boolean } = {}
	for _, item in items do
		set[item] = true
	end
	return table.freeze(set), table.freeze(table.clone(items))
end

local TOP_DIGITS, TOP_DIGITS_LIST = makeOrderedSet({
	"001",
	"007",
	"777",
	"999",
})
PlateRarityConfig.TOP_DIGITS = TOP_DIGITS
PlateRarityConfig.TOP_DIGITS_LIST = TOP_DIGITS_LIST

local TRIPLE_DIGITS, TRIPLE_DIGITS_LIST = makeOrderedSet({
	"111",
	"222",
	"333",
	"444",
	"555",
	"666",
	"777",
	"888",
	"999",
})
PlateRarityConfig.TRIPLE_DIGITS = TRIPLE_DIGITS
PlateRarityConfig.TRIPLE_DIGITS_LIST = TRIPLE_DIGITS_LIST

local FIRST_TEN, FIRST_TEN_LIST = makeOrderedSet({
	"001",
	"002",
	"003",
	"004",
	"005",
	"006",
	"007",
	"008",
	"009",
})
PlateRarityConfig.FIRST_TEN = FIRST_TEN
PlateRarityConfig.FIRST_TEN_LIST = FIRST_TEN_LIST

local HUNDREDS, HUNDREDS_LIST = makeOrderedSet({
	"100",
	"200",
	"300",
	"400",
	"500",
	"600",
	"700",
	"800",
	"900",
})
PlateRarityConfig.HUNDREDS = HUNDREDS
PlateRarityConfig.HUNDREDS_LIST = HUNDREDS_LIST

local SEQUENCES, SEQUENCES_LIST = makeOrderedSet({
	"123",
	"234",
	"345",
	"456",
	"567",
	"678",
	"789",
	"987",
	"876",
	"765",
	"654",
	"543",
	"432",
	"321",
})
PlateRarityConfig.SEQUENCES = SEQUENCES
PlateRarityConfig.SEQUENCES_LIST = SEQUENCES_LIST

local PRICE_TOP_REGIONS, PRICE_TOP_REGIONS_LIST = makeOrderedSet({
	"77",
	"97",
	"99",
	"177",
	"197",
	"777",
	"78",
	"98",
	"178",
	"95",
	"05",
	"23",
	"123",
})
PlateRarityConfig.PRICE_TOP_REGIONS = PRICE_TOP_REGIONS
PlateRarityConfig.PRICE_TOP_REGIONS_LIST = PRICE_TOP_REGIONS_LIST

--- Splits a UTF-8 Cyrillic letter string into an array of single-character strings.
function PlateRarityConfig.splitLetters(letters: string): { string }
	local chars: { string } = {}
	if typeof(letters) ~= "string" or not utf8.len(letters) then
		return chars
	end
	for _, codepoint in utf8.codes(letters) do
		table.insert(chars, utf8.char(codepoint))
	end
	return chars
end

--- Returns true when `letters` consists of 3 identical characters (e.g. "ААА").
function PlateRarityConfig.isTripleLetters(letters: string): boolean
	if typeof(letters) ~= "string" then
		return false
	end
	local chars = PlateRarityConfig.splitLetters(letters)
	return #chars == 3 and chars[1] ~= "" and chars[1] == chars[2] and chars[2] == chars[3]
end

--- Returns true when outer letters match (`АВА`), excluding triple letters (`ААА`).
function PlateRarityConfig.isSymmetricLetters(letters: string): boolean
	if typeof(letters) ~= "string" then
		return false
	end
	local chars = PlateRarityConfig.splitLetters(letters)
	return #chars == 3 and chars[1] == chars[3] and chars[1] ~= chars[2]
end

--- Returns true when any 2 (not all 3) letters match (`ААВ`, `ВАА`, `АВА`).
function PlateRarityConfig.isDoubleLetters(letters: string): boolean
	if typeof(letters) ~= "string" then
		return false
	end
	local chars = PlateRarityConfig.splitLetters(letters)
	if #chars ~= 3 or (chars[1] == chars[2] and chars[2] == chars[3]) then
		return false
	end
	return chars[1] == chars[2] or chars[2] == chars[3] or chars[1] == chars[3]
end

--- Returns true when `digits` is in `TOP_DIGITS` (001, 007, 777, 999).
function PlateRarityConfig.isTopDigits(digits: string): boolean
	return typeof(digits) == "string" and TOP_DIGITS[digits] == true
end

--- Returns true when `digits` is in `TRIPLE_DIGITS` (111..999).
function PlateRarityConfig.isTripleDigits(digits: string): boolean
	return typeof(digits) == "string" and TRIPLE_DIGITS[digits] == true
end

--- Returns true when `digits` is in `FIRST_TEN` (001..009).
function PlateRarityConfig.isFirstTen(digits: string): boolean
	return typeof(digits) == "string" and FIRST_TEN[digits] == true
end

--- Returns true when `digits` is in `HUNDREDS` (100..900).
function PlateRarityConfig.isRoundHundreds(digits: string): boolean
	return typeof(digits) == "string" and HUNDREDS[digits] == true
end

--- Returns true when `digits` matches `ABA` with `A ~= B` (e.g. 101, 252, 808).
function PlateRarityConfig.isMirror(digits: string): boolean
	if typeof(digits) ~= "string" or #digits ~= 3 or not string.match(digits, "^%d%d%d$") then
		return false
	end
	local d1 = string.sub(digits, 1, 1)
	local d2 = string.sub(digits, 2, 2)
	local d3 = string.sub(digits, 3, 3)
	return d1 == d3 and d1 ~= d2
end

--- Returns true when `digits` is in `SEQUENCES` (123..789, 987..321).
function PlateRarityConfig.isSequence(digits: string): boolean
	return typeof(digits) == "string" and SEQUENCES[digits] == true
end

--- Returns true when `tonumber(digits) == tonumber(region)` (e.g. "077"/"77", "178"/"178", "777"/"777").
function PlateRarityConfig.isRegionMatch(digits: string, region: string?): boolean
	if typeof(digits) ~= "string" or typeof(region) ~= "string" then
		return false
	end
	if not string.match(digits, "^%d+$") or not string.match(region, "^%d+$") then
		return false
	end
	local dNum = tonumber(digits)
	local rNum = tonumber(region)
	return dNum ~= nil and rNum ~= nil and dNum == rNum
end

--- Returns true when `letters` is an active special series in the pool.
function PlateRarityConfig.isSpecialSeries(letters: string): boolean
	return typeof(letters) == "string" and ACTIVE_SPECIAL_SERIES[letters] ~= nil
end

--- Returns true when `letters` belongs to the deferred event special series list.
function PlateRarityConfig.isEventSpecialSeries(letters: string): boolean
	return typeof(letters) == "string" and EVENT_SPECIAL_SERIES[letters] ~= nil
end

--- Returns the array of native region codes for an active special series, or nil.
function PlateRarityConfig.getSpecialSeriesNativeRegions(letters: string): { string }?
	if typeof(letters) ~= "string" then
		return nil
	end
	return ACTIVE_SPECIAL_SERIES[letters]
end

--- Returns true when `region` is one of the configured native regions for active special series `letters`.
function PlateRarityConfig.isNativeSpecialRegion(letters: string, region: string?): boolean
	if typeof(letters) ~= "string" or typeof(region) ~= "string" then
		return false
	end
	local regSet = ACTIVE_SPECIAL_REGION_SETS[letters]
	return regSet ~= nil and regSet[region] == true
end

--- Returns true when `letters` is one of the folk word series (ВОР, ХАМ, ХАН).
function PlateRarityConfig.isFolkSeries(letters: string): boolean
	return typeof(letters) == "string" and FOLK_SERIES[letters] == true
end

--- Returns true when `region` is in the prestige region tier list for pricing.
function PlateRarityConfig.isTopPriceRegion(region: string?): boolean
	return typeof(region) == "string" and PRICE_TOP_REGIONS[region] == true
end

--- Returns the numeric tier rank (1 = Common .. 6 = Mythic).
function PlateRarityConfig.getRarityRank(rarity: string): number
	return RARITY_RANK[rarity] or 1
end

--- Returns true for Rare, Epic, Legendary, or Mythic.
function PlateRarityConfig.isRareOrBetter(rarity: string): boolean
	return (RARITY_RANK[rarity] or 1) >= 3
end

return table.freeze(PlateRarityConfig)
