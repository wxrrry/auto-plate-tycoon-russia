--!strict
--[[
	RollPage: Automotive-styled plate generation terminal ("Выпуск номеров").
	Features header with "?" Odds & Rules modal (sourced from EconomyConfig &
	PlateEvaluator), responsive 1-5 PlateCard stage with fx_sunburst & approx
	sell price, clickable x1..x5 selector (locked -> Upgrades), and proximity-gated
	action row (hidden when > 22 studs so LaptopWindow shows FarActionBar).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ConfigFolder = Shared:WaitForChild("Config")
local TypesFolder = Shared:WaitForChild("Types")

local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)
local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local PlateConfig = require(ConfigFolder:WaitForChild("PlateConfig") :: ModuleScript)
local ProfileConfig = require(ConfigFolder:WaitForChild("ProfileConfig") :: ModuleScript)

local Theme = require(script.Parent.Parent.Parent:WaitForChild("Theme") :: ModuleScript)
local LaptopWindow = require(script.Parent.Parent:WaitForChild("LaptopWindow") :: ModuleScript)
local ComponentsFolder = script.Parent.Parent.Parent:WaitForChild("Components")
local PlateCard = require(ComponentsFolder:WaitForChild("PlateCard") :: ModuleScript)
local UiIcons = require(ComponentsFolder:WaitForChild("UiIcons") :: ModuleScript)
local UiWidgets = require(ComponentsFolder:WaitForChild("UiWidgets") :: ModuleScript)

type ProfileSnapshot = GameTypes.ProfileSnapshot
type PlateRecord = GameTypes.PlateRecord

export type RollCallbacks = {
	onRollRequested: (count: number) -> (),
	onSelectBatchCount: (count: number) -> (),
	onOpenUpgrades: () -> (),
	onToggleAutoRoll: (nextEnabled: boolean) -> (),
}

local BATCH_TITLES: { string } = {
	"Стандарт",
	"Дуэт",
	"Спорт",
	"Профи",
	"Турбо",
}

local RARITY_RULE_DESCRIPTIONS: { [string]: string } = {
	Legendary = "Три одинаковые буквы + три одинаковые цифры (или 001/007/777), либо три одинаковые цифры + две одинаковые буквы на 1-3/2-3 местах.",
	Epic = "Три одинаковые цифры, либо три одинаковые буквы, либо первая десятка (001-009) с парными буквами.",
	Rare = "Зеркальные цифры (101), красивая последовательность (123, 789, 321), первая десятка (001-009), либо круглые десятки/сотни с парными буквами.",
	Uncommon = "Круглые сотни (100-900), круглые десятки (010-090), парные цифры или парные буквы.",
	Common = "Стандартные гражданские сочетания без редких признаков.",
}

local RollPage = {}

local callbacks: RollCallbacks? = nil
local selectedBatchCount = 1
local mounted = false

local sessionRolls = 0
local sessionRareHits = 0

local cachedAutoRollActive = false
local cachedAutoRollUnlocked = false
local cachedNearComputer = true
local cachedWideBatch = true
local batchUnlockedMap: { [number]: boolean } = {}
local batchLockIcons: { [number]: GuiObject } = {}

local balanceChipLabel: TextLabel? = nil
local collectionChipLabel: TextLabel? = nil
local collectionSpaceLabel: TextLabel? = nil
local setSpaceProgress: ((number) -> ())? = nil
local sessionStatsLabel: TextLabel? = nil
local summaryLabel: TextLabel? = nil
local emptyStateLabel: TextLabel? = nil
local resultsGrid: Frame? = nil
local resultsGridLayout: UIGridLayout? = nil
local actionRow: Frame? = nil
local actionRowLayout: UIListLayout? = nil
local rollButton: UiWidgets.ButtonHandle? = nil
local autoRollButton: UiWidgets.ButtonHandle? = nil
local autoRollLockIcon: GuiObject? = nil
local batchButtons: { [number]: UiWidgets.ButtonHandle } = {}
local rulesBackdrop: TextButton? = nil

local function clearResultCards()
	if not resultsGrid then
		return
	end
	for _, child in resultsGrid:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function buildRulesModal(hostWindow: GuiObject)
	if rulesBackdrop then
		return
	end

	local bg = Instance.new("TextButton")
	bg.Name = "OddsRulesBackdrop"
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(8, 11, 16)
	bg.BackgroundTransparency = 0.32
	bg.BorderSizePixel = 0
	bg.Text = ""
	bg.AutoButtonColor = false
	bg.Visible = false
	bg.ZIndex = 45
	bg.Parent = hostWindow

	local modal = Instance.new("Frame")
	modal.Name = "OddsRulesModal"
	modal.AnchorPoint = Vector2.new(0.5, 0.5)
	modal.Position = UDim2.fromScale(0.5, 0.5)
	modal.Size = UDim2.new(0.92, 0, 0.88, 0)
	modal.BackgroundColor3 = Theme.Colors.Surface
	modal.BorderSizePixel = 0
	modal.ZIndex = 46
	modal.Parent = bg

	local cap = Instance.new("UISizeConstraint")
	cap.MaxSize = Vector2.new(580, 520)
	cap.MinSize = Vector2.new(280, 220)
	cap.Parent = modal

	Theme.addCorner(modal, Theme.Radii.Large)
	Theme.addStroke(modal, Theme.Colors.BorderLight, 2, 0.1)
	Theme.addShadow(modal, 0.35)

	-- Modal header
	local head = Instance.new("Frame")
	head.Name = "ModalHeader"
	head.BackgroundColor3 = Theme.Colors.SurfaceElevated
	head.BorderSizePixel = 0
	head.Size = UDim2.new(1, 0, 0, 52)
	head.ZIndex = 47
	Theme.addBlueprintGrid(head)
	head.Parent = modal

	local headCorner = Instance.new("UICorner")
	headCorner.CornerRadius = Theme.Radii.Large
	headCorner.Parent = head

	local headIcon = UiIcons.create("icon_question", 22, Theme.Colors.Info)
	headIcon.AnchorPoint = Vector2.new(0, 0.5)
	headIcon.Position = UDim2.new(0, 14, 0.5, 0)
	headIcon.ZIndex = 48
	headIcon.Parent = head

	local headTitle = Instance.new("TextLabel")
	headTitle.BackgroundTransparency = 1
	headTitle.Position = UDim2.fromOffset(44, 0)
	headTitle.Size = UDim2.new(1, -104, 1, 0)
	headTitle.Text = "Шансы и правила оценки (ГОСТ)"
	headTitle.TextColor3 = Theme.Colors.TextPrimary
	headTitle.Font = Theme.Fonts.Bold
	headTitle.TextSize = 15
	headTitle.TextXAlignment = Enum.TextXAlignment.Left
	headTitle.TextTruncate = Enum.TextTruncate.AtEnd
	headTitle.ZIndex = 48
	headTitle.Parent = head

	local closeX = UiWidgets.createButton({
		name = "CloseRulesX",
		text = "X",
		size = UDim2.fromOffset(44, 44),
		bgColor = Theme.Colors.DangerBg,
		textColor = Theme.Colors.Danger,
		borderColor = Theme.Colors.Danger,
		textSize = 14,
	})
	closeX.button.AnchorPoint = Vector2.new(1, 0.5)
	closeX.button.Position = UDim2.new(1, -8, 0.5, 0)
	closeX.button.ZIndex = 48
	closeX.button.Parent = head

	-- Modal scrollable content
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "RulesScroll"
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.Position = UDim2.fromOffset(0, 54)
	scroll.Size = UDim2.new(1, 0, 1, -114)
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollBarThickness = 5
	scroll.ScrollBarImageColor3 = Theme.Colors.BorderLight
	scroll.ZIndex = 47
	scroll.Parent = modal

	Theme.addPadding(scroll, 10, 14)
	local sLayout = Instance.new("UIListLayout")
	sLayout.FillDirection = Enum.FillDirection.Vertical
	sLayout.SortOrder = Enum.SortOrder.LayoutOrder
	sLayout.Padding = UDim.new(0, 8)
	sLayout.Parent = scroll

	local totalWeight = 0
	for _, rarityId in EconomyConfig.RARITY_ORDER do
		local spec = EconomyConfig.RARITIES[rarityId]
		if spec then
			totalWeight += spec.weight
		end
	end
	totalWeight = math.max(1, totalWeight)

	for idx, rarityId in EconomyConfig.RARITY_ORDER do
		local spec = EconomyConfig.RARITIES[rarityId]
		local rarityColor = Theme.getRarityColor(rarityId)
		local pct = if spec then (spec.weight / totalWeight) * 100 else 0
		local pctText = if math.abs(pct - math.round(pct)) < 0.05
			then string.format("%.0f%%", pct)
			else string.format("%.1f%%", pct)

		local row = Instance.new("Frame")
		row.Name = `Rule_{rarityId}`
		row.BackgroundColor3 = Theme.Colors.SurfaceElevated
		row.BorderSizePixel = 0
		row.Size = UDim2.new(1, 0, 0, 0)
		row.AutomaticSize = Enum.AutomaticSize.Y
		row.LayoutOrder = idx
		row.ZIndex = 47
		Theme.addCorner(row, Theme.Radii.Small)
		Theme.addStroke(row, rarityColor, 1, 0.3)
		Theme.addPadding(row, 8, 10)
		row.Parent = scroll

		local rLayout = Instance.new("UIListLayout")
		rLayout.FillDirection = Enum.FillDirection.Vertical
		rLayout.SortOrder = Enum.SortOrder.LayoutOrder
		rLayout.Padding = UDim.new(0, 3)
		rLayout.Parent = row

		local topLine = Instance.new("TextLabel")
		topLine.BackgroundTransparency = 1
		topLine.Size = UDim2.new(1, 0, 0, 18)
		topLine.Text = `{if spec then spec.displayName else rarityId} · Шанс {pctText} · База {Theme.formatCurrency(if spec then spec.sellPrice else 0)}`
		topLine.TextColor3 = Theme.getReadableRarityTextColor(rarityId, Theme.Colors.SurfaceElevated)
		topLine.Font = Theme.Fonts.Bold
		topLine.TextSize = 12
		topLine.TextXAlignment = Enum.TextXAlignment.Left
		topLine.TextTruncate = Enum.TextTruncate.AtEnd
		topLine.LayoutOrder = 1
		topLine.ZIndex = 48
		topLine.Parent = row

		local descLine = Instance.new("TextLabel")
		descLine.BackgroundTransparency = 1
		descLine.Size = UDim2.new(1, 0, 0, 0)
		descLine.AutomaticSize = Enum.AutomaticSize.Y
		descLine.TextWrapped = true
		descLine.Text = RARITY_RULE_DESCRIPTIONS[rarityId] or ""
		descLine.TextColor3 = Theme.Colors.TextSecondary
		descLine.Font = Theme.Fonts.Regular
		descLine.TextSize = 11
		descLine.TextXAlignment = Enum.TextXAlignment.Left
		descLine.LayoutOrder = 2
		descLine.ZIndex = 48
		descLine.Parent = row
	end

	local perTagPct = math.round(EconomyConfig.TRAIT_BONUS_PER_TAG * 100)
	local maxBonusPct = math.round(EconomyConfig.MAX_TRAIT_BONUS * 100)
	local lettersStr = table.concat(PlateConfig.ALLOWED_LETTERS, ", ")

	local notesBox = Instance.new("TextLabel")
	notesBox.BackgroundColor3 = Theme.Colors.SurfaceMuted
	notesBox.BorderSizePixel = 0
	notesBox.Size = UDim2.new(1, 0, 0, 0)
	notesBox.AutomaticSize = Enum.AutomaticSize.Y
	notesBox.TextWrapped = true
	notesBox.Text = `Бонус за комбинацию: +{perTagPct}% к цене продажи за каждый дополнительный признак (до +{maxBonusPct}%).\nДопустимые буквы ГОСТ: {lettersStr}.`
	notesBox.TextColor3 = Theme.Colors.TextPrimary
	notesBox.Font = Theme.Fonts.SemiBold
	notesBox.TextSize = 11
	notesBox.TextXAlignment = Enum.TextXAlignment.Left
	notesBox.LayoutOrder = 10
	notesBox.ZIndex = 48
	Theme.addCorner(notesBox, Theme.Radii.Small)
	Theme.addPadding(notesBox, 8, 10)
	notesBox.Parent = scroll

	local okBtn = UiWidgets.createButton({
		name = "CloseRulesOk",
		text = "Понятно",
		size = UDim2.new(1, -28, 0, 44),
		bgColor = Theme.Colors.Primary,
		textColor = Theme.Colors.TextPrimary,
		borderColor = Theme.Colors.PrimaryAccent,
		textSize = 13,
	})
	okBtn.button.AnchorPoint = Vector2.new(0.5, 1)
	okBtn.button.Position = UDim2.new(0.5, 0, 1, -10)
	okBtn.button.ZIndex = 48
	okBtn.button.Parent = modal

	local function hideRules()
		bg.Visible = false
	end

	bg.Activated:Connect(hideRules)
	closeX.button.Activated:Connect(hideRules)
	okBtn.button.Activated:Connect(hideRules)
	LaptopWindow.registerModalOverlay(bg)

	rulesBackdrop = bg
end

local function updateResponsiveRollLayout(containerWidth: number)
	if containerWidth <= 0 then
		return
	end

	cachedWideBatch = containerWidth >= 560

	if resultsGridLayout then
		if containerWidth >= 820 then
			resultsGridLayout.CellSize = UDim2.new(1 / 3, -7, 0, 154)
		elseif containerWidth >= 500 then
			resultsGridLayout.CellSize = UDim2.new(0.5, -5, 0, 154)
		else
			resultsGridLayout.CellSize = UDim2.new(1, 0, 0, 154)
		end
	end

	if actionRow and actionRowLayout and rollButton and autoRollButton then
		if containerWidth < 500 then
			actionRowLayout.FillDirection = Enum.FillDirection.Vertical
			actionRow.Size = UDim2.new(1, 0, 0, 104)
			rollButton.button.Size = UDim2.new(1, 0, 0, 48)
			autoRollButton.button.Size = UDim2.new(1, 0, 0, 48)
		else
			actionRowLayout.FillDirection = Enum.FillDirection.Horizontal
			actionRow.Size = UDim2.new(1, 0, 0, 48)
			rollButton.button.Size = UDim2.new(0.64, -4, 0, 48)
			autoRollButton.button.Size = UDim2.new(0.36, -4, 0, 48)
		end
	end
end

--- Mounts RollPage widgets inside `parentScroll`.
function RollPage.mount(parentScroll: ScrollingFrame, cb: RollCallbacks)
	if mounted then
		return
	end
	mounted = true
	callbacks = cb

	local hostWin = parentScroll:FindFirstAncestor("LaptopWindow")
	if hostWin and hostWin:IsA("GuiObject") then
		buildRulesModal(hostWin)
	else
		buildRulesModal(parentScroll)
	end

	-- 1. Header Strip (Title + ? Rules Button + Balance + Collection Chips)
	local headerCard = Instance.new("Frame")
	headerCard.Name = "RollHeaderCard"
	headerCard.BackgroundColor3 = Theme.Colors.Surface
	headerCard.BorderSizePixel = 0
	headerCard.Size = UDim2.new(1, 0, 0, 0)
	headerCard.AutomaticSize = Enum.AutomaticSize.Y
	headerCard.LayoutOrder = 1
	Theme.addCorner(headerCard, Theme.Radii.Medium)
	Theme.addStroke(headerCard, Theme.Colors.Border, 1, 0.15)
	Theme.addPadding(headerCard, 10, 12)
	headerCard.Parent = parentScroll

	local hLayout = Instance.new("UIListLayout")
	hLayout.FillDirection = Enum.FillDirection.Vertical
	hLayout.SortOrder = Enum.SortOrder.LayoutOrder
	hLayout.Padding = UDim.new(0, 8)
	hLayout.Parent = headerCard

	local headerTop = Instance.new("Frame")
	headerTop.Name = "HeaderTopRow"
	headerTop.BackgroundTransparency = 1
	headerTop.Size = UDim2.new(1, 0, 0, 44)
	headerTop.LayoutOrder = 1
	headerTop.Parent = headerCard

	local titleIcon = UiIcons.create("icon_roll_press", 24, Theme.Colors.PrimaryAccent)
	titleIcon.AnchorPoint = Vector2.new(0, 0.5)
	titleIcon.Position = UDim2.new(0, 0, 0.5, 0)
	titleIcon.Parent = headerTop

	local headerTitle = Instance.new("TextLabel")
	headerTitle.Name = "PageTitle"
	headerTitle.BackgroundTransparency = 1
	headerTitle.Position = UDim2.fromOffset(32, 2)
	headerTitle.Size = UDim2.new(1, -138, 0, 22)
	headerTitle.Text = "Выпуск номеров"
	headerTitle.TextColor3 = Theme.Colors.TextPrimary
	headerTitle.Font = Theme.Fonts.Bold
	headerTitle.TextSize = 16
	headerTitle.TextXAlignment = Enum.TextXAlignment.Left
	headerTitle.TextTruncate = Enum.TextTruncate.AtEnd
	headerTitle.Parent = headerTop

	local headerSub = Instance.new("TextLabel")
	headerSub.Name = "PageSubtitle"
	headerSub.BackgroundTransparency = 1
	headerSub.Position = UDim2.fromOffset(32, 24)
	headerSub.Size = UDim2.new(1, -138, 0, 16)
	headerSub.Text = "ГОСТ Р 50577-2018 · Серверная генерация"
	headerSub.TextColor3 = Theme.Colors.TextMuted
	headerSub.Font = Theme.Fonts.SemiBold
	headerSub.TextSize = 11
	headerSub.TextXAlignment = Enum.TextXAlignment.Left
	headerSub.TextTruncate = Enum.TextTruncate.AtEnd
	headerSub.Parent = headerTop

	local helpBtn = UiWidgets.createButton({
		name = "RulesHelpButton",
		text = "Шансы",
		size = UDim2.fromOffset(96, 44),
		bgColor = Theme.Colors.SurfaceElevated,
		textColor = Theme.Colors.Info,
		borderColor = Theme.Colors.Info,
		textSize = 12,
		uiIconKey = "icon_question",
	})
	helpBtn.button.AnchorPoint = Vector2.new(1, 0.5)
	helpBtn.button.Position = UDim2.new(1, 0, 0.5, 0)
	helpBtn.button.Parent = headerTop
	helpBtn.button.Activated:Connect(function()
		if rulesBackdrop then
			rulesBackdrop.Visible = true
		end
	end)

	local chipsRow = Instance.new("Frame")
	chipsRow.Name = "HeaderChips"
	chipsRow.BackgroundTransparency = 1
	chipsRow.Size = UDim2.new(1, 0, 0, 28)
	chipsRow.LayoutOrder = 2
	chipsRow.Parent = headerCard

	local chipsLayout = Instance.new("UIListLayout")
	chipsLayout.FillDirection = Enum.FillDirection.Horizontal
	chipsLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	chipsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	chipsLayout.Padding = UDim.new(0, 8)
	chipsLayout.Parent = chipsRow

	local function makeHeaderChip(name: string, iconKey: string, accent: Color3, order: number): TextLabel
		local chip = Instance.new("Frame")
		chip.Name = name
		chip.BackgroundColor3 = Theme.Colors.SurfaceElevated
		chip.BorderSizePixel = 0
		chip.AutomaticSize = Enum.AutomaticSize.X
		chip.Size = UDim2.fromOffset(0, 28)
		chip.LayoutOrder = order
		Theme.addCorner(chip, Theme.Radii.Small)
		Theme.addStroke(chip, Theme.Colors.Border, 1, 0.2)
		Theme.addPadding(chip, 3, 10)
		chip.Parent = chipsRow

		local cLayout = Instance.new("UIListLayout")
		cLayout.FillDirection = Enum.FillDirection.Horizontal
		cLayout.VerticalAlignment = Enum.VerticalAlignment.Center
		cLayout.SortOrder = Enum.SortOrder.LayoutOrder
		cLayout.Padding = UDim.new(0, 6)
		cLayout.Parent = chip

		local ico = UiIcons.create(iconKey, 16, accent)
		ico.LayoutOrder = 1
		ico.Parent = chip

		local lbl = Instance.new("TextLabel")
		lbl.Name = "Value"
		lbl.BackgroundTransparency = 1
		lbl.AutomaticSize = Enum.AutomaticSize.X
		lbl.Size = UDim2.fromScale(0, 1)
		lbl.Text = "—"
		lbl.TextColor3 = accent
		lbl.Font = Theme.Fonts.Bold
		lbl.TextSize = 12
		lbl.LayoutOrder = 2
		lbl.Parent = chip

		return lbl
	end

	balanceChipLabel = makeHeaderChip("BalanceHeaderChip", "icon_coin_rub", Theme.Colors.AccentAmber, 1)
	collectionChipLabel = makeHeaderChip("CollectionHeaderChip", "icon_garage_box", Theme.Colors.Info, 2)

	-- 2. Stage: 1-5 Reveal Cards
	local resultCard, resultBody = UiWidgets.createSectionCard(
		"RollResultCard",
		"Сцена выпуска (1:1 ГОСТ РФ)",
		2,
		nil,
		"Plate",
		Theme.Colors.AccentAmber
	)
	resultCard.Parent = parentScroll

	local sessionLbl = Instance.new("TextLabel")
	sessionLbl.Name = "SessionStats"
	sessionLbl.BackgroundColor3 = Theme.Colors.SurfaceMuted
	sessionLbl.BorderSizePixel = 0
	sessionLbl.Size = UDim2.new(1, 0, 0, 26)
	sessionLbl.Text = "Сессия: 0 круток · Редких и выше: 0"
	sessionLbl.TextColor3 = Theme.Colors.TextSecondary
	sessionLbl.Font = Theme.Fonts.SemiBold
	sessionLbl.TextSize = 11
	sessionLbl.LayoutOrder = 0
	Theme.addCorner(sessionLbl, Theme.Radii.Small)
	sessionLbl.Parent = resultBody
	sessionStatsLabel = sessionLbl

	local sumLbl = Instance.new("TextLabel")
	sumLbl.Name = "SummaryText"
	sumLbl.BackgroundTransparency = 1
	sumLbl.Size = UDim2.new(1, 0, 0, 16)
	sumLbl.Text = "Все номера, редкость и цены подтверждаются сервером."
	sumLbl.TextColor3 = Theme.Colors.TextSecondary
	sumLbl.Font = Theme.Fonts.SemiBold
	sumLbl.TextSize = 11
	sumLbl.TextXAlignment = Enum.TextXAlignment.Left
	sumLbl.TextTruncate = Enum.TextTruncate.AtEnd
	sumLbl.LayoutOrder = 1
	sumLbl.Parent = resultBody
	summaryLabel = sumLbl

	local emptyLbl = Instance.new("TextLabel")
	emptyLbl.Name = "EmptyHint"
	emptyLbl.BackgroundColor3 = Theme.Colors.SurfaceMuted
	emptyLbl.Size = UDim2.new(1, 0, 0, 68)
	emptyLbl.Text = "Нажмите КРУТИТЬ, чтобы выбить новые российские номера."
	emptyLbl.TextColor3 = Theme.Colors.TextMuted
	emptyLbl.Font = Theme.Fonts.SemiBold
	emptyLbl.TextSize = 12
	emptyLbl.TextWrapped = true
	emptyLbl.BorderSizePixel = 0
	emptyLbl.LayoutOrder = 2
	Theme.addCorner(emptyLbl, Theme.Radii.Small)
	emptyLbl.Parent = resultBody
	emptyStateLabel = emptyLbl

	local grid = Instance.new("Frame")
	grid.Name = "ResultsGrid"
	grid.BackgroundTransparency = 1
	grid.Size = UDim2.new(1, 0, 0, 0)
	grid.AutomaticSize = Enum.AutomaticSize.Y
	grid.Visible = false
	grid.LayoutOrder = 3
	grid.Parent = resultBody

	local resLayout = Instance.new("UIGridLayout")
	resLayout.CellSize = UDim2.new(0.5, -5, 0, 154)
	resLayout.CellPadding = UDim2.fromOffset(10, 10)
	resLayout.SortOrder = Enum.SortOrder.LayoutOrder
	resLayout.Parent = grid

	resultsGrid = grid
	resultsGridLayout = resLayout

	-- 3. Bottom Controls Card (Batch x1..x5 + Space Bar + Action Row)
	local controlCard, controlBody = UiWidgets.createSectionCard(
		"RollControlCard",
		"Пульт запуска",
		3,
		nil,
		"Gauge",
		Theme.Colors.Info
	)
	controlCard.Parent = parentScroll

	local selectorTitle = Instance.new("TextLabel")
	selectorTitle.BackgroundTransparency = 1
	selectorTitle.Size = UDim2.new(1, 0, 0, 16)
	selectorTitle.Text = "Множитель выпуска (нажмите на закрытый слот для перехода в Прокачку):"
	selectorTitle.TextColor3 = Theme.Colors.TextSecondary
	selectorTitle.Font = Theme.Fonts.Bold
	selectorTitle.TextSize = 11
	selectorTitle.TextXAlignment = Enum.TextXAlignment.Left
	selectorTitle.TextTruncate = Enum.TextTruncate.AtEnd
	selectorTitle.LayoutOrder = 1
	selectorTitle.Parent = controlBody

	local batchRow = Instance.new("Frame")
	batchRow.Name = "BatchSelector"
	batchRow.BackgroundTransparency = 1
	batchRow.Size = UDim2.new(1, 0, 0, 44)
	batchRow.LayoutOrder = 2
	batchRow.Parent = controlBody

	local batchLayout = Instance.new("UIListLayout")
	batchLayout.FillDirection = Enum.FillDirection.Horizontal
	batchLayout.SortOrder = Enum.SortOrder.LayoutOrder
	batchLayout.Padding = UDim.new(0, 6)
	batchLayout.Parent = batchRow

	for count = 1, EconomyConfig.MAX_MULTI_ROLL_LEVEL do
		local modeTitle = BATCH_TITLES[count] or ""
		local btn = UiWidgets.createButton({
			name = `Batch_{count}`,
			text = `×{count} {modeTitle}`,
			size = UDim2.new(1 / EconomyConfig.MAX_MULTI_ROLL_LEVEL, -5, 0, 44),
			bgColor = Theme.Colors.SurfaceMuted,
			textColor = Theme.Colors.TextSecondary,
			textSize = 12,
			layoutOrder = count,
		})
		btn.button.Parent = batchRow

		local face = btn.button:FindFirstChild("Face", true)
		if face then
			local lockIco = UiIcons.create("icon_lock", 12, Theme.Colors.Locked)
			lockIco.AnchorPoint = Vector2.new(0, 0.5)
			lockIco.Position = UDim2.new(0, 5, 0.5, 0)
			lockIco.Visible = false
			lockIco.ZIndex = 4
			lockIco.Parent = face
			batchLockIcons[count] = lockIco
		end

		btn.button.Activated:Connect(function()
			if not callbacks then
				return
			end
			if batchUnlockedMap[count] == true then
				selectedBatchCount = count
				callbacks.onSelectBatchCount(count)
			else
				callbacks.onOpenUpgrades()
			end
		end)
		batchButtons[count] = btn
	end

	-- Collection capacity indicator
	local spaceBox = Instance.new("Frame")
	spaceBox.BackgroundColor3 = Theme.Colors.SurfaceMuted
	spaceBox.BorderSizePixel = 0
	spaceBox.Size = UDim2.new(1, 0, 0, 38)
	spaceBox.LayoutOrder = 3
	Theme.addCorner(spaceBox, Theme.Radii.Small)
	Theme.addPadding(spaceBox, 6, 10)
	spaceBox.Parent = controlBody

	local spaceLbl = Instance.new("TextLabel")
	spaceLbl.BackgroundTransparency = 1
	spaceLbl.Size = UDim2.new(1, 0, 0, 14)
	spaceLbl.Text = "Место в коллекции: ..."
	spaceLbl.TextColor3 = Theme.Colors.TextMuted
	spaceLbl.Font = Theme.Fonts.SemiBold
	spaceLbl.TextSize = 11
	spaceLbl.TextXAlignment = Enum.TextXAlignment.Left
	spaceLbl.Parent = spaceBox
	collectionSpaceLabel = spaceLbl

	local spaceTrack, setSpaceProg = UiWidgets.createProgressBar("SpaceBar", 6, Theme.Colors.Info)
	spaceTrack.Position = UDim2.fromOffset(0, 18)
	spaceTrack.Parent = spaceBox
	setSpaceProgress = setSpaceProg

	-- Action Row (hidden when not isNearComputer; LaptopWindow hosts FarActionBar)
	local actRow = Instance.new("Frame")
	actRow.Name = "RollActionRow"
	actRow.BackgroundTransparency = 1
	actRow.Size = UDim2.new(1, 0, 0, 48)
	actRow.LayoutOrder = 4
	actRow.Parent = controlBody

	local actLayout = Instance.new("UIListLayout")
	actLayout.FillDirection = Enum.FillDirection.Horizontal
	actLayout.SortOrder = Enum.SortOrder.LayoutOrder
	actLayout.Padding = UDim.new(0, 8)
	actLayout.Parent = actRow

	local rollBtn = UiWidgets.createButton({
		name = "RunRollButton",
		text = "КРУТИТЬ ×1 · 100 ₽",
		size = UDim2.new(0.64, -4, 0, 48),
		bgColor = Theme.Colors.Success,
		textColor = Theme.Colors.TextDark,
		borderColor = Theme.Colors.Success,
		textSize = 14,
		uiIconKey = "icon_roll_press",
		layoutOrder = 1,
	})
	rollBtn.button.Parent = actRow
	rollBtn.button.Activated:Connect(function()
		if callbacks and cachedNearComputer then
			callbacks.onRollRequested(selectedBatchCount)
		end
	end)

	local autoBtn = UiWidgets.createButton({
		name = "RollAutoToggleButton",
		text = "АВТО: ВЫКЛ",
		size = UDim2.new(0.36, -4, 0, 48),
		bgColor = Theme.Colors.SurfaceElevated,
		textColor = Theme.Colors.TextPrimary,
		borderColor = Theme.Colors.BorderLight,
		textSize = 12,
		uiIconKey = "icon_auto_turbo",
		layoutOrder = 2,
	})
	autoBtn.button.Parent = actRow

	local autoFace = autoBtn.button:FindFirstChild("Face", true)
	if autoFace then
		local lck = UiIcons.create("icon_lock", 14, Theme.Colors.Locked)
		lck.AnchorPoint = Vector2.new(1, 0.5)
		lck.Position = UDim2.new(1, -8, 0.5, 0)
		lck.Visible = false
		lck.ZIndex = 4
		lck.Parent = autoFace
		autoRollLockIcon = lck
	end

	autoBtn.button.Activated:Connect(function()
		if not callbacks or not cachedNearComputer then
			return
		end
		if not cachedAutoRollUnlocked then
			callbacks.onOpenUpgrades()
		else
			callbacks.onToggleAutoRoll(not cachedAutoRollActive)
		end
	end)

	actionRow = actRow
	actionRowLayout = actLayout
	rollButton = rollBtn
	autoRollButton = autoBtn

	parentScroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		updateResponsiveRollLayout(parentScroll.AbsoluteSize.X - 28)
	end)
	updateResponsiveRollLayout(parentScroll.AbsoluteSize.X - 28)
end

--- Renders server-authoritative roll results with staggered fx_sunburst & reveal animation.
function RollPage.showServerRollResult(result: { [string]: any })
	if not resultsGrid or not summaryLabel or not emptyStateLabel then
		return
	end
	clearResultCards()

	local allPlates = (result.plates or {}) :: { PlateRecord }
	local autoSoldList = (result.autoSoldPlates or {}) :: { { plate: PlateRecord, soldPrice: number } }
	local keptCount = if typeof(result.keptPlates) == "table" then #(result.keptPlates :: { any }) else 0

	local autoSoldById: { [string]: number } = {}
	for _, entry in autoSoldList do
		if entry.plate and entry.plate.id then
			autoSoldById[entry.plate.id] = entry.soldPrice or 0
		end
	end

	if #allPlates == 0 then
		emptyStateLabel.Visible = true
		resultsGrid.Visible = false
		return
	end

	sessionRolls += #allPlates
	for _, plate in allPlates do
		if plate.rarity == "Rare" or plate.rarity == "Epic" or plate.rarity == "Legendary" then
			sessionRareHits += 1
		end
	end
	if sessionStatsLabel then
		sessionStatsLabel.Text = `Сессия: {sessionRolls} выбито · Редких и выше: {sessionRareHits}`
	end

	emptyStateLabel.Visible = false
	resultsGrid.Visible = true

	local spent = result.totalCost or 0
	local autoEarned = result.totalAutoSoldValue or 0
	local autoNote = if #autoSoldList > 0
		then ` · автопродано {#autoSoldList} (+{Theme.formatCurrency(autoEarned)})`
		else ""
	summaryLabel.Text = `Списано: {Theme.formatCurrency(spent)} · В коллекцию: {keptCount}{autoNote}`

	for idx, plate in allPlates do
		local soldPrice = autoSoldById[plate.id]
		local statusText: string
		local statusColor: Color3
		if soldPrice then
			statusText = `Автопродан +{Theme.formatCurrency(soldPrice)}`
			statusColor = Theme.Colors.AccentAmber
		elseif plate.placement then
			statusText = `Стеллаж №{plate.placement.slot}`
			statusColor = Theme.Colors.Success
		else
			statusText = "На складе"
			statusColor = Theme.Colors.Info
		end

		local cardFrame, playAnim = PlateCard.create({
			plate = plate,
			statusText = statusText,
			statusColor = statusColor,
			showSunburst = true,
			showApproxPrice = true,
			showComboTags = true,
			layoutOrder = idx,
		})
		cardFrame.Parent = resultsGrid
		playAnim((idx - 1) * 0.14)
	end
end

--- Updates controls, pricing, proximity visibility, and availability from server snapshot.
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

	local near = if isNearComputer == nil then true else isNearComputer
	cachedNearComputer = near
	cachedAutoRollActive = autoRollActive
	cachedAutoRollUnlocked = snapshot.unlocks.autoRoll and snapshot.upgrades.autoRoll >= 1

	local maxUnlocked = math.clamp(snapshot.upgrades.multiRoll, 1, EconomyConfig.MAX_MULTI_ROLL_LEVEL)
	selectedBatchCount = math.clamp(snapshot.automation.selectedRollCount, 1, maxUnlocked)

	local totalCost = EconomyConfig.getRollCost(selectedBatchCount) or (EconomyConfig.ROLL_COST * selectedBatchCount)
	local hasFunds = snapshot.balance >= totalCost
	local hasSpace = (#snapshot.plates + selectedBatchCount) <= ProfileConfig.MAX_COLLECTION_SIZE

	if balanceChipLabel then
		balanceChipLabel.Text = Theme.formatCurrency(snapshot.balance)
	end
	if collectionChipLabel then
		collectionChipLabel.Text = `{#snapshot.plates} / {ProfileConfig.MAX_COLLECTION_SIZE}`
	end
	if collectionSpaceLabel and setSpaceProgress then
		local freeSlots = math.max(0, ProfileConfig.MAX_COLLECTION_SIZE - #snapshot.plates)
		collectionSpaceLabel.Text = `Коллекция: {#snapshot.plates} / {ProfileConfig.MAX_COLLECTION_SIZE} (свободно: {freeSlots})`
		collectionSpaceLabel.TextColor3 = if hasSpace then Theme.Colors.TextSecondary else Theme.Colors.Danger
		setSpaceProgress(#snapshot.plates / math.max(1, ProfileConfig.MAX_COLLECTION_SIZE))
	end

	for count, btn in batchButtons do
		local unlocked = count <= maxUnlocked
		batchUnlockedMap[count] = unlocked
		local selected = count == selectedBatchCount
		local modeTitle = if cachedWideBatch then (` {BATCH_TITLES[count] or ""}`) else ""
		local lockIco = batchLockIcons[count]
		if lockIco then
			lockIco.Visible = not unlocked
		end

		if not unlocked then
			btn.setStyle(`×{count}`, Theme.Colors.LockedBg, Theme.Colors.Locked, Theme.Colors.Border, true)
		elseif selected then
			btn.setStyle(`×{count}{modeTitle}`, Theme.Colors.Primary, Theme.Colors.TextPrimary, Theme.Colors.PrimaryAccent, true)
		else
			btn.setStyle(`×{count}{modeTitle}`, Theme.Colors.SurfaceElevated, Theme.Colors.TextSecondary, Theme.Colors.BorderLight, true)
		end
	end

	if actionRow then
		actionRow.Visible = near
	end

	if near and rollButton then
		if isBusy then
			rollButton.setStyle(
				"Обработка...",
				Theme.Colors.SurfaceElevated,
				Theme.Colors.TextMuted,
				Theme.Colors.Border,
				false
			)
		elseif not hasSpace then
			rollButton.setStyle(
				`Склад полон ({#snapshot.plates}/{ProfileConfig.MAX_COLLECTION_SIZE})`,
				Theme.Colors.DangerBg,
				Theme.Colors.Danger,
				Theme.Colors.Danger,
				false
			)
		elseif not hasFunds then
			rollButton.setStyle(
				`Мало ₽ · нужно {Theme.formatCurrency(totalCost)}`,
				Theme.Colors.DangerBg,
				Theme.Colors.Danger,
				Theme.Colors.Danger,
				false
			)
		else
			rollButton.setStyle(
				`КРУТИТЬ ×{selectedBatchCount} · {Theme.formatCurrency(totalCost)}`,
				Theme.Colors.Success,
				Theme.Colors.TextDark,
				Theme.Colors.Success,
				true
			)
		end
	end

	if near and autoRollButton then
		if autoRollLockIcon then
			autoRollLockIcon.Visible = not cachedAutoRollUnlocked
		end
		if not cachedAutoRollUnlocked then
			autoRollButton.setStyle("Закрыто", Theme.Colors.LockedBg, Theme.Colors.Locked, Theme.Colors.Border, true)
		elseif isBusy then
			autoRollButton.setStyle("...", Theme.Colors.SurfaceElevated, Theme.Colors.TextMuted, Theme.Colors.Border, false)
		elseif autoRollActive then
			autoRollButton.setStyle("АВТО: ВКЛ", Theme.Colors.Success, Theme.Colors.TextDark, Theme.Colors.Success, true)
		else
			autoRollButton.setStyle("АВТО: ВЫКЛ", Theme.Colors.SurfaceElevated, Theme.Colors.TextPrimary, Theme.Colors.BorderLight, true)
		end
	end
end

return RollPage
