--!strict
-- Physical desk and screen overlay share one set of controls.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TypesFolder = Shared:WaitForChild("Types")
local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)

local UIFolder = script.Parent.Parent
local Theme = require(UIFolder:WaitForChild("Theme") :: ModuleScript)
local LaptopAssets = require(script.Parent:WaitForChild("LaptopAssets") :: ModuleScript)

export type ProfileSnapshot = GameTypes.ProfileSnapshot

export type PageId =
	"Roll"
	| "Upgrade"
	| "Inventory"
	| "Perks"
	| "Collection"
	| "Vault"
	| "Upgrades"
	| "Leaderboard"
	| "Stats"

export type CanonicalTabId = "Roll" | "Upgrade" | "Inventory"

export type PageEntry = {
	id: CanonicalTabId,
	frame: ScrollingFrame,
	render: (
		snapshot: ProfileSnapshot,
		autoRollActive: boolean,
		isBusy: boolean,
		isNearComputer: boolean?,
		garageNumber: string?
	) -> (),
}

type TabButtonHandle = {
	id: CanonicalTabId,
	button: TextButton,
	bgImage: ImageLabel,
	titleLabel: TextLabel,
	titleShadow: TextLabel,
	titleStroke: UIStroke,
	subLabel: TextLabel,
	subShadow: TextLabel,
	subStroke: UIStroke,
}

local MONITOR_SCALE = 1.5
local CANVAS_WIDTH = 1120
local CANVAS_HEIGHT = 630

local NAV_TABS: { { id: CanonicalTabId, title: string, sub: string, iconUrl: string } } = {
	{
		id = "Roll",
		title = "ВЫБИВАНИЕ",
		sub = "(ROLL)",
		iconUrl = LaptopAssets.IMAGES.icon_slot777,
	},
	{
		id = "Upgrade",
		title = "УЛУЧШЕНИЯ",
		sub = "(UPGRADE)",
		iconUrl = LaptopAssets.IMAGES.icon_wrench,
	},
	{
		id = "Inventory",
		title = "МОИ НОМЕРА",
		sub = "(INVENTORY)",
		iconUrl = LaptopAssets.IMAGES.icon_backpack,
	},
}



local LaptopWindow = {}

local screenGui: ScreenGui? = nil
local surfaceGui: SurfaceGui? = nil
local backdrop: TextButton? = nil
local art=require(script.Parent.Parent.ReferenceArt)
local K=require(script.Parent.Parent.Views.DashboardKit)
local audio=require(script.Parent.Parent.Parent.Controllers.AudioController)
local teleportRequested:(()->())?=nil
local windowGroup: Frame? = nil
local uiScale: UIScale? = nil
local contentHost: Frame? = nil

local balanceValueLabel: TextLabel? = nil
local balanceShadowLabel: TextLabel? = nil
local tokensValueLabel: TextLabel? = nil
local tokensShadowLabel: TextLabel? = nil
local levelChipLabel: TextLabel? = nil
local levelShadowLabel: TextLabel? = nil

local statusToastFrame: Frame? = nil
local statusToastLabel: TextLabel? = nil
local toastToken = 0

local tabHandles: { [CanonicalTabId]: TabButtonHandle } = {}
local pages: { [CanonicalTabId]: PageEntry } = {}

local currentTab: CanonicalTabId = "Roll"
local isVisibleState = false
local onMonitorState = false
local activeMonitorPart: BasePart? = nil
local cachedNearComputer = true
local cachedGarageNumber: string? = nil
local lastViewport = Vector2.new(1280, 720)

local unbindViewport: (() -> ())? = nil
local onCloseRequested: (() -> ())? = nil
local registeredModalOverlays: { GuiObject } = {}
local pageVisibilityListeners: { [string]: { (visible: boolean) -> () } } = {}

local function normalizePageId(pageId: PageId | string): CanonicalTabId
	if pageId == "Upgrade" or pageId == "Upgrades" then
		return "Upgrade"
	elseif pageId == "Inventory" or pageId == "Collection" or pageId == "Vault" then
		return "Inventory"
	end
	return "Roll"
end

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

-- Move the same controls between monitor and phone. No duplicate bindings or state.
local pocket:Frame?=nil
local pocketBalance:TextLabel?=nil
local mobileWidth=0
local mobilePages:{[string]:ScrollingFrame}={}
local mobileTabs:{[string]:Frame}={}
local layouts:{[string]:(number)->()}={}
type Original={host:Instance?,pos:UDim2,size:UDim2,anchor:Vector2}
type Move=(GuiObject,Instance,number,number,number,number)->()
function LaptopWindow.responsive(id:CanonicalTabId,layout:(ScrollingFrame,number,Move)->())
	local page=mobilePages[id]
	local saved:{[GuiObject]:Original}={}
	local function move(node:GuiObject,parent:Instance,x:number,y:number,w:number,h:number)
		if not saved[node] then
			saved[node]={host=node.Parent,pos=node.Position,size=node.Size,anchor=node.AnchorPoint}
		end
		node.AnchorPoint=Vector2.zero
		node.Position=UDim2.fromOffset(x,y)
		node.Size=UDim2.fromOffset(w,h)
		node.Parent=parent
	end
	local function apply(w:number)
		if w==0 then
			for node,record in saved do
				node.Position=record.pos
				node.Size=record.size
				node.AnchorPoint=record.anchor
				node.Parent=record.host
			end
			table.clear(saved)
		end
		layout(page,w,move)
	end
	layouts[id]=apply
	apply(mobileWidth)
end

local function styleTabButton(handle: TabButtonHandle, selected: boolean)
	handle.bgImage.BackgroundColor3=if selected then K.gold else K.raised
	handle.titleLabel.TextColor3=if selected then K.base else K.white
	handle.subLabel.TextColor3=if selected then K.base else K.muted
	handle.titleShadow.Visible=false
	handle.subShadow.Visible=false
	handle.titleStroke.Transparency=1
	handle.subStroke.Transparency=1
end

local function applyNavigationSelection()
	for _, tabSpec in NAV_TABS do
		local isSelected = (tabSpec.id == currentTab)
		local mobile=mobilePages[tabSpec.id]
		if mobile then
			mobile.Visible=isSelected
			mobileTabs[tabSpec.id].Visible=isSelected
		end
		local handle = tabHandles[tabSpec.id]
		if handle then
			styleTabButton(handle, isSelected)
		end

		local page = pages[tabSpec.id]
		if page then
			page.frame.Visible = isSelected
		end
		local listeners = pageVisibilityListeners[tabSpec.id]
		if listeners then
			local activeAndOpen = isSelected and isVisibleState
			for _, cb in listeners do
				cb(activeAndOpen)
			end
		end
	end
end

local function applyTargetHostLayout()
	if not windowGroup or not backdrop or not screenGui or not surfaceGui or not uiScale then
		return
	end

	local compact=Theme.isCompact(lastViewport)
	windowGroup.Visible=not compact
	if pocket then
		local inset,bottom=GuiService:GetGuiInset()
		local pad=Theme.Layout.CompactPadding
		local width=math.min(Theme.Layout.CompactLimit,lastViewport.X-2*pad)
		local top=math.max(inset.Y,pad)
		pocket.Visible=compact
		pocket.Position=UDim2.new(.5,0,0,top)
		pocket.Size=UDim2.fromOffset(width,lastViewport.Y-top-math.max(bottom.Y,pad))
		local inner=if compact then width-2*pad-4 else 0
		if mobileWidth~=inner then
			mobileWidth=inner
			for _,apply in layouts do apply(inner) end
		end
		if statusToastFrame and statusToastLabel then
			statusToastFrame.Parent=if compact then pocket else windowGroup
			statusToastFrame.AutomaticSize=if compact then Enum.AutomaticSize.None else Enum.AutomaticSize.X
			statusToastFrame.Size=if compact then UDim2.new(1,-16,0,44) else UDim2.fromOffset(0,28)
			statusToastLabel.AutomaticSize=if compact then Enum.AutomaticSize.None else Enum.AutomaticSize.X
			statusToastLabel.Size=UDim2.fromScale(if compact then 1 else 0,1)
			statusToastLabel.TextWrapped=compact
		end
	end
	if compact then
		screenGui.Enabled=isVisibleState
		surfaceGui.Enabled=false
		if activeMonitorPart then setIdleMonitorGuiVisible(activeMonitorPart,true) end
	elseif onMonitorState and activeMonitorPart and activeMonitorPart.Parent then
		if windowGroup.Parent ~= surfaceGui then
			windowGroup.Parent = surfaceGui
		end
		windowGroup.AnchorPoint = Vector2.new(0, 0)
		windowGroup.Position = UDim2.fromScale(0, 0)
		windowGroup.Size = UDim2.fromOffset(CANVAS_WIDTH, CANVAS_HEIGHT)
		uiScale.Scale = MONITOR_SCALE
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
		local availableW = math.max(250, vp.X * 0.96)
		local availableH = math.max(160, (vp.Y - safeTop - safeBottom) * 0.96)
		local scaleFactor = math.clamp(math.min(availableW / CANVAS_WIDTH, availableH / CANVAS_HEIGHT), 0.24, 1.18)

		windowGroup.AnchorPoint = Vector2.new(0.5, 0.5)
		windowGroup.Position = UDim2.new(0.5, 0, 0, math.floor(safeTop + (vp.Y - safeTop - safeBottom) * 0.5))
		windowGroup.Size = UDim2.fromOffset(CANVAS_WIDTH, CANVAS_HEIGHT)
		uiScale.Scale = scaleFactor

		surfaceGui.Enabled = false
		if activeMonitorPart then
			setIdleMonitorGuiVisible(activeMonitorPart, true)
		end
		screenGui.Enabled = isVisibleState
	end
end

local function updateResponsiveLayout(vp: Vector2)
	lastViewport = vp
	applyTargetHostLayout()
end

--- Switches the active navigation tab inside the Garage Computer window.
function LaptopWindow.setActivePage(pageId: PageId)
	currentTab = normalizePageId(pageId)
	applyNavigationSelection()
end

--- Returns the currently active CanonicalTabId.
function LaptopWindow.getActivePage(): CanonicalTabId
	return currentTab
end

function LaptopWindow.setOnCloseRequested(cb: () -> ())
	onCloseRequested = cb
end

function LaptopWindow.setOnTeleportRequested(cb: () -> ())
	teleportRequested=cb
end

function LaptopWindow.teleport()
	if teleportRequested then teleportRequested() end
end

function LaptopWindow.setOnMaximizeToggle(_cb: () -> ())
end

function LaptopWindow.setOnAutoToggleRequested(_cb: () -> ())
end

function LaptopWindow.registerModalOverlay(overlay: GuiObject)
	if not table.find(registeredModalOverlays, overlay) then
		table.insert(registeredModalOverlays, overlay)
	end
end

function LaptopWindow.onPageVisibilityChanged(pageId: PageId, cb: (visible: boolean) -> ())
	local norm = normalizePageId(pageId)
	if not pageVisibilityListeners[norm] then
		pageVisibilityListeners[norm] = {}
	end
	table.insert(pageVisibilityListeners[norm], cb)
end

--- Kept for LaptopController compatibility (displays subtle temporary notification only when needed).
function LaptopWindow.pushTickerMessage(_text: string)
end

--- Shows an unobtrusive temporary toast alert at bottom-center if an operation errors or finishes.
function LaptopWindow.showStatusMessage(message: string, isError: boolean?)
	if not statusToastFrame or not statusToastLabel then
		return
	end
	if typeof(message) ~= "string" or #message == 0 then
		return
	end
	toastToken += 1
	local myToken = toastToken
	statusToastLabel.Text = message
	statusToastLabel.TextColor3 = if isError then Color3.fromRGB(254, 202, 202) else Color3.fromRGB(254, 240, 138)
	statusToastFrame.Visible = true

	task.delay(3.2, function()
		if toastToken == myToken and statusToastFrame then
			statusToastFrame.Visible = false
		end
	end)
end

--- Registers a page with its render callback and returns its container frame.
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
	local norm = normalizePageId(pageId)

	local existing = pages[norm]
	if existing then
		existing.render = renderFn
		return existing.frame
	end

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = `Page_{norm}`
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll.ScrollingEnabled = false
	scroll.ScrollBarThickness = 0
	scroll.Visible = (norm == currentTab)
	scroll.ZIndex = 4
	scroll.Parent = host

	pages[norm] = {
		id = norm,
		frame = scroll,
		render = renderFn,
	}

	return scroll
end

--- Mounts the PNG + 9-slice Garage Computer UI window into PlayerGui.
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
	bg.BackgroundTransparency = 0.49
	bg.BorderSizePixel = 0
	bg.Text = ""
	bg.AutoButtonColor = false
	bg.Modal = true
	bg.Parent = gui

	local sheet=K.surface(bg,0,0,0,0)
	sheet.Name="CompactComputer"
	sheet.AnchorPoint=Vector2.new(.5,0)
	sheet.Active=true
	pocket=sheet
	local layout=Theme.Layout
	local pad=layout.CompactPadding
	local balance=K.text(sheet,pad,0,0,26,"",K.mint,Theme.Type.Body,true)
	balance.Size=UDim2.new(1,-2*pad,0,26)
	pocketBalance=balance
	local rail=K.box(sheet,pad,26,0,layout.Touch,K.base)
	rail.Size=UDim2.new(1,-2*pad-layout.Touch-4,0,layout.Touch)
	rail.BackgroundTransparency=1
	for i,tab in NAV_TABS do
		local btn=K.button(rail,0,0,0,0,({"Выбить","Тюнинг","Номера"})[i],K.raised,function()
			audio.cue("tab")
			LaptopWindow.setActivePage(tab.id)
		end)
		btn.Size=UDim2.new(1/3,-4,1,0)
		btn.Position=UDim2.fromScale((i-1)/3,0)
		local line=K.box(btn,pad,layout.Touch-4,0,3,K.gold,2)
		line.Size=UDim2.new(1,-2*pad,0,3)
		line.ZIndex=7
		mobileTabs[tab.id]=line
		local page=Instance.new("ScrollingFrame")
		page.Name=tab.id
		page.BackgroundTransparency=1
		page.BorderSizePixel=0
		page.ScrollBarThickness=4
		page.ScrollBarImageColor3=K.gold
		page.ScrollingDirection=Enum.ScrollingDirection.Y
		page.Size=UDim2.new(1,-2*pad,1,-(26+layout.Touch+2*pad))
		page.Position=UDim2.fromOffset(pad,26+layout.Touch+pad)
		page.CanvasSize=UDim2.fromOffset(0,0)
		page.Parent=sheet
		mobilePages[tab.id]=page
	end
	local cross=K.button(sheet,0,26,layout.Touch,layout.Touch,"X",Theme.Colors.Danger,function()
		if onCloseRequested then onCloseRequested() else LaptopWindow.close() end
	end)
	cross.Position=UDim2.new(1,-pad-layout.Touch,0,26)
	local sGui = Instance.new("SurfaceGui")
	sGui.Name = "MonitorOsGui"
	sGui.ResetOnSpawn = false
	sGui.Face = Enum.NormalId.Right
	sGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	sGui.CanvasSize = Vector2.new(CANVAS_WIDTH*MONITOR_SCALE, CANVAS_HEIGHT*MONITOR_SCALE)
	sGui.LightInfluence = 0
	sGui.Brightness = 1
	sGui.AlwaysOnTop = false
	sGui.Active = true
	sGui.Enabled = false
	sGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	sGui.Parent = playerGui

	local win = Instance.new("Frame")
	win.Name = "LaptopWindow"
	win.AnchorPoint = Vector2.new(0, 0)
	win.Position = UDim2.fromScale(0, 0)
	win.Size = UDim2.fromOffset(CANVAS_WIDTH, CANVAS_HEIGHT)
	win.BackgroundTransparency = 1
	win.BorderSizePixel = 0
	win.Active = true
	win.Parent = bg

	local scale = Instance.new("UIScale")
	scale.Scale = 1
	scale.Parent = win

	local shellImg = Instance.new("ImageLabel")
	shellImg.Name = "WindowShell"
	shellImg.Position = UDim2.fromOffset(10, 14)
	shellImg.Size = UDim2.fromOffset(1100, 608)
	shellImg.ZIndex = 1
	shellImg.BackgroundColor3=K.base
	shellImg.BorderSizePixel=0
	Theme.addCorner(shellImg,UDim.new(0,14))
	Theme.addStroke(shellImg,K.line,2,0)
	K.box(shellImg,12,49,1076,2,K.line)
	shellImg.Parent = win

	local ribbon = Instance.new("ImageLabel")
	ribbon.Name = "HeaderRibbon"
	ribbon.BackgroundTransparency = 1
	ribbon.Position = UDim2.fromOffset(2, 2)
	ribbon.Size = UDim2.fromOffset(684, 72)
	Theme.stripes(ribbon,30,25,12)
	ribbon.ScaleType = Enum.ScaleType.Stretch
	ribbon.ZIndex = 12
	ribbon.Parent = win

	LaptopAssets.createShadowedText(ribbon, "HeaderTitle", {
		pos = UDim2.fromOffset(76, 12),
		size = UDim2.fromOffset(608, 48),
		font = Enum.Font.GothamBlack,
		text = "ГАРАЖ   /   ЦЕНТР ВЫДАЧИ НОМЕРОВ",
		color = Color3.fromRGB(255, 255, 255),
		textSize = 21,
		xAlign = Enum.TextXAlignment.Left,
		truncate = Enum.TextTruncate.AtEnd,
		zIndex = 13,
	})

	-- 3. TOP-RIGHT STATUS CLUSTER PILL (Cash + Gold Tokens + LVL)
	local statusPill = Instance.new("ImageLabel")
	statusPill.Name = "StatusClusterPill"
	statusPill.AnchorPoint = Vector2.new(1, 0.5)
	statusPill.Position = UDim2.fromOffset(1048, 39)
	statusPill.AutomaticSize = Enum.AutomaticSize.X
	statusPill.Size = UDim2.fromOffset(0, 44)
	statusPill.ZIndex = 12
	LaptopAssets.applySlice(statusPill, "status_pill_9s", 0.65)
	statusPill.Parent = win

	local pillPad = Instance.new("UIPadding")
	pillPad.PaddingLeft = UDim.new(0, 18)
	pillPad.PaddingRight = UDim.new(0, 18)
	pillPad.Parent = statusPill

	local pillLayout = Instance.new("UIListLayout")
	pillLayout.FillDirection = Enum.FillDirection.Horizontal
	pillLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	pillLayout.SortOrder = Enum.SortOrder.LayoutOrder
	pillLayout.Padding = UDim.new(0, 12)
	pillLayout.Parent = statusPill

	-- Cash Group (Green Cash Icon + Balance in ₽)
	local cashGroup = Instance.new("Frame")
	cashGroup.Name = "CashGroup"
	cashGroup.BackgroundTransparency = 1
	cashGroup.AutomaticSize = Enum.AutomaticSize.X
	cashGroup.Size = UDim2.fromOffset(0, 26)
	cashGroup.LayoutOrder = 1
	cashGroup.ZIndex = 13
	cashGroup.Parent = statusPill

	local cashLayout = Instance.new("UIListLayout")
	cashLayout.FillDirection = Enum.FillDirection.Horizontal
	cashLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	cashLayout.SortOrder = Enum.SortOrder.LayoutOrder
	cashLayout.Padding = UDim.new(0, 6)
	cashLayout.Parent = cashGroup

	local cashIcon = Instance.new("ImageLabel")
	cashIcon.Name = "CashIcon"
	cashIcon.BackgroundTransparency = 1
	cashIcon.Size = UDim2.fromOffset(24, 24)
	cashIcon.Image = LaptopAssets.IMAGES.icon_cash
	cashIcon.ScaleType = Enum.ScaleType.Fit
	cashIcon.LayoutOrder = 1
	cashIcon.ZIndex = 14
	cashIcon.Parent = cashGroup
	if art(cashIcon,"money",0,0,24,24,15) then cashIcon.Image="" end

	local cashTextWrap = Instance.new("Frame")
	cashTextWrap.BackgroundTransparency = 1
	cashTextWrap.AutomaticSize = Enum.AutomaticSize.X
	cashTextWrap.Size = UDim2.fromOffset(0, 24)
	cashTextWrap.LayoutOrder = 2
	cashTextWrap.ZIndex = 14
	cashTextWrap.Parent = cashGroup

	local cMain, cShadow = LaptopAssets.createShadowedText(cashTextWrap, "BalanceLabel", {
		pos = UDim2.fromOffset(0, 0),
		size = UDim2.fromOffset(0, 24),
		font = Enum.Font.GothamBlack,
		text = "5 000 ₽",
		color = Color3.fromRGB(74, 222, 128),
		textSize = 15,
		xAlign = Enum.TextXAlignment.Left,
		zIndex = 14,
	})
	cMain.AutomaticSize = Enum.AutomaticSize.X
	cShadow.AutomaticSize = Enum.AutomaticSize.X
	balanceValueLabel = cMain
	balanceShadowLabel = cShadow

	-- Separator dot/line
	local sep1 = Instance.new("Frame")
	sep1.Size = UDim2.fromOffset(1, 16)
	sep1.BackgroundColor3 = Color3.fromRGB(71, 88, 114)
	sep1.BorderSizePixel = 0
	sep1.LayoutOrder = 2
	sep1.ZIndex = 13
	sep1.Parent = statusPill

	-- Gold Token / Boosters Count Group (Gold Coin Icon + Owned Boosts/Tickets)
	local tokGroup = Instance.new("Frame")
	tokGroup.Name = "TokensGroup"
	tokGroup.BackgroundTransparency = 1
	tokGroup.AutomaticSize = Enum.AutomaticSize.X
	tokGroup.Size = UDim2.fromOffset(0, 26)
	tokGroup.LayoutOrder = 3
	tokGroup.ZIndex = 13
	tokGroup.Parent = statusPill

	local tokLayout = Instance.new("UIListLayout")
	tokLayout.FillDirection = Enum.FillDirection.Horizontal
	tokLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	tokLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tokLayout.Padding = UDim.new(0, 5)
	tokLayout.Parent = tokGroup

	local coinIcon = Instance.new("ImageLabel")
	coinIcon.Name = "CoinIcon"
	coinIcon.BackgroundTransparency = 1
	coinIcon.Size = UDim2.fromOffset(22, 22)
	coinIcon.Image = LaptopAssets.IMAGES.icon_gold_coin
	coinIcon.ScaleType = Enum.ScaleType.Fit
	coinIcon.LayoutOrder = 1
	coinIcon.ZIndex = 14
	coinIcon.Parent = tokGroup
	if art(coinIcon,"crate",0,0,22,22,15) then coinIcon.Image="" end

	local tokTextWrap = Instance.new("Frame")
	tokTextWrap.BackgroundTransparency = 1
	tokTextWrap.AutomaticSize = Enum.AutomaticSize.X
	tokTextWrap.Size = UDim2.fromOffset(0, 24)
	tokTextWrap.LayoutOrder = 2
	tokTextWrap.ZIndex = 14
	tokTextWrap.Parent = tokGroup

	local tMain, tShadow = LaptopAssets.createShadowedText(tokTextWrap, "TokensLabel", {
		pos = UDim2.fromOffset(0, 0),
		size = UDim2.fromOffset(0, 24),
		font = Enum.Font.GothamBlack,
		text = "0",
		color = Color3.fromRGB(251, 191, 36),
		textSize = 15,
		xAlign = Enum.TextXAlignment.Left,
		zIndex = 14,
	})
	tMain.AutomaticSize = Enum.AutomaticSize.X
	tShadow.AutomaticSize = Enum.AutomaticSize.X
	tokensValueLabel = tMain
	tokensShadowLabel = tShadow

	local sep2 = Instance.new("Frame")
	sep2.Size = UDim2.fromOffset(1, 16)
	sep2.BackgroundColor3 = Color3.fromRGB(71, 88, 114)
	sep2.BorderSizePixel = 0
	sep2.LayoutOrder = 4
	sep2.ZIndex = 13
	sep2.Parent = statusPill

	-- Level Label ("LVL 1")
	local lvlWrap = Instance.new("Frame")
	lvlWrap.Name = "LevelGroup"
	lvlWrap.BackgroundTransparency = 1
	lvlWrap.AutomaticSize = Enum.AutomaticSize.X
	lvlWrap.Size = UDim2.fromOffset(0, 24)
	lvlWrap.LayoutOrder = 5
	lvlWrap.ZIndex = 14
	lvlWrap.Parent = statusPill

	local lMain, lShadow = LaptopAssets.createShadowedText(lvlWrap, "LevelLabel", {
		pos = UDim2.fromOffset(0, 0),
		size = UDim2.fromOffset(0, 24),
		font = Enum.Font.GothamBlack,
		text = "LVL 1",
		color = Color3.fromRGB(241, 245, 249),
		textSize = 15,
		xAlign = Enum.TextXAlignment.Left,
		zIndex = 14,
	})
	lMain.AutomaticSize = Enum.AutomaticSize.X
	lShadow.AutomaticSize = Enum.AutomaticSize.X
	levelChipLabel = lMain
	levelShadowLabel = lShadow

	-- 4. OVERHANGING RED 3D [X] CLOSE BUTTON (top-right corner)
	local closeBtn = Instance.new("ImageButton")
	closeBtn.Name = "CloseButton"
	closeBtn.BackgroundTransparency = 1
	closeBtn.AnchorPoint = Vector2.new(0.5, 0.5)
	closeBtn.Position = UDim2.fromOffset(1080, 39)
	closeBtn.Size = UDim2.fromOffset(54, 54)
	closeBtn.Image = ""
	closeBtn.ScaleType = Enum.ScaleType.Fit
	closeBtn.AutoButtonColor = false
	closeBtn.ZIndex = 16
	closeBtn.Parent = win
	local closeFace=K.box(closeBtn,6,6,42,42,Theme.Colors.Danger,8,K.line)
	K.text(closeFace,0,0,42,42,"X",K.white,19,true)

	closeBtn.MouseEnter:Connect(function()
		TweenService:Create(closeBtn, TweenInfo.new(0.1), { Size = UDim2.fromOffset(58, 58) }):Play()
	end)
	closeBtn.MouseLeave:Connect(function()
		TweenService:Create(closeBtn, TweenInfo.new(0.1), { Size = UDim2.fromOffset(54, 54) }):Play()
	end)
	closeBtn.Activated:Connect(function()
		if onCloseRequested then
			onCloseRequested()
		else
			LaptopWindow.close()
		end
	end)

	-- 5. SUB-HEADER 3 CENTERED ICON NAVIGATION TABS (Y: 70..136)
	local tabBar = Instance.new("Frame")
	tabBar.Name = "TopNavTabs"
	tabBar.BackgroundTransparency = 1
	tabBar.Position = UDim2.fromOffset(22, 68)
	tabBar.Size = UDim2.fromOffset(1076, 66)
	tabBar.ZIndex = 8
	tabBar.Parent = win

	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	tabLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabLayout.Padding = UDim.new(0, 6)
	tabLayout.Parent = tabBar

	table.clear(tabHandles)
	for idx, tabSpec in NAV_TABS do
		local btn = Instance.new("TextButton")
		btn.Name = `Tab_{tabSpec.id}`
		btn.Text = ""
		btn.AutoButtonColor = false
		btn.BackgroundTransparency = 1
		btn.Size = UDim2.fromOffset(352, 56)
		btn.LayoutOrder = idx
		btn.ZIndex = 8
		btn.Parent = tabBar

		local bgImg = Instance.new("ImageLabel")
		bgImg.Name = "BgImage"
		bgImg.Size = UDim2.fromScale(1, 1)
		bgImg.ZIndex = 8
		bgImg.Parent = btn
		bgImg.BorderSizePixel=0
		Theme.addCorner(bgImg,UDim.new(0,8))
		Theme.addStroke(bgImg,K.line,1,.1)
		local fade=Instance.new("UIGradient")
		fade.Color=ColorSequence.new(K.white,Color3.fromHex("CBD3E2"))
		fade.Rotation=90
		fade.Parent=bgImg

		local ico = Instance.new("ImageLabel")
		ico.Name = "TabIcon"
		ico.BackgroundTransparency = 1
		ico.AnchorPoint = Vector2.new(0, 0.5)
		ico.Position = UDim2.new(0, 18, 0.5, -1)
		ico.Size = UDim2.fromOffset(40, 40)
		ico.Image = tabSpec.iconUrl
		ico.ScaleType = Enum.ScaleType.Fit
		ico.ZIndex = 10
		ico.Parent = btn
		ico.Visible=art(btn,({"roll","tune","bag"})[idx],72,8,50,39,10)==nil

		local tMain, tSh = LaptopAssets.createShadowedText(btn, "Title", {
			pos = UDim2.fromOffset(135, 9),
			size = UDim2.fromOffset(146, 20),
			font = Enum.Font.GothamBlack,
			text = tabSpec.title,
			color = Color3.fromRGB(255, 255, 255),
			textSize = 17,
			xAlign = Enum.TextXAlignment.Left,
			zIndex = 10,
		})
		local tStroke = Instance.new("UIStroke")
		tStroke.Color = Color3.fromRGB(12, 18, 30)
		tStroke.Thickness = 1.3
		tStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
		tStroke.Parent = tMain

		local sMain, sSh = LaptopAssets.createShadowedText(btn, "SubTitle", {
			pos = UDim2.fromOffset(135, 30),
			size = UDim2.fromOffset(146, 16),
			font = Enum.Font.GothamBold,
			text = tabSpec.sub,
			color = Color3.fromRGB(220, 230, 245),
			textSize = 12,
			xAlign = Enum.TextXAlignment.Left,
			zIndex = 10,
		})
		local sStroke = Instance.new("UIStroke")
		sStroke.Color = Color3.fromRGB(12, 18, 30)
		sStroke.Thickness = 1.1
		sStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
		sStroke.Parent = sMain

		local handle: TabButtonHandle = {
			id = tabSpec.id,
			button = btn,
			bgImage = bgImg,
			titleLabel = tMain,
			titleShadow = tSh,
			titleStroke = tStroke,
			subLabel = sMain,
			subShadow = sSh,
			subStroke = sStroke,
		}
		styleTabButton(handle, tabSpec.id == currentTab)
		tabHandles[tabSpec.id] = handle

		btn.MouseEnter:Connect(function()
			if currentTab ~= tabSpec.id then
				bgImg.ImageColor3 = Color3.fromRGB(240, 246, 255)
			end
		end)
		btn.MouseLeave:Connect(function()
			bgImg.ImageColor3 = Color3.new(1, 1, 1)
		end)
		btn.Activated:Connect(function()
			audio.cue("tab")
			LaptopWindow.setActivePage(tabSpec.id)
		end)
	end

	-- 6. MAIN CONTENT HOST (Inside window inner bounds: X=22..1098, Y=134..606)
	local host = Instance.new("Frame")
	host.Name = "ContentHost"
	host.BackgroundTransparency = 1
	host.Position = UDim2.fromOffset(22, 134)
	host.Size = UDim2.fromOffset(1076, 472)
	host.ClipsDescendants = false
	host.ZIndex = 4
	host.Parent = win

	-- 7. SUBTLE TEMPORARY STATUS TOAST (only visible on action feedback / error)
	local toast = Instance.new("Frame")
	toast.Name = "StatusToast"
	toast.AnchorPoint = Vector2.new(0.5, 1)
	toast.Position = UDim2.new(0.5, 0, 1, -18)
	toast.AutomaticSize = Enum.AutomaticSize.X
	toast.Size = UDim2.fromOffset(0, 28)
	toast.BackgroundColor3 = Color3.fromRGB(12, 18, 30)
	toast.BackgroundTransparency = 0.1
	toast.BorderSizePixel = 0
	toast.Visible = false
	toast.ZIndex = 30
	Theme.addCorner(toast, Theme.Radii.Pill)
	Theme.addStroke(toast, Color3.fromRGB(96, 165, 250), 1.5, 0.25)
	Theme.addPadding(toast, 4, 16)
	toast.Parent = win
	statusToastFrame = toast

	local toastLbl = Instance.new("TextLabel")
	toastLbl.BackgroundTransparency = 1
	toastLbl.AutomaticSize = Enum.AutomaticSize.X
	toastLbl.Size = UDim2.fromScale(0, 1)
	toastLbl.Font = Theme.Fonts.Bold
	toastLbl.Text = ""
	toastLbl.TextColor3 = Color3.fromRGB(254, 240, 138)
	toastLbl.TextSize = 13
	toastLbl.ZIndex = 31
	toastLbl.Parent = toast
	statusToastLabel = toastLbl

	gui.Parent = playerGui

	screenGui = gui
	surfaceGui = sGui
	backdrop = bg
	windowGroup = win
	uiScale = scale
	contentHost = host

	if unbindViewport then
		unbindViewport()
	end
	unbindViewport = Theme.bindViewportChanged(updateResponsiveLayout)
	gui.Destroying:Connect(function() if unbindViewport then unbindViewport() end end)
end

--- Switches between 3D Monitor SurfaceGui (when `monitorScreen` is provided) and ScreenGui fallback.
function LaptopWindow.setDisplayMode(monitorScreen: BasePart?)
	if activeMonitorPart and activeMonitorPart~=monitorScreen then setIdleMonitorGuiVisible(activeMonitorPart,true) end
	if monitorScreen and monitorScreen.Parent then
		activeMonitorPart = monitorScreen
		onMonitorState = true
	else
		activeMonitorPart=nil
		onMonitorState = false
	end
	applyTargetHostLayout()
end

function LaptopWindow.isOnMonitor(): boolean
	return onMonitorState
end

--- Updates header balance, Tea Shop tokens count, level badge, and renders registered pages.
function LaptopWindow.render(
	snapshot: ProfileSnapshot,
	autoRollActive: boolean,
	isBusy: boolean,
	garageNumberText: string?,
	isNearComputer: boolean?
)
	if garageNumberText ~= nil then
		cachedGarageNumber = garageNumberText
	end
	if isNearComputer ~= nil then
		cachedNearComputer = isNearComputer
	end

	if pocketBalance then pocketBalance.Text=Theme.formatCurrency(snapshot.balance).."    /    LVL "..(snapshot.level or 1) end
	LaptopAssets.setShadowedText(balanceValueLabel, balanceShadowLabel, Theme.formatCurrency(snapshot.balance))

	local shopTotal = 0
	if snapshot.shopInventory then
		for _, count in snapshot.shopInventory do
			if typeof(count) == "number" and count > 0 then
				shopTotal += math.floor(count)
			end
		end
	end
	LaptopAssets.setShadowedText(tokensValueLabel, tokensShadowLabel, tostring(shopTotal))

	LaptopAssets.setShadowedText(
		levelChipLabel,
		levelShadowLabel,
		`LVL {math.max(1, math.floor(snapshot.level or 1))}`
	)

	for _, entry in pages do
		entry.render(snapshot, autoRollActive, isBusy, cachedNearComputer, cachedGarageNumber)
	end
end

--- Opens the Computer UI either directly on the 3D `monitorScreen` or in ScreenGui fallback.
function LaptopWindow.open(garageNumberText: string?, monitorScreen: BasePart?)
	if not screenGui then
		LaptopWindow.mount()
	end
	if garageNumberText then
		cachedGarageNumber = garageNumberText
	end
	if activeMonitorPart and activeMonitorPart~=monitorScreen then setIdleMonitorGuiVisible(activeMonitorPart,true) end
	activeMonitorPart=monitorScreen
	onMonitorState=monitorScreen~=nil and monitorScreen.Parent~=nil
	if not screenGui or not windowGroup then
		return
	end
	isVisibleState = true
	applyTargetHostLayout()
	applyNavigationSelection()

	if pocket and pocket.Visible then Theme.enter(pocket,pocket.Position) end
	audio.cue("open")
end

--- Closes the Computer UI and restores IdleMonitorGui if attached to a monitor.
function LaptopWindow.close()
	if not isVisibleState or not screenGui or not surfaceGui or not windowGroup then
		return
	end
	isVisibleState = false
	for _, overlay in registeredModalOverlays do
		overlay.Visible = false
	end
	applyNavigationSelection()

	screenGui.Enabled = false
	surfaceGui.Enabled = false
	if activeMonitorPart then
		setIdleMonitorGuiVisible(activeMonitorPart, true)
	end
	activeMonitorPart=nil
	onMonitorState=false
	surfaceGui.Adornee=nil
	audio.cue("close")
end

function LaptopWindow.isOpen(): boolean
	return isVisibleState
end

return LaptopWindow
