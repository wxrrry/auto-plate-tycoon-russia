--!strict
--[[
	PlateCard: Signature Russian GOST license plate card component used across
	Home, Roll Reveal, and Collection pages. Renders authentic stamped plate
	graphics paired with rarity-driven styling and optional reveal animations.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")
local PlatesFolder = Shared:WaitForChild("Plates")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)
local PlateFormatter = require(PlatesFolder:WaitForChild("PlateFormatter") :: ModuleScript)

local Theme = require(script.Parent.Parent:WaitForChild("Theme") :: ModuleScript)

type PlateRecord = GameTypes.PlateRecord

export type PlateCardOptions = {
	plate: PlateRecord,
	statusText: string?,
	statusColor: Color3?,
	selected: boolean?,
	compact: boolean?,
	layoutOrder: number?,
	onClick: ((plate: PlateRecord) -> ())?,
}

local REVEAL_TWEEN_INFO = TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local HIGH_RARITY_GLOW_INFO = TweenInfo.new(0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.Out, 1, true)

local PlateCard = {}

local function isRareOrBetter(rarity: string): boolean
	return rarity == "Rare" or rarity == "Epic" or rarity == "Legendary"
end

--- Builds an authentic Russian GOST-style license plate miniature UI element.
function PlateCard.createGostPlateStrip(letters: string, digits: string, region: string, compact: boolean?): Frame
	local isCompact = compact == true

	local plateFrame = Instance.new("Frame")
	plateFrame.Name = "GostPlate"
	plateFrame.BackgroundColor3 = Color3.fromRGB(238, 241, 246)
	plateFrame.BorderSizePixel = 0
	plateFrame.Size = UDim2.new(1, 0, 0, if isCompact then 34 else 42)

	Theme.addCorner(plateFrame, UDim.new(0, 5))
	Theme.addStroke(plateFrame, Color3.fromRGB(28, 32, 38), 1.5, 0)

	local mainText = PlateFormatter.formatMain(letters, digits)

	local numLabel = Instance.new("TextLabel")
	numLabel.Name = "MainCombo"
	numLabel.BackgroundTransparency = 1
	numLabel.Position = UDim2.new(0, 8, 0, 0)
	numLabel.Size = UDim2.new(0.68, -10, 1, 0)
	numLabel.Text = mainText
	numLabel.TextColor3 = Color3.fromRGB(16, 18, 22)
	numLabel.Font = Theme.Fonts.Bold
	numLabel.TextSize = if isCompact then 15 else 19
	numLabel.TextXAlignment = Enum.TextXAlignment.Center
	numLabel.TextTruncate = Enum.TextTruncate.AtEnd
	numLabel.Parent = plateFrame

	local divider = Instance.new("Frame")
	divider.Name = "Divider"
	divider.BackgroundColor3 = Color3.fromRGB(36, 40, 48)
	divider.BorderSizePixel = 0
	divider.Position = UDim2.fromScale(0.69, 0.1)
	divider.Size = UDim2.new(0, 1.5, 0.8, 0)
	divider.Parent = plateFrame

	local regionBox = Instance.new("Frame")
	regionBox.Name = "RegionBox"
	regionBox.BackgroundTransparency = 1
	regionBox.Position = UDim2.fromScale(0.70, 0)
	regionBox.Size = UDim2.fromScale(0.30, 1)
	regionBox.Parent = plateFrame

	local regLabel = Instance.new("TextLabel")
	regLabel.Name = "RegionCode"
	regLabel.BackgroundTransparency = 1
	regLabel.Position = UDim2.fromOffset(0, 2)
	regLabel.Size = UDim2.new(1, 0, 0.62, 0)
	regLabel.Text = region
	regLabel.TextColor3 = Color3.fromRGB(16, 18, 22)
	regLabel.Font = Theme.Fonts.Bold
	regLabel.TextSize = if isCompact then 12 else 14
	regLabel.Parent = regionBox

	local rusRow = Instance.new("Frame")
	rusRow.Name = "RusRow"
	rusRow.BackgroundTransparency = 1
	rusRow.Position = UDim2.fromScale(0.1, 0.62)
	rusRow.Size = UDim2.fromScale(0.8, 0.30)
	rusRow.Parent = regionBox

	local rusText = Instance.new("TextLabel")
	rusText.Name = "Rus"
	rusText.BackgroundTransparency = 1
	rusText.Size = UDim2.fromScale(0.54, 1)
	rusText.Text = "RUS"
	rusText.TextColor3 = Color3.fromRGB(24, 28, 34)
	rusText.Font = Theme.Fonts.Bold
	rusText.TextSize = 8
	rusText.Parent = rusRow

	-- Tiny stylized tricolor bar
	local flag = Instance.new("Frame")
	flag.Name = "Flag"
	flag.BackgroundTransparency = 1
	flag.Position = UDim2.fromScale(0.56, 0.15)
	flag.Size = UDim2.fromScale(0.42, 0.7)
	flag.Parent = rusRow

	local stripeColors = {
		Color3.fromRGB(255, 255, 255),
		Color3.fromRGB(28, 86, 198),
		Color3.fromRGB(210, 44, 44),
	}
	for i, c in stripeColors do
		local stripe = Instance.new("Frame")
		stripe.BackgroundColor3 = c
		stripe.BorderSizePixel = 0
		stripe.Position = UDim2.fromScale(0, (i - 1) / 3)
		stripe.Size = UDim2.fromScale(1, 1 / 3)
		stripe.Parent = flag
	end

	return plateFrame
end

--- Builds an interactive plate card with rarity visuals, status pill, and reveal animation hook.
function PlateCard.create(options: PlateCardOptions): (Frame, (delaySeconds: number) -> ())
	local plate = options.plate
	local rarityColor = Theme.getRarityColor(plate.rarity)
	local raritySpec = EconomyConfig.RARITIES[plate.rarity]
	local rarityName = if raritySpec then raritySpec.displayName else plate.rarity
	local highRarity = isRareOrBetter(plate.rarity)
	local isCompact = options.compact == true

	local wrapper = Instance.new("Frame")
	wrapper.Name = `PlateCard_{plate.id}`
	wrapper.BackgroundTransparency = 1
	wrapper.Size = UDim2.fromOffset(if isCompact then 178 else 210, if isCompact then 104 else 124)
	wrapper.LayoutOrder = options.layoutOrder or 0

	local card = Instance.new("CanvasGroup")
	card.Name = "CardGroup"
	card.Size = UDim2.fromScale(1, 1)
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.BackgroundColor3 = if options.selected
		then Color3.fromRGB(40, 54, 72)
		elseif highRarity then Color3.fromRGB(32, 38, 48)
		else Theme.Colors.SurfaceElevated
	card.BorderSizePixel = 0
	card.Parent = wrapper

	Theme.addCorner(card, Theme.Radii.Medium)
	local stroke = Theme.addStroke(
		card,
		if options.selected then Theme.Colors.AccentAmber else rarityColor,
		if options.selected or highRarity then 2 else 1,
		if options.selected then 0 elseif highRarity then 0.08 else 0.35
	)
	Theme.addPadding(card, 8, 10)

	-- Top row: rarity tag + lock/status
	local topRow = Instance.new("Frame")
	topRow.Name = "TopRow"
	topRow.BackgroundTransparency = 1
	topRow.Size = UDim2.new(1, 0, 0, 18)
	topRow.Parent = card

	local rarityDot = Instance.new("Frame")
	rarityDot.Name = "RarityDot"
	rarityDot.Size = UDim2.fromOffset(7, 7)
	rarityDot.Position = UDim2.fromOffset(0, 5)
	rarityDot.BackgroundColor3 = rarityColor
	rarityDot.BorderSizePixel = 0
	Theme.addCorner(rarityDot, Theme.Radii.Pill)
	rarityDot.Parent = topRow

	local rarityLbl = Instance.new("TextLabel")
	rarityLbl.Name = "RarityLabel"
	rarityLbl.BackgroundTransparency = 1
	rarityLbl.Position = UDim2.fromOffset(12, 0)
	rarityLbl.Size = UDim2.new(0.65, -12, 1, 0)
	rarityLbl.Text = string.upper(rarityName)
	rarityLbl.TextColor3 = rarityColor
	rarityLbl.Font = Theme.Fonts.Bold
	rarityLbl.TextSize = 10
	rarityLbl.TextXAlignment = Enum.TextXAlignment.Left
	rarityLbl.Parent = topRow

	if plate.locked == true then
		local lockLbl = Instance.new("TextLabel")
		lockLbl.Name = "LockTag"
		lockLbl.BackgroundTransparency = 1
		lockLbl.Position = UDim2.fromScale(0.65, 0)
		lockLbl.Size = UDim2.fromScale(0.35, 1)
		lockLbl.Text = "ЗАМОК"
		lockLbl.TextColor3 = Theme.Colors.AccentAmber
		lockLbl.Font = Theme.Fonts.Bold
		lockLbl.TextSize = 9
		lockLbl.TextXAlignment = Enum.TextXAlignment.Right
		lockLbl.Parent = topRow
	end

	-- Plate strip
	local strip = PlateCard.createGostPlateStrip(plate.letters, plate.digits, plate.region, isCompact)
	strip.Position = UDim2.fromOffset(0, 22)
	strip.Parent = card

	-- Bottom info row: region name + status pill
	local bottomY = if isCompact then 62 else 70
	local regionName = PlateFormatter.getRegionName(plate.region)
	local regionLbl = Instance.new("TextLabel")
	regionLbl.Name = "RegionName"
	regionLbl.BackgroundTransparency = 1
	regionLbl.Position = UDim2.fromOffset(0, bottomY)
	regionLbl.Size = UDim2.new(1, 0, 0, 14)
	regionLbl.Text = `{regionName} ({plate.region})`
	regionLbl.TextColor3 = Theme.Colors.TextSecondary
	regionLbl.Font = Theme.Fonts.SemiBold
	regionLbl.TextSize = 10
	regionLbl.TextXAlignment = Enum.TextXAlignment.Left
	regionLbl.TextTruncate = Enum.TextTruncate.AtEnd
	regionLbl.Parent = card

	local statusText = options.statusText
	if not statusText then
		if plate.placement then
			statusText = if plate.placement.kind == "Wall"
				then `Стена · место №{plate.placement.slot}`
				else `Стеллаж · слот №{plate.placement.slot}`
		else
			statusText = "В коллекции"
		end
	end

	local statusLbl = Instance.new("TextLabel")
	statusLbl.Name = "StatusText"
	statusLbl.BackgroundTransparency = 1
	statusLbl.Position = UDim2.fromOffset(0, bottomY + 15)
	statusLbl.Size = UDim2.new(1, 0, 0, 14)
	statusLbl.Text = statusText
	statusLbl.TextColor3 = options.statusColor
		or (if plate.placement then Theme.Colors.Success else Theme.Colors.TextMuted)
	statusLbl.Font = Theme.Fonts.Bold
	statusLbl.TextSize = 10
	statusLbl.TextXAlignment = Enum.TextXAlignment.Left
	statusLbl.TextTruncate = Enum.TextTruncate.AtEnd
	statusLbl.Parent = card

	if options.onClick then
		local clickHandler = options.onClick
		local clickBtn = Instance.new("TextButton")
		clickBtn.Name = "ClickOverlay"
		clickBtn.BackgroundTransparency = 1
		clickBtn.Text = ""
		clickBtn.Size = UDim2.fromScale(1, 1)
		clickBtn.ZIndex = 5
		clickBtn.Parent = card
		clickBtn.Activated:Connect(function()
			clickHandler(plate)
		end)
	end

	local function playRevealAnimation(delaySeconds: number)
		card.GroupTransparency = 1
		card.Size = UDim2.fromScale(0.84, 0.84)
		task.delay(delaySeconds, function()
			if not card.Parent then
				return
			end
			local tween = TweenService:Create(card, REVEAL_TWEEN_INFO, {
				GroupTransparency = 0,
				Size = UDim2.fromScale(1, 1),
			})
			tween:Play()
			if highRarity then
				local originalThickness = stroke.Thickness
				stroke.Thickness = 3
				local glow = TweenService:Create(stroke, HIGH_RARITY_GLOW_INFO, {
					Thickness = originalThickness,
				})
				glow:Play()
			end
		end)
	end

	return wrapper, playRevealAnimation
end

return PlateCard
