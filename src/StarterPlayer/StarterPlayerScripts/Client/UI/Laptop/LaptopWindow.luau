--!strict
--[[
	LaptopWindow: Main Garage PC App Shell ("АВТОНОМЕР-ПРО") in ГСК-Тюнинг style.
	Unified 4-tab header navigation (Выпуск, Коллекция, Прокачка, Отчёты) with
	UiIcons, shared bottom FarActionBar when > 22 studs from PC, TopBar-safe
	mobile landscape geometry, and ConfirmModal host.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ConfigFolder = Shared:WaitForChild("Config")
local TypesFolder = Shared:WaitForChild("Types")

local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local UpgradeConfig = require(ConfigFolder:WaitForChild("UpgradeConfig") :: ModuleScript)

local Theme = require(script.Parent.Parent:WaitForChild("Theme") :: ModuleScript)
local ComponentsFolder = script.Parent.Parent:WaitForChild("Components")
local ConfirmModal = require(ComponentsFolder:WaitForChild("ConfirmModal") :: ModuleScript)
local FarActionBar = require(ComponentsFolder:WaitForChild("FarActionBar") :: ModuleScript)
local UiIcons = require(ComponentsFolder:WaitForChild("UiIcons") :: ModuleScript)
local UiWidgets = require(ComponentsFolder:WaitForChild("UiWidgets") :: ModuleScript)

export type ProfileSnapshot = GameTypes.ProfileSnapshot

export type PageId = "Roll" | "Collection" | "Upgrades" | "Stats"

export type PageEntry = {
	id: PageId,
	title: string,
	shortTitle: string,
	frame: ScrollingFrame,
	render: (
		snapshot: ProfileSnapshot,
		autoRollActive: boolean,
		isBusy: boolean,
		isNearComputer: boolean,
		garageNumber: string?
	) -> (),
}

type TabVisualHandle = {
	buttonHandle: UiWidgets.ButtonHandle,
	badgeFrame: Frame,
	badgeLabel: TextLabel,
	item: { id: PageId, uiIconKey: string, title: string, shortTitle: string },
}

local TITLEBAR_HEIGHT_DESKTOP = 54
local TITLEBAR_HEIGHT_COMPACT = 48
local TABBAR_HEIGHT = 52

local NAV_ITEMS: { { id: PageId, uiIconKey: string, title: string, shortTitle: string } } = {
	{ id = "Roll", uiIconKey = "icon_roll_press", title = "Выпуск номеров", shortTitle = "Выпуск" },
	{ id = "Collection", uiIconKey = "icon_garage_box", title = "Коллекция", shortTitle = "Коллекция" },
	{ id = "Upgrades", uiIconKey = "icon_upgrade_wrench", title = "Прокачка и авто", shortTitle = "Прокачка" },
	{ id = "Stats", uiIconKey = "icon_stats_chart", title = "Отчёты и кодекс", shortTitle = "Отчёты" },
}

local OPEN_TWEEN = TweenInfo.new(Theme.Motion.Standard, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local CLOSE_TWEEN = TweenInfo.new(Theme.Motion.Fast, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

local LaptopWindow = {}

local screenGui: ScreenGui? = nil
local backdrop: TextButton? = nil
local windowGroup: CanvasGroup? = nil
local sizeConstraint: UISizeConstraint? = nil
local uiScale: UIScale? = nil
local titleBarFrame: Frame? = nil
local headerTabBar: ScrollingFrame? = nil
local headerTabLayout: UIListLayout? = nil
local headerTabPadding: UIPadding? = nil
local contentHost: Frame? = nil
local farBarDock: Frame? = nil
local farActionBar: FarActionBar.FarActionBarHandle? = nil

local breadcrumbLabel: TextLabel? = nil
local titleGarageLabel: TextLabel? = nil
local balanceChipLabel: TextLabel? = nil
local autoStatusBadge: Frame? = nil
local autoStatusLabel: TextLabel? = nil
local statusBanner: Frame? = nil
local statusBannerLabel: TextLabel? = nil
local loadingChip: Frame? = nil

local tabVisuals: { [PageId]: TabVisualHandle } = {}
local pages: { [PageId]: PageEntry } = {}

local currentPage: PageId = "Roll"
local isVisibleState = false
local cachedNearComputer = true
local cachedBusy = false
local cachedGarageNumber: string? = nil
local lastViewport = Vector2.new(1280, 720)
local restPosition = UDim2.fromScale(0.5, 0.5)
local activeTitleHeight = TITLEBAR_HEIGHT_DESKTOP

local unbindViewport: (() -> ())? = nil
local onCloseRequested: (() -> ())? = nil
local onTeleportRequested: (() -> ())? = nil
local registeredModalOverlays: { GuiObject } = {}
local pageVisibilityListeners: { [PageId]: { (visible: boolean) -> () } } = {}

local function getNavItemTitle(pageId: PageId): string
	for _, item in NAV_ITEMS do
		if item.id == pageId then
			return item.title
		end
	end
	return pageId
end

local function computeHasAffordableUpgrade(snapshot: ProfileSnapshot): boolean
	for _, upgradeId in UpgradeConfig.UPGRADE_ORDER do
		local status = UpgradeConfig.getStatusForProfile(snapshot :: any, upgradeId)
		if status and not status.isMaxLevel and status.isUnlocked and status.nextCost ~= nil then
			if snapshot.balance >= status.nextCost then
				return true
			end
		end
	end
	return false
end

local function updateContentHostGeometry()
	if not contentHost or not headerTabBar then
		return
	end
	local topOffset = activeTitleHeight + TABBAR_HEIGHT
	local showFar = (not cachedNearComputer) and (currentPage ~= "Stats")
	if farBarDock then
		farBarDock.Visible = showFar
	end
	if farActionBar then
		farActionBar.setVisible(showFar)
	end

	local bottomReserve = 0
	if showFar and farBarDock then
		local measuredH = farBarDock.AbsoluteSize.Y
		bottomReserve = math.max(72, measuredH + 12)
	end

	headerTabBar.Position = UDim2.fromOffset(0, activeTitleHeight)
	contentHost.Position = UDim2.fromOffset(0, topOffset)
	contentHost.Size = UDim2.new(1, 0, 1, -(topOffset + bottomReserve))
end

local function applyNavigationSelection()
	for _, item in NAV_ITEMS do
		local isSelected = (item.id == currentPage)
		local tabVis = tabVisuals[item.id]
		if tabVis then
			local bg = if isSelected then Theme.Colors.Primary else Theme.Colors.SurfaceElevated
			local txt = if isSelected then Theme.Colors.TextPrimary else Theme.Colors.TextSecondary
			local border = if isSelected then Theme.Colors.PrimaryAccent else Theme.Colors.Border
			tabVis.buttonHandle.setStyle(item.shortTitle, bg, txt, border, true)
		end

		local page = pages[item.id]
		if page then
			page.frame.Visible = isSelected
		end
		local listeners = pageVisibilityListeners[item.id]
		if listeners then
			local activeAndOpen = isSelected and isVisibleState
			for _, cb in listeners do
				cb(activeAndOpen)
			end
		end
	end

	if breadcrumbLabel then
		breadcrumbLabel.Text = `АВТОНОМЕР-ПРО  /  {getNavItemTitle(currentPage)}`
	end

	updateContentHostGeometry()
end

local function updateResponsiveLayout(vp: Vector2)
	lastViewport = vp
	if not windowGroup or not uiScale or not sizeConstraint or not titleBarFrame or not headerTabBar then
		return
	end

	local topLeftInset, bottomRightInset = GuiService:GetGuiInset()
	local safeTop = math.max(topLeftInset.Y, if vp.Y < 540 then 44 else 38)
	local safeBottom = math.max(bottomRightInset.Y, if vp.Y < 540 then 6 else 12)
	local availableW = math.max(300, vp.X - 16)
	local availableH = math.max(260, vp.Y - safeTop - safeBottom)

	local isLandscapeCompact = vp.Y < 520 or vp.X < 760
	activeTitleHeight = if isLandscapeCompact then TITLEBAR_HEIGHT_COMPACT else TITLEBAR_HEIGHT_DESKTOP
	titleBarFrame.Size = UDim2.new(1, 0, 0, activeTitleHeight)

	uiScale.Scale = 1.0
	sizeConstraint.MinSize = Vector2.new(300, 260)
	sizeConstraint.MaxSize = Vector2.new(1120, 740)

	local targetW = math.clamp(math.floor(vp.X * (if isLandscapeCompact then 0.97 else 0.92)), 300, math.min(1120, availableW))
	local targetH = math.clamp(math.floor(availableH * (if isLandscapeCompact then 0.98 else 0.92)), 260, math.min(740, availableH))

	windowGroup.Size = UDim2.fromOffset(targetW, targetH)
	local centerY = math.floor(safeTop + availableH * 0.5)
	restPosition = UDim2.new(0.5, 0, 0, centerY)
	if isVisibleState then
		windowGroup.Position = restPosition
	end

	-- Fit all 4 tabs visibly across desktop and narrow phones without pushing tab 4 off-screen
	local compactTabs = targetW < 560
	if headerTabLayout and headerTabPadding then
		local hPad = if compactTabs then 8 else 10
		local gap = if compactTabs then 6 else 8
		headerTabPadding.PaddingLeft = UDim.new(0, hPad)
		headerTabPadding.PaddingRight = UDim.new(0, hPad)
		headerTabLayout.Padding = UDim.new(0, gap)
	end
	local tabOverhead = if compactTabs then 34 else 44
	local tabWidth = math.clamp(math.floor((targetW - tabOverhead) / 4), 108, 240)
	local tabTextSize = if tabWidth < 130 then 11 else 12
	for _, item in NAV_ITEMS do
		local tabVis = tabVisuals[item.id]
		if tabVis then
			tabVis.buttonHandle.button.Size = UDim2.fromOffset(tabWidth, 44)
			local lbl = tabVis.buttonHandle.button:FindFirstChild("Label", true)
			if lbl and lbl:IsA("TextLabel") then
				lbl.TextSize = tabTextSize
			end
		end
	end

	if autoStatusBadge then
		autoStatusBadge.Visible = targetW >= 540
	end

	updateContentHostGeometry()
end

--- Switches the active program tab inside the Laptop window.
function LaptopWindow.setActivePage(pageId: PageId)
	currentPage = pageId
	applyNavigationSelection()
end

--- Returns the currently selected PageId.
function LaptopWindow.getActivePage(): PageId
	return currentPage
end

--- Registers a close callback invoked when the user presses Close.
function LaptopWindow.setOnCloseRequested(cb: () -> ())
	onCloseRequested = cb
end

--- Registers a teleport callback invoked by the shared FarActionBar.
function LaptopWindow.setOnTeleportRequested(cb: () -> ())
	onTeleportRequested = cb
end

--- Registers a modal overlay GuiObject to be automatically hidden when LaptopWindow closes.
function LaptopWindow.registerModalOverlay(overlay: GuiObject)
	if not table.find(registeredModalOverlays, overlay) then
		table.insert(registeredModalOverlays, overlay)
	end
end

--- Subscribes to effective visibility changes (open window AND active tab) for `pageId`.
function LaptopWindow.onPageVisibilityChanged(pageId: PageId, cb: (visible: boolean) -> ())
	local list = pageVisibilityListeners[pageId]
	if not list then
		list = {}
		pageVisibilityListeners[pageId] = list
	end
	table.insert(list, cb)
end

--- Mounts a scrolling container for `pageId` inside the content host and registers its renderer.
function LaptopWindow.registerPage(
	pageId: PageId,
	renderFn: (
		snapshot: ProfileSnapshot,
		autoRollActive: boolean,
		isBusy: boolean,
		isNearComputer: boolean,
		garageNumber: string?
	) -> ()
): ScrollingFrame
	if not contentHost then
		LaptopWindow.mount()
	end
	local host = contentHost :: Frame

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = `Page_{pageId}`
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.ScrollBarThickness = 6
	scroll.ScrollBarImageColor3 = Theme.Colors.BorderLight
	scroll.Visible = (pageId == currentPage)
	scroll.Parent = host

	Theme.addPadding(scroll, 12, 14)

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 12)
	layout.Parent = scroll

	local title = pageId :: string
	local shortTitle = pageId :: string
	for _, item in NAV_ITEMS do
		if item.id == pageId then
			title = item.title
			shortTitle = item.shortTitle
			break
		end
	end

	pages[pageId] = {
		id = pageId,
		title = title,
		shortTitle = shortTitle,
		frame = scroll,
		render = renderFn,
	}

	return scroll
end

--- Builds the persistent Laptop ScreenGui inside LocalPlayer.PlayerGui.
function LaptopWindow.mount()
	if screenGui then
		return
	end

	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local gui = Instance.new("ScreenGui")
	gui.Name = "LaptopGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 20
	gui.Enabled = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local bg = Instance.new("TextButton")
	bg.Name = "ModalBackdrop"
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(6, 9, 14)
	bg.BackgroundTransparency = 0.28
	bg.BorderSizePixel = 0
	bg.Text = ""
	bg.AutoButtonColor = false
	bg.Modal = true
	bg.Parent = gui

	local win = Instance.new("CanvasGroup")
	win.Name = "LaptopWindow"
	win.AnchorPoint = Vector2.new(0.5, 0.5)
	win.Position = UDim2.fromScale(0.5, 0.5)
	win.Size = UDim2.fromOffset(960, 640)
	win.BackgroundColor3 = Theme.Colors.Background
	win.BorderSizePixel = 0
	win.GroupTransparency = 1
	win.Parent = bg

	local scale = Instance.new("UIScale")
	scale.Parent = win

	local constraints = Instance.new("UISizeConstraint")
	constraints.MinSize = Vector2.new(300, 260)
	constraints.MaxSize = Vector2.new(1120, 740)
	constraints.Parent = win

	Theme.addCorner(win, Theme.Radii.Large)
	Theme.addStroke(win, Theme.Colors.BorderLight, 2, 0.15)
	Theme.addShadow(win, 0.28)

	-- Top OS Titlebar with ГСК-Тюнинг blueprint grid & tricolor strip
	local titleBar = Instance.new("Frame")
	titleBar.Name = "TitleBar"
	titleBar.BackgroundColor3 = Theme.Colors.Surface
	titleBar.BorderSizePixel = 0
	titleBar.Size = UDim2.new(1, 0, 0, TITLEBAR_HEIGHT_DESKTOP)
	titleBar.ClipsDescendants = true
	Theme.addMetallicGradient(titleBar, 90)
	Theme.addBlueprintGrid(titleBar)
	titleBar.Parent = win

	local racingStripe = Instance.new("Frame")
	racingStripe.Name = "RacingAccentStrip"
	racingStripe.BackgroundTransparency = 1
	racingStripe.Size = UDim2.new(1, 0, 0, 2)
	racingStripe.Position = UDim2.new(0, 0, 0, 0)
	racingStripe.ZIndex = 2
	racingStripe.Parent = titleBar
	for i, col in { Color3.fromRGB(240, 244, 250), Theme.Colors.PrimaryAccent, Color3.fromRGB(214, 52, 48) } do
		local seg = Instance.new("Frame")
		seg.BorderSizePixel = 0
		seg.BackgroundColor3 = col
		seg.Size = UDim2.new(1 / 3, 0, 1, 0)
		seg.Position = UDim2.fromScale((i - 1) / 3, 0)
		seg.ZIndex = 2
		seg.Parent = racingStripe
	end

	local titleDivider = Instance.new("Frame")
	titleDivider.Name = "Divider"
	titleDivider.BackgroundColor3 = Theme.Colors.Border
	titleDivider.BorderSizePixel = 0
	titleDivider.Position = UDim2.new(0, 0, 1, -1)
	titleDivider.Size = UDim2.new(1, 0, 0, 1)
	titleDivider.ZIndex = 2
	titleDivider.Parent = titleBar

	local osBadge = Instance.new("Frame")
	osBadge.Name = "OsBadge"
	osBadge.BackgroundColor3 = Theme.Colors.Primary
	osBadge.BorderSizePixel = 0
	osBadge.AnchorPoint = Vector2.new(0, 0.5)
	osBadge.Position = UDim2.new(0, 12, 0.5, 1)
	osBadge.Size = UDim2.fromOffset(36, 28)
	osBadge.ZIndex = 2
	Theme.addCorner(osBadge, Theme.Radii.Small)
	osBadge.Parent = titleBar

	local osBadgeText = Instance.new("TextLabel")
	osBadgeText.BackgroundTransparency = 1
	osBadgeText.Size = UDim2.fromScale(1, 1)
	osBadgeText.Text = "ГСК"
	osBadgeText.TextColor3 = Theme.Colors.TextPrimary
	osBadgeText.Font = Theme.Fonts.Bold
	osBadgeText.TextSize = 11
	osBadgeText.ZIndex = 2
	osBadgeText.Parent = osBadge

	local appTitle = Instance.new("TextLabel")
	appTitle.Name = "BreadcrumbTitle"
	appTitle.BackgroundTransparency = 1
	appTitle.Position = UDim2.fromOffset(56, 7)
	appTitle.Size = UDim2.new(0.46, -56, 0, 18)
	appTitle.Text = "АВТОНОМЕР-ПРО  /  Выпуск номеров"
	appTitle.TextColor3 = Theme.Colors.TextPrimary
	appTitle.Font = Theme.Fonts.Bold
	appTitle.TextSize = 13
	appTitle.TextXAlignment = Enum.TextXAlignment.Left
	appTitle.TextTruncate = Enum.TextTruncate.AtEnd
	appTitle.ZIndex = 2
	appTitle.Parent = titleBar

	local garageLbl = Instance.new("TextLabel")
	garageLbl.Name = "GarageInfo"
	garageLbl.BackgroundTransparency = 1
	garageLbl.Position = UDim2.fromOffset(56, 25)
	garageLbl.Size = UDim2.new(0.46, -56, 0, 14)
	garageLbl.Text = "ГСК «Автолюбитель» · Онлайн"
	garageLbl.TextColor3 = Theme.Colors.Success
	garageLbl.Font = Theme.Fonts.SemiBold
	garageLbl.TextSize = 11
	garageLbl.TextXAlignment = Enum.TextXAlignment.Left
	garageLbl.TextTruncate = Enum.TextTruncate.AtEnd
	garageLbl.ZIndex = 2
	garageLbl.Parent = titleBar

	local rightControls = Instance.new("Frame")
	rightControls.Name = "RightControls"
	rightControls.BackgroundTransparency = 1
	rightControls.AnchorPoint = Vector2.new(1, 0.5)
	rightControls.Position = UDim2.new(1, -10, 0.5, 1)
	rightControls.Size = UDim2.new(0.54, 0, 0, 44)
	rightControls.ZIndex = 2
	rightControls.Parent = titleBar

	local rightLayout = Instance.new("UIListLayout")
	rightLayout.FillDirection = Enum.FillDirection.Horizontal
	rightLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	rightLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	rightLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rightLayout.Padding = UDim.new(0, 6)
	rightLayout.Parent = rightControls

	local autoBadge, autoLbl = UiWidgets.createBadge("AutoPilotChip", "АВТО: СТОП", Theme.Colors.SurfaceMuted, Theme.Colors.TextMuted)
	autoBadge.LayoutOrder = 1
	autoBadge.Parent = rightControls
	autoStatusBadge = autoBadge
	autoStatusLabel = autoLbl

	local loadBadge, _ = UiWidgets.createBadge("LoadingBadge", "Синхр...", Theme.Colors.InfoBg, Theme.Colors.Info)
	loadBadge.LayoutOrder = 2
	loadBadge.Visible = false
	loadBadge.Parent = rightControls

	local balBadge, balLbl = UiWidgets.createBadge("BalanceChip", "0 ₽", Theme.Colors.SurfaceElevated, Theme.Colors.AccentAmber)
	balBadge.LayoutOrder = 3
	balLbl.TextSize = 13
	balBadge.Parent = rightControls

	local closeBtn = UiWidgets.createButton({
		name = "CloseButton",
		text = "X",
		size = UDim2.fromOffset(44, 44),
		bgColor = Theme.Colors.DangerBg,
		textColor = Theme.Colors.Danger,
		borderColor = Theme.Colors.Danger,
		textSize = 15,
		layoutOrder = 4,
	})
	closeBtn.button.Parent = rightControls
	closeBtn.button.Activated:Connect(function()
		if onCloseRequested then
			onCloseRequested()
		else
			LaptopWindow.close()
		end
	end)

	-- Unified 4-Tab Header Navigation Bar (directly below TitleBar)
	local tabBar = Instance.new("ScrollingFrame")
	tabBar.Name = "HeaderTabBar"
	tabBar.BackgroundColor3 = Theme.Colors.SurfaceMuted
	tabBar.BorderSizePixel = 0
	tabBar.Position = UDim2.fromOffset(0, TITLEBAR_HEIGHT_DESKTOP)
	tabBar.Size = UDim2.new(1, 0, 0, TABBAR_HEIGHT)
	tabBar.CanvasSize = UDim2.fromOffset(0, 0)
	tabBar.AutomaticCanvasSize = Enum.AutomaticSize.X
	tabBar.ScrollBarThickness = 2
	tabBar.ScrollingDirection = Enum.ScrollingDirection.X
	tabBar.ZIndex = 3
	tabBar.Parent = win

	local tabPad = Theme.addPadding(tabBar, 4, 10)
	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabLayout.Padding = UDim.new(0, 8)
	tabLayout.Parent = tabBar
	headerTabLayout = tabLayout
	headerTabPadding = tabPad

	for idx, item in NAV_ITEMS do
		local tabBtn = UiWidgets.createButton({
			name = `Tab_{item.id}`,
			text = item.shortTitle,
			size = UDim2.fromOffset(168, 44),
			bgColor = Theme.Colors.SurfaceElevated,
			textColor = Theme.Colors.TextSecondary,
			borderColor = Theme.Colors.Border,
			textSize = 12,
			uiIconKey = item.uiIconKey,
			layoutOrder = idx,
		})
		tabBtn.button.Parent = tabBar

		-- Optional live badge pill anchored top-right inside tab button visual body
		local visualBody = tabBtn.button:FindFirstChild("VisualBody")
		local badgeContainerParent: Instance = if visualBody then visualBody else tabBtn.button
		local badgeFrame = Instance.new("Frame")
		badgeFrame.Name = "TabBadge"
		badgeFrame.AnchorPoint = Vector2.new(1, 0)
		badgeFrame.Position = UDim2.new(1, -4, 0, 3)
		badgeFrame.AutomaticSize = Enum.AutomaticSize.X
		badgeFrame.Size = UDim2.fromOffset(0, 15)
		badgeFrame.BackgroundColor3 = Theme.Colors.InfoBg
		badgeFrame.BorderSizePixel = 0
		badgeFrame.Visible = false
		badgeFrame.ZIndex = 6
		Theme.addCorner(badgeFrame, Theme.Radii.Pill)
		Theme.addPadding(badgeFrame, 1, 5)
		badgeFrame.Parent = badgeContainerParent

		local badgeLbl = Instance.new("TextLabel")
		badgeLbl.Name = "Text"
		badgeLbl.BackgroundTransparency = 1
		badgeLbl.AutomaticSize = Enum.AutomaticSize.X
		badgeLbl.Size = UDim2.fromScale(0, 1)
		badgeLbl.Text = ""
		badgeLbl.TextColor3 = Theme.Colors.Info
		badgeLbl.Font = Theme.Fonts.Bold
		badgeLbl.TextSize = 9
		badgeLbl.ZIndex = 6
		badgeLbl.Parent = badgeFrame

		tabBtn.button.Activated:Connect(function()
			LaptopWindow.setActivePage(item.id)
		end)

		tabVisuals[item.id] = {
			buttonHandle = tabBtn,
			badgeFrame = badgeFrame,
			badgeLabel = badgeLbl,
			item = item,
		}
	end

	-- Content Host
	local host = Instance.new("Frame")
	host.Name = "ContentHost"
	host.BackgroundTransparency = 1
	host.Position = UDim2.fromOffset(0, TITLEBAR_HEIGHT_DESKTOP + TABBAR_HEIGHT)
	host.Size = UDim2.new(1, 0, 1, -(TITLEBAR_HEIGHT_DESKTOP + TABBAR_HEIGHT))
	host.ClipsDescendants = true
	host.Parent = win

	-- Inline Status / Error Banner inside ContentHost bottom
	local banner = Instance.new("Frame")
	banner.Name = "InlineErrorBanner"
	banner.AnchorPoint = Vector2.new(0.5, 1)
	banner.Position = UDim2.new(0.5, 0, 1, -10)
	banner.Size = UDim2.new(1, -24, 0, 36)
	banner.BackgroundColor3 = Theme.Colors.DangerBg
	banner.BorderSizePixel = 0
	banner.Visible = false
	banner.ZIndex = 30
	Theme.addCorner(banner, Theme.Radii.Small)
	Theme.addStroke(banner, Theme.Colors.Danger, 1, 0.1)
	Theme.addPadding(banner, 4, 12)
	banner.Parent = host

	local bannerLbl = Instance.new("TextLabel")
	bannerLbl.Name = "BannerText"
	bannerLbl.BackgroundTransparency = 1
	bannerLbl.Size = UDim2.fromScale(1, 1)
	bannerLbl.Text = ""
	bannerLbl.TextColor3 = Theme.Colors.TextPrimary
	bannerLbl.Font = Theme.Fonts.SemiBold
	bannerLbl.TextSize = 12
	bannerLbl.TextXAlignment = Enum.TextXAlignment.Left
	bannerLbl.TextTruncate = Enum.TextTruncate.AtEnd
	bannerLbl.ZIndex = 31
	bannerLbl.Parent = banner

	-- Shared Bottom FarActionBar Dock (outside ScrollingFrame, visible when > 22 studs & page ~= "Stats")
	local dock = Instance.new("Frame")
	dock.Name = "FarActionBarDock"
	dock.AnchorPoint = Vector2.new(0.5, 1)
	dock.Position = UDim2.new(0.5, 0, 1, -8)
	dock.Size = UDim2.new(1, -24, 0, 0)
	dock.AutomaticSize = Enum.AutomaticSize.Y
	dock.BackgroundTransparency = 1
	dock.BorderSizePixel = 0
	dock.Visible = false
	dock.ZIndex = 15
	dock.Parent = win

	local sharedFarBar = FarActionBar.create({
		parent = dock,
		onTeleport = function()
			if onTeleportRequested then
				onTeleportRequested()
			end
		end,
	})
	dock:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		if dock.Visible then
			updateContentHostGeometry()
		end
	end)

	ConfirmModal.mount(win)

	gui.Parent = playerGui

	screenGui = gui
	backdrop = bg
	windowGroup = win
	sizeConstraint = constraints
	uiScale = scale
	titleBarFrame = titleBar
	headerTabBar = tabBar
	contentHost = host
	farBarDock = dock
	farActionBar = sharedFarBar
	breadcrumbLabel = appTitle
	titleGarageLabel = garageLbl
	balanceChipLabel = balLbl
	statusBanner = banner
	statusBannerLabel = bannerLbl
	loadingChip = loadBadge

	if unbindViewport then
		unbindViewport()
	end
	unbindViewport = Theme.bindViewportChanged(updateResponsiveLayout)
	applyNavigationSelection()
end

--- Shows an inline transient error/status message inside the Laptop OS window.
function LaptopWindow.showStatusMessage(message: string, isError: boolean?)
	if not statusBanner or not statusBannerLabel then
		return
	end
	statusBanner.BackgroundColor3 = if isError == false then Theme.Colors.SuccessBg else Theme.Colors.DangerBg
	local stroke = statusBanner:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = if isError == false then Theme.Colors.Success else Theme.Colors.Danger
	end
	statusBannerLabel.Text = message
	statusBanner.Visible = true

	local capturedText = message
	task.delay(3.5, function()
		if statusBanner and statusBannerLabel and statusBannerLabel.Text == capturedText then
			statusBanner.Visible = false
		end
	end)
end

--- Updates the window header, tab badges, shared FarActionBar, and all mounted pages from server state.
function LaptopWindow.render(
	snapshot: ProfileSnapshot,
	autoRollActive: boolean,
	isBusy: boolean,
	garageNumberText: string?,
	isNearComputer: boolean?
)
	cachedBusy = isBusy
	if garageNumberText ~= nil then
		cachedGarageNumber = garageNumberText
	end
	if isNearComputer ~= nil then
		cachedNearComputer = isNearComputer
	end

	if balanceChipLabel then
		balanceChipLabel.Text = Theme.formatCurrency(snapshot.balance)
	end
	if titleGarageLabel then
		local boxTxt = cachedGarageNumber or "—"
		local proxText = if cachedNearComputer then "У компьютера в боксе" else "Просмотр издалека"
		titleGarageLabel.Text = `Бокс №{boxTxt} · {proxText}`
		titleGarageLabel.TextColor3 = if cachedNearComputer then Theme.Colors.Success else Theme.Colors.AccentAmber
	end
	if loadingChip then
		loadingChip.Visible = isBusy
	end
	if autoStatusBadge and autoStatusLabel then
		if autoRollActive then
			autoStatusBadge.BackgroundColor3 = Theme.Colors.SuccessBg
			autoStatusLabel.Text = "АВТО: ВКЛ"
			autoStatusLabel.TextColor3 = Theme.Colors.Success
		else
			autoStatusBadge.BackgroundColor3 = Theme.Colors.SurfaceMuted
			autoStatusLabel.Text = "АВТО: СТОП"
			autoStatusLabel.TextColor3 = Theme.Colors.TextMuted
		end
	end

	local colVis = tabVisuals.Collection
	if colVis then
		colVis.badgeLabel.Text = tostring(#snapshot.plates)
		colVis.badgeFrame.BackgroundColor3 = Theme.Colors.InfoBg
		colVis.badgeLabel.TextColor3 = Theme.Colors.Info
		colVis.badgeFrame.Visible = true
	end

	local upgVis = tabVisuals.Upgrades
	if upgVis then
		if autoRollActive then
			upgVis.badgeLabel.Text = "АВТО"
			upgVis.badgeFrame.BackgroundColor3 = Theme.Colors.SuccessBg
			upgVis.badgeLabel.TextColor3 = Theme.Colors.Success
			upgVis.badgeFrame.Visible = true
		elseif computeHasAffordableUpgrade(snapshot) then
			upgVis.badgeLabel.Text = "!"
			upgVis.badgeFrame.BackgroundColor3 = Theme.Colors.WarningBg
			upgVis.badgeLabel.TextColor3 = Theme.Colors.AccentAmber
			upgVis.badgeFrame.Visible = true
		else
			upgVis.badgeFrame.Visible = false
		end
	end

	if farActionBar then
		farActionBar.setGarageNumber(cachedGarageNumber)
		farActionBar.setBusy(isBusy)
	end
	updateContentHostGeometry()

	for _, entry in pages do
		entry.render(snapshot, autoRollActive, isBusy, cachedNearComputer, cachedGarageNumber)
	end
end

--- Opens the Laptop OS window with a smooth reveal animation.
function LaptopWindow.open(garageNumberText: string?)
	if not screenGui then
		LaptopWindow.mount()
	end
	if garageNumberText then
		cachedGarageNumber = garageNumberText
	end
	if isVisibleState or not screenGui or not windowGroup then
		return
	end
	isVisibleState = true
	updateResponsiveLayout(lastViewport)

	if titleGarageLabel and cachedGarageNumber then
		local proxText = if cachedNearComputer then "У компьютера в боксе" else "Просмотр издалека"
		titleGarageLabel.Text = `Бокс №{cachedGarageNumber} · {proxText}`
	end

	screenGui.Enabled = true
	applyNavigationSelection()
	windowGroup.GroupTransparency = 1
	windowGroup.Position = UDim2.new(restPosition.X.Scale, restPosition.X.Offset, restPosition.Y.Scale, restPosition.Y.Offset + 14)
	local tween = TweenService:Create(windowGroup, OPEN_TWEEN, {
		GroupTransparency = 0,
		Position = restPosition,
	})
	tween:Play()
end

--- Closes the Laptop OS window cleanly.
function LaptopWindow.close()
	if not isVisibleState or not screenGui or not windowGroup then
		return
	end
	isVisibleState = false
	ConfirmModal.hide()
	for _, overlay in registeredModalOverlays do
		overlay.Visible = false
	end
	for _, listeners in pageVisibilityListeners do
		for _, cb in listeners do
			cb(false)
		end
	end

	local capturedGui = screenGui
	local tween = TweenService:Create(windowGroup, CLOSE_TWEEN, {
		GroupTransparency = 1,
		Position = UDim2.new(restPosition.X.Scale, restPosition.X.Offset, restPosition.Y.Scale, restPosition.Y.Offset + 14),
	})
	tween:Play()
	tween.Completed:Connect(function()
		if not isVisibleState and capturedGui then
			capturedGui.Enabled = false
		end
	end)
end

--- Returns whether the Laptop window is currently open.
function LaptopWindow.isOpen(): boolean
	return isVisibleState
end

return LaptopWindow
