--!strict
--[[
	LeaderboardPage: "Топ" tab in Autonomer-Pro displaying Global (OrderedDataStore)
	and Server leaderboards across 3 categories: Balance (₽), Level, and Collection Score.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)

local Theme = require(script.Parent.Parent.Parent:WaitForChild("Theme") :: ModuleScript)
local LaptopWindow = require(script.Parent.Parent:WaitForChild("LaptopWindow") :: ModuleScript)
local ComponentsFolder = script.Parent.Parent.Parent:WaitForChild("Components")
local UiWidgets = require(ComponentsFolder:WaitForChild("UiWidgets") :: ModuleScript)

type ProfileSnapshot = GameTypes.ProfileSnapshot
type LeaderboardScope = GameTypes.LeaderboardScope
type LeaderboardCategory = GameTypes.LeaderboardCategory
type LeaderboardResponse = GameTypes.LeaderboardResponse

export type LeaderboardCallbacks = {
	onFetchLeaderboard: (scope: LeaderboardScope, category: LeaderboardCategory) -> (),
}

local CATEGORIES: { { id: LeaderboardCategory, label: string } } = {
	{ id = "Collection", label = "Коллекция" },
	{ id = "Balance", label = "Богатейшие ₽" },
	{ id = "Level", label = "Уровень" },
}

local localPlayer = Players.LocalPlayer
local LeaderboardPage = {}

local mounted = false
local callbacks: LeaderboardCallbacks? = nil
local activeScope: LeaderboardScope = "Global"
local activeCategory: LeaderboardCategory = "Collection"
local currentResponse: LeaderboardResponse? = nil
local isFetching = false

local scopeGlobalBtn: UiWidgets.ButtonHandle? = nil
local scopeServerBtn: UiWidgets.ButtonHandle? = nil
local refreshBtn: UiWidgets.ButtonHandle? = nil
local categoryButtons: { [LeaderboardCategory]: UiWidgets.ButtonHandle } = {}
local scopeNoteLabel: TextLabel? = nil
local myRankLabel: TextLabel? = nil
local listHost: Frame? = nil
local emptyHintLabel: TextLabel? = nil

local function formatValue(category: LeaderboardCategory, value: number): string
	if category == "Balance" then
		return Theme.formatCurrency(value)
	elseif category == "Level" then
		return `Ур. {Theme.formatNumber(value)}`
	end
	return `{Theme.formatNumber(value)} очк.`
end

local function updateFilterButtons()
	if scopeGlobalBtn then
		local sel = (activeScope == "Global")
		scopeGlobalBtn.setStyle(
			"Глобальный",
			if sel then Theme.Colors.Primary else Theme.Colors.SurfaceMuted,
			if sel then Theme.Colors.TextPrimary else Theme.Colors.TextSecondary,
			if sel then Theme.Colors.PrimaryAccent else Theme.Colors.Border,
			true
		)
	end
	if scopeServerBtn then
		local sel = (activeScope == "Server")
		scopeServerBtn.setStyle(
			"Сервер",
			if sel then Theme.Colors.Primary else Theme.Colors.SurfaceMuted,
			if sel then Theme.Colors.TextPrimary else Theme.Colors.TextSecondary,
			if sel then Theme.Colors.PrimaryAccent else Theme.Colors.Border,
			true
		)
	end
	if refreshBtn then
		refreshBtn.setStyle(
			if isFetching then "Загрузка..." else "Обновить",
			Theme.Colors.SurfaceElevated,
			Theme.Colors.TextPrimary,
			Theme.Colors.BorderLight,
			not isFetching
		)
	end
	for _, cat in CATEGORIES do
		local btn = categoryButtons[cat.id]
		if btn then
			local sel = (activeCategory == cat.id)
			btn.setStyle(
				cat.label,
				if sel then Theme.Colors.AccentAmber else Theme.Colors.SurfaceMuted,
				if sel then Theme.Colors.TextDark else Theme.Colors.TextSecondary,
				if sel then Theme.Colors.AccentAmber else Theme.Colors.Border,
				true
			)
		end
	end
end

local function triggerFetch()
	if callbacks then
		isFetching = true
		updateFilterButtons()
		callbacks.onFetchLeaderboard(activeScope, activeCategory)
	end
end

local function rebuildRows()
	updateFilterButtons()
	if not listHost or not emptyHintLabel or not scopeNoteLabel or not myRankLabel then
		return
	end

	for _, child in listHost:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end

	local resp = currentResponse
	if not resp or resp.scope ~= activeScope or resp.category ~= activeCategory then
		scopeNoteLabel.Text = "Загрузка рейтинга..."
		myRankLabel.Text = "Ваша позиция: ..."
		emptyHintLabel.Text = "Загрузка данных..."
		emptyHintLabel.Visible = true
		return
	end

	if activeScope == "Global" then
		if resp.isFallback then
			scopeNoteLabel.Text = "Режим Studio / локальный сервер: показан рейтинг игроков на текущем сервере"
			scopeNoteLabel.TextColor3 = Theme.Colors.Warning
		else
			scopeNoteLabel.Text = "Глобальный рейтинг игроков (OrderedDataStore · обновление ~60 сек)"
			scopeNoteLabel.TextColor3 = Theme.Colors.TextSecondary
		end
	else
		scopeNoteLabel.Text = "Живой рейтинг всех игроков в текущей сессии сервера"
		scopeNoteLabel.TextColor3 = Theme.Colors.TextSecondary
	end

	local rankText = if resp.myRank then `№{resp.myRank}` else "вне Топ-25"
	local valText = if resp.myValue ~= nil then formatValue(activeCategory, resp.myValue) else "—"
	myRankLabel.Text = `Ваше место: {rankText}  ·  Результат: {valText}`

	if #resp.entries == 0 then
		emptyHintLabel.Text = "Список рейтинга пока пуст."
		emptyHintLabel.Visible = true
		return
	end

	emptyHintLabel.Visible = false
	for _, entry in resp.entries do
		local isSelf = (entry.userId == localPlayer.UserId)
		local medalColor: Color3? = if entry.rank == 1
			then Color3.fromRGB(245, 194, 46)
			elseif entry.rank == 2 then Color3.fromRGB(204, 214, 228)
			elseif entry.rank == 3 then Color3.fromRGB(208, 134, 72)
			else nil

		local row = Instance.new("Frame")
		row.Name = `Row_{entry.rank}`
		row.BackgroundColor3 = if isSelf then Theme.Colors.InfoBg else Theme.Colors.SurfaceElevated
		row.BorderSizePixel = 0
		row.Size = UDim2.new(1, 0, 0, 44)
		row.LayoutOrder = entry.rank
		Theme.addCorner(row, Theme.Radii.Small)
		Theme.addStroke(
			row,
			if isSelf then Theme.Colors.PrimaryAccent elseif medalColor then medalColor else Theme.Colors.Border,
			if isSelf or medalColor then 1.5 else 1,
			if isSelf or medalColor then 0.1 else 0.3
		)
		Theme.addPadding(row, 6, 12)
		row.Parent = listHost

		local rankBadge = Instance.new("Frame")
		rankBadge.Size = UDim2.fromOffset(38, 28)
		rankBadge.AnchorPoint = Vector2.new(0, 0.5)
		rankBadge.Position = UDim2.new(0, 0, 0.5, 0)
		rankBadge.BackgroundColor3 = medalColor or Theme.Colors.SurfaceMuted
		rankBadge.BorderSizePixel = 0
		Theme.addCorner(rankBadge, Theme.Radii.Small)
		rankBadge.Parent = row

		local rankLbl = Instance.new("TextLabel")
		rankLbl.BackgroundTransparency = 1
		rankLbl.Size = UDim2.fromScale(1, 1)
		rankLbl.Font = Theme.Fonts.Bold
		rankLbl.Text = `#{entry.rank}`
		rankLbl.TextColor3 = if medalColor
			then Theme.readableTextColor(medalColor, Theme.Colors.TextDark)
			else Theme.Colors.TextSecondary
		rankLbl.TextSize = 13
		rankLbl.Parent = rankBadge

		local nameLbl = Instance.new("TextLabel")
		nameLbl.BackgroundTransparency = 1
		nameLbl.Position = UDim2.fromOffset(48, 0)
		nameLbl.Size = UDim2.new(0.55, -52, 1, 0)
		nameLbl.Font = if isSelf then Theme.Fonts.Bold else Theme.Fonts.SemiBold
		nameLbl.Text = if isSelf then `{entry.displayName} (Вы)` else entry.displayName
		nameLbl.TextColor3 = if isSelf then Theme.Colors.TextPrimary else Theme.Colors.TextSecondary
		nameLbl.TextSize = 14
		nameLbl.TextXAlignment = Enum.TextXAlignment.Left
		nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
		nameLbl.Parent = row

		local rightText = formatValue(activeCategory, entry.value)
		if entry.extraText and #entry.extraText > 0 and activeCategory ~= "Collection" then
			rightText = `{rightText} · {entry.extraText}`
		elseif entry.extraText and activeCategory == "Collection" and not string.find(entry.extraText, "очк", 1, true) then
			rightText = `{rightText} · {entry.extraText}`
		end

		local valLbl = Instance.new("TextLabel")
		valLbl.BackgroundTransparency = 1
		valLbl.AnchorPoint = Vector2.new(1, 0.5)
		valLbl.Position = UDim2.new(1, 0, 0.5, 0)
		valLbl.Size = UDim2.new(0.45, -8, 1, 0)
		valLbl.Font = Theme.Fonts.Bold
		valLbl.Text = rightText
		valLbl.TextColor3 = medalColor or Theme.Colors.AccentAmber
		valLbl.TextSize = 13
		valLbl.TextXAlignment = Enum.TextXAlignment.Right
		valLbl.TextTruncate = Enum.TextTruncate.AtEnd
		valLbl.Parent = row
	end
end

--- Supplies fresh leaderboard response from the server.
function LeaderboardPage.setLeaderboardData(response: LeaderboardResponse)
	isFetching = false
	if response.ok and response.scope == activeScope and response.category == activeCategory then
		currentResponse = response
	end
	rebuildRows()
end

--- Mounts LeaderboardPage inside `parentScroll`.
function LeaderboardPage.mount(parentScroll: ScrollingFrame, cb: LeaderboardCallbacks)
	if mounted then
		return
	end
	mounted = true
	callbacks = cb

	-- 1. Filter & Category Header Card
	local hdrCard, hdrBody = UiWidgets.createSectionCard(
		"LeaderboardHeaderCard",
		"Топ игроков ГСК",
		1,
		nil,
		"Trophy",
		Theme.Colors.AccentAmber
	)
	hdrCard.Parent = parentScroll

	local scopeRow = Instance.new("Frame")
	scopeRow.BackgroundTransparency = 1
	scopeRow.Size = UDim2.new(1, 0, 0, 42)
	scopeRow.LayoutOrder = 1
	scopeRow.Parent = hdrBody

	local scopeLayout = Instance.new("UIListLayout")
	scopeLayout.FillDirection = Enum.FillDirection.Horizontal
	scopeLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	scopeLayout.SortOrder = Enum.SortOrder.LayoutOrder
	scopeLayout.Padding = UDim.new(0, 8)
	scopeLayout.Parent = scopeRow

	local gBtn = UiWidgets.createButton({
		name = "ScopeGlobalBtn",
		text = "Глобальный",
		size = UDim2.fromOffset(146, 38),
		textSize = 13,
		layoutOrder = 1,
	})
	gBtn.button.Activated:Connect(function()
		if activeScope ~= "Global" then
			activeScope = "Global"
			triggerFetch()
		end
	end)
	gBtn.button.Parent = scopeRow
	scopeGlobalBtn = gBtn

	local sBtn = UiWidgets.createButton({
		name = "ScopeServerBtn",
		text = "Сервер",
		size = UDim2.fromOffset(120, 38),
		textSize = 13,
		layoutOrder = 2,
	})
	sBtn.button.Activated:Connect(function()
		if activeScope ~= "Server" then
			activeScope = "Server"
			triggerFetch()
		end
	end)
	sBtn.button.Parent = scopeRow
	scopeServerBtn = sBtn

	local rBtn = UiWidgets.createButton({
		name = "RefreshLeaderboardBtn",
		text = "Обновить",
		size = UDim2.fromOffset(122, 38),
		textSize = 13,
		layoutOrder = 3,
	})
	rBtn.button.Activated:Connect(function()
		triggerFetch()
	end)
	rBtn.button.Parent = scopeRow
	refreshBtn = rBtn

	local catRow = Instance.new("Frame")
	catRow.BackgroundTransparency = 1
	catRow.Size = UDim2.new(1, 0, 0, 40)
	catRow.LayoutOrder = 2
	catRow.Parent = hdrBody

	local catLayout = Instance.new("UIListLayout")
	catLayout.FillDirection = Enum.FillDirection.Horizontal
	catLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	catLayout.SortOrder = Enum.SortOrder.LayoutOrder
	catLayout.Padding = UDim.new(0, 8)
	catLayout.Parent = catRow

	for idx, cat in CATEGORIES do
		local btn = UiWidgets.createButton({
			name = `CatBtn_{cat.id}`,
			text = cat.label,
			size = UDim2.fromOffset(146, 36),
			textSize = 13,
			layoutOrder = idx,
		})
		btn.button.Activated:Connect(function()
			if activeCategory ~= cat.id then
				activeCategory = cat.id
				triggerFetch()
			end
		end)
		btn.button.Parent = catRow
		categoryButtons[cat.id] = btn
	end

	local sNote = Instance.new("TextLabel")
	sNote.BackgroundTransparency = 1
	sNote.AutomaticSize = Enum.AutomaticSize.Y
	sNote.Size = UDim2.new(1, 0, 0, 18)
	sNote.Font = Theme.Fonts.SemiBold
	sNote.Text = ""
	sNote.TextColor3 = Theme.Colors.TextSecondary
	sNote.TextSize = 12
	sNote.TextWrapped = true
	sNote.TextXAlignment = Enum.TextXAlignment.Left
	sNote.LayoutOrder = 3
	sNote.Parent = hdrBody
	scopeNoteLabel = sNote

	-- 2. Personal Rank Banner
	local myCard = Instance.new("Frame")
	myCard.Name = "MyRankCard"
	myCard.BackgroundColor3 = Theme.Colors.Surface
	myCard.BorderSizePixel = 0
	myCard.Size = UDim2.new(1, 0, 0, 44)
	myCard.LayoutOrder = 2
	Theme.addCorner(myCard, Theme.Radii.Medium)
	Theme.addStroke(myCard, Theme.Colors.Primary, 1.5, 0.2)
	Theme.addPadding(myCard, 8, 14)
	myCard.Parent = parentScroll

	local mLbl = Instance.new("TextLabel")
	mLbl.BackgroundTransparency = 1
	mLbl.Size = UDim2.fromScale(1, 1)
	mLbl.Font = Theme.Fonts.Bold
	mLbl.Text = "Ваше место: ..."
	mLbl.TextColor3 = Theme.Colors.TextPrimary
	mLbl.TextSize = 14
	mLbl.TextXAlignment = Enum.TextXAlignment.Left
	mLbl.Parent = myCard
	myRankLabel = mLbl

	-- 3. Top-25 Table Card
	local listCard, listBody = UiWidgets.createSectionCard(
		"LeaderboardTableCard",
		"Таблица лидеров (Топ-25)",
		3,
		nil,
		"Stats",
		Theme.Colors.Info
	)
	listCard.Parent = parentScroll

	local eLbl = Instance.new("TextLabel")
	eLbl.BackgroundTransparency = 1
	eLbl.Size = UDim2.new(1, 0, 0, 28)
	eLbl.Font = Theme.Fonts.SemiBold
	eLbl.Text = "Загрузка..."
	eLbl.TextColor3 = Theme.Colors.TextMuted
	eLbl.TextSize = 13
	eLbl.TextXAlignment = Enum.TextXAlignment.Left
	eLbl.LayoutOrder = 1
	eLbl.Parent = listBody
	emptyHintLabel = eLbl

	local host = Instance.new("Frame")
	host.BackgroundTransparency = 1
	host.AutomaticSize = Enum.AutomaticSize.Y
	host.Size = UDim2.new(1, 0, 0, 0)
	host.LayoutOrder = 2
	host.Parent = listBody
	listHost = host

	local hLayout = Instance.new("UIListLayout")
	hLayout.FillDirection = Enum.FillDirection.Vertical
	hLayout.SortOrder = Enum.SortOrder.LayoutOrder
	hLayout.Padding = UDim.new(0, 6)
	hLayout.Parent = host

	LaptopWindow.onPageVisibilityChanged("Leaderboard", function(visible: boolean)
		if visible then
			triggerFetch()
		end
	end)

	updateFilterButtons()
end

function LeaderboardPage.render(
	_snapshot: ProfileSnapshot,
	_autoRollActive: boolean,
	_isBusy: boolean,
	_isNearComputer: boolean?,
	_garageNumber: string?
)
	if not mounted then
		return
	end
	updateFilterButtons()
end

return LeaderboardPage
