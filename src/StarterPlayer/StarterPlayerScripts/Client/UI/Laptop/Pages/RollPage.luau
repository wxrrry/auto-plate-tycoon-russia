--!strict
--[[
	RollPage: PNG + 9-slice Russian License Plate Roll UI matching reference layout:
	- Left Panel ("ШАНСЫ ВЫБИВАНИЯ"): 5 rarity tiers with glowing arrow indicators and
	  mini GOST license plates, plus live "Коллекция номеров: X/Y" footer.
	- Center Column: Golden sunburst Hero Showcase with tilted GOST plate + star rarity
	  ribbon, horizontal case-opening roulette track with golden center pointer,
	  3 glossy 3D action buttons ([КРУТИТЬ 1X], [КРУТИТЬ NX], [БЫСТРЫЙ РОЛЛ]).
	- Right Panel ("УЛУЧШЕНИЯ И КРАФТ"): Prestige craft preview, dynamic upgrade cost
	  readout from EconomyConfig, and glowing [УЛУЧШИТЬ НОМЕР] button with upward arrow.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")
local PlatesFolder = Shared:WaitForChild("Plates")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local BasementConfig = require(ConfigFolder:WaitForChild("BasementConfig") :: ModuleScript)
local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)
local LevelConfig = require(ConfigFolder:WaitForChild("LevelConfig") :: ModuleScript)
local PlateConfig = require(ConfigFolder:WaitForChild("PlateConfig") :: ModuleScript)
local ProfileConfig = require(ConfigFolder:WaitForChild("ProfileConfig") :: ModuleScript)
local UpgradeConfig = require(ConfigFolder:WaitForChild("UpgradeConfig") :: ModuleScript)
local PlateFormatter = require(PlatesFolder:WaitForChild("PlateFormatter") :: ModuleScript)

local UIFolder = script.Parent.Parent.Parent
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)
local LaptopAssets = require(script.Parent.Parent:WaitForChild("LaptopAssets") :: ModuleScript)

type ProfileSnapshot = GameTypes.ProfileSnapshot
type PlateRecord = GameTypes.PlateRecord

export type RollCallbacks = {
	onRollRequested: (count: number) -> (),
	onSelectBatchCount: (count: number) -> (),
	onOpenUpgrades: () -> (),
	onToggleAutoRoll: (nextEnabled: boolean) -> (),
	onToggleAutoSell: ((nextEnabled: boolean) -> ())?,
	onUseShopItem: ((itemId: string) -> ())?,
}

type PlateHandle = {
	root: Frame,
	mainLabel: TextLabel,
	regionLabel: TextLabel,
	glowStroke: UIStroke?,
}

local COLOR_GOLD = Color3.fromRGB(251, 191, 36)
local COLOR_PURPLE = Color3.fromRGB(168, 85, 247)
local COLOR_BLUE = Color3.fromRGB(56, 189, 248)
local COLOR_EMERALD = Color3.fromRGB(74, 222, 128)
local COLOR_CYAN = Color3.fromRGB(34, 211, 238)
local COLOR_SILVER = Color3.fromRGB(148, 163, 184)

local SAMPLE_PLATES: { { letters: string, digits: string, region: string, rarity: string } } = {
	{ letters = "ХХХ", digits = "001", region = "77", rarity = "Rare" },
	{ letters = "ЕКХ", digits = "777", region = "77", rarity = "Mythic" },
	{ letters = "МСУ", digits = "341", region = "199", rarity = "Common" },
	{ letters = "ООО", digits = "007", region = "77", rarity = "Epic" },
	{ letters = "ААА", digits = "777", region = "77", rarity = "Legendary" },
	{ letters = "ОЕК", digits = "342", region = "799", rarity = "Common" },
	{ letters = "ТЕМ", digits = "777", region = "190", rarity = "Rare" },
	{ letters = "МММ", digits = "007", region = "99", rarity = "Epic" },
}

local RARITY_BANNER_INFO: { [string]: { label: string, tint: Color3 } } = {
	Common = { label = "ОБЫЧНЫЙ (COMMON)", tint = Color3.fromRGB(186, 198, 214) },
	Uncommon = { label = "НЕОБЫЧНЫЙ (UNCOMMON)", tint = Color3.fromRGB(134, 239, 172) },
	Rare = { label = "РЕДКИЙ (RARE)", tint = Color3.fromRGB(125, 211, 252) },
	Epic = { label = "ЗЕРКАЛЬНЫЙ (EPIC)", tint = Color3.fromRGB(216, 180, 254) },
	Legendary = { label = "ЛЕГЕНДАРНЫЙ (БЛАТНОЙ)", tint = Color3.new(1, 1, 1) },
	Mythic = { label = "СПЕЦСЕРИЯ / ЕКХ (MYTHIC)", tint = Color3.fromRGB(165, 243, 252) },
}

local ROULETTE_CELL_W = 114
local ROULETTE_CELL_H = 46
local ROULETTE_CELL_GAP = 6
local ROULETTE_PITCH = ROULETTE_CELL_W + ROULETTE_CELL_GAP
local ROULETTE_VIEWPORT_W = 472

local RollPage = {}

local mounted = false
local callbacks: RollCallbacks? = nil
local cachedNearComputer = true
local cachedAutoRollActive = false
local cachedAutoRollUnlocked = false
local cachedBatchTarget = 2
local cachedBatchUnlocked = false
local cachedBusy = false
local fastRollMode = false

local heroPlateHandle: PlateHandle? = nil
local heroRarityImg: ImageLabel? = nil
local heroRarityText: TextLabel? = nil
local heroRarityShadow: TextLabel? = nil

local rouletteTape: Frame? = nil
local rouletteTween: Tween? = nil
local rouletteToken = 0
local rouletteRng = Random.new()

local collectionCountLabel: TextLabel? = nil
local collectionCountShadow: TextLabel? = nil

local roll1xBtn: ImageButton? = nil
local roll1xTitle: TextLabel? = nil
local roll1xTitleSh: TextLabel? = nil
local roll1xSub: TextLabel? = nil
local roll1xSubSh: TextLabel? = nil

local rollBatchBtn: ImageButton? = nil
local rollBatchTitle: TextLabel? = nil
local rollBatchTitleSh: TextLabel? = nil
local rollBatchSub: TextLabel? = nil
local rollBatchSubSh: TextLabel? = nil

local fastBtn: ImageButton? = nil
local fastBtnTitle: TextLabel? = nil
local fastBtnTitleSh: TextLabel? = nil
local fastBtnSub: TextLabel? = nil
local fastBtnSubSh: TextLabel? = nil

local rightUpgradeNameVal: TextLabel? = nil
local rightUpgradeCostVal: TextLabel? = nil

local function formatSpacePlate(letters: string, digits: string): string
	local chars = PlateFormatter.splitLetters(letters)
	if #chars == 3 then
		return `{chars[1]} {digits} {chars[2]}{chars[3]}`
	end
	return `{letters} {digits}`
end

local function createGostPlate(
	width: number,
	height: number,
	letters: string,
	digits: string,
	region: string,
	glowColor: Color3?,
	isHero: boolean?
): PlateHandle
	local root = Instance.new("Frame")
	root.Name = if isHero then "HeroGostPlate" else "MiniGostPlate"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromOffset(width, height)

	-- Optional outer neon rarity glow sitting neatly behind the outer plate bevel
	local glowStroke: UIStroke? = nil
	if glowColor then
		local padInset = if isHero then 3 else 2
		local glowBox = Instance.new("Frame")
		glowBox.Name = "RarityGlow"
		glowBox.Position = UDim2.fromOffset(padInset, padInset)
		glowBox.Size = UDim2.new(1, -padInset * 2, 1, -padInset * 2)
		glowBox.BackgroundTransparency = 1
		glowBox.ZIndex = 1
		Theme.addCorner(glowBox, UDim.new(0, if isHero then 12 else 5))
		glowStroke = Theme.addStroke(glowBox, glowColor, if isHero then 3 else 1.8, 0.15)
		glowBox.Parent = root
	end

	local frameImg = Instance.new("ImageLabel")
	frameImg.Name = "PlateFrameBg"
	frameImg.Size = UDim2.fromScale(1, 1)
	frameImg.ZIndex = 2
	local sliceScale = math.clamp(height / 68, 0.36, 1.0)
	LaptopAssets.applySlice(frameImg, "plate_frame_9s", sliceScale)
	frameImg.Parent = root

	local insetX = if isHero then 14 else math.max(5, math.floor(height * 0.22))
	local insetY = if isHero then 12 else math.max(4, math.floor(height * 0.18))
	local faceW = math.max(10, width - insetX * 2)
	local faceH = math.max(10, height - insetY * 2)

	local face = Instance.new("Frame")
	face.Name = "PlateFace"
	face.BackgroundTransparency = 1
	face.Position = UDim2.fromOffset(insetX, insetY)
	face.Size = UDim2.fromOffset(faceW, faceH)
	face.ZIndex = 3
	face.Parent = root

	local divX = math.floor(faceW * (if isHero then 0.72 else 0.74))

	local mainLbl = Instance.new("TextLabel")
	mainLbl.Name = "MainChars"
	mainLbl.BackgroundTransparency = 1
	mainLbl.Position = UDim2.fromOffset(if isHero then 10 else 2, 0)
	mainLbl.Size = UDim2.fromOffset(divX - (if isHero then 14 else 4), faceH)
	mainLbl.Font = Enum.Font.GothamBlack
	mainLbl.Text = formatSpacePlate(letters, digits)
	mainLbl.TextColor3 = Color3.fromRGB(16, 20, 28)
	mainLbl.TextWrapped = false
	mainLbl.ClipsDescendants = true
	if isHero then
		mainLbl.TextScaled = true
		local mainMax = Instance.new("UITextSizeConstraint")
		mainMax.MinTextSize = 7
		mainMax.MaxTextSize = 56
		mainMax.Parent = mainLbl
	else
		mainLbl.TextScaled = false
		mainLbl.TextSize = math.clamp(math.floor(faceH * 0.44), 9, 12)
	end
	mainLbl.ZIndex = 4
	mainLbl.Parent = face

	-- Optional subtle mounting bolt dots on hero plate
	if isHero then
		for _, bx in { 3, faceW - 7 } do
			local bolt = Instance.new("Frame")
			bolt.Position = UDim2.fromOffset(bx, math.floor(faceH * 0.5) - 2)
			bolt.Size = UDim2.fromOffset(4, 4)
			bolt.BackgroundColor3 = Color3.fromRGB(55, 65, 81)
			bolt.BorderSizePixel = 0
			bolt.ZIndex = 5
			Theme.addCorner(bolt, Theme.Radii.Pill)
			bolt.Parent = face
		end
	end

	local divLine = Instance.new("Frame")
	divLine.Position = UDim2.fromOffset(divX, if isHero then -3 else -2)
	divLine.Size = UDim2.new(0, if isHero then 2.5 else 1.5, 1, if isHero then 6 else 4)
	divLine.BackgroundColor3 = Color3.fromRGB(20, 24, 32)
	divLine.BorderSizePixel = 0
	divLine.ZIndex = 4
	divLine.Parent = face

	local rightW = math.max(8, faceW - divX - 3)
	local regLbl = Instance.new("TextLabel")
	regLbl.Name = "RegionCode"
	regLbl.BackgroundTransparency = 1
	regLbl.Position = UDim2.fromOffset(divX + 2, 0)
	regLbl.Size = UDim2.fromOffset(rightW, math.floor(faceH * 0.58))
	regLbl.Font = Enum.Font.GothamBold
	regLbl.Text = region
	regLbl.TextColor3 = Color3.fromRGB(16, 20, 28)
	regLbl.TextWrapped = false
	if isHero then
		regLbl.TextScaled = true
		local regMax = Instance.new("UITextSizeConstraint")
		regMax.MinTextSize = 6
		regMax.MaxTextSize = 32
		regMax.Parent = regLbl
	else
		regLbl.TextScaled = false
		regLbl.TextSize = math.clamp(math.floor(faceH * 0.36), 8, 10)
	end
	regLbl.ZIndex = 4
	regLbl.Parent = face

	local rusY = math.floor(faceH * 0.58)
	local rusH = math.max(5, faceH - rusY - 1)
	local rusLbl = Instance.new("TextLabel")
	rusLbl.BackgroundTransparency = 1
	rusLbl.Position = UDim2.fromOffset(divX + 2, rusY)
	rusLbl.Size = UDim2.fromOffset(math.floor(rightW * 0.48), rusH)
	rusLbl.Font = Enum.Font.GothamBold
	rusLbl.Text = "RUS"
	rusLbl.TextColor3 = Color3.fromRGB(24, 30, 40)
	rusLbl.TextScaled = true
	rusLbl.ZIndex = 4
	rusLbl.Parent = face

	local flagW = math.max(8, math.floor(rightW * 0.42))
	local flagH = math.max(5, math.floor(rusH * 0.82))
	local flag = Instance.new("Frame")
	flag.AnchorPoint = Vector2.new(1, 0.5)
	flag.Position = UDim2.new(1, if isHero then -10 else -2, 0.78, 0)
	flag.Size = UDim2.fromOffset(flagW, flagH)
	flag.BackgroundTransparency = 1
	flag.BorderSizePixel = 0
	flag.ZIndex = 4
	flag.Parent = face

	local flagStroke = Instance.new("UIStroke")
	flagStroke.Color = Color3.fromRGB(30, 36, 44)
	flagStroke.Thickness = 0.6
	flagStroke.Transparency = 0.4
	flagStroke.Parent = flag

	local stripes = {
		Color3.fromRGB(246, 248, 252),
		Color3.fromRGB(30, 88, 214),
		Color3.fromRGB(216, 40, 52),
	}
	for idx, col in stripes do
		local st = Instance.new("Frame")
		st.Position = UDim2.fromScale(0, (idx - 1) / 3)
		st.Size = UDim2.fromScale(1, 1 / 3 + 0.03)
		st.BackgroundColor3 = col
		st.BorderSizePixel = 0
		st.ZIndex = 4
		st.Parent = flag
	end

	return {
		root = root,
		mainLabel = mainLbl,
		regionLabel = regLbl,
		glowStroke = glowStroke,
	}
end

local function updateHeroShowcase(letters: string, digits: string, region: string, rarityId: string, popAnim: boolean)
	if heroPlateHandle then
		heroPlateHandle.mainLabel.Text = formatSpacePlate(letters, digits)
		heroPlateHandle.regionLabel.Text = region
		if heroPlateHandle.glowStroke then
			heroPlateHandle.glowStroke.Color = Theme.getRarityColor(rarityId)
		end

		if popAnim then
			heroPlateHandle.root.Rotation = -7
			heroPlateHandle.root.Size = UDim2.fromOffset(386, 118)
			TweenService:Create(
				heroPlateHandle.root,
				TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{
					Rotation = -3.5,
					Size = UDim2.fromOffset(358, 108),
				}
			):Play()
		end
	end

	if heroRarityImg then
		local info = RARITY_BANNER_INFO[rarityId] or RARITY_BANNER_INFO.Legendary
		heroRarityImg.ImageColor3 = Color3.new(1, 1, 1)
		LaptopAssets.setShadowedText(heroRarityText, heroRarityShadow, info.label)
	end
end

local function populateRouletteStrip(items: { { letters: string, digits: string, region: string, rarity: string } })
	if not rouletteTape then
		return
	end
	for _, ch in rouletteTape:GetChildren() do
		if ch:IsA("GuiObject") then
			ch:Destroy()
		end
	end
	for idx, spec in items do
		local xPos = (idx - 1) * ROULETTE_PITCH
		local rColor = Theme.getRarityColor(spec.rarity)
		local card = createGostPlate(ROULETTE_CELL_W, ROULETTE_CELL_H, spec.letters, spec.digits, spec.region, rColor, false)
		card.root.Position = UDim2.fromOffset(xPos, 4)
		card.root.ZIndex = 8
		card.root.Parent = rouletteTape
	end
	rouletteTape.Size = UDim2.fromOffset(#items * ROULETTE_PITCH, ROULETTE_CELL_H + 8)
end

local function buildRandomSamplePlate(): { letters: string, digits: string, region: string, rarity: string }
	return SAMPLE_PLATES[rouletteRng:NextInteger(1, #SAMPLE_PLATES)]
end

local function spinHorizontalRouletteTo(plate: PlateRecord, instant: boolean)
	if not rouletteTape then
		updateHeroShowcase(plate.letters, plate.digits, plate.region, plate.rarity, true)
		return
	end

	rouletteToken += 1
	local myToken = rouletteToken
	if rouletteTween then
		rouletteTween:Cancel()
		rouletteTween = nil
	end

	local totalCells = 30
	local targetIdx = 25
	local items = table.create(totalCells)
	for i = 1, totalCells do
		if i == targetIdx then
			items[i] = {
				letters = plate.letters,
				digits = plate.digits,
				region = plate.region,
				rarity = plate.rarity,
			}
		else
			items[i] = buildRandomSamplePlate()
		end
	end
	populateRouletteStrip(items)

	local centerOffset = ROULETTE_VIEWPORT_W / 2 - ((targetIdx - 1) * ROULETTE_PITCH + ROULETTE_CELL_W / 2)
	local startOffset = ROULETTE_VIEWPORT_W / 2 - (2 * ROULETTE_PITCH + ROULETTE_CELL_W / 2)

	if instant then
		rouletteTape.Position = UDim2.fromOffset(centerOffset, 0)
		updateHeroShowcase(plate.letters, plate.digits, plate.region, plate.rarity, true)
		return
	end

	local jitter = rouletteRng:NextInteger(-18, 18)
	rouletteTape.Position = UDim2.fromOffset(startOffset, 0)

	local spinDuration = if fastRollMode then 0.35 else 1.25
	local tw = TweenService:Create(
		rouletteTape,
		TweenInfo.new(spinDuration, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
		{ Position = UDim2.fromOffset(centerOffset + jitter, 0) }
	)
	rouletteTween = tw
	tw:Play()

	tw.Completed:Once(function()
		if rouletteToken ~= myToken then
			return
		end
		rouletteTween = nil
		updateHeroShowcase(plate.letters, plate.digits, plate.region, plate.rarity, true)
	end)
end

local function computeEffectiveCostMultiplier(snapshot: ProfileSnapshot): number
	local now = os.time()
	local lvlBonuses = LevelConfig.getBonusesForLevel(snapshot.level or 1)
	local preserveCostMult = 1.0
	if snapshot.cellarBuffs and snapshot.cellarBuffs.activeId and (snapshot.cellarBuffs.expiresAt or 0) > now then
		local spec = BasementConfig.getPreserve(snapshot.cellarBuffs.activeId)
		if spec then
			preserveCostMult = spec.rollCostMultiplier
		end
	end
	local shopDiscount = 0
	if snapshot.activeShopBuffs then
		for _, b in snapshot.activeShopBuffs do
			if (b.expiresAt or 0) > now and b.effectKind == "rollDiscount" then
				shopDiscount = math.max(shopDiscount, b.value or 0)
			end
		end
	end
	return math.max(0.35, (1 - lvlBonuses.rollDiscount - shopDiscount) * preserveCostMult)
end

local function findNextRecommendedUpgrade(snapshot: ProfileSnapshot): (string, number?)
	for _, upgradeId in UpgradeConfig.UPGRADE_ORDER do
		local info = UpgradeConfig.getStatusForProfile(snapshot :: any, upgradeId)
		if info and info.isUnlocked and not info.isMaxLevel and info.nextCost then
			return info.title, info.nextCost
		end
	end
	return "Все улучшения макс.", nil
end

local function createTextStroke(label: TextLabel, color: Color3, thickness: number)
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Transparency = 0.25
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	stroke.Parent = label
end

--- Mounts the 3-column Russian License Plate Roll UI inside `parentFrame`.
function RollPage.mount(parentFrame: ScrollingFrame, cb: RollCallbacks)
	if mounted then
		return
	end
	mounted = true
	callbacks = cb

	local root = Instance.new("Frame")
	root.Name = "RollDashboardRoot"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.ZIndex = 4
	root.Parent = parentFrame

	-- =========================================================================
	-- 1. LEFT PANEL: "ШАНСЫ ВЫБИВАНИЯ" (X=10, Y=4, W=268, H=414)
	-- =========================================================================
	local leftPanel = Instance.new("ImageLabel")
	leftPanel.Name = "ChancesPanel"
	leftPanel.Position = UDim2.fromOffset(10, 4)
	leftPanel.Size = UDim2.fromOffset(268, 414)
	leftPanel.ZIndex = 5
	LaptopAssets.applySlice(leftPanel, "panel_card_9s", 0.72)
	leftPanel.Parent = root

	local leftHeader = Instance.new("ImageLabel")
	leftHeader.Name = "PanelHeader"
	leftHeader.Position = UDim2.fromOffset(10, 10)
	leftHeader.Size = UDim2.new(1, -20, 0, 40)
	leftHeader.ZIndex = 6
	LaptopAssets.applySlice(leftHeader, "panel_header_9s", 0.72)
	leftHeader.Parent = leftPanel

	LaptopAssets.createShadowedText(leftHeader, "Title", {
		font = Enum.Font.GothamBlack,
		text = "ШАНСЫ ВЫБИВАНИЯ",
		color = Color3.fromRGB(255, 255, 255),
		textSize = 15,
		zIndex = 7,
	})

	local rarityRows: {
		{
			title: string,
			pct: string,
			dotColor: Color3,
			plate: { l: string, d: string, r: string },
		}
	} = {
		{
			title = "Обычные (Common)",
			pct = "60%",
			dotColor = COLOR_SILVER,
			plate = { l = "ОЕК", d = "342", r = "799" },
		},
		{
			title = "Редкие (Rare)",
			pct = "25%",
			dotColor = COLOR_BLUE,
			plate = { l = "ТЕМ", d = "777", r = "190" },
		},
		{
			title = "Красивые / Зеркальные (Epic)",
			pct = "10%",
			dotColor = COLOR_PURPLE,
			plate = { l = "МММ", d = "007", r = "99" },
		},
		{
			title = "Блатные / VIP (Legendary)",
			pct = "4.5%",
			dotColor = COLOR_GOLD,
			plate = { l = "ААА", d = "777", r = "77" },
		},
		{
			title = "Спецсерия / ЕКХ (Mythic)",
			pct = "0.5%",
			dotColor = COLOR_CYAN,
			plate = { l = "ЕКХ", d = "777", r = "77" },
		},
	}

	for idx, spec in rarityRows do
		local rowY = 58 + (idx - 1) * 68
		local row = Instance.new("Frame")
		row.Name = `RarityRow_{idx}`
		row.BackgroundTransparency = 1
		row.Position = UDim2.fromOffset(16, rowY)
		row.Size = UDim2.new(1, -32, 0, 62)
		row.ZIndex = 6
		row.Parent = leftPanel

		local dot = Instance.new("Frame")
		dot.Position = UDim2.fromOffset(0, 6)
		dot.Size = UDim2.fromOffset(5, 5)
		dot.BackgroundColor3 = spec.dotColor
		dot.BorderSizePixel = 0
		dot.ZIndex = 7
		Theme.addCorner(dot, Theme.Radii.Pill)
		dot.Parent = row

		LaptopAssets.createShadowedText(row, "RowTitle", {
			pos = UDim2.fromOffset(10, 0),
			size = UDim2.new(1, -10, 0, 18),
			font = Enum.Font.GothamBold,
			text = spec.title,
			color = Color3.fromRGB(232, 239, 248),
			textSize = 12,
			xAlign = Enum.TextXAlignment.Left,
			truncate = Enum.TextTruncate.AtEnd,
			zIndex = 7,
		})

		LaptopAssets.createShadowedText(row, "PctValue", {
			pos = UDim2.fromOffset(10, 22),
			size = UDim2.fromOffset(62, 28),
			font = Enum.Font.GothamBlack,
			text = spec.pct,
			color = Color3.fromRGB(255, 255, 255),
			textSize = 20,
			xAlign = Enum.TextXAlignment.Left,
			zIndex = 7,
		})

		local arrow = Instance.new("ImageLabel")
		arrow.Name = "ArrowImg"
		arrow.BackgroundTransparency = 1
		arrow.AnchorPoint = Vector2.new(0, 0.5)
		arrow.Position = UDim2.fromOffset(72, 36)
		arrow.Size = UDim2.fromOffset(28, 14)
		arrow.Image = LaptopAssets.IMAGES.arrow_right
		arrow.ImageColor3 = spec.dotColor
		arrow.ScaleType = Enum.ScaleType.Fit
		arrow.ZIndex = 7
		arrow.Parent = row

		local mini = createGostPlate(114, 30, spec.plate.l, spec.plate.d, spec.plate.r, spec.dotColor, false)
		mini.root.AnchorPoint = Vector2.new(1, 0.5)
		mini.root.Position = UDim2.new(1, 0, 0, 36)
		mini.root.ZIndex = 7
		mini.root.Parent = row
	end

	-- Footer collection counter below Left Panel ("Коллекция номеров: X/Y")
	local colWrap = Instance.new("Frame")
	colWrap.Name = "CollectionCounterWrap"
	colWrap.BackgroundTransparency = 1
	colWrap.Position = UDim2.fromOffset(18, 428)
	colWrap.Size = UDim2.fromOffset(258, 24)
	colWrap.ZIndex = 8
	colWrap.Parent = root

	local colMain, colSh = LaptopAssets.createShadowedText(colWrap, "CollectionCounter", {
		font = Enum.Font.GothamBold,
		text = `Коллекция номеров: 0/{ProfileConfig.MAX_COLLECTION_SIZE}`,
		color = Color3.fromRGB(238, 243, 250),
		textSize = 14,
		xAlign = Enum.TextXAlignment.Left,
		zIndex = 8,
	})
	collectionCountLabel = colMain
	collectionCountShadow = colSh

	-- =========================================================================
	-- 2. CENTER COLUMN: HERO SHOWCASE + HORIZONTAL ROULETTE + 3 BUTTONS
	-- =========================================================================
	local centerCol = Instance.new("Frame")
	centerCol.Name = "CenterRollColumn"
	centerCol.BackgroundTransparency = 1
	centerCol.Position = UDim2.fromOffset(284, 4)
	centerCol.Size = UDim2.fromOffset(508, 462)
	centerCol.ZIndex = 5
	centerCol.Parent = root

	-- A. Golden Sunburst Hero Showcase (508 x 214)
	local showcase = Instance.new("ImageLabel")
	showcase.Name = "HeroShowcaseBackdrop"
	showcase.BackgroundTransparency = 1
	showcase.Position = UDim2.fromOffset(0, 0)
	showcase.Size = UDim2.fromOffset(508, 214)
	showcase.Image = LaptopAssets.IMAGES.showcase_bg
	showcase.ScaleType = Enum.ScaleType.Stretch
	showcase.ZIndex = 5
	showcase.Parent = centerCol

	local heroPlate = createGostPlate(358, 108, "ААА", "777", "777", COLOR_GOLD, true)
	heroPlate.root.AnchorPoint = Vector2.new(0.5, 0.5)
	heroPlate.root.Position = UDim2.fromOffset(254, 102)
	heroPlate.root.Rotation = -3.5
	heroPlate.root.ZIndex = 8
	heroPlate.root.Parent = showcase
	heroPlateHandle = heroPlate

	-- Overlapping Bottom Rarity Ribbon
	local ribbonImg = Instance.new("ImageLabel")
	ribbonImg.Name = "HeroRarityRibbon"
	ribbonImg.AnchorPoint = Vector2.new(0.5, 0.5)
	ribbonImg.Position = UDim2.fromOffset(254, 206)
	ribbonImg.Size = UDim2.fromOffset(330, 44)
	ribbonImg.ZIndex = 12
	LaptopAssets.applySlice(ribbonImg, "rarity_ribbon_9s", 0.72)
	ribbonImg.Parent = centerCol
	heroRarityImg = ribbonImg

	local starL = Instance.new("ImageLabel")
	starL.BackgroundTransparency = 1
	starL.AnchorPoint = Vector2.new(0, 0.5)
	starL.Position = UDim2.new(0, 16, 0.5, 0)
	starL.Size = UDim2.fromOffset(20, 20)
	starL.Image = LaptopAssets.IMAGES.icon_star
	starL.ScaleType = Enum.ScaleType.Fit
	starL.ZIndex = 13
	starL.Parent = ribbonImg

	local starR = Instance.new("ImageLabel")
	starR.BackgroundTransparency = 1
	starR.AnchorPoint = Vector2.new(1, 0.5)
	starR.Position = UDim2.new(1, -16, 0.5, 0)
	starR.Size = UDim2.fromOffset(20, 20)
	starR.Image = LaptopAssets.IMAGES.icon_star
	starR.ScaleType = Enum.ScaleType.Fit
	starR.ZIndex = 13
	starR.Parent = ribbonImg

	local rMain, rSh = LaptopAssets.createShadowedText(ribbonImg, "RarityText", {
		pos = UDim2.fromOffset(38, 0),
		size = UDim2.new(1, -76, 1, 0),
		font = Enum.Font.GothamBlack,
		text = "ЛЕГЕНДАРНЫЙ (БЛАТНОЙ)",
		color = Color3.fromRGB(255, 252, 232),
		textSize = 14,
		truncate = Enum.TextTruncate.AtEnd,
		zIndex = 13,
	})
	createTextStroke(rMain, Color3.fromRGB(92, 46, 4), 1.4)
	heroRarityText = rMain
	heroRarityShadow = rSh

	-- B. Horizontal Roulette Track (Y=230, H=68)
	local trackBg = Instance.new("ImageLabel")
	trackBg.Name = "RouletteTrackBg"
	trackBg.Position = UDim2.fromOffset(8, 230)
	trackBg.Size = UDim2.fromOffset(492, 68)
	trackBg.ZIndex = 6
	LaptopAssets.applySlice(trackBg, "roulette_track_9s", 0.85)
	trackBg.Parent = centerCol

	local viewport = Instance.new("Frame")
	viewport.Name = "RouletteViewport"
	viewport.BackgroundTransparency = 1
	viewport.Position = UDim2.fromOffset(10, 7)
	viewport.Size = UDim2.fromOffset(ROULETTE_VIEWPORT_W, 54)
	viewport.ClipsDescendants = true
	viewport.ZIndex = 7
	viewport.Parent = trackBg

	local tape = Instance.new("Frame")
	tape.Name = "RouletteTape"
	tape.BackgroundTransparency = 1
	tape.Position = UDim2.fromOffset(0, 0)
	tape.Size = UDim2.fromOffset(ROULETTE_VIEWPORT_W, 54)
	tape.ZIndex = 8
	tape.Parent = viewport
	rouletteTape = tape

	-- Seed initial roulette strip identically to screenshot preview
	local seedItems = table.create(8)
	for i = 1, 8 do
		seedItems[i] = SAMPLE_PLATES[((i - 1) % #SAMPLE_PLATES) + 1]
	end
	populateRouletteStrip(seedItems)

	local pointer = Instance.new("ImageLabel")
	pointer.Name = "RoulettePointer"
	pointer.BackgroundTransparency = 1
	pointer.AnchorPoint = Vector2.new(0.5, 0.5)
	pointer.Position = UDim2.fromOffset(254, 264)
	pointer.Size = UDim2.fromOffset(24, 78)
	pointer.Image = LaptopAssets.IMAGES.roulette_pointer
	pointer.ScaleType = Enum.ScaleType.Stretch
	pointer.ZIndex = 15
	pointer.Parent = centerCol

	-- C. Primary Roll Buttons Row (Y=304, H=76)
	local btn1x = Instance.new("ImageButton")
	btn1x.Name = "Roll1xButton"
	btn1x.Position = UDim2.fromOffset(6, 304)
	btn1x.Size = UDim2.fromOffset(244, 74)
	btn1x.AutoButtonColor = false
	btn1x.ZIndex = 8
	LaptopAssets.applySlice(btn1x, "btn_green_9s", 0.78)
	btn1x.Parent = centerCol
	roll1xBtn = btn1x

	local t1, s1 = LaptopAssets.createShadowedText(btn1x, "Title", {
		pos = UDim2.fromOffset(0, 14),
		size = UDim2.new(1, 0, 0, 24),
		font = Enum.Font.GothamBlack,
		text = "[КРУТИТЬ 1X]",
		color = Color3.fromRGB(255, 255, 255),
		textSize = 18,
		zIndex = 9,
	})
	createTextStroke(t1, Color3.fromRGB(10, 62, 28), 1.4)
	roll1xTitle = t1
	roll1xTitleSh = s1

	local sub1, subSh1 = LaptopAssets.createShadowedText(btn1x, "Sub", {
		pos = UDim2.fromOffset(0, 39),
		size = UDim2.new(1, 0, 0, 18),
		font = Enum.Font.GothamBold,
		text = "(1 000 ₽)",
		color = Color3.fromRGB(220, 252, 231),
		textSize = 14,
		zIndex = 9,
	})
	roll1xSub = sub1
	roll1xSubSh = subSh1

	btn1x.Activated:Connect(function()
		if callbacks and not cachedBusy then
			callbacks.onRollRequested(1)
		end
	end)

	local btnBatch = Instance.new("ImageButton")
	btnBatch.Name = "RollBatchButton"
	btnBatch.Position = UDim2.fromOffset(258, 304)
	btnBatch.Size = UDim2.fromOffset(244, 74)
	btnBatch.AutoButtonColor = false
	btnBatch.ZIndex = 8
	LaptopAssets.applySlice(btnBatch, "btn_blue_9s", 0.78)
	btnBatch.Parent = centerCol
	rollBatchBtn = btnBatch

	local tB, sB = LaptopAssets.createShadowedText(btnBatch, "Title", {
		pos = UDim2.fromOffset(0, 14),
		size = UDim2.new(1, 0, 0, 24),
		font = Enum.Font.GothamBlack,
		text = "[КРУТИТЬ 2X]",
		color = Color3.fromRGB(255, 255, 255),
		textSize = 18,
		zIndex = 9,
	})
	createTextStroke(tB, Color3.fromRGB(16, 48, 108), 1.4)
	rollBatchTitle = tB
	rollBatchTitleSh = sB

	local subB, subShB = LaptopAssets.createShadowedText(btnBatch, "Sub", {
		pos = UDim2.fromOffset(0, 39),
		size = UDim2.new(1, 0, 0, 18),
		font = Enum.Font.GothamBold,
		text = "(Мультикрутка Ур.2)",
		color = Color3.fromRGB(219, 234, 254),
		textSize = 14,
		zIndex = 9,
	})
	rollBatchSub = subB
	rollBatchSubSh = subShB

	btnBatch.Activated:Connect(function()
		if not callbacks or cachedBusy then
			return
		end
		if cachedBatchUnlocked then
			callbacks.onRollRequested(cachedBatchTarget)
		else
			callbacks.onOpenUpgrades()
		end
	end)

	-- D. Bottom Centered Gold Button ("[БЫСТРЫЙ РОЛЛ]")
	local fBtn = Instance.new("ImageButton")
	fBtn.Name = "FastRollButton"
	fBtn.AnchorPoint = Vector2.new(0.5, 0)
	fBtn.Position = UDim2.fromOffset(254, 382)
	fBtn.Size = UDim2.fromOffset(264, 68)
	fBtn.AutoButtonColor = false
	fBtn.ZIndex = 8
	LaptopAssets.applySlice(fBtn, "btn_gold_9s", 0.72)
	fBtn.Parent = centerCol
	fastBtn = fBtn

	local fCoinShadow = Instance.new("ImageLabel")
	fCoinShadow.BackgroundTransparency = 1
	fCoinShadow.AnchorPoint = Vector2.new(0, 0.5)
	fCoinShadow.Position = UDim2.new(0, 19, 0.5, 2)
	fCoinShadow.Size = UDim2.fromOffset(28, 28)
	fCoinShadow.Image = LaptopAssets.IMAGES.icon_gold_coin
	fCoinShadow.ImageColor3 = Color3.fromRGB(70, 32, 4)
	fCoinShadow.ImageTransparency = 0.45
	fCoinShadow.ScaleType = Enum.ScaleType.Fit
	fCoinShadow.ZIndex = 9
	fCoinShadow.Parent = fBtn

	local fCoin = Instance.new("ImageLabel")
	fCoin.BackgroundTransparency = 1
	fCoin.AnchorPoint = Vector2.new(0, 0.5)
	fCoin.Position = UDim2.new(0, 18, 0.5, 0)
	fCoin.Size = UDim2.fromOffset(28, 28)
	fCoin.Image = LaptopAssets.IMAGES.icon_gold_coin
	fCoin.ScaleType = Enum.ScaleType.Fit
	fCoin.ZIndex = 10
	fCoin.Parent = fBtn

	local ft, fts = LaptopAssets.createShadowedText(fBtn, "Title", {
		pos = UDim2.fromOffset(48, 13),
		size = UDim2.new(1, -60, 0, 22),
		font = Enum.Font.GothamBlack,
		text = "[БЫСТРЫЙ РОЛЛ]",
		color = Color3.fromRGB(255, 255, 255),
		textSize = 15,
		zIndex = 9,
	})
	createTextStroke(ft, Color3.fromRGB(92, 46, 4), 1.4)
	fastBtnTitle = ft
	fastBtnTitleSh = fts

	local fs, fss = LaptopAssets.createShadowedText(fBtn, "Sub", {
		pos = UDim2.fromOffset(48, 35),
		size = UDim2.new(1, -60, 0, 16),
		font = Enum.Font.GothamBold,
		text = "(ОБЫЧНАЯ СКОР.)",
		color = Color3.fromRGB(254, 249, 195),
		textSize = 12,
		zIndex = 9,
	})
	createTextStroke(fs, Color3.fromRGB(92, 46, 4), 1.1)
	fastBtnSub = fs
	fastBtnSubSh = fss

	fBtn.Activated:Connect(function()
		if not callbacks or cachedBusy then
			return
		end
		fastRollMode = not fastRollMode
		if cachedAutoRollUnlocked then
			callbacks.onToggleAutoRoll(not cachedAutoRollActive)
		else
			LaptopAssets.setShadowedText(
				fastBtnSub,
				fastBtnSubSh,
				if fastRollMode then "(БЫСТРО: ВКЛ)" else "(ОБЫЧНАЯ СКОР.)"
			)
		end
	end)

	-- =========================================================================
	-- 3. RIGHT PANEL: "УЛУЧШЕНИЯ И КРАФТ" (X=798, Y=4, W=268, H=414)
	-- =========================================================================
	local rightPanel = Instance.new("ImageLabel")
	rightPanel.Name = "UpgradeCraftPanel"
	rightPanel.Position = UDim2.fromOffset(798, 4)
	rightPanel.Size = UDim2.fromOffset(268, 414)
	rightPanel.ZIndex = 5
	LaptopAssets.applySlice(rightPanel, "panel_card_9s", 0.72)
	rightPanel.Parent = root

	local rightHeader = Instance.new("ImageLabel")
	rightHeader.Name = "PanelHeader"
	rightHeader.Position = UDim2.fromOffset(10, 10)
	rightHeader.Size = UDim2.new(1, -20, 0, 40)
	rightHeader.ZIndex = 6
	LaptopAssets.applySlice(rightHeader, "panel_header_9s", 0.72)
	rightHeader.Parent = rightPanel

	LaptopAssets.createShadowedText(rightHeader, "Title", {
		font = Enum.Font.GothamBlack,
		text = "УЛУЧШЕНИЯ И КРАФТ",
		color = Color3.fromRGB(255, 255, 255),
		textSize = 14,
		zIndex = 7,
	})

	LaptopAssets.createShadowedText(rightPanel, "SubPrompt", {
		pos = UDim2.fromOffset(12, 60),
		size = UDim2.new(1, -24, 0, 20),
		font = Enum.Font.GothamBold,
		text = "Повысить престиж / рамку",
		color = Color3.fromRGB(232, 239, 248),
		textSize = 13,
		zIndex = 7,
	})

	-- Visual Craft Diagram (2 stacked input plates + "+" -> golden arrow -> 3 stacked prestige plates)
	local diagram = Instance.new("Frame")
	diagram.Name = "CraftDiagram"
	diagram.BackgroundTransparency = 1
	diagram.Position = UDim2.fromOffset(12, 88)
	diagram.Size = UDim2.fromOffset(244, 144)
	diagram.ZIndex = 6
	diagram.Parent = rightPanel

	local inTop = createGostPlate(94, 28, "ОЕК", "342", "799", COLOR_SILVER, false)
	inTop.root.Position = UDim2.fromOffset(2, 24)
	inTop.root.ZIndex = 7
	inTop.root.Parent = diagram

	LaptopAssets.createShadowedText(diagram, "PlusSign", {
		pos = UDim2.fromOffset(2, 54),
		size = UDim2.fromOffset(94, 22),
		font = Enum.Font.GothamBlack,
		text = "+",
		color = Color3.fromRGB(241, 245, 249),
		textSize = 16,
		zIndex = 7,
	})

	local inBot = createGostPlate(94, 28, "ТЕМ", "777", "190", COLOR_BLUE, false)
	inBot.root.Position = UDim2.fromOffset(2, 78)
	inBot.root.ZIndex = 7
	inBot.root.Parent = diagram

	local craftArrow = Instance.new("ImageLabel")
	craftArrow.BackgroundTransparency = 1
	craftArrow.AnchorPoint = Vector2.new(0.5, 0.5)
	craftArrow.Position = UDim2.fromOffset(113, 66)
	craftArrow.Size = UDim2.fromOffset(26, 14)
	craftArrow.Image = LaptopAssets.IMAGES.arrow_right
	craftArrow.ImageColor3 = COLOR_GOLD
	craftArrow.ScaleType = Enum.ScaleType.Fit
	craftArrow.ZIndex = 7
	craftArrow.Parent = diagram

	local prestigeTargets: { { l: string, d: string, r: string, col: Color3, tag: string } } = {
		{ l = "ОЕК", d = "342", r = "799", col = COLOR_GOLD, tag = "ФСБ РОССИИ" },
		{ l = "ТЕМ", d = "777", r = "190", col = COLOR_BLUE, tag = "УПРАВЛЕНИЕ" },
		{ l = "МММ", d = "007", r = "99", col = Color3.fromRGB(239, 68, 68), tag = "СПЕЦСЕРИЯ" },
	}
	for idx, pt in prestigeTargets do
		local oy = 2 + (idx - 1) * 46
		local outP = createGostPlate(110, 29, pt.l, pt.d, pt.r, pt.col, false)
		outP.root.Position = UDim2.fromOffset(132, oy)
		outP.root.ZIndex = 7
		outP.root.Parent = diagram

		local tagLbl = Instance.new("TextLabel")
		tagLbl.BackgroundTransparency = 1
		tagLbl.Position = UDim2.fromOffset(132, oy + 29)
		tagLbl.Size = UDim2.fromOffset(110, 12)
		tagLbl.Font = Enum.Font.GothamBold
		tagLbl.Text = pt.tag
		tagLbl.TextColor3 = pt.col
		tagLbl.TextSize = 9
		tagLbl.ZIndex = 7
		tagLbl.Parent = diagram
	end

	-- Next Upgrade Info + Real Cost Readout
	local line1Row = Instance.new("Frame")
	line1Row.BackgroundTransparency = 1
	line1Row.Position = UDim2.fromOffset(14, 240)
	line1Row.Size = UDim2.new(1, -28, 0, 22)
	line1Row.ZIndex = 7
	line1Row.Parent = rightPanel

	local upgNameLbl = Instance.new("TextLabel")
	upgNameLbl.BackgroundTransparency = 1
	upgNameLbl.Size = UDim2.fromScale(1, 1)
	upgNameLbl.Font = Enum.Font.GothamBold
	upgNameLbl.Text = "След. апгрейд: Мультикрутка"
	upgNameLbl.TextColor3 = Color3.fromRGB(226, 234, 244)
	upgNameLbl.TextSize = 12
	upgNameLbl.TextTruncate = Enum.TextTruncate.AtEnd
	upgNameLbl.ZIndex = 7
	upgNameLbl.Parent = line1Row
	rightUpgradeNameVal = upgNameLbl

	local costLbl = Instance.new("TextLabel")
	costLbl.BackgroundTransparency = 1
	costLbl.Position = UDim2.fromOffset(14, 266)
	costLbl.Size = UDim2.new(1, -28, 0, 22)
	costLbl.Font = Enum.Font.GothamBlack
	costLbl.Text = "Стоимость: 15 000 ₽"
	costLbl.TextColor3 = COLOR_EMERALD
	costLbl.TextSize = 13
	costLbl.ZIndex = 7
	costLbl.Parent = rightPanel
	rightUpgradeCostVal = costLbl

	-- Upgrade Button ("[УЛУЧШИТЬ НОМЕР]" + Upward Golden Arrow)
	local upgBtn = Instance.new("ImageButton")
	upgBtn.Name = "OpenUpgradePageButton"
	upgBtn.AnchorPoint = Vector2.new(0.5, 0)
	upgBtn.Position = UDim2.fromOffset(134, 304)
	upgBtn.Size = UDim2.fromOffset(244, 78)
	upgBtn.AutoButtonColor = false
	upgBtn.ZIndex = 8
	LaptopAssets.applySlice(upgBtn, "btn_upgrade_9s", 0.78)
	upgBtn.Parent = rightPanel

	local uMain, _ = LaptopAssets.createShadowedText(upgBtn, "Title", {
		pos = UDim2.fromOffset(10, 17),
		size = UDim2.new(1, -40, 0, 22),
		font = Enum.Font.GothamBlack,
		text = "[УЛУЧШИТЬ НОМЕР]",
		color = Color3.fromRGB(255, 255, 255),
		textSize = 14,
		zIndex = 9,
	})
	createTextStroke(uMain, Color3.fromRGB(8, 16, 30), 1.3)

	LaptopAssets.createShadowedText(upgBtn, "Sub", {
		pos = UDim2.fromOffset(10, 41),
		size = UDim2.new(1, -40, 0, 16),
		font = Enum.Font.GothamBold,
		text = "(UPGRADE)",
		color = Color3.fromRGB(203, 213, 225),
		textSize = 12,
		zIndex = 9,
	})

	local upgArrow = Instance.new("ImageLabel")
	upgArrow.Name = "UpgradeSwooshArrow"
	upgArrow.BackgroundTransparency = 1
	upgArrow.AnchorPoint = Vector2.new(1, 1)
	upgArrow.Position = UDim2.new(1, 8, 1, 2)
	upgArrow.Size = UDim2.fromOffset(58, 58)
	upgArrow.Image = LaptopAssets.IMAGES.icon_upgrade_arrow
	upgArrow.ScaleType = Enum.ScaleType.Fit
	upgArrow.ZIndex = 12
	upgArrow.Parent = upgBtn

	upgBtn.Activated:Connect(function()
		if callbacks then
			callbacks.onOpenUpgrades()
		end
	end)
end

--- Animates the horizontal roulette track and updates the Hero Showcase plate.
function RollPage.showServerRollResult(result: { [string]: any })
	local allPlates = (result.plates or {}) :: { PlateRecord }
	if #allPlates == 0 then
		return
	end

	local bestPlate = allPlates[1]
	local bestRank = EconomyConfig.RARITY_RANK[bestPlate.rarity] or 1
	for i = 2, #allPlates do
		local cand = allPlates[i]
		local r = EconomyConfig.RARITY_RANK[cand.rarity] or 1
		if r > bestRank then
			bestRank = r
			bestPlate = cand
		end
	end

	spinHorizontalRouletteTo(bestPlate, false)
end

--- Renders live player collection count, dynamic roll pricing, auto-roll status, and next upgrade cost.
function RollPage.render(
	snapshot: ProfileSnapshot,
	autoRollActive: boolean,
	isBusy: boolean,
	isNearComputer: boolean?,
	_garageNumber: string?
)
	if not mounted then
		return
	end

	cachedNearComputer = if isNearComputer == nil then true else isNearComputer
	cachedAutoRollActive = autoRollActive
	cachedAutoRollUnlocked = snapshot.unlocks.autoRoll and snapshot.upgrades.autoRoll >= 1
	cachedBusy = isBusy

	local totalPlates = if snapshot.plates then #snapshot.plates else 0
	LaptopAssets.setShadowedText(
		collectionCountLabel,
		collectionCountShadow,
		`Коллекция номеров: {totalPlates}/{ProfileConfig.MAX_COLLECTION_SIZE}`
	)

	-- Dynamic Roll 1x
	local costMult = computeEffectiveCostMultiplier(snapshot)
	local cost1x = EconomyConfig.getRollCost(1, costMult) or EconomyConfig.ROLL_COST
	local hasSpace1x = (totalPlates + 1) <= ProfileConfig.MAX_COLLECTION_SIZE
	local can1x = cachedNearComputer and hasSpace1x and snapshot.balance >= cost1x and not isBusy

	if roll1xBtn and roll1xTitle and roll1xSub then
		LaptopAssets.setShadowedText(
			roll1xTitle,
			roll1xTitleSh,
			if isBusy then "[КРУТИМ...]" else "[КРУТИТЬ 1X]"
		)
		local subMsg = if not cachedNearComputer
			then "(Подойдите к ПК)"
			elseif not hasSpace1x then "(Склад полон)"
			else `({Theme.formatCurrency(cost1x)})`
		LaptopAssets.setShadowedText(roll1xSub, roll1xSubSh, subMsg)
		roll1xBtn.ImageTransparency = if can1x then 0 else 0.35
	end

	-- Dynamic Roll Batch (2X..5X based on MultiRoll upgrade level)
	local maxUnlocked = math.clamp(snapshot.upgrades.multiRoll, 1, EconomyConfig.MAX_MULTI_ROLL_LEVEL)
	cachedBatchUnlocked = maxUnlocked >= 2
	cachedBatchTarget = if cachedBatchUnlocked then maxUnlocked else 2
	local costBatch = EconomyConfig.getRollCost(cachedBatchTarget, costMult) or (EconomyConfig.ROLL_COST * cachedBatchTarget)
	local hasSpaceBatch = (totalPlates + cachedBatchTarget) <= ProfileConfig.MAX_COLLECTION_SIZE
	local canBatch = cachedNearComputer and cachedBatchUnlocked and hasSpaceBatch and snapshot.balance >= costBatch and not isBusy

	if rollBatchBtn and rollBatchTitle and rollBatchSub then
		LaptopAssets.setShadowedText(rollBatchTitle, rollBatchTitleSh, `[КРУТИТЬ {cachedBatchTarget}X]`)
		local batchSubMsg = if not cachedBatchUnlocked
			then "(Улучшите Пресс)"
			elseif not cachedNearComputer then "(Подойдите к ПК)"
			elseif not hasSpaceBatch then "(Мало места)"
			else `({Theme.formatCurrency(costBatch)})`
		LaptopAssets.setShadowedText(rollBatchSub, rollBatchSubSh, batchSubMsg)
		rollBatchBtn.ImageTransparency = if canBatch or not cachedBatchUnlocked then 0 else 0.35
	end

	-- Fast / Auto Roll Button
	if fastBtn and fastBtnTitle and fastBtnSub then
		if cachedAutoRollUnlocked then
			LaptopAssets.setShadowedText(
				fastBtnTitle,
				fastBtnTitleSh,
				if autoRollActive then "[АВТОРОЛЛ: ВКЛ]" else "[БЫСТРЫЙ РОЛЛ]"
			)
			LaptopAssets.setShadowedText(
				fastBtnSub,
				fastBtnSubSh,
				if autoRollActive then "(НАЖМИ: СТОП)" else "(АВТО: ВЫКЛ)"
			)
			fastBtn.ImageColor3 = if autoRollActive then Color3.fromRGB(140, 255, 180) else Color3.new(1, 1, 1)
		else
			LaptopAssets.setShadowedText(fastBtnTitle, fastBtnTitleSh, "[БЫСТРЫЙ РОЛЛ]")
			LaptopAssets.setShadowedText(
				fastBtnSub,
				fastBtnSubSh,
				if fastRollMode then "(БЫСТРО: ВКЛ)" else "(ОБЫЧНАЯ СКОР.)"
			)
			fastBtn.ImageColor3 = Color3.new(1, 1, 1)
		end
	end

	-- Right Panel Next Upgrade Preview
	local nextTitle, nextCost = findNextRecommendedUpgrade(snapshot)
	if rightUpgradeNameVal then
		rightUpgradeNameVal.Text = `Доступно: {nextTitle}`
	end
	if rightUpgradeCostVal then
		rightUpgradeCostVal.Text = if nextCost
			then `Стоимость: {Theme.formatCurrency(nextCost)}`
			else "Все уровни открыты!"
	end
end

return RollPage
