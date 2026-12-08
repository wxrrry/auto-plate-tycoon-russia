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
local PlateFormatter = require(PlatesFolder:WaitForChild("PlateFormatter") :: ModuleScript)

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

local function splitThreeLetters(letters: string): (string, string)
	local chars = PlateFormatter.splitLetters(letters)
	local c1 = chars[1] or "А"
	local c23 = (chars[2] or "А") .. (chars[3] or "А")
	return c1, c23
end

--- Creates a responsive Russian GOST license plate widget using `plate_gost_v2`.
function GostPlateWidget.create(options: GostPlateOptions): GostPlateHandle
	local baseZ = options.zIndex or 5
	local showFooter = options.showFooter == true
	local showStarBadge = options.showStarBadge == true
	local initRarity = options.rarity or "Common"

	local root = Instance.new("Frame")
	root.Name = "GostPlate"
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	if options.size then
		root.Size = options.size
	else
		root.Size = UDim2.fromOffset(options.width or 140, options.height or 40)
	end
	root.ZIndex = baseZ

	local plateHeightFrac = if showFooter then 0.77 else 1.0

	-- Optional bottom rounded plate-holder bar ("О Р И Г И Н А Л")
	local footerBar: Frame? = nil
	local footerLabel: TextLabel? = nil
	if showFooter then
		local lip = Instance.new("Frame")
		lip.Name = "PlateHolderLip"
		lip.AnchorPoint = Vector2.new(0.5, 1)
		lip.Position = UDim2.fromScale(0.5, 1)
		lip.Size = UDim2.fromScale(0.975, 0.34)
		lip.BackgroundColor3 = FOOTER_COLORS[initRarity] or FOOTER_COLORS.Common
		lip.BorderSizePixel = 0
		lip.ZIndex = baseZ
		lip.Parent = root

		local lipCorner = Instance.new("UICorner")
		lipCorner.CornerRadius = UDim.new(0.32, 0)
		lipCorner.Parent = lip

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

	-- Main GOST plate bezel using classic plate_frame_9s ("GostPlateFace" kept for PlateCard compat)
	local plateImg = Instance.new("ImageLabel")
	plateImg.Name = "GostPlateFace"
	plateImg.Position = UDim2.fromScale(0, 0)
	plateImg.Size = UDim2.fromScale(1, plateHeightFrac)
	plateImg.ZIndex = baseZ + 2
	local approxH = (options.height or 40) * plateHeightFrac
	local sliceScale = math.clamp(approxH / 68, 0.32, 1.0)
	LaptopAssets.applySlice(plateImg, "plate_frame_9s", sliceScale)
	plateImg.Parent = root

	local glowStroke: UIStroke? = nil
	if options.glowColor then
		local glowFrame = Instance.new("Frame")
		glowFrame.Name = "RarityGlow"
		glowFrame.BackgroundTransparency = 1
		glowFrame.Position = UDim2.fromScale(0.015, 0.04)
		glowFrame.Size = UDim2.fromScale(0.97, 0.92)
		glowFrame.ZIndex = baseZ + 1
		glowFrame.Parent = plateImg

		local gc = Instance.new("UICorner")
		gc.CornerRadius = UDim.new(0.16, 0)
		gc.Parent = glowFrame

		local st = Instance.new("UIStroke")
		st.Color = options.glowColor
		st.Thickness = 1.6
		st.Transparency = 0.2
		st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		st.Parent = glowFrame
		glowStroke = st
	end

	-- Thin vertical GOST divider between main chamber and region chamber
	local divider = Instance.new("Frame")
	divider.Name = "Divider"
	divider.BackgroundColor3 = Color3.fromRGB(22, 26, 34)
	divider.BorderSizePixel = 0
	divider.Position = UDim2.fromScale(0.732, 0.09)
	divider.Size = UDim2.fromScale(0.010, 0.82)
	divider.ZIndex = baseZ + 3
	divider.Parent = plateImg

	local c1, c23 = splitThreeLetters(options.letters)

	-- 1. First letter (smaller raised GOST style)
	local letter1Lbl = Instance.new("TextLabel")
	letter1Lbl.Name = "Letter1"
	letter1Lbl.BackgroundTransparency = 1
	letter1Lbl.AnchorPoint = Vector2.new(0, 1)
	letter1Lbl.Position = UDim2.fromScale(0.068, 0.85)
	letter1Lbl.Size = UDim2.fromScale(0.115, 0.56)
	letter1Lbl.Font = Enum.Font.GothamBold
	letter1Lbl.Text = c1
	letter1Lbl.TextColor3 = Color3.fromRGB(16, 20, 28)
	letter1Lbl.TextScaled = true
	letter1Lbl.ZIndex = baseZ + 4
	letter1Lbl.Parent = plateImg

	-- 2. Center 3 digits (bold & tallest element on Russian GOST plate)
	local digitsLbl = Instance.new("TextLabel")
	digitsLbl.Name = "Digits"
	digitsLbl.BackgroundTransparency = 1
	digitsLbl.AnchorPoint = Vector2.new(0.5, 1)
	digitsLbl.Position = UDim2.fromScale(0.355, 0.89)
	digitsLbl.Size = UDim2.fromScale(0.345, 0.76)
	digitsLbl.Font = Enum.Font.GothamBlack
	digitsLbl.Text = options.digits
	digitsLbl.TextColor3 = Color3.fromRGB(14, 18, 26)
	digitsLbl.TextScaled = true
	digitsLbl.ZIndex = baseZ + 4
	digitsLbl.Parent = plateImg

	-- 3. Right two letters (smaller raised GOST style)
	local letters23Lbl = Instance.new("TextLabel")
	letters23Lbl.Name = "Letters23"
	letters23Lbl.BackgroundTransparency = 1
	letters23Lbl.AnchorPoint = Vector2.new(0, 1)
	letters23Lbl.Position = UDim2.fromScale(0.532, 0.85)
	letters23Lbl.Size = UDim2.fromScale(0.175, 0.56)
	letters23Lbl.Font = Enum.Font.GothamBold
	letters23Lbl.Text = c23
	letters23Lbl.TextColor3 = Color3.fromRGB(16, 20, 28)
	letters23Lbl.TextScaled = true
	letters23Lbl.ZIndex = baseZ + 4
	letters23Lbl.Parent = plateImg

	-- 4. Region number in top of right chamber
	local regionLbl = Instance.new("TextLabel")
	regionLbl.Name = "RegionCode"
	regionLbl.BackgroundTransparency = 1
	regionLbl.Position = UDim2.fromScale(0.752, 0.10)
	regionLbl.Size = UDim2.fromScale(0.200, 0.52)
	regionLbl.Font = Enum.Font.GothamBold
	regionLbl.Text = options.region
	regionLbl.TextColor3 = Color3.fromRGB(16, 20, 28)
	regionLbl.TextScaled = true
	regionLbl.ZIndex = baseZ + 4
	regionLbl.Parent = plateImg

	-- 5. Crisp RUS caption + bordered Russian tricolor flag
	local rusLbl = Instance.new("TextLabel")
	rusLbl.Name = "RusLabel"
	rusLbl.BackgroundTransparency = 1
	rusLbl.Position = UDim2.fromScale(0.752, 0.65)
	rusLbl.Size = UDim2.fromScale(0.092, 0.20)
	rusLbl.Font = Enum.Font.GothamBlack
	rusLbl.Text = "RUS"
	rusLbl.TextColor3 = Color3.fromRGB(52, 60, 74)
	rusLbl.TextScaled = true
	rusLbl.ZIndex = baseZ + 4
	rusLbl.Parent = plateImg

	local flagBox = Instance.new("Frame")
	flagBox.Name = "FlagBox"
	flagBox.BackgroundTransparency = 1
	flagBox.BorderSizePixel = 0
	flagBox.Position = UDim2.fromScale(0.848, 0.655)
	flagBox.Size = UDim2.fromScale(0.095, 0.185)
	flagBox.ZIndex = baseZ + 4
	flagBox.Parent = plateImg

	local flagStroke = Instance.new("UIStroke")
	flagStroke.Color = Color3.fromRGB(40, 46, 58)
	flagStroke.Thickness = 1
	flagStroke.Parent = flagBox

	local flagColors = {
		Color3.fromRGB(255, 255, 255),
		Color3.fromRGB(0, 57, 166),
		Color3.fromRGB(213, 43, 30),
	}
	for fi, fCol in flagColors do
		local stripe = Instance.new("Frame")
		stripe.BorderSizePixel = 0
		stripe.BackgroundColor3 = fCol
		stripe.Position = UDim2.fromScale(0, (fi - 1) / 3)
		stripe.Size = UDim2.fromScale(1, 1 / 3 + 0.02)
		stripe.ZIndex = baseZ + 4
		stripe.Parent = flagBox
	end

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
		local n1, n23 = splitThreeLetters(letters)
		letter1Lbl.Text = n1
		digitsLbl.Text = digits
		letters23Lbl.Text = n23
		regionLbl.Text = region

		local rKey = rarityId or initRarity
		if footerBar then
			footerBar.BackgroundColor3 = FOOTER_COLORS[rKey] or FOOTER_COLORS.Common
		end
		if footerLabel and footerText then
			footerLabel.Text = footerText
		end
		if starBadge then
			starBadge.ImageColor3 = STAR_BADGE_COLORS[rKey] or STAR_BADGE_COLORS.Common
		end
		if glowStroke and glowColorOverride then
			glowStroke.Color = glowColorOverride
		end
	end

	return {
		root = root,
		setPlate = setPlate,
	}
end

return table.freeze(GostPlateWidget)
