--!strict
--[[
	PlateFormatter: UTF-8 safe formatting and validation utilities for Russian
	civilian license plates (GOST R 50577).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ConfigFolder = Shared:WaitForChild("Config")
local PlateConfig = require(ConfigFolder:WaitForChild("PlateConfig") :: ModuleScript)

local PlateFormatter = {}

--- Splits a UTF-8 string into individual characters (safe for 2-byte Cyrillic letters).
function PlateFormatter.splitLetters(letters: string): { string }
	local chars: { string } = {}
	if typeof(letters) ~= "string" or not utf8.len(letters) then
		return chars
	end
	for _, codepoint in utf8.codes(letters) do
		table.insert(chars, utf8.char(codepoint))
	end
	return chars
end

--- Validates that letters (3 allowed Cyrillic chars), digits (001..999), and region are valid.
function PlateFormatter.isValidPlateParts(letters: string, digits: string, region: string): boolean
	if typeof(letters) ~= "string" or typeof(digits) ~= "string" or typeof(region) ~= "string" then
		return false
	end

	local chars = PlateFormatter.splitLetters(letters)
	if #chars ~= 3 then
		return false
	end
	for _, ch in chars do
		if not PlateConfig.ALLOWED_LETTER_SET[ch] then
			return false
		end
	end

	if #digits ~= 3 or not string.match(digits, "^%d%d%d$") then
		return false
	end
	local num = tonumber(digits)
	if not num or num < PlateConfig.MIN_DIGITS or num > PlateConfig.MAX_DIGITS then
		return false
	end

	if not PlateConfig.REGION_BY_CODE[region] then
		return false
	end

	return true
end

--- Formats the main body of a plate (e.g. "А777АА").
function PlateFormatter.formatMain(letters: string, digits: string): string
	local chars = PlateFormatter.splitLetters(letters)
	if #chars ~= 3 then
		return `{letters}{digits}`
	end
	return `{chars[1]}{digits}{chars[2]}{chars[3]}`
end

--- Formats the full plate string matching the in-world Russian plate style (e.g. "А777АА | 77").
function PlateFormatter.formatFull(letters: string, digits: string, region: string): string
	return `{PlateFormatter.formatMain(letters, digits)} | {region}`
end

--- Returns the region display name (or the code itself if custom).
function PlateFormatter.getRegionName(region: string): string
	local spec = PlateConfig.REGION_BY_CODE[region]
	return if spec then spec.name else region
end

return table.freeze(PlateFormatter)
