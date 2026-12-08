--!strict
--[[
	PlateGuiBuilder: Authentic Russian GOST R 50577-2018 license plate layout renderer
	matched 1-to-1 to auto-nomera.ru/generator-nomerov using the RoadNumbers 2.0 glyph atlas.
	Shared across both 3D PlateModelBuilder (BaseOnly + volumetric EmbossLayer) and
	2D UI PlateCards (Full double-window embossed metallic border & stamped relief).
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

type GlyphRect = {
	ox: number,
	oy: number,
	w: number,
	h: number,
	aspect: number,
}

local PlateGuiBuilder = {}

local ROAD_NUMBERS_ATLAS_ID = "rbxassetid://85369473111932"

local GLYPH_RECTS: { [string]: GlyphRect } = {
	["0"] = { ox = 78, oy = 58, w = 67, h = 108, aspect = 0.6204 },
	["1"] = { ox = 285, oy = 59, w = 53, h = 106, aspect = 0.5000 },
	["2"] = { ox = 480, oy = 59, w = 64, h = 106, aspect = 0.6038 },
	["3"] = { ox = 680, oy = 58, w = 64, h = 107, aspect = 0.5981 },
	["4"] = { ox = 880, oy = 59, w = 63, h = 106, aspect = 0.5943 },
	["5"] = { ox = 78, oy = 258, w = 67, h = 107, aspect = 0.6262 },
	["6"] = { ox = 278, oy = 258, w = 67, h = 107, aspect = 0.6262 },
	["7"] = { ox = 479, oy = 259, w = 65, h = 106, aspect = 0.6132 },
	["8"] = { ox = 677, oy = 258, w = 70, h = 107, aspect = 0.6542 },
	["9"] = { ox = 878, oy = 258, w = 67, h = 107, aspect = 0.6262 },
	["А"] = { ox = 79, oy = 471, w = 66, h = 82, aspect = 0.8049 },
	["В"] = { ox = 282, oy = 470, w = 60, h = 84, aspect = 0.7143 },
	["Е"] = { ox = 487, oy = 470, w = 50, h = 83, aspect = 0.6024 },
	["К"] = { ox = 682, oy = 470, w = 59, h = 83, aspect = 0.7108 },
	["М"] = { ox = 877, oy = 469, w = 69, h = 85, aspect = 0.8118 },
	["Н"] = { ox = 80, oy = 670, w = 64, h = 84, aspect = 0.7619 },
	["О"] = { ox = 276, oy = 670, w = 71, h = 83, aspect = 0.8554 },
	["Р"] = { ox = 483, oy = 670, w = 58, h = 84, aspect = 0.6905 },
	["С"] = { ox = 682, oy = 671, w = 59, h = 82, aspect = 0.7195 },
	["Т"] = { ox = 878, oy = 670, w = 68, h = 84, aspect = 0.8095 },
	["У"] = { ox = 81, oy = 869, w = 62, h = 85, aspect = 0.7294 },
	["Х"] = { ox = 280, oy = 870, w = 64, h = 84, aspect = 0.7619 },
	["R"] = { ox = 474, oy = 858, w = 76, h = 107, aspect = 0.7103 },
	["U"] = { ox = 674, oy = 858, w = 76, h = 108, aspect = 0.7037 },
	["S"] = { ox = 878, oy = 858, w = 68, h = 108, aspect = 0.6296 },
}

local LATIN_TO_CYRILLIC: { [string]: string } = {
	A = "А",
	B = "В",
	E = "Е",
	K = "К",
	M = "М",
	H = "Н",
	O = "О",
	P = "Р",
	C = "С",
	T = "Т",
	Y = "У",
	X = "Х",
}

local GOST_FONT_BOLD = Font.fromEnum(Enum.Font.Roboto)

local function resolveGlyphRect(ch: string): GlyphRect?
	local mapped = LATIN_TO_CYRILLIC[ch] or ch
	return GLYPH_RECTS[mapped]
end

local function createAtlasImage(
	parent: GuiObject,
	name: string,
	rect: GlyphRect,
	anchorPoint: Vector2,
	posScale: UDim2,
	sizeScale: UDim2,
	color: Color3,
	zIndex: number,
	transparency: number
): ImageLabel
	local img = Instance.new("ImageLabel")
	img.Name = name
	img.BackgroundTransparency = 1
	img.BorderSizePixel = 0
	img.AnchorPoint = anchorPoint
	img.Position = posScale
	img.Size = sizeScale
	img.Image = ROAD_NUMBERS_ATLAS_ID
	img.ImageRectOffset = Vector2.new(rect.ox, rect.oy)
	img.ImageRectSize = Vector2.new(rect.w, rect.h)
	img.ScaleType = Enum.ScaleType.Stretch
	img.ImageColor3 = color
	img.ImageTransparency = transparency
	img.ZIndex = zIndex
	img.Parent = parent
	return img
end

local function createRoadGlyph(
	parent: GuiObject,
	name: string,
	ch: string,
	anchorPoint: Vector2,
	posScale: UDim2,
	heightScale: number,
	containerAspect: number,
	xSquish: number,
	color: Color3,
	embossStyle: "None" | "ShadowOnly" | "FullRelief"
)
	local rect = resolveGlyphRect(ch)
	if not rect then
		return
	end

	local widthScale = (heightScale * rect.aspect * xSquish) / containerAspect
	local sizeScale = UDim2.fromScale(widthScale, heightScale)

	if embossStyle == "ShadowOnly" then
		createAtlasImage(
			parent,
			`{name}_StampedShadow`,
			rect,
			anchorPoint,
			UDim2.new(posScale.X.Scale + 0.003, 0, posScale.Y.Scale + 0.014, 0),
			sizeScale,
			Color3.fromRGB(78, 84, 94),
			3,
			0.62
		)
		return
	end

	if embossStyle == "FullRelief" then
		createAtlasImage(
			parent,
			`{name}_Shadow`,
			rect,
			anchorPoint,
			UDim2.new(posScale.X.Scale + 0.004, 0, posScale.Y.Scale + 0.018, 0),
			sizeScale,
			Color3.fromRGB(84, 90, 100),
			3,
			0.60
		)
	end

	createAtlasImage(parent, name, rect, anchorPoint, posScale, sizeScale, color, 5, 0)
end

local function createBoltHole(parent: GuiObject, xScale: number, style: PlateStyles.PlateStyleSpec)
	local hole = Instance.new("Frame")
	hole.Name = "BoltHole"
	hole.AnchorPoint = Vector2.new(0.5, 0.5)
	hole.Position = UDim2.fromScale(xScale, 0.50)
	hole.Size = UDim2.fromScale(0.0105, 0.049)
	hole.BackgroundColor3 = Color3.fromRGB(238, 241, 246)
	hole.BorderSizePixel = 0
	hole.ZIndex = 4

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = hole

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(110, 116, 126):Lerp(style.borderColor, 0.25)
	stroke.Thickness = 1.0
	stroke.Parent = hole

	hole.Parent = parent
end

local function createTricolorFlag(parent: GuiObject, borderThick: number)
	local flag = Instance.new("Frame")
	flag.Name = "TricolorFlag"
	flag.BackgroundTransparency = 1
	flag.Position = UDim2.fromScale(0.56, 0.13)
	flag.Size = UDim2.fromScale(0.36, 0.74)
	flag.ZIndex = 3
	flag.Parent = parent

	local flagAspect = Instance.new("UIAspectRatioConstraint")
	flagAspect.AspectRatio = 1.55
	flagAspect.AspectType = Enum.AspectType.FitWithinMaxSize
	flagAspect.Parent = flag

	local frameStroke = Instance.new("UIStroke")
	frameStroke.Color = Color3.fromRGB(18, 20, 24)
	frameStroke.Thickness = math.max(1, borderThick * 0.44)
	frameStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	frameStroke.Transparency = 0.05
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

local function addCleanRetroreflectiveFilm(
	surface: GuiObject,
	style: PlateStyles.PlateStyleSpec,
	includeSmallGlint: boolean,
	addInnerShadow: boolean
)
	local topTone = style.backgroundColor:Lerp(Color3.fromRGB(238, 242, 247), 0.22)
	local midTone = style.backgroundColor:Lerp(Color3.fromRGB(255, 255, 255), 0.12)
	local botTone = style.sheenBottomColor
	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, topTone),
		ColorSequenceKeypoint.new(0.60, midTone),
		ColorSequenceKeypoint.new(1, botTone),
	})
	grad.Parent = surface

	if includeSmallGlint then
		local glint = Instance.new("Frame")
		glint.Name = "SmallFilmGlint"
		glint.AnchorPoint = Vector2.new(0.5, 0.5)
		glint.Position = UDim2.fromScale(0.24, 0.48)
		glint.Size = UDim2.fromScale(0.14, 1.55)
		glint.Rotation = 22
		glint.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		glint.BorderSizePixel = 0
		glint.ZIndex = 2
		glint.Parent = surface

		local glintGrad = Instance.new("UIGradient")
		glintGrad.Rotation = 0
		glintGrad.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.26, 0.82),
			NumberSequenceKeypoint.new(0.50, 0.35),
			NumberSequenceKeypoint.new(0.74, 0.82),
			NumberSequenceKeypoint.new(1, 1),
		})
		glintGrad.Parent = glint
	end

	if addInnerShadow then
		local innerStroke = Instance.new("UIStroke")
		innerStroke.Color = Color3.fromRGB(24, 28, 36)
		innerStroke.Thickness = 1.0
		innerStroke.Transparency = 0.72
		innerStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		innerStroke.Parent = surface
	end
end

local function populateMainBlock(
	parent: GuiObject,
	letters: { string },
	digits: string,
	glyphColor: Color3,
	embossStyle: "None" | "ShadowOnly" | "FullRelief",
	isMainWindowSpace: boolean
)
	local l1 = letters[1] or "А"
	local l2 = letters[2] or "А"
	local l3 = letters[3] or "А"
	local d1 = string.sub(digits, 1, 1)
	local d2 = string.sub(digits, 2, 2)
	local d3 = string.sub(digits, 3, 3)

	-- Coordinate space aspect ratio: MainWindow (0.720 / 0.904) vs full plate
	local containerAspect = if isMainWindowSpace
		then PlateStyles.ASPECT_RATIO * (0.720 / 0.904)
		else PlateStyles.ASPECT_RATIO

	-- Single shared bottom baseline matching auto-nomera.ru GOST alignment
	local baselineY = if isMainWindowSpace then 0.902 else 0.875
	local digitH = if isMainWindowSpace then 0.815 else 0.740
	local letterH = digitH * 0.775 -- GOST 58mm vs 76mm

	-- Centers along X: A [gap] 777 [gap] AA, filling main window cleanly without bolt holes
	local xs = if isMainWindowSpace
		then { 0.112, 0.282, 0.432, 0.582, 0.752, 0.904 }
		else { 0.095, 0.218, 0.326, 0.434, 0.556, 0.664 }

	local anchor = Vector2.new(0.5, 1.0)
	createRoadGlyph(parent, "Letter1", l1, anchor, UDim2.fromScale(xs[1], baselineY), letterH, containerAspect, 1.0, glyphColor, embossStyle)
	createRoadGlyph(parent, "Digit1", d1, anchor, UDim2.fromScale(xs[2], baselineY), digitH, containerAspect, 1.0, glyphColor, embossStyle)
	createRoadGlyph(parent, "Digit2", d2, anchor, UDim2.fromScale(xs[3], baselineY), digitH, containerAspect, 1.0, glyphColor, embossStyle)
	createRoadGlyph(parent, "Digit3", d3, anchor, UDim2.fromScale(xs[4], baselineY), digitH, containerAspect, 1.0, glyphColor, embossStyle)
	createRoadGlyph(parent, "Letter2", l2, anchor, UDim2.fromScale(xs[5], baselineY), letterH, containerAspect, 1.0, glyphColor, embossStyle)
	createRoadGlyph(parent, "Letter3", l3, anchor, UDim2.fromScale(xs[6], baselineY), letterH, containerAspect, 1.0, glyphColor, embossStyle)
end

local function populateRegionBlock(
	regionParent: GuiObject,
	region: string,
	glyphColor: Color3,
	style: PlateStyles.PlateStyleSpec,
	embossStyle: "None" | "ShadowOnly" | "FullRelief",
	includeFlag: boolean,
	borderThick: number
)
	local regionAspect = PlateStyles.ASPECT_RATIO * (0.244 / 0.904)
	local regionLen = #region
	local isThreeDigit = regionLen >= 3
	local digitH = if isThreeDigit then 0.55 else 0.62
	local xSquish = 1.0
	local stepX = if isThreeDigit then 0.29 else 0.37
	local centerX = 0.50
	local startX = centerX - ((regionLen - 1) * stepX) / 2
	local anchor = Vector2.new(0.5, 1.0)

	for i = 1, regionLen do
		local ch = string.sub(region, i, i)
		local cx = startX + (i - 1) * stepX
		createRoadGlyph(
			regionParent,
			`RegionDigit_{i}`,
			ch,
			anchor,
			UDim2.fromScale(cx, 0.635),
			digitH,
			regionAspect,
			xSquish,
			glyphColor,
			embossStyle
		)
	end

	if style.showRus or (includeFlag and style.showFlag) then
		local footer = Instance.new("Frame")
		footer.Name = "RegionFooter"
		footer.BackgroundTransparency = 1
		footer.Position = UDim2.fromScale(0.05, 0.665)
		footer.Size = UDim2.fromScale(0.89, 0.265)
		footer.ZIndex = 3
		footer.Parent = regionParent

		if style.showRus then
			local footerAspect = regionAspect * (0.89 / 0.265)
			local rusCenter = if style.showFlag then 0.29 else 0.50
			local rusStep = if style.showFlag then 0.14 else 0.22
			local rusH = 0.72
			local rusAnchor = Vector2.new(0.5, 0.5)
			for idx, ch in { "R", "U", "S" } do
				local rx = rusCenter + (idx - 2) * rusStep
				createRoadGlyph(
					footer,
					`Rus_{ch}`,
					ch,
					rusAnchor,
					UDim2.fromScale(rx, 0.50),
					rusH,
					footerAspect,
					0.92,
					glyphColor,
					embossStyle
				)
			end
		end

		if includeFlag and style.showFlag then
			createTricolorFlag(footer, borderThick)
		end
	end
end

--- Builds an authentic GOST R 50577-2018 plate face (or standalone 3D base/emboss layer).
function PlateGuiBuilder.buildFace(container: Instance, options: FaceOptions): Frame
	local style = PlateStyles.get(options.plateType)
	local mode: RenderMode = options.renderMode or "Full"
	local glyphColor = options.layerColor or style.textColor
	local borderThick = options.borderThicknessScale or 2.2
	local letters = PlateFormatter.splitLetters(options.letters)
	local digits = options.digits or "001"
	local region = options.region or "77"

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

		populateMainBlock(embossFilm, letters, digits, glyphColor, "None", false)

		local regionBox = Instance.new("Frame")
		regionBox.Name = "RegionSection"
		regionBox.BackgroundTransparency = 1
		regionBox.Position = UDim2.fromScale(0.742, 0.054)
		regionBox.Size = UDim2.fromScale(0.243, 0.892)
		regionBox.ZIndex = 3
		regionBox.Parent = embossFilm

		populateRegionBlock(regionBox, region, glyphColor, style, "None", false, borderThick)

		root.Parent = container
		return root
	end

	-- Mode = "Full" (2D UI: authentic auto-nomera.ru layout with embossed rim & RoadNumbers glyphs)
	if mode == "Full" then
		root.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		root.ClipsDescendants = true

		local rootCorner = Instance.new("UICorner")
		rootCorner.CornerRadius = UDim.new(PlateStyles.CORNER_RADIUS_RATIO, 0)
		rootCorner.Parent = root

		local outerBevelGrad = Instance.new("UIGradient")
		outerBevelGrad.Rotation = 90
		outerBevelGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(228, 232, 238)),
			ColorSequenceKeypoint.new(0.35, style.metalBackColor),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(148, 154, 164)),
		})
		outerBevelGrad.Parent = root

		local rimBody = Instance.new("Frame")
		rimBody.Name = "StampedRimBody"
		rimBody.AnchorPoint = Vector2.new(0.5, 0.5)
		rimBody.Position = UDim2.fromScale(0.5, 0.5)
		rimBody.Size = UDim2.fromScale(0.986, 0.946)
		rimBody.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		rimBody.BorderSizePixel = 0
		rimBody.ClipsDescendants = true
		rimBody.ZIndex = 1
		rimBody.Parent = root

		local rimCorner = Instance.new("UICorner")
		rimCorner.CornerRadius = UDim.new(PlateStyles.CORNER_RADIUS_RATIO * 0.90, 0)
		rimCorner.Parent = rimBody

		local rimSheenGrad = Instance.new("UIGradient")
		rimSheenGrad.Rotation = 90
		rimSheenGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(64, 70, 78)),
			ColorSequenceKeypoint.new(0.18, style.borderColor),
			ColorSequenceKeypoint.new(0.88, style.borderColor),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(8, 10, 12)),
		})
		rimSheenGrad.Parent = rimBody

		-- Left rounded white window (~72.0% width)
		local mainWindow = Instance.new("Frame")
		mainWindow.Name = "MainWindow"
		mainWindow.Position = UDim2.fromScale(0.012, 0.048)
		mainWindow.Size = UDim2.fromScale(0.720, 0.904)
		mainWindow.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		mainWindow.BorderSizePixel = 0
		mainWindow.ClipsDescendants = true
		mainWindow.ZIndex = 2
		mainWindow.Parent = rimBody

		local mainWinCorner = Instance.new("UICorner")
		mainWinCorner.CornerRadius = UDim.new(PlateStyles.CORNER_RADIUS_RATIO * 0.78, 0)
		mainWinCorner.Parent = mainWindow

		addCleanRetroreflectiveFilm(mainWindow, style, true, true)
		populateMainBlock(mainWindow, letters, digits, style.textColor, "FullRelief", true)

		-- Right rounded white window (~24.4% width, leaving 0.012 black divider at 0.738)
		local regionWindow = Instance.new("Frame")
		regionWindow.Name = "RegionWindow"
		regionWindow.Position = UDim2.fromScale(0.744, 0.048)
		regionWindow.Size = UDim2.fromScale(0.244, 0.904)
		regionWindow.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		regionWindow.BorderSizePixel = 0
		regionWindow.ClipsDescendants = true
		regionWindow.ZIndex = 2
		regionWindow.Parent = rimBody

		local regWinCorner = Instance.new("UICorner")
		regWinCorner.CornerRadius = UDim.new(PlateStyles.CORNER_RADIUS_RATIO * 0.78, 0)
		regWinCorner.Parent = regionWindow

		if style.regionBoxColor then
			local transitBg = Instance.new("Frame")
			transitBg.Name = "RegionHighlight"
			transitBg.BackgroundColor3 = style.regionBoxColor
			transitBg.BorderSizePixel = 0
			transitBg.Size = UDim2.fromScale(1, 1)
			transitBg.ZIndex = 1
			transitBg.Parent = regionWindow
		else
			addCleanRetroreflectiveFilm(regionWindow, style, false, true)
		end

		populateRegionBlock(regionWindow, region, style.textColor, style, "FullRelief", true, borderThick)

		if options.showBoltHoles == true then
			createBoltHole(rimBody, PlateStyles.BOLT_LEFT_X_RATIO, style)
			createBoltHole(rimBody, PlateStyles.BOLT_RIGHT_X_RATIO, style)
		end

		root.Parent = container
		return root
	end

	-- Mode = "BaseOnly" (3D base film under physical 3D border rim & extruded 3D characters)
	root.BackgroundColor3 = style.metalBackColor
	root.ClipsDescendants = true

	local rootCorner = Instance.new("UICorner")
	rootCorner.CornerRadius = UDim.new(PlateStyles.CORNER_RADIUS_RATIO, 0)
	rootCorner.Parent = root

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

	addCleanRetroreflectiveFilm(film, style, true, true)

	if style.regionBoxColor then
		local regBg = Instance.new("Frame")
		regBg.Name = "RegionHighlight"
		regBg.BackgroundColor3 = style.regionBoxColor
		regBg.BorderSizePixel = 0
		regBg.Position = UDim2.fromScale(0.735, 0.02)
		regBg.Size = UDim2.fromScale(0.258, 0.96)
		regBg.ZIndex = 1
		regBg.Parent = film
	end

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

	populateMainBlock(film, letters, digits, style.textColor, "ShadowOnly", false)
	local shadowRegionBox = Instance.new("Frame")
	shadowRegionBox.Name = "RegionShadowSection"
	shadowRegionBox.BackgroundTransparency = 1
	shadowRegionBox.Position = UDim2.fromScale(0.742, 0.054)
	shadowRegionBox.Size = UDim2.fromScale(0.243, 0.892)
	shadowRegionBox.ZIndex = 3
	shadowRegionBox.Parent = film
	populateRegionBlock(shadowRegionBox, region, style.textColor, style, "ShadowOnly", false, borderThick)

	local divider = Instance.new("Frame")
	divider.Name = "GostDivider"
	divider.BackgroundColor3 = style.dividerColor
	divider.BorderSizePixel = 0
	divider.Position = UDim2.fromScale(0.728, 0.02)
	divider.Size = UDim2.fromScale(0.014, 0.96)
	divider.ZIndex = 4
	divider.Parent = film

	if style.showFlag then
		local flagContainer = Instance.new("Frame")
		flagContainer.Name = "FlagSection"
		flagContainer.BackgroundTransparency = 1
		flagContainer.Position = UDim2.fromScale(0.742, 0.054)
		flagContainer.Size = UDim2.fromScale(0.243, 0.892)
		flagContainer.ZIndex = 3
		flagContainer.Parent = film

		local footer = Instance.new("Frame")
		footer.Name = "FlagFooter"
		footer.BackgroundTransparency = 1
		footer.Position = UDim2.fromScale(0.05, 0.655)
		footer.Size = UDim2.fromScale(0.89, 0.275)
		footer.ZIndex = 3
		footer.Parent = flagContainer

		createTricolorFlag(footer, borderThick)
	end

	if options.showBoltHoles == true then
		createBoltHole(film, PlateStyles.BOLT_LEFT_X_RATIO, style)
		createBoltHole(film, PlateStyles.BOLT_RIGHT_X_RATIO, style)
	end

	root.Parent = container
	return root
end

return table.freeze(PlateGuiBuilder)
