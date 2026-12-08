--!strict
--[[
	GostPlateWidget: Shared stylized Russian GOST license plate UI component.
	Renders glossy metallic chrome-black bezel with two independent rounded white
	enamel chambers, authentic small-letter / tall-digit GOST spacing, bordered
	Russian tricolor, optional dark prestige plate-holder lip ("О Р И Г И Н А Л"),
	and optional top-left rarity star circle badge.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PlatesFolder = Shared:WaitForChild("Plates")
local PlateGuiBuilder = require(PlatesFolder:WaitForChild("PlateGuiBuilder") :: ModuleScript)
local PlateStyles = require(PlatesFolder:WaitForChild("PlateStyles") :: ModuleScript)

local UIFolder = script.Parent.Parent
local LaptopFolder = UIFolder:WaitForChild("Laptop")
local LaptopAssets = require(LaptopFolder:WaitForChild("LaptopAssets") :: ModuleScript)

export type GostPlateOptions = {
	width: number?,
	height: number?,
	size: UDim2?,
	letters: string,
	digits: string,
	region: string,
	plateType: string?,
	rarity: string?,
	showFooter: boolean?,
	footerText: string?,
	showStarBadge: boolean?,
	glowColor: Color3?,
	zIndex: number?,
}

export type GostPlateHandle = {
	root: Frame,
	setPlate: (
		letters: string,
		digits: string,
		region: string,
		rarityId: string?,
		footerText: string?,
		glowColorOverride: Color3?
	) -> (),
}

local FOOTER_COLORS: { [string]: Color3 } = {
	Common = Color3.fromRGB(36, 44, 58),
	Uncommon = Color3.fromRGB(20, 54, 36),
	Rare = Color3.fromRGB(22, 44, 76),
	Epic = Color3.fromRGB(48, 24, 72),
	Legendary = Color3.fromRGB(72, 46, 12),
	Mythic = Color3.fromRGB(76, 30, 32),
}

local STAR_BADGE_COLORS: { [string]: Color3 } = {
	Common = Color3.fromRGB(148, 163, 184),
	Uncommon = Color3.fromRGB(74, 222, 128),
	Rare = Color3.fromRGB(56, 189, 248),
	Epic = Color3.fromRGB(168, 85, 247),
	Legendary = Color3.fromRGB(251, 191, 36),
	Mythic = Color3.fromRGB(255, 84, 79),
}

local GostPlateWidget = {}

--- Creates a responsive Russian GOST license plate widget backed by `PlateGuiBuilder.buildFace`
--- so all UI plates match the 3D world GOST plates 1-to-1.
function GostPlateWidget.create(options: GostPlateOptions): GostPlateHandle
	local baseZ = options.zIndex or 5
	local showFooter = options.showFooter == true
	local showStarBadge = options.showStarBadge == true
	local initRarity = options.rarity or "Common"
	local approxH = options.height or 40
	local isLarge = approxH >= 60

	local root = Instance.new("Frame")
	root.Name = "GostPlate"
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	if options.size then
		root.Size = options.size
	else
		root.Size = UDim2.fromOffset(options.width or 140, approxH)
	end
	root.ZIndex = baseZ

	local plateHeightFrac = if showFooter then 0.77 else 1.0
	local initGlowColor = options.glowColor or STAR_BADGE_COLORS[initRarity] or STAR_BADGE_COLORS.Common

	-- Soft rarity aura behind the plate ("эффект сзади номера")
	local backGlowOuter: Frame? = nil
	local backGlowInner: Frame? = nil
	if options.glowColor then
		local padOutX = if isLarge then 18 else 8
		local padOutY = if isLarge then 14 else 6
		local gOuter = Instance.new("Frame")
		gOuter.Name = "BackGlowOuter"
		gOuter.AnchorPoint = Vector2.new(0.5, 0.5)
		gOuter.Position = UDim2.fromScale(0.5, plateHeightFrac * 0.5)
		gOuter.Size = UDim2.new(1, padOutX, plateHeightFrac, padOutY)
		gOuter.BackgroundColor3 = initGlowColor
		gOuter.BackgroundTransparency = if isLarge then 0.66 else 0.76
		gOuter.BorderSizePixel = 0
		gOuter.ZIndex = math.max(1, baseZ - 1)
		gOuter.Parent = root

		local oc = Instance.new("UICorner")
		oc.CornerRadius = UDim.new(0.24, 0)
		oc.Parent = gOuter

		local padInX = if isLarge then 8 else 4
		local padInY = if isLarge then 6 else 3
		local gInner = Instance.new("Frame")
		gInner.Name = "BackGlowInner"
		gInner.AnchorPoint = Vector2.new(0.5, 0.5)
		gInner.Position = UDim2.fromScale(0.5, plateHeightFrac * 0.5)
		gInner.Size = UDim2.new(1, padInX, plateHeightFrac, padInY)
		gInner.BackgroundColor3 = initGlowColor
		gInner.BackgroundTransparency = if isLarge then 0.44 else 0.58
		gInner.BorderSizePixel = 0
		gInner.ZIndex = baseZ
		gInner.Parent = root

		local ic = Instance.new("UICorner")
		ic.CornerRadius = UDim.new(0.20, 0)
		ic.Parent = gInner

		backGlowOuter = gOuter
		backGlowInner = gInner
	end

	-- Optional bottom rounded plate-holder bar ("О Р И Г И Н А Л")
	local footerBar: Frame? = nil
	local footerLabel: TextLabel? = nil
	local footerStroke: UIStroke? = nil
	if showFooter then
		local lip = Instance.new("Frame")
		lip.Name = "PlateHolderLip"
		lip.AnchorPoint = Vector2.new(0.5, 1)
		lip.Position = UDim2.fromScale(0.5, 1)
		lip.Size = UDim2.fromScale(0.975, 0.34)
		local baseFooter = FOOTER_COLORS[initRarity] or FOOTER_COLORS.Common
		lip.BackgroundColor3 = baseFooter:Lerp(initGlowColor, 0.25)
		lip.BorderSizePixel = 0
		lip.ZIndex = baseZ
		lip.Parent = root

		local lipCorner = Instance.new("UICorner")
		lipCorner.CornerRadius = UDim.new(0.32, 0)
		lipCorner.Parent = lip

		if options.glowColor then
			local lSt = Instance.new("UIStroke")
			lSt.Color = initGlowColor
			lSt.Thickness = if isLarge then 2.0 else 1.2
			lSt.Transparency = 0.22
			lSt.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
			lSt.Parent = lip
			footerStroke = lSt
		end

		local lipText = Instance.new("TextLabel")
		lipText.Name = "FooterText"
		lipText.BackgroundTransparency = 1
		lipText.Position = UDim2.fromScale(0.04, 0.30)
		lipText.Size = UDim2.fromScale(0.92, 0.64)
		lipText.Font = Enum.Font.GothamBlack
		lipText.Text = options.footerText or "О Р И Г И Н А Л"
		lipText.TextColor3 = Color3.fromRGB(250, 204, 21)
		lipText.TextScaled = true
		lipText.ZIndex = baseZ + 1
		lipText.Parent = lip

		local fMax = Instance.new("UITextSizeConstraint")
		fMax.MinTextSize = 6
		fMax.MaxTextSize = 18
		fMax.Parent = lipText

		footerBar = lip
		footerLabel = lipText
	end

	local plateHost = Instance.new("Frame")
	plateHost.Name = "PlateHost"
	plateHost.BackgroundTransparency = 1
	plateHost.BorderSizePixel = 0
	plateHost.Position = UDim2.fromScale(0, 0)
	plateHost.Size = UDim2.fromScale(1, plateHeightFrac)
	plateHost.ZIndex = baseZ + 2
	plateHost.Parent = root

	local glowStroke: UIStroke? = nil
	if options.glowColor then
		local glowFrame = Instance.new("Frame")
		glowFrame.Name = "RarityGlow"
		glowFrame.BackgroundTransparency = 1
		glowFrame.Position = UDim2.fromScale(0, 0)
		glowFrame.Size = UDim2.fromScale(1, 1)
		glowFrame.ZIndex = baseZ + 3
		glowFrame.Parent = plateHost

		local gc = Instance.new("UICorner")
		gc.CornerRadius = UDim.new(PlateStyles.CORNER_RADIUS_RATIO, 0)
		gc.Parent = glowFrame

		local st = Instance.new("UIStroke")
		st.Color = initGlowColor
		st.Thickness = if isLarge then 3.2 else 2.0
		st.Transparency = 0.05
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		st.Parent = glowFrame
		glowStroke = st
	end

	local function renderFace(letters: string, digits: string, region: string)
		local oldFace = plateHost:FindFirstChild("GostPlateFace")
		if oldFace then
			oldFace:Destroy()
		end
		local face = PlateGuiBuilder.buildFace(plateHost, {
			letters = letters,
			digits = digits,
			region = region,
			plateType = options.plateType,
			renderMode = "Full",
			glyphStrokeThickness = 0,
			showBoltHoles = false,
			showHolograms = isLarge,
			borderThicknessScale = if isLarge then 2.2 elseif approxH >= 40 then 1.9 else 1.5,
		})
		face.AnchorPoint = Vector2.new(0.5, 0.5)
		face.Position = UDim2.fromScale(0.5, 0.5)
		face.ZIndex = baseZ + 2

		local aspect = Instance.new("UIAspectRatioConstraint")
		aspect.AspectRatio = PlateStyles.ASPECT_RATIO
		aspect.AspectType = Enum.AspectType.FitWithinMaxSize
		aspect.Parent = face
	end

	renderFace(options.letters, options.digits, options.region)

	-- Optional top-left circular rarity star badge
	local starBadge: ImageLabel? = nil
	if showStarBadge then
		local badge = Instance.new("ImageLabel")
		badge.Name = "RarityStarBadge"
		badge.BackgroundTransparency = 1
		badge.AnchorPoint = Vector2.new(0.5, 0.5)
		badge.Position = UDim2.fromScale(0.036, 0.14)
		badge.SizeConstraint = Enum.SizeConstraint.RelativeYY
		badge.Size = UDim2.fromScale(0.42, 0.42)
		badge.Image = LaptopAssets.IMAGES.plate_star_badge
		badge.ImageColor3 = STAR_BADGE_COLORS[initRarity] or STAR_BADGE_COLORS.Common
		badge.ScaleType = Enum.ScaleType.Fit
		badge.ZIndex = baseZ + 6
		badge.Parent = root
		starBadge = badge
	end

	local function setPlate(
		letters: string,
		digits: string,
		region: string,
		rarityId: string?,
		footerText: string?,
		glowColorOverride: Color3?
	)
		renderFace(letters, digits, region)

		local rKey = rarityId or initRarity
		local activeCol = glowColorOverride or STAR_BADGE_COLORS[rKey] or initGlowColor
		if footerBar then
			local baseFooter = FOOTER_COLORS[rKey] or FOOTER_COLORS.Common
			footerBar.BackgroundColor3 = baseFooter:Lerp(activeCol, 0.25)
		end
		if footerStroke then
			footerStroke.Color = activeCol
		end
		if footerLabel and footerText then
			footerLabel.Text = footerText
		end
		if starBadge then
			starBadge.ImageColor3 = STAR_BADGE_COLORS[rKey] or STAR_BADGE_COLORS.Common
		end
		if glowStroke then
			glowStroke.Color = activeCol
		end
		if backGlowOuter then
			backGlowOuter.BackgroundColor3 = activeCol
		end
		if backGlowInner then
			backGlowInner.BackgroundColor3 = activeCol
		end
	end

	return {
		root = root,
		setPlate = setPlate,
	}
end

return table.freeze(GostPlateWidget)
