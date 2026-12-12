--!strict
--[[
	Theme: Design tokens and shared UI utilities for Auto Plate Tycoon Russia.
	Implements WCAG AA (>= 4.5:1) dark-mode workshop contrast tokens, 4/8px spacing
	rhythm, motion timing constants, typography scale, and responsive viewport helpers.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ConfigFolder = Shared:WaitForChild("Config")
local PlateConfig = require(ConfigFolder:WaitForChild("PlateConfig") :: ModuleScript)
local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)

local Theme = {}

Theme.Colors = table.freeze({
	-- Modern Slate / Dark Gray Flat Desktop UI palette
	Background = Color3.fromRGB(22, 32, 44),
	Surface = Color3.fromRGB(32, 47, 62),
	SurfaceElevated = Color3.fromRGB(44, 63, 81),
	SurfaceMuted = Color3.fromRGB(20, 30, 42),
	Border = Color3.fromRGB(71, 94, 112),
	BorderLight = Color3.fromRGB(108, 132, 151),

	-- Typography contrast hierarchy (high contrast on Slate surfaces)
	TextPrimary = Color3.fromRGB(255, 255, 255),
	TextSecondary = Color3.fromRGB(218, 226, 238),
	TextMuted = Color3.fromRGB(168, 178, 194),
	TextDark = Color3.fromRGB(14, 18, 24),

	-- Semantic Flat Action Colors (teal-blue active tab, juicy green roll with >=4.5:1 white text, red close)
	Primary = Color3.fromRGB(18, 106, 157),
	PrimaryHover = Color3.fromRGB(20, 112, 165),
	PrimaryAccent = Color3.fromRGB(56, 189, 248),
	AccentAmber = Color3.fromRGB(245, 194, 46),
	Success = Color3.fromRGB(18, 121, 55),
	SuccessBg = Color3.fromRGB(20, 62, 38),
	Warning = Color3.fromRGB(245, 176, 38),
	WarningBg = Color3.fromRGB(70, 50, 18),
	Danger = Color3.fromRGB(194, 45, 54),
	DangerBg = Color3.fromRGB(76, 24, 30),
	Info = Color3.fromRGB(56, 172, 246),
	InfoBg = Color3.fromRGB(22, 52, 82),
	Locked = Color3.fromRGB(154, 164, 180),
	LockedBg = Color3.fromRGB(42, 47, 56),
})

Theme.Type = table.freeze({ Caption=12, Body=14, Action=16, Heading=20, Display=26 })
Theme.Layout = table.freeze({
	Touch=44, Row=52, Header=60, Tab=48, CompactWidth=960,
	CompactHeight=554, Margin=12, Gap=8, Radius=10, Stroke=1.5, Art=44,
	PageSize=12, CompactLimit=620, CompactPadding=8, WideLimit=1080,
})
Theme.Club = table.freeze({
	Ink=Color3.fromHex("091121"), Mint=Color3.fromHex("86F3AE"),
	Gold=Color3.fromHex("FFD16A"), Blue=Color3.fromHex("7CD6FF"),
	Glow=Color3.fromHex("58E6FF"), Highlight=Color3.fromHex("FFF693"),
	Orange=Color3.fromHex("FFAD34"), Panel=Color3.fromHex("172839"),
	Silver=Color3.fromHex("C5D8E9"), Bronze=Color3.fromHex("F3B682"),
})
Theme.Fonts = table.freeze({
	Display = Enum.Font.GothamBlack,
	Bold = Enum.Font.GothamBold,
	SemiBold = Enum.Font.GothamMedium,
	Regular = Enum.Font.Gotham,
	Mono = Enum.Font.Code,
})

Theme.Radii = table.freeze({
	Small = UDim.new(0, 6),
	Medium = UDim.new(0, 8),
	Large = UDim.new(0, 10),
	Pill = UDim.new(1, 0),
})

Theme.Spacing = table.freeze({
	XS = 4,
	SM = 8,
	MD = 12,
	LG = 16,
	XL = 24,
})

Theme.Motion = table.freeze({
	Press = 0.12,
	Ease=Enum.EasingStyle.Quad,
	Direction=Enum.EasingDirection.Out,
	Pulse=1.45,
	Fast = 0.14,
	Standard = 0.22,
	Slow = 0.30,
})

Theme.RarityColors = PlateConfig.RARITY_COLORS

Theme.RarityTextColors = table.freeze({
	Common = PlateConfig.RARITY_COLORS.Common,
	Uncommon = PlateConfig.RARITY_COLORS.Uncommon,
	Rare = PlateConfig.RARITY_COLORS.Rare,
	Epic = Color3.fromRGB(196, 140, 250),
	Legendary = PlateConfig.RARITY_COLORS.Legendary,
	Mythic = Color3.fromRGB(255, 108, 128),
})

--- Formats an integer number with space thousands separators (e.g. 12500 -> "12 500").
function Theme.formatNumber(value: number): string
	local rounded = math.floor(value)
	local str = tostring(math.abs(rounded))
	local formatted = string.reverse(str):gsub("(%d%d%d)", "%1 ")
	formatted = string.reverse(formatted):gsub("^%s+", "")
	if rounded < 0 then
		return `-{formatted}`
	end
	return formatted
end

--- Formats currency using the configured symbol (e.g. "1 000 ₽").
function Theme.formatCurrency(amount: number): string
	return `{Theme.formatNumber(amount)} {EconomyConfig.CURRENCY_SYMBOL}`
end

local function srgbToLinear(channel: number): number
	if channel <= 0.04045 then
		return channel / 12.92
	end
	return ((channel + 0.055) / 1.055) ^ 2.4
end

local function relativeLuminance(c: Color3): number
	return 0.2126 * srgbToLinear(c.R) + 0.7152 * srgbToLinear(c.G) + 0.0722 * srgbToLinear(c.B)
end

local function contrastRatio(a: Color3, b: Color3): number
	local l1 = relativeLuminance(a)
	local l2 = relativeLuminance(b)
	local bright = math.max(l1, l2)
	local dark = math.min(l1, l2)
	return (bright + 0.05) / (dark + 0.05)
end

--- Returns a legible foreground text color (>= 4.5:1 contrast) on `background`.
function Theme.readableTextColor(background: Color3, preferred: Color3?): Color3
	if preferred and contrastRatio(background, preferred) >= 4.5 then
		return preferred
	end
	local dark = Color3.fromRGB(14, 18, 24)
	local light = Color3.fromRGB(244, 247, 252)
	return if contrastRatio(background, light) >= contrastRatio(background, dark) then light else dark
end

--- Adds UICorner to `parent`.
function Theme.addCorner(parent: GuiObject, radius: UDim): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = radius
	corner.Parent = parent
	return corner
end

--- Adds UIStroke to `parent`.
function Theme.addStroke(parent: GuiObject, color: Color3, thickness: number?, transparency: number?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness or 1
	stroke.Transparency = transparency or 0
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
	return stroke
end

--- Adds basic published-safe UIShadow drop shadow to `parent`.
function Theme.addShadow(parent: GuiObject, transparency: number?): UIShadow
	local shadow = Instance.new("UIShadow")
	shadow.Color = Color3.fromRGB(0, 0, 0)
	shadow.Transparency = transparency or 0.5
	shadow.BlurRadius = UDim.new(0, 16)
	shadow.Offset = UDim2.fromOffset(0, 4)
	shadow.Parent = parent
	return shadow
end

--- Returns a darkened copy of `color` blended toward black by `factor` (0..1).
function Theme.darkenColor(color: Color3, factor: number): Color3
	return color:Lerp(Color3.new(0, 0, 0), math.clamp(factor, 0, 1))
end

--- Returns a lightened copy of `color` blended toward white by `factor` (0..1).
function Theme.lightenColor(color: Color3, factor: number): Color3
	return color:Lerp(Color3.new(1, 1, 1), math.clamp(factor, 0, 1))
end

--- Adds a subtle brushed-metal / dashboard UIGradient sheen to `parent`.
function Theme.addMetallicGradient(parent: GuiObject, rotation: number?): UIGradient
	local grad = Instance.new("UIGradient")
	grad.Rotation = rotation or 90
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(238, 242, 248)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(210, 218, 230)),
	})
	grad.Parent = parent
	return grad
end

--- Applies the ГСК-Тюнинг card gradient (#18202C -> #212B3B) to `parent`.
function Theme.addCardGradient(parent: GuiObject, rotation: number?): UIGradient
	parent.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	local grad = Instance.new("UIGradient")
	grad.Rotation = rotation or 90
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Theme.Colors.Surface),
		ColorSequenceKeypoint.new(1, Theme.Colors.SurfaceElevated),
	})
	grad.Parent = parent
	return grad
end

--- Adds a subtle engineering blueprint grid backdrop to `parent` if it has no list/grid layout.
function Theme.addBlueprintGrid(parent: GuiObject): Frame?
	if parent:FindFirstChildWhichIsA("UIGridStyleLayout") then
		return nil
	end

	local existing = parent:FindFirstChild("BlueprintGrid")
	if existing and existing:IsA("Frame") then
		return existing
	end

	local grid = Instance.new("Frame")
	grid.Name = "BlueprintGrid"
	grid.BackgroundTransparency = 1
	grid.BorderSizePixel = 0
	grid.Size = UDim2.fromScale(1, 1)
	grid.Position = UDim2.fromScale(0, 0)
	grid.ClipsDescendants = true
	grid.ZIndex = 0

	local lineColor = Theme.Colors.PrimaryAccent
	for i = 1, 7 do
		local ratio = i / 8
		local isMajor = (i % 2 == 0)
		local vLine = Instance.new("Frame")
		vLine.Name = `VLine_{i}`
		vLine.BorderSizePixel = 0
		vLine.BackgroundColor3 = lineColor
		vLine.BackgroundTransparency = if isMajor then 0.88 else 0.94
		vLine.Size = UDim2.new(0, 1, 1, 0)
		vLine.Position = UDim2.fromScale(ratio, 0)
		vLine.ZIndex = grid.ZIndex
		vLine.Parent = grid
	end

	for i = 1, 5 do
		local ratio = i / 6
		local isMajor = (i % 2 == 0)
		local hLine = Instance.new("Frame")
		hLine.Name = `HLine_{i}`
		hLine.BorderSizePixel = 0
		hLine.BackgroundColor3 = lineColor
		hLine.BackgroundTransparency = if isMajor then 0.88 else 0.94
		hLine.Size = UDim2.new(1, 0, 0, 1)
		hLine.Position = UDim2.fromScale(0, ratio)
		hLine.ZIndex = grid.ZIndex
		hLine.Parent = grid
	end

	grid.Parent = parent
	return grid
end

--- Adds uniform UIPadding to `parent`.
function Theme.addPadding(parent: GuiObject, topBottom: number, leftRight: number?): UIPadding
	local lr = leftRight or topBottom
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, topBottom)
	padding.PaddingBottom = UDim.new(0, topBottom)
	padding.PaddingLeft = UDim.new(0, lr)
	padding.PaddingRight = UDim.new(0, lr)
	padding.Parent = parent
	return padding
end

--- Returns the configured color for `rarity` with a safe fallback for strict typing.
function Theme.getRarityColor(rarity: string): Color3
	return (Theme.RarityColors :: { [string]: Color3 })[rarity] or Theme.Colors.Info
end

--- Returns a WCAG AA (>= 4.5:1) legible rarity foreground text color against `background`.
function Theme.getReadableRarityTextColor(rarity: string, background: Color3?): Color3
	local bg = background or Theme.Colors.SurfaceElevated
	local candidate = (Theme.RarityTextColors :: { [string]: Color3 })[rarity] or Theme.getRarityColor(rarity)
	if bg:GetContrastRatio(candidate) >= 4.5 then
		return candidate
	end
	for step = 1, 12 do
		local lerped = candidate:Lerp(Theme.Colors.TextPrimary, step / 12)
		if bg:GetContrastRatio(lerped) >= 4.5 then
			return lerped
		end
	end
	return Theme.readableTextColor(bg, candidate)
end

--- Subscribes `onViewportChanged` to ViewportSize changes and CurrentCamera swaps.
function Theme.bindViewportChanged(onViewportChanged: (viewportSize: Vector2) -> ()): () -> ()
	local sizeConn: RBXScriptConnection? = nil
	local function hookCamera()
		if sizeConn then
			sizeConn:Disconnect()
			sizeConn = nil
		end
		local camera = Workspace.CurrentCamera
		if camera then
			sizeConn = camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
				onViewportChanged(camera.ViewportSize)
			end)
			onViewportChanged(camera.ViewportSize)
		end
	end

	local camConn = Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(hookCamera)
	hookCamera()

	return function()
		camConn:Disconnect()
		if sizeConn then
			sizeConn:Disconnect()
			sizeConn = nil
		end
	end
end

function Theme.isCompact(v:Vector2):boolean
	local layout=Theme.Layout
	return v.X<layout.CompactWidth or v.Y<layout.CompactHeight or
		(game:GetService("UserInputService").TouchEnabled and v.X<layout.WideLimit)
end

function Theme.stripes(parent:GuiObject, x:number, y:number, layer:number)
	local spacing=Theme.Spacing
	for i=1,3 do
		local bar=Instance.new("Frame")
		bar.Name="ClubStripe"
		bar.BorderSizePixel=0
		bar.Rotation=20
		bar.Size=UDim2.fromOffset(spacing.SM,spacing.XL)
		bar.AnchorPoint=if x<0 then Vector2.new(1,0) else Vector2.zero
		bar.Position=UDim2.new(if x<0 then 1 else 0,x+(i-1)*spacing.MD,0,y)
		bar.BackgroundColor3=Theme.Colors.AccentAmber
		bar.BackgroundTransparency=(i-1)*.25
		bar.ZIndex=layer
		bar.Parent=parent
	end
end

function Theme.enter(node:GuiObject, target:UDim2)
	node.Position=target+UDim2.fromOffset(0,Theme.Spacing.MD)
	game:GetService("TweenService"):Create(node,TweenInfo.new(Theme.Motion.Standard,Theme.Motion.Ease,Theme.Motion.Direction),{Position=target}):Play()
end
return table.freeze(Theme)
