--!strict
--[[
	PlatePreview3D: Hybrid 3D ViewportFrame + 2D GOST showcase for inspecting plates.
	Builds a rotating 3D PlateModelBuilder model (patching SurfaceGuis to solid 3D
	plate film, region box, and tricolor flag parts so ViewportFrame renders richly)
	paired with a crisp 2D PlateGuiBuilder "Full" GOST strip, rarity pill, and fx_sunburst.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ConfigFolder = Shared:WaitForChild("Config")
local PlatesFolder = Shared:WaitForChild("Plates")
local TypesFolder = Shared:WaitForChild("Types")

local EconomyConfig = require(ConfigFolder:WaitForChild("EconomyConfig") :: ModuleScript)
local GameTypes = require(TypesFolder:WaitForChild("GameTypes") :: ModuleScript)
local PlateRarityConfig = require(ConfigFolder:WaitForChild("PlateRarityConfig") :: ModuleScript)
local PlateGuiBuilder = require(PlatesFolder:WaitForChild("PlateGuiBuilder") :: ModuleScript)
local PlateModelBuilder = require(PlatesFolder:WaitForChild("PlateModelBuilder") :: ModuleScript)
local PlateStyles = require(PlatesFolder:WaitForChild("PlateStyles") :: ModuleScript)

local Theme = require(script.Parent.Parent:WaitForChild("Theme") :: ModuleScript)
local UiIcons = require(script.Parent:WaitForChild("UiIcons") :: ModuleScript)

type PlateRecord = GameTypes.PlateRecord

export type PlatePreviewHandle = {
	frame: Frame,
	setPlate: (plate: PlateRecord?) -> (),
	setActive: (active: boolean) -> (),
	destroy: () -> (),
}

local TRICOLOR_BANDS: { Color3 } = {
	Color3.fromRGB(255, 255, 255),
	Color3.fromRGB(0, 57, 166),
	Color3.fromRGB(213, 43, 30),
}

type Segment = { number }

local GLYPH_SEGMENTS: { [string]: { Segment } } = {
	["0"] = {
		{ -0.26, 0.45, 0.26, 0.45 },
		{ 0.26, 0.45, 0.42, 0.24 },
		{ 0.42, 0.24, 0.42, -0.24 },
		{ 0.42, -0.24, 0.26, -0.45 },
		{ 0.26, -0.45, -0.26, -0.45 },
		{ -0.26, -0.45, -0.42, -0.24 },
		{ -0.42, -0.24, -0.42, 0.24 },
		{ -0.42, 0.24, -0.26, 0.45 },
	},
	["1"] = {
		{ 0.08, 0.45, 0.08, -0.45 },
		{ -0.28, 0.20, 0.08, 0.45 },
		{ -0.32, -0.45, 0.36, -0.45 },
	},
	["2"] = {
		{ -0.40, 0.30, -0.14, 0.45 },
		{ -0.14, 0.45, 0.24, 0.45 },
		{ 0.24, 0.45, 0.42, 0.24 },
		{ 0.42, 0.24, 0.36, 0.02 },
		{ 0.36, 0.02, -0.42, -0.45 },
		{ -0.42, -0.45, 0.44, -0.45 },
	},
	["3"] = {
		{ -0.40, 0.34, -0.10, 0.45 },
		{ -0.10, 0.45, 0.28, 0.45 },
		{ 0.28, 0.45, 0.42, 0.24 },
		{ 0.42, 0.24, 0.20, 0.02 },
		{ -0.10, 0.02, 0.24, 0.02 },
		{ 0.20, 0.02, 0.44, -0.20 },
		{ 0.44, -0.20, 0.26, -0.45 },
		{ 0.26, -0.45, -0.14, -0.45 },
		{ -0.14, -0.45, -0.40, -0.32 },
	},
	["4"] = {
		{ 0.22, 0.45, 0.22, -0.45 },
		{ 0.22, 0.45, -0.44, -0.12 },
		{ -0.44, -0.12, 0.44, -0.12 },
	},
	["5"] = {
		{ 0.40, 0.45, -0.36, 0.45 },
		{ -0.36, 0.45, -0.38, 0.06 },
		{ -0.38, 0.06, 0.20, 0.06 },
		{ 0.20, 0.06, 0.42, -0.12 },
		{ 0.42, -0.12, 0.38, -0.32 },
		{ 0.38, -0.32, 0.14, -0.45 },
		{ 0.14, -0.45, -0.40, -0.40 },
	},
	["6"] = {
		{ 0.34, 0.42, -0.10, 0.45 },
		{ -0.10, 0.45, -0.42, 0.22 },
		{ -0.42, 0.22, -0.42, -0.28 },
		{ -0.42, -0.28, -0.14, -0.45 },
		{ -0.14, -0.45, 0.22, -0.45 },
		{ 0.22, -0.45, 0.42, -0.24 },
		{ 0.42, -0.24, 0.42, -0.02 },
		{ 0.42, -0.02, 0.16, 0.08 },
		{ 0.16, 0.08, -0.40, 0.05 },
	},
	["7"] = {
		{ -0.42, 0.45, 0.42, 0.45 },
		{ 0.42, 0.45, -0.12, -0.45 },
	},
	["8"] = {
		{ -0.22, 0.45, 0.22, 0.45 },
		{ 0.22, 0.45, 0.40, 0.28 },
		{ 0.40, 0.28, 0.30, 0.05 },
		{ 0.30, 0.05, -0.30, 0.05 },
		{ -0.30, 0.05, -0.40, 0.28 },
		{ -0.40, 0.28, -0.22, 0.45 },
		{ -0.30, 0.05, -0.44, -0.22 },
		{ -0.44, -0.22, -0.22, -0.45 },
		{ -0.22, -0.45, 0.22, -0.45 },
		{ 0.22, -0.45, 0.44, -0.22 },
		{ 0.44, -0.22, 0.30, 0.05 },
	},
	["9"] = {
		{ 0.40, -0.05, -0.22, -0.05 },
		{ -0.22, -0.05, -0.42, 0.12 },
		{ -0.42, 0.12, -0.42, 0.32 },
		{ -0.42, 0.32, -0.14, 0.45 },
		{ -0.14, 0.45, 0.22, 0.45 },
		{ 0.22, 0.45, 0.42, 0.24 },
		{ 0.42, 0.24, 0.42, -0.24 },
		{ 0.42, -0.24, 0.14, -0.45 },
		{ 0.14, -0.45, -0.34, -0.42 },
	},
	["А"] = {
		{ -0.44, -0.45, 0, 0.45 },
		{ 0, 0.45, 0.44, -0.45 },
		{ -0.26, -0.10, 0.26, -0.10 },
	},
	["В"] = {
		{ -0.38, 0.45, -0.38, -0.45 },
		{ -0.38, 0.45, 0.18, 0.45 },
		{ 0.18, 0.45, 0.38, 0.30 },
		{ 0.38, 0.30, 0.34, 0.08 },
		{ 0.34, 0.08, -0.38, 0.04 },
		{ -0.38, 0.04, 0.24, 0.02 },
		{ 0.24, 0.02, 0.42, -0.15 },
		{ 0.42, -0.15, 0.40, -0.32 },
		{ 0.40, -0.32, 0.18, -0.45 },
		{ 0.18, -0.45, -0.38, -0.45 },
	},
	["Е"] = {
		{ -0.36, 0.45, -0.36, -0.45 },
		{ -0.36, 0.45, 0.38, 0.45 },
		{ -0.36, 0.02, 0.26, 0.02 },
		{ -0.36, -0.45, 0.38, -0.45 },
	},
	["К"] = {
		{ -0.36, 0.45, -0.36, -0.45 },
		{ -0.34, 0.02, 0.38, 0.45 },
		{ -0.20, 0.08, 0.40, -0.45 },
	},
	["М"] = {
		{ -0.42, -0.45, -0.42, 0.45 },
		{ -0.42, 0.45, 0, -0.10 },
		{ 0, -0.10, 0.42, 0.45 },
		{ 0.42, 0.45, 0.42, -0.45 },
	},
	["Н"] = {
		{ -0.36, 0.45, -0.36, -0.45 },
		{ 0.36, 0.45, 0.36, -0.45 },
		{ -0.36, 0.02, 0.36, 0.02 },
	},
	["О"] = {
		{ -0.22, 0.45, 0.22, 0.45 },
		{ 0.22, 0.45, 0.42, 0.22 },
		{ 0.42, 0.22, 0.42, -0.22 },
		{ 0.42, -0.22, 0.22, -0.45 },
		{ 0.22, -0.45, -0.22, -0.45 },
		{ -0.22, -0.45, -0.42, -0.22 },
		{ -0.42, -0.22, -0.42, 0.22 },
		{ -0.42, 0.22, -0.22, 0.45 },
	},
	["Р"] = {
		{ -0.36, 0.45, -0.36, -0.45 },
		{ -0.36, 0.45, 0.20, 0.45 },
		{ 0.20, 0.45, 0.40, 0.28 },
		{ 0.40, 0.28, 0.40, 0.08 },
		{ 0.40, 0.08, 0.20, -0.04 },
		{ 0.20, -0.04, -0.36, -0.04 },
	},
	["С"] = {
		{ 0.38, 0.30, 0.16, 0.45 },
		{ 0.16, 0.45, -0.18, 0.45 },
		{ -0.18, 0.45, -0.42, 0.22 },
		{ -0.42, 0.22, -0.42, -0.22 },
		{ -0.42, -0.22, -0.18, -0.45 },
		{ -0.18, -0.45, 0.16, -0.45 },
		{ 0.16, -0.45, 0.38, -0.30 },
	},
	["Т"] = {
		{ -0.42, 0.45, 0.42, 0.45 },
		{ 0, 0.45, 0, -0.45 },
	},
	["У"] = {
		{ -0.40, 0.45, 0.02, -0.05 },
		{ 0.40, 0.45, -0.12, -0.32 },
		{ -0.12, -0.32, -0.36, -0.45 },
	},
	["Х"] = {
		{ -0.40, 0.45, 0.40, -0.45 },
		{ 0.40, 0.45, -0.40, -0.45 },
	},
	["R"] = {
		{ -0.36, 0.45, -0.36, -0.45 },
		{ -0.36, 0.45, 0.18, 0.45 },
		{ 0.18, 0.45, 0.38, 0.28 },
		{ 0.38, 0.28, 0.38, 0.08 },
		{ 0.38, 0.08, 0.18, -0.02 },
		{ 0.18, -0.02, -0.36, -0.02 },
		{ -0.02, -0.02, 0.40, -0.45 },
	},
	["U"] = {
		{ -0.36, 0.45, -0.36, -0.22 },
		{ -0.36, -0.22, -0.18, -0.45 },
		{ -0.18, -0.45, 0.18, -0.45 },
		{ 0.18, -0.45, 0.36, -0.22 },
		{ 0.36, -0.22, 0.36, 0.45 },
	},
	["S"] = {
		{ 0.36, 0.34, 0.14, 0.45 },
		{ 0.14, 0.45, -0.20, 0.45 },
		{ -0.20, 0.45, -0.38, 0.26 },
		{ -0.38, 0.26, -0.34, 0.08 },
		{ -0.34, 0.08, 0.24, -0.04 },
		{ 0.24, -0.04, 0.40, -0.22 },
		{ 0.40, -0.22, 0.22, -0.45 },
		{ 0.22, -0.45, -0.22, -0.45 },
		{ -0.22, -0.45, -0.38, -0.32 },
	},
}

local function splitUtf8Chars(str: string): { string }
	local chars: { string } = {}
	for _, codepoint in utf8.codes(str) do
		table.insert(chars, utf8.char(codepoint))
	end
	return chars
end

local PlatePreview3D = {}

local function isRareOrBetter(rarity: string): boolean
	return PlateRarityConfig.isRareOrBetter(rarity)
end

local function createShowcasePart(
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	parent: Instance
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cf
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function build3DVectorGlyph(
	parent: Instance,
	prefix: string,
	ch: string,
	centerX: number,
	centerY: number,
	zCenter: number,
	glyphW: number,
	glyphH: number,
	strokeThick: number,
	embossDepth: number,
	color: Color3
)
	local segs = GLYPH_SEGMENTS[ch]
	if not segs then
		return
	end
	for idx, seg in segs do
		local x1 = centerX - seg[1] * glyphW
		local y1 = centerY + seg[2] * glyphH
		local x2 = centerX - seg[3] * glyphW
		local y2 = centerY + seg[4] * glyphH
		local dx = x2 - x1
		local dy = y2 - y1
		local len = math.sqrt(dx * dx + dy * dy)
		if len > 0.001 then
			local angle = math.atan2(dy, dx)
			local midX = (x1 + x2) * 0.5
			local midY = (y1 + y2) * 0.5
			createShowcasePart(
				`{prefix}_{idx}`,
				Vector3.new(len + strokeThick * 0.72, strokeThick, embossDepth),
				CFrame.new(midX, midY, zCenter) * CFrame.Angles(0, 0, angle),
				color,
				parent
			)
		end
	end
end

local function build3DPlateText(
	model: Model,
	plate: PlateRecord,
	style: PlateStyles.PlateStyleSpec,
	plateWidth: number,
	plateHeight: number,
	plateThickness: number
)
	local embossDepth = math.clamp(plateHeight * 0.048, 0.018, 0.045)
	local zCenter = -(plateThickness * 0.5 + 0.004 + embossDepth * 0.5)
	local textColor = style.textColor

	local function uvToXY(u: number, v: number): (number, number)
		return -(u - 0.5) * plateWidth, (0.5 - v) * plateHeight
	end

	local letterChars = splitUtf8Chars(plate.letters)
	local digitChars = splitUtf8Chars(plate.digits)
	local mainSpecs: { { ch: string, u: number, v: number, w: number, h: number, thick: number } } = {
		{ ch = letterChars[1] or "А", u = 0.115, v = 0.575, w = plateWidth * 0.064, h = plateHeight * 0.46, thick = plateHeight * 0.088 },
		{ ch = digitChars[1] or "0", u = 0.213, v = 0.505, w = plateWidth * 0.072, h = plateHeight * 0.60, thick = plateHeight * 0.095 },
		{ ch = digitChars[2] or "0", u = 0.310, v = 0.505, w = plateWidth * 0.072, h = plateHeight * 0.60, thick = plateHeight * 0.095 },
		{ ch = digitChars[3] or "0", u = 0.407, v = 0.505, w = plateWidth * 0.072, h = plateHeight * 0.60, thick = plateHeight * 0.095 },
		{ ch = letterChars[2] or "А", u = 0.515, v = 0.575, w = plateWidth * 0.064, h = plateHeight * 0.46, thick = plateHeight * 0.088 },
		{ ch = letterChars[3] or "А", u = 0.621, v = 0.575, w = plateWidth * 0.064, h = plateHeight * 0.46, thick = plateHeight * 0.088 },
	}

	for idx, spec in mainSpecs do
		local cx, cy = uvToXY(spec.u, spec.v)
		build3DVectorGlyph(
			model,
			`ViewportMainGlyph_{idx}`,
			spec.ch,
			cx,
			cy,
			zCenter,
			spec.w,
			spec.h,
			spec.thick,
			embossDepth,
			textColor
		)
	end

	local regionChars = splitUtf8Chars(plate.region)
	local regCount = #regionChars
	if regCount > 0 then
		local regStepU = if regCount >= 3 then 0.062 else 0.082
		local regGlyphW = plateWidth * (if regCount >= 3 then 0.046 else 0.056)
		local regGlyphH = plateHeight * 0.38
		local regThick = plateHeight * (if regCount >= 3 then 0.064 else 0.072)
		local regCenterU = 0.838
		for i, ch in regionChars do
			local u = regCenterU + (i - (regCount + 1) * 0.5) * regStepU
			local cx, cy = uvToXY(u, 0.355)
			build3DVectorGlyph(
				model,
				`ViewportRegGlyph_{i}`,
				ch,
				cx,
				cy,
				zCenter,
				regGlyphW,
				regGlyphH,
				regThick,
				embossDepth * 0.85,
				textColor
			)
		end
	end

	if style.showRus then
		local rusChars = { "R", "U", "S" }
		local rusCenterU = if style.showFlag then 0.778 else 0.850
		local rusStepU = 0.029
		for i, ch in rusChars do
			local u = rusCenterU + (i - 2) * rusStepU
			local cx, cy = uvToXY(u, 0.765)
			build3DVectorGlyph(
				model,
				`ViewportRusGlyph_{i}`,
				ch,
				cx,
				cy,
				zCenter,
				plateWidth * 0.022,
				plateHeight * 0.14,
				plateHeight * 0.028,
				embossDepth * 0.7,
				textColor
			)
		end
	end
end

--- Builds a hybrid 3D ViewportFrame + 2D GOST strip plate preview component.
function PlatePreview3D.create(options: {
	parent: Instance?,
	size: UDim2?,
	layoutOrder: number?,
}): PlatePreviewHandle
	local frame = Instance.new("Frame")
	frame.Name = "PlatePreview3D"
	frame.Size = options.size or UDim2.new(1, 0, 0, 184)
	frame.BackgroundColor3 = Theme.Colors.Background
	frame.BorderSizePixel = 0
	frame.ClipsDescendants = true
	frame.LayoutOrder = options.layoutOrder or 0

	Theme.addCorner(frame, Theme.Radii.Medium)
	local stroke = Theme.addStroke(frame, Theme.Colors.BorderLight, 1.5, 0.15)

	-- Subtle sunburst glow behind Rare+ 3D showcase
	local sunburstSlot = Instance.new("Frame")
	sunburstSlot.Name = "SunburstSlot"
	sunburstSlot.AnchorPoint = Vector2.new(0.5, 0.5)
	sunburstSlot.Position = UDim2.fromScale(0.5, 0.42)
	sunburstSlot.Size = UDim2.fromOffset(220, 220)
	sunburstSlot.BackgroundTransparency = 1
	sunburstSlot.BorderSizePixel = 0
	sunburstSlot.Visible = false
	sunburstSlot.ZIndex = 1
	sunburstSlot.Parent = frame

	-- Top-left explicit rarity pill (color is never the sole carrier)
	local rarityPill = Instance.new("Frame")
	rarityPill.Name = "RarityPill"
	rarityPill.Position = UDim2.fromOffset(10, 8)
	rarityPill.Size = UDim2.fromOffset(0, 22)
	rarityPill.AutomaticSize = Enum.AutomaticSize.X
	rarityPill.BackgroundColor3 = Theme.Colors.SurfaceElevated
	rarityPill.BorderSizePixel = 0
	rarityPill.Visible = false
	rarityPill.ZIndex = 4
	Theme.addCorner(rarityPill, Theme.Radii.Small)
	local pillStroke = Theme.addStroke(rarityPill, Theme.Colors.BorderLight, 1, 0.1)
	Theme.addPadding(rarityPill, 2, 8)
	rarityPill.Parent = frame

	local rarityPillLabel = Instance.new("TextLabel")
	rarityPillLabel.Name = "Label"
	rarityPillLabel.BackgroundTransparency = 1
	rarityPillLabel.AutomaticSize = Enum.AutomaticSize.X
	rarityPillLabel.Size = UDim2.fromScale(0, 1)
	rarityPillLabel.Text = ""
	rarityPillLabel.TextColor3 = Theme.Colors.TextPrimary
	rarityPillLabel.Font = Theme.Fonts.Bold
	rarityPillLabel.TextSize = 10
	rarityPillLabel.ZIndex = 4
	rarityPillLabel.Parent = rarityPill

	-- 3D ViewportFrame stage
	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "Viewport3D"
	viewport.Position = UDim2.fromOffset(0, 4)
	viewport.Size = UDim2.new(1, 0, 1, -72)
	viewport.BackgroundTransparency = 1
	viewport.BorderSizePixel = 0
	viewport.Ambient = Color3.fromRGB(168, 178, 196)
	viewport.LightColor = Color3.fromRGB(255, 250, 242)
	viewport.LightDirection = Vector3.new(-0.35, -0.45, 0.82).Unit
	viewport.ZIndex = 2
	viewport.Parent = frame

	local worldModel = Instance.new("WorldModel")
	worldModel.Name = "PreviewWorld"
	worldModel.Parent = viewport

	local camera = Instance.new("Camera")
	camera.Name = "PreviewCamera"
	camera.FieldOfView = 28
	camera.Parent = viewport
	viewport.CurrentCamera = camera

	-- Crisp 2D GOST R 50577 strip at bottom
	local gostSlot = Instance.new("Frame")
	gostSlot.Name = "GostFaceSlot"
	gostSlot.AnchorPoint = Vector2.new(0.5, 1)
	gostSlot.Position = UDim2.new(0.5, 0, 1, -8)
	gostSlot.Size = UDim2.new(1, -20, 0, 58)
	gostSlot.BackgroundTransparency = 1
	gostSlot.BorderSizePixel = 0
	gostSlot.ZIndex = 3
	gostSlot.Parent = frame

	local currentModel: Model? = nil
	local currentSunburst: GuiObject? = nil
	local isActive = true
	local isDestroyed = false
	local elapsed = 0
	local plateWidth = PlateStyles.WALL_PLATE_WIDTH
	local plateHeight = plateWidth / PlateStyles.ASPECT_RATIO
	local plateThickness = 0.075
	local camDist = 6.5

	local function recomputeCameraDistance()
		local absSize = viewport.AbsoluteSize
		local absW = if absSize.X > 0 then absSize.X else 320
		local absH = if absSize.Y > 0 then absSize.Y else 112
		local aspect = math.max(1.2, absW / math.max(1, absH))
		local halfFovY = math.rad(camera.FieldOfView * 0.5)
		local tanY = math.tan(halfFovY)
		local tanX = tanY * aspect
		local halfW = (plateWidth * 1.12) * 0.5
		local halfH = (plateHeight * 1.30) * 0.5
		camDist = math.max(halfH / tanY, halfW / tanX) * 1.24
	end

	local function applyCameraPose()
		local yaw = math.sin(elapsed * 1.05) * math.rad(12)
		local pitch = math.sin(elapsed * 0.72) * math.rad(3.5)
		local camPos = (CFrame.Angles(pitch, yaw, 0) * Vector3.new(0, 0, -camDist))
		camera.CFrame = CFrame.lookAt(camPos, Vector3.new(0, 0, 0))
	end

	local sizeConn = viewport:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		recomputeCameraDistance()
		applyCameraPose()
	end)

	local function isEffectivelyVisible(): boolean
		if not frame.Visible or not frame:IsDescendantOf(game) then
			return false
		end
		local ancestor: Instance? = frame.Parent
		while ancestor do
			if ancestor:IsA("GuiObject") then
				if not ancestor.Visible then
					return false
				end
			elseif ancestor:IsA("LayerCollector") then
				return ancestor.Enabled
			end
			ancestor = ancestor.Parent
		end
		return true
	end

	local renderConn: RBXScriptConnection? = RunService.RenderStepped:Connect(function(dt: number)
		if isDestroyed or not isActive or not currentModel or not isEffectivelyVisible() then
			return
		end
		elapsed += math.min(dt, 0.1)
		applyCameraPose()
	end)

	local function clearVisuals()
		if currentModel then
			currentModel:Destroy()
			currentModel = nil
		end
		for _, child in gostSlot:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		if currentSunburst then
			currentSunburst:Destroy()
			currentSunburst = nil
		end
		sunburstSlot.Visible = false
	end

	local function setPlate(plate: PlateRecord?)
		if isDestroyed then
			return
		end
		clearVisuals()

		if not plate then
			rarityPill.Visible = false
			stroke.Color = Theme.Colors.BorderLight
			stroke.Transparency = 0.15
			return
		end

		local style = PlateStyles.get(plate.plateType)
		local rarityColor = Theme.getRarityColor(plate.rarity)
		local raritySpec = EconomyConfig.RARITIES[plate.rarity]
		local rarityName = if raritySpec then raritySpec.displayName else plate.rarity
		local highRarity = isRareOrBetter(plate.rarity)

		stroke.Color = rarityColor
		stroke.Transparency = if highRarity then 0.08 else 0.25

		rarityPill.Visible = true
		rarityPill.BackgroundColor3 = Theme.Colors.SurfaceElevated
		pillStroke.Color = rarityColor
		rarityPillLabel.Text = string.upper(rarityName)
		rarityPillLabel.TextColor3 = Theme.getReadableRarityTextColor(plate.rarity, Theme.Colors.SurfaceElevated)

		if highRarity then
			local burst = UiIcons.create("fx_sunburst", UDim2.fromScale(1, 1), rarityColor)
			burst.AnchorPoint = Vector2.new(0.5, 0.5)
			burst.Position = UDim2.fromScale(0.5, 0.5)
			burst.ZIndex = 1
			if burst:IsA("ImageLabel") then
				burst.ImageTransparency = 0.72
			end
			burst.Parent = sunburstSlot
			currentSunburst = burst
			sunburstSlot.Visible = true
		end

		-- Build 3D model inside WorldModel and patch SurfaceGui parts for ViewportFrame
		local model = PlateModelBuilder.build({
			name = "PreviewPlate",
			letters = plate.letters,
			digits = plate.digits,
			region = plate.region,
			rarity = plate.rarity,
			plateType = plate.plateType,
			width = plateWidth,
			thickness = plateThickness,
			cframe = CFrame.new(0, 0, 0),
			includeBolts = true,
			highDetail = true,
			emitPointLight = false,
			parent = worldModel,
		})

		for _, desc in model:GetDescendants() do
			if string.sub(desc.Name, 1, 17) == "PlateEmbossLayer_" then
				desc:Destroy()
			end
		end

		local faceCanvas = model:FindFirstChild("PlateFaceCanvas")
		if faceCanvas and faceCanvas:IsA("BasePart") then
			faceCanvas.Size = Vector3.new(plateWidth * 0.982, plateHeight * 0.912, 0.004)
			faceCanvas.Transparency = 0
			faceCanvas.Color = style.backgroundColor
			faceCanvas.Material = Enum.Material.SmoothPlastic
		end

		-- 3D colored region box (e.g. Transit yellow box)
		if style.regionBoxColor then
			local regCenterX = -(plateWidth * 0.992 * (0.864 - 0.5))
			local regZ = -(plateThickness / 2 + 0.0042)
			createShowcasePart(
				"ViewportRegionBox",
				Vector3.new(plateWidth * 0.252, plateHeight * 0.90, 0.003),
				CFrame.new(regCenterX, 0, regZ),
				style.regionBoxColor,
				model
			)
		end

		-- 3D tricolor flag stripes in bottom-right region box (strictly in front of ViewportRegionBox)
		if style.showFlag then
			local flagCenterX = -(plateWidth * (0.898 - 0.5))
			local flagCenterY = -(plateHeight * (0.761 - 0.5))
			local flagW = plateWidth * 0.115
			local flagH = plateHeight * 0.195
			local stripeH = flagH / 3
			local flagOutlineZ = -(plateThickness / 2 + 0.0068)
			local flagStripeZ = -(plateThickness / 2 + 0.0086)

			createShowcasePart(
				"ViewportFlagOutline",
				Vector3.new(flagW + 0.018, flagH + 0.018, 0.002),
				CFrame.new(flagCenterX, flagCenterY, flagOutlineZ),
				Color3.fromRGB(22, 24, 28),
				model
			)

			for idx, bandColor in TRICOLOR_BANDS do
				local yOffset = (2 - idx) * stripeH
				createShowcasePart(
					`ViewportFlagStripe_{idx}`,
					Vector3.new(flagW, stripeH, 0.002),
					CFrame.new(flagCenterX, flagCenterY + yOffset, flagStripeZ),
					bandColor,
					model
				)
			end
		end

		-- 3D embossed characters (ViewportFrame does not render SurfaceGuis)
		build3DPlateText(model, plate, style, plateWidth, plateHeight, plateThickness)

		currentModel = model
		elapsed = 0
		recomputeCameraDistance()
		applyCameraPose()

		-- Build 2D GOST strip
		local face = PlateGuiBuilder.buildFace(gostSlot, {
			letters = plate.letters,
			digits = plate.digits,
			region = plate.region,
			plateType = plate.plateType,
			renderMode = "Full",
			glyphStrokeThickness = 0,
			showBoltHoles = false,
			showHolograms = true,
			borderThicknessScale = 3.0,
		})
		face.AnchorPoint = Vector2.new(0.5, 0.5)
		face.Position = UDim2.fromScale(0.5, 0.5)

		local aspect = Instance.new("UIAspectRatioConstraint")
		aspect.AspectRatio = PlateStyles.ASPECT_RATIO
		aspect.AspectType = Enum.AspectType.FitWithinMaxSize
		aspect.Parent = face
	end

	local function setActive(active: boolean)
		isActive = active
	end

	local ancestryConn: RBXScriptConnection? = nil
	local wasInDataModel = frame:IsDescendantOf(game)

	local function destroy()
		if isDestroyed then
			return
		end
		isDestroyed = true
		if renderConn then
			renderConn:Disconnect()
			renderConn = nil
		end
		sizeConn:Disconnect()
		if ancestryConn then
			ancestryConn:Disconnect()
			ancestryConn = nil
		end
		clearVisuals()
		if frame.Parent then
			frame:Destroy()
		end
	end

	ancestryConn = frame.AncestryChanged:Connect(function()
		if frame:IsDescendantOf(game) then
			wasInDataModel = true
		elseif wasInDataModel then
			destroy()
		end
	end)

	if options.parent then
		frame.Parent = options.parent
		wasInDataModel = frame:IsDescendantOf(game)
	end

	recomputeCameraDistance()
	applyCameraPose()

	return {
		frame = frame,
		setPlate = setPlate,
		setActive = setActive,
		destroy = destroy,
	}
end

return PlatePreview3D
