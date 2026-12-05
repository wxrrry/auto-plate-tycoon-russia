--!strict
--[[
	LaptopWindow: Main Garage PC operating-system shell ("АВТОНОМЕР-ПРО").
	Provides the desktop-style window chrome, responsive navigation sidebar/tabs,
	live server balance & status header, inline loading/error banner, and hosts
	the 6 persistent sub-pages without recreating UI trees every frame.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)

local Theme = require(script.Parent.Parent:WaitForChild("Theme") :: ModuleScript)
local ComponentsFolder = script.Parent.Parent:WaitForChild("Components")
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

local NAV_ITEMS: { { id: PageId, title: string, shortTitle: string } } = {
	{ id = "Home", title = "Обзор", shortTitle = "Обзор" },
	{ id = "Roll", title = "Крутка", shortTitle = "Крутка" },
	{ id = "Automation", title = "Автоматизация", shortTitle = "Авто" },
	{ id = "Upgrades", title = "Улучшения", shortTitle = "Улучш." },
	{ id = "Collection", title = "Коллекция", shortTitle = "Каталог" },
	{ id = "Stats", title = "Статистика", shortTitle = "Отчёты" },
}

local OPEN_TWEEN = TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local CLOSE_TWEEN = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In)

local LaptopWindow = {}

local screenGui: ScreenGui? = nil
local backdrop: TextButton? = nil
local windowGroup: CanvasGroup? = nil
local uiScale: UIScale? = nil
local sidebarFrame: Frame? = nil
local sidebarDivider: Frame? = nil
local topTabBar: ScrollingFrame? = nil
local contentHost: Frame? = nil

local titleGarageLabel: TextLabel? = nil
local balanceChipLabel: TextLabel? = nil
local statusBanner: Frame? = nil
local statusBannerLabel: TextLabel? = nil
local loadingChip: Frame? = nil
local backHomeButton: UiWidgets.ButtonHandle? = nil
local closeButton: TextButton? = nil

local sidebarButtons: { [PageId]: UiWidgets.ButtonHandle } = {}
local tabButtons: { [PageId]: UiWidgets.ButtonHandle } = {}
local pages: { [PageId]: PageEntry } = {}

local currentPage: PageId = "Home"
local isVisibleState = false
local unbindViewport: (() -> ())? = nil
local onCloseRequested: (() -> ())? = nil

local function applyNavigationSelection()
	for _, item in NAV_ITEMS do
		local isSelected = (item.id == currentPage)
		local bg = if isSelected then Theme.Colors.Primary else Theme.Colors.SurfaceMuted
		local txt = if isSelected then Theme.Colors.TextPrimary else Theme.Colors.TextSecondary
		local border = if isSelected then Theme.Colors.Info else Theme.Colors.Border

		local sideBtn = sidebarButtons[item.id]
		if sideBtn then
			sideBtn.setStyle(item.title, bg, txt, border, true)
		end
		local topBtn = tabButtons[item.id]
		if topBtn then
			topBtn.setStyle(item.shortTitle, bg, txt, border, true)
		end
		local page = pages[item.id]
		if page then
			page.frame.Visible = isSelected
		end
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
		contentHost.Position = UDim2.fromOffset(0, 86)
		contentHost.Size = UDim2.new(1, 0, 1, -86)
		uiScale.Scale = if vp.X < 520 then 0.92 else 1.0
	else
		windowGroup.Size = UDim2.new(0.90, 0, 0.86, 0)
		contentHost.Position = UDim2.fromOffset(194, 48)
		contentHost.Size = UDim2.new(1, -194, 1, -48)
		uiScale.Scale = if vp.X < 1050 then 0.94 else 1.0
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

--- Registers a close callback invoked when the user presses Close or clicks the backdrop.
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

	Theme.addPadding(scroll, 14, 16)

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
	bg.BackgroundColor3 = Color3.fromRGB(8, 10, 14)
	bg.BackgroundTransparency = 0.35
	bg.BorderSizePixel = 0
	bg.Text = ""
	bg.AutoButtonColor = false
	bg.Modal = true
	bg.Parent = gui

	local win = Instance.new("CanvasGroup")
	win.Name = "LaptopWindow"
	win.AnchorPoint = Vector2.new(0.5, 0.5)
	win.Position = UDim2.fromScale(0.5, 0.5)
	win.Size = UDim2.new(0.90, 0, 0.86, 0)
	win.BackgroundColor3 = Theme.Colors.Background
	win.BorderSizePixel = 0
	win.GroupTransparency = 1
	win.Parent = bg

	local scale = Instance.new("UIScale")
	scale.Parent = win

	local constraints = Instance.new("UISizeConstraint")
	constraints.MinSize = Vector2.new(320, 420)
	constraints.MaxSize = Vector2.new(1040, 680)
	constraints.Parent = win

	Theme.addCorner(win, Theme.Radii.Large)
	Theme.addStroke(win, Theme.Colors.BorderLight, 1.5, 0.1)
	Theme.addShadow(win, 0.3)

	-- Top OS Titlebar
	local titleBar = Instance.new("Frame")
	titleBar.Name = "TitleBar"
	titleBar.BackgroundColor3 = Theme.Colors.Surface
	titleBar.BorderSizePixel = 0
	titleBar.Size = UDim2.new(1, 0, 0, 48)
	titleBar.Parent = win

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
	osBadge.Position = UDim2.fromOffset(14, 11)
	osBadge.Size = UDim2.fromOffset(32, 26)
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
	appTitle.Name = "AppTitle"
	appTitle.BackgroundTransparency = 1
	appTitle.Position = UDim2.fromOffset(54, 7)
	appTitle.Size = UDim2.new(0.45, -54, 0, 18)
	appTitle.Text = "АВТОНОМЕР-ПРО"
	appTitle.TextColor3 = Theme.Colors.TextPrimary
	appTitle.Font = Theme.Fonts.Bold
	appTitle.TextSize = 14
	appTitle.TextXAlignment = Enum.TextXAlignment.Left
	appTitle.TextTruncate = Enum.TextTruncate.AtEnd
	appTitle.Parent = titleBar

	local garageLbl = Instance.new("TextLabel")
	garageLbl.Name = "GarageInfo"
	garageLbl.BackgroundTransparency = 1
	garageLbl.Position = UDim2.fromOffset(54, 25)
	garageLbl.Size = UDim2.new(0.45, -54, 0, 14)
	garageLbl.Text = "ГСК «Автолюбитель» · Онлайн"
	garageLbl.TextColor3 = Theme.Colors.Success
	garageLbl.Font = Theme.Fonts.SemiBold
	garageLbl.TextSize = 10
	garageLbl.TextXAlignment = Enum.TextXAlignment.Left
	garageLbl.TextTruncate = Enum.TextTruncate.AtEnd
	garageLbl.Parent = titleBar

	local rightControls = Instance.new("Frame")
	rightControls.Name = "RightControls"
	rightControls.BackgroundTransparency = 1
	rightControls.AnchorPoint = Vector2.new(1, 0.5)
	rightControls.Position = UDim2.new(1, -12, 0.5, 0)
	rightControls.Size = UDim2.new(0.52, 0, 0, 30)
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
		size = UDim2.fromOffset(74, 28),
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

	local loadBadge, _ = UiWidgets.createBadge("LoadingBadge", "Синхр...", Theme.Colors.InfoBg, Theme.Colors.Info)
	loadBadge.LayoutOrder = 1
	loadBadge.Visible = false
	loadBadge.Parent = rightControls

	local balBadge, balLbl = UiWidgets.createBadge("BalanceChip", "0 ₽", Theme.Colors.SurfaceElevated, Theme.Colors.AccentAmber)
	balBadge.LayoutOrder = 2
	balLbl.TextSize = 13
	balBadge.Parent = rightControls

	local closeBtn = UiWidgets.createButton({
		name = "CloseButton",
		text = "X",
		size = UDim2.fromOffset(32, 28),
		bgColor = Theme.Colors.DangerBg,
		textColor = Theme.Colors.Danger,
		borderColor = Theme.Colors.Danger,
		textSize = 14,
		layoutOrder = 3,
	})
	closeBtn.button.Parent = rightControls
	closeBtn.button.Activated:Connect(function()
		if onCloseRequested then
			onCloseRequested()
		else
			LaptopWindow.close()
		end
	end)

	-- Desktop Sidebar
	local sidebar = Instance.new("Frame")
	sidebar.Name = "Sidebar"
	sidebar.BackgroundColor3 = Theme.Colors.SurfaceMuted
	sidebar.BorderSizePixel = 0
	sidebar.Position = UDim2.fromOffset(0, 48)
	sidebar.Size = UDim2.new(0, 194, 1, -48)
	sidebar.Parent = win

	Theme.addPadding(sidebar, 12, 10)

	local sideLayout = Instance.new("UIListLayout")
	sideLayout.FillDirection = Enum.FillDirection.Vertical
	sideLayout.SortOrder = Enum.SortOrder.LayoutOrder
	sideLayout.Padding = UDim.new(0, 6)
	sideLayout.Parent = sidebar

	local sideDivider = Instance.new("Frame")
	sideDivider.Name = "SidebarDivider"
	sideDivider.BackgroundColor3 = Theme.Colors.Border
	sideDivider.BorderSizePixel = 0
	sideDivider.Position = UDim2.fromOffset(193, 48)
	sideDivider.Size = UDim2.new(0, 1, 1, -48)
	sideDivider.Parent = win

	-- Mobile/Compact Horizontal Tab Bar
	local tabBar = Instance.new("ScrollingFrame")
	tabBar.Name = "MobileTabBar"
	tabBar.BackgroundColor3 = Theme.Colors.SurfaceMuted
	tabBar.BorderSizePixel = 0
	tabBar.Position = UDim2.fromOffset(0, 48)
	tabBar.Size = UDim2.new(1, 0, 0, 38)
	tabBar.CanvasSize = UDim2.fromOffset(0, 0)
	tabBar.AutomaticCanvasSize = Enum.AutomaticSize.X
	tabBar.ScrollBarThickness = 2
	tabBar.ScrollingDirection = Enum.ScrollingDirection.X
	tabBar.Visible = false
	tabBar.Parent = win

	Theme.addPadding(tabBar, 4, 8)
	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabLayout.Padding = UDim.new(0, 6)
	tabLayout.Parent = tabBar

	for idx, item in NAV_ITEMS do
		local sideBtn = UiWidgets.createButton({
			name = `Nav_{item.id}`,
			text = item.title,
			size = UDim2.new(1, 0, 0, 36),
			bgColor = Theme.Colors.SurfaceMuted,
			textColor = Theme.Colors.TextSecondary,
			textSize = 13,
			layoutOrder = idx,
		})
		sideBtn.button.Parent = sidebar
		sideBtn.button.Activated:Connect(function()
			LaptopWindow.setActivePage(item.id)
		end)
		sidebarButtons[item.id] = sideBtn

		local topBtn = UiWidgets.createButton({
			name = `Tab_{item.id}`,
			text = item.shortTitle,
			size = UDim2.fromOffset(82, 28),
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
	host.Position = UDim2.fromOffset(194, 48)
	host.Size = UDim2.new(1, -194, 1, -48)
	host.ClipsDescendants = true
	host.Parent = win

	-- Inline Status / Error Banner inside ContentHost bottom
	local banner = Instance.new("Frame")
	banner.Name = "InlineErrorBanner"
	banner.AnchorPoint = Vector2.new(0.5, 1)
	banner.Position = UDim2.new(0.5, 0, 1, -10)
	banner.Size = UDim2.new(1, -24, 0, 32)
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
	titleGarageLabel = garageLbl
	balanceChipLabel = balLbl
	statusBanner = banner
	statusBannerLabel = bannerLbl
	loadingChip = loadBadge
	closeButton = closeBtn.button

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

--- Updates the window header & all mounted pages with the latest server state.
function LaptopWindow.render(snapshot: ProfileSnapshot, autoRollActive: boolean, isBusy: boolean, garageNumberText: string?)
	if balanceChipLabel then
		balanceChipLabel.Text = Theme.formatCurrency(snapshot.balance)
	end
	if titleGarageLabel and garageNumberText then
		titleGarageLabel.Text = `Бокс № {garageNumberText} · Синхронизация активна`
	end
	if loadingChip then
		loadingChip.Visible = isBusy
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
		titleGarageLabel.Text = `Бокс № {garageNumberText} · Синхронизация активна`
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
