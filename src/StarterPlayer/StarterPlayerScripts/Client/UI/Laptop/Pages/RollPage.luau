--!strict
--[[
	RollPage: Dark Slate & Metallic Garage 7-Reel Russian License Plate Slot Machine
	("КРУТИТЬ НОМЕР / ROLL PLATE").
	- Left Panel: "ШАНСЫ И КОМБИНАЦИИ" (win rates + GOST mini plates + live Roll Luck stats).
	- Center Panel: "БАРАБАН РОЛЛА СИМВОЛОВ" 7-reel cylindrical slot drum with TweenService
	  reel spinning, center payline arrows, sparks, status/result banner, and 3 glossy action buttons.
	- Right Panel: "ОПЦИИ И НАСТРОЙКИ РОЛЛА" radio mode, Skip Animation & Auto-Sell checkboxes,
	  and Special Boosters cards ("Клевер удачи", "Купон на перекрутку").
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
	onToggleAutoSell: ((nextEnabled: boolean) -> ())?,
	onUseShopItem: ((itemId: string) -> ())?,
}

type ReelHandle = {
	viewport: Frame,
	tape: Frame,
	cellHeight: number,
	pool: { string },
	fontSize: number,
	activeTween: Tween?,
}

local COLOR_CARD_BG = Color3.fromRGB(40, 48, 58) -- #28303A
local COLOR_DEEP_BG = Color3.fromRGB(20, 24, 29) -- #14181D
local COLOR_STROKE = Color3.fromRGB(60, 71, 86) -- #3C4756
local COLOR_GOLD = Color3.fromRGB(255, 184, 0) -- #FFB800
local COLOR_EMERALD = Color3.fromRGB(46, 204, 113) -- #2ECC71
local COLOR_BLUE = Color3.fromRGB(52, 152, 219) -- #3498DB
local COLOR_PURPLE = Color3.fromRGB(155, 89, 182) -- #9B59B6
local COLOR_CYAN = Color3.fromRGB(0, 210, 211) -- #00D2D3
local COLOR_CRIMSON = Color3.fromRGB(231, 76, 60) -- #E74C3C

local LETTER_POOL: { string } = PlateConfig.ALLOWED_LETTERS
local DIGIT_POOL: { string } = { "0", "1", "2", "3", "4", "5", "6", "7", "8", "9" }
local REGION_POOL: { string } = { "77", "97", "99", "177", "197", "199", "777", "797", "799", "78", "178", "50", "150", "750" }

local LEFT_CELL_H = 52
local REGION_CELL_H = 38

local RollPage = {}

local mounted = false
local callbacks: RollCallbacks? = nil
local cachedNearComputer = true
local cachedAutoRollActive = false
local cachedAutoRollUnlocked = false
local cachedAutoSellUnlocked = false
local cachedAutoSellEnabled = false
local cachedBatchTarget = 2
local cachedCanRoll1x = false
local cachedCanRollBatch = false
local cachedBusy = false

local skipAnimation = false
local fastModeSelected = false
local bestOwnedLuckItemId: string? = nil
local bestOwnedTicketItemId: string? = nil

-- Dynamic UI handles
local luckBonusLabel: TextLabel? = nil
local rollCountLabel: TextLabel? = nil
local drumStatusLabel: TextLabel? = nil
local resultBannerLabel: TextLabel? = nil
local resultBannerStroke: UIStroke? = nil

local reelHandles: { ReelHandle } = {}
local drumRng = Random.new()
local rollAnimToken = 0

local roll1xGrad: UIGradient? = nil
local roll1xStroke: UIStroke? = nil
local roll1xTitle: TextLabel? = nil
local roll1xSub: TextLabel? = nil

local rollBatchGrad: UIGradient? = nil
local rollBatchStroke: UIStroke? = nil
local rollBatchTitle: TextLabel? = nil
local rollBatchSub: TextLabel? = nil

local vipBtnGrad: UIGradient? = nil
local vipBtnStroke: UIStroke? = nil
local vipBtnTitle: TextLabel? = nil
local vipBtnSub: TextLabel? = nil

local radio1Dot: Frame? = nil
local radio1Ring: UIStroke? = nil
local radio10Dot: Frame? = nil
local radio10Ring: UIStroke? = nil

local skipBoxFrame: Frame? = nil
local skipBoxCheck: TextLabel? = nil
local autoSellBoxFrame: Frame? = nil
local autoSellBoxCheck: TextLabel? = nil
local autoSellTextLabel: TextLabel? = nil

local luckCountLabel: TextLabel? = nil
local luckUseBtn: TextButton? = nil
local luckUseBg: Frame? = nil
local ticketCountLabel: TextLabel? = nil
local ticketUseBtn: TextButton? = nil
local ticketUseBg: Frame? = nil

local function formatSpacePlate(letters: string, digits: string): string
	local chars = PlateFormatter.splitLetters(letters)
	if #chars == 3 then
		return `{chars[1]} {digits} {chars[2]}{chars[3]}`
	end
	return `{letters} {digits}`
end

local function createFourLeafCloverIcon(size: number): Frame
	local root = Instance.new("Frame")
	root.Name = "CloverIcon"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromOffset(size, size)

	local leafSz = math.max(6, math.floor(size * 0.44))
	local offsets = {
		{ 0.30, 0.28 },
		{ 0.70, 0.28 },
		{ 0.30, 0.64 },
		{ 0.70, 0.64 },
	}
	for idx, pt in offsets do
		local leaf = Instance.new("Frame")
		leaf.Name = `Leaf_{idx}`
		leaf.AnchorPoint = Vector2.new(0.5, 0.5)
		leaf.Position = UDim2.fromScale(pt[1], pt[2])
		leaf.Size = UDim2.fromOffset(leafSz, leafSz)
		leaf.BackgroundColor3 = COLOR_EMERALD
		leaf.BorderSizePixel = 0
		Theme.addCorner(leaf, Theme.Radii.Pill)
		leaf.Parent = root
	end

	local stem = Instance.new("Frame")
	stem.Name = "Stem"
	stem.AnchorPoint = Vector2.new(0.5, 1)
	stem.Position = UDim2.fromScale(0.5, 0.96)
	stem.Size = UDim2.fromOffset(math.max(2, math.floor(size * 0.14)), math.max(5, math.floor(size * 0.32)))
	stem.BackgroundColor3 = Color3.fromRGB(30, 150, 82)
	stem.BorderSizePixel = 0
	stem.Parent = root

	return root
end

local function createTicketIcon(size: number): Frame
	local root = Instance.new("Frame")
	root.Name = "TicketIcon"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromOffset(size, size)

	local card = Instance.new("Frame")
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.Size = UDim2.fromOffset(size - 2, math.floor(size * 0.68))
	card.Rotation = -8
	card.BackgroundColor3 = COLOR_CRIMSON
	card.BorderSizePixel = 0
	Theme.addCorner(card, UDim.new(0, 4))
	Theme.addStroke(card, Color3.fromRGB(245, 183, 177), 1.2, 0)
	card.Parent = root

	local stubLine = Instance.new("Frame")
	stubLine.Position = UDim2.fromScale(0.68, 0.14)
	stubLine.Size = UDim2.new(0, 1.5, 0.72, 0)
	stubLine.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	stubLine.BackgroundTransparency = 0.25
	stubLine.BorderSizePixel = 0
	stubLine.ZIndex = 2
	stubLine.Parent = card

	return root
end

local function createMiniGostPlate(
	width: number,
	height: number,
	letters: string,
	digits: string,
	region: string,
	frameColor: Color3
): Frame
	local plate = Instance.new("Frame")
	plate.Name = "MiniGostPlate"
	plate.Size = UDim2.fromOffset(width, height)
	plate.BackgroundColor3 = Color3.fromRGB(245, 247, 250)
	plate.BorderSizePixel = 0
	Theme.addCorner(plate, UDim.new(0, 5))
	Theme.addStroke(plate, frameColor, 1.6, 0)

	local divX = math.floor(width * 0.72)
	local mainLbl = Instance.new("TextLabel")
	mainLbl.BackgroundTransparency = 1
	mainLbl.Position = UDim2.fromOffset(3, 0)
	mainLbl.Size = UDim2.fromOffset(divX - 5, height)
	mainLbl.Font = Enum.Font.GothamBlack
	mainLbl.Text = formatSpacePlate(letters, digits)
	mainLbl.TextColor3 = Color3.fromRGB(18, 22, 28)
	mainLbl.TextWrapped = false
	mainLbl.TextScaled = true
	mainLbl.ZIndex = 2
	mainLbl.Parent = plate

	local constraint = Instance.new("UITextSizeConstraint")
	constraint.MinTextSize = 8
	constraint.MaxTextSize = 13
	constraint.Parent = mainLbl

	local div = Instance.new("Frame")
	div.Position = UDim2.fromOffset(divX, 2)
	div.Size = UDim2.new(0, 1.5, 1, -4)
	div.BackgroundColor3 = Color3.fromRGB(28, 32, 40)
	div.BorderSizePixel = 0
	div.ZIndex = 2
	div.Parent = plate

	local regLbl = Instance.new("TextLabel")
	regLbl.BackgroundTransparency = 1
	regLbl.Position = UDim2.fromOffset(divX + 2, 1)
	regLbl.Size = UDim2.fromOffset(width - divX - 4, math.floor(height * 0.56))
	regLbl.Font = Theme.Fonts.Bold
	regLbl.Text = region
	regLbl.TextColor3 = Color3.fromRGB(18, 22, 28)
	regLbl.TextScaled = true
	regLbl.ZIndex = 2
	regLbl.Parent = plate

	local rusLbl = Instance.new("TextLabel")
	rusLbl.BackgroundTransparency = 1
	rusLbl.Position = UDim2.fromOffset(divX + 2, math.floor(height * 0.54))
	rusLbl.Size = UDim2.fromOffset(16, math.max(7, math.floor(height * 0.36)))
	rusLbl.Font = Theme.Fonts.Bold
	rusLbl.Text = "RUS"
	rusLbl.TextColor3 = Color3.fromRGB(30, 36, 44)
	rusLbl.TextScaled = true
	rusLbl.ZIndex = 2
	rusLbl.Parent = plate

	local flag = Instance.new("Frame")
	flag.AnchorPoint = Vector2.new(1, 0.5)
	flag.Position = UDim2.new(1, -3, 0.74, 0)
	flag.Size = UDim2.fromOffset(11, 7)
	flag.BackgroundTransparency = 1
	flag.BorderSizePixel = 0
	flag.ZIndex = 2
	flag.Parent = plate

	local stripes = {
		Color3.fromRGB(246, 248, 252),
		Color3.fromRGB(30, 88, 214),
		Color3.fromRGB(216, 40, 52),
	}
	for b = 1, 3 do
		local st = Instance.new("Frame")
		st.Position = UDim2.fromScale(0, (b - 1) / 3)
		st.Size = UDim2.fromScale(1, 1 / 3 + 0.02)
		st.BackgroundColor3 = stripes[b]
		st.BorderSizePixel = 0
		st.ZIndex = 2
		st.Parent = flag
	end

	return plate
end

local function populateReelCells(handle: ReelHandle, symbols: { string })
	for _, ch in handle.tape:GetChildren() do
		if ch:IsA("GuiObject") then
			ch:Destroy()
		end
	end
	for idx, sym in symbols do
		local cell = Instance.new("TextLabel")
		cell.Name = `Cell_{idx}`
		cell.BackgroundTransparency = 1
		cell.Position = UDim2.fromOffset(0, (idx - 1) * handle.cellHeight)
		cell.Size = UDim2.new(1, 0, 0, handle.cellHeight)
		cell.Font = Enum.Font.GothamBlack
		cell.Text = sym
		cell.TextColor3 = Color3.fromRGB(18, 22, 28)
		cell.TextSize = handle.fontSize
		cell.ZIndex = 6
		cell.Parent = handle.tape
	end
	handle.tape.Size = UDim2.new(1, 0, 0, #symbols * handle.cellHeight)
end

local function setIdleDrumCombo(l1: string, d1: string, d2: string, d3: string, l2: string, l3: string, reg: string)
	local targets = { l1, d1, d2, d3, l2, l3, reg }
	for idx, handle in reelHandles do
		local mid = targets[idx] or "?"
		local topSym = handle.pool[((idx * 3) % #handle.pool) + 1]
		local botSym = handle.pool[((idx * 7 + 1) % #handle.pool) + 1]
		populateReelCells(handle, { topSym, mid, botSym })
		handle.tape.Position = UDim2.fromOffset(0, 0)
	end
end

local function spinReelsTo(letters: string, digits: string, region: string, rarityId: string, instant: boolean)
	rollAnimToken += 1
	local myToken = rollAnimToken

	local chars = PlateFormatter.splitLetters(letters)
	local l1 = chars[1] or "А"
	local l2 = chars[2] or "А"
	local l3 = chars[3] or "А"
	local d1 = string.sub(digits, 1, 1)
	local d2 = string.sub(digits, 2, 2)
	local d3 = string.sub(digits, 3, 3)

	local targets = { l1, d1, d2, d3, l2, l3, region }
	local formatted = `{l1} {digits} {l2}{l3} {region}`
	local rColor = Theme.getRarityColor(rarityId)

	if instant then
		for _, handle in reelHandles do
			if handle.activeTween then
				handle.activeTween:Cancel()
				handle.activeTween = nil
			end
		end
		setIdleDrumCombo(l1, d1, d2, d3, l2, l3, region)
		if drumStatusLabel then
			drumStatusLabel.Text = "ГОТОВ К РОЛЛУ (READY)"
			drumStatusLabel.TextColor3 = Color3.fromRGB(203, 213, 225)
		end
		if resultBannerLabel and resultBannerStroke then
			resultBannerLabel.Text = `* ПОЛУЧЕННАЯ КОМБИНАЦИЯ: {formatted} *`
			resultBannerLabel.TextColor3 = rColor
			resultBannerStroke.Color = rColor
		end
		return
	end

	if drumStatusLabel then
		drumStatusLabel.Text = "КРУТИТСЯ... (ROLLING...)"
		drumStatusLabel.TextColor3 = COLOR_GOLD
	end
	if resultBannerLabel and resultBannerStroke then
		resultBannerLabel.Text = "* ПОЛУЧАЕМ КОМБИНАЦИЮ... *"
		resultBannerLabel.TextColor3 = COLOR_GOLD
		resultBannerStroke.Color = COLOR_GOLD
	end

	local longestTime = 0
	for idx, handle in reelHandles do
		if handle.activeTween then
			handle.activeTween:Cancel()
			handle.activeTween = nil
		end

		local totalCells = 11 + idx * 2
		local targetIdx = totalCells - 1
		local symbols = table.create(totalCells)
		for i = 1, totalCells do
			if i == targetIdx then
				symbols[i] = targets[idx] or "?"
			else
				symbols[i] = handle.pool[drumRng:NextInteger(1, #handle.pool)]
			end
		end

		populateReelCells(handle, symbols)
		handle.tape.Position = UDim2.fromOffset(0, 0)

		local endY = -((targetIdx - 2) * handle.cellHeight)
		local duration = 0.58 + idx * 0.11
		longestTime = math.max(longestTime, duration)

		local tw = TweenService:Create(
			handle.tape,
			TweenInfo.new(duration, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
			{ Position = UDim2.fromOffset(0, endY) }
		)
		handle.activeTween = tw
		tw:Play()
	end

	task.delay(longestTime + 0.05, function()
		if rollAnimToken ~= myToken then
			return
		end
		if drumStatusLabel then
			drumStatusLabel.Text = "ГОТОВ К РОЛЛУ (READY)"
			drumStatusLabel.TextColor3 = Color3.fromRGB(203, 213, 225)
		end
		if resultBannerLabel and resultBannerStroke then
			resultBannerLabel.Text = `* ПОЛУЧЕННАЯ КОМБИНАЦИЯ: {formatted} *`
			resultBannerLabel.TextColor3 = rColor
			resultBannerStroke.Color = rColor
		end
	end)
end

local function createCardPanel(parent: Instance, name: string, x: number, y: number, w: number, h: number): Frame
	local card = Instance.new("Frame")
	card.Name = name
	card.Position = UDim2.fromOffset(x, y)
	card.Size = UDim2.fromOffset(w, h)
	card.BackgroundColor3 = COLOR_CARD_BG
	card.BorderSizePixel = 0
	card.ZIndex = 4
	Theme.addCorner(card, UDim.new(0, 10))
	Theme.addStroke(card, COLOR_STROKE, 1.5, 0)
	card.Parent = parent
	return card
end

local function computeLuckBonusPercent(snapshot: ProfileSnapshot): (number, boolean)
	local now = os.time()
	local lvlBonus = LevelConfig.getBonusesForLevel(snapshot.level or 1).luckBonus
	local preserveMult = 1.0
	local anyActive = lvlBonus > 0

	if snapshot.cellarBuffs and snapshot.cellarBuffs.activeId and (snapshot.cellarBuffs.expiresAt or 0) > now then
		local spec = BasementConfig.getPreserve(snapshot.cellarBuffs.activeId)
		if spec and spec.eliteWeightMultiplier > 1 then
			preserveMult = math.max(preserveMult, spec.eliteWeightMultiplier)
			anyActive = true
		end
	end

	local shopLuckBonus = 0
	if snapshot.activeShopBuffs then
		for _, b in snapshot.activeShopBuffs do
			if (b.expiresAt or 0) > now and b.effectKind == "luck" then
				shopLuckBonus = math.max(shopLuckBonus, b.value or 0)
				anyActive = true
			end
		end
	end

	local pct = math.round((lvlBonus + (preserveMult - 1.0) + shopLuckBonus) * 100)
	return pct, anyActive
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

local function updateOptionControlVisuals()
	if radio1Dot and radio1Ring and radio10Dot and radio10Ring then
		radio1Dot.Visible = not fastModeSelected
		radio1Ring.Color = if not fastModeSelected then COLOR_GOLD else COLOR_STROKE
		radio10Dot.Visible = fastModeSelected
		radio10Ring.Color = if fastModeSelected then COLOR_BLUE else COLOR_STROKE
	end
	if skipBoxFrame and skipBoxCheck then
		skipBoxFrame.BackgroundColor3 = if skipAnimation then COLOR_EMERALD else COLOR_DEEP_BG
		skipBoxCheck.Visible = skipAnimation
	end
	if autoSellBoxFrame and autoSellBoxCheck then
		local active = cachedAutoSellUnlocked and cachedAutoSellEnabled
		autoSellBoxFrame.BackgroundColor3 = if active then COLOR_EMERALD else COLOR_DEEP_BG
		autoSellBoxCheck.Visible = active
	end
end

--- Mounts the 3-column 7-Reel Russian Plate Slot Machine interface inside `parentFrame`.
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
	-- LEFT PANEL: "ШАНСЫ И КОМБИНАЦИИ (WIN RATES & COMBOS)" (X=12, W=280, H=460)
	-- =========================================================================
	local leftPanel = createCardPanel(root, "WinRatesPanel", 12, 4, 280, 460)

	local leftTitle = Instance.new("TextLabel")
	leftTitle.BackgroundTransparency = 1
	leftTitle.Position = UDim2.fromOffset(10, 6)
	leftTitle.Size = UDim2.new(1, -20, 0, 18)
	leftTitle.Font = Enum.Font.GothamBlack
	leftTitle.Text = "ШАНСЫ И КОМБИНАЦИИ"
	leftTitle.TextColor3 = Color3.fromRGB(255, 255, 255)
	leftTitle.TextSize = 13
	leftTitle.ZIndex = 5
	leftTitle.Parent = leftPanel

	local leftSub = Instance.new("TextLabel")
	leftSub.BackgroundTransparency = 1
	leftSub.Position = UDim2.fromOffset(10, 24)
	leftSub.Size = UDim2.new(1, -20, 0, 14)
	leftSub.Font = Theme.Fonts.SemiBold
	leftSub.Text = "(WIN RATES & COMBOS)"
	leftSub.TextColor3 = Color3.fromRGB(154, 166, 182)
	leftSub.TextSize = 10
	leftSub.ZIndex = 5
	leftSub.Parent = leftPanel

	local leftDiv = Instance.new("Frame")
	leftDiv.Position = UDim2.fromOffset(12, 42)
	leftDiv.Size = UDim2.new(1, -24, 0, 1.5)
	leftDiv.BackgroundColor3 = COLOR_STROKE
	leftDiv.BorderSizePixel = 0
	leftDiv.ZIndex = 5
	leftDiv.Parent = leftPanel

	local comboSpecs: {
		{
			title: string,
			pct: string,
			accent: Color3,
			plate: { l: string, d: string, r: string }?,
			tag: string?,
		}
	} = {
		{
			title = "Блатные (777 / 111)",
			pct = "4.5%",
			accent = COLOR_GOLD,
			plate = { l = "ААА", d = "777", r = "777" },
		},
		{
			title = "Зеркальные (101, 707, 001)",
			pct = "12%",
			accent = COLOR_PURPLE,
			plate = { l = "МММ", d = "001", r = "99" },
		},
		{
			title = "Одинаковые буквы (AAA, MMM)",
			pct = "8%",
			accent = Color3.fromRGB(148, 163, 184),
			tag = "AAA • MMM • XXX",
		},
		{
			title = "Спецсерии (ЕКХ, АМР, ААА)",
			pct = "0.5%",
			accent = COLOR_CYAN,
			plate = { l = "ЕКХ", d = "777", r = "77" },
		},
		{
			title = "Обычные (Common)",
			pct = "75%",
			accent = Color3.fromRGB(148, 163, 184),
			tag = "Базовая серия",
		},
	}

	for idx, item in comboSpecs do
		local row = Instance.new("Frame")
		row.Name = `ComboRow_{idx}`
		row.BackgroundColor3 = COLOR_DEEP_BG
		row.BackgroundTransparency = 0.4
		row.BorderSizePixel = 0
		row.Position = UDim2.fromOffset(10, 48 + (idx - 1) * 60)
		row.Size = UDim2.fromOffset(260, 54)
		row.ZIndex = 5
		Theme.addCorner(row, UDim.new(0, 8))
		Theme.addStroke(row, COLOR_STROKE, 1, 0.3)
		row.Parent = leftPanel

		local nameLbl = Instance.new("TextLabel")
		nameLbl.BackgroundTransparency = 1
		nameLbl.Position = UDim2.fromOffset(8, 4)
		nameLbl.Size = UDim2.new(1, -16, 0, 16)
		nameLbl.Font = Theme.Fonts.SemiBold
		nameLbl.Text = item.title
		nameLbl.TextColor3 = Color3.fromRGB(228, 234, 242)
		nameLbl.TextSize = 11
		nameLbl.TextXAlignment = Enum.TextXAlignment.Left
		nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
		nameLbl.ZIndex = 6
		nameLbl.Parent = row

		local pctLbl = Instance.new("TextLabel")
		pctLbl.BackgroundTransparency = 1
		pctLbl.Position = UDim2.fromOffset(8, 22)
		pctLbl.Size = UDim2.fromOffset(66, 26)
		pctLbl.Font = Enum.Font.GothamBlack
		pctLbl.Text = item.pct
		pctLbl.TextColor3 = item.accent
		pctLbl.TextSize = 18
		pctLbl.TextXAlignment = Enum.TextXAlignment.Left
		pctLbl.ZIndex = 6
		pctLbl.Parent = row

		if item.plate then
			local mini = createMiniGostPlate(124, 27, item.plate.l, item.plate.d, item.plate.r, item.accent)
			mini.AnchorPoint = Vector2.new(1, 0.5)
			mini.Position = UDim2.new(1, -8, 0, 35)
			mini.ZIndex = 6
			mini.Parent = row
		elseif item.tag then
			local tagPill = Instance.new("Frame")
			tagPill.AnchorPoint = Vector2.new(1, 0.5)
			tagPill.Position = UDim2.new(1, -8, 0, 35)
			tagPill.Size = UDim2.fromOffset(124, 24)
			tagPill.BackgroundColor3 = Color3.fromRGB(30, 36, 44)
			tagPill.BorderSizePixel = 0
			tagPill.ZIndex = 6
			Theme.addCorner(tagPill, UDim.new(0, 6))
			Theme.addStroke(tagPill, item.accent, 1, 0.45)
			tagPill.Parent = row

			local tLbl = Instance.new("TextLabel")
			tLbl.BackgroundTransparency = 1
			tLbl.Size = UDim2.fromScale(1, 1)
			tLbl.Font = Theme.Fonts.Bold
			tLbl.Text = item.tag
			tLbl.TextColor3 = Color3.fromRGB(203, 213, 225)
			tLbl.TextSize = 10
			tLbl.ZIndex = 7
			tLbl.Parent = tagPill
		end
	end

	-- Bottom sub-section: "Статистика ролла (Roll Luck)"
	local luckCard = Instance.new("Frame")
	luckCard.Name = "RollLuckCard"
	luckCard.Position = UDim2.fromOffset(10, 354)
	luckCard.Size = UDim2.fromOffset(260, 96)
	luckCard.BackgroundColor3 = COLOR_DEEP_BG
	luckCard.BorderSizePixel = 0
	luckCard.ZIndex = 5
	Theme.addCorner(luckCard, UDim.new(0, 8))
	Theme.addStroke(luckCard, COLOR_STROKE, 1.5, 0)
	luckCard.Parent = leftPanel

	local luckHead = Instance.new("TextLabel")
	luckHead.BackgroundTransparency = 1
	luckHead.Position = UDim2.fromOffset(10, 6)
	luckHead.Size = UDim2.new(1, -20, 0, 18)
	luckHead.Font = Enum.Font.GothamBlack
	luckHead.Text = "Статистика ролла (Roll Luck)"
	luckHead.TextColor3 = Color3.fromRGB(255, 255, 255)
	luckHead.TextSize = 12
	luckHead.TextXAlignment = Enum.TextXAlignment.Left
	luckHead.ZIndex = 6
	luckHead.Parent = luckCard

	local luckClover = createFourLeafCloverIcon(18)
	luckClover.Position = UDim2.fromOffset(10, 32)
	luckClover.ZIndex = 6
	luckClover.Parent = luckCard

	local lBonus = Instance.new("TextLabel")
	lBonus.BackgroundTransparency = 1
	lBonus.Position = UDim2.fromOffset(34, 30)
	lBonus.Size = UDim2.new(1, -42, 0, 22)
	lBonus.Font = Theme.Fonts.Bold
	lBonus.Text = "Бонус удачи: +0%"
	lBonus.TextColor3 = COLOR_EMERALD
	lBonus.TextSize = 12
	lBonus.TextXAlignment = Enum.TextXAlignment.Left
	lBonus.TextTruncate = Enum.TextTruncate.AtEnd
	lBonus.ZIndex = 6
	lBonus.Parent = luckCard
	luckBonusLabel = lBonus

	local rCount = Instance.new("TextLabel")
	rCount.BackgroundTransparency = 1
	rCount.Position = UDim2.fromOffset(10, 62)
	rCount.Size = UDim2.new(1, -20, 0, 22)
	rCount.Font = Theme.Fonts.SemiBold
	rCount.Text = "Твои прокруты: 0 / 100"
	rCount.TextColor3 = Color3.fromRGB(218, 226, 238)
	rCount.TextSize = 12
	rCount.TextXAlignment = Enum.TextXAlignment.Left
	rCount.ZIndex = 6
	rCount.Parent = luckCard
	rollCountLabel = rCount

	-- =========================================================================
	-- CENTER PANEL: "БАРАБАН РОЛЛА СИМВОЛОВ" (X=304, W=512, H=460)
	-- =========================================================================
	local centerPanel = createCardPanel(root, "DrumPanel", 304, 4, 512, 460)

	local drumTitle = Instance.new("TextLabel")
	drumTitle.BackgroundTransparency = 1
	drumTitle.Position = UDim2.fromOffset(12, 8)
	drumTitle.Size = UDim2.new(1, -24, 0, 24)
	drumTitle.Font = Enum.Font.GothamBlack
	drumTitle.Text = "БАРАБАН РОЛЛА СИМВОЛОВ"
	drumTitle.TextColor3 = Color3.fromRGB(255, 255, 255)
	drumTitle.TextSize = 16
	drumTitle.ZIndex = 5
	drumTitle.Parent = centerPanel

	-- Deep Metallic Slot Housing (488 x 192)
	local slotHousing = Instance.new("Frame")
	slotHousing.Name = "SlotMachineHousing"
	slotHousing.Position = UDim2.fromOffset(12, 38)
	slotHousing.Size = UDim2.fromOffset(488, 194)
	slotHousing.BackgroundColor3 = COLOR_DEEP_BG
	slotHousing.BorderSizePixel = 0
	slotHousing.ZIndex = 5
	Theme.addCorner(slotHousing, UDim.new(0, 12))
	Theme.addStroke(slotHousing, COLOR_STROKE, 2, 0)
	slotHousing.Parent = centerPanel

	-- Glowing Gold Payline Arrows on Left & Right Outer Edges
	for _, sideSpec in { { name = "PaylineLeftArrow", x = 6 }, { name = "PaylineRightArrow", x = 482 } } do
		local arrow = Instance.new("Frame")
		arrow.Name = sideSpec.name
		arrow.AnchorPoint = Vector2.new(0.5, 0.5)
		arrow.Position = UDim2.fromOffset(sideSpec.x, 97)
		arrow.Size = UDim2.fromOffset(14, 14)
		arrow.Rotation = 45
		arrow.BackgroundColor3 = COLOR_GOLD
		arrow.BorderSizePixel = 0
		arrow.ZIndex = 14
		Theme.addStroke(arrow, COLOR_DEEP_BG, 1.5, 0)
		arrow.Parent = slotHousing
	end

	-- Realistic White Metallic Russian GOST Plate Frame (464 x 172)
	local plateFrame = Instance.new("Frame")
	plateFrame.Name = "MetallicGostPlateFrame"
	plateFrame.Position = UDim2.fromOffset(12, 11)
	plateFrame.Size = UDim2.fromOffset(464, 172)
	plateFrame.BackgroundColor3 = Color3.new(1, 1, 1)
	plateFrame.BorderSizePixel = 0
	plateFrame.ZIndex = 6
	Theme.addCorner(plateFrame, UDim.new(0, 10))
	Theme.addStroke(plateFrame, COLOR_DEEP_BG, 2.5, 0)
	plateFrame.Parent = slotHousing

	local plateMetalGrad = Instance.new("UIGradient")
	plateMetalGrad.Rotation = 90
	plateMetalGrad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(218, 226, 236)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(246, 249, 252)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(205, 214, 226)),
	})
	plateMetalGrad.Parent = plateFrame

	-- Mounting Bolt Dots
	for _, bx in { 6, 452 } do
		local bolt = Instance.new("Frame")
		bolt.Position = UDim2.fromOffset(bx, 83)
		bolt.Size = UDim2.fromOffset(6, 6)
		bolt.BackgroundColor3 = Color3.fromRGB(132, 144, 160)
		bolt.BorderSizePixel = 0
		bolt.ZIndex = 11
		Theme.addCorner(bolt, Theme.Radii.Pill)
		bolt.Parent = plateFrame
	end

	-- Payline Golden Highlight Band across center row
	local paylineBand = Instance.new("Frame")
	paylineBand.Name = "PaylineHighlightBand"
	paylineBand.Position = UDim2.fromOffset(14, 60)
	paylineBand.Size = UDim2.fromOffset(436, LEFT_CELL_H)
	paylineBand.BackgroundColor3 = COLOR_GOLD
	paylineBand.BackgroundTransparency = 0.86
	paylineBand.BorderSizePixel = 0
	paylineBand.ZIndex = 10
	Theme.addCorner(paylineBand, UDim.new(0, 4))
	Theme.addStroke(paylineBand, COLOR_GOLD, 1.5, 0.2)
	paylineBand.Parent = plateFrame

	-- Sparkle highlights along the payline
	for _, spX in { 18, 230, 342, 444 } do
		local spark = AutoIcons.create("Star", 11, COLOR_GOLD)
		spark.AnchorPoint = Vector2.new(0.5, 0.5)
		spark.Position = UDim2.fromOffset(spX, 60)
		spark.ZIndex = 13
		spark.Parent = plateFrame
	end

	-- Build 7 Independent Reels
	table.clear(reelHandles)
	local reelSpecs: {
		{ x: number, w: number, h: number, y: number, cellH: number, pool: { string }, fontSize: number }
	} = {
		{ x = 16, w = 52, h = 156, y = 8, cellH = LEFT_CELL_H, pool = LETTER_POOL, fontSize = 36 }, -- Reel 1 (Letter 1)
		{ x = 70, w = 52, h = 156, y = 8, cellH = LEFT_CELL_H, pool = DIGIT_POOL, fontSize = 38 }, -- Reel 2 (Digit 1)
		{ x = 124, w = 52, h = 156, y = 8, cellH = LEFT_CELL_H, pool = DIGIT_POOL, fontSize = 38 }, -- Reel 3 (Digit 2)
		{ x = 178, w = 52, h = 156, y = 8, cellH = LEFT_CELL_H, pool = DIGIT_POOL, fontSize = 38 }, -- Reel 4 (Digit 3)
		{ x = 232, w = 52, h = 156, y = 8, cellH = LEFT_CELL_H, pool = LETTER_POOL, fontSize = 36 }, -- Reel 5 (Letter 2)
		{ x = 286, w = 52, h = 156, y = 8, cellH = LEFT_CELL_H, pool = LETTER_POOL, fontSize = 36 }, -- Reel 6 (Letter 3)
		{ x = 350, w = 96, h = 114, y = 29, cellH = REGION_CELL_H, pool = REGION_POOL, fontSize = 30 }, -- Reel 7 (Region)
	}

	for idx, spec in reelSpecs do
		local vp = Instance.new("Frame")
		vp.Name = `ReelViewport_{idx}`
		vp.Position = UDim2.fromOffset(spec.x, spec.y)
		vp.Size = UDim2.fromOffset(spec.w, spec.h)
		vp.BackgroundTransparency = 1
		vp.ClipsDescendants = true
		vp.ZIndex = 7
		vp.Parent = plateFrame

		local tape = Instance.new("Frame")
		tape.Name = "Tape"
		tape.BackgroundTransparency = 1
		tape.Size = UDim2.new(1, 0, 0, spec.h)
		tape.ZIndex = 7
		tape.Parent = vp

		-- Subtle vertical divider line between reels 1..6
		if idx < 6 then
			local sep = Instance.new("Frame")
			sep.Position = UDim2.fromOffset(spec.x + spec.w + 1, 14)
			sep.Size = UDim2.fromOffset(1, 144)
			sep.BackgroundColor3 = Color3.fromRGB(160, 174, 192)
			sep.BackgroundTransparency = 0.45
			sep.BorderSizePixel = 0
			sep.ZIndex = 8
			sep.Parent = plateFrame
		end

		table.insert(reelHandles, {
			viewport = vp,
			tape = tape,
			cellHeight = spec.cellH,
			pool = spec.pool,
			fontSize = spec.fontSize,
			activeTween = nil,
		})
	end

	-- Main Black GOST Vertical Divider before Region Reel 7
	local gostDiv = Instance.new("Frame")
	gostDiv.Name = "GostRegionDivider"
	gostDiv.Position = UDim2.fromOffset(343, 6)
	gostDiv.Size = UDim2.fromOffset(3, 160)
	gostDiv.BackgroundColor3 = COLOR_DEEP_BG
	gostDiv.BorderSizePixel = 0
	gostDiv.ZIndex = 11
	gostDiv.Parent = plateFrame

	-- Fixed "RUS" + Russian Tricolor Flag inside bottom-right GOST Region cell
	local rusFixedLbl = Instance.new("TextLabel")
	rusFixedLbl.Name = "RusFixedLabel"
	rusFixedLbl.BackgroundTransparency = 1
	rusFixedLbl.Position = UDim2.fromOffset(352, 136)
	rusFixedLbl.Size = UDim2.fromOffset(44, 24)
	rusFixedLbl.Font = Enum.Font.GothamBlack
	rusFixedLbl.Text = "RUS"
	rusFixedLbl.TextColor3 = Color3.fromRGB(20, 24, 29)
	rusFixedLbl.TextSize = 15
	rusFixedLbl.TextXAlignment = Enum.TextXAlignment.Left
	rusFixedLbl.ZIndex = 11
	rusFixedLbl.Parent = plateFrame

	local rusFlag = Instance.new("Frame")
	rusFlag.Name = "RusTricolorFlag"
	rusFlag.Position = UDim2.fromOffset(400, 138)
	rusFlag.Size = UDim2.fromOffset(40, 20)
	rusFlag.BackgroundTransparency = 1
	rusFlag.BorderSizePixel = 0
	rusFlag.ZIndex = 11
	Theme.addStroke(rusFlag, Color3.fromRGB(36, 44, 56), 1, 0.2)
	rusFlag.Parent = plateFrame

	local flagColors = {
		Color3.fromRGB(246, 248, 252),
		Color3.fromRGB(28, 86, 214),
		Color3.fromRGB(218, 40, 52),
	}
	for b = 1, 3 do
		local strip = Instance.new("Frame")
		strip.Position = UDim2.fromScale(0, (b - 1) / 3)
		strip.Size = UDim2.fromScale(1, 1 / 3 + 0.02)
		strip.BackgroundColor3 = flagColors[b]
		strip.BorderSizePixel = 0
		strip.ZIndex = 11
		strip.Parent = rusFlag
	end

	-- 3D Cylindrical Drum Top/Bottom Darkening Shading Overlay
	local drumShade = Instance.new("Frame")
	drumShade.Name = "CylindricalShadingOverlay"
	drumShade.Size = UDim2.fromScale(1, 1)
	drumShade.BackgroundColor3 = Color3.fromRGB(10, 14, 20)
	drumShade.BackgroundTransparency = 0
	drumShade.BorderSizePixel = 0
	drumShade.ZIndex = 9
	Theme.addCorner(drumShade, UDim.new(0, 10))
	drumShade.Parent = plateFrame

	local shadeGrad = Instance.new("UIGradient")
	shadeGrad.Rotation = 90
	shadeGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.25),
		NumberSequenceKeypoint.new(0.28, 0.86),
		NumberSequenceKeypoint.new(0.36, 1.0),
		NumberSequenceKeypoint.new(0.64, 1.0),
		NumberSequenceKeypoint.new(0.72, 0.86),
		NumberSequenceKeypoint.new(1, 0.25),
	})
	shadeGrad.Parent = drumShade

	setIdleDrumCombo("А", "7", "7", "7", "А", "А", "777")

	-- Status Label below drum
	local stLbl = Instance.new("TextLabel")
	stLbl.Name = "DrumStatusLabel"
	stLbl.BackgroundTransparency = 1
	stLbl.Position = UDim2.fromOffset(12, 240)
	stLbl.Size = UDim2.fromOffset(488, 22)
	stLbl.Font = Theme.Fonts.Bold
	stLbl.Text = "ГОТОВ К РОЛЛУ (READY)"
	stLbl.TextColor3 = Color3.fromRGB(203, 213, 225)
	stLbl.TextSize = 13
	stLbl.ZIndex = 5
	stLbl.Parent = centerPanel
	drumStatusLabel = stLbl

	-- Glowing Golden Result Banner
	local resBanner = Instance.new("Frame")
	resBanner.Name = "ResultBanner"
	resBanner.Position = UDim2.fromOffset(12, 268)
	resBanner.Size = UDim2.fromOffset(488, 46)
	resBanner.BackgroundColor3 = COLOR_DEEP_BG
	resBanner.BorderSizePixel = 0
	resBanner.ZIndex = 5
	Theme.addCorner(resBanner, UDim.new(0, 8))
	local resStroke = Theme.addStroke(resBanner, COLOR_GOLD, 1.5, 0)
	resBanner.Parent = centerPanel
	resultBannerStroke = resStroke

	local resLbl = Instance.new("TextLabel")
	resLbl.BackgroundTransparency = 1
	resLbl.Position = UDim2.fromOffset(10, 0)
	resLbl.Size = UDim2.new(1, -20, 1, 0)
	resLbl.Font = Enum.Font.GothamBlack
	resLbl.Text = "* ПОЛУЧЕННАЯ КОМБИНАЦИЯ: А 777 АА 777 *"
	resLbl.TextColor3 = COLOR_GOLD
	resLbl.TextSize = 14
	resLbl.TextTruncate = Enum.TextTruncate.AtEnd
	resLbl.ZIndex = 6
	resLbl.Parent = resBanner
	resultBannerLabel = resLbl

	-- Action Buttons Row (3 Buttons: Green 1X | Blue 10X/Batch | Gold VIP AutoRoll)
	local btnRow = Instance.new("Frame")
	btnRow.Name = "ActionButtonsRow"
	btnRow.BackgroundTransparency = 1
	btnRow.Position = UDim2.fromOffset(12, 330)
	btnRow.Size = UDim2.fromOffset(488, 70)
	btnRow.ZIndex = 5
	btnRow.Parent = centerPanel

	local btnLayout = Instance.new("UIListLayout")
	btnLayout.FillDirection = Enum.FillDirection.Horizontal
	btnLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	btnLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	btnLayout.SortOrder = Enum.SortOrder.LayoutOrder
	btnLayout.Padding = UDim.new(0, 8)
	btnLayout.Parent = btnRow

	local function createGlossyActionButton(
		name: string,
		order: number,
		width: number,
		topColor: Color3,
		botColor: Color3,
		borderColor: Color3,
		title: string,
		sub: string,
		textDark: boolean,
		titleTextSize: number?
	): (TextButton, UIGradient, UIStroke, TextLabel, TextLabel)
		local btn = Instance.new("TextButton")
		btn.Name = name
		btn.Size = UDim2.fromOffset(width, 64)
		btn.BackgroundColor3 = Color3.new(1, 1, 1)
		btn.BorderSizePixel = 0
		btn.Text = ""
		btn.AutoButtonColor = false
		btn.LayoutOrder = order
		btn.ZIndex = 6
		Theme.addCorner(btn, UDim.new(0, 10))
		local st = Theme.addStroke(btn, borderColor, 1.5, 0)
		btn.Parent = btnRow

		local gr = Instance.new("UIGradient")
		gr.Rotation = 90
		gr.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, topColor),
			ColorSequenceKeypoint.new(1, botColor),
		})
		gr.Parent = btn

		local tLbl = Instance.new("TextLabel")
		tLbl.BackgroundTransparency = 1
		tLbl.Position = UDim2.fromOffset(6, 10)
		tLbl.Size = UDim2.new(1, -12, 0, 22)
		tLbl.Font = Enum.Font.GothamBlack
		tLbl.Text = title
		tLbl.TextColor3 = if textDark then COLOR_DEEP_BG else Color3.fromRGB(255, 255, 255)
		tLbl.TextSize = titleTextSize or 13
		tLbl.TextTruncate = Enum.TextTruncate.AtEnd
		tLbl.ZIndex = 7
		tLbl.Parent = btn

		local sLbl = Instance.new("TextLabel")
		sLbl.BackgroundTransparency = 1
		sLbl.Position = UDim2.fromOffset(6, 34)
		sLbl.Size = UDim2.new(1, -12, 0, 20)
		sLbl.Font = Theme.Fonts.Bold
		sLbl.Text = sub
		sLbl.TextColor3 = if textDark then Color3.fromRGB(56, 32, 4) else Color3.fromRGB(232, 244, 255)
		sLbl.TextSize = 12
		sLbl.TextTruncate = Enum.TextTruncate.AtEnd
		sLbl.ZIndex = 7
		sLbl.Parent = btn

		return btn, gr, st, tLbl, sLbl
	end

	local b1, g1, s1, t1, sub1 = createGlossyActionButton(
		"Roll1xButton",
		1,
		144,
		COLOR_EMERALD,
		Color3.fromRGB(34, 153, 84),
		Color3.fromRGB(130, 234, 172),
		"[КРУТИТЬ 1X]",
		"(1 000 ₽)",
		false,
		13
	)
	roll1xGrad, roll1xStroke, roll1xTitle, roll1xSub = g1, s1, t1, sub1
	b1.Activated:Connect(function()
		if callbacks and cachedNearComputer and cachedCanRoll1x and not cachedBusy then
			callbacks.onRollRequested(1)
		end
	end)

	local bBatch, gBatch, sBatch, tBatch, subBatch = createGlossyActionButton(
		"RollBatchButton",
		2,
		148,
		COLOR_BLUE,
		Color3.fromRGB(33, 97, 140),
		Color3.fromRGB(133, 193, 233),
		"[КРУТИТЬ 2X]",
		"(2 000 ₽)",
		false,
		13
	)
	rollBatchGrad, rollBatchStroke, rollBatchTitle, rollBatchSub = gBatch, sBatch, tBatch, subBatch
	bBatch.Activated:Connect(function()
		if callbacks and cachedNearComputer and cachedCanRollBatch and not cachedBusy then
			callbacks.onRollRequested(cachedBatchTarget)
		end
	end)

	local bVip, gVip, sVip, tVip, subVip = createGlossyActionButton(
		"VipRollButton",
		3,
		180,
		COLOR_GOLD,
		Color3.fromRGB(211, 84, 0),
		Color3.fromRGB(255, 224, 102),
		"[БЫСТРЫЙ VIP РОЛЛ]",
		"(АВТО: ВЫКЛ)",
		true,
		12
	)
	vipBtnGrad, vipBtnStroke, vipBtnTitle, vipBtnSub = gVip, sVip, tVip, subVip
	bVip.Activated:Connect(function()
		if not callbacks or not cachedNearComputer or cachedBusy then
			return
		end
		if cachedAutoRollUnlocked then
			callbacks.onToggleAutoRoll(not cachedAutoRollActive)
		else
			callbacks.onOpenUpgrades()
		end
	end)

	local hintLbl = Instance.new("TextLabel")
	hintLbl.Name = "DrumFooterHint"
	hintLbl.BackgroundTransparency = 1
	hintLbl.Position = UDim2.fromOffset(14, 412)
	hintLbl.Size = UDim2.fromOffset(484, 34)
	hintLbl.Font = Theme.Fonts.SemiBold
	hintLbl.Text = "Выбитые номера попадают на ваш стеллаж в гараже автоматически"
	hintLbl.TextColor3 = Color3.fromRGB(154, 166, 182)
	hintLbl.TextSize = 11
	hintLbl.TextWrapped = true
	hintLbl.ZIndex = 5
	hintLbl.Parent = centerPanel

	-- =========================================================================
	-- RIGHT PANEL: "ОПЦИИ И НАСТРОЙКИ РОЛЛА (ROLL OPTIONS)" (X=828, W=280, H=460)
	-- =========================================================================
	local rightPanel = createCardPanel(root, "OptionsPanel", 828, 4, 280, 460)

	local rightTitle = Instance.new("TextLabel")
	rightTitle.BackgroundTransparency = 1
	rightTitle.Position = UDim2.fromOffset(10, 6)
	rightTitle.Size = UDim2.new(1, -20, 0, 18)
	rightTitle.Font = Enum.Font.GothamBlack
	rightTitle.Text = "ОПЦИИ И НАСТРОЙКИ РОЛЛА"
	rightTitle.TextColor3 = Color3.fromRGB(255, 255, 255)
	rightTitle.TextSize = 12
	rightTitle.ZIndex = 5
	rightTitle.Parent = rightPanel

	local rightSub = Instance.new("TextLabel")
	rightSub.BackgroundTransparency = 1
	rightSub.Position = UDim2.fromOffset(10, 24)
	rightSub.Size = UDim2.new(1, -20, 0, 14)
	rightSub.Font = Theme.Fonts.SemiBold
	rightSub.Text = "(ROLL OPTIONS)"
	rightSub.TextColor3 = Color3.fromRGB(154, 166, 182)
	rightSub.TextSize = 10
	rightSub.ZIndex = 5
	rightSub.Parent = rightPanel

	local rightDiv = Instance.new("Frame")
	rightDiv.Position = UDim2.fromOffset(12, 42)
	rightDiv.Size = UDim2.new(1, -24, 0, 1.5)
	rightDiv.BackgroundColor3 = COLOR_STROKE
	rightDiv.BorderSizePixel = 0
	rightDiv.ZIndex = 5
	rightDiv.Parent = rightPanel

	-- 1) Roll Mode Radio Buttons Card
	local radioCard = Instance.new("Frame")
	radioCard.Name = "RollModeCard"
	radioCard.Position = UDim2.fromOffset(10, 50)
	radioCard.Size = UDim2.fromOffset(260, 74)
	radioCard.BackgroundColor3 = COLOR_DEEP_BG
	radioCard.BorderSizePixel = 0
	radioCard.ZIndex = 5
	Theme.addCorner(radioCard, UDim.new(0, 8))
	Theme.addStroke(radioCard, COLOR_STROKE, 1.5, 0)
	radioCard.Parent = rightPanel

	local function createRadioRow(name: string, yPos: number, labelText: string, onSelect: () -> ()): (Frame, UIStroke)
		local btn = Instance.new("TextButton")
		btn.Name = name
		btn.BackgroundTransparency = 1
		btn.Position = UDim2.fromOffset(10, yPos)
		btn.Size = UDim2.new(1, -20, 0, 28)
		btn.Text = ""
		btn.AutoButtonColor = false
		btn.ZIndex = 6
		btn.Parent = radioCard

		local outer = Instance.new("Frame")
		outer.AnchorPoint = Vector2.new(0, 0.5)
		outer.Position = UDim2.new(0, 0, 0.5, 0)
		outer.Size = UDim2.fromOffset(18, 18)
		outer.BackgroundColor3 = COLOR_CARD_BG
		outer.BorderSizePixel = 0
		outer.ZIndex = 7
		Theme.addCorner(outer, Theme.Radii.Pill)
		local ring = Theme.addStroke(outer, COLOR_STROKE, 1.5, 0)
		outer.Parent = btn

		local innerDot = Instance.new("Frame")
		innerDot.AnchorPoint = Vector2.new(0.5, 0.5)
		innerDot.Position = UDim2.fromScale(0.5, 0.5)
		innerDot.Size = UDim2.fromOffset(10, 10)
		innerDot.BackgroundColor3 = COLOR_GOLD
		innerDot.BorderSizePixel = 0
		innerDot.ZIndex = 8
		Theme.addCorner(innerDot, Theme.Radii.Pill)
		innerDot.Parent = outer

		local lbl = Instance.new("TextLabel")
		lbl.BackgroundTransparency = 1
		lbl.Position = UDim2.fromOffset(26, 0)
		lbl.Size = UDim2.new(1, -26, 1, 0)
		lbl.Font = Theme.Fonts.Bold
		lbl.Text = labelText
		lbl.TextColor3 = Color3.fromRGB(238, 242, 248)
		lbl.TextSize = 12
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.ZIndex = 7
		lbl.Parent = btn

		btn.Activated:Connect(onSelect)
		return innerDot, ring
	end

	radio1Dot, radio1Ring = createRadioRow("Radio1X", 8, "Одиночный (1X Roll)", function()
		fastModeSelected = false
		updateOptionControlVisuals()
	end)
	radio10Dot, radio10Ring = createRadioRow("Radio10X", 38, "Быстрый x10 (10X Fast)", function()
		fastModeSelected = true
		updateOptionControlVisuals()
	end)
	if radio10Dot then
		radio10Dot.BackgroundColor3 = COLOR_BLUE
	end

	-- 2) Checkboxes Card ("Пропустить анимацию", "Авто-продажа обычных")
	local checkCard = Instance.new("Frame")
	checkCard.Name = "CheckboxesCard"
	checkCard.Position = UDim2.fromOffset(10, 132)
	checkCard.Size = UDim2.fromOffset(260, 78)
	checkCard.BackgroundColor3 = COLOR_DEEP_BG
	checkCard.BorderSizePixel = 0
	checkCard.ZIndex = 5
	Theme.addCorner(checkCard, UDim.new(0, 8))
	Theme.addStroke(checkCard, COLOR_STROKE, 1.5, 0)
	checkCard.Parent = rightPanel

	local function createCheckboxRow(
		name: string,
		yPos: number,
		labelText: string,
		onToggle: () -> ()
	): (Frame, TextLabel, TextLabel)
		local btn = Instance.new("TextButton")
		btn.Name = name
		btn.BackgroundTransparency = 1
		btn.Position = UDim2.fromOffset(10, yPos)
		btn.Size = UDim2.new(1, -20, 0, 30)
		btn.Text = ""
		btn.AutoButtonColor = false
		btn.ZIndex = 6
		btn.Parent = checkCard

		local box = Instance.new("Frame")
		box.AnchorPoint = Vector2.new(0, 0.5)
		box.Position = UDim2.new(0, 0, 0.5, 0)
		box.Size = UDim2.fromOffset(18, 18)
		box.BackgroundColor3 = COLOR_DEEP_BG
		box.BorderSizePixel = 0
		box.ZIndex = 7
		Theme.addCorner(box, UDim.new(0, 5))
		Theme.addStroke(box, COLOR_STROKE, 1.5, 0)
		box.Parent = btn

		local tick = Instance.new("TextLabel")
		tick.BackgroundTransparency = 1
		tick.Size = UDim2.fromScale(1, 1)
		tick.Font = Enum.Font.GothamBlack
		tick.Text = "V"
		tick.TextColor3 = COLOR_DEEP_BG
		tick.TextSize = 12
		tick.Visible = false
		tick.ZIndex = 8
		tick.Parent = box

		local lbl = Instance.new("TextLabel")
		lbl.BackgroundTransparency = 1
		lbl.Position = UDim2.fromOffset(26, 0)
		lbl.Size = UDim2.new(1, -26, 1, 0)
		lbl.Font = Theme.Fonts.SemiBold
		lbl.Text = labelText
		lbl.TextColor3 = Color3.fromRGB(228, 234, 242)
		lbl.TextSize = 11
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.TextTruncate = Enum.TextTruncate.AtEnd
		lbl.ZIndex = 7
		lbl.Parent = btn

		btn.Activated:Connect(onToggle)
		return box, tick, lbl
	end

	skipBoxFrame, skipBoxCheck = createCheckboxRow("SkipAnimCheckbox", 8, "Пропустить анимацию", function()
		skipAnimation = not skipAnimation
		updateOptionControlVisuals()
	end)

	autoSellBoxFrame, autoSellBoxCheck, autoSellTextLabel = createCheckboxRow(
		"AutoSellCheckbox",
		40,
		"Авто-продажа обычных",
		function()
			if not callbacks or cachedBusy then
				return
			end
			if not cachedAutoSellUnlocked then
				callbacks.onOpenUpgrades()
			elseif callbacks.onToggleAutoSell then
				callbacks.onToggleAutoSell(not cachedAutoSellEnabled)
			end
		end
	)

	updateOptionControlVisuals()

	-- 3) Special Boosters Section ("Специальный буст")
	local boostHeader = Instance.new("TextLabel")
	boostHeader.BackgroundTransparency = 1
	boostHeader.Position = UDim2.fromOffset(12, 220)
	boostHeader.Size = UDim2.fromOffset(256, 20)
	boostHeader.Font = Enum.Font.GothamBlack
	boostHeader.Text = "Специальный буст"
	boostHeader.TextColor3 = Color3.fromRGB(255, 255, 255)
	boostHeader.TextSize = 13
	boostHeader.TextXAlignment = Enum.TextXAlignment.Left
	boostHeader.ZIndex = 5
	boostHeader.Parent = rightPanel

	-- Booster Card 1: Clover of Luck
	local boost1 = Instance.new("Frame")
	boost1.Name = "LuckBoosterCard"
	boost1.Position = UDim2.fromOffset(10, 246)
	boost1.Size = UDim2.fromOffset(260, 96)
	boost1.BackgroundColor3 = COLOR_DEEP_BG
	boost1.BorderSizePixel = 0
	boost1.ZIndex = 5
	Theme.addCorner(boost1, UDim.new(0, 8))
	Theme.addStroke(boost1, COLOR_STROKE, 1.5, 0)
	boost1.Parent = rightPanel

	local b1Icon = createFourLeafCloverIcon(26)
	b1Icon.Position = UDim2.fromOffset(10, 12)
	b1Icon.ZIndex = 6
	b1Icon.Parent = boost1

	local b1Title = Instance.new("TextLabel")
	b1Title.BackgroundTransparency = 1
	b1Title.Position = UDim2.fromOffset(44, 10)
	b1Title.Size = UDim2.fromOffset(206, 18)
	b1Title.Font = Theme.Fonts.Bold
	b1Title.Text = "Клевер удачи: 0 шт."
	b1Title.TextColor3 = Color3.fromRGB(255, 255, 255)
	b1Title.TextSize = 12
	b1Title.TextXAlignment = Enum.TextXAlignment.Left
	b1Title.ZIndex = 6
	b1Title.Parent = boost1
	luckCountLabel = b1Title

	local b1Sub = Instance.new("TextLabel")
	b1Sub.BackgroundTransparency = 1
	b1Sub.Position = UDim2.fromOffset(44, 28)
	b1Sub.Size = UDim2.fromOffset(206, 16)
	b1Sub.Font = Theme.Fonts.SemiBold
	b1Sub.Text = "(x1.5-3.0 шанс редких)"
	b1Sub.TextColor3 = COLOR_EMERALD
	b1Sub.TextSize = 11
	b1Sub.TextXAlignment = Enum.TextXAlignment.Left
	b1Sub.ZIndex = 6
	b1Sub.Parent = boost1

	local useLuckBtn = Instance.new("TextButton")
	useLuckBtn.Name = "UseLuckBoosterButton"
	useLuckBtn.Position = UDim2.fromOffset(10, 52)
	useLuckBtn.Size = UDim2.new(1, -20, 0, 34)
	useLuckBtn.BackgroundTransparency = 1
	useLuckBtn.Text = ""
	useLuckBtn.AutoButtonColor = false
	useLuckBtn.ZIndex = 6
	useLuckBtn.Parent = boost1
	luckUseBtn = useLuckBtn

	local useLuckBg = Instance.new("Frame")
	useLuckBg.Size = UDim2.fromScale(1, 1)
	useLuckBg.BackgroundColor3 = COLOR_EMERALD
	useLuckBg.BorderSizePixel = 0
	useLuckBg.ZIndex = 6
	Theme.addCorner(useLuckBg, UDim.new(0, 7))
	Theme.addStroke(useLuckBg, Color3.fromRGB(130, 234, 172), 1, 0.2)
	useLuckBg.Parent = useLuckBtn
	luckUseBg = useLuckBg

	local useLuckLbl = Instance.new("TextLabel")
	useLuckLbl.BackgroundTransparency = 1
	useLuckLbl.Size = UDim2.fromScale(1, 1)
	useLuckLbl.Font = Enum.Font.GothamBlack
	useLuckLbl.Text = "Использовать"
	useLuckLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	useLuckLbl.TextSize = 13
	useLuckLbl.ZIndex = 7
	useLuckLbl.Parent = useLuckBtn

	useLuckBtn.Activated:Connect(function()
		if callbacks and callbacks.onUseShopItem and bestOwnedLuckItemId and not cachedBusy then
			callbacks.onUseShopItem(bestOwnedLuckItemId)
		end
	end)

	-- Booster Card 2: Reroll Coupon / Ticket
	local boost2 = Instance.new("Frame")
	boost2.Name = "TicketBoosterCard"
	boost2.Position = UDim2.fromOffset(10, 352)
	boost2.Size = UDim2.fromOffset(260, 96)
	boost2.BackgroundColor3 = COLOR_DEEP_BG
	boost2.BorderSizePixel = 0
	boost2.ZIndex = 5
	Theme.addCorner(boost2, UDim.new(0, 8))
	Theme.addStroke(boost2, COLOR_STROKE, 1.5, 0)
	boost2.Parent = rightPanel

	local b2Icon = createTicketIcon(26)
	b2Icon.Position = UDim2.fromOffset(10, 12)
	b2Icon.ZIndex = 6
	b2Icon.Parent = boost2

	local b2Title = Instance.new("TextLabel")
	b2Title.BackgroundTransparency = 1
	b2Title.Position = UDim2.fromOffset(44, 10)
	b2Title.Size = UDim2.fromOffset(206, 18)
	b2Title.Font = Theme.Fonts.Bold
	b2Title.Text = "Купон на перекрутку: 0 шт."
	b2Title.TextColor3 = Color3.fromRGB(255, 255, 255)
	b2Title.TextSize = 12
	b2Title.TextXAlignment = Enum.TextXAlignment.Left
	b2Title.ZIndex = 6
	b2Title.Parent = boost2
	ticketCountLabel = b2Title

	local b2Sub = Instance.new("TextLabel")
	b2Sub.BackgroundTransparency = 1
	b2Sub.Position = UDim2.fromOffset(44, 28)
	b2Sub.Size = UDim2.fromOffset(206, 16)
	b2Sub.Font = Theme.Fonts.SemiBold
	b2Sub.Text = "(Гарант. редкий билет)"
	b2Sub.TextColor3 = Color3.fromRGB(245, 183, 177)
	b2Sub.TextSize = 11
	b2Sub.TextXAlignment = Enum.TextXAlignment.Left
	b2Sub.ZIndex = 6
	b2Sub.Parent = boost2

	local useTktBtn = Instance.new("TextButton")
	useTktBtn.Name = "UseTicketBoosterButton"
	useTktBtn.Position = UDim2.fromOffset(10, 52)
	useTktBtn.Size = UDim2.new(1, -20, 0, 34)
	useTktBtn.BackgroundTransparency = 1
	useTktBtn.Text = ""
	useTktBtn.AutoButtonColor = false
	useTktBtn.ZIndex = 6
	useTktBtn.Parent = boost2
	ticketUseBtn = useTktBtn

	local useTktBg = Instance.new("Frame")
	useTktBg.Size = UDim2.fromScale(1, 1)
	useTktBg.BackgroundColor3 = COLOR_CRIMSON
	useTktBg.BorderSizePixel = 0
	useTktBg.ZIndex = 6
	Theme.addCorner(useTktBg, UDim.new(0, 7))
	Theme.addStroke(useTktBg, Color3.fromRGB(245, 183, 177), 1, 0.25)
	useTktBg.Parent = useTktBtn
	ticketUseBg = useTktBg

	local useTktLbl = Instance.new("TextLabel")
	useTktLbl.BackgroundTransparency = 1
	useTktLbl.Size = UDim2.fromScale(1, 1)
	useTktLbl.Font = Enum.Font.GothamBlack
	useTktLbl.Text = "Открыть купон"
	useTktLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
	useTktLbl.TextSize = 13
	useTktLbl.ZIndex = 7
	useTktLbl.Parent = useTktBtn

	useTktBtn.Activated:Connect(function()
		if callbacks and callbacks.onUseShopItem and bestOwnedTicketItemId and not cachedBusy then
			callbacks.onUseShopItem(bestOwnedTicketItemId)
		end
	end)
end

--- Spins the 7 reels smoothly (or snaps when Skip Animation is checked) onto the server result.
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

	spinReelsTo(bestPlate.letters, bestPlate.digits, bestPlate.region, bestPlate.rarity, skipAnimation)
end

--- Updates live prices, luck bonuses, roll counter, options state, and boosters from snapshot.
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
	cachedAutoSellUnlocked = snapshot.unlocks.autoSell and snapshot.upgrades.autoSell >= 1
	cachedAutoSellEnabled = snapshot.automation and snapshot.automation.autoSellEnabled == true
	cachedBusy = isBusy

	-- Roll Luck Stats
	if luckBonusLabel then
		local pct, perkActive = computeLuckBonusPercent(snapshot)
		local suffix = if perkActive then " (Перк активен)" else ""
		luckBonusLabel.Text = `Бонус удачи: +{pct}%{suffix}`
	end
	if rollCountLabel then
		local rolled = snapshot.stats and snapshot.stats.totalRolled or 0
		local cap = math.max(100, math.ceil((rolled + 1) / 100) * 100)
		rollCountLabel.Text = `Твои прокруты: {rolled} / {cap}`
	end

	-- Action Buttons (live discounted costs)
	local costMult = computeEffectiveCostMultiplier(snapshot)
	local cost1x = EconomyConfig.getRollCost(1, costMult) or EconomyConfig.ROLL_COST
	local hasSpace1x = (#snapshot.plates + 1) <= ProfileConfig.MAX_COLLECTION_SIZE
	local can1x = cachedNearComputer and hasSpace1x and snapshot.balance >= cost1x and not isBusy
	cachedCanRoll1x = can1x

	if roll1xTitle and roll1xSub and roll1xGrad and roll1xStroke then
		roll1xTitle.Text = if isBusy then "[...]" else "[КРУТИТЬ 1X]"
		if not cachedNearComputer then
			roll1xSub.Text = "(Подойдите к ПК)"
		elseif not hasSpace1x then
			roll1xSub.Text = "(Склад полон)"
		else
			roll1xSub.Text = `({Theme.formatCurrency(cost1x)})`
		end
		if can1x then
			roll1xGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, COLOR_EMERALD),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(34, 153, 84)),
			})
			roll1xStroke.Color = Color3.fromRGB(130, 234, 172)
		else
			roll1xGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, COLOR_CARD_BG),
				ColorSequenceKeypoint.new(1, COLOR_DEEP_BG),
			})
			roll1xStroke.Color = COLOR_STROKE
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

	if rollBatchTitle and rollBatchSub and rollBatchGrad and rollBatchStroke then
		rollBatchTitle.Text = `[КРУТИТЬ {batchCount}X]`
		if not batchUnlocked then
			rollBatchSub.Text = "(Нужен Пресс Ур.2)"
		elseif not cachedNearComputer then
			rollBatchSub.Text = "(Подойдите к ПК)"
		elseif not hasSpaceBatch then
			rollBatchSub.Text = "(Мало места)"
		else
			rollBatchSub.Text = `({Theme.formatCurrency(costBatch)})`
		end
		if canBatch then
			rollBatchGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, COLOR_BLUE),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(33, 97, 140)),
			})
			rollBatchStroke.Color = Color3.fromRGB(133, 193, 233)
		else
			rollBatchGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, COLOR_CARD_BG),
				ColorSequenceKeypoint.new(1, COLOR_DEEP_BG),
			})
			rollBatchStroke.Color = COLOR_STROKE
		end
	end

	if vipBtnTitle and vipBtnSub and vipBtnGrad and vipBtnStroke then
		if not cachedAutoRollUnlocked then
			vipBtnTitle.Text = "[БЫСТРЫЙ VIP РОЛЛ]"
			vipBtnTitle.TextColor3 = Color3.fromRGB(203, 213, 225)
			vipBtnSub.Text = "(Нужен Авто Ур.1)"
			vipBtnSub.TextColor3 = Color3.fromRGB(148, 163, 184)
			vipBtnGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, COLOR_CARD_BG),
				ColorSequenceKeypoint.new(1, COLOR_DEEP_BG),
			})
			vipBtnStroke.Color = COLOR_STROKE
		elseif autoRollActive then
			vipBtnTitle.Text = "[АВТОРОЛЛ: ВКЛ]"
			vipBtnTitle.TextColor3 = Color3.fromRGB(255, 255, 255)
			vipBtnSub.Text = "(Нажмите: стоп)"
			vipBtnSub.TextColor3 = Color3.fromRGB(220, 252, 231)
			vipBtnGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, COLOR_EMERALD),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(30, 132, 73)),
			})
			vipBtnStroke.Color = Color3.fromRGB(130, 234, 172)
		else
			vipBtnTitle.Text = "[БЫСТРЫЙ VIP РОЛЛ]"
			vipBtnTitle.TextColor3 = COLOR_DEEP_BG
			vipBtnSub.Text = "(АВТО: ВЫКЛ)"
			vipBtnSub.TextColor3 = Color3.fromRGB(56, 32, 4)
			vipBtnGrad.Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, COLOR_GOLD),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(211, 84, 0)),
			})
			vipBtnStroke.Color = Color3.fromRGB(255, 224, 102)
		end
	end

	-- Right Panel Options & Shop Boosters
	if autoSellTextLabel then
		autoSellTextLabel.Text = if cachedAutoSellUnlocked
			then "Авто-продажа обычных"
			else "Авто-продажа (закрыта)"
	end
	updateOptionControlVisuals()

	local inv = snapshot.shopInventory or {}
	local totalLuck = (inv.tea_luck_1 or 0) + (inv.tea_luck_2 or 0) + (inv.tea_luck_3 or 0)
	bestOwnedLuckItemId = if (inv.tea_luck_3 or 0) > 0
		then "tea_luck_3"
		elseif (inv.tea_luck_2 or 0) > 0 then "tea_luck_2"
		elseif (inv.tea_luck_1 or 0) > 0 then "tea_luck_1"
		else nil

	if luckCountLabel and luckUseBg then
		luckCountLabel.Text = `Клевер удачи: {totalLuck} шт.`
		luckUseBg.BackgroundColor3 = if bestOwnedLuckItemId and not isBusy
			then COLOR_EMERALD
			else Color3.fromRGB(56, 66, 78)
	end

	local totalTickets = (inv.ticket_epic or 0) + (inv.ticket_legendary or 0) + (inv.ticket_mythic or 0)
	bestOwnedTicketItemId = if (inv.ticket_mythic or 0) > 0
		then "ticket_mythic"
		elseif (inv.ticket_legendary or 0) > 0 then "ticket_legendary"
		elseif (inv.ticket_epic or 0) > 0 then "ticket_epic"
		else nil

	if ticketCountLabel and ticketUseBg then
		ticketCountLabel.Text = `Купон на перекрутку: {totalTickets} шт.`
		ticketUseBg.BackgroundColor3 = if bestOwnedTicketItemId and not isBusy
			then COLOR_CRIMSON
			else Color3.fromRGB(56, 66, 78)
	end
end

return RollPage
