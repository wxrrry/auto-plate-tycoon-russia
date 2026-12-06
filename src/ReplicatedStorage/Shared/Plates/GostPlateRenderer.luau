--!strict
--[[
	GostPlateRenderer: Renders an authentic 1:1 Russian GOST R 50577 license plate
	(black stamped outer border, mounting rivets, small 1st letter + large 3 digits +
	small 2nd & 3rd letters, vertical divider, region code, "RUS" label, and tricolor flag).
	Shared between Client UI (PlateCard / Inspector) and Server 3D SurfaceGuis.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PlatesFolder = Shared:WaitForChild("Plates")
local PlateFormatter = require(PlatesFolder:WaitForChild("PlateFormatter") :: ModuleScript)

export type GostPlateStyle = {
	compact: boolean?,
	large: boolean?,
	rarityBorderColor: Color3?,
	useScaleLayout: boolean?, -- True for 3D SurfaceGuis that scale to CanvasSize
}

local GostPlateRenderer = {}

local PLATE_BG = Color3.fromRGB(244, 246, 250)
local STAMP_BLACK = Color3.fromRGB(16, 18, 22)
local RIVET_COLOR = Color3.fromRGB(154, 160, 170)

local function addCorner(parent: GuiObject, radius: UDim)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = radius
	corner.Parent = parent
end

local function addStroke(parent: GuiObject, color: Color3, thickness: number)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
end

local function makeCharLabel(
	parent: Instance,
	name: string,
	text: string,
	posXScale: number,
	posYScale: number,
	sizeXScale: number,
	sizeYScale: number,
	scaledText: boolean,
	pixelSize: number
): TextLabel
	local lbl = Instance.new("TextLabel")
	lbl.Name = name
	lbl.BackgroundTransparency = 1
	lbl.Position = UDim2.fromScale(posXScale, posYScale)
	lbl.Size = UDim2.fromScale(sizeXScale, sizeYScale)
	lbl.Text = text
	lbl.TextColor3 = STAMP_BLACK
	lbl.Font = Enum.Font.GothamBold
	if scaledText then
		lbl.TextScaled = true
	else
		lbl.TextSize = pixelSize
	end
	lbl.TextXAlignment = Enum.TextXAlignment.Center
	lbl.TextYAlignment = Enum.TextYAlignment.Bottom
	lbl.Parent = parent
	return lbl
end

--- Populates `container` with a 1:1 GOST R 50577 Russian license plate graphic.
function GostPlateRenderer.populateInto(
	container: Frame,
	letters: string,
	digits: string,
	region: string,
	style: GostPlateStyle?
)
	local opts = style or {}
	local isCompact = opts.compact == true
	local isLarge = opts.large == true
	local useScale = opts.useScaleLayout == true

	-- Subtle metallic stamping sheen across the plate surface
	local sheen = Instance.new("UIGradient")
	sheen.Rotation = 90
	sheen.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(246, 248, 252)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(224, 229, 238)),
	})
	sheen.Parent = container

	-- Inner black stamped GOST frame inset slightly from the white edge
	local innerFrame = Instance.new("Frame")
	innerFrame.Name = "StampedBorder"
	innerFrame.BackgroundColor3 = PLATE_BG
	innerFrame.BackgroundTransparency = 1
	innerFrame.Position = UDim2.fromScale(0.015, 0.06)
	innerFrame.Size = UDim2.fromScale(0.97, 0.88)
	innerFrame.Parent = container

	addCorner(innerFrame, if useScale then UDim.new(0.12, 0) else UDim.new(0, 4))
	addStroke(innerFrame, opts.rarityBorderColor or STAMP_BLACK, if useScale then 3 elseif isLarge then 2 else 1.5)

	-- Two round mounting screw rivets (left and right margins)
	for _, xScale in { 0.025, 0.955 } do
		local rivet = Instance.new("Frame")
		rivet.Name = "MountingRivet"
		rivet.BackgroundColor3 = RIVET_COLOR
		rivet.BorderSizePixel = 0
		rivet.AnchorPoint = Vector2.new(0.5, 0.5)
		rivet.Position = UDim2.fromScale(xScale, 0.5)
		rivet.Size = if useScale then UDim2.fromScale(0.022, 0.14) else UDim2.fromOffset(4, 4)
		addCorner(rivet, UDim.new(1, 0))
		addStroke(rivet, Color3.fromRGB(92, 98, 108), 1)
		rivet.Parent = innerFrame
	end

	-- Left 71%: GOST character layout (small letter + LARGE 3 digits + small 2 letters)
	local chars = PlateFormatter.splitLetters(letters)
	local l1 = chars[1] or "А"
	local l2 = chars[2] or "А"
	local l3 = chars[3] or "А"

	local d1 = string.sub(digits, 1, 1)
	local d2 = string.sub(digits, 2, 2)
	local d3 = string.sub(digits, 3, 3)

	local letterPx = if isLarge then 21 elseif isCompact then 14 else 17
	local digitPx = if isLarge then 28 elseif isCompact then 18 else 23

	local leftZone = Instance.new("Frame")
	leftZone.Name = "MainComboZone"
	leftZone.BackgroundTransparency = 1
	leftZone.Position = UDim2.fromScale(0.05, 0.04)
	leftZone.Size = UDim2.fromScale(0.64, 0.90)
	leftZone.Parent = innerFrame

	-- GOST proportions: first letter smaller on baseline, 3 taller digits, 2 smaller letters
	makeCharLabel(leftZone, "L1", l1, 0.00, 0.19, 0.15, 0.68, useScale, letterPx)
	makeCharLabel(leftZone, "D1", d1, 0.16, 0.04, 0.17, 0.85, useScale, digitPx)
	makeCharLabel(leftZone, "D2", d2, 0.33, 0.04, 0.17, 0.85, useScale, digitPx)
	makeCharLabel(leftZone, "D3", d3, 0.50, 0.04, 0.17, 0.85, useScale, digitPx)
	makeCharLabel(leftZone, "L2", l2, 0.68, 0.19, 0.15, 0.68, useScale, letterPx)
	makeCharLabel(leftZone, "L3", l3, 0.83, 0.19, 0.15, 0.68, useScale, letterPx)

	-- Full-height vertical stamped divider separating main combo and region box
	local divider = Instance.new("Frame")
	divider.Name = "GostDivider"
	divider.BackgroundColor3 = STAMP_BLACK
	divider.BorderSizePixel = 0
	divider.Position = UDim2.fromScale(0.705, 0)
	divider.Size = UDim2.new(0, if useScale then 3 else 1.8, 1, 0)
	divider.Parent = innerFrame

	-- Right ~29%: Region code + RUS + Russian tricolor flag
	local regionBox = Instance.new("Frame")
	regionBox.Name = "RegionBox"
	regionBox.BackgroundTransparency = 1
	regionBox.Position = UDim2.fromScale(0.715, 0.02)
	regionBox.Size = UDim2.fromScale(0.24, 0.96)
	regionBox.Parent = innerFrame

	local regLabel = Instance.new("TextLabel")
	regLabel.Name = "RegionCode"
	regLabel.BackgroundTransparency = 1
	regLabel.Position = UDim2.fromScale(0, 0.02)
	regLabel.Size = UDim2.fromScale(1, 0.58)
	regLabel.Text = region
	regLabel.TextColor3 = STAMP_BLACK
	regLabel.Font = Enum.Font.GothamBold
	if useScale then
		regLabel.TextScaled = true
	else
		regLabel.TextSize = if isLarge then 18 elseif isCompact then 12 else 14
	end
	regLabel.Parent = regionBox

	local rusRow = Instance.new("Frame")
	rusRow.Name = "RusRow"
	rusRow.BackgroundTransparency = 1
	rusRow.Position = UDim2.fromScale(0.04, 0.60)
	rusRow.Size = UDim2.fromScale(0.92, 0.34)
	rusRow.Parent = regionBox

	local rusText = Instance.new("TextLabel")
	rusText.Name = "RusLabel"
	rusText.BackgroundTransparency = 1
	rusText.Size = UDim2.fromScale(0.52, 1)
	rusText.Text = "RUS"
	rusText.TextColor3 = STAMP_BLACK
	rusText.Font = Enum.Font.GothamBold
	if useScale then
		rusText.TextScaled = true
	else
		rusText.TextSize = if isLarge then 10 elseif isCompact then 7 else 8
	end
	rusText.Parent = rusRow

	local flag = Instance.new("Frame")
	flag.Name = "TricolorFlag"
	flag.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	flag.BorderSizePixel = 0
	flag.Position = UDim2.fromScale(0.55, 0.14)
	flag.Size = UDim2.fromScale(0.43, 0.72)
	addStroke(flag, Color3.fromRGB(48, 52, 60), 1)
	flag.Parent = rusRow

	local stripeColors = {
		Color3.fromRGB(255, 255, 255),
		Color3.fromRGB(0, 57, 166),
		Color3.fromRGB(213, 43, 30),
	}
	for i, c in stripeColors do
		local stripe = Instance.new("Frame")
		stripe.Name = `Stripe_{i}`
		stripe.BackgroundColor3 = c
		stripe.BorderSizePixel = 0
		stripe.Position = UDim2.fromScale(0, (i - 1) / 3)
		stripe.Size = UDim2.fromScale(1, 1 / 3)
		stripe.Parent = flag
	end
end

--- Creates a standalone UI Frame containing a 1:1 Russian GOST plate strip.
function GostPlateRenderer.createPlateFrame(
	letters: string,
	digits: string,
	region: string,
	style: GostPlateStyle?
): Frame
	local opts = style or {}
	local isCompact = opts.compact == true
	local isLarge = opts.large == true

	local plateFrame = Instance.new("Frame")
	plateFrame.Name = "GostPlate"
	plateFrame.BackgroundColor3 = PLATE_BG
	plateFrame.BorderSizePixel = 0
	plateFrame.Size = UDim2.new(1, 0, 0, if isLarge then 56 elseif isCompact then 34 else 42)

	addCorner(plateFrame, UDim.new(0, if isLarge then 6 else 5))
	addStroke(plateFrame, Color3.fromRGB(36, 40, 48), 1)

	GostPlateRenderer.populateInto(plateFrame, letters, digits, region, opts)
	return plateFrame
end

return GostPlateRenderer
