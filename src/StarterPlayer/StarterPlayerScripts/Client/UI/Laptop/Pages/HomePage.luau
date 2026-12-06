--!strict
--[[
	HomePage: Overview screen ("Обзор") for the Garage PC OS.
	Features automotive KPI tiles with icons, live garage & collection capacity bars,
	quick-launch action buttons with icons, and recent 1:1 GOST Russian plates.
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

export type HomeCallbacks = {
	onNavigate: (pageId: "Roll" | "Automation" | "Upgrades" | "Collection" | "Stats") -> (),
	onQuickRoll: () -> (),
}

local HomePage = {}

local callbacks: HomeCallbacks? = nil
local mounted = false

local tileBalance: UiWidgets.StatTileHandle? = nil
local tileCollection: UiWidgets.StatTileHandle? = nil
local tilePower: UiWidgets.StatTileHandle? = nil
local tileUpgrades: UiWidgets.StatTileHandle? = nil
local tileAutoRoll: UiWidgets.StatTileHandle? = nil
local tileAutoSell: UiWidgets.StatTileHandle? = nil

local capacitySummaryLabel: TextLabel? = nil
local setCapacityProgress: ((number) -> ())? = nil

local quickRollBtn: UiWidgets.ButtonHandle? = nil
local recentGrid: Frame? = nil
local recentEmptyLabel: TextLabel? = nil
local lastRecentKey = ""

local function countMapEntries(tbl: { [string]: string }): number
	local n = 0
	for _ in tbl do
		n += 1
	end
	return n
end

local function buildRecentPlatesKey(plates: { PlateRecord }): string
	local n = #plates
	if n == 0 then
		return "empty"
	end
	local parts: { string } = {}
	for i = n, math.max(1, n - 3), -1 do
		local p = plates[i]
		local placed = if p.placement then `{p.placement.kind}{p.placement.slot}` else "-"
		table.insert(parts, `{p.id}:{tostring(p.locked == true)}:{placed}`)
	end
	return table.concat(parts, "|")
end

--- Mounts HomePage widgets inside `parentScroll`.
function HomePage.mount(parentScroll: ScrollingFrame, cb: HomeCallbacks)
	if mounted then
		return
	end
	mounted = true
	callbacks = cb

	-- 1. KPI Summary Grid + Capacity Bar
	local summaryCard, summaryBody = UiWidgets.createSectionCard(
		"HomeSummary",
		"Сводка гаража и телеметрия",
		1,
		"Ключевые показатели бокса, мощность оборудования и заполненность стеллажей.",
		"Garage",
		Theme.Colors.Info
	)
	summaryCard.Parent = parentScroll

	local grid = Instance.new("Frame")
	grid.Name = "KpiGrid"
	grid.BackgroundTransparency = 1
	grid.Size = UDim2.new(1, 0, 0, 0)
	grid.AutomaticSize = Enum.AutomaticSize.Y
	grid.LayoutOrder = 1
	grid.Parent = summaryBody

	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.new(0.5, -5, 0, 78)
	gridLayout.CellPadding = UDim2.fromOffset(8, 8)
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = grid

	local tBal = UiWidgets.createStatTile("BalanceTile", "Баланс", Theme.Colors.AccentAmber, 1, "Coin")
	tBal.frame.Parent = grid
	tileBalance = tBal

	local tCol = UiWidgets.createStatTile("CollectionTile", "Коллекция", Theme.Colors.Info, 2, "Plate")
	tCol.frame.Parent = grid
	tileCollection = tCol

	local tPow = UiWidgets.createStatTile("PowerTile", "Мощность крутки", Theme.Colors.Primary, 3, "Gauge")
	tPow.frame.Parent = grid
	tilePower = tPow

	local tUpg = UiWidgets.createStatTile("UpgradesTile", "Улучшения", Theme.Colors.AccentAmber, 4, "Wrench")
	tUpg.frame.Parent = grid
	tileUpgrades = tUpg

	local tAr = UiWidgets.createStatTile("AutoRollTile", "Автокрутка", Theme.Colors.Success, 5, "Turbo")
	tAr.frame.Parent = grid
	tileAutoRoll = tAr

	local tAs = UiWidgets.createStatTile("AutoSellTile", "Автопродажа", Theme.Colors.Warning, 6, "Sell")
	tAs.frame.Parent = grid
	tileAutoSell = tAs

	-- Capacity progress box
	local capBox = Instance.new("Frame")
	capBox.Name = "GarageCapacityBox"
	capBox.BackgroundColor3 = Theme.Colors.SurfaceMuted
	capBox.BorderSizePixel = 0
	capBox.Size = UDim2.new(1, 0, 0, 42)
	capBox.LayoutOrder = 2
	Theme.addCorner(capBox, Theme.Radii.Small)
	Theme.addStroke(capBox, Theme.Colors.Border, 1, 0.25)
	Theme.addPadding(capBox, 8, 10)
	capBox.Parent = summaryBody

	local capLbl = Instance.new("TextLabel")
	capLbl.Name = "CapacityLabel"
	capLbl.BackgroundTransparency = 1
	capLbl.Size = UDim2.new(1, 0, 0, 14)
	capLbl.Text = "Заполненность склада и гаража..."
	capLbl.TextColor3 = Theme.Colors.TextSecondary
	capLbl.Font = Theme.Fonts.SemiBold
	capLbl.TextSize = 11
	capLbl.TextXAlignment = Enum.TextXAlignment.Left
	capLbl.Parent = capBox
	capacitySummaryLabel = capLbl

	local capTrack, setCapProg = UiWidgets.createProgressBar("CapBar", 7, Theme.Colors.Info)
	capTrack.Position = UDim2.fromOffset(0, 18)
	capTrack.Parent = capBox
	setCapacityProgress = setCapProg

	-- 2. Quick Actions Bar with icons
	local actionsCard, actionsBody = UiWidgets.createSectionCard(
		"HomeActions",
		"Быстрое управление",
		2,
		"Мгновенный запуск крутки или переход в нужный модуль программы.",
		"Turbo",
		Theme.Colors.Success
	)
	actionsCard.Parent = parentScroll

	local btnWrap = Instance.new("Frame")
	btnWrap.BackgroundTransparency = 1
	btnWrap.Size = UDim2.new(1, 0, 0, 0)
	btnWrap.AutomaticSize = Enum.AutomaticSize.Y
	btnWrap.LayoutOrder = 1
	btnWrap.Parent = actionsBody

	local btnGrid = Instance.new("UIGridLayout")
	btnGrid.CellSize = UDim2.new(0.5, -5, 0, 44)
	btnGrid.CellPadding = UDim2.fromOffset(8, 8)
	btnGrid.SortOrder = Enum.SortOrder.LayoutOrder
	btnGrid.Parent = btnWrap

	local quickBtn = UiWidgets.createButton({
		name = "QuickRollBtn",
		text = "Быстрая крутка",
		bgColor = Theme.Colors.Success,
		textColor = Theme.Colors.TextDark,
		borderColor = Theme.Colors.Success,
		iconKind = "Gauge",
		iconColor = Theme.Colors.TextDark,
		layoutOrder = 1,
	})
	quickBtn.button.Parent = btnWrap
	quickBtn.button.Activated:Connect(function()
		if callbacks then
			callbacks.onQuickRoll()
		end
	end)
	quickRollBtn = quickBtn

	local navSpecs: {
		{ page: "Roll" | "Upgrades" | "Automation" | "Collection" | "Stats", text: string, icon: AutoIcons.IconKind, order: number }
	} = {
		{ page = "Roll", text = "Терминал крутки", icon = "Gauge", order = 2 },
		{ page = "Upgrades", text = "Тюнинг и прокачка", icon = "Wrench", order = 3 },
		{ page = "Automation", text = "Автопилот и скуп", icon = "Turbo", order = 4 },
		{ page = "Collection", text = "Каталог и гараж", icon = "Plate", order = 5 },
		{ page = "Stats", text = "Отчёты и профиль", icon = "Stats", order = 6 },
	}
	for _, spec in navSpecs do
		local navBtn = UiWidgets.createButton({
			name = `Go_{spec.page}`,
			text = spec.text,
			bgColor = Theme.Colors.SurfaceElevated,
			textColor = Theme.Colors.TextPrimary,
			borderColor = Theme.Colors.BorderLight,
			textSize = 12,
			iconKind = spec.icon,
			iconColor = Theme.Colors.Info,
			layoutOrder = spec.order,
		})
		navBtn.button.Parent = btnWrap
		navBtn.button.Activated:Connect(function()
			if callbacks then
				callbacks.onNavigate(spec.page)
			end
		end)
	end

	-- 3. Recent Plates
	local recentCard, recentBody = UiWidgets.createSectionCard(
		"RecentPlates",
		"Последние выбитые номера",
		3,
		"Нажмите на любую карточку, чтобы открыть её в каталоге гаража.",
		"Plate",
		Theme.Colors.AccentAmber
	)
	recentCard.Parent = parentScroll

	local emptyLbl = Instance.new("TextLabel")
	emptyLbl.BackgroundColor3 = Theme.Colors.SurfaceMuted
	emptyLbl.Size = UDim2.new(1, 0, 0, 56)
	emptyLbl.Text = "Пока нет номеров в коллекции. Запустите первую крутку!"
	emptyLbl.TextColor3 = Theme.Colors.TextMuted
	emptyLbl.Font = Theme.Fonts.SemiBold
	emptyLbl.TextSize = 12
	emptyLbl.BorderSizePixel = 0
	emptyLbl.LayoutOrder = 1
	Theme.addCorner(emptyLbl, Theme.Radii.Small)
	emptyLbl.Parent = recentBody
	recentEmptyLabel = emptyLbl

	local recGrid = Instance.new("Frame")
	recGrid.Name = "RecentGrid"
	recGrid.BackgroundTransparency = 1
	recGrid.Size = UDim2.new(1, 0, 0, 0)
	recGrid.AutomaticSize = Enum.AutomaticSize.Y
	recGrid.Visible = false
	recGrid.LayoutOrder = 2
	recGrid.Parent = recentBody

	local recLayout = Instance.new("UIGridLayout")
	recLayout.CellSize = UDim2.fromOffset(182, 112)
	recLayout.CellPadding = UDim2.fromOffset(8, 8)
	recLayout.SortOrder = Enum.SortOrder.LayoutOrder
	recLayout.Parent = recGrid
	recentGrid = recGrid
end

--- Renders HomePage summary and recent obtained plates from live server snapshot.
function HomePage.render(snapshot: ProfileSnapshot, autoRollActive: boolean, isBusy: boolean)
	if not mounted then
		return
	end

	local rackCount = countMapEntries(snapshot.garageRackPlacements)
	local wallCount = countMapEntries(snapshot.wallPlacements)
	local placedCount = rackCount + wallCount
	local multiLvl = math.clamp(snapshot.upgrades.multiRoll, 1, EconomyConfig.MAX_MULTI_ROLL_LEVEL)
	local selectedCount = math.clamp(snapshot.automation.selectedRollCount, 1, multiLvl)
	local rollCost = EconomyConfig.getRollCost(selectedCount) or (EconomyConfig.ROLL_COST * selectedCount)

	if tileBalance then
		tileBalance.setValues(
			Theme.formatCurrency(snapshot.balance),
			`Всего заработано: {Theme.formatCurrency(snapshot.stats.totalEarned)}`
		)
	end
	local crateStoredCount = 0
	if snapshot.basementCrates then
		for _, crate in snapshot.basementCrates do
			crateStoredCount += #crate.plates
		end
	end

	if tileCollection then
		tileCollection.setValues(
			`{#snapshot.plates} / {ProfileConfig.MAX_COLLECTION_SIZE}`,
			`Стеллаж: {rackCount} · Стена: {wallCount} · Подвал: {crateStoredCount}`
		)
	end
	if tilePower then
		tilePower.setValues(
			`×{selectedCount} (макс. ×{multiLvl})`,
			`Цена запуска: {Theme.formatCurrency(rollCost)}`
		)
	end
	if tileUpgrades then
		tileUpgrades.setValues(
			`М:{snapshot.upgrades.multiRoll} · А:{snapshot.upgrades.autoRoll} · П:{snapshot.upgrades.autoSell}`,
			"Мульти / Автокрутка / Автопродажа"
		)
	end
	if tileAutoRoll then
		if not snapshot.unlocks.autoRoll or snapshot.upgrades.autoRoll < 1 then
			tileAutoRoll.setValues("Закрыта", "Требуется улучшение")
		elseif autoRollActive then
			local spec = EconomyConfig.AUTO_ROLL_LEVELS[snapshot.upgrades.autoRoll]
			local interval = if spec and spec.intervalSeconds then spec.intervalSeconds else 4.0
			tileAutoRoll.setValues("ВКЛ", string.format("Интервал %.1f сек", interval))
		else
			tileAutoRoll.setValues("Остановлена", "Готова к запуску")
		end
	end
	if tileAutoSell then
		if not snapshot.unlocks.autoSell or snapshot.upgrades.autoSell < 1 then
			tileAutoSell.setValues("Закрыта", "Требуется улучшение")
		elseif snapshot.automation.autoSellEnabled then
			local spec = EconomyConfig.AUTO_SELL_LEVELS[snapshot.upgrades.autoSell]
			local pct = if spec then math.round(spec.bonusMultiplier * 100) else 0
			tileAutoSell.setValues("Активна", `Бонус скупа: +{pct}%`)
		else
			tileAutoSell.setValues("Выключена", "Все номера сохраняются")
		end
	end

	if capacitySummaryLabel and setCapacityProgress then
		local ratio = #snapshot.plates / math.max(1, ProfileConfig.MAX_COLLECTION_SIZE)
		setCapacityProgress(ratio)
		capacitySummaryLabel.Text = `Коллекция: {#snapshot.plates}/{ProfileConfig.MAX_COLLECTION_SIZE}  ·  Стеллаж: {rackCount}/{ProfileConfig.MAX_GARAGE_RACK_SLOTS}  ·  Стена славы: {wallCount}/{ProfileConfig.MAX_WALL_SLOTS} (всего в гараже: {placedCount})`
	end

	if quickRollBtn then
		local hasSpace = (#snapshot.plates + selectedCount) <= ProfileConfig.MAX_COLLECTION_SIZE
		local hasFunds = snapshot.balance >= rollCost
		if isBusy then
			quickRollBtn.setStyle("Выполнение...", Theme.Colors.SurfaceElevated, Theme.Colors.TextMuted, Theme.Colors.Border, false)
		elseif not hasSpace then
			quickRollBtn.setStyle("Коллекция заполнена", Theme.Colors.DangerBg, Theme.Colors.Danger, Theme.Colors.Danger, false)
		elseif not hasFunds then
			quickRollBtn.setStyle(`Мало средств ({Theme.formatCurrency(rollCost)})`, Theme.Colors.DangerBg, Theme.Colors.Danger, Theme.Colors.Danger, false)
		else
			quickRollBtn.setStyle(`Быстрая крутка ×{selectedCount} ({Theme.formatCurrency(rollCost)})`, Theme.Colors.Success, Theme.Colors.TextDark, Theme.Colors.Success, true)
		end
	end

	local newKey = buildRecentPlatesKey(snapshot.plates)
	if newKey ~= lastRecentKey and recentGrid and recentEmptyLabel then
		lastRecentKey = newKey
		for _, child in recentGrid:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end

		local n = #snapshot.plates
		if n == 0 then
			recentEmptyLabel.Visible = true
			recentGrid.Visible = false
		else
			recentEmptyLabel.Visible = false
			recentGrid.Visible = true
			local order = 0
			for i = n, math.max(1, n - 3), -1 do
				order += 1
				local plate = snapshot.plates[i]
				local cardFrame, _ = PlateCard.create({
					plate = plate,
					compact = true,
					layoutOrder = order,
					onClick = function()
						if callbacks then
							callbacks.onNavigate("Collection")
						end
					end,
				})
				cardFrame.Parent = recentGrid
			end
		end
	end
end

return HomePage
