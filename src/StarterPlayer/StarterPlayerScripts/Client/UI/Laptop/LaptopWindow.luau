--!strict
--[[
	LaptopWindow: Desktop Flat UI ("ГЕНЕРАТОР НОМЕРОВ") in modern Slate / Dark Gray style.
	Supports rendering directly onto the 3D garage MonitorScreen (SurfaceGui) during camera zoom
	as well as full-screen ScreenGui fallback/maximize mode.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local ConfigFolder = Shared:WaitForChild("Config")
local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local UpgradeConfig = require(ConfigFolder:WaitForChild("UpgradeConfig") :: ModuleScript)

local UIFolder = script.Parent.Parent
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)
local ComponentsFolder = UIFolder:WaitForChild("Components")
local AutoIcons = require(ComponentsFolder:WaitForChild("AutoIcons") :: ModuleScript)
local ConfirmModal = require(ComponentsFolder:WaitForChild("ConfirmModal") :: ModuleScript)
local FarActionBar = require(ComponentsFolder:WaitForChild("FarActionBar") :: ModuleScript)
local UiIcons = require(ComponentsFolder:WaitForChild("UiIcons") :: ModuleScript)
local UiWidgets = require(ComponentsFolder:WaitForChild("UiWidgets") :: ModuleScript)

export type ProfileSnapshot = GameTypes.ProfileSnapshot

export type PageId = "Roll" | "Collection" | "Vault" | "Upgrades" | "Leaderboard" | "Stats"

export type PageEntry = {
	id: PageId,
	frame: ScrollingFrame,
	render: (
		snapshot: ProfileSnapshot,
		autoRollActive: boolean,
		isBusy: boolean,
		isNearComputer: boolean?,
		garageNumber: string?
	) -> (),
}

type SidebarItemHandle = {
	button: TextButton,
	bgFrame: Frame,
	iconContainer: Frame,
	label: TextLabel,
	badgeFrame: Frame,
	badgeLabel: TextLabel,
	item: { id: PageId, iconKind: AutoIcons.IconKind, uiIconKey: string, title: string },
}

local TITLEBAR_HEIGHT = 54
local SIDEBAR_WIDTH_DESKTOP = 200
local SIDEBAR_WIDTH_COMPACT = 156
local CANVAS_WIDTH = 1120
local CANVAS_HEIGHT = 630

local NAV_ITEMS: { { id: PageId, iconKind: AutoIcons.IconKind, uiIconKey: string, title: string } } = {
	{ id = "Roll", iconKind = "Plate", uiIconKey = "icon_roll_press", title = "Крутка" },
	{ id = "Collection", iconKind = "Garage", uiIconKey = "icon_garage_box", title = "Гараж" },
	{ id = "Vault", iconKind = "Rack", uiIconKey = "icon_garage_box", title = "Коллекция" },
	{ id = "Upgrades", iconKind = "Wrench", uiIconKey = "icon_upgrade_wrench", title = "Улучшения" },
	{ id = "Leaderboard", iconKind = "Trophy", uiIconKey = "icon_stats_chart", title = "Топ" },
	{ id = "Stats", iconKind = "Info", uiIconKey = "icon_stats_chart", title = "Инфо" },
}

local OPEN_TWEEN = TweenInfo.new(0.20, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

local LaptopWindow = {}

local screenGui: ScreenGui? = nil
local surfaceGui: SurfaceGui? = nil
local backdrop: TextButton? = nil
local windowGroup: CanvasGroup? = nil
local sizeConstraint: UISizeConstraint? = nil
local uiScale: UIScale? = nil
local titleBarFrame: Frame? = nil
local sidebarFrame: Frame? = nil
local contentHost: Frame? = nil
local farBarDock: Frame? = nil
local farActionBar: FarActionBar.FarActionBarHandle? = nil

local balanceBadgeLabel: TextLabel? = nil
local statusBanner: Frame? = nil
local statusBannerLabel: TextLabel? = nil

local sidebarItems: { [PageId]: SidebarItemHandle } = {}
local pages: { [PageId]: PageEntry } = {}

local currentPage: PageId = "Roll"
local isVisibleState = false
local onMonitorState = false
local activeMonitorPart: BasePart? = nil
local cachedNearComputer = true
local cachedBusy = false
local cachedGarageNumber: string? = nil
local lastViewport = Vector2.new(1280, 720)
local activeSidebarWidth = SIDEBAR_WIDTH_DESKTOP

local unbindViewport: (() -> ())? = nil
local onCloseRequested: (() -> ())? = nil
local onTeleportRequested: (() -> ())? = nil
local onMaximizeToggleRequested: (() -> ())? = nil
local onAutoToggleRequested: (() -> ())? = nil
local registeredModalOverlays: { GuiObject } = {}
local pageVisibilityListeners: { [PageId]: { (visible: boolean) -> () } } = {}

local function setIdleMonitorGuiVisible(monitorPart: BasePart?, visible: boolean)
	if not monitorPart then
		return
	end
	local idle = monitorPart:FindFirstChild("IdleMonitorGui")
	if idle and idle:IsA("SurfaceGui") then
		idle.Enabled = visible
	else
		for _, ch in monitorPart:GetChildren() do
			if ch:IsA("SurfaceGui") and ch.Name ~= "MonitorOsGui" then
				ch.Enabled = visible
			end
		end
	end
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
	if not contentHost or not sidebarFrame then
		return
	end
	local showFar = (not cachedNearComputer) and (currentPage ~= "Stats") and (currentPage ~= "Leaderboard")
	if farBarDock then
		farBarDock.Visible = showFar
	end
	if farActionBar then
		farActionBar.setVisible(showFar)
	end

	local bottomReserve = 0
	if showFar and farBarDock then
		local measuredH = farBarDock.AbsoluteSize.Y
		bottomReserve = math.max(68, measuredH + 10)
	end

	sidebarFrame.Size = UDim2.new(0, activeSidebarWidth, 1, -TITLEBAR_HEIGHT)
	contentHost.Position = UDim2.fromOffset(activeSidebarWidth, TITLEBAR_HEIGHT)
	contentHost.Size = UDim2.new(1, -activeSidebarWidth, 1, -(TITLEBAR_HEIGHT + bottomReserve))
end

local function applyNavigationSelection()
	for _, item in NAV_ITEMS do
		local isSelected = (item.id == currentPage)
		local sb = sidebarItems[item.id]
		if sb then
			if isSelected then
				sb.bgFrame.BackgroundColor3 = Theme.Colors.Primary
				sb.label.TextColor3 = Theme.Colors.TextPrimary
			else
				sb.bgFrame.BackgroundColor3 = Theme.Colors.SurfaceMuted
				sb.label.TextColor3 = Theme.Colors.TextSecondary
			end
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

	updateContentHostGeometry()
end

local function applyTargetHostLayout()
	if not windowGroup or not backdrop or not screenGui or not surfaceGui then
		return
	end

	if onMonitorState and activeMonitorPart and activeMonitorPart.Parent then
		if windowGroup.Parent ~= surfaceGui then
			windowGroup.Parent = surfaceGui
		end
		windowGroup.AnchorPoint = Vector2.new(0, 0)
		windowGroup.Position = UDim2.fromScale(0, 0)
		windowGroup.Size = UDim2.fromScale(1, 1)
		if sizeConstraint then
			sizeConstraint.MaxSize = Vector2.new(CANVAS_WIDTH, CANVAS_HEIGHT)
		end
		activeSidebarWidth = SIDEBAR_WIDTH_DESKTOP
		surfaceGui.Adornee = activeMonitorPart
		surfaceGui.Enabled = isVisibleState
		screenGui.Enabled = false
		setIdleMonitorGuiVisible(activeMonitorPart, not isVisibleState)
	else
		if windowGroup.Parent ~= backdrop then
			windowGroup.Parent = backdrop
		end
		local vp = lastViewport
		local topLeftInset, bottomRightInset = GuiService:GetGuiInset()
		local safeTop = math.max(topLeftInset.Y, 36)
		local safeBottom = math.max(bottomRightInset.Y, 10)
		local availableW = math.max(300, vp.X - 20)
		local availableH = math.max(260, vp.Y - safeTop - safeBottom)
		local targetW = math.clamp(math.floor(vp.X * 0.94), 300, math.min(CANVAS_WIDTH, availableW))
		local targetH = math.clamp(math.floor(availableH * 0.94), 260, math.min(CANVAS_HEIGHT, availableH))
		if sizeConstraint then
			sizeConstraint.MaxSize = Vector2.new(CANVAS_WIDTH, CANVAS_HEIGHT)
		end
		windowGroup.AnchorPoint = Vector2.new(0.5, 0.5)
		windowGroup.Position = UDim2.new(0.5, 0, 0, math.floor(safeTop + availableH * 0.5))
		windowGroup.Size = UDim2.fromOffset(targetW, targetH)
		activeSidebarWidth = if targetW < 700 then SIDEBAR_WIDTH_COMPACT else SIDEBAR_WIDTH_DESKTOP

		surfaceGui.Enabled = false
		if activeMonitorPart then
			setIdleMonitorGuiVisible(activeMonitorPart, true)
		end
		screenGui.Enabled = isVisibleState
	end

	updateContentHostGeometry()
end

local function updateResponsiveLayout(vp: Vector2)
	lastViewport = vp
	applyTargetHostLayout()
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

--- Registers a close callback invoked when the user presses Close or Minimize.
function LaptopWindow.setOnCloseRequested(cb: () -> ())
	onCloseRequested = cb
end

--- Registers a teleport callback invoked by the shared FarActionBar.
function LaptopWindow.setOnTeleportRequested(cb: () -> ())
	onTeleportRequested = cb
end

--- Registers a callback when the user clicks the Maximize [ ] button in the titlebar.
function LaptopWindow.setOnMaximizeToggle(cb: () -> ())
	onMaximizeToggleRequested = cb
end

--- Registers an auto-roll toggle callback.
function LaptopWindow.setOnAutoToggleRequested(cb: () -> ())
	onAutoToggleRequested = cb
end

--- Registers a modal overlay GuiObject to be automatically hidden when LaptopWindow closes.
function LaptopWindow.registerModalOverlay(overlay: GuiObject)
	if not table.find(registeredModalOverlays, overlay) then
		table.insert(registeredModalOverlays, overlay)
	end
end

--- Subscribes to effective visibility changes (open window AND active tab) for `pageId`.
function LaptopWindow.onPageVisibilityChanged(pageId: PageId, cb: (visible: boolean) -> ())
	if not pageVisibilityListeners[pageId] then
		pageVisibilityListeners[pageId] = {}
	end
	table.insert(pageVisibilityListeners[pageId], cb)
end

--- Registers a page with its render callback and returns its ScrollingFrame container.
function LaptopWindow.registerPage(
	pageId: PageId,
	renderFn: (
		snapshot: ProfileSnapshot,
		autoRollActive: boolean,
		isBusy: boolean,
		isNearComputer: boolean?,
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

	Theme.addPadding(scroll, 14, 16)

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 12)
	layout.Parent = scroll

	pages[pageId] = {
		id = pageId,
		frame = scroll,
		render = renderFn,
	}

	return scroll
end

local function createTitleWindowButton(
	name: string,
	bgColor: Color3,
	layoutOrder: number,
	drawGlyph: (parent: Frame) -> ()
): TextButton
	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.Size = UDim2.fromOffset(36, 34)
	btn.BackgroundColor3 = bgColor
	btn.BorderSizePixel = 0
	btn.LayoutOrder = layoutOrder
	btn.ZIndex = 4
	Theme.addCorner(btn, UDim.new(0, 4))

	drawGlyph(btn)

	local rest = bgColor
	local hover = rest:Lerp(Color3.fromRGB(255, 255, 255), 0.14)
	btn.MouseEnter:Connect(function()
		btn.BackgroundColor3 = hover
	end)
	btn.MouseLeave:Connect(function()
		btn.BackgroundColor3 = rest
	end)

	return btn
end

--- Mounts the Desktop OS shell into PlayerGui (both SurfaceGui + ScreenGui fallback).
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
	bg.BackgroundTransparency = 0.28
	bg.BorderSizePixel = 0
	bg.Text = ""
	bg.AutoButtonColor = false
	bg.Modal = true
	bg.Parent = gui

	local sGui = Instance.new("SurfaceGui")
	sGui.Name = "MonitorOsGui"
	sGui.ResetOnSpawn = false
	sGui.Face = Enum.NormalId.Right
	sGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	sGui.CanvasSize = Vector2.new(CANVAS_WIDTH, CANVAS_HEIGHT)
	sGui.LightInfluence = 0
	sGui.AlwaysOnTop = false
	sGui.Active = true
	sGui.Enabled = false
	sGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	sGui.Parent = playerGui

	local win = Instance.new("CanvasGroup")
	win.Name = "LaptopWindow"
	win.AnchorPoint = Vector2.new(0, 0)
	win.Position = UDim2.fromScale(0, 0)
	win.Size = UDim2.fromScale(1, 1)
	win.BackgroundColor3 = Theme.Colors.Background
	win.BorderSizePixel = 0
	win.GroupTransparency = 1
	win.Parent = bg

	local scale = Instance.new("UIScale")
	scale.Parent = win

	local constraints = Instance.new("UISizeConstraint")
	constraints.MinSize = Vector2.new(300, 260)
	constraints.MaxSize = Vector2.new(CANVAS_WIDTH, CANVAS_HEIGHT)
	constraints.Parent = win

	Theme.addCorner(win, Theme.Radii.Small)
	Theme.addStroke(win, Theme.Colors.Border, 1.5, 0.1)

	-- 1. Desktop App TitleBar (Green balance badge left, centered "ГЕНЕРАТОР НОМЕРОВ", Windows controls right)
	local titleBar = Instance.new("Frame")
	titleBar.Name = "TitleBar"
	titleBar.BackgroundColor3 = Color3.fromRGB(22, 26, 33)
	titleBar.BorderSizePixel = 0
	titleBar.Size = UDim2.new(1, 0, 0, TITLEBAR_HEIGHT)
	titleBar.ZIndex = 3
	titleBar.Parent = win

	local titleDivider = Instance.new("Frame")
	titleDivider.Name = "Divider"
	titleDivider.BackgroundColor3 = Theme.Colors.Border
	titleDivider.BorderSizePixel = 0
	titleDivider.Position = UDim2.new(0, 0, 1, -1)
	titleDivider.Size = UDim2.new(1, 0, 0, 1)
	titleDivider.ZIndex = 4
	titleDivider.Parent = titleBar

	-- Left: Green rectangular balance badge ("800 ₽")
	local balBadge = Instance.new("Frame")
	balBadge.Name = "BalanceChip"
	balBadge.AnchorPoint = Vector2.new(0, 0.5)
	balBadge.Position = UDim2.new(0, 14, 0.5, 0)
	balBadge.AutomaticSize = Enum.AutomaticSize.X
	balBadge.Size = UDim2.fromOffset(0, 36)
	balBadge.BackgroundColor3 = Theme.Colors.Success
	balBadge.BorderSizePixel = 0
	balBadge.ZIndex = 4
	Theme.addCorner(balBadge, Theme.Radii.Small)
	Theme.addPadding(balBadge, 4, 14)
	balBadge.Parent = titleBar

	local balLbl = Instance.new("TextLabel")
	balLbl.Name = "Label"
	balLbl.BackgroundTransparency = 1
	balLbl.AutomaticSize = Enum.AutomaticSize.X
	balLbl.Size = UDim2.fromScale(0, 1)
	balLbl.Text = "0 ₽"
	balLbl.TextColor3 = Theme.Colors.TextPrimary
	balLbl.Font = Theme.Fonts.Bold
	balLbl.TextSize = 18
	balLbl.ZIndex = 5
	balLbl.Parent = balBadge

	-- Center: White Gotham Bold title "ГЕНЕРАТОР НОМЕРОВ"
	local centerTitle = Instance.new("TextLabel")
	centerTitle.Name = "ProgramTitle"
	centerTitle.BackgroundTransparency = 1
	centerTitle.AnchorPoint = Vector2.new(0.5, 0.5)
	centerTitle.Position = UDim2.fromScale(0.5, 0.5)
	centerTitle.Size = UDim2.new(0.46, 0, 1, 0)
	centerTitle.Text = "ГЕНЕРАТОР НОМЕРОВ"
	centerTitle.TextColor3 = Theme.Colors.TextPrimary
	centerTitle.Font = Enum.Font.GothamBold
	centerTitle.TextSize = 22
	centerTitle.TextTruncate = Enum.TextTruncate.AtEnd
	centerTitle.ZIndex = 4
	centerTitle.Parent = titleBar

	-- Right: Standard Windows Minimize (-), Maximize ([ ]), Close (Red X)
	local rightControls = Instance.new("Frame")
	rightControls.Name = "RightControls"
	rightControls.BackgroundTransparency = 1
	rightControls.AnchorPoint = Vector2.new(1, 0.5)
	rightControls.Position = UDim2.new(1, -12, 0.5, 0)
	rightControls.Size = UDim2.fromOffset(124, 36)
	rightControls.ZIndex = 4
	rightControls.Parent = titleBar

	local rightLayout = Instance.new("UIListLayout")
	rightLayout.FillDirection = Enum.FillDirection.Horizontal
	rightLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	rightLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	rightLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rightLayout.Padding = UDim.new(0, 6)
	rightLayout.Parent = rightControls

	local minBtn = createTitleWindowButton("MinimizeButton", Color3.fromRGB(50, 56, 68), 1, function(p: Frame)
		local dash = Instance.new("Frame")
		dash.AnchorPoint = Vector2.new(0.5, 0.5)
		dash.Position = UDim2.fromScale(0.5, 0.58)
		dash.Size = UDim2.fromOffset(14, 3)
		dash.BackgroundColor3 = Theme.Colors.TextPrimary
		dash.BorderSizePixel = 0
		dash.ZIndex = 5
		dash.Parent = p
	end)
	minBtn.Parent = rightControls
	minBtn.Activated:Connect(function()
		if onCloseRequested then
			onCloseRequested()
		else
			LaptopWindow.close()
		end
	end)

	local maxBtn = createTitleWindowButton("MaximizeButton", Color3.fromRGB(50, 56, 68), 2, function(p: Frame)
		local sq = Instance.new("Frame")
		sq.AnchorPoint = Vector2.new(0.5, 0.5)
		sq.Position = UDim2.fromScale(0.5, 0.5)
		sq.Size = UDim2.fromOffset(14, 13)
		sq.BackgroundTransparency = 1
		sq.ZIndex = 5
		Theme.addStroke(sq, Theme.Colors.TextPrimary, 2, 0)
		sq.Parent = p
	end)
	maxBtn.Parent = rightControls
	maxBtn.Activated:Connect(function()
		if onMaximizeToggleRequested then
			onMaximizeToggleRequested()
		else
			if onMonitorState then
				LaptopWindow.setDisplayMode(nil)
			elseif activeMonitorPart then
				LaptopWindow.setDisplayMode(activeMonitorPart)
			end
		end
	end)

	local closeBtn = createTitleWindowButton("CloseButton", Theme.Colors.Danger, 3, function(p: Frame)
		for _, angle in { 45, -45 } do
			local bar = Instance.new("Frame")
			bar.AnchorPoint = Vector2.new(0.5, 0.5)
			bar.Position = UDim2.fromScale(0.5, 0.5)
			bar.Size = UDim2.fromOffset(18, 3)
			bar.Rotation = angle
			bar.BackgroundColor3 = Theme.Colors.TextPrimary
			bar.BorderSizePixel = 0
			bar.ZIndex = 5
			Theme.addCorner(bar, Theme.Radii.Pill)
			bar.Parent = p
		end
	end)
	closeBtn.Parent = rightControls
	closeBtn.Activated:Connect(function()
		if onCloseRequested then
			onCloseRequested()
		else
			LaptopWindow.close()
		end
	end)

	-- 2. Left Vertical Sidebar (Dark gray; empty at bottom, no duplicated balance)
	local sidebar = Instance.new("Frame")
	sidebar.Name = "Sidebar"
	sidebar.BackgroundColor3 = Theme.Colors.SurfaceMuted
	sidebar.BorderSizePixel = 0
	sidebar.Position = UDim2.fromOffset(0, TITLEBAR_HEIGHT)
	sidebar.Size = UDim2.new(0, SIDEBAR_WIDTH_DESKTOP, 1, -TITLEBAR_HEIGHT)
	sidebar.ZIndex = 2
	sidebar.Parent = win

	local sideBorder = Instance.new("Frame")
	sideBorder.Name = "RightDivider"
	sideBorder.BackgroundColor3 = Theme.Colors.Border
	sideBorder.BorderSizePixel = 0
	sideBorder.AnchorPoint = Vector2.new(1, 0)
	sideBorder.Position = UDim2.fromScale(1, 0)
	sideBorder.Size = UDim2.new(0, 1, 1, 0)
	sideBorder.ZIndex = 3
	sideBorder.Parent = sidebar

	local sidePad = Theme.addPadding(sidebar, 14, 10)
	local _ = sidePad

	local sideList = Instance.new("Frame")
	sideList.Name = "NavList"
	sideList.BackgroundTransparency = 1
	sideList.Size = UDim2.new(1, 0, 1, 0)
	sideList.Parent = sidebar

	local sideLayout = Instance.new("UIListLayout")
	sideLayout.FillDirection = Enum.FillDirection.Vertical
	sideLayout.SortOrder = Enum.SortOrder.LayoutOrder
	sideLayout.Padding = UDim.new(0, 8)
	sideLayout.Parent = sideList

	for idx, item in NAV_ITEMS do
		local btn = Instance.new("TextButton")
		btn.Name = `Tab_{item.id}`
		btn.Text = ""
		btn.AutoButtonColor = false
		btn.BackgroundTransparency = 1
		btn.Size = UDim2.new(1, 0, 0, 54)
		btn.LayoutOrder = idx
		btn.ZIndex = 3
		btn.Parent = sideList

		local bgFrame = Instance.new("Frame")
		bgFrame.Name = "Bg"
		bgFrame.Size = UDim2.fromScale(1, 1)
		bgFrame.BackgroundColor3 = if item.id == currentPage then Theme.Colors.Primary else Theme.Colors.SurfaceMuted
		bgFrame.BorderSizePixel = 0
		bgFrame.ZIndex = 3
		Theme.addCorner(bgFrame, Theme.Radii.Medium)
		Theme.addPadding(bgFrame, 6, 12)
		bgFrame.Parent = btn

		local iconSlot = Instance.new("Frame")
		iconSlot.Name = "IconSlot"
		iconSlot.BackgroundTransparency = 1
		iconSlot.AnchorPoint = Vector2.new(0, 0.5)
		iconSlot.Position = UDim2.new(0, 0, 0.5, 0)
		iconSlot.Size = UDim2.fromOffset(30, 30)
		iconSlot.ZIndex = 4
		iconSlot.Parent = bgFrame

		local ico = AutoIcons.create(item.iconKind, 30, Theme.Colors.TextPrimary)
		ico.Size = UDim2.fromScale(1, 1)
		ico.ZIndex = 4
		ico.Parent = iconSlot

		local lbl = Instance.new("TextLabel")
		lbl.Name = "Label"
		lbl.BackgroundTransparency = 1
		lbl.Position = UDim2.fromOffset(38, 0)
		lbl.Size = UDim2.new(1, -58, 1, 0)
		lbl.Text = item.title
		lbl.TextColor3 = if item.id == currentPage then Theme.Colors.TextPrimary else Theme.Colors.TextSecondary
		lbl.Font = Theme.Fonts.Bold
		lbl.TextSize = 16
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.TextTruncate = Enum.TextTruncate.AtEnd
		lbl.ZIndex = 4
		lbl.Parent = bgFrame

		local badgeFrame = Instance.new("Frame")
		badgeFrame.Name = "TabBadge"
		badgeFrame.AnchorPoint = Vector2.new(1, 0.5)
		badgeFrame.Position = UDim2.new(1, 0, 0.5, 0)
		badgeFrame.AutomaticSize = Enum.AutomaticSize.X
		badgeFrame.Size = UDim2.fromOffset(0, 22)
		badgeFrame.BackgroundColor3 = Theme.Colors.SurfaceElevated
		badgeFrame.BorderSizePixel = 0
		badgeFrame.Visible = false
		badgeFrame.ZIndex = 5
		Theme.addCorner(badgeFrame, Theme.Radii.Pill)
		Theme.addPadding(badgeFrame, 2, 7)
		badgeFrame.Parent = bgFrame

		local badgeLbl = Instance.new("TextLabel")
		badgeLbl.Name = "Text"
		badgeLbl.BackgroundTransparency = 1
		badgeLbl.AutomaticSize = Enum.AutomaticSize.X
		badgeLbl.Size = UDim2.fromScale(0, 1)
		badgeLbl.Text = ""
		badgeLbl.TextColor3 = Theme.Colors.TextPrimary
		badgeLbl.Font = Theme.Fonts.Bold
		badgeLbl.TextSize = 12
		badgeLbl.ZIndex = 5
		badgeLbl.Parent = badgeFrame

		btn.MouseEnter:Connect(function()
			if currentPage ~= item.id then
				bgFrame.BackgroundColor3 = Theme.Colors.SurfaceElevated
			end
		end)
		btn.MouseLeave:Connect(function()
			if currentPage ~= item.id then
				bgFrame.BackgroundColor3 = Theme.Colors.SurfaceMuted
			end
		end)
		btn.Activated:Connect(function()
			LaptopWindow.setActivePage(item.id)
		end)

		sidebarItems[item.id] = {
			button = btn,
			bgFrame = bgFrame,
			iconContainer = iconSlot,
			label = lbl,
			badgeFrame = badgeFrame,
			badgeLabel = badgeLbl,
			item = item,
		}
	end

	-- 3. Right Content Host
	local host = Instance.new("Frame")
	host.Name = "ContentHost"
	host.BackgroundTransparency = 1
	host.Position = UDim2.fromOffset(SIDEBAR_WIDTH_DESKTOP, TITLEBAR_HEIGHT)
	host.Size = UDim2.new(1, -SIDEBAR_WIDTH_DESKTOP, 1, -TITLEBAR_HEIGHT)
	host.ClipsDescendants = true
	host.Parent = win

	-- Inline Status / Error Banner inside ContentHost bottom
	local banner = Instance.new("Frame")
	banner.Name = "InlineErrorBanner"
	banner.AnchorPoint = Vector2.new(0.5, 1)
	banner.Position = UDim2.new(0.5, 0, 1, -10)
	banner.Size = UDim2.new(1, -24, 0, 38)
	banner.BackgroundColor3 = Theme.Colors.DangerBg
	banner.BorderSizePixel = 0
	banner.Visible = false
	banner.ZIndex = 30
	Theme.addCorner(banner, Theme.Radii.Small)
	Theme.addStroke(banner, Theme.Colors.Danger, 1.5, 0.1)
	Theme.addPadding(banner, 4, 12)
	banner.Parent = host

	local bannerLbl = Instance.new("TextLabel")
	bannerLbl.BackgroundTransparency = 1
	bannerLbl.Size = UDim2.fromScale(1, 1)
	bannerLbl.Text = ""
	bannerLbl.TextColor3 = Theme.Colors.TextPrimary
	bannerLbl.Font = Theme.Fonts.Bold
	bannerLbl.TextSize = 14
	bannerLbl.TextTruncate = Enum.TextTruncate.AtEnd
	bannerLbl.ZIndex = 31
	bannerLbl.Parent = banner

	local farDock = Instance.new("Frame")
	farDock.Name = "FarActionBarDock"
	farDock.AnchorPoint = Vector2.new(1, 1)
	farDock.Position = UDim2.new(1, -14, 1, -10)
	farDock.Size = UDim2.new(1, -(SIDEBAR_WIDTH_DESKTOP + 28), 0, 56)
	farDock.BackgroundTransparency = 1
	farDock.ZIndex = 24
	farDock.Visible = false
	farDock.Parent = win

	local sharedFarBar = FarActionBar.create({
		parent = farDock,
		layoutOrder = 1,
		onTeleport = function()
			if onTeleportRequested then
				onTeleportRequested()
			end
		end,
	})

	ConfirmModal.mount(win)

	gui.Parent = playerGui

	screenGui = gui
	surfaceGui = sGui
	backdrop = bg
	windowGroup = win
	sizeConstraint = constraints
	uiScale = scale
	titleBarFrame = titleBar
	sidebarFrame = sidebar
	contentHost = host
	farBarDock = farDock
	farActionBar = sharedFarBar
	balanceBadgeLabel = balLbl
	statusBanner = banner
	statusBannerLabel = bannerLbl

	if unbindViewport then
		unbindViewport()
	end
	unbindViewport = Theme.bindViewportChanged(updateResponsiveLayout)
end

--- Displays an inline error or status message at the bottom of the active window.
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

--- Switches between 3D Monitor SurfaceGui (when `monitorScreen` is provided) and ScreenGui fallback.
function LaptopWindow.setDisplayMode(monitorScreen: BasePart?)
	if monitorScreen and monitorScreen.Parent then
		activeMonitorPart = monitorScreen
		onMonitorState = true
	else
		onMonitorState = false
	end
	applyTargetHostLayout()
end

function LaptopWindow.isOnMonitor(): boolean
	return onMonitorState
end

--- Updates window balance badge, sidebar badges, shared FarActionBar, and all pages.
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

	if balanceBadgeLabel then
		balanceBadgeLabel.Text = Theme.formatCurrency(snapshot.balance)
	end

	local colVis = sidebarItems.Collection
	if colVis then
		colVis.badgeLabel.Text = tostring(#snapshot.plates)
		colVis.badgeFrame.BackgroundColor3 = Theme.Colors.SurfaceElevated
		colVis.badgeLabel.TextColor3 = Theme.Colors.TextPrimary
		colVis.badgeFrame.Visible = #snapshot.plates > 0
	end

	local vaultVis = sidebarItems.Vault
	if vaultVis then
		local vaultCount = 0
		if snapshot.basementCrates then
			for _, crate in snapshot.basementCrates do
				if crate and crate.plates then
					vaultCount += #crate.plates
				end
			end
		end
		vaultVis.badgeLabel.Text = tostring(vaultCount)
		vaultVis.badgeFrame.BackgroundColor3 = Theme.Colors.SurfaceElevated
		vaultVis.badgeLabel.TextColor3 = Theme.Colors.TextPrimary
		vaultVis.badgeFrame.Visible = vaultCount > 0
	end

	local upgVis = sidebarItems.Upgrades
	if upgVis then
		if computeHasAffordableUpgrade(snapshot) then
			upgVis.badgeLabel.Text = "!"
			upgVis.badgeFrame.BackgroundColor3 = Theme.Colors.AccentAmber
			upgVis.badgeLabel.TextColor3 = Theme.Colors.TextDark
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

--- Opens the Desktop UI either directly on the 3D `monitorScreen` or in ScreenGui fallback.
function LaptopWindow.open(garageNumberText: string?, monitorScreen: BasePart?)
	if not screenGui then
		LaptopWindow.mount()
	end
	if garageNumberText then
		cachedGarageNumber = garageNumberText
	end
	if monitorScreen ~= nil then
		activeMonitorPart = monitorScreen
		onMonitorState = true
	elseif monitorScreen == nil and not activeMonitorPart then
		onMonitorState = false
	end
	if not screenGui or not windowGroup then
		return
	end
	isVisibleState = true
	applyTargetHostLayout()
	applyNavigationSelection()

	windowGroup.GroupTransparency = 0.15
	TweenService:Create(windowGroup, OPEN_TWEEN, {
		GroupTransparency = 0,
	}):Play()
end

--- Closes the Desktop UI and restores IdleMonitorGui if attached to a monitor.
function LaptopWindow.close()
	if not isVisibleState or not screenGui or not surfaceGui or not windowGroup then
		return
	end
	isVisibleState = false
	ConfirmModal.hide()
	for _, overlay in registeredModalOverlays do
		overlay.Visible = false
	end
	applyNavigationSelection()

	screenGui.Enabled = false
	surfaceGui.Enabled = false
	if activeMonitorPart then
		setIdleMonitorGuiVisible(activeMonitorPart, true)
	end
end

function LaptopWindow.isOpen(): boolean
	return isVisibleState
end

return LaptopWindow
