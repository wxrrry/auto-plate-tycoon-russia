--!strict
--[[
	PlateConfig: Expandable configuration for Russian civilian license plates
	(GOST R 50577): allowed Cyrillic letters, region codes, excluded special
	series (reserved for Stage 4), and rarity weights/colors.
]]

local PlateConfig = {}

export type RegionSpec = {
	code: string,
	name: string,
	weight: number,
}

-- 12 Cyrillic letters permitted on Russian civilian plates
local ALLOWED_LETTERS: { string } = {
	"А",
	"В",
	"Е",
	"К",
	"М",
	"Н",
	"О",
	"Р",
	"С",
	"Т",
	"У",
	"Х",
}
PlateConfig.ALLOWED_LETTERS = table.freeze(ALLOWED_LETTERS)

local ALLOWED_LETTER_SET: { [string]: boolean } = {}
for _, letter in ALLOWED_LETTERS do
	ALLOWED_LETTER_SET[letter] = true
end
PlateConfig.ALLOWED_LETTER_SET = table.freeze(ALLOWED_LETTER_SET)

-- Reserved government/special series deferred to Stage 4 (not generated in Stage 1)
PlateConfig.EXCLUDED_SPECIAL_SERIES = table.freeze({
	["АМР"] = true,
	["ЕКХ"] = true,
	["ХКХ"] = true,
	["АМО"] = true,
	["КМР"] = true,
	["ММР"] = true,
	["СОО"] = true,
})

PlateConfig.MIN_DIGITS = 1
PlateConfig.MAX_DIGITS = 999

-- Expandable Russian region list with weights (capitals & major regions weighted slightly higher)
local REGIONS: { RegionSpec } = {
	table.freeze({ code = "77", name = "Москва", weight = 8 }),
	table.freeze({ code = "97", name = "Москва", weight = 6 }),
	table.freeze({ code = "99", name = "Москва", weight = 6 }),
	table.freeze({ code = "177", name = "Москва", weight = 7 }),
	table.freeze({ code = "197", name = "Москва", weight = 7 }),
	table.freeze({ code = "199", name = "Москва", weight = 7 }),
	table.freeze({ code = "777", name = "Москва", weight = 8 }),
	table.freeze({ code = "797", name = "Москва", weight = 7 }),
	table.freeze({ code = "799", name = "Москва", weight = 7 }),

	table.freeze({ code = "50", name = "Московская обл.", weight = 5 }),
	table.freeze({ code = "90", name = "Московская обл.", weight = 5 }),
	table.freeze({ code = "150", name = "Московская обл.", weight = 5 }),
	table.freeze({ code = "190", name = "Московская обл.", weight = 5 }),
	table.freeze({ code = "750", name = "Московская обл.", weight = 6 }),
	table.freeze({ code = "790", name = "Московская обл.", weight = 6 }),

	table.freeze({ code = "78", name = "Санкт-Петербург", weight = 6 }),
	table.freeze({ code = "98", name = "Санкт-Петербург", weight = 5 }),
	table.freeze({ code = "178", name = "Санкт-Петербург", weight = 6 }),
	table.freeze({ code = "198", name = "Санкт-Петербург", weight = 6 }),
	table.freeze({ code = "47", name = "Ленинградская обл.", weight = 3 }),

	table.freeze({ code = "23", name = "Краснодарский край", weight = 4 }),
	table.freeze({ code = "93", name = "Краснодарский край", weight = 4 }),
	table.freeze({ code = "123", name = "Краснодарский край", weight = 4 }),
	table.freeze({ code = "193", name = "Краснодарский край", weight = 4 }),

	table.freeze({ code = "16", name = "Республика Татарстан", weight = 4 }),
	table.freeze({ code = "116", name = "Республика Татарстан", weight = 4 }),
	table.freeze({ code = "716", name = "Республика Татарстан", weight = 4 }),

	table.freeze({ code = "66", name = "Свердловская обл.", weight = 4 }),
	table.freeze({ code = "96", name = "Свердловская обл.", weight = 4 }),
	table.freeze({ code = "196", name = "Свердловская обл.", weight = 4 }),

	table.freeze({ code = "54", name = "Новосибирская обл.", weight = 3 }),
	table.freeze({ code = "154", name = "Новосибирская обл.", weight = 3 }),
	table.freeze({ code = "52", name = "Нижегородская обл.", weight = 3 }),
	table.freeze({ code = "152", name = "Нижегородская обл.", weight = 3 }),
	table.freeze({ code = "61", name = "Ростовская обл.", weight = 4 }),
	table.freeze({ code = "161", name = "Ростовская обл.", weight = 4 }),
	table.freeze({ code = "761", name = "Ростовская обл.", weight = 4 }),
	table.freeze({ code = "63", name = "Самарская обл.", weight = 3 }),
	table.freeze({ code = "163", name = "Самарская обл.", weight = 3 }),
	table.freeze({ code = "763", name = "Самарская обл.", weight = 3 }),
	table.freeze({ code = "02", name = "Республика Башкортостан", weight = 3 }),
	table.freeze({ code = "102", name = "Республика Башкортостан", weight = 3 }),
	table.freeze({ code = "702", name = "Республика Башкортостан", weight = 3 }),
	table.freeze({ code = "74", name = "Челябинская обл.", weight = 3 }),
	table.freeze({ code = "174", name = "Челябинская обл.", weight = 3 }),
	table.freeze({ code = "774", name = "Челябинская обл.", weight = 3 }),
	table.freeze({ code = "36", name = "Воронежская обл.", weight = 3 }),
	table.freeze({ code = "136", name = "Воронежская обл.", weight = 3 }),
	table.freeze({ code = "24", name = "Красноярский край", weight = 3 }),
	table.freeze({ code = "124", name = "Красноярский край", weight = 3 }),
	table.freeze({ code = "59", name = "Пермский край", weight = 3 }),
	table.freeze({ code = "159", name = "Пермский край", weight = 3 }),
	table.freeze({ code = "25", name = "Приморский край", weight = 3 }),
	table.freeze({ code = "125", name = "Приморский край", weight = 3 }),
}
PlateConfig.REGIONS = table.freeze(REGIONS)

local REGION_BY_CODE: { [string]: RegionSpec } = {}
for _, reg in REGIONS do
	REGION_BY_CODE[reg.code] = reg
end
PlateConfig.REGION_BY_CODE = table.freeze(REGION_BY_CODE)

-- Ascending and descending 3-digit sequences
local SEQUENTIAL_DIGITS: { [string]: boolean } = {
	["123"] = true,
	["234"] = true,
	["345"] = true,
	["456"] = true,
	["567"] = true,
	["678"] = true,
	["789"] = true,
	["987"] = true,
	["876"] = true,
	["765"] = true,
	["654"] = true,
	["543"] = true,
	["432"] = true,
	["321"] = true,
}
PlateConfig.SEQUENTIAL_DIGITS = table.freeze(SEQUENTIAL_DIGITS)

PlateConfig.RARITY_COLORS = table.freeze({
	Common = Color3.fromRGB(148, 156, 168),
	Uncommon = Color3.fromRGB(76, 175, 112),
	Rare = Color3.fromRGB(64, 148, 238),
	Epic = Color3.fromRGB(168, 92, 236),
	Legendary = Color3.fromRGB(246, 188, 44),
})

return table.freeze(PlateConfig)
