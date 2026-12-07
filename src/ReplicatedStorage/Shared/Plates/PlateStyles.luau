--!strict
--[[
	PlateStyles: Data-driven GOST R 50577-2018 visual style definitions for
	Russian license plate types. Defaults to Civilian Type 1 in Stage 1 and is
	pre-structured for Stage 4 Police, Taxi, Military, Diplomatic, and Transit plates.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)

export type PlateTypeId = GameTypes.PlateTypeId

export type PlateStyleSpec = {
	id: PlateTypeId,
	displayName: string,
	backgroundColor: Color3,
	sheenBottomColor: Color3,
	regionBoxColor: Color3?,
	textColor: Color3,
	embossSideColor: Color3,
	borderColor: Color3,
	dividerColor: Color3,
	metalBackColor: Color3,
	showRus: boolean,
	showFlag: boolean,
}

local PlateStyles = {}

local STYLES: { [string]: PlateStyleSpec } = {
	Civilian = table.freeze({
		id = "Civilian" :: PlateTypeId,
		displayName = "Гражданский (Тип 1)",
		backgroundColor = Color3.fromRGB(244, 246, 248),
		sheenBottomColor = Color3.fromRGB(234, 237, 242),
		regionBoxColor = nil,
		textColor = Color3.fromRGB(14, 15, 18),
		embossSideColor = Color3.fromRGB(62, 66, 74),
		borderColor = Color3.fromRGB(16, 18, 22),
		dividerColor = Color3.fromRGB(16, 18, 22),
		metalBackColor = Color3.fromRGB(198, 204, 212),
		showRus = true,
		showFlag = true,
	}),
	Taxi = table.freeze({
		id = "Taxi" :: PlateTypeId,
		displayName = "Такси (Тип 1Б)",
		backgroundColor = Color3.fromRGB(244, 188, 32),
		sheenBottomColor = Color3.fromRGB(224, 168, 22),
		regionBoxColor = nil,
		textColor = Color3.fromRGB(14, 15, 18),
		embossSideColor = Color3.fromRGB(64, 58, 44),
		borderColor = Color3.fromRGB(16, 18, 22),
		dividerColor = Color3.fromRGB(16, 18, 22),
		metalBackColor = Color3.fromRGB(196, 200, 206),
		showRus = true,
		showFlag = true,
	}),
	Police = table.freeze({
		id = "Police" :: PlateTypeId,
		displayName = "МВД / Полиция (Тип 20)",
		backgroundColor = Color3.fromRGB(20, 82, 168),
		sheenBottomColor = Color3.fromRGB(15, 66, 138),
		regionBoxColor = nil,
		textColor = Color3.fromRGB(246, 248, 252),
		embossSideColor = Color3.fromRGB(168, 178, 194),
		borderColor = Color3.fromRGB(240, 244, 250),
		dividerColor = Color3.fromRGB(240, 244, 250),
		metalBackColor = Color3.fromRGB(184, 192, 204),
		showRus = true,
		showFlag = false,
	}),
	Military = table.freeze({
		id = "Military" :: PlateTypeId,
		displayName = "Военный (Тип 5)",
		backgroundColor = Color3.fromRGB(22, 24, 28),
		sheenBottomColor = Color3.fromRGB(16, 18, 22),
		regionBoxColor = nil,
		textColor = Color3.fromRGB(244, 246, 250),
		embossSideColor = Color3.fromRGB(152, 158, 168),
		borderColor = Color3.fromRGB(236, 240, 246),
		dividerColor = Color3.fromRGB(236, 240, 246),
		metalBackColor = Color3.fromRGB(164, 170, 178),
		showRus = true,
		showFlag = false,
	}),
	Diplomatic = table.freeze({
		id = "Diplomatic" :: PlateTypeId,
		displayName = "Дипломатический (Тип 9)",
		backgroundColor = Color3.fromRGB(186, 30, 38),
		sheenBottomColor = Color3.fromRGB(158, 24, 32),
		regionBoxColor = nil,
		textColor = Color3.fromRGB(248, 250, 252),
		embossSideColor = Color3.fromRGB(178, 172, 174),
		borderColor = Color3.fromRGB(244, 246, 250),
		dividerColor = Color3.fromRGB(244, 246, 250),
		metalBackColor = Color3.fromRGB(188, 192, 198),
		showRus = true,
		showFlag = false,
	}),
	Transit = table.freeze({
		id = "Transit" :: PlateTypeId,
		displayName = "Транзит (Тип 15)",
		backgroundColor = Color3.fromRGB(244, 246, 248),
		sheenBottomColor = Color3.fromRGB(234, 237, 242),
		regionBoxColor = Color3.fromRGB(244, 188, 32),
		textColor = Color3.fromRGB(14, 15, 18),
		embossSideColor = Color3.fromRGB(62, 66, 74),
		borderColor = Color3.fromRGB(16, 18, 22),
		dividerColor = Color3.fromRGB(16, 18, 22),
		metalBackColor = Color3.fromRGB(198, 204, 212),
		showRus = true,
		showFlag = true,
	}),
}

PlateStyles.DEFAULT_TYPE = "Civilian" :: PlateTypeId
PlateStyles.ASPECT_RATIO = 520 / 112 -- Official GOST R 50577 Type 1 ratio (~4.6429)
PlateStyles.CORNER_RADIUS_RATIO = 12 / 112 -- ~10.7% corner radius matching auto-nomera.ru GOST plate
PlateStyles.DIVIDER_X_RATIO = 0.735 -- Main compartment (~73.5%) vs Region compartment (~26.5%)
PlateStyles.BOLT_LEFT_X_RATIO = 0.048 -- Left mounting hole inside white margin
PlateStyles.BOLT_RIGHT_X_RATIO = 0.955 -- Right mounting hole inside white margin
PlateStyles.BOLT_OFFSET_X_RATIO = 0.452 -- Symmetric fallback offset from center for 3D bolts
PlateStyles.RACK_PLATE_WIDTH = 1.20 -- Stud width of 3D plates displayed on garage storage racks (5 per shelf, 25 per section, 0.22-stud spacing)
PlateStyles.WALL_PLATE_WIDTH = 4.35 -- Stud width of 3D plates showcased on the Wall of Fame

--- Returns the PlateStyleSpec for `plateType`, falling back to Civilian Type 1.
function PlateStyles.get(plateType: string?): PlateStyleSpec
	if plateType and STYLES[plateType] then
		return STYLES[plateType]
	end
	return STYLES.Civilian
end

return table.freeze(PlateStyles)
