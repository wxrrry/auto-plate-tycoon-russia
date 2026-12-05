--!strict
--[[
	Theme: Shared UI design system for Auto Plate Tycoon Russia.
	Grounded in a clean Russian garage cooperative (ГСК) / automotive workshop aesthetic
	for consistent reuse across the HUD, notifications, and upcoming laptop interface.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ConfigFolder = Shared:WaitForChild("Config")
local PlateConfig = require(ConfigFolder:WaitForChild("PlateConfig") :: ModuleScript)
local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)

local Theme = {}

Theme.Colors = table.freeze({
	-- Workshop dark slate surfaces
	Background = Color3.fromRGB(20, 24, 30),
	Surface = Color3.fromRGB(28, 34, 42),
	SurfaceElevated = Color3.fromRGB(36, 44, 54),
	SurfaceMuted = Color3.fromRGB(24, 29, 36),
	Border = Color3.fromRGB(58, 68, 82),
	BorderLight = Color3.fromRGB(82, 96, 114),

	-- Text hierarchy
	TextPrimary = Color3.fromRGB(242, 245, 250),
	TextSecondary = Color3.fromRGB(168, 178, 194),
	TextMuted = Color3.fromRGB(122, 132, 148),
	TextDark = Color3.fromRGB(18, 22, 28),

	-- Brand & semantic statuses (GAI blue + ГСК amber + workshop states)
	Primary = Color3.fromRGB(40, 102, 184),
	AccentAmber = Color3.fromRGB(238, 184, 42),
	Success = Color3.fromRGB(46, 184, 114),
	SuccessBg = Color3.fromRGB(22, 56, 40),
	Warning = Color3.fromRGB(236, 168, 42),
	WarningBg = Color3.fromRGB(62, 46, 20),
	Danger = Color3.fromRGB(220, 68, 64),
	DangerBg = Color3.fromRGB(64, 24, 26),
	Info = Color3.fromRGB(68, 146, 232),
	InfoBg = Color3.fromRGB(24, 44, 70),
	Locked = Color3.fromRGB(98, 106, 118),
	LockedBg = Color3.fromRGB(32, 36, 44),
})

Theme.Fonts = table.freeze({
	Bold = Enum.Font.GothamBold,
	SemiBold = Enum.Font.GothamMedium,
	Regular = Enum.Font.Gotham,
	Mono = Enum.Font.Code,
})

Theme.Radii = table.freeze({
	Small = UDim.new(0, 6),
	Medium = UDim.new(0, 10),
	Large = UDim.new(0, 14),
	Pill = UDim.new(1, 0),
})

Theme.RarityColors = PlateConfig.RARITY_COLORS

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
	shadow.Transparency = transparency or 0.55
	shadow.BlurRadius = UDim.new(0, 14)
	shadow.Offset = UDim2.fromOffset(0, 4)
	shadow.Parent = parent
	return shadow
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

return table.freeze(Theme)
