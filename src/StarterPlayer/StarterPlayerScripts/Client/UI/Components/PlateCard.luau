--!strict
--[[
	PlateCard: Signature Russian GOST license plate card component used across
	Roll Reveal and Collection pages. Renders authentic stamped plate graphics
	paired with rarity-driven styling, fx_sunburst for Rare+, approx sell price,
	combo trait tags, and smooth Quad/Sine reveal animations.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")
local PlatesFolder = Shared:WaitForChild("Plates")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)
local PlateEvaluator = require(PlatesFolder:WaitForChild("PlateEvaluator") :: ModuleScript)
local PlateFormatter = require(PlatesFolder:WaitForChild("PlateFormatter") :: ModuleScript)
local PlateGuiBuilder = require(PlatesFolder:WaitForChild("PlateGuiBuilder") :: ModuleScript)
local PlateStyles = require(PlatesFolder:WaitForChild("PlateStyles") :: ModuleScript)

local Theme = require(script.Parent.Parent:WaitForChild("Theme") :: ModuleScript)
local UiIcons = require(script.Parent:WaitForChild("UiIcons") :: ModuleScript)

type PlateRecord = GameTypes.PlateRecord

export type PlateCardOptions = {
	plate: PlateRecord,
	statusText: string?,
	statusColor: Color3?,
	selected: boolean?,
	compact: boolean?,
	layoutOrder: number?,
	onClick: ((plate: PlateRecord) -> ())?,
	showSunburst: boolean?,
	showApproxPrice: boolean?,
	approxPrice: number?,
	showComboTags: boolean?,
}

local REVEAL_TWEEN_INFO = TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local HIGH_RARITY_GLOW_INFO = TweenInfo.new(0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.Out, 1, true)
local SUNBURST_PULSE_INFO = TweenInfo.new(1.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)

local PlateCard = {}

local function isRareOrBetter(rarity: string): boolean
	return rarity == "Rare" or rarity == "Epic" or rarity == "Legendary"
end

--- Computes local manual sell price and combo trait tags matching EconomyService.
function PlateCard.getApproxSellPrice(plate: PlateRecord): (number, { string })
	local eval = PlateEvaluator.evaluate(plate.letters, plate.digits, plate.region)
	local bonusTraitCount = math.max(0, #eval.tags - 1)
	local price = EconomyConfig.getPlateSellPrice(plate.rarity, nil, false, bonusTraitCount) or 0
	return price, eval.tags
end

--- Builds an authentic Russian GOST-style license plate miniature UI element (1-to-1 with 3D model).
function PlateCard.createGostPlateStrip(
	letters: string,
	digits: string,
	region: string,
	compact: boolean?,
	largeOrPlateType: (boolean | string)?,
	plateTypeArg: string?
): Frame
	local isCompact = compact == true
	local isLarge = largeOrPlateType == true
	local plateType: string? = if typeof(largeOrPlateType) == "string" then largeOrPlateType else plateTypeArg

	local plateFrame = Instance.new("Frame")
	plateFrame.Name = "GostPlate"
	plateFrame.BackgroundTransparency = 1
	plateFrame.BorderSizePixel = 0
	plateFrame.Size = UDim2.new(1, 0, 0, if isLarge then 82 elseif isCompact then 48 else 56)

	local face = PlateGuiBuilder.buildFace(plateFrame, {
		letters = letters,
		digits = digits,
		region = region,
		plateType = plateType,
		renderMode = "Full",
		glyphStrokeThickness = 0,
		showBoltHoles = true,
		showHolograms = not isCompact,
		borderThicknessScale = if isLarge then 3.2 elseif isCompact then 2.2 else 2.6,
	})
	face.AnchorPoint = Vector2.new(0.5, 0.5)
	face.Position = UDim2.fromScale(0.5, 0.5)

	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = PlateStyles.ASPECT_RATIO
	aspect.AspectType = Enum.AspectType.FitWithinMaxSize
	aspect.Parent = face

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
	local showTags = options.showComboTags == true
	local showPrice = options.showApproxPrice == true
	local showBurst = options.showSunburst == true and highRarity

	local evalPrice, evalTags = PlateCard.getApproxSellPrice(plate)
	local resolvedPrice = options.approxPrice or evalPrice

	local cardHeight = if isCompact then 132 elseif showTags then 154 else 146

	local wrapper = Instance.new("Frame")
	wrapper.Name = `PlateCard_{plate.id}`
	wrapper.BackgroundTransparency = 1
	wrapper.Size = UDim2.fromOffset(if isCompact then 236 else 272, cardHeight)
	wrapper.LayoutOrder = options.layoutOrder or 0

	local cardBg = if options.selected
		then Color3.fromRGB(24, 33, 46)
		elseif highRarity then Color3.fromRGB(32, 38, 48)
		else Theme.Colors.SurfaceElevated
	local rarityTextColor = Theme.getReadableRarityTextColor(plate.rarity, cardBg)

	local card = Instance.new("CanvasGroup")
	card.Name = "CardGroup"
	card.Size = UDim2.fromScale(1, 1)
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.ClipsDescendants = true
	card.BackgroundColor3 = cardBg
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

	-- Optional fx_sunburst behind GostPlate for Rare+
	local sunburstObj: GuiObject? = nil
	if showBurst then
		local burst = UiIcons.create("fx_sunburst", 156, rarityColor)
		burst.AnchorPoint = Vector2.new(0.5, 0.5)
		burst.Position = UDim2.new(0.5, 0, 0, 50)
		burst.ZIndex = 1
		if burst:IsA("ImageLabel") then
			burst.ImageTransparency = 0.62
		end
		burst.Parent = card
		sunburstObj = burst
	end

	-- Top row: rarity tag + approx price + lock
	local topRow = Instance.new("Frame")
	topRow.Name = "TopRow"
	topRow.BackgroundTransparency = 1
	topRow.Size = UDim2.new(1, 0, 0, 18)
	topRow.ZIndex = 3
	topRow.Parent = card

	local rarityDot = Instance.new("Frame")
	rarityDot.Name = "RarityDot"
	rarityDot.Size = UDim2.fromOffset(7, 7)
	rarityDot.Position = UDim2.fromOffset(0, 5)
	rarityDot.BackgroundColor3 = rarityColor
	rarityDot.BorderSizePixel = 0
	rarityDot.ZIndex = 3
	Theme.addCorner(rarityDot, Theme.Radii.Pill)
	rarityDot.Parent = topRow

	local rightWidth = 0
	if showPrice then
		local priceLbl = Instance.new("TextLabel")
		priceLbl.Name = "ApproxPrice"
		priceLbl.BackgroundTransparency = 1
		priceLbl.AnchorPoint = Vector2.new(1, 0)
		priceLbl.Position = UDim2.fromScale(1, 0)
		priceLbl.Size = UDim2.fromOffset(76, 18)
		priceLbl.Text = `~{Theme.formatCurrency(resolvedPrice)}`
		priceLbl.TextColor3 = Theme.Colors.AccentAmber
		priceLbl.Font = Theme.Fonts.Bold
		priceLbl.TextSize = 11
		priceLbl.TextXAlignment = Enum.TextXAlignment.Right
		priceLbl.ZIndex = 3
		priceLbl.Parent = topRow
		rightWidth += 78
	end

	if plate.locked == true then
		local lockLbl = Instance.new("TextLabel")
		lockLbl.Name = "LockTag"
		lockLbl.BackgroundTransparency = 1
		lockLbl.AnchorPoint = Vector2.new(1, 0)
		lockLbl.Position = UDim2.new(1, -rightWidth, 0, 0)
		lockLbl.Size = UDim2.fromOffset(52, 18)
		lockLbl.Text = "ЗАМОК"
		lockLbl.TextColor3 = Theme.Colors.AccentAmber
		lockLbl.Font = Theme.Fonts.Bold
		lockLbl.TextSize = 9
		lockLbl.TextXAlignment = Enum.TextXAlignment.Right
		lockLbl.ZIndex = 3
		lockLbl.Parent = topRow
		rightWidth += 54
	end

	local rarityLbl = Instance.new("TextLabel")
	rarityLbl.Name = "RarityLabel"
	rarityLbl.BackgroundTransparency = 1
	rarityLbl.Position = UDim2.fromOffset(12, 0)
	rarityLbl.Size = UDim2.new(1, -(14 + rightWidth), 1, 0)
	rarityLbl.Text = string.upper(rarityName)
	rarityLbl.TextColor3 = rarityTextColor
	rarityLbl.Font = Theme.Fonts.Bold
	rarityLbl.TextSize = 10
	rarityLbl.TextXAlignment = Enum.TextXAlignment.Left
	rarityLbl.TextTruncate = Enum.TextTruncate.AtEnd
	rarityLbl.ZIndex = 3
	rarityLbl.Parent = topRow

	-- Plate strip
	local strip = PlateCard.createGostPlateStrip(plate.letters, plate.digits, plate.region, isCompact, plate.plateType)
	strip.Position = UDim2.fromOffset(0, 22)
	strip.ZIndex = 2
	strip.Parent = card

	local bottomY = if isCompact then 76 else 84

	if showTags then
		local tagsLbl = Instance.new("TextLabel")
		tagsLbl.Name = "ComboTags"
		tagsLbl.BackgroundTransparency = 1
		tagsLbl.Position = UDim2.fromOffset(0, 82)
		tagsLbl.Size = UDim2.new(1, 0, 0, 14)
		tagsLbl.Text = if #evalTags > 0 then table.concat(evalTags, " · ") else "Стандартная серия"
		tagsLbl.TextColor3 = if highRarity then rarityTextColor else Theme.Colors.Info
		tagsLbl.Font = Theme.Fonts.SemiBold
		tagsLbl.TextSize = 10
		tagsLbl.TextXAlignment = Enum.TextXAlignment.Left
		tagsLbl.TextTruncate = Enum.TextTruncate.AtEnd
		tagsLbl.ZIndex = 3
		tagsLbl.Parent = card
		bottomY = 98
	end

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
	regionLbl.ZIndex = 3
	regionLbl.Parent = card

	local statusText = options.statusText
	if not statusText then
		if plate.placement then
			statusText = if plate.placement.kind == "Wall"
				then `Стена · место №{plate.placement.slot}`
				else `Стеллаж · слот №{plate.placement.slot}`
		else
			statusText = "На складе"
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
	statusLbl.ZIndex = 3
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
			if sunburstObj and sunburstObj.Parent then
				sunburstObj.Rotation = -8
				local burstTween = TweenService:Create(sunburstObj, SUNBURST_PULSE_INFO, {
					Rotation = 8,
				})
				burstTween:Play()
			end
		end)
	end

	return wrapper, playRevealAnimation
end

return PlateCard
