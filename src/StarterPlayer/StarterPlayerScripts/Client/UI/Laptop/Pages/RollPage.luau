--!strict
--[[
	RollPage: Neon Dark-Slate Main Computer Page ("ВЫБИВАНИЕ / ROLL").
	3-column fixed-canvas dashboard matching the target design:
	- Left: "ШАНСЫ ВЫБИВАНИЯ" live percentages from EconomyConfig + sample GOST plates + collection counter.
	- Center: Golden-lit Hero GOST plate showcase, horizontal roulette tape strip, [КРУТИТЬ 1X],
	  [КРУТИТЬ NX], and [АВТОКРУТКА] buttons (computing effective buff discounts live).
	- Right: "УЛУЧШЕНИЯ И КРАФТ" prestige/frame upgrade preview & [УЛУЧШИТЬ НОМЕР] button.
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
local ProfileConfig = require(ConfigFolder:WaitForChild("ProfileConfig") :: ModuleScript)
local PlateFormatter = require(PlatesFolder:WaitForChild("PlateFormatter") :: ModuleScript)

local UIFolder = script.Parent.Parent.Parent
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)
local ComponentsFolder = UIFolder:WaitForChild("Components")
local AutoIcons = require(ComponentsFolder:WaitForChild("AutoIcons") :: ModuleScript)

type ProfileSnapshot = GameTypes.ProfileSnapshot
type PlateRecord = GameTypes.PlateRecord

export type RollCallbacks = {
	onRollRequested: (count: number) -> (),
	onSelectBatchCount: (count: number) -> (),
	onOpenUpgrades: () -> (),
	onToggleAutoRoll: (nextEnabled: boolean) -> (),
}

type RarityDisplayMeta = {
	label: string,
	sampleLetters: string,
	sampleDigits: string,
	sampleRegion: string,
}

local RARITY_SAMPLES: { [string]: RarityDisplayMeta } = {
	Common = {
		label = "Обычный (Common)",
		sampleLetters = "ОЕК",
		sampleDigits = "342",
		sampleRegion = "799",
	},
	Uncommon = {
		label = "Необычный (Uncommon)",
		sampleLetters = "КВК",
		sampleDigits = "101",
		sampleRegion = "178",
	},
	Rare = {
		label = "Редкий (Rare)",
		sampleLetters = "ТЕМ",
		sampleDigits = "777",
		sampleRegion = "190",
	},
	Epic = {
		label = "Красивый (Epic)",
		sampleLetters = "МММ",
		sampleDigits = "007",
		sampleRegion = "99",
	},
	Legendary = {
		label = "Блатной / VIP (Legendary)",
		sampleLetters = "ААА",
		sampleDigits = "777",
		sampleRegion = "77",
	},
	Mythic = {
		label = "Спецсерия / ЕКХ (Mythic)",
		sampleLetters = "ЕКХ",
		sampleDigits = "777",
		sampleRegion = "77",
	},
}

local ROULETTE_DECOY_POOL: { { letters: string, digits: string, region: string, rarity: string } } = {
	{ letters = "ХХХ", digits = "001", region = "77", rarity = "Rare" },
	{ letters = "ЕКХ", digits = "777", region = "77", rarity = "Mythic" },
	{ letters = "МСУ", digits = "341", region = "199", rarity = "Common" },
	{ letters = "ООО", digits = "007", region = "77", rarity = "Epic" },
	{ letters = "АМР", digits = "097", region = "97", rarity = "Mythic" },
	{ letters = "ТЕМ", digits = "777", region = "190", rarity = "Rare" },
	{ letters = "ОЕК", digits = "342", region = "799", rarity = "Common" },
	{ letters = "ААА", digits = "777", region = "77", rarity = "Legendary" },
	{ letters = "КВК", digits = "101", region = "178", rarity = "Uncommon" },
	{ letters = "ВОР", digits = "555", region = "77", rarity = "Epic" },
}

local RARITY_BANNER_TITLES: { [string]: string } = {
	Common = "ОБЫЧНЫЙ",
	Uncommon = "НЕОБЫЧНЫЙ",
	Rare = "РЕДКИЙ",
	Epic = "КРАСИВЫЙ",
	Legendary = "ЛЕГЕНДАРНЫЙ (БЛАТНОЙ)",
	Mythic = "СПЕЦСЕРИЯ (ЕКХ / АМР)",
}

local ROULETTE_TILE_W = 132
local ROULETTE_TILE_H = 34
local ROULETTE_STRIDE = 140
local ROULETTE_VIEWPORT_W = 498
local ROULETTE_TWEEN_INFO = TweenInfo.new(1.15, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
local HERO_POP_IN = TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

local RollPage = {}

local mounted = false
local callbacks: RollCallbacks? = nil
local cachedNearComputer = true
local cachedAutoRollActive = false
local cachedAutoRollUnlocked = false
local cachedBatchTarget = 2
local cachedCanRoll1x = false
local cachedCanRollBatch = false
local cachedBusy = false

-- Dynamic UI refs
local collectionCounterLabel: TextLabel? = nil
local heroStageFrame: Frame? = nil
local heroStageStroke: UIStroke? = nil
local heroSunburst: Frame? = nil
local heroPlateHost: Frame? = nil
local heroPlateScale: UIScale? = nil
local heroBannerFrame: Frame? = nil
local heroBannerLabel: TextLabel? = nil
local heroBannerStroke: UIStroke? = nil

local rouletteTape: Frame? = nil
local activeRouletteTween: Tween? = nil
local rouletteRng = Random.new()

local roll1xBtn: TextButton? = nil
local roll1xGrad: UIGradient? = nil
local roll1xStroke: UIStroke? = nil
local roll1xTitle: TextLabel? = nil
local roll1xPrice: TextLabel? = nil

local rollBatchBtn: TextButton? = nil
local rollBatchGrad: UIGradient? = nil
local rollBatchStroke: UIStroke? = nil
local rollBatchTitle: TextLabel? = nil
local rollBatchPrice: TextLabel? = nil

local autoRollBtn: TextButton? = nil
local autoRollGrad: UIGradient? = nil
local autoRollStroke: UIStroke? = nil
local autoRollTitle: TextLabel? = nil
local autoRollSub: TextLabel? = nil

local function formatMainLettersDigits(letters: string, digits: string): string
	local chars = PlateFormatter.splitLetters(letters)
	if #chars == 3 then
		return `{chars[1]} {digits} {chars[2]}{chars[3]}`
	end
	return `{letters} {digits}`
end

local function createMiniGostPlate(
	width: number,
	height: number,
	letters: string,
	digits: string,
	region: string,
	glowColor: Color3?,
	frameTag: string?
): Frame
	local plate = Instance.new("Frame")
	plate.Name = "MiniGostPlate"
	plate.Size = UDim2.fromOffset(width, height)
	plate.BackgroundColor3 = Color3.fromRGB(246, 248, 252)
	plate.BorderSizePixel = 0
	Theme.addCorner(plate, UDim.new(0, math.max(4, math.floor(height * 0.16))))

	local strokeColor = glowColor or Color3.fromRGB(26, 32, 44)
	Theme.addStroke(plate, strokeColor, if glowColor then 1.8 else 1.2, if glowColor then 0 else 0.1)

	local divX = math.floor(width * 0.72)
	local mainText = Instance.new("TextLabel")
	mainText.BackgroundTransparency = 1
	mainText.Position = UDim2.fromOffset(4, 0)
	mainText.Size = UDim2.new(0, divX - 6, 1, 0)
	mainText.Font = Enum.Font.GothamBlack
	mainText.Text = formatMainLettersDigits(letters, digits)
	mainText.TextColor3 = Color3.fromRGB(16, 20, 28)
	mainText.TextWrapped = false
	mainText.TextScaled = true
	mainText.ZIndex = 2
	mainText.Parent = plate

	local mainConstraint = Instance.new("UITextSizeConstraint")
	mainConstraint.MinTextSize = 8
	mainConstraint.MaxTextSize = math.max(11, math.floor(height * 0.46))
	mainConstraint.Parent = mainText

	local divider = Instance.new("Frame")
	divider.Position = UDim2.fromOffset(divX, 2)
	divider.Size = UDim2.new(0, 1.5, 1, -4)
	divider.BackgroundColor3 = Color3.fromRGB(32, 38, 48)
	divider.BorderSizePixel = 0
	divider.ZIndex = 2
	divider.Parent = plate

	local regWidth = width - divX - 4
	local regLbl = Instance.new("TextLabel")
	regLbl.BackgroundTransparency = 1
	regLbl.Position = UDim2.fromOffset(divX + 2, 1)
	regLbl.Size = UDim2.fromOffset(regWidth, math.floor(height * 0.50))
	regLbl.Font = Theme.Fonts.Bold
	regLbl.Text = region
	regLbl.TextColor3 = Color3.fromRGB(16, 20, 28)
	regLbl.TextScaled = true
	regLbl.ZIndex = 2
	regLbl.Parent = plate

	local rusRow = Instance.new("Frame")
	rusRow.BackgroundTransparency = 1
	rusRow.Position = UDim2.fromOffset(divX + 2, math.floor(height * 0.54))
	rusRow.Size = UDim2.fromOffset(regWidth, math.max(6, math.floor(height * 0.34)))
	rusRow.ZIndex = 2
	rusRow.Parent = plate

	local rusLbl = Instance.new("TextLabel")
	rusLbl.BackgroundTransparency = 1
	rusLbl.Size = UDim2.fromScale(0.56, 1)
	rusLbl.Font = Theme.Fonts.Bold
	rusLbl.Text = "RUS"
	rusLbl.TextColor3 = Color3.fromRGB(28, 34, 44)
	rusLbl.TextScaled = true
	rusLbl.ZIndex = 2
	rusLbl.Parent = rusRow

	local flag = Instance.new("Frame")
	flag.AnchorPoint = Vector2.new(1, 0.5)
	flag.Position = UDim2.new(1, -1, 0.5, 0)
	flag.Size = UDim2.fromScale(0.38, 0.78)
	flag.BackgroundTransparency = 1
	flag.BorderSizePixel = 0
	flag.ZIndex = 2
	flag.Parent = rusRow

	local colors = {
		Color3.fromRGB(245, 247, 250),
		Color3.fromRGB(30, 88, 214),
		Color3.fromRGB(216, 40, 52),
	}
	for band = 1, 3 do
		local strip = Instance.new("Frame")
		strip.Position = UDim2.fromScale(0, (band - 1) / 3)
		strip.Size = UDim2.fromScale(1, 1 / 3 + 0.02)
		strip.BackgroundColor3 = colors[band]
		strip.BorderSizePixel = 0
		strip.ZIndex = 2
		strip.Parent = flag
	end

	if frameTag and #frameTag > 0 then
		local tagChip = Instance.new("Frame")
		tagChip.AnchorPoint = Vector2.new(0.5, 0)
		tagChip.Position = UDim2.new(0.5, 0, 1, -2)
		tagChip.Size = UDim2.new(0.86, 0, 0, 12)
		tagChip.BackgroundColor3 = Color3.fromRGB(16, 22, 32)
		tagChip.BorderSizePixel = 0
		tagChip.ZIndex = 4
		Theme.addCorner(tagChip, UDim.new(0, 3))
		Theme.addStroke(tagChip, strokeColor, 1, 0.1)
		tagChip.Parent = plate

		local tLbl = Instance.new("TextLabel")
		tLbl.BackgroundTransparency = 1
		tLbl.Size = UDim2.fromScale(1, 1)
		tLbl.Font = Theme.Fonts.Bold
		tLbl.Text = frameTag
		tLbl.TextColor3 = glowColor or Theme.Colors.TextPrimary
		tLbl.TextSize = 8
		tLbl.ZIndex = 5
		tLbl.Parent = tagChip
	end

	return plate
end

local function createHeroGostPlate(letters: string, digits: string, region: string): Frame
	local width = 352
	local height = 86

	local plate = Instance.new("Frame")
	plate.Name = "HeroGostPlate"
	plate.AnchorPoint = Vector2.new(0.5, 0.5)
	plate.Position = UDim2.fromScale(0.5, 0.5)
	plate.Size = UDim2.fromOffset(width, height)
	plate.Rotation = -4
	plate.BackgroundColor3 = Color3.fromRGB(248, 250, 254)
	plate.BorderSizePixel = 0
	Theme.addCorner(plate, UDim.new(0, 10))
	Theme.addStroke(plate, Color3.fromRGB(24, 30, 42), 2.5, 0)

	local sheen = Instance.new("UIGradient")
	sheen.Rotation = 95
	sheen.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
		ColorSequenceKeypoint.new(0.6, Color3.fromRGB(240, 244, 250)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(218, 226, 238)),
	})
	sheen.Parent = plate

	local innerRim = Instance.new("Frame")
	innerRim.Position = UDim2.fromOffset(4, 4)
	innerRim.Size = UDim2.new(1, -8, 1, -8)
	innerRim.BackgroundTransparency = 1
	Theme.addCorner(innerRim, UDim.new(0, 7))
	Theme.addStroke(innerRim, Color3.fromRGB(30, 36, 48), 1.6, 0.15)
	innerRim.ZIndex = 3
	innerRim.Parent = plate

	-- Mounting bolt holes
	for _, bx in { 12, width - 16 } do
		local bolt = Instance.new("Frame")
		bolt.Position = UDim2.new(0, bx, 0.5, -3)
		bolt.Size = UDim2.fromOffset(6, 6)
		bolt.BackgroundColor3 = Color3.fromRGB(168, 178, 194)
		bolt.BorderSizePixel = 0
		Theme.addCorner(bolt, Theme.Radii.Pill)
		bolt.ZIndex = 4
		bolt.Parent = plate
	end

	local divX = 248
	local mainLbl = Instance.new("TextLabel")
	mainLbl.BackgroundTransparency = 1
	mainLbl.Position = UDim2.fromOffset(18, 2)
	mainLbl.Size = UDim2.fromOffset(divX - 24, height - 4)
	mainLbl.Font = Enum.Font.GothamBlack
	mainLbl.Text = formatMainLettersDigits(letters, digits)
	mainLbl.TextColor3 = Color3.fromRGB(16, 18, 24)
	mainLbl.TextScaled = true
	mainLbl.ZIndex = 4
	mainLbl.Parent = plate

	local divider = Instance.new("Frame")
	divider.Position = UDim2.fromOffset(divX, 4)
	divider.Size = UDim2.new(0, 2.5, 1, -8)
	divider.BackgroundColor3 = Color3.fromRGB(28, 34, 44)
	divider.BorderSizePixel = 0
	divider.ZIndex = 4
	divider.Parent = plate

	local regLbl = Instance.new("TextLabel")
	regLbl.BackgroundTransparency = 1
	regLbl.Position = UDim2.fromOffset(divX + 6, 4)
	regLbl.Size = UDim2.fromOffset(width - divX - 14, 44)
	regLbl.Font = Enum.Font.GothamBlack
	regLbl.Text = region
	regLbl.TextColor3 = Color3.fromRGB(16, 18, 24)
	regLbl.TextScaled = true
	regLbl.ZIndex = 4
	regLbl.Parent = plate

	local rusLbl = Instance.new("TextLabel")
	rusLbl.BackgroundTransparency = 1
	rusLbl.Position = UDim2.fromOffset(divX + 8, 52)
	rusLbl.Size = UDim2.fromOffset(42, 20)
	rusLbl.Font = Theme.Fonts.Bold
	rusLbl.Text = "RUS"
	rusLbl.TextColor3 = Color3.fromRGB(24, 28, 36)
	rusLbl.TextSize = 15
	rusLbl.TextXAlignment = Enum.TextXAlignment.Left
	rusLbl.ZIndex = 4
	rusLbl.Parent = plate

	local flag = Instance.new("Frame")
	flag.Position = UDim2.fromOffset(divX + 52, 54)
	flag.Size = UDim2.fromOffset(36, 18)
	flag.BackgroundTransparency = 1
	flag.BorderSizePixel = 0
	Theme.addStroke(flag, Color3.fromRGB(36, 42, 54), 1, 0.25)
	flag.ZIndex = 4
	flag.Parent = plate

	local colors = {
		Color3.fromRGB(246, 248, 252),
		Color3.fromRGB(28, 86, 214),
		Color3.fromRGB(218, 40, 52),
	}
	for b = 1, 3 do
		local strip = Instance.new("Frame")
		strip.Position = UDim2.fromScale(0, (b - 1) / 3)
		strip.Size = UDim2.fromScale(1, 1 / 3 + 0.02)
		strip.BackgroundColor3 = colors[b]
		strip.BorderSizePixel = 0
		strip.ZIndex = 4
		strip.Parent = flag
	end

	return plate
end

local function updateHeroShowcase(letters: string, digits: string, region: string, rarityId: string, popAnimate: boolean)
	if not heroPlateHost or not heroBannerFrame or not heroBannerLabel or not heroBannerStroke then
		return
	end
	for _, ch in heroPlateHost:GetChildren() do
		if ch:IsA("GuiObject") then
			ch:Destroy()
		end
	end

	local heroPlate = createHeroGostPlate(letters, digits, region)
	heroPlate.ZIndex = 7
	heroPlate.Parent = heroPlateHost

	local rarityColor = Theme.getRarityColor(rarityId)
	local bannerTitle = RARITY_BANNER_TITLES[rarityId]
	if not bannerTitle then
		local spec = EconomyConfig.RARITIES[rarityId]
		bannerTitle = if spec then string.upper(spec.displayName) else string.upper(rarityId)
	end

	heroBannerLabel.Text = `* {bannerTitle} *`
	heroBannerFrame.BackgroundColor3 = Theme.darkenColor(rarityColor, 0.55)
	heroBannerStroke.Color = rarityColor

	if heroStageStroke then
		heroStageStroke.Color = rarityColor
	end
	if heroSunburst then
		for _, child in heroSunburst:GetChildren() do
			if child:IsA("Frame") then
				child.BackgroundColor3 = rarityColor
			end
		end
	end

	if popAnimate and heroPlateScale then
		heroPlateScale.Scale = 0.72
		TweenService:Create(heroPlateScale, HERO_POP_IN, { Scale = 1 }):Play()
	end
end

local function populateIdleRouletteStrip()
	if not rouletteTape then
		return
	end
	for _, ch in rouletteTape:GetChildren() do
		if ch:IsA("GuiObject") then
			ch:Destroy()
		end
	end
	local count = 8
	for i = 1, count do
		local entry = ROULETTE_DECOY_POOL[((i - 1) % #ROULETTE_DECOY_POOL) + 1]
		local rCol = Theme.getRarityColor(entry.rarity)
		local tile = createMiniGostPlate(ROULETTE_TILE_W, ROULETTE_TILE_H, entry.letters, entry.digits, entry.region, rCol)
		tile.Position = UDim2.fromOffset(10 + (i - 1) * ROULETTE_STRIDE, 0)
		tile.ZIndex = 6
		tile.Parent = rouletteTape
	end
	rouletteTape.Size = UDim2.fromOffset(count * ROULETTE_STRIDE + 20, ROULETTE_TILE_H)
	rouletteTape.Position = UDim2.fromOffset(-108, math.floor((64 - ROULETTE_TILE_H) / 2))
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

local function createColumnPanel(parent: Instance, name: string, x: number, y: number, w: number, h: number): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.Position = UDim2.fromOffset(x, y)
	frame.Size = UDim2.fromOffset(w, h)
	frame.BackgroundColor3 = Color3.fromRGB(21, 31, 48)
	frame.BorderSizePixel = 0
	frame.ZIndex = 4
	Theme.addCorner(frame, UDim.new(0, 12))
	Theme.addStroke(frame, Color3.fromRGB(58, 82, 114), 1.5, 0.12)
	frame.Parent = parent
	return frame
end

--- Mounts the 3-column Main Roll Dashboard inside `parentFrame`.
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
	root.ZIndex = 3
	root.Parent = parentFrame

	-- =========================================================================
	-- LEFT COLUMN: "ШАНСЫ ВЫБИВАНИЯ" + Collection Footer
	-- =========================================================================
	local leftPanel = createColumnPanel(root, "OddsPanel", 16, 2, 282, 416)

	local oddsHeader = Instance.new("TextLabel")
	oddsHeader.BackgroundTransparency = 1
	oddsHeader.Position = UDim2.fromOffset(10, 6)
	oddsHeader.Size = UDim2.new(1, -20, 0, 22)
	oddsHeader.Font = Enum.Font.GothamBlack
	oddsHeader.Text = "ШАНСЫ ВЫБИВАНИЯ"
	oddsHeader.TextColor3 = Color3.fromRGB(248, 250, 252)
	oddsHeader.TextSize = 15
	oddsHeader.ZIndex = 5
	oddsHeader.Parent = leftPanel

	local oddsDiv = Instance.new("Frame")
	oddsDiv.Position = UDim2.fromOffset(14, 32)
	oddsDiv.Size = UDim2.new(1, -28, 0, 1)
	oddsDiv.BackgroundColor3 = Color3.fromRGB(72, 96, 130)
	oddsDiv.BackgroundTransparency = 0.35
	oddsDiv.BorderSizePixel = 0
	oddsDiv.ZIndex = 5
	oddsDiv.Parent = leftPanel

	local totalWeight = 0
	for _, rId in EconomyConfig.RARITY_ORDER do
		local spec = EconomyConfig.RARITIES[rId]
		if spec then
			totalWeight += spec.weight
		end
	end
	totalWeight = math.max(1, totalWeight)

	for idx, rId in EconomyConfig.RARITY_ORDER do
		local spec = EconomyConfig.RARITIES[rId]
		local meta = RARITY_SAMPLES[rId]
		local rColor = Theme.getRarityColor(rId)
		local textColor = Theme.getReadableRarityTextColor(rId, Color3.fromRGB(21, 31, 48))
		local pct = if spec then (spec.weight / totalWeight) * 100 else 0
		local pctText = if math.abs(pct - math.round(pct)) < 0.05
			then string.format("%.0f%%", pct)
			else string.format("%.1f%%", pct)

		local row = Instance.new("Frame")
		row.Name = `OddsRow_{rId}`
		row.BackgroundTransparency = 1
		row.Position = UDim2.fromOffset(14, 38 + (idx - 1) * 62)
		row.Size = UDim2.new(1, -28, 0, 58)
		row.ZIndex = 5
		row.Parent = leftPanel

		local dot = Instance.new("Frame")
		dot.Position = UDim2.fromOffset(0, 6)
		dot.Size = UDim2.fromOffset(7, 7)
		dot.BackgroundColor3 = rColor
		dot.BorderSizePixel = 0
		dot.ZIndex = 5
		Theme.addCorner(dot, Theme.Radii.Pill)
		dot.Parent = row

		local rTitle = Instance.new("TextLabel")
		rTitle.BackgroundTransparency = 1
		rTitle.Position = UDim2.fromOffset(12, 1)
		rTitle.Size = UDim2.new(1, -12, 0, 16)
		rTitle.Font = Theme.Fonts.SemiBold
		rTitle.Text = if meta then meta.label else rId
		rTitle.TextColor3 = textColor
		rTitle.TextSize = 11
		rTitle.TextXAlignment = Enum.TextXAlignment.Left
		rTitle.TextTruncate = Enum.TextTruncate.AtEnd
		rTitle.ZIndex = 5
		rTitle.Parent = row

		local pctLbl = Instance.new("TextLabel")
		pctLbl.BackgroundTransparency = 1
		pctLbl.Position = UDim2.fromOffset(6, 21)
		pctLbl.Size = UDim2.fromOffset(58, 26)
		pctLbl.Font = Enum.Font.GothamBlack
		pctLbl.Text = pctText
		pctLbl.TextColor3 = Color3.fromRGB(248, 250, 252)
		pctLbl.TextSize = 18
		pctLbl.TextXAlignment = Enum.TextXAlignment.Left
		pctLbl.ZIndex = 5
		pctLbl.Parent = row

		local arrowLbl = Instance.new("TextLabel")
		arrowLbl.BackgroundTransparency = 1
		arrowLbl.Position = UDim2.fromOffset(64, 21)
		arrowLbl.Size = UDim2.fromOffset(26, 26)
		arrowLbl.Font = Theme.Fonts.Bold
		arrowLbl.Text = "->"
		arrowLbl.TextColor3 = rColor
		arrowLbl.TextSize = 16
		arrowLbl.ZIndex = 5
		arrowLbl.Parent = row

		local samplePlate = createMiniGostPlate(
			132,
			31,
			if meta then meta.sampleLetters else "ААА",
			if meta then meta.sampleDigits else "777",
			if meta then meta.sampleRegion else "77",
			rColor
		)
		samplePlate.Position = UDim2.fromOffset(96, 19)
		samplePlate.ZIndex = 6
		samplePlate.Parent = row

		if idx < #EconomyConfig.RARITY_ORDER then
			local rowSep = Instance.new("Frame")
			rowSep.AnchorPoint = Vector2.new(0, 1)
			rowSep.Position = UDim2.fromScale(0, 1)
			rowSep.Size = UDim2.new(1, 0, 0, 1)
			rowSep.BackgroundColor3 = Color3.fromRGB(52, 70, 98)
			rowSep.BackgroundTransparency = 0.55
			rowSep.BorderSizePixel = 0
			rowSep.ZIndex = 5
			rowSep.Parent = row
		end
	end

	local colFoot = Instance.new("TextLabel")
	colFoot.Name = "CollectionCounterLabel"
	colFoot.BackgroundTransparency = 1
	colFoot.Position = UDim2.fromOffset(20, 423)
	colFoot.Size = UDim2.fromOffset(274, 22)
	colFoot.Font = Theme.Fonts.Bold
	colFoot.Text = `Коллекция номеров: 0/{ProfileConfig.MAX_COLLECTION_SIZE}`
	colFoot.TextColor3 = Color3.fromRGB(226, 232, 240)
	colFoot.TextSize = 14
	colFoot.TextXAlignment = Enum.TextXAlignment.Left
	colFoot.ZIndex = 5
	colFoot.Parent = root
	collectionCounterLabel = colFoot

	-- =========================================================================
	-- CENTER COLUMN: Hero Plate Stage + Roulette Strip + 1X / NX / Auto Buttons
	-- =========================================================================
	local centerCol = Instance.new("Frame")
	centerCol.Name = "CenterRollColumn"
	centerCol.BackgroundTransparency = 1
	centerCol.Position = UDim2.fromOffset(310, 4)
	centerCol.Size = UDim2.fromOffset(ROULETTE_VIEWPORT_W, 470)
	centerCol.ZIndex = 4
	centerCol.Parent = root

	-- Hero Showcase Stage
	local hStage = Instance.new("Frame")
	hStage.Name = "HeroShowcaseStage"
	hStage.Size = UDim2.fromOffset(ROULETTE_VIEWPORT_W, 212)
	hStage.BackgroundColor3 = Color3.new(1, 1, 1)
	hStage.BorderSizePixel = 0
	hStage.ClipsDescendants = true
	hStage.ZIndex = 4
	Theme.addCorner(hStage, UDim.new(0, 12))
	local hStroke = Theme.addStroke(hStage, Theme.RarityColors.Legendary, 2, 0.08)
	hStage.Parent = centerCol
	heroStageFrame = hStage
	heroStageStroke = hStroke

	local hGrad = Instance.new("UIGradient")
	hGrad.Rotation = 90
	hGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(48, 36, 20)),
		ColorSequenceKeypoint.new(0.6, Color3.fromRGB(24, 30, 44)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(16, 22, 34)),
	})
	hGrad.Parent = hStage

	local burst = AutoIcons.createSunburst(250, Theme.RarityColors.Legendary)
	burst.AnchorPoint = Vector2.new(0.5, 0.5)
	burst.Position = UDim2.fromScale(0.5, 0.45)
	burst.ZIndex = 5
	burst.Parent = hStage
	heroSunburst = burst

	-- Decorative corner star sparkles
	local sparkleCoords = {
		{ x = 0.14, y = 0.24, sz = 16 },
		{ x = 0.22, y = 0.72, sz = 12 },
		{ x = 0.85, y = 0.26, sz = 16 },
		{ x = 0.80, y = 0.70, sz = 13 },
		{ x = 0.34, y = 0.16, sz = 11 },
		{ x = 0.70, y = 0.18, sz = 11 },
	}
	for _, sp in sparkleCoords do
		local star = AutoIcons.create("Star", sp.sz, Color3.fromRGB(253, 224, 71))
		star.AnchorPoint = Vector2.new(0.5, 0.5)
		star.Position = UDim2.fromScale(sp.x, sp.y)
		star.ZIndex = 5
		star.Parent = hStage
	end

	local pHost = Instance.new("Frame")
	pHost.Name = "HeroPlateContainer"
	pHost.BackgroundTransparency = 1
	pHost.AnchorPoint = Vector2.new(0.5, 0.5)
	pHost.Position = UDim2.fromScale(0.5, 0.45)
	pHost.Size = UDim2.fromOffset(370, 108)
	pHost.ZIndex = 7
	pHost.Parent = hStage
	heroPlateHost = pHost

	local pScale = Instance.new("UIScale")
	pScale.Scale = 1
	pScale.Parent = pHost
	heroPlateScale = pScale

	local rBanner = Instance.new("Frame")
	rBanner.Name = "HeroRarityBanner"
	rBanner.AnchorPoint = Vector2.new(0.5, 1)
	rBanner.Position = UDim2.new(0.5, 0, 1, -10)
	rBanner.AutomaticSize = Enum.AutomaticSize.X
	rBanner.Size = UDim2.fromOffset(180, 28)
	rBanner.BackgroundColor3 = Theme.darkenColor(Theme.RarityColors.Legendary, 0.55)
	rBanner.BorderSizePixel = 0
	rBanner.ZIndex = 8
	Theme.addCorner(rBanner, Theme.Radii.Pill)
	local rbStroke = Theme.addStroke(rBanner, Theme.RarityColors.Legendary, 1.5, 0.05)
	Theme.addPadding(rBanner, 3, 18)
	rBanner.Parent = hStage
	heroBannerFrame = rBanner
	heroBannerStroke = rbStroke

	local rbLbl = Instance.new("TextLabel")
	rbLbl.BackgroundTransparency = 1
	rbLbl.AutomaticSize = Enum.AutomaticSize.X
	rbLbl.Size = UDim2.fromScale(0, 1)
	rbLbl.Font = Enum.Font.GothamBlack
	rbLbl.Text = "* ЛЕГЕНДАРНЫЙ (БЛАТНОЙ) *"
	rbLbl.TextColor3 = Color3.fromRGB(254, 240, 138)
	rbLbl.TextSize = 12
	rbLbl.ZIndex = 9
	rbLbl.Parent = rBanner
	heroBannerLabel = rbLbl

	updateHeroShowcase("ААА", "777", "77", "Legendary", false)

	-- Horizontal Roulette Strip
	local rWindow = Instance.new("Frame")
	rWindow.Name = "RouletteWindow"
	rWindow.Position = UDim2.fromOffset(0, 222)
	rWindow.Size = UDim2.fromOffset(ROULETTE_VIEWPORT_W, 64)
	rWindow.BackgroundColor3 = Color3.fromRGB(12, 18, 30)
	rWindow.BorderSizePixel = 0
	rWindow.ClipsDescendants = true
	rWindow.ZIndex = 5
	Theme.addCorner(rWindow, UDim.new(0, 10))
	Theme.addStroke(rWindow, Color3.fromRGB(64, 88, 122), 1.5, 0.1)
	rWindow.Parent = centerCol

	local tape = Instance.new("Frame")
	tape.Name = "RouletteTape"
	tape.BackgroundTransparency = 1
	tape.Position = UDim2.fromOffset(0, 13)
	tape.Size = UDim2.fromOffset(1200, ROULETTE_TILE_H)
	tape.ZIndex = 6
	tape.Parent = rWindow
	rouletteTape = tape
	populateIdleRouletteStrip()

	-- Center vertical hairline + golden pointer triangles
	local centerMarkerLine = Instance.new("Frame")
	centerMarkerLine.AnchorPoint = Vector2.new(0.5, 0)
	centerMarkerLine.Position = UDim2.fromScale(0.5, 0)
	centerMarkerLine.Size = UDim2.new(0, 2, 1, 0)
	centerMarkerLine.BackgroundColor3 = Color3.fromRGB(250, 204, 21)
	centerMarkerLine.BackgroundTransparency = 0.25
	centerMarkerLine.BorderSizePixel = 0
	centerMarkerLine.ZIndex = 10
	centerMarkerLine.Parent = rWindow

	for _, markerY in { 0, 1 } do
		local ptr = Instance.new("Frame")
		ptr.AnchorPoint = Vector2.new(0.5, 0.5)
		ptr.Position = UDim2.fromScale(0.5, markerY)
		ptr.Size = UDim2.fromOffset(12, 12)
		ptr.Rotation = 45
		ptr.BackgroundColor3 = Color3.fromRGB(250, 204, 21)
		ptr.BorderSizePixel = 0
		ptr.ZIndex = 11
		ptr.Parent = rWindow
	end

	-- Action Buttons Row (Green 1X | Blue BatchX)
	local b1x = Instance.new("TextButton")
	b1x.Name = "Roll1xButton"
	b1x.Position = UDim2.fromOffset(0, 296)
	b1x.Size = UDim2.fromOffset(242, 62)
	b1x.BackgroundColor3 = Color3.new(1, 1, 1)
	b1x.BorderSizePixel = 0
	b1x.Text = ""
	b1x.AutoButtonColor = false
	b1x.ZIndex = 6
	Theme.addCorner(b1x, UDim.new(0, 10))
	local s1x = Theme.addStroke(b1x, Color3.fromRGB(134, 239, 172), 1.6, 0.05)
	b1x.Parent = centerCol
	roll1xBtn = b1x
	roll1xStroke = s1x

	local g1x = Instance.new("UIGradient")
	g1x.Rotation = 90
	g1x.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(74, 222, 128)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(21, 128, 61)),
	})
	g1x.Parent = b1x
	roll1xGrad = g1x

	local t1x = Instance.new("TextLabel")
	t1x.BackgroundTransparency = 1
	t1x.Position = UDim2.fromOffset(8, 8)
	t1x.Size = UDim2.new(1, -16, 0, 24)
	t1x.Font = Enum.Font.GothamBlack
	t1x.Text = "[КРУТИТЬ 1X]"
	t1x.TextColor3 = Color3.fromRGB(255, 255, 255)
	t1x.TextSize = 17
	t1x.ZIndex = 7
	t1x.Parent = b1x
	roll1xTitle = t1x

	local p1x = Instance.new("TextLabel")
	p1x.BackgroundTransparency = 1
	p1x.Position = UDim2.fromOffset(8, 34)
	p1x.Size = UDim2.new(1, -16, 0, 20)
	p1x.Font = Theme.Fonts.SemiBold
	p1x.Text = "(1 000 ₽)"
	p1x.TextColor3 = Color3.fromRGB(220, 252, 231)
	p1x.TextSize = 13
	p1x.ZIndex = 7
	p1x.Parent = b1x
	roll1xPrice = p1x

	b1x.Activated:Connect(function()
		if callbacks and cachedNearComputer and cachedCanRoll1x and not cachedBusy then
			callbacks.onRollRequested(1)
		end
	end)

	-- Right Blue Multi-Roll Button
	local bNx = Instance.new("TextButton")
	bNx.Name = "RollBatchButton"
	bNx.Position = UDim2.fromOffset(256, 296)
	bNx.Size = UDim2.fromOffset(242, 62)
	bNx.BackgroundColor3 = Color3.new(1, 1, 1)
	bNx.BorderSizePixel = 0
	bNx.Text = ""
	bNx.AutoButtonColor = false
	bNx.ZIndex = 6
	Theme.addCorner(bNx, UDim.new(0, 10))
	local sNx = Theme.addStroke(bNx, Color3.fromRGB(125, 211, 252), 1.6, 0.05)
	bNx.Parent = centerCol
	rollBatchBtn = bNx
	rollBatchStroke = sNx

	local gNx = Instance.new("UIGradient")
	gNx.Rotation = 90
	gNx.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(56, 189, 248)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(2, 132, 199)),
	})
	gNx.Parent = bNx
	rollBatchGrad = gNx

	local tNx = Instance.new("TextLabel")
	tNx.BackgroundTransparency = 1
	tNx.Position = UDim2.fromOffset(8, 8)
	tNx.Size = UDim2.new(1, -16, 0, 24)
	tNx.Font = Enum.Font.GothamBlack
	tNx.Text = "[КРУТИТЬ 2X]"
	tNx.TextColor3 = Color3.fromRGB(255, 255, 255)
	tNx.TextSize = 17
	tNx.ZIndex = 7
	tNx.Parent = bNx
	rollBatchTitle = tNx

	local pNx = Instance.new("TextLabel")
	pNx.BackgroundTransparency = 1
	pNx.Position = UDim2.fromOffset(8, 34)
	pNx.Size = UDim2.new(1, -16, 0, 20)
	pNx.Font = Theme.Fonts.SemiBold
	pNx.Text = "(2 000 ₽)"
	pNx.TextColor3 = Color3.fromRGB(224, 242, 254)
	pNx.TextSize = 13
	pNx.ZIndex = 7
	pNx.Parent = bNx
	rollBatchPrice = pNx

	bNx.Activated:Connect(function()
		if callbacks and cachedNearComputer and cachedCanRollBatch and not cachedBusy then
			callbacks.onRollRequested(cachedBatchTarget)
		end
	end)

	-- Bottom Centered Gold Auto-Roll Button
	local aBtn = Instance.new("TextButton")
	aBtn.Name = "AutoRollButton"
	aBtn.AnchorPoint = Vector2.new(0.5, 0)
	aBtn.Position = UDim2.fromOffset(math.floor(ROULETTE_VIEWPORT_W / 2), 368)
	aBtn.Size = UDim2.fromOffset(252, 58)
	aBtn.BackgroundColor3 = Color3.new(1, 1, 1)
	aBtn.BorderSizePixel = 0
	aBtn.Text = ""
	aBtn.AutoButtonColor = false
	aBtn.ZIndex = 6
	Theme.addCorner(aBtn, UDim.new(0, 10))
	local aStroke = Theme.addStroke(aBtn, Color3.fromRGB(254, 240, 138), 1.6, 0.05)
	aBtn.Parent = centerCol
	autoRollBtn = aBtn
	autoRollStroke = aStroke

	local aGrad = Instance.new("UIGradient")
	aGrad.Rotation = 90
	aGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(252, 211, 77)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(217, 119, 6)),
	})
	aGrad.Parent = aBtn
	autoRollGrad = aGrad

	local aTitle = Instance.new("TextLabel")
	aTitle.BackgroundTransparency = 1
	aTitle.Position = UDim2.fromOffset(8, 7)
	aTitle.Size = UDim2.new(1, -16, 0, 22)
	aTitle.Font = Enum.Font.GothamBlack
	aTitle.Text = "[АВТОКРУТКА]"
	aTitle.TextColor3 = Color3.fromRGB(28, 18, 4)
	aTitle.TextSize = 16
	aTitle.ZIndex = 7
	aTitle.Parent = aBtn
	autoRollTitle = aTitle

	local aSub = Instance.new("TextLabel")
	aSub.BackgroundTransparency = 1
	aSub.Position = UDim2.fromOffset(8, 30)
	aSub.Size = UDim2.new(1, -16, 0, 18)
	aSub.Font = Theme.Fonts.Bold
	aSub.Text = "(ВЫКЛ)"
	aSub.TextColor3 = Color3.fromRGB(66, 32, 6)
	aSub.TextSize = 12
	aSub.ZIndex = 7
	aSub.Parent = aBtn
	autoRollSub = aSub

	aBtn.Activated:Connect(function()
		if not callbacks or not cachedNearComputer or cachedBusy then
			return
		end
		if cachedAutoRollUnlocked then
			callbacks.onToggleAutoRoll(not cachedAutoRollActive)
		else
			callbacks.onOpenUpgrades()
		end
	end)

	-- =========================================================================
	-- RIGHT COLUMN: "УЛУЧШЕНИЯ И КРАФТ" + [УЛУЧШИТЬ НОМЕР]
	-- =========================================================================
	local rightPanel = createColumnPanel(root, "CraftPanel", 820, 2, 282, 443)

	local rightHeader = Instance.new("TextLabel")
	rightHeader.BackgroundTransparency = 1
	rightHeader.Position = UDim2.fromOffset(10, 6)
	rightHeader.Size = UDim2.new(1, -20, 0, 22)
	rightHeader.Font = Enum.Font.GothamBlack
	rightHeader.Text = "УЛУЧШЕНИЯ И КРАФТ"
	rightHeader.TextColor3 = Color3.fromRGB(248, 250, 252)
	rightHeader.TextSize = 15
	rightHeader.ZIndex = 5
	rightHeader.Parent = rightPanel

	local rightDiv = Instance.new("Frame")
	rightDiv.Position = UDim2.fromOffset(14, 32)
	rightDiv.Size = UDim2.new(1, -28, 0, 1)
	rightDiv.BackgroundColor3 = Color3.fromRGB(72, 96, 130)
	rightDiv.BackgroundTransparency = 0.35
	rightDiv.BorderSizePixel = 0
	rightDiv.ZIndex = 5
	rightDiv.Parent = rightPanel

	local craftCard = Instance.new("Frame")
	craftCard.Name = "CraftShowcaseCard"
	craftCard.Position = UDim2.fromOffset(14, 42)
	craftCard.Size = UDim2.new(1, -28, 0, 326)
	craftCard.BackgroundColor3 = Color3.fromRGB(15, 23, 37)
	craftCard.BorderSizePixel = 0
	craftCard.ZIndex = 5
	Theme.addCorner(craftCard, UDim.new(0, 10))
	Theme.addStroke(craftCard, Color3.fromRGB(48, 68, 98), 1.3, 0.15)
	craftCard.Parent = rightPanel

	local craftSub = Instance.new("TextLabel")
	craftSub.BackgroundTransparency = 1
	craftSub.Position = UDim2.fromOffset(8, 10)
	craftSub.Size = UDim2.new(1, -16, 0, 20)
	craftSub.Font = Theme.Fonts.Bold
	craftSub.Text = "Повысить престиж / рамку"
	craftSub.TextColor3 = Color3.fromRGB(241, 245, 249)
	craftSub.TextSize = 13
	craftSub.ZIndex = 6
	craftSub.Parent = craftCard

	-- Visual Recipe Preview (2 inputs + -> 3 prestigious frames)
	local in1 = createMiniGostPlate(92, 26, "ОЕК", "342", "799", nil)
	in1.Position = UDim2.fromOffset(12, 74)
	in1.ZIndex = 6
	in1.Parent = craftCard

	local plusLbl = Instance.new("TextLabel")
	plusLbl.BackgroundTransparency = 1
	plusLbl.Position = UDim2.fromOffset(12, 104)
	plusLbl.Size = UDim2.fromOffset(92, 18)
	plusLbl.Font = Enum.Font.GothamBlack
	plusLbl.Text = "+"
	plusLbl.TextColor3 = Color3.fromRGB(248, 250, 252)
	plusLbl.TextSize = 16
	plusLbl.ZIndex = 6
	plusLbl.Parent = craftCard

	local in2 = createMiniGostPlate(92, 26, "ТЕМ", "777", "190", nil)
	in2.Position = UDim2.fromOffset(12, 126)
	in2.ZIndex = 6
	in2.Parent = craftCard

	local arrowMid = Instance.new("TextLabel")
	arrowMid.BackgroundTransparency = 1
	arrowMid.Position = UDim2.fromOffset(106, 98)
	arrowMid.Size = UDim2.fromOffset(26, 26)
	arrowMid.Font = Enum.Font.GothamBlack
	arrowMid.Text = "->"
	arrowMid.TextColor3 = Color3.fromRGB(250, 204, 21)
	arrowMid.TextSize = 18
	arrowMid.ZIndex = 6
	arrowMid.Parent = craftCard

	local out1 = createMiniGostPlate(104, 28, "ОЕК", "342", "799", Color3.fromRGB(250, 204, 21), "ФСБ РОССИИ")
	out1.Position = UDim2.fromOffset(136, 44)
	out1.ZIndex = 6
	out1.Parent = craftCard

	local or1 = Instance.new("TextLabel")
	or1.BackgroundTransparency = 1
	or1.Position = UDim2.fromOffset(136, 86)
	or1.Size = UDim2.fromOffset(104, 14)
	or1.Font = Theme.Fonts.SemiBold
	or1.Text = "или"
	or1.TextColor3 = Color3.fromRGB(168, 178, 194)
	or1.TextSize = 10
	or1.ZIndex = 6
	or1.Parent = craftCard

	local out2 = createMiniGostPlate(104, 28, "ТЕМ", "777", "190", Color3.fromRGB(148, 163, 184), "УПРАВЛЕНИЕ")
	out2.Position = UDim2.fromOffset(136, 102)
	out2.ZIndex = 6
	out2.Parent = craftCard

	local or2 = Instance.new("TextLabel")
	or2.BackgroundTransparency = 1
	or2.Position = UDim2.fromOffset(136, 144)
	or2.Size = UDim2.fromOffset(104, 14)
	or2.Font = Theme.Fonts.SemiBold
	or2.Text = "или"
	or2.TextColor3 = Color3.fromRGB(168, 178, 194)
	or2.TextSize = 10
	or2.ZIndex = 6
	or2.Parent = craftCard

	local out3 = createMiniGostPlate(104, 28, "МММ", "007", "99", Color3.fromRGB(56, 189, 248), "СПЕЦРАМКА")
	out3.Position = UDim2.fromOffset(136, 160)
	out3.ZIndex = 6
	out3.Parent = craftCard

	local chanceLbl = Instance.new("TextLabel")
	chanceLbl.BackgroundTransparency = 1
	chanceLbl.Position = UDim2.fromOffset(10, 224)
	chanceLbl.Size = UDim2.new(1, -20, 0, 22)
	chanceLbl.RichText = true
	chanceLbl.Font = Theme.Fonts.Bold
	chanceLbl.Text = 'Шанс улучшения: <font color="#4ADE80">70%</font>'
	chanceLbl.TextColor3 = Color3.fromRGB(226, 232, 240)
	chanceLbl.TextSize = 13
	chanceLbl.ZIndex = 6
	chanceLbl.Parent = craftCard

	local costLbl = Instance.new("TextLabel")
	costLbl.BackgroundTransparency = 1
	costLbl.Position = UDim2.fromOffset(10, 252)
	costLbl.Size = UDim2.new(1, -20, 0, 22)
	costLbl.RichText = true
	costLbl.Font = Theme.Fonts.Bold
	costLbl.Text = 'Стоимость прокачки: <font color="#FACC15">2 500 ₽</font>'
	costLbl.TextColor3 = Color3.fromRGB(226, 232, 240)
	costLbl.TextSize = 12
	costLbl.ZIndex = 6
	costLbl.Parent = craftCard

	local upgradeBtn = Instance.new("TextButton")
	upgradeBtn.Name = "OpenUpgradeTabButton"
	upgradeBtn.Position = UDim2.fromOffset(14, 378)
	upgradeBtn.Size = UDim2.new(1, -28, 0, 54)
	upgradeBtn.BackgroundColor3 = Color3.new(1, 1, 1)
	upgradeBtn.BorderSizePixel = 0
	upgradeBtn.Text = ""
	upgradeBtn.AutoButtonColor = false
	upgradeBtn.ZIndex = 6
	Theme.addCorner(upgradeBtn, UDim.new(0, 10))
	Theme.addStroke(upgradeBtn, Color3.fromRGB(56, 189, 248), 1.8, 0.08)
	upgradeBtn.Parent = rightPanel

	local uGrad = Instance.new("UIGradient")
	uGrad.Rotation = 90
	uGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(36, 52, 76)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(20, 30, 46)),
	})
	uGrad.Parent = upgradeBtn

	local uTitle = Instance.new("TextLabel")
	uTitle.BackgroundTransparency = 1
	uTitle.Position = UDim2.fromOffset(8, 8)
	uTitle.Size = UDim2.new(1, -16, 0, 22)
	uTitle.Font = Enum.Font.GothamBlack
	uTitle.Text = "[УЛУЧШИТЬ НОМЕР]"
	uTitle.TextColor3 = Color3.fromRGB(255, 255, 255)
	uTitle.TextSize = 15
	uTitle.ZIndex = 7
	uTitle.Parent = upgradeBtn

	local uSub = Instance.new("TextLabel")
	uSub.BackgroundTransparency = 1
	uSub.Position = UDim2.fromOffset(8, 30)
	uSub.Size = UDim2.new(1, -16, 0, 16)
	uSub.Font = Theme.Fonts.SemiBold
	uSub.Text = "(UPGRADE)"
	uSub.TextColor3 = Color3.fromRGB(165, 243, 252)
	uSub.TextSize = 11
	uSub.ZIndex = 7
	uSub.Parent = upgradeBtn

	upgradeBtn.Activated:Connect(function()
		if callbacks then
			callbacks.onOpenUpgrades()
		end
	end)
end

--- Animates the roulette tape to land on the winning plate and highlights the Hero Showcase.
function RollPage.showServerRollResult(result: { [string]: any })
	local allPlates = (result.plates or {}) :: { PlateRecord }
	if #allPlates == 0 then
		return
	end

	-- Select the rarest plate from batch roll to showcase & land on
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

	if rouletteTape then
		if activeRouletteTween then
			activeRouletteTween:Cancel()
			activeRouletteTween = nil
		end
		for _, ch in rouletteTape:GetChildren() do
			if ch:IsA("GuiObject") then
				ch:Destroy()
			end
		end

		local totalTiles = 22
		local winIndex = 18
		for i = 1, totalTiles do
			local letters: string
			local digits: string
			local region: string
			local rarityId: string
			if i == winIndex then
				letters = bestPlate.letters
				digits = bestPlate.digits
				region = bestPlate.region
				rarityId = bestPlate.rarity
			else
				local decoy = ROULETTE_DECOY_POOL[rouletteRng:NextInteger(1, #ROULETTE_DECOY_POOL)]
				letters = decoy.letters
				digits = decoy.digits
				region = decoy.region
				rarityId = decoy.rarity
			end
			local tile = createMiniGostPlate(
				ROULETTE_TILE_W,
				ROULETTE_TILE_H,
				letters,
				digits,
				region,
				Theme.getRarityColor(rarityId)
			)
			tile.Position = UDim2.fromOffset(10 + (i - 1) * ROULETTE_STRIDE, 0)
			tile.ZIndex = 6
			tile.Parent = rouletteTape
		end

		local yPos = math.floor((64 - ROULETTE_TILE_H) / 2)
		rouletteTape.Size = UDim2.fromOffset(totalTiles * ROULETTE_STRIDE + 20, ROULETTE_TILE_H)
		rouletteTape.Position = UDim2.fromOffset(0, yPos)

		local targetCenterOffset = 10 + (winIndex - 1) * ROULETTE_STRIDE + math.floor(ROULETTE_TILE_W / 2)
		local targetX = math.floor(ROULETTE_VIEWPORT_W / 2) - targetCenterOffset

		local tw = TweenService:Create(rouletteTape, ROULETTE_TWEEN_INFO, {
			Position = UDim2.fromOffset(targetX, yPos),
		})
		activeRouletteTween = tw
		tw:Play()
	end

	updateHeroShowcase(bestPlate.letters, bestPlate.digits, bestPlate.region, bestPlate.rarity, true)
end

--- Updates controls, live discounted roll prices, collection counter, and auto-roll button state.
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

	if collectionCounterLabel then
		collectionCounterLabel.Text = `Коллекция номеров: {#snapshot.plates}/{ProfileConfig.MAX_COLLECTION_SIZE}`
	end

	local costMult = computeEffectiveCostMultiplier(snapshot)
	local cost1x = EconomyConfig.getRollCost(1, costMult) or EconomyConfig.ROLL_COST
	local hasSpace1x = (#snapshot.plates + 1) <= ProfileConfig.MAX_COLLECTION_SIZE
	local can1x = cachedNearComputer and hasSpace1x and snapshot.balance >= cost1x and not isBusy
	cachedCanRoll1x = can1x

	if roll1xTitle and roll1xPrice and roll1xGrad and roll1xStroke then
		roll1xTitle.Text = if isBusy then "[...]" else "[КРУТИТЬ 1X]"
		if not cachedNearComputer then
			roll1xPrice.Text = "(Подойдите к ПК)"
		elseif not hasSpace1x then
			roll1xPrice.Text = "(Склад полон)"
		else
			roll1xPrice.Text = `({Theme.formatCurrency(cost1x)})`
		end

		if can1x then
			roll1xGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(74, 222, 128)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(21, 128, 61)),
			})
			roll1xStroke.Color = Color3.fromRGB(134, 239, 172)
		else
			roll1xGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(51, 65, 85)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(30, 41, 59)),
			})
			roll1xStroke.Color = Color3.fromRGB(100, 116, 139)
		end
	end

	local maxUnlocked = math.clamp(snapshot.upgrades.multiRoll, 1, EconomyConfig.MAX_MULTI_ROLL_LEVEL)
	local batchUnlocked = maxUnlocked >= 2
	local batchCount = if batchUnlocked then maxUnlocked else 2
	cachedBatchTarget = batchCount
	local costBatch = EconomyConfig.getRollCost(batchCount, costMult) or (EconomyConfig.ROLL_COST * batchCount)
	local hasSpaceBatch = (#snapshot.plates + batchCount) <= ProfileConfig.MAX_COLLECTION_SIZE
	local canBatch = cachedNearComputer and batchUnlocked and hasSpaceBatch and snapshot.balance >= costBatch and not isBusy
	cachedCanRollBatch = canBatch

	if rollBatchTitle and rollBatchPrice and rollBatchGrad and rollBatchStroke then
		rollBatchTitle.Text = `[КРУТИТЬ {batchCount}X]`
		if not batchUnlocked then
			rollBatchPrice.Text = "(Нужен Пресс Ур.2)"
		elseif not cachedNearComputer then
			rollBatchPrice.Text = "(Подойдите к ПК)"
		elseif not hasSpaceBatch then
			rollBatchPrice.Text = "(Мало места)"
		else
			rollBatchPrice.Text = `({Theme.formatCurrency(costBatch)})`
		end

		if canBatch then
			rollBatchGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(56, 189, 248)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(2, 132, 199)),
			})
			rollBatchStroke.Color = Color3.fromRGB(125, 211, 252)
		else
			rollBatchGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(51, 65, 85)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(30, 41, 59)),
			})
			rollBatchStroke.Color = Color3.fromRGB(100, 116, 139)
		end
	end

	if autoRollTitle and autoRollSub and autoRollGrad and autoRollStroke then
		if not cachedAutoRollUnlocked then
			autoRollTitle.Text = "[АВТОКРУТКА]"
			autoRollTitle.TextColor3 = Color3.fromRGB(203, 213, 225)
			autoRollSub.Text = "(Нужен Ур.1 в Улучшении)"
			autoRollSub.TextColor3 = Color3.fromRGB(148, 163, 184)
			autoRollGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(51, 65, 85)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(30, 41, 59)),
			})
			autoRollStroke.Color = Color3.fromRGB(100, 116, 139)
		elseif autoRollActive then
			autoRollTitle.Text = "[АВТОКРУТКА: ВКЛ]"
			autoRollTitle.TextColor3 = Color3.fromRGB(255, 255, 255)
			autoRollSub.Text = "(Нажмите чтобы выключить)"
			autoRollSub.TextColor3 = Color3.fromRGB(220, 252, 231)
			autoRollGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(34, 197, 94)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(21, 128, 61)),
			})
			autoRollStroke.Color = Color3.fromRGB(134, 239, 172)
		else
			autoRollTitle.Text = "[АВТОКРУТКА]"
			autoRollTitle.TextColor3 = Color3.fromRGB(28, 18, 4)
			autoRollSub.Text = "(ВЫКЛ · Нажмите для старта)"
			autoRollSub.TextColor3 = Color3.fromRGB(66, 32, 6)
			autoRollGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(252, 211, 77)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(217, 119, 6)),
			})
			autoRollStroke.Color = Color3.fromRGB(254, 240, 138)
		end
	end
end

return RollPage
