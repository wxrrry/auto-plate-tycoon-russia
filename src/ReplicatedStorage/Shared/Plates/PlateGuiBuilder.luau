--!strict
--[[
	PlateGuiBuilder: Authentic Russian GOST R 50577-2018 license plate layout renderer
	shared across both 3D PlateModelBuilder (as BaseOnly + multi-layer volumetric EmbossLayer)
	and 2D UI PlateCards (Full stamped effect with edge highlight & subtle depth shadow).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PlatesFolder = Shared:WaitForChild("Plates")
local PlateFormatter = require(PlatesFolder:WaitForChild("PlateFormatter") :: ModuleScript)
local PlateStyles = require(PlatesFolder:WaitForChild("PlateStyles") :: ModuleScript)

export type RenderMode = "Full" | "BaseOnly" | "EmbossLayer"

export type FaceOptions = {
	letters: string,
	digits: string,
	region: string,
	plateType: string?,
	renderMode: RenderMode?,
	layerColor: Color3?,
	glyphStrokeThickness: number?,
	showBoltHoles: boolean?,
	showHolograms: boolean?,
	borderThicknessScale: number?,
}

local PlateGuiBuilder = {}

local GOST_FONT = Font.fromEnum(Enum.Font.RobotoCondensed)
local GOST_FONT_BOLD = Font.new(GOST_FONT.Family, Enum.FontWeight.Bold, Enum.FontStyle.Normal)

local function addGlyphStroke(label: TextLabel, color: Color3, thickness: number)
	if thickness <= 0 then
		return
	end
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Parent = label
end

local function createCenteredGlyph(
	parent: GuiObject,
	name: string,
	text: string,
	centerPosScale: UDim2,
	sizeScale: UDim2,
	color: Color3,
	zIndex: number,
	strokeThickness: number,
	transparency: number?
): TextLabel
	local lbl = Instance.new("TextLabel")
	lbl.Name = name
	lbl.BackgroundTransparency = 1
	lbl.AnchorPoint = Vector2.new(0.5, 0.5)
	lbl.Position = centerPosScale
	lbl.Size = sizeScale
	lbl.Text = text
	lbl.TextColor3 = color
	lbl.TextTransparency = transparency or 0
	lbl.FontFace = GOST_FONT_BOLD
	lbl.TextScaled = true
	lbl.TextXAlignment = Enum.TextXAlignment.Center
	lbl.TextYAlignment = Enum.TextYAlignment.Center
	lbl.ZIndex = zIndex
	lbl.Parent = parent

	if strokeThickness > 0 and (transparency or 0) < 0.5 then
		addGlyphStroke(lbl, color, strokeThickness)
	end
	return lbl
end

local function createStampedGlyph(
	parent: GuiObject,
	name: string,
	text: string,
	centerPosScale: UDim2,
	sizeScale: UDim2,
	color: Color3,
	style: PlateStyles.PlateStyleSpec,
	strokeThickness: number,
	add2dEmbossShadow: boolean
)
	if add2dEmbossShadow then
		createCenteredGlyph(
			parent,
			`{name}_Bevel`,
			text,
			UDim2.new(centerPosScale.X.Scale + 0.002, 0, centerPosScale.Y.Scale + 0.012, 0),
			sizeScale,
			style.embossSideColor,
			3,
			0,
			0.68
		)
	end

	createCenteredGlyph(parent, name, text, centerPosScale, sizeScale, color, 4, strokeThickness, 0)
end

local function createBoltHole(parent: GuiObject, xScale: number, style: PlateStyles.PlateStyleSpec)
	local hole = Instance.new("Frame")
	hole.Name = "BoltHole"
	hole.AnchorPoint = Vector2.new(0.5, 0.5)
	hole.Position = UDim2.fromScale(xScale, 0.5)
	hole.Size = UDim2.fromScale(0.015, 0.072)
	hole.BackgroundColor3 = Color3.fromRGB(44, 48, 54)
	hole.BorderSizePixel = 0
	hole.ZIndex = 4

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = hole

	local stroke = Instance.new("UIStroke")
	stroke.Color = style.metalBackColor
	stroke.Thickness = 1.1
	stroke.Parent = hole

	hole.Parent = parent
end

local function createTricolorFlag(parent: GuiObject, borderThick: number)
	local flag = Instance.new("Frame")
	flag.Name = "TricolorFlag"
	flag.BackgroundTransparency = 1
	flag.Position = UDim2.fromScale(0.52, 0.14)
	flag.Size = UDim2.fromScale(0.42, 0.70)
	flag.ZIndex = 3
	flag.Parent = parent

	-- Crisp GOST border around the tricolor flag
	local frameStroke = Instance.new("UIStroke")
	frameStroke.Color = Color3.fromRGB(22, 24, 28)
	frameStroke.Thickness = math.max(1, borderThick * 0.42)
	frameStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	frameStroke.Transparency = 0.08
	frameStroke.Parent = flag

	local bands = {
		Color3.fromRGB(255, 255, 255),
		Color3.fromRGB(0, 57, 166),
		Color3.fromRGB(213, 43, 30),
	}
	for idx, col in bands do
		local band = Instance.new("Frame")
		band.Name = `Stripe_{idx}`
		band.BackgroundColor3 = col
		band.BorderSizePixel = 0
		band.Position = UDim2.fromScale(0, (idx - 1) / 3)
		band.Size = UDim2.fromScale(1, 1 / 3 + 0.008)
		band.ZIndex = 3
		band.Parent = flag
	end
end

local function populateCharacters(
	container: GuiObject,
	options: FaceOptions,
	style: PlateStyles.PlateStyleSpec,
	glyphColor: Color3,
	strokeThick: number,
	add2dEmboss: boolean
)
	local letters = PlateFormatter.splitLetters(options.letters)
	local l1 = letters[1] or "А"
	local l2 = letters[2] or "А"
	local l3 = letters[3] or "А"
	local digits = options.digits or "001"
	local d1 = string.sub(digits, 1, 1)
	local d2 = string.sub(digits, 2, 2)
	local d3 = string.sub(digits, 3, 3)
	local region = options.region or "77"

	-- Wide bounding boxes ensure TextScaled scales by height (full GOST height) instead of clamping to narrow slot widths
	local digitSize = UDim2.fromScale(0.18, 0.96)
	local letterSize = UDim2.fromScale(0.16, 0.74)
	local digitCenterY = 0.52
	local letterCenterY = 0.59

	-- First lowered small letter (clear of left mounting bolt at 0.048)
	createStampedGlyph(
		container,
		"Letter1",
		l1,
		UDim2.fromScale(0.122, letterCenterY),
		letterSize,
		glyphColor,
		style,
		strokeThick,
		add2dEmboss
	)

	-- Three tall central digits spanning top-to-bottom within the stamped GOST border
	createStampedGlyph(
		container,
		"Digit1",
		d1,
		UDim2.fromScale(0.228, digitCenterY),
		digitSize,
		glyphColor,
		style,
		strokeThick,
		add2dEmboss
	)
	createStampedGlyph(
		container,
		"Digit2",
		d2,
		UDim2.fromScale(0.330, digitCenterY),
		digitSize,
		glyphColor,
		style,
		strokeThick,
		add2dEmboss
	)
	createStampedGlyph(
		container,
		"Digit3",
		d3,
		UDim2.fromScale(0.432, digitCenterY),
		digitSize,
		glyphColor,
		style,
		strokeThick,
		add2dEmboss
	)

	-- Two trailing lowered letters matching Letter1 baseline
	createStampedGlyph(
		container,
		"Letter2",
		l2,
		UDim2.fromScale(0.538, letterCenterY),
		letterSize,
		glyphColor,
		style,
		strokeThick,
		add2dEmboss
	)
	createStampedGlyph(
		container,
		"Letter3",
		l3,
		UDim2.fromScale(0.642, letterCenterY),
		letterSize,
		glyphColor,
		style,
		strokeThick,
		add2dEmboss
	)

	-- Right region section (x = 0.742 .. 0.965)
	local regionBox = Instance.new("Frame")
	regionBox.Name = "RegionSection"
	regionBox.BackgroundTransparency = 1
	regionBox.Position = UDim2.fromScale(0.742, 0.06)
	regionBox.Size = UDim2.fromScale(0.223, 0.88)
	regionBox.ZIndex = 3
	regionBox.Parent = container

	local isThreeDigitRegion = #region >= 3
	createStampedGlyph(
		regionBox,
		"RegionDigits",
		region,
		UDim2.fromScale(0.50, 0.35),
		UDim2.fromScale(if isThreeDigitRegion then 0.98 else 0.90, 0.68),
		glyphColor,
		style,
		0,
		add2dEmboss
	)

	if style.showRus then
		local footer = Instance.new("Frame")
		footer.Name = "RegionFooter"
		footer.BackgroundTransparency = 1
		footer.Position = UDim2.fromScale(0.03, 0.65)
		footer.Size = UDim2.fromScale(0.94, 0.29)
		footer.ZIndex = 3
		footer.Parent = regionBox

		createStampedGlyph(
			footer,
			"RusLabel",
			"RUS",
			UDim2.fromScale(if style.showFlag then 0.25 else 0.50, 0.50),
			UDim2.fromScale(if style.showFlag then 0.48 else 0.96, 0.95),
			glyphColor,
			style,
			0,
			false
		)
	end
end

--- Builds an authentic GOST R 50577-2018 plate face (or standalone volumetric emboss layer).
function PlateGuiBuilder.buildFace(container: Instance, options: FaceOptions): Frame
	local style = PlateStyles.get(options.plateType)
	local mode: RenderMode = options.renderMode or "Full"
	local glyphColor = options.layerColor or style.textColor
	local borderThick = options.borderThicknessScale or 2.2
	local glyphStroke = options.glyphStrokeThickness or 0

	local root = Instance.new("Frame")
	root.Name = if mode == "EmbossLayer" then "GostEmbossLayer" else "GostPlateFace"
	root.Size = UDim2.fromScale(1, 1)
	root.BorderSizePixel = 0

	if mode == "EmbossLayer" then
		root.BackgroundTransparency = 1
		root.ClipsDescendants = false

		local embossFilm = Instance.new("Frame")
		embossFilm.Name = "EmbossFilmSpace"
		embossFilm.AnchorPoint = Vector2.new(0.5, 0.5)
		embossFilm.Position = UDim2.fromScale(0.5, 0.5)
		embossFilm.Size = UDim2.fromScale(0.992, 0.968)
		embossFilm.BackgroundTransparency = 1
		embossFilm.Parent = root

		populateCharacters(embossFilm, options, style, glyphColor, glyphStroke, false)
		root.Parent = container
		return root
	end

	-- Outer stamped aluminum edge visible around the black GOST rim
	root.BackgroundColor3 = style.metalBackColor
	root.ClipsDescendants = true

	local rootCorner = Instance.new("UICorner")
	rootCorner.CornerRadius = UDim.new(PlateStyles.CORNER_RADIUS_RATIO, 0)
	rootCorner.Parent = root

	-- Inner retroreflective plate film inset inside the aluminum bezel
	local film = Instance.new("Frame")
	film.Name = "PlateFilm"
	film.AnchorPoint = Vector2.new(0.5, 0.5)
	film.Position = UDim2.fromScale(0.5, 0.5)
	film.Size = UDim2.fromScale(0.992, 0.968)
	film.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	film.BorderSizePixel = 0
	film.ClipsDescendants = true
	film.ZIndex = 1
	film.Parent = root

	local filmCorner = Instance.new("UICorner")
	filmCorner.CornerRadius = UDim.new(PlateStyles.CORNER_RADIUS_RATIO * 0.90, 0)
	filmCorner.Parent = film

	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, style.backgroundColor),
		ColorSequenceKeypoint.new(0.70, style.backgroundColor),
		ColorSequenceKeypoint.new(1, style.sheenBottomColor),
	})
	grad.Parent = film

	-- Subtle inner drop-shadow cast by the raised stamped rim onto the white film
	local bevelShadow = Instance.new("Frame")
	bevelShadow.Name = "InnerBevelShadow"
	bevelShadow.AnchorPoint = Vector2.new(0.5, 0.5)
	bevelShadow.Position = UDim2.fromScale(0.5, 0.5)
	bevelShadow.Size = UDim2.fromScale(0.992, 0.970)
	bevelShadow.BackgroundTransparency = 1
	bevelShadow.ZIndex = 2
	bevelShadow.Parent = film

	local bevelCorner = Instance.new("UICorner")
	bevelCorner.CornerRadius = UDim.new(PlateStyles.CORNER_RADIUS_RATIO * 0.85, 0)
	bevelCorner.Parent = bevelShadow

	local bevelStroke = Instance.new("UIStroke")
	bevelStroke.Color = Color3.fromRGB(20, 24, 32)
	bevelStroke.Thickness = math.max(1.5, borderThick * 1.2)
	bevelStroke.Transparency = 0.86
	bevelStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	bevelStroke.Parent = bevelShadow

	-- Optional region box tint (Transit Type 15)
	if style.regionBoxColor then
		local regBg = Instance.new("Frame")
		regBg.Name = "RegionHighlight"
		regBg.BackgroundColor3 = style.regionBoxColor
		regBg.BorderSizePixel = 0
		regBg.Position = UDim2.fromScale(0.735, 0.02)
		regBg.Size = UDim2.fromScale(0.260, 0.96)
		regBg.ZIndex = 1
		regBg.Parent = film
	end

	-- Faint diagonal "RUS" security hologram watermarks
	if options.showHolograms ~= false then
		for idx, xPos in { 0.16, 0.42, 0.66, 0.88 } do
			local holo = Instance.new("TextLabel")
			holo.Name = `Holo_{idx}`
			holo.BackgroundTransparency = 1
			holo.AnchorPoint = Vector2.new(0.5, 0.5)
			holo.Position = UDim2.fromScale(xPos, if idx % 2 == 0 then 0.35 else 0.65)
			holo.Size = UDim2.fromScale(0.09, 0.18)
			holo.Rotation = -25
			holo.Text = "RUS"
			holo.TextColor3 = style.textColor
			holo.TextTransparency = 0.94
			holo.FontFace = GOST_FONT_BOLD
			holo.TextScaled = true
			holo.ZIndex = 2
			holo.Parent = film
		end
	end

	-- Base vertical GOST divider (sits seamlessly under the 3D divider or forms the 2D divider)
	local divider = Instance.new("Frame")
	divider.Name = "GostDivider"
	divider.BackgroundColor3 = style.dividerColor
	divider.BorderSizePixel = 0
	divider.Position = UDim2.fromScale(0.728, 0.02)
	divider.Size = UDim2.fromScale(0.011, 0.96)
	divider.ZIndex = 4
	divider.Parent = film

	-- Flag stays printed flat on the plate film even when digits are extruded in 3D
	if style.showFlag then
		local flagContainer = Instance.new("Frame")
		flagContainer.Name = "FlagSection"
		flagContainer.BackgroundTransparency = 1
		flagContainer.Position = UDim2.fromScale(0.742, 0.06)
		flagContainer.Size = UDim2.fromScale(0.223, 0.88)
		flagContainer.ZIndex = 3
		flagContainer.Parent = film

		local footer = Instance.new("Frame")
		footer.Name = "FlagFooter"
		footer.BackgroundTransparency = 1
		footer.Position = UDim2.fromScale(0.03, 0.65)
		footer.Size = UDim2.fromScale(0.94, 0.29)
		footer.ZIndex = 3
		footer.Parent = flagContainer

		createTricolorFlag(footer, borderThick)
	end

	-- Optional 2D bolt holes at GOST 470mm spacing
	if options.showBoltHoles ~= false then
		createBoltHole(film, 0.5 - PlateStyles.BOLT_OFFSET_X_RATIO, style)
		createBoltHole(film, 0.5 + PlateStyles.BOLT_OFFSET_X_RATIO, style)
	end

	-- In Full (2D UI) mode, render crisp raised-looking GOST perimeter border & cleanly spaced characters
	if mode == "Full" then
		local rim = Instance.new("Frame")
		rim.Name = "StampedRim"
		rim.AnchorPoint = Vector2.new(0.5, 0.5)
		rim.Position = UDim2.fromScale(0.5, 0.5)
		rim.Size = UDim2.fromScale(0.980, 0.916)
		rim.BackgroundTransparency = 1
		rim.ZIndex = 5
		rim.Parent = root

		local rimCorner = Instance.new("UICorner")
		rimCorner.CornerRadius = UDim.new(PlateStyles.CORNER_RADIUS_RATIO * 0.84, 0)
		rimCorner.Parent = rim

		local rimStroke = Instance.new("UIStroke")
		rimStroke.Color = style.borderColor
		rimStroke.Thickness = borderThick
		rimStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		rimStroke.Parent = rim

		populateCharacters(film, options, style, glyphColor, glyphStroke, true)
	end

	root.Parent = container
	return root
end

return table.freeze(PlateGuiBuilder)
