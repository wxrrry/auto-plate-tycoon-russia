--!strict
--[[
	ShopWindow: Interactive UI for the Tea Shop ("Чайная лавка") near the KPP barrier.
	- Tab "Market" ("Прилавок"): server-shared randomized assortment, live 2h 13m restock
	  countdown, shared lobby stock counters, and Buy button.
	- Tab "Inventory" ("Мой инвентарь"): saved tea buffs and guaranteed rarity tickets
	  with anytime activation + active buff timers strip.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local ShopConfig = require(ConfigFolder:WaitForChild("ShopConfig") :: ModuleScript)

local UIRoot = script.Parent.Parent
local Theme = require(UIRoot:WaitForChild("Theme") :: ModuleScript)
local ComponentsFolder = UIRoot:WaitForChild("Components")
local AutoIcons = require(ComponentsFolder:WaitForChild("AutoIcons") :: ModuleScript)
local UiWidgets = require(ComponentsFolder:WaitForChild("UiWidgets") :: ModuleScript)

export type ProfileSnapshot = GameTypes.ProfileSnapshot
export type ShopStateSnapshot = GameTypes.ShopStateSnapshot
export type ShopTab = "Market" | "Inventory"

export type ShopCallbacks = {
	onCloseRequested: () -> (),
	onBuyItem: (itemId: string) -> (),
	onUseItem: (itemId: string) -> (),
}

local OPEN_TWEEN = TweenInfo.new(Theme.Motion.Standard, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local CLOSE_TWEEN = TweenInfo.new(Theme.Motion.Fast, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

local ShopWindow = {}

local screenGui: ScreenGui? = nil
local backdrop: TextButton? = nil
local windowGroup: CanvasGroup? = nil
local uiScale: UIScale? = nil

local balanceChipLabel: TextLabel? = nil
local statusBanner: Frame? = nil
local statusBannerLabel: TextLabel? = nil

local tabMarketBtn: UiWidgets.ButtonHandle? = nil
local tabInvBtn: UiWidgets.ButtonHandle? = nil
local marketPage: ScrollingFrame? = nil
local invPage: ScrollingFrame? = nil

-- Market widgets
local restockTimerLabel: TextLabel? = nil
local marketEmptyLabel: TextLabel? = nil
local marketGrid: Frame? = nil
local marketGridLayout: UIGridLayout? = nil

-- Inventory widgets
local activeBuffsSummaryLabel: TextLabel? = nil
local invEmptyLabel: TextLabel? = nil
local invGrid: Frame? = nil
local invGridLayout: UIGridLayout? = nil

local callbacks: ShopCallbacks? = nil
local activeTab: ShopTab = "Market"
local isVisibleState = false
local serverClockOffset = 0
local lastCachedSnapshot: ProfileSnapshot? = nil
local lastCachedShopState: ShopStateSnapshot? = nil
local lastCachedBusy = false
local lastMarketKey = ""
local lastInvKey = ""
local unbindViewport: (() -> ())? = nil

local function formatHhMmSs(totalSeconds: number): string
	local s = math.max(0, math.floor(totalSeconds))
	local h = math.floor(s / 3600)
	local m = math.floor((s % 3600) / 60)
	local rem = s % 60
	return string.format("%02d:%02d:%02d", h, m, rem)
end

local function formatMmSs(totalSeconds: number): string
	local s = math.max(0, math.floor(totalSeconds))
	return string.format("%02d:%02d", math.floor(s / 60), s % 60)
end

local function clearGridChildren(container: Instance)
	for _, child in container:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function updateResponsiveLayout(vp: Vector2)
	if not windowGroup or not uiScale then
		return
	end
	if vp.X < 760 then
		windowGroup.Size = UDim2.new(0.96, 0, 0.90, 0)
		uiScale.Scale = if vp.X < 520 then 0.90 else 0.98
		if marketGridLayout then
			marketGridLayout.CellSize = UDim2.new(1, 0, 0, 146)
		end
		if invGridLayout then
			invGridLayout.CellSize = UDim2.new(1, 0, 0, 142)
		end
	else
		windowGroup.Size = UDim2.new(0.88, 0, 0.86, 0)
		uiScale.Scale = if vp.X < 1050 then 0.95 else 1.0
		if marketGridLayout then
			marketGridLayout.CellSize = UDim2.fromOffset(390, 146)
		end
		if invGridLayout then
			invGridLayout.CellSize = UDim2.fromOffset(390, 142)
		end
	end
end

local function applyTabSelection()
	if marketPage then
		marketPage.Visible = (activeTab == "Market")
	end
	if invPage then
		invPage.Visible = (activeTab == "Inventory")
	end
	if tabMarketBtn then
		local sel = (activeTab == "Market")
		tabMarketBtn.setStyle(
			"Прилавок",
			if sel then Theme.Colors.AccentAmber else Theme.Colors.SurfaceMuted,
			if sel then Theme.Colors.TextDark else Theme.Colors.TextSecondary,
			if sel then Theme.Colors.AccentAmber else Theme.Colors.Border,
			true
		)
	end
	if tabInvBtn then
		local sel = (activeTab == "Inventory")
		local invCount = 0
		if lastCachedSnapshot and lastCachedSnapshot.shopInventory then
			for _, cnt in lastCachedSnapshot.shopInventory do
				invCount += cnt
			end
		end
		local title = if invCount > 0 then `Мой инвентарь ({invCount})` else "Мой инвентарь"
		tabInvBtn.setStyle(
			title,
			if sel then Theme.Colors.Primary else Theme.Colors.SurfaceMuted,
			if sel then Theme.Colors.TextPrimary else Theme.Colors.TextSecondary,
			if sel then Theme.Colors.Info else Theme.Colors.Border,
			true
		)
	end
end

--- Displays a brief inline status banner inside ShopWindow.
function ShopWindow.showStatusMessage(text: string, isError: boolean?)
	if not statusBanner or not statusBannerLabel then
		return
	end
	local stroke = statusBanner:FindFirstChildOfClass("UIStroke")
	if isError then
		statusBanner.BackgroundColor3 = Theme.Colors.DangerBg
		statusBannerLabel.TextColor3 = Theme.Colors.Danger
		if stroke then
			stroke.Color = Theme.Colors.Danger
		end
	else
		statusBanner.BackgroundColor3 = Theme.Colors.SuccessBg
		statusBannerLabel.TextColor3 = Theme.Colors.Success
		if stroke then
			stroke.Color = Theme.Colors.Success
		end
	end
	statusBannerLabel.Text = text
	statusBanner.Visible = true
end

function ShopWindow.clearStatusMessage()
	if statusBanner then
		statusBanner.Visible = false
	end
end

local function buildMarketCard(offer: GameTypes.ShopOffer, spec: ShopConfig.ShopItemSpec, balance: number, isBusy: boolean, layoutOrder: number): Frame
	local card = Instance.new("Frame")
	card.Name = `Offer_{spec.id}`
	card.BackgroundColor3 = Theme.Colors.SurfaceElevated
	card.BorderSizePixel = 0
	card.LayoutOrder = layoutOrder
	Theme.addCorner(card, Theme.Radii.Medium)
	Theme.addStroke(card, spec.accentColor, 1.4, if offer.stock > 0 then 0.2 else 0.65)
	Theme.addPadding(card, 10, 14)

	local badge, badgeLbl = UiWidgets.createBadge("OfferBadge", spec.badgeText, spec.accentColor, Theme.readableTextColor(spec.accentColor, Theme.Colors.TextDark))
	badge.Position = UDim2.fromOffset(0, 0)
	badge.Parent = card
	local _ = badgeLbl

	local stockLbl = Instance.new("TextLabel")
	stockLbl.Name = "StockLabel"
	stockLbl.BackgroundTransparency = 1
	stockLbl.AnchorPoint = Vector2.new(1, 0)
	stockLbl.Position = UDim2.fromScale(1, 0)
	stockLbl.Size = UDim2.fromOffset(170, 22)
	stockLbl.Font = Theme.Fonts.Bold
	stockLbl.TextSize = 11
	stockLbl.TextXAlignment = Enum.TextXAlignment.Right
	if offer.stock <= 0 then
		stockLbl.Text = "РАСПРОДАНО"
		stockLbl.TextColor3 = Theme.Colors.Danger
	elseif offer.stock == 1 then
		stockLbl.Text = `Осталось: {offer.stock} / {offer.maxStock} (посл.)`
		stockLbl.TextColor3 = Theme.Colors.Warning
	else
		stockLbl.Text = `В лобби: {offer.stock} / {offer.maxStock} шт.`
		stockLbl.TextColor3 = Theme.Colors.TextSecondary
	end
	stockLbl.Parent = card

	local titleLbl = Instance.new("TextLabel")
	titleLbl.BackgroundTransparency = 1
	titleLbl.Position = UDim2.fromOffset(0, 26)
	titleLbl.Size = UDim2.new(1, 0, 0, 20)
	titleLbl.Font = Theme.Fonts.Bold
	titleLbl.Text = spec.title
	titleLbl.TextColor3 = Theme.Colors.TextPrimary
	titleLbl.TextSize = 14
	titleLbl.TextXAlignment = Enum.TextXAlignment.Left
	titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
	titleLbl.Parent = card

	local descLbl = Instance.new("TextLabel")
	descLbl.BackgroundTransparency = 1
	descLbl.Position = UDim2.fromOffset(0, 48)
	descLbl.Size = UDim2.new(1, 0, 0, 34)
	descLbl.Font = Theme.Fonts.Regular
	descLbl.Text = spec.description
	descLbl.TextColor3 = Theme.Colors.TextSecondary
	descLbl.TextSize = 11
	descLbl.TextWrapped = true
	descLbl.TextXAlignment = Enum.TextXAlignment.Left
	descLbl.TextYAlignment = Enum.TextYAlignment.Top
	descLbl.Parent = card

	local btnText: string
	local btnBg: Color3
	local btnFg: Color3
	local btnBorder: Color3
	local canClick = false

	if isBusy then
		btnText = "Подождите..."
		btnBg = Theme.Colors.SurfaceMuted
		btnFg = Theme.Colors.TextMuted
		btnBorder = Theme.Colors.Border
	elseif offer.stock <= 0 then
		btnText = "Распродано для всех"
		btnBg = Theme.Colors.LockedBg
		btnFg = Theme.Colors.TextMuted
		btnBorder = Theme.Colors.Border
	elseif balance < offer.price then
		btnText = `Нужно {Theme.formatCurrency(offer.price)}`
		btnBg = Theme.Colors.DangerBg
		btnFg = Theme.Colors.Danger
		btnBorder = Theme.Colors.Danger
	else
		btnText = `Купить · {Theme.formatCurrency(offer.price)}`
		btnBg = Theme.Colors.Success
		btnFg = Theme.Colors.TextDark
		btnBorder = Theme.Colors.Success
		canClick = true
	end

	local buyBtn = UiWidgets.createButton({
		name = `Buy_{spec.id}`,
		text = btnText,
		size = UDim2.new(1, 0, 0, 34),
		bgColor = btnBg,
		textColor = btnFg,
		borderColor = btnBorder,
		textSize = 12,
	})
	buyBtn.setEnabled(canClick)
	buyBtn.button.Position = UDim2.new(0, 0, 1, -34)
	buyBtn.button.Activated:Connect(function()
		if canClick and callbacks and not lastCachedBusy then
			callbacks.onBuyItem(spec.id)
		end
	end)
	buyBtn.button.Parent = card

	return card
end

local function buildInventoryCard(itemId: string, count: number, spec: ShopConfig.ShopItemSpec, isBusy: boolean, layoutOrder: number): Frame
	local card = Instance.new("Frame")
	card.Name = `Inv_{itemId}`
	card.BackgroundColor3 = Theme.Colors.SurfaceElevated
	card.BorderSizePixel = 0
	card.LayoutOrder = layoutOrder
	Theme.addCorner(card, Theme.Radii.Medium)
	Theme.addStroke(card, spec.accentColor, 1.4, 0.2)
	Theme.addPadding(card, 10, 14)

	local badge, _ = UiWidgets.createBadge("InvBadge", spec.badgeText, spec.accentColor, Theme.readableTextColor(spec.accentColor, Theme.Colors.TextDark))
	badge.Position = UDim2.fromOffset(0, 0)
	badge.Parent = card

	local countLbl = Instance.new("TextLabel")
	countLbl.BackgroundTransparency = 1
	countLbl.AnchorPoint = Vector2.new(1, 0)
	countLbl.Position = UDim2.fromScale(1, 0)
	countLbl.Size = UDim2.fromOffset(120, 22)
	countLbl.Font = Theme.Fonts.Bold
	countLbl.Text = `В наличии: {count} шт.`
	countLbl.TextColor3 = Theme.Colors.AccentAmber
	countLbl.TextSize = 12
	countLbl.TextXAlignment = Enum.TextXAlignment.Right
	countLbl.Parent = card

	local titleLbl = Instance.new("TextLabel")
	titleLbl.BackgroundTransparency = 1
	titleLbl.Position = UDim2.fromOffset(0, 26)
	titleLbl.Size = UDim2.new(1, 0, 0, 20)
	titleLbl.Font = Theme.Fonts.Bold
	titleLbl.Text = spec.title
	titleLbl.TextColor3 = Theme.Colors.TextPrimary
	titleLbl.TextSize = 14
	titleLbl.TextXAlignment = Enum.TextXAlignment.Left
	titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
	titleLbl.Parent = card

	local descLbl = Instance.new("TextLabel")
	descLbl.BackgroundTransparency = 1
	descLbl.Position = UDim2.fromOffset(0, 48)
	descLbl.Size = UDim2.new(1, 0, 0, 32)
	descLbl.Font = Theme.Fonts.Regular
	descLbl.Text = spec.description
	descLbl.TextColor3 = Theme.Colors.TextSecondary
	descLbl.TextSize = 11
	descLbl.TextWrapped = true
	descLbl.TextXAlignment = Enum.TextXAlignment.Left
	descLbl.TextYAlignment = Enum.TextYAlignment.Top
	descLbl.Parent = card

	local actLabel = if spec.kind == "Ticket" then "Открыть билет" else "Активировать"
	local useBtn = UiWidgets.createButton({
		name = `Use_{itemId}`,
		text = if isBusy then "Выполнение..." else actLabel,
		size = UDim2.new(1, 0, 0, 34),
		bgColor = if isBusy then Theme.Colors.SurfaceMuted else spec.accentColor,
		textColor = if isBusy then Theme.Colors.TextMuted else Theme.readableTextColor(spec.accentColor, Theme.Colors.TextDark),
		borderColor = if isBusy then Theme.Colors.Border else spec.accentColor,
		textSize = 12,
	})
	useBtn.setEnabled(not isBusy)
	useBtn.button.Position = UDim2.new(0, 0, 1, -34)
	useBtn.button.Activated:Connect(function()
		if callbacks and not isBusy and not lastCachedBusy then
			callbacks.onUseItem(itemId)
		end
	end)
	useBtn.button.Parent = card

	return card
end

local function updateTimersOnly()
	local nowServer = os.time() + serverClockOffset
	if restockTimerLabel and lastCachedShopState then
		local rem = math.max(0, (lastCachedShopState.nextRestockAt or 0) - nowServer)
		restockTimerLabel.Text = `Новый завоз через: {formatHhMmSs(rem)}  ·  Общий сток на весь сервер`
	end

	if activeBuffsSummaryLabel and lastCachedSnapshot then
		local nowClient = os.time()
		local parts: { string } = {}
		if lastCachedSnapshot.activeShopBuffs then
			for _, buff in lastCachedSnapshot.activeShopBuffs do
				local rem = math.max(0, (buff.expiresAt or 0) - nowClient)
				if rem > 0 then
					local spec = ShopConfig.getItem(buff.itemId)
					local title = if spec then spec.title else buff.itemId
					table.insert(parts, `{title} ({ShopConfig.describeEffect(buff.effectKind, buff.value)}) · {formatMmSs(rem)}`)
				end
			end
		end
		if #parts == 0 then
			activeBuffsSummaryLabel.Text = "Сейчас чайные баффы не активны. Купленные баффы суммируются с подвалом и уровнем."
			activeBuffsSummaryLabel.TextColor3 = Theme.Colors.TextSecondary
		else
			activeBuffsSummaryLabel.Text = table.concat(parts, "\n")
			activeBuffsSummaryLabel.TextColor3 = Theme.Colors.Success
		end
	end
end

local function renderMarketTab(snapshot: ProfileSnapshot, shopState: ShopStateSnapshot?, isBusy: boolean)
	if not marketGrid or not marketEmptyLabel then
		return
	end
	if not shopState then
		marketEmptyLabel.Text = "Загрузка ассортимента Чайной лавки..."
		marketEmptyLabel.Visible = true
		return
	end

	local keyParts = { tostring(shopState.restockId), tostring(math.floor(snapshot.balance)), tostring(isBusy) }
	for _, offer in shopState.offers do
		table.insert(keyParts, `{offer.itemId}:{offer.stock}`)
	end
	local key = table.concat(keyParts, "|")
	if key == lastMarketKey then
		return
	end
	lastMarketKey = key

	clearGridChildren(marketGrid)
	if #shopState.offers == 0 then
		marketEmptyLabel.Text = "Прилавок временно пуст — дождитесь следующего завоза."
		marketEmptyLabel.Visible = true
		return
	end

	marketEmptyLabel.Visible = false
	for idx, offer in shopState.offers do
		local spec = ShopConfig.getItem(offer.itemId)
		if spec then
			local card = buildMarketCard(offer, spec, snapshot.balance, isBusy, idx)
			card.Parent = marketGrid
		end
	end
end

local function renderInventoryTab(snapshot: ProfileSnapshot, isBusy: boolean)
	if not invGrid or not invEmptyLabel then
		return
	end

	local ownedList: { { itemId: string, count: number, spec: ShopConfig.ShopItemSpec } } = {}
	for _, itemId in ShopConfig.ITEM_ORDER do
		local cnt = snapshot.shopInventory and snapshot.shopInventory[itemId] or 0
		if cnt > 0 then
			local spec = ShopConfig.getItem(itemId)
			if spec then
				table.insert(ownedList, { itemId = itemId, count = cnt, spec = spec })
			end
		end
	end

	local keyParts = { tostring(isBusy) }
	for _, entry in ownedList do
		table.insert(keyParts, `{entry.itemId}={entry.count}`)
	end
	local key = table.concat(keyParts, "|")
	if key == lastInvKey then
		return
	end
	lastInvKey = key

	clearGridChildren(invGrid)
	if #ownedList == 0 then
		invEmptyLabel.Visible = true
		return
	end

	invEmptyLabel.Visible = false
	for idx, entry in ownedList do
		local card = buildInventoryCard(entry.itemId, entry.count, entry.spec, isBusy, idx)
		card.Parent = invGrid
	end
end

--- Mounts ShopWindow lazily into LocalPlayer.PlayerGui.
function ShopWindow.mount(cbs: ShopCallbacks)
	callbacks = cbs
	if screenGui then
		return
	end

	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local gui = Instance.new("ScreenGui")
	gui.Name = "ShopWindowGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.DisplayOrder = 22
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false

	local bgDismiss = Instance.new("TextButton")
	bgDismiss.Name = "Backdrop"
	bgDismiss.Size = UDim2.fromScale(1, 1)
	bgDismiss.BackgroundColor3 = Color3.new(0, 0, 0)
	bgDismiss.BackgroundTransparency = 0.42
	bgDismiss.BorderSizePixel = 0
	bgDismiss.Text = ""
	bgDismiss.AutoButtonColor = false
	bgDismiss.Parent = gui
	bgDismiss.Activated:Connect(function()
		if callbacks then
			callbacks.onCloseRequested()
		end
	end)

	local win = Instance.new("CanvasGroup")
	win.Name = "ShopShell"
	win.AnchorPoint = Vector2.new(0.5, 0.5)
	win.Position = UDim2.fromScale(0.5, 0.5)
	win.Size = UDim2.new(0.88, 0, 0.86, 0)
	win.BackgroundColor3 = Theme.Colors.Background
	win.BorderSizePixel = 0
	win.GroupTransparency = 0
	win.ZIndex = 2
	win.Parent = gui

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(340, 380)
	sizeConstraint.MaxSize = Vector2.new(1060, 740)
	sizeConstraint.Parent = win

	local scale = Instance.new("UIScale")
	scale.Parent = win
	uiScale = scale

	Theme.addCorner(win, Theme.Radii.Large)
	Theme.addStroke(win, Theme.Colors.BorderLight, 1.5, 0.1)

	-- Top Header
	local topbar = Instance.new("Frame")
	topbar.Name = "Topbar"
	topbar.Size = UDim2.new(1, 0, 0, 56)
	topbar.BackgroundColor3 = Theme.Colors.Surface
	topbar.BorderSizePixel = 0
	topbar.Parent = win

	local accentLine = Instance.new("Frame")
	accentLine.Size = UDim2.new(1, 0, 0, 2)
	accentLine.BackgroundColor3 = Theme.Colors.AccentAmber
	accentLine.BorderSizePixel = 0
	accentLine.Parent = topbar

	local iconBadge = Instance.new("Frame")
	iconBadge.Size = UDim2.fromOffset(32, 32)
	iconBadge.Position = UDim2.fromOffset(14, 12)
	iconBadge.BackgroundColor3 = Theme.Colors.WarningBg
	iconBadge.BorderSizePixel = 0
	Theme.addCorner(iconBadge, Theme.Radii.Small)
	Theme.addStroke(iconBadge, Theme.Colors.AccentAmber, 1, 0.2)
	iconBadge.Parent = topbar

	local sIcon = AutoIcons.create("Coin", 20, Theme.Colors.AccentAmber)
	sIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	sIcon.Position = UDim2.fromScale(0.5, 0.5)
	sIcon.Parent = iconBadge

	local titleLbl = Instance.new("TextLabel")
	titleLbl.BackgroundTransparency = 1
	titleLbl.Position = UDim2.fromOffset(56, 8)
	titleLbl.Size = UDim2.fromOffset(220, 20)
	titleLbl.Font = Theme.Fonts.Bold
	titleLbl.Text = "ЧАЙНАЯ ЛАВКА"
	titleLbl.TextColor3 = Theme.Colors.TextPrimary
	titleLbl.TextSize = 15
	titleLbl.TextXAlignment = Enum.TextXAlignment.Left
	titleLbl.Parent = topbar

	local subLbl = Instance.new("TextLabel")
	subLbl.BackgroundTransparency = 1
	subLbl.Position = UDim2.fromOffset(56, 28)
	subLbl.Size = UDim2.fromOffset(230, 16)
	subLbl.Font = Theme.Fonts.Regular
	subLbl.Text = "У шлагбаума КПП · завоз каждые 2ч 13м"
	subLbl.TextColor3 = Theme.Colors.TextMuted
	subLbl.TextSize = 11
	subLbl.TextXAlignment = Enum.TextXAlignment.Left
	subLbl.Parent = topbar

	local tabRow = Instance.new("Frame")
	tabRow.BackgroundTransparency = 1
	tabRow.AnchorPoint = Vector2.new(0.5, 0.5)
	tabRow.Position = UDim2.new(0.5, 24, 0.5, 1)
	tabRow.Size = UDim2.fromOffset(320, 34)
	tabRow.Parent = topbar

	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.Padding = UDim.new(0, 8)
	tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabLayout.Parent = tabRow

	local mTabBtn = UiWidgets.createButton({
		name = "TabMarket",
		text = "Прилавок",
		size = UDim2.fromOffset(130, 34),
		textSize = 12,
		layoutOrder = 1,
	})
	mTabBtn.button.Activated:Connect(function()
		activeTab = "Market"
		applyTabSelection()
		if lastCachedSnapshot then
			ShopWindow.render(lastCachedSnapshot, lastCachedShopState, lastCachedBusy)
		end
	end)
	mTabBtn.button.Parent = tabRow
	tabMarketBtn = mTabBtn

	local iTabBtn = UiWidgets.createButton({
		name = "TabInventory",
		text = "Мой инвентарь",
		size = UDim2.fromOffset(176, 34),
		textSize = 12,
		layoutOrder = 2,
	})
	iTabBtn.button.Activated:Connect(function()
		activeTab = "Inventory"
		applyTabSelection()
		if lastCachedSnapshot then
			ShopWindow.render(lastCachedSnapshot, lastCachedShopState, lastCachedBusy)
		end
	end)
	iTabBtn.button.Parent = tabRow
	tabInvBtn = iTabBtn

	local rightUtility = Instance.new("Frame")
	rightUtility.BackgroundTransparency = 1
	rightUtility.AnchorPoint = Vector2.new(1, 0.5)
	rightUtility.Position = UDim2.new(1, -14, 0.5, 1)
	rightUtility.Size = UDim2.fromOffset(230, 34)
	rightUtility.Parent = topbar

	local rUtilLayout = Instance.new("UIListLayout")
	rUtilLayout.FillDirection = Enum.FillDirection.Horizontal
	rUtilLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	rUtilLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	rUtilLayout.Padding = UDim.new(0, 8)
	rUtilLayout.Parent = rightUtility

	local balChip = Instance.new("Frame")
	balChip.AutomaticSize = Enum.AutomaticSize.X
	balChip.Size = UDim2.fromOffset(0, 30)
	balChip.BackgroundColor3 = Theme.Colors.SurfaceElevated
	balChip.BorderSizePixel = 0
	balChip.LayoutOrder = 1
	Theme.addCorner(balChip, Theme.Radii.Small)
	Theme.addStroke(balChip, Theme.Colors.AccentAmber, 1, 0.25)
	Theme.addPadding(balChip, 2, 10)
	balChip.Parent = rightUtility

	local balLbl = Instance.new("TextLabel")
	balLbl.BackgroundTransparency = 1
	balLbl.AutomaticSize = Enum.AutomaticSize.X
	balLbl.Size = UDim2.fromScale(0, 1)
	balLbl.Font = Theme.Fonts.Bold
	balLbl.Text = "0 ₽"
	balLbl.TextColor3 = Theme.Colors.AccentAmber
	balLbl.TextSize = 12
	balLbl.Parent = balChip
	balanceChipLabel = balLbl

	local closeBtn = UiWidgets.createButton({
		name = "CloseButton",
		text = "Закрыть",
		size = UDim2.fromOffset(88, 30),
		bgColor = Theme.Colors.DangerBg,
		textColor = Theme.Colors.Danger,
		borderColor = Theme.Colors.Danger,
		textSize = 12,
		layoutOrder = 2,
	})
	closeBtn.button.Activated:Connect(function()
		if callbacks then
			callbacks.onCloseRequested()
		end
	end)
	closeBtn.button.Parent = rightUtility

	-- Inline status banner
	local sBanner = Instance.new("Frame")
	sBanner.BackgroundColor3 = Theme.Colors.InfoBg
	sBanner.BorderSizePixel = 0
	sBanner.Position = UDim2.new(0, 16, 0, 62)
	sBanner.Size = UDim2.new(1, -32, 0, 28)
	sBanner.Visible = false
	sBanner.ZIndex = 10
	Theme.addCorner(sBanner, Theme.Radii.Small)
	Theme.addStroke(sBanner, Theme.Colors.Info, 1, 0.2)
	Theme.addPadding(sBanner, 2, 12)
	sBanner.Parent = win

	local sBannerLbl = Instance.new("TextLabel")
	sBannerLbl.BackgroundTransparency = 1
	sBannerLbl.Size = UDim2.fromScale(1, 1)
	sBannerLbl.Font = Theme.Fonts.SemiBold
	sBannerLbl.TextSize = 12
	sBannerLbl.TextXAlignment = Enum.TextXAlignment.Left
	sBannerLbl.Parent = sBanner
	statusBanner = sBanner
	statusBannerLabel = sBannerLbl

	local contentHost = Instance.new("Frame")
	contentHost.Name = "ContentHost"
	contentHost.BackgroundTransparency = 1
	contentHost.Position = UDim2.fromOffset(0, 60)
	contentHost.Size = UDim2.new(1, 0, 1, -60)
	contentHost.Parent = win

	local function createScrollPage(name: string): ScrollingFrame
		local sc = Instance.new("ScrollingFrame")
		sc.Name = name
		sc.BackgroundTransparency = 1
		sc.BorderSizePixel = 0
		sc.Size = UDim2.fromScale(1, 1)
		sc.CanvasSize = UDim2.fromOffset(0, 0)
		sc.AutomaticCanvasSize = Enum.AutomaticSize.Y
		sc.ScrollBarThickness = 6
		sc.ScrollBarImageColor3 = Theme.Colors.BorderLight
		Theme.addPadding(sc, 16, 18)

		local lay = Instance.new("UIListLayout")
		lay.FillDirection = Enum.FillDirection.Vertical
		lay.Padding = UDim.new(0, 12)
		lay.SortOrder = Enum.SortOrder.LayoutOrder
		lay.Parent = sc

		sc.Parent = contentHost
		return sc
	end

	-- === TAB 1: MARKET ===
	local mScroll = createScrollPage("MarketPage")
	marketPage = mScroll

	local timerCard, timerBody = UiWidgets.createSectionCard(
		"RestockInfoCard",
		"Завоз товаров в Чайную лавку",
		1,
		nil,
		"Turbo",
		Theme.Colors.AccentAmber
	)
	timerCard.Parent = mScroll

	local tLbl = Instance.new("TextLabel")
	tLbl.BackgroundTransparency = 1
	tLbl.AutomaticSize = Enum.AutomaticSize.Y
	tLbl.Size = UDim2.new(1, 0, 0, 22)
	tLbl.Font = Theme.Fonts.Bold
	tLbl.Text = "Новый завоз через: 02:13:00"
	tLbl.TextColor3 = Theme.Colors.AccentAmber
	tLbl.TextSize = 14
	tLbl.TextWrapped = true
	tLbl.TextXAlignment = Enum.TextXAlignment.Left
	tLbl.Parent = timerBody
	restockTimerLabel = tLbl

	local tNote = Instance.new("TextLabel")
	tNote.BackgroundTransparency = 1
	tNote.AutomaticSize = Enum.AutomaticSize.Y
	tNote.Size = UDim2.new(1, 0, 0, 18)
	tNote.Font = Theme.Fonts.Regular
	tNote.Text = "Все покупки сохраняются в инвентарь и работают в любом месте. Если товар раскуплен, он пропадает для всех в лобби."
	tNote.TextColor3 = Theme.Colors.TextSecondary
	tNote.TextSize = 12
	tNote.TextWrapped = true
	tNote.TextXAlignment = Enum.TextXAlignment.Left
	tNote.Parent = timerBody

	local offersCard, offersBody = UiWidgets.createSectionCard(
		"MarketOffersCard",
		"Текущий прилавок",
		2,
		nil,
		"Coin",
		Theme.Colors.Success
	)
	offersCard.Parent = mScroll

	local mEmpty = Instance.new("TextLabel")
	mEmpty.BackgroundTransparency = 1
	mEmpty.Size = UDim2.new(1, 0, 0, 28)
	mEmpty.Font = Theme.Fonts.SemiBold
	mEmpty.Text = "Загрузка ассортимента..."
	mEmpty.TextColor3 = Theme.Colors.TextMuted
	mEmpty.TextSize = 13
	mEmpty.TextXAlignment = Enum.TextXAlignment.Left
	mEmpty.Visible = false
	mEmpty.LayoutOrder = 1
	mEmpty.Parent = offersBody
	marketEmptyLabel = mEmpty

	local mGrid = Instance.new("Frame")
	mGrid.BackgroundTransparency = 1
	mGrid.AutomaticSize = Enum.AutomaticSize.Y
	mGrid.Size = UDim2.new(1, 0, 0, 0)
	mGrid.LayoutOrder = 2
	mGrid.Parent = offersBody
	marketGrid = mGrid

	local mGridLay = Instance.new("UIGridLayout")
	mGridLay.CellSize = UDim2.fromOffset(390, 146)
	mGridLay.CellPadding = UDim2.fromOffset(10, 10)
	mGridLay.SortOrder = Enum.SortOrder.LayoutOrder
	mGridLay.Parent = mGrid
	marketGridLayout = mGridLay

	-- === TAB 2: INVENTORY ===
	local iScroll = createScrollPage("InventoryPage")
	invPage = iScroll

	local activeCard, activeBody = UiWidgets.createSectionCard(
		"ActiveShopBuffsCard",
		"Активные чайные баффы",
		1,
		nil,
		"Turbo",
		Theme.Colors.Info
	)
	activeCard.Parent = iScroll

	local abLbl = Instance.new("TextLabel")
	abLbl.BackgroundTransparency = 1
	abLbl.AutomaticSize = Enum.AutomaticSize.Y
	abLbl.Size = UDim2.new(1, 0, 0, 20)
	abLbl.Font = Theme.Fonts.SemiBold
	abLbl.Text = "Сейчас чайные баффы не активны."
	abLbl.TextColor3 = Theme.Colors.TextSecondary
	abLbl.TextSize = 12
	abLbl.TextWrapped = true
	abLbl.TextXAlignment = Enum.TextXAlignment.Left
	abLbl.Parent = activeBody
	activeBuffsSummaryLabel = abLbl

	local ownedCard, ownedBody = UiWidgets.createSectionCard(
		"OwnedShopItemsCard",
		"Купленные баффы и билеты",
		2,
		nil,
		"Garage",
		Theme.Colors.AccentAmber
	)
	ownedCard.Parent = iScroll

	local iEmpty = Instance.new("TextLabel")
	iEmpty.BackgroundTransparency = 1
	iEmpty.Size = UDim2.new(1, 0, 0, 28)
	iEmpty.Font = Theme.Fonts.SemiBold
	iEmpty.Text = "В инвентаре пока пусто — купите чай или билет во вкладке «Прилавок»."
	iEmpty.TextColor3 = Theme.Colors.TextMuted
	iEmpty.TextSize = 12
	iEmpty.TextXAlignment = Enum.TextXAlignment.Left
	iEmpty.Visible = false
	iEmpty.LayoutOrder = 1
	iEmpty.Parent = ownedBody
	invEmptyLabel = iEmpty

	local iGrid = Instance.new("Frame")
	iGrid.BackgroundTransparency = 1
	iGrid.AutomaticSize = Enum.AutomaticSize.Y
	iGrid.Size = UDim2.new(1, 0, 0, 0)
	iGrid.LayoutOrder = 2
	iGrid.Parent = ownedBody
	invGrid = iGrid

	local iGridLay = Instance.new("UIGridLayout")
	iGridLay.CellSize = UDim2.fromOffset(390, 142)
	iGridLay.CellPadding = UDim2.fromOffset(10, 10)
	iGridLay.SortOrder = Enum.SortOrder.LayoutOrder
	iGridLay.Parent = iGrid
	invGridLayout = iGridLay

	gui.Parent = playerGui
	screenGui = gui
	backdrop = bgDismiss
	windowGroup = win

	applyTabSelection()
	if unbindViewport then
		unbindViewport()
	end
	unbindViewport = Theme.bindViewportChanged(updateResponsiveLayout)
end

--- Updates ShopWindow UI from profile snapshot & server-shared shop state.
function ShopWindow.render(snapshot: ProfileSnapshot, shopState: ShopStateSnapshot?, isBusy: boolean)
	lastCachedSnapshot = snapshot
	if shopState then
		lastCachedShopState = shopState
		if shopState.serverNow then
			serverClockOffset = shopState.serverNow - os.time()
		end
	end
	lastCachedBusy = isBusy

	if not screenGui then
		return
	end
	if balanceChipLabel then
		balanceChipLabel.Text = Theme.formatCurrency(snapshot.balance)
	end

	applyTabSelection()
	updateTimersOnly()
	renderMarketTab(snapshot, lastCachedShopState, isBusy)
	renderInventoryTab(snapshot, isBusy)
end

--- Lightweight 1s timer update for restock countdown and active shop buffs.
function ShopWindow.tickTimers()
	if not isVisibleState then
		return
	end
	updateTimersOnly()
end

function ShopWindow.open(tab: ShopTab?)
	if not screenGui or not windowGroup or not backdrop then
		return
	end
	if tab then
		activeTab = tab
	end
	lastMarketKey = ""
	lastInvKey = ""
	applyTabSelection()
	ShopWindow.clearStatusMessage()

	isVisibleState = true
	screenGui.Enabled = true
	backdrop.BackgroundTransparency = 1
	windowGroup.GroupTransparency = 1
	windowGroup.Position = UDim2.new(0.5, 0, 0.52, 0)

	TweenService:Create(backdrop, OPEN_TWEEN, { BackgroundTransparency = 0.42 }):Play()
	TweenService:Create(windowGroup, OPEN_TWEEN, {
		GroupTransparency = 0,
		Position = UDim2.fromScale(0.5, 0.5),
	}):Play()
end

function ShopWindow.close()
	if not isVisibleState or not screenGui or not windowGroup or not backdrop then
		return
	end
	isVisibleState = false

	TweenService:Create(backdrop, CLOSE_TWEEN, { BackgroundTransparency = 1 }):Play()
	local tw = TweenService:Create(windowGroup, CLOSE_TWEEN, {
		GroupTransparency = 1,
		Position = UDim2.new(0.5, 0, 0.52, 0),
	})
	tw.Completed:Connect(function()
		if not isVisibleState and screenGui then
			screenGui.Enabled = false
		end
	end)
	tw:Play()
end

function ShopWindow.isOpen(): boolean
	return isVisibleState
end

return ShopWindow
