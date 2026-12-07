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
local PlateRarityConfig = require(ConfigFolder:WaitForChild("PlateRarityConfig") :: ModuleScript)
local PlateEvaluator = require(PlatesFolder:WaitForChild("PlateEvaluator") :: ModuleScript)
local PlateFormatter = require(PlatesFolder:WaitForChild("PlateFormatter") :: ModuleScript)
local PlateGuiBuilder = require(PlatesFolder:WaitForChild("PlateGuiBuilder") :: ModuleScript)
local PlateStyles = require(PlatesFolder:WaitForChild("PlateStyles") :: ModuleScript)

local Theme = require(script.Parent.Parent:WaitForChild("Theme") :: ModuleScript)
local AutoIcons = require(script.Parent:WaitForChild("AutoIcons") :: ModuleScript)
local UiIcons = require(script.Parent:WaitForChild("UiIcons") :: ModuleScript)

type PlateRecord = GameTypes.PlateRecord

export type PlateCardOptions = {
	plate: PlateRecord,
	statusText: string?,
	statusColor: Color3?,
	selected: boolean?,
	compact: boolean?,
	hero: boolean?,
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
	return PlateRarityConfig.isRareOrBetter(rarity)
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
	plateFrame.Size = UDim2.new(1, 0, 0, if isLarge then 104 elseif isCompact then 52 else 62)

	local face = PlateGuiBuilder.buildFace(plateFrame, {
		letters = letters,
		digits = digits,
		region = region,
		plateType = plateType,
		renderMode = "Full",
		glyphStrokeThickness = 0,
		showBoltHoles = false,
		showHolograms = not isCompact,
		borderThicknessScale = if isLarge then 2.2 elseif isCompact then 1.8 else 2.0,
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
	local isHero = options.hero == true
	local showTags = options.showComboTags == true
	local showPrice = options.showApproxPrice == true
	local showBurst = options.showSunburst == true and highRarity

	local evalPrice, evalTags = PlateCard.getApproxSellPrice(plate)
	local resolvedPrice = options.approxPrice or evalPrice

	local cardWidth = if isHero then 560 elseif isCompact then 246 else 292
	local cardHeight = if isHero then 244 elseif isCompact then 148 else if showTags then 178 else 164

	local wrapper = Instance.new("Frame")
	wrapper.Name = `PlateCard_{plate.id}`
	wrapper.BackgroundTransparency = 1
	wrapper.Size = UDim2.fromOffset(cardWidth, cardHeight)
	wrapper.LayoutOrder = options.layoutOrder or 0

	local cardBg = if options.selected
		then Color3.fromRGB(40, 48, 62)
		else Theme.Colors.Surface
	local neonColor = if options.selected
		then Theme.Colors.AccentAmber
		else rarityColor

	local card = Instance.new("CanvasGroup")
	card.Name = "CardGroup"
	card.Size = UDim2.fromScale(1, 1)
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.ClipsDescendants = true
	card.BackgroundColor3 = cardBg
	card.BorderSizePixel = 0
	card.Parent = wrapper

	Theme.addCorner(card, Theme.Radii.Large)
	local stroke = Theme.addStroke(
		card,
		neonColor,
		if isHero or highRarity or options.selected then 2.8 else 1.8,
		if isHero or highRarity then 0.05 else 0.25
	)
	Theme.addPadding(card, if isHero then 14 else 10, if isHero then 18 else 12)

	-- Soft sunburst glow behind GostPlate
	local sunburstObj: GuiObject? = nil
	if showBurst then
		local burst = UiIcons.create("fx_sunburst", if isHero then 340 else 140, neonColor)
		burst.AnchorPoint = Vector2.new(0.5, 0.5)
		burst.Position = UDim2.new(0.5, 0, 0.50, 0)
		burst.ZIndex = 1
		if burst:IsA("ImageLabel") then
			burst.ImageTransparency = 0.82
		else
			for _, desc in burst:GetDescendants() do
				if desc:IsA("Frame") then
					desc.BackgroundTransparency = math.max(desc.BackgroundTransparency, 0.88)
				end
			end
		end
		burst.Parent = card
		sunburstObj = burst
	end

	-- Floating 2D sparkle particles for all non-Common plates
	if plate.rarity ~= "Common" then
		local sparkCount = if plate.rarity == "Mythic"
			then 30
			elseif plate.rarity == "Legendary" then 22
			elseif plate.rarity == "Epic" then 16
			elseif plate.rarity == "Rare" then 12
			else 8
		if not isHero then
			sparkCount = math.max(6, math.floor(sparkCount * 0.65))
		end
		local sparkColor = neonColor:Lerp(Color3.fromRGB(255, 255, 255), 0.30)
		for sIdx = 1, sparkCount do
			local dotSize = if isHero then (8 + (sIdx % 4) * 2) else (6 + (sIdx % 3) * 2)
			local startX = 0.06 + ((sIdx * 0.137) % 0.88)
			local startY = 0.14 + ((sIdx * 0.211) % 0.72)
			local spark = Instance.new("Frame")
			spark.Name = `RarityParticle_{sIdx}`
			spark.BackgroundColor3 = sparkColor
			spark.BackgroundTransparency = 0.12
			spark.BorderSizePixel = 0
			spark.AnchorPoint = Vector2.new(0.5, 0.5)
			spark.Position = UDim2.fromScale(startX, startY)
			spark.Size = UDim2.fromOffset(dotSize, dotSize)
			spark.ZIndex = 6
			Theme.addCorner(spark, UDim.new(1, 0))
			spark.Parent = card

			local driftY = -0.09 - (sIdx % 3) * 0.03
			local driftX = if sIdx % 2 == 0 then 0.035 else -0.035
			local dur = 1.2 + (sIdx % 4) * 0.3
			local floatInfo = TweenInfo.new(dur, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true, (sIdx - 1) * 0.15)
			TweenService:Create(spark, floatInfo, {
				Position = UDim2.fromScale(startX + driftX, startY + driftY),
				BackgroundTransparency = 0.75,
			}):Play()
		end
	end

	-- Top row: Rarity pill ("* РЕДКИЙ") + lock icon
	local topH = if isHero then 30 else 24
	local topRow = Instance.new("Frame")
	topRow.Name = "TopRow"
	topRow.BackgroundTransparency = 1
	topRow.Size = UDim2.new(1, 0, 0, topH)
	topRow.ZIndex = 3
	topRow.Parent = card

	local badgeBg = if plate.rarity == "Rare"
		then Color3.fromRGB(36, 132, 238)
		elseif plate.rarity == "Common" then Color3.fromRGB(72, 82, 98)
		else rarityColor
	local badgeTextCol = Theme.readableTextColor(badgeBg, Theme.Colors.TextPrimary)

	local rarityPill = Instance.new("Frame")
	rarityPill.Name = "RarityBadge"
	rarityPill.AnchorPoint = Vector2.new(if isHero then 0.5 else 0, 0.5)
	rarityPill.Position = if isHero then UDim2.fromScale(0.5, 0.5) else UDim2.new(0, 0, 0.5, 0)
	rarityPill.AutomaticSize = Enum.AutomaticSize.X
	rarityPill.Size = UDim2.fromOffset(0, topH)
	rarityPill.BackgroundColor3 = badgeBg
	rarityPill.BorderSizePixel = 0
	rarityPill.ZIndex = 3
	Theme.addCorner(rarityPill, Theme.Radii.Small)
	Theme.addPadding(rarityPill, 2, if isHero then 12 else 8)
	rarityPill.Parent = topRow

	local rpLayout = Instance.new("UIListLayout")
	rpLayout.FillDirection = Enum.FillDirection.Horizontal
	rpLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	rpLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rpLayout.Padding = UDim.new(0, 6)
	rpLayout.Parent = rarityPill

	local starIcon = AutoIcons.create("Star", if isHero then 15 else 12, badgeTextCol)
	starIcon.LayoutOrder = 1
	starIcon.ZIndex = 4
	starIcon.Parent = rarityPill

	local rarityLbl = Instance.new("TextLabel")
	rarityLbl.Name = "RarityLabel"
	rarityLbl.BackgroundTransparency = 1
	rarityLbl.AutomaticSize = Enum.AutomaticSize.X
	rarityLbl.Size = UDim2.fromScale(0, 1)
	rarityLbl.Text = string.upper(rarityName)
	rarityLbl.TextColor3 = badgeTextCol
	rarityLbl.Font = Theme.Fonts.Bold
	rarityLbl.TextSize = if isHero then 18 else 12
	rarityLbl.LayoutOrder = 2
	rarityLbl.ZIndex = 4
	rarityLbl.Parent = rarityPill

	if plate.locked == true then
		local lockIcon = UiIcons.create("icon_lock", if isHero then 24 else 18, Theme.Colors.AccentAmber)
		lockIcon.AnchorPoint = Vector2.new(1, 0.5)
		lockIcon.Position = UDim2.new(1, 0, 0.5, 0)
		lockIcon.ZIndex = 3
		lockIcon.Parent = topRow
	end

	-- Uniform rarity border + soft neon glow halo wrapping the exact 520:112 GOST plate strip
	local strip = PlateCard.createGostPlateStrip(
		plate.letters,
		plate.digits,
		plate.region,
		isCompact and not isHero,
		if isHero then true else plate.plateType,
		if isHero then plate.plateType else nil
	)
	if isHero then
		strip.AnchorPoint = Vector2.new(0.5, 0.5)
		strip.Position = UDim2.fromScale(0.5, 0.5)
		strip.Size = UDim2.new(1, -16, 1, -112)
	else
		strip.AnchorPoint = Vector2.new(0.5, 0)
		strip.Position = UDim2.new(0.5, 0, 0, topH + 6)
		strip.Size = UDim2.new(1, -8, 0, if isCompact then 54 else 64)
	end
	strip.ZIndex = 3
	strip.Parent = card

	local face = strip:FindFirstChild("GostPlateFace")
	if face and face:IsA("GuiObject") then
		local baseStroke = Theme.addStroke(face, rarityColor, if isHero then 4.5 else 2.6, 0.05)
		baseStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border

		-- Soft layered outer glow halo placed inside `strip` (ClipsDescendants = false) behind `face`
		local haloSpecs = if isHero
			then {
				{ thick = 10, trans = 0.52 },
				{ thick = 20, trans = 0.74 },
				{ thick = 32, trans = 0.88 },
			}
			else {
				{ thick = 6, trans = 0.55 },
				{ thick = 13, trans = 0.80 },
			}
		for hIdx, spec in haloSpecs do
			local halo = Instance.new("Frame")
			halo.Name = `PlateGlowHalo_{hIdx}`
			halo.BackgroundTransparency = 1
			halo.BorderSizePixel = 0
			halo.AnchorPoint = Vector2.new(0.5, 0.5)
			halo.Position = UDim2.fromScale(0.5, 0.5)
			halo.Size = UDim2.fromScale(1, 1)
			halo.ZIndex = 1
			halo.Parent = strip

			local hAspect = Instance.new("UIAspectRatioConstraint")
			hAspect.AspectRatio = PlateStyles.ASPECT_RATIO
			hAspect.AspectType = Enum.AspectType.FitWithinMaxSize
			hAspect.Parent = halo

			local hCorner = Instance.new("UICorner")
			hCorner.CornerRadius = UDim.new(PlateStyles.CORNER_RADIUS_RATIO, 0)
			hCorner.Parent = halo

			local hStroke = Theme.addStroke(halo, rarityColor, spec.thick, spec.trans)
			hStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border

			if highRarity and hIdx == 1 then
				TweenService:Create(hStroke, HIGH_RARITY_GLOW_INFO, {
					Transparency = 0.22,
					Thickness = spec.thick + (if isHero then 5 else 2.5),
				}):Play()
			end
		end
	end

	local statusText = options.statusText
	if not statusText then
		if plate.placement then
			statusText = if plate.placement.kind == "Wall"
				then `Стена {plate.placement.slot}`
				else `Стеллаж {plate.placement.slot}`
		else
			statusText = "Склад"
		end
	end

	-- Bottom clean tag chips row: Gold ("Бонус +... ₽"), Gray ("Стеллаж ..."), Gray (Combo trait)
	local tagsRow = Instance.new("Frame")
	tagsRow.Name = "TagsRow"
	tagsRow.BackgroundTransparency = 1
	tagsRow.AnchorPoint = Vector2.new(0.5, 1)
	tagsRow.Position = UDim2.new(0.5, 0, 1, 0)
	tagsRow.Size = UDim2.new(1, 0, 0, if isHero then 42 else 26)
	tagsRow.ZIndex = 3
	tagsRow.Parent = card

	local tagsLayout = Instance.new("UIListLayout")
	tagsLayout.FillDirection = Enum.FillDirection.Horizontal
	tagsLayout.HorizontalAlignment = if isHero then Enum.HorizontalAlignment.Center else Enum.HorizontalAlignment.Left
	tagsLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	tagsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tagsLayout.Padding = UDim.new(0, if isHero then 10 else 5)
	tagsLayout.Parent = tagsRow

	local function makeBottomTag(name: string, text: string, bg: Color3, fg: Color3, border: Color3?, order: number)
		local chip = Instance.new("Frame")
		chip.Name = name
		chip.BackgroundColor3 = bg
		chip.BorderSizePixel = 0
		chip.AutomaticSize = Enum.AutomaticSize.X
		chip.Size = UDim2.fromOffset(0, if isHero then 36 else 24)
		chip.LayoutOrder = order
		chip.ZIndex = 3
		Theme.addCorner(chip, Theme.Radii.Small)
		if border then
			Theme.addStroke(chip, border, 1, 0.25)
		end
		Theme.addPadding(chip, 2, if isHero then 12 else 7)
		chip.Parent = tagsRow

		local lbl = Instance.new("TextLabel")
		lbl.BackgroundTransparency = 1
		lbl.AutomaticSize = Enum.AutomaticSize.X
		lbl.Size = UDim2.fromScale(0, 1)
		lbl.Text = text
		lbl.TextColor3 = fg
		lbl.Font = Theme.Fonts.Bold
		lbl.TextSize = if isHero then 16 else 11
		lbl.ZIndex = 4
		lbl.Parent = chip
	end

	if showPrice then
		makeBottomTag(
			"BonusPriceTag",
			`Бонус +{Theme.formatCurrency(resolvedPrice)}`,
			Color3.fromRGB(58, 46, 20),
			Theme.Colors.AccentAmber,
			Theme.Colors.AccentAmber,
			1
		)
	end

	makeBottomTag(
		"PlacementTag",
		statusText,
		Theme.Colors.SurfaceElevated,
		options.statusColor or Theme.Colors.TextSecondary,
		Theme.Colors.Border,
		2
	)

	if showTags and #evalTags > 0 then
		makeBottomTag(
			"ComboTraitTag",
			evalTags[1],
			Theme.Colors.SurfaceElevated,
			Theme.Colors.TextSecondary,
			Theme.Colors.Border,
			3
		)
	end

	-- Keep compatibility reference name if any external code expects StatusText
	local compatStatus = Instance.new("TextLabel")
	compatStatus.Name = "StatusText"
	compatStatus.Visible = false
	compatStatus.Text = statusText
	compatStatus.Parent = card

	-- Subtle neon border shimmer tween on Hero / Rare+ cards
	if isHero or highRarity then
		local shimmerTween = TweenService:Create(
			stroke,
			TweenInfo.new(1.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
			{ Transparency = 0.36 }
		)
		shimmerTween:Play()
	end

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
