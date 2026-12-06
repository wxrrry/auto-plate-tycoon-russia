--!strict
--[[
	RollPage: Automotive-styled plate generation terminal ("Крутка").
	Displays metric cards with icons, gearbox-style multi-roll selector (x1..x5),
	capacity progress bar, session drop stats, and staggered 1:1 GOST plate reveals.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)
local ProfileConfig = require(ConfigFolder:WaitForChild("ProfileConfig") :: ModuleScript)

local Theme = require(script.Parent.Parent.Parent:WaitForChild("Theme") :: ModuleScript)
local ComponentsFolder = script.Parent.Parent.Parent:WaitForChild("Components")
local AutoIcons = require(ComponentsFolder:WaitForChild("AutoIcons") :: ModuleScript)
local UiWidgets = require(ComponentsFolder:WaitForChild("UiWidgets") :: ModuleScript)
local PlateCard = require(ComponentsFolder:WaitForChild("PlateCard") :: ModuleScript)

type ProfileSnapshot = GameTypes.ProfileSnapshot
type PlateRecord = GameTypes.PlateRecord

export type RollCallbacks = {
	onRollRequested: (count: number) -> (),
	onSelectBatchCount: (count: number) -> (),
	onBackRequested: () -> (),
}

local BATCH_TITLES: { string } = {
	"Стандарт",
	"Дуэт",
	"Спорт",
	"Профи",
	"Турбо",
}

local RollPage = {}

local callbacks: RollCallbacks? = nil
local selectedBatchCount = 1
local mounted = false

local sessionRolls = 0
local sessionRareHits = 0

local costPerOneLabel: TextLabel? = nil
local powerMaxLabel: TextLabel? = nil
local totalCostLabel: TextLabel? = nil
local balanceLabel: TextLabel? = nil
local collectionSpaceLabel: TextLabel? = nil
local setSpaceProgress: ((number) -> ())? = nil
local sessionStatsLabel: TextLabel? = nil
local rollButton: UiWidgets.ButtonHandle? = nil
local batchButtons: { [number]: UiWidgets.ButtonHandle } = {}

local summaryLabel: TextLabel? = nil
local emptyStateLabel: TextLabel? = nil
local resultsGrid: Frame? = nil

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

--- Mounts RollPage widgets inside `parentScroll`.
function RollPage.mount(parentScroll: ScrollingFrame, cb: RollCallbacks)
	if mounted then
		return
	end
	mounted = true
	callbacks = cb

	-- Top navigation row with Back button
	local navRow = Instance.new("Frame")
	navRow.Name = "RollTopBar"
	navRow.BackgroundTransparency = 1
	navRow.Size = UDim2.new(1, 0, 0, 32)
	navRow.LayoutOrder = 0
	navRow.Parent = parentScroll

	local backBtn = UiWidgets.createButton({
		name = "BackToHomeBtn",
		text = "< Назад в обзор",
		size = UDim2.fromOffset(146, 30),
		bgColor = Theme.Colors.SurfaceElevated,
		textColor = Theme.Colors.TextPrimary,
		borderColor = Theme.Colors.BorderLight,
		textSize = 12,
		layoutOrder = 1,
	})
	backBtn.button.Parent = navRow
	backBtn.button.Activated:Connect(function()
		if callbacks then
			callbacks.onBackRequested()
		end
	end)

	-- 1. Control & Power Selector Card
	local controlCard, controlBody = UiWidgets.createSectionCard(
		"RollControlCard",
		"Терминал выпуска номеров",
		1,
		"Выберите режим серии. Выбитые номера попадают в коллекцию и автоматически выставляются на стеллаж.",
		"Gauge",
		Theme.Colors.Info
	)
	controlCard.Parent = parentScroll

	local infoGrid = Instance.new("Frame")
	infoGrid.Name = "MetricsGrid"
	infoGrid.BackgroundTransparency = 1
	infoGrid.Size = UDim2.new(1, 0, 0, 0)
	infoGrid.AutomaticSize = Enum.AutomaticSize.Y
	infoGrid.LayoutOrder = 1
	infoGrid.Parent = controlBody

	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.new(0.5, -5, 0, 52)
	gridLayout.CellPadding = UDim2.fromOffset(8, 8)
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = infoGrid

	local function makeMetricBox(titleText: string, iconKind: AutoIcons.IconKind, accent: Color3, order: number): TextLabel
		local box = Instance.new("Frame")
		box.BackgroundColor3 = Theme.Colors.SurfaceElevated
		box.BorderSizePixel = 0
		box.LayoutOrder = order
		Theme.addCorner(box, Theme.Radii.Small)
		Theme.addStroke(box, Theme.Colors.Border, 1, 0.25)
		Theme.addMetallicGradient(box, 90)
		Theme.addPadding(box, 6, 10)
		box.Parent = infoGrid

		local icon = AutoIcons.create(iconKind, 22, accent)
		icon.AnchorPoint = Vector2.new(1, 0.5)
		icon.Position = UDim2.new(1, 0, 0.5, 0)
		icon.Parent = box

		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Size = UDim2.new(1, -28, 0, 14)
		t.Text = titleText
		t.TextColor3 = Theme.Colors.TextMuted
		t.Font = Theme.Fonts.SemiBold
		t.TextSize = 10
		t.TextXAlignment = Enum.TextXAlignment.Left
		t.Parent = box

		local v = Instance.new("TextLabel")
		v.BackgroundTransparency = 1
		v.Position = UDim2.fromOffset(0, 16)
		v.Size = UDim2.new(1, -28, 0, 20)
		v.Text = "—"
		v.TextColor3 = Theme.Colors.TextPrimary
		v.Font = Theme.Fonts.Bold
		v.TextSize = 15
		v.TextXAlignment = Enum.TextXAlignment.Left
		v.TextTruncate = Enum.TextTruncate.AtEnd
		v.Parent = box
		return v
	end

	costPerOneLabel = makeMetricBox("Цена 1 попытки", "Sell", Theme.Colors.TextSecondary, 1)
	powerMaxLabel = makeMetricBox("Доступная мощность", "Turbo", Theme.Colors.Info, 2)
	totalCostLabel = makeMetricBox("Стоимость запуска", "Gauge", Theme.Colors.AccentAmber, 3)
	balanceLabel = makeMetricBox("Текущий баланс", "Coin", Theme.Colors.Success, 4)

	-- Gearbox-style Batch selector row
	local selectorTitle = Instance.new("TextLabel")
	selectorTitle.BackgroundTransparency = 1
	selectorTitle.Size = UDim2.new(1, 0, 0, 16)
	selectorTitle.Text = "Режим выпуска (множитель крутки):"
	selectorTitle.TextColor3 = Theme.Colors.TextSecondary
	selectorTitle.Font = Theme.Fonts.Bold
	selectorTitle.TextSize = 12
	selectorTitle.TextXAlignment = Enum.TextXAlignment.Left
	selectorTitle.LayoutOrder = 2
	selectorTitle.Parent = controlBody

	local batchRow = Instance.new("Frame")
	batchRow.Name = "BatchSelector"
	batchRow.BackgroundTransparency = 1
	batchRow.Size = UDim2.new(1, 0, 0, 44)
	batchRow.LayoutOrder = 3
	batchRow.Parent = controlBody

	local batchLayout = Instance.new("UIListLayout")
	batchLayout.FillDirection = Enum.FillDirection.Horizontal
	batchLayout.SortOrder = Enum.SortOrder.LayoutOrder
	batchLayout.Padding = UDim.new(0, 8)
	batchLayout.Parent = batchRow

	for count = 1, EconomyConfig.MAX_MULTI_ROLL_LEVEL do
		local modeTitle = BATCH_TITLES[count] or `Режим {count}`
		local btn = UiWidgets.createButton({
			name = `Batch_{count}`,
			text = `×{count} {modeTitle}`,
			size = UDim2.new(1 / EconomyConfig.MAX_MULTI_ROLL_LEVEL, -7, 1, 0),
			bgColor = Theme.Colors.SurfaceMuted,
			textColor = Theme.Colors.TextSecondary,
			textSize = 12,
			layoutOrder = count,
		})
		btn.button.Parent = batchRow
		btn.button.Activated:Connect(function()
			selectedBatchCount = count
			if callbacks then
				callbacks.onSelectBatchCount(count)
			end
		end)
		batchButtons[count] = btn
	end

	-- Collection capacity indicator with progress bar
	local spaceBox = Instance.new("Frame")
	spaceBox.BackgroundColor3 = Theme.Colors.SurfaceMuted
	spaceBox.BorderSizePixel = 0
	spaceBox.Size = UDim2.new(1, 0, 0, 38)
	spaceBox.LayoutOrder = 4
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

	local actionBtn = UiWidgets.createButton({
		name = "RunRollButton",
		text = "ЗАПУСТИТЬ КРУТКУ",
		size = UDim2.new(1, 0, 0, 48),
		bgColor = Theme.Colors.Primary,
		textColor = Theme.Colors.TextPrimary,
		borderColor = Theme.Colors.Info,
		textSize = 15,
		iconKind = "Gauge",
		iconColor = Theme.Colors.TextDark,
		layoutOrder = 5,
	})
	actionBtn.button.Parent = controlBody
	actionBtn.button.Activated:Connect(function()
		if callbacks then
			callbacks.onRollRequested(selectedBatchCount)
		end
	end)
	rollButton = actionBtn

	-- 2. Server-Confirmed Roll Results Card
	local resultCard, resultBody = UiWidgets.createSectionCard(
		"RollResultCard",
		"Результаты выпуска (1:1 ГОСТ РФ)",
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
	sumLbl.Text = "Все итоги рассчитываются и подтверждаются сервером."
	sumLbl.TextColor3 = Theme.Colors.TextSecondary
	sumLbl.Font = Theme.Fonts.SemiBold
	sumLbl.TextSize = 11
	sumLbl.TextXAlignment = Enum.TextXAlignment.Left
	sumLbl.LayoutOrder = 1
	sumLbl.Parent = resultBody
	summaryLabel = sumLbl

	local emptyLbl = Instance.new("TextLabel")
	emptyLbl.Name = "EmptyHint"
	emptyLbl.BackgroundColor3 = Theme.Colors.SurfaceMuted
	emptyLbl.Size = UDim2.new(1, 0, 0, 72)
	emptyLbl.Text = "Нажмите «Запустить крутку», чтобы выбить новые российские номера."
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
	resLayout.CellSize = UDim2.fromOffset(210, 124)
	resLayout.CellPadding = UDim2.fromOffset(10, 10)
	resLayout.SortOrder = Enum.SortOrder.LayoutOrder
	resLayout.Parent = grid

	resultsGrid = grid
end

--- Renders server-authoritative roll results with a staggered reveal animation.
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
		local statusText = if soldPrice
			then `Автопродан (+{Theme.formatCurrency(soldPrice)})`
			elseif plate.placement then `На стеллаже · слот №{plate.placement.slot}`
			else "Добавлен в коллекцию"
		local statusColor = if soldPrice then Theme.Colors.AccentAmber else Theme.Colors.Success

		local cardFrame, playAnim = PlateCard.create({
			plate = plate,
			statusText = statusText,
			statusColor = statusColor,
			layoutOrder = idx,
		})
		cardFrame.Parent = resultsGrid
		playAnim((idx - 1) * 0.14)
	end
end

--- Updates controls, pricing, and availability from the latest server ProfileSnapshot.
function RollPage.render(snapshot: ProfileSnapshot, _autoRollActive: boolean, isBusy: boolean)
	if not mounted then
		return
	end

	local maxUnlocked = math.clamp(snapshot.upgrades.multiRoll, 1, EconomyConfig.MAX_MULTI_ROLL_LEVEL)
	selectedBatchCount = math.clamp(snapshot.automation.selectedRollCount, 1, maxUnlocked)

	local totalCost = EconomyConfig.getRollCost(selectedBatchCount) or (EconomyConfig.ROLL_COST * selectedBatchCount)
	local hasFunds = snapshot.balance >= totalCost
	local hasSpace = (#snapshot.plates + selectedBatchCount) <= ProfileConfig.MAX_COLLECTION_SIZE

	if costPerOneLabel then
		costPerOneLabel.Text = Theme.formatCurrency(EconomyConfig.ROLL_COST)
	end
	if powerMaxLabel then
		powerMaxLabel.Text = `до ×{maxUnlocked} (активно ×{selectedBatchCount})`
	end
	if totalCostLabel then
		totalCostLabel.Text = Theme.formatCurrency(totalCost)
		totalCostLabel.TextColor3 = if hasFunds then Theme.Colors.AccentAmber else Theme.Colors.Danger
	end
	if balanceLabel then
		balanceLabel.Text = Theme.formatCurrency(snapshot.balance)
	end
	if collectionSpaceLabel and setSpaceProgress then
		local freeSlots = math.max(0, ProfileConfig.MAX_COLLECTION_SIZE - #snapshot.plates)
		collectionSpaceLabel.Text = `Коллекция: {#snapshot.plates} / {ProfileConfig.MAX_COLLECTION_SIZE} (свободно: {freeSlots})`
		collectionSpaceLabel.TextColor3 = if hasSpace then Theme.Colors.TextSecondary else Theme.Colors.Danger
		setSpaceProgress(#snapshot.plates / math.max(1, ProfileConfig.MAX_COLLECTION_SIZE))
	end

	for count, btn in batchButtons do
		local unlocked = count <= maxUnlocked
		local selected = count == selectedBatchCount
		local modeTitle = BATCH_TITLES[count] or ""
		if not unlocked then
			btn.setStyle(`×{count} [Закр.]`, Theme.Colors.LockedBg, Theme.Colors.Locked, Theme.Colors.Border, false)
		elseif selected then
			btn.setStyle(`×{count} {modeTitle}`, Theme.Colors.Primary, Theme.Colors.TextPrimary, Theme.Colors.Info, true)
		else
			btn.setStyle(`×{count} {modeTitle}`, Theme.Colors.SurfaceElevated, Theme.Colors.TextSecondary, Theme.Colors.BorderLight, true)
		end
	end

	if rollButton then
		if isBusy then
			rollButton.setStyle(
				"Обработка на сервере...",
				Theme.Colors.SurfaceElevated,
				Theme.Colors.TextMuted,
				Theme.Colors.Border,
				false
			)
		elseif not hasSpace then
			rollButton.setStyle(
				"Коллекция заполнена — освободите место",
				Theme.Colors.DangerBg,
				Theme.Colors.Danger,
				Theme.Colors.Danger,
				false
			)
		elseif not hasFunds then
			rollButton.setStyle(
				`Недостаточно средств (нужно {Theme.formatCurrency(totalCost)})`,
				Theme.Colors.DangerBg,
				Theme.Colors.Danger,
				Theme.Colors.Danger,
				false
			)
		else
			rollButton.setStyle(
				`ЗАПУСТИТЬ КРУТКУ ×{selectedBatchCount} ({Theme.formatCurrency(totalCost)})`,
				Theme.Colors.Success,
				Theme.Colors.TextDark,
				Theme.Colors.Success,
				true
			)
		end
	end
end

return RollPage
