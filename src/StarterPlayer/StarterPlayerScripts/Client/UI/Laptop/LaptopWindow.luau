--!strict
--[[
	LaptopWindow: Main Garage PC App Shell ("АВТОНОМЕР-ПРО").
	Designed using App Shell hierarchy: clear top utility bar with breadcrumbs,
	persistent sidebar navigation with active accent bars & live status badges,
	compact mobile horizontal tabs, inline status feedback, and ConfirmModal host.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)

local Theme = require(script.Parent.Parent:WaitForChild("Theme") :: ModuleScript)
local ComponentsFolder = script.Parent.Parent:WaitForChild("Components")
local AutoIcons = require(ComponentsFolder:WaitForChild("AutoIcons") :: ModuleScript)
local UiWidgets = require(ComponentsFolder:WaitForChild("UiWidgets") :: ModuleScript)
local ConfirmModal = require(ComponentsFolder:WaitForChild("ConfirmModal") :: ModuleScript)

export type ProfileSnapshot = GameTypes.ProfileSnapshot

export type PageId = "Home" | "Roll" | "Automation" | "Upgrades" | "Collection" | "Stats"

export type PageEntry = {
	id: PageId,
	title: string,
	shortTitle: string,
	frame: ScrollingFrame,
	render: (snapshot: ProfileSnapshot, autoRollActive: boolean, isBusy: boolean) -> (),
}

local SIDEBAR_WIDTH = 216
local TITLEBAR_HEIGHT = 54

local NAV_ITEMS: { { id: PageId, code: string, iconKind: AutoIcons.IconKind, title: string, shortTitle: string } } = {
	{ id = "Home", code = "ГЛ", iconKind = "Garage", title = "Обзор гаража", shortTitle = "Обзор" },
	{ id = "Roll", code = "КР", iconKind = "Gauge", title = "Крутка номеров", shortTitle = "Крутка" },
	{ id = "Automation", code = "АВ", iconKind = "Turbo", title = "Автоматизация", shortTitle = "Авто" },
	{ id = "Upgrades", code = "УЛ", iconKind = "Wrench", title = "Улучшения", shortTitle = "Улучш." },
	{ id = "Collection", code = "КЛ", iconKind = "Plate", title = "Коллекция", shortTitle = "Каталог" },
	{ id = "Stats", code = "СТ", iconKind = "Stats", title = "Статистика", shortTitle = "Отчёты" },
}

local OPEN_TWEEN = TweenInfo.new(Theme.Motion.Standard, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local CLOSE_TWEEN = TweenInfo.new(Theme.Motion.Fast, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

local LaptopWindow = {}

local screenGui: ScreenGui? = nil
local backdrop: TextButton? = nil
local windowGroup: CanvasGroup? = nil
local uiScale: UIScale? = nil
local sidebarFrame: Frame? = nil
local sidebarDivider: Frame? = nil
local topTabBar: ScrollingFrame? = nil
local contentHost: Frame? = nil

local breadcrumbLabel: TextLabel? = nil
local titleGarageLabel: TextLabel? = nil
local balanceChipLabel: TextLabel? = nil
local autoStatusBadge: Frame? = nil
local autoStatusLabel: TextLabel? = nil
local statusBanner: Frame? = nil
local statusBannerLabel: TextLabel? = nil
local loadingChip: Frame? = nil
local backHomeButton: UiWidgets.ButtonHandle? = nil
local sidebarFooterLabel: TextLabel? = nil

local sidebarButtons: { [PageId]: UiWidgets.NavButtonHandle } = {}
local tabButtons: { [PageId]: UiWidgets.ButtonHandle } = {}
local pages: { [PageId]: PageEntry } = {}

local currentPage: PageId = "Home"
local isVisibleState = false
local unbindViewport: (() -> ())? = nil
local onCloseRequested: (() -> ())? = nil

local function getNavItemTitle(pageId: PageId): string
	for _, item in NAV_ITEMS do
		if item.id == pageId then
			return item.title
		end
	end
	return pageId
end

local function applyNavigationSelection()
	for _, item in NAV_ITEMS do
		local isSelected = (item.id == currentPage)
		local sideBtn = sidebarButtons[item.id]
		if sideBtn then
			sideBtn.setSelected(isSelected)
		end

		local topBtn = tabButtons[item.id]
		if topBtn then
			local bg = if isSelected then Theme.Colors.Primary else Theme.Colors.SurfaceMuted
			local txt = if isSelected then Theme.Colors.TextPrimary else Theme.Colors.TextSecondary
			local border = if isSelected then Theme.Colors.Info else Theme.Colors.Border
			topBtn.setStyle(item.shortTitle, bg, txt, border, true)
		end

		local page = pages[item.id]
		if page then
			page.frame.Visible = isSelected
		end
	end

	if breadcrumbLabel then
		breadcrumbLabel.Text = `АВТОНОМЕР-ПРО  /  {getNavItemTitle(currentPage)}`
	end

	if backHomeButton then
		backHomeButton.button.Visible = (currentPage ~= "Home")
	end
end

local function updateResponsiveLayout(vp: Vector2)
	if not windowGroup or not uiScale or not sidebarFrame or not topTabBar or not contentHost then
		return
	end

	local compactMode = vp.X < 760
	sidebarFrame.Visible = not compactMode
	if sidebarDivider then
		sidebarDivider.Visible = not compactMode
	end
	topTabBar.Visible = compactMode

	if compactMode then
		windowGroup.Size = UDim2.new(0.96, 0, 0.90, 0)
		contentHost.Position = UDim2.fromOffset(0, TITLEBAR_HEIGHT + 40)
		contentHost.Size = UDim2.new(1, 0, 1, -(TITLEBAR_HEIGHT + 40))
		uiScale.Scale = if vp.X < 520 then 0.92 else 1.0
	else
		windowGroup.Size = UDim2.new(0.92, 0, 0.88, 0)
		contentHost.Position = UDim2.fromOffset(SIDEBAR_WIDTH, TITLEBAR_HEIGHT)
		contentHost.Size = UDim2.new(1, -SIDEBAR_WIDTH, 1, -TITLEBAR_HEIGHT)
		uiScale.Scale = if vp.X < 1050 then 0.95 else 1.0
	end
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

--- Mounts a scrolling container for `pageId` inside the content host and registers its renderer.
function LaptopWindow.registerPage(
	pageId: PageId,
	renderFn: (snapshot: ProfileSnapshot, autoRollActive: boolean, isBusy: boolean) -> ()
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

	Theme.addPadding(scroll, 16, 18)

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 12)
	layout.Parent = scroll

	local title = pageId
	local shortTitle = pageId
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
	win.Size = UDim2.new(0.92, 0, 0.88, 0)
	win.BackgroundColor3 = Theme.Colors.Background
	win.BorderSizePixel = 0
	win.GroupTransparency = 1
	win.Parent = bg

	local scale = Instance.new("UIScale")
	scale.Parent = win

	local constraints = Instance.new("UISizeConstraint")
	constraints.MinSize = Vector2.new(320, 440)
	constraints.MaxSize = Vector2.new(1120, 720)
	constraints.Parent = win

	Theme.addCorner(win, Theme.Radii.Large)
	Theme.addStroke(win, Theme.Colors.BorderLight, 1.5, 0.15)
	Theme.addShadow(win, 0.28)

	-- Top OS Titlebar with metallic sheen and tricolor automotive accent strip
	local titleBar = Instance.new("Frame")
	titleBar.Name = "TitleBar"
	titleBar.BackgroundColor3 = Theme.Colors.Surface
	titleBar.BorderSizePixel = 0
	titleBar.Size = UDim2.new(1, 0, 0, TITLEBAR_HEIGHT)
	Theme.addMetallicGradient(titleBar, 90)
	titleBar.Parent = win

	local racingStripe = Instance.new("Frame")
	racingStripe.Name = "RacingAccentStrip"
	racingStripe.BackgroundTransparency = 1
	racingStripe.Size = UDim2.new(1, 0, 0, 2)
	racingStripe.Position = UDim2.new(0, 0, 0, 0)
	racingStripe.Parent = titleBar
	for i, col in { Color3.fromRGB(240, 244, 250), Theme.Colors.Primary, Color3.fromRGB(214, 52, 48) } do
		local seg = Instance.new("Frame")
		seg.BorderSizePixel = 0
		seg.BackgroundColor3 = col
		seg.Size = UDim2.new(1 / 3, 0, 1, 0)
		seg.Position = UDim2.fromScale((i - 1) / 3, 0)
		seg.Parent = racingStripe
	end

	local titleDivider = Instance.new("Frame")
	titleDivider.Name = "Divider"
	titleDivider.BackgroundColor3 = Theme.Colors.Border
	titleDivider.BorderSizePixel = 0
	titleDivider.Position = UDim2.new(0, 0, 1, -1)
	titleDivider.Size = UDim2.new(1, 0, 0, 1)
	titleDivider.Parent = titleBar

	local osBadge = Instance.new("Frame")
	osBadge.Name = "OsBadge"
	osBadge.BackgroundColor3 = Theme.Colors.Primary
	osBadge.BorderSizePixel = 0
	osBadge.Position = UDim2.fromOffset(14, 12)
	osBadge.Size = UDim2.fromOffset(36, 30)
	Theme.addCorner(osBadge, Theme.Radii.Small)
	osBadge.Parent = titleBar

	local osBadgeText = Instance.new("TextLabel")
	osBadgeText.BackgroundTransparency = 1
	osBadgeText.Size = UDim2.fromScale(1, 1)
	osBadgeText.Text = "ГСК"
	osBadgeText.TextColor3 = Theme.Colors.TextPrimary
	osBadgeText.Font = Theme.Fonts.Bold
	osBadgeText.TextSize = 11
	osBadgeText.Parent = osBadge

	local appTitle = Instance.new("TextLabel")
	appTitle.Name = "BreadcrumbTitle"
	appTitle.BackgroundTransparency = 1
	appTitle.Position = UDim2.fromOffset(60, 9)
	appTitle.Size = UDim2.new(0.48, -60, 0, 18)
	appTitle.Text = "АВТОНОМЕР-ПРО  /  Обзор гаража"
	appTitle.TextColor3 = Theme.Colors.TextPrimary
	appTitle.Font = Theme.Fonts.Bold
	appTitle.TextSize = 14
	appTitle.TextXAlignment = Enum.TextXAlignment.Left
	appTitle.TextTruncate = Enum.TextTruncate.AtEnd
	appTitle.Parent = titleBar

	local garageLbl = Instance.new("TextLabel")
	garageLbl.Name = "GarageInfo"
	garageLbl.BackgroundTransparency = 1
	garageLbl.Position = UDim2.fromOffset(60, 29)
	garageLbl.Size = UDim2.new(0.48, -60, 0, 14)
	garageLbl.Text = "ГСК «Автолюбитель» · Онлайн"
	garageLbl.TextColor3 = Theme.Colors.Success
	garageLbl.Font = Theme.Fonts.SemiBold
	garageLbl.TextSize = 11
	garageLbl.TextXAlignment = Enum.TextXAlignment.Left
	garageLbl.TextTruncate = Enum.TextTruncate.AtEnd
	garageLbl.Parent = titleBar

	local rightControls = Instance.new("Frame")
	rightControls.Name = "RightControls"
	rightControls.BackgroundTransparency = 1
	rightControls.AnchorPoint = Vector2.new(1, 0.5)
	rightControls.Position = UDim2.new(1, -14, 0.5, 0)
	rightControls.Size = UDim2.new(0.52, 0, 0, 34)
	rightControls.Parent = titleBar

	local rightLayout = Instance.new("UIListLayout")
	rightLayout.FillDirection = Enum.FillDirection.Horizontal
	rightLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	rightLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	rightLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rightLayout.Padding = UDim.new(0, 8)
	rightLayout.Parent = rightControls

	local backBtn = UiWidgets.createButton({
		name = "BackHomeButton",
		text = "< Назад",
		size = UDim2.fromOffset(78, 30),
		bgColor = Theme.Colors.SurfaceElevated,
		textColor = Theme.Colors.TextPrimary,
		borderColor = Theme.Colors.BorderLight,
		textSize = 11,
		layoutOrder = 0,
	})
	backBtn.button.Visible = false
	backBtn.button.Parent = rightControls
	backBtn.button.Activated:Connect(function()
		LaptopWindow.setActivePage("Home")
	end)
	backHomeButton = backBtn

	local autoBadge, autoLbl = UiWidgets.createBadge("AutoPilotChip", "АВТО: ВЫКЛ", Theme.Colors.SurfaceMuted, Theme.Colors.TextMuted)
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
		size = UDim2.fromOffset(34, 30),
		bgColor = Theme.Colors.DangerBg,
		textColor = Theme.Colors.Danger,
		borderColor = Theme.Colors.Danger,
		textSize = 14,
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

	-- Desktop Sidebar (structured navigation + footer card)
	local sidebar = Instance.new("Frame")
	sidebar.Name = "Sidebar"
	sidebar.BackgroundColor3 = Theme.Colors.SurfaceMuted
	sidebar.BorderSizePixel = 0
	sidebar.Position = UDim2.fromOffset(0, TITLEBAR_HEIGHT)
	sidebar.Size = UDim2.new(0, SIDEBAR_WIDTH, 1, -TITLEBAR_HEIGHT)
	sidebar.Parent = win

	local navContainer = Instance.new("Frame")
	navContainer.Name = "NavList"
	navContainer.BackgroundTransparency = 1
	navContainer.Size = UDim2.new(1, 0, 1, -86)
	navContainer.Parent = sidebar

	Theme.addPadding(navContainer, 14, 12)

	local sideLayout = Instance.new("UIListLayout")
	sideLayout.FillDirection = Enum.FillDirection.Vertical
	sideLayout.SortOrder = Enum.SortOrder.LayoutOrder
	sideLayout.Padding = UDim.new(0, 6)
	sideLayout.Parent = navContainer

	local navHeader = Instance.new("TextLabel")
	navHeader.Name = "NavSectionHeader"
	navHeader.BackgroundTransparency = 1
	navHeader.Size = UDim2.new(1, 0, 0, 16)
	navHeader.Text = "РАЗДЕЛЫ ПРОГРАММЫ"
	navHeader.TextColor3 = Theme.Colors.TextMuted
	navHeader.Font = Theme.Fonts.Bold
	navHeader.TextSize = 10
	navHeader.TextXAlignment = Enum.TextXAlignment.Left
	navHeader.LayoutOrder = 0
	navHeader.Parent = navContainer

	local footerCard = Instance.new("Frame")
	footerCard.Name = "SidebarFooter"
	footerCard.AnchorPoint = Vector2.new(0, 1)
	footerCard.Position = UDim2.new(0, 12, 1, -12)
	footerCard.Size = UDim2.new(1, -24, 0, 68)
	footerCard.BackgroundColor3 = Theme.Colors.Surface
	footerCard.BorderSizePixel = 0
	Theme.addCorner(footerCard, Theme.Radii.Small)
	Theme.addStroke(footerCard, Theme.Colors.Border, 1, 0.25)
	Theme.addPadding(footerCard, 8, 10)
	footerCard.Parent = sidebar

	local footLbl = Instance.new("TextLabel")
	footLbl.Name = "FooterStatus"
	footLbl.BackgroundTransparency = 1
	footLbl.Size = UDim2.fromScale(1, 1)
	footLbl.Text = "Сервер: авторизован\nЗакрыть окно: [Tab] или X"
	footLbl.TextColor3 = Theme.Colors.TextMuted
	footLbl.Font = Theme.Fonts.SemiBold
	footLbl.TextSize = 10
	footLbl.TextWrapped = true
	footLbl.TextXAlignment = Enum.TextXAlignment.Left
	footLbl.TextYAlignment = Enum.TextYAlignment.Center
	footLbl.Parent = footerCard
	sidebarFooterLabel = footLbl

	-- Vertical sidebar divider lives directly on win so it never collides with UIListLayout
	local sideDivider = Instance.new("Frame")
	sideDivider.Name = "SidebarDivider"
	sideDivider.BackgroundColor3 = Theme.Colors.Border
	sideDivider.BorderSizePixel = 0
	sideDivider.Position = UDim2.fromOffset(SIDEBAR_WIDTH - 1, TITLEBAR_HEIGHT)
	sideDivider.Size = UDim2.new(0, 1, 1, -TITLEBAR_HEIGHT)
	sideDivider.Parent = win

	-- Mobile/Compact Horizontal Tab Bar
	local tabBar = Instance.new("ScrollingFrame")
	tabBar.Name = "MobileTabBar"
	tabBar.BackgroundColor3 = Theme.Colors.SurfaceMuted
	tabBar.BorderSizePixel = 0
	tabBar.Position = UDim2.fromOffset(0, TITLEBAR_HEIGHT)
	tabBar.Size = UDim2.new(1, 0, 0, 40)
	tabBar.CanvasSize = UDim2.fromOffset(0, 0)
	tabBar.AutomaticCanvasSize = Enum.AutomaticSize.X
	tabBar.ScrollBarThickness = 2
	tabBar.ScrollingDirection = Enum.ScrollingDirection.X
	tabBar.Visible = false
	tabBar.Parent = win

	Theme.addPadding(tabBar, 5, 10)
	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabLayout.Padding = UDim.new(0, 6)
	tabLayout.Parent = tabBar

	for idx, item in NAV_ITEMS do
		local sideBtn = UiWidgets.createNavButton({
			name = `Nav_{item.id}`,
			code = item.code,
			iconKind = item.iconKind,
			title = item.title,
			layoutOrder = idx,
			onClick = function()
				LaptopWindow.setActivePage(item.id)
			end,
		})
		sideBtn.button.Parent = navContainer
		sidebarButtons[item.id] = sideBtn

		local topBtn = UiWidgets.createButton({
			name = `Tab_{item.id}`,
			text = item.shortTitle,
			size = UDim2.fromOffset(82, 30),
			bgColor = Theme.Colors.SurfaceMuted,
			textColor = Theme.Colors.TextSecondary,
			textSize = 11,
			layoutOrder = idx,
		})
		topBtn.button.Parent = tabBar
		topBtn.button.Activated:Connect(function()
			LaptopWindow.setActivePage(item.id)
		end)
		tabButtons[item.id] = topBtn
	end

	-- Content Host
	local host = Instance.new("Frame")
	host.Name = "ContentHost"
	host.BackgroundTransparency = 1
	host.Position = UDim2.fromOffset(SIDEBAR_WIDTH, TITLEBAR_HEIGHT)
	host.Size = UDim2.new(1, -SIDEBAR_WIDTH, 1, -TITLEBAR_HEIGHT)
	host.ClipsDescendants = true
	host.Parent = win

	-- Inline Status / Error Banner inside ContentHost bottom
	local banner = Instance.new("Frame")
	banner.Name = "InlineErrorBanner"
	banner.AnchorPoint = Vector2.new(0.5, 1)
	banner.Position = UDim2.new(0.5, 0, 1, -12)
	banner.Size = UDim2.new(1, -28, 0, 36)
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

	ConfirmModal.mount(win)

	gui.Parent = playerGui

	screenGui = gui
	backdrop = bg
	windowGroup = win
	uiScale = scale
	sidebarFrame = sidebar
	sidebarDivider = sideDivider
	topTabBar = tabBar
	contentHost = host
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

--- Updates the window header, sidebar live badges, and all mounted pages from server state.
function LaptopWindow.render(snapshot: ProfileSnapshot, autoRollActive: boolean, isBusy: boolean, garageNumberText: string?)
	if balanceChipLabel then
		balanceChipLabel.Text = Theme.formatCurrency(snapshot.balance)
	end
	if titleGarageLabel and garageNumberText then
		titleGarageLabel.Text = `Бокс № {garageNumberText} · Синхронизация с сервером активна`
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

	local colNav = sidebarButtons.Collection
	if colNav then
		colNav.setBadge(tostring(#snapshot.plates), Theme.Colors.InfoBg, Theme.Colors.Info)
	end
	local autoNav = sidebarButtons.Automation
	if autoNav then
		if autoRollActive then
			autoNav.setBadge("ВКЛ", Theme.Colors.SuccessBg, Theme.Colors.Success)
		else
			autoNav.setBadge(nil)
		end
	end
	if sidebarFooterLabel then
		local boxTxt = garageNumberText or "—"
		sidebarFooterLabel.Text = `Бокс № {boxTxt} · Всего круток: {Theme.formatNumber(snapshot.stats.totalRolled)}\nЗакрыть: [Tab] или кнопка X`
	end

	for _, entry in pages do
		entry.render(snapshot, autoRollActive, isBusy)
	end
end

--- Opens the Laptop OS window with a smooth reveal animation.
function LaptopWindow.open(garageNumberText: string?)
	if not screenGui then
		LaptopWindow.mount()
	end
	if isVisibleState or not screenGui or not windowGroup then
		return
	end
	isVisibleState = true

	if titleGarageLabel and garageNumberText then
		titleGarageLabel.Text = `Бокс № {garageNumberText} · Синхронизация с сервером активна`
	end

	screenGui.Enabled = true
	windowGroup.GroupTransparency = 1
	windowGroup.Position = UDim2.new(0.5, 0, 0.52, 0)
	local tween = TweenService:Create(windowGroup, OPEN_TWEEN, {
		GroupTransparency = 0,
		Position = UDim2.fromScale(0.5, 0.5),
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

	local capturedGui = screenGui
	local tween = TweenService:Create(windowGroup, CLOSE_TWEEN, {
		GroupTransparency = 1,
		Position = UDim2.new(0.5, 0, 0.52, 0),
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
