--!strict
--[[
	StatsPage: Real-data player telemetry & economy report ("Статистика").
	Displays strictly authentic figures sourced from ProfileSnapshot.stats,
	current plate rarity distribution in collection, roll costs, sales revenue,
	and active equipment upgrade levels with zero fabricated statistics.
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
local UiWidgets = require(ComponentsFolder:WaitForChild("UiWidgets") :: ModuleScript)

type ProfileSnapshot = GameTypes.ProfileSnapshot

type RarityRowRefs = {
	rarityId: string,
	countLabel: TextLabel,
	setProgress: (number) -> (),
}

local StatsPage = {}

local mounted = false

local tileRolls: UiWidgets.StatTileHandle? = nil
local tileCollection: UiWidgets.StatTileHandle? = nil
local tileSold: UiWidgets.StatTileHandle? = nil
local tileRollSpend: UiWidgets.StatTileHandle? = nil
local tileEarned: UiWidgets.StatTileHandle? = nil
local tileTotalSpent: UiWidgets.StatTileHandle? = nil
local rarityRows: { RarityRowRefs } = {}
local upgradesSummaryLabel: TextLabel? = nil

--- Mounts StatsPage widgets inside `parentScroll`.
function StatsPage.mount(parentScroll: ScrollingFrame)
	if mounted then
		return
	end
	mounted = true

	-- 1. Core Economy & Activity KPIs
	local kpiCard, kpiBody = UiWidgets.createSectionCard(
		"StatsKpis",
		"Общие показатели профиля",
		1,
		"Реальные серверные данные о крутках, затратах и доходах с продаж.",
		"Stats",
		Theme.Colors.Info
	)
	kpiCard.Parent = parentScroll

	local grid = Instance.new("Frame")
	grid.BackgroundTransparency = 1
	grid.Size = UDim2.new(1, 0, 0, 0)
	grid.AutomaticSize = Enum.AutomaticSize.Y
	grid.Parent = kpiBody

	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.new(0.5, -5, 0, 78)
	gridLayout.CellPadding = UDim2.fromOffset(8, 8)
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = grid

	local tRolls = UiWidgets.createStatTile("TotalRollsTile", "Выполнено круток", Theme.Colors.Info, 1, "Gauge")
	tRolls.frame.Parent = grid
	tileRolls = tRolls

	local tCol = UiWidgets.createStatTile("InCollectionTile", "Номеров в коллекции", Theme.Colors.Primary, 2, "Plate")
	tCol.frame.Parent = grid
	tileCollection = tCol

	local tSold = UiWidgets.createStatTile("TotalSoldTile", "Продано номеров", Theme.Colors.Success, 3, "Sell")
	tSold.frame.Parent = grid
	tileSold = tSold

	local tSpend = UiWidgets.createStatTile("RollSpendTile", "Затраты на крутки", Theme.Colors.Warning, 4, "Turbo")
	tSpend.frame.Parent = grid
	tileRollSpend = tSpend

	local tEarn = UiWidgets.createStatTile("SalesIncomeTile", "Доход от продаж", Theme.Colors.AccentAmber, 5, "Coin")
	tEarn.frame.Parent = grid
	tileEarned = tEarn

	local tTotal = UiWidgets.createStatTile("AllSpentTile", "Все траты (вкл. апгрейды)", Theme.Colors.Danger, 6, "Wrench")
	tTotal.frame.Parent = grid
	tileTotalSpent = tTotal

	-- 2. Rarity Distribution in Collection
	local rarityCard, rarityBody = UiWidgets.createSectionCard(
		"RarityBreakdown",
		"Количество номеров каждой редкости (в коллекции)",
		2,
		nil,
		"Plate",
		Theme.Colors.AccentAmber
	)
	rarityCard.Parent = parentScroll

	for idx, rarityId in EconomyConfig.RARITY_ORDER do
		local spec = EconomyConfig.RARITIES[rarityId]
		local rarityColor = Theme.getRarityColor(rarityId)

		local row = Instance.new("Frame")
		row.Name = `StatRarity_{rarityId}`
		row.BackgroundColor3 = Theme.Colors.SurfaceElevated
		row.BorderSizePixel = 0
		row.Size = UDim2.new(1, 0, 0, 38)
		row.LayoutOrder = idx
		Theme.addCorner(row, Theme.Radii.Small)
		Theme.addPadding(row, 6, 10)
		row.Parent = rarityBody

		local top = Instance.new("Frame")
		top.BackgroundTransparency = 1
		top.Size = UDim2.new(1, 0, 0, 16)
		top.Parent = row

		local nameLbl = Instance.new("TextLabel")
		nameLbl.BackgroundTransparency = 1
		nameLbl.Size = UDim2.fromScale(0.65, 1)
		nameLbl.Text = if spec then spec.displayName else rarityId
		nameLbl.TextColor3 = rarityColor
		nameLbl.Font = Theme.Fonts.Bold
		nameLbl.TextSize = 12
		nameLbl.TextXAlignment = Enum.TextXAlignment.Left
		nameLbl.Parent = top

		local cntLbl = Instance.new("TextLabel")
		cntLbl.BackgroundTransparency = 1
		cntLbl.Position = UDim2.fromScale(0.65, 0)
		cntLbl.Size = UDim2.fromScale(0.35, 1)
		cntLbl.Text = "0 шт."
		cntLbl.TextColor3 = Theme.Colors.TextPrimary
		cntLbl.Font = Theme.Fonts.Bold
		cntLbl.TextSize = 12
		cntLbl.TextXAlignment = Enum.TextXAlignment.Right
		cntLbl.Parent = top

		local track, setProgress = UiWidgets.createProgressBar("Bar", 6, rarityColor)
		track.Position = UDim2.fromOffset(0, 20)
		track.Parent = row

		table.insert(rarityRows, {
			rarityId = rarityId,
			countLabel = cntLbl,
			setProgress = setProgress,
		})
	end

	-- 3. Current Upgrades Summary
	local upgCard, upgBody = UiWidgets.createSectionCard("UpgradesSnapshot", "Текущие уровни оборудования", 3, nil, "Wrench", Theme.Colors.Primary)
	upgCard.Parent = parentScroll

	local upgLbl = Instance.new("TextLabel")
	upgLbl.BackgroundTransparency = 1
	upgLbl.Size = UDim2.new(1, 0, 0, 0)
	upgLbl.AutomaticSize = Enum.AutomaticSize.Y
	upgLbl.TextWrapped = true
	upgLbl.Text = "—"
	upgLbl.TextColor3 = Theme.Colors.TextPrimary
	upgLbl.Font = Theme.Fonts.SemiBold
	upgLbl.TextSize = 12
	upgLbl.TextXAlignment = Enum.TextXAlignment.Left
	upgLbl.Parent = upgBody
	upgradesSummaryLabel = upgLbl
end

--- Updates all statistics fields strictly from live ProfileSnapshot.
function StatsPage.render(snapshot: ProfileSnapshot, _autoRollActive: boolean, _isBusy: boolean)
	if not mounted then
		return
	end

	local stats = snapshot.stats
	local totalRolled = stats.totalRolled
	local rollSpendExact = totalRolled * EconomyConfig.ROLL_COST
	local collectionCount = #snapshot.plates

	if tileRolls then
		tileRolls.setValues(Theme.formatNumber(totalRolled), "Всего сгенерировано номеров")
	end
	if tileCollection then
		tileCollection.setValues(
			`{collectionCount} / {ProfileConfig.MAX_COLLECTION_SIZE}`,
			"Актуально на складе и в гараже"
		)
	end
	if tileSold then
		tileSold.setValues(Theme.formatNumber(stats.totalSold), "Включая ручные и автопродажи")
	end
	if tileRollSpend then
		tileRollSpend.setValues(Theme.formatCurrency(rollSpendExact), `{Theme.formatCurrency(EconomyConfig.ROLL_COST)} за попытку`)
	end
	if tileEarned then
		tileEarned.setValues(Theme.formatCurrency(stats.totalEarned), "Суммарный доход профиля")
	end
	if tileTotalSpent then
		tileTotalSpent.setValues(Theme.formatCurrency(stats.totalSpent), "Крутки + улучшения оборудования")
	end

	local rarityCounts: { [string]: number } = {}
	for _, plate in snapshot.plates do
		rarityCounts[plate.rarity] = (rarityCounts[plate.rarity] or 0) + 1
	end

	for _, row in rarityRows do
		local count = rarityCounts[row.rarityId] or 0
		local pct = if collectionCount > 0 then math.round((count / collectionCount) * 100) else 0
		row.countLabel.Text = `{count} шт. ({pct}%)`
		row.setProgress(if collectionCount > 0 then (count / collectionCount) else 0)
	end

	if upgradesSummaryLabel then
		local arText = if snapshot.unlocks.autoRoll and snapshot.upgrades.autoRoll >= 1
			then `Ур. {snapshot.upgrades.autoRoll} / {EconomyConfig.MAX_AUTO_ROLL_LEVEL}`
			else "Закрыто"
		local asText = if snapshot.unlocks.autoSell and snapshot.upgrades.autoSell >= 1
			then `Ур. {snapshot.upgrades.autoSell} / {EconomyConfig.MAX_AUTO_SELL_LEVEL}`
			else "Закрыто"

		upgradesSummaryLabel.Text = table.concat({
			`• Мультикрутка: Ур. {snapshot.upgrades.multiRoll} / {EconomyConfig.MAX_MULTI_ROLL_LEVEL} (до ×{snapshot.upgrades.multiRoll})`,
			`• Автокрутка: {arText}`,
			`• Автопродажа: {asText}`,
			`• Профиль создан: {os.date("%d.%m.%Y %H:%M", stats.createdAt)}`,
		}, "\n")
	end
end

return StatsPage
