--!strict
--[[
	PlateGuiBuilder: Authentic Russian GOST R 50577-2018 license plate layout renderer
	shared across both 3D PlateModelBuilder (BaseOnly + volumetric EmbossLayer) and
	2D UI PlateCards (Full double-window embossed metallic border, clean stamped relief & sheen).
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

local GOST_FONT = Font.fromEnum(Enum.Font.Roboto)
local GOST_FONT_BOLD = Font.new(GOST_FONT.Family, Enum.FontWeight.Bold, Enum.FontStyle.Normal)
local GOST_FONT_SEMIBOLD = Font.new(GOST_FONT.Family, Enum.FontWeight.SemiBold, Enum.FontStyle.Normal)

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

--- Subtle top-to-bottom light falloff simulating convex embossed paint surface (no wide stripes)
local function applyEmbossedPaintGradient(label: TextLabel, baseColor: Color3)
	label.TextColor3 = Color3.fromRGB(255, 255, 255)
	local topHighlight = baseColor:Lerp(Color3.fromRGB(110, 116, 128), 0.34)
	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, topHighlight),
		ColorSequenceKeypoint.new(0.28, baseColor),
		ColorSequenceKeypoint.new(1, baseColor),
	})
	grad.Parent = label
end

local function createTextLayer(
	parent: GuiObject,
	name: string,
	text: string,
	centerPosScale: UDim2,
	sizeScale: UDim2,
	color: Color3,
	fontFace: Font,
	zIndex: number,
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
	lbl.FontFace = fontFace
	lbl.TextScaled = true
	lbl.TextXAlignment = Enum.TextXAlignment.Center
	lbl.TextYAlignment = Enum.TextYAlignment.Center
	lbl.ZIndex = zIndex
	lbl.Parent = parent
	return lbl
end

local function createEmbossedGlyph(
	parent: GuiObject,
	name: string,
	text: string,
	centerPosScale: UDim2,
	sizeScale: UDim2,
	color: Color3,
	fontFace: Font,
	strokeThickness: number,
	embossStyle: "None" | "ShadowOnly" | "FullRelief"
)
	if embossStyle == "ShadowOnly" then
		-- Drop shadow cast by raised 3D embossed characters onto the reflective film below
		createTextLayer(
			parent,
			`{name}_StampedShadow`,
			text,
			UDim2.new(centerPosScale.X.Scale + 0.0035, 0, centerPosScale.Y.Scale + 0.016, 0),
			sizeScale,
			Color3.fromRGB(82, 88, 98),
			fontFace,
			3,
			0.62
		)
		return
	end

	if embossStyle == "FullRelief" then
		-- Lower-right stamped drop shadow on the white plate film
		createTextLayer(
			parent,
			`{name}_Shadow`,
			text,
			UDim2.new(centerPosScale.X.Scale + 0.005, 0, centerPosScale.Y.Scale + 0.022, 0),
			sizeScale,
			Color3.fromRGB(92, 98, 108),
			fontFace,
			3,
			0.55
		)
		-- Upper-left subtle catchlight on the raised bevel edge
		createTextLayer(
			parent,
			`{name}_BevelTop`,
			text,
			UDim2.new(centerPosScale.X.Scale - 0.002, 0, centerPosScale.Y.Scale - 0.010, 0),
			sizeScale,
			Color3.fromRGB(205, 212, 222),
			fontFace,
			4,
			0.52
		)
	end

	local mainLbl = createTextLayer(parent, name, text, centerPosScale, sizeScale, color, fontFace, 5, 0)
	if embossStyle == "FullRelief" then
		applyEmbossedPaintGradient(mainLbl, color)
	end
	if strokeThickness > 0 then
		addGlyphStroke(mainLbl, color, strokeThickness)
	end
end

local function createBoltHole(parent: GuiObject, xScale: number, style: PlateStyles.PlateStyleSpec)
	local hole = Instance.new("Frame")
	hole.Name = "BoltHole"
	hole.AnchorPoint = Vector2.new(0.5, 0.5)
	hole.Position = UDim2.fromScale(xScale, 0.5)
	hole.Size = UDim2.fromScale(0.011, 0.052)
	hole.BackgroundColor3 = Color3.fromRGB(26, 28, 32)
	hole.BorderSizePixel = 0
	hole.ZIndex = 4

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = hole

	local stroke = Instance.new("UIStroke")
	stroke.Color = style.metalBackColor
	stroke.Thickness = 0.8
	stroke.Parent = hole

	hole.Parent = parent
end

local function createTricolorFlag(parent: GuiObject, borderThick: number)
	local flag = Instance.new("Frame")
	flag.Name = "TricolorFlag"
	flag.BackgroundTransparency = 1
	flag.Position = UDim2.fromScale(0.47, 0.12)
	flag.Size = UDim2.fromScale(0.49, 0.76)
	flag.ZIndex = 3
	flag.Parent = parent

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

local function addCleanRetroreflectiveFilm(
	surface: GuiObject,
	style: PlateStyles.PlateStyleSpec,
	includeSmallGlint: boolean,
	addInnerShadow: boolean
)
	-- Clean, even retroreflective plate background (pearl white so the small glint catches subtly)
	local topTone = style.backgroundColor:Lerp(Color3.fromRGB(224, 229, 236), 0.18)
	local midTone = style.backgroundColor:Lerp(Color3.fromRGB(232, 236, 242), 0.10)
	local botTone = style.sheenBottomColor:Lerp(Color3.fromRGB(216, 222, 230), 0.20)
	local grad = Instance.new("UIGradient")
	grad.Rotation = 90
	grad.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, topTone),
		ColorSequenceKeypoint.new(0.55, midTone),
		ColorSequenceKeypoint.new(1, botTone),
	})
	grad.Parent = surface

	if includeSmallGlint then
		-- One narrow, delicate oblique light glint in a small spot (never across the whole plate)
		local glint = Instance.new("Frame")
		glint.Name = "SmallFilmGlint"
		glint.AnchorPoint = Vector2.new(0.5, 0.5)
		glint.Position = UDim2.fromScale(0.26, 0.46)
		glint.Size = UDim2.fromScale(0.13, 1.45)
		glint.Rotation = 20
		glint.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		glint.BorderSizePixel = 0
		glint.ZIndex = 2
		glint.Parent = surface

		local glintGrad = Instance.new("UIGradient")
		glintGrad.Rotation = 0
		glintGrad.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.28, 0.80),
			NumberSequenceKeypoint.new(0.50, 0.22),
			NumberSequenceKeypoint.new(0.72, 0.80),
			NumberSequenceKeypoint.new(1, 1),
		})
		glintGrad.Parent = glint
	end

	if addInnerShadow then
		local innerStroke = Instance.new("UIStroke")
		innerStroke.Color = Color3.fromRGB(24, 28, 36)
		innerStroke.Thickness = 1.4
		innerStroke.Transparency = 0.65
		innerStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		innerStroke.Parent = surface
	end
end

local function populateMainBlock(
	parent: GuiObject,
	letters: { string },
	digits: string,
	glyphColor: Color3,
	fontFace: Font,
	strokeThick: number,
	embossStyle: "None" | "ShadowOnly" | "FullRelief",
	isFullWindowSpace: boolean
)
	local l1 = letters[1] or "А"
	local l2 = letters[2] or "А"
	local l3 = letters[3] or "А"
	local d1 = string.sub(digits, 1, 1)
	local d2 = string.sub(digits, 2, 2)
	local d3 = string.sub(digits, 3, 3)

	local xs = if isFullWindowSpace
		then { 0.150, 0.292, 0.432, 0.572, 0.728, 0.882 }
		else { 0.115, 0.213, 0.310, 0.407, 0.515, 0.621 }

	local digitSize = if isFullWindowSpace then UDim2.fromScale(0.19, 1.18) else UDim2.fromScale(0.135, 1.08)
	local letterSize = if isFullWindowSpace then UDim2.fromScale(0.17, 0.90) else UDim2.fromScale(0.120, 0.824)
	local digitY = 0.505
	local letterY = if isFullWindowSpace then 0.602 else 0.594

	createEmbossedGlyph(parent, "Letter1", l1, UDim2.fromScale(xs[1], letterY), letterSize, glyphColor, fontFace, strokeThick, embossStyle)
	createEmbossedGlyph(parent, "Digit1", d1, UDim2.fromScale(xs[2], digitY), digitSize, glyphColor, fontFace, strokeThick, embossStyle)
	createEmbossedGlyph(parent, "Digit2", d2, UDim2.fromScale(xs[3], digitY), digitSize, glyphColor, fontFace, strokeThick, embossStyle)
	createEmbossedGlyph(parent, "Digit3", d3, UDim2.fromScale(xs[4], digitY), digitSize, glyphColor, fontFace, strokeThick, embossStyle)
	createEmbossedGlyph(parent, "Letter2", l2, UDim2.fromScale(xs[5], letterY), letterSize, glyphColor, fontFace, strokeThick, embossStyle)
	createEmbossedGlyph(parent, "Letter3", l3, UDim2.fromScale(xs[6], letterY), letterSize, glyphColor, fontFace, strokeThick, embossStyle)
end

local function populateRegionBlock(
	regionParent: GuiObject,
	region: string,
	glyphColor: Color3,
	style: PlateStyles.PlateStyleSpec,
	fontFace: Font,
	strokeThick: number,
	embossStyle: "None" | "ShadowOnly" | "FullRelief",
	includeFlag: boolean,
	borderThick: number
)
	local isThreeDigitRegion = #region >= 3
	createEmbossedGlyph(
		regionParent,
		"RegionDigits",
		region,
		UDim2.fromScale(0.43, 0.345),
		UDim2.fromScale(if isThreeDigitRegion then 0.78 else 0.74, 0.80),
		glyphColor,
		fontFace,
		strokeThick * 0.65,
		embossStyle
	)

	if style.showRus or (includeFlag and style.showFlag) then
		local footer = Instance.new("Frame")
		footer.Name = "RegionFooter"
		footer.BackgroundTransparency = 1
		footer.Position = UDim2.fromScale(0.05, 0.64)
		footer.Size = UDim2.fromScale(0.88, 0.29)
		footer.ZIndex = 3
		footer.Parent = regionParent

		if style.showRus then
			createEmbossedGlyph(
				footer,
				"RusLabel",
				"RUS",
				UDim2.fromScale(if style.showFlag then 0.22 else 0.50, 0.50),
				UDim2.fromScale(if style.showFlag then 0.44 else 0.92, 1.06),
				glyphColor,
				GOST_FONT_SEMIBOLD,
				0,
				embossStyle
			)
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
	local glyphStroke = options.glyphStrokeThickness or 0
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

		local applyTopGradient = (glyphColor == style.textColor)
		populateMainBlock(embossFilm, letters, digits, glyphColor, GOST_FONT_BOLD, glyphStroke, "None", false)

		local regionBox = Instance.new("Frame")
		regionBox.Name = "RegionSection"
		regionBox.BackgroundTransparency = 1
		regionBox.Position = UDim2.fromScale(0.716, 0.042)
		regionBox.Size = UDim2.fromScale(0.268, 0.916)
		regionBox.ZIndex = 3
		regionBox.Parent = embossFilm

		populateRegionBlock(regionBox, region, glyphColor, style, GOST_FONT_BOLD, glyphStroke, "None", false, borderThick)

		if applyTopGradient then
			for _, desc in embossFilm:GetDescendants() do
				if desc:IsA("TextLabel") then
					applyEmbossedPaintGradient(desc, glyphColor)
				end
			end
		end

		root.Parent = container
		return root
	end

	-- Mode = "Full" (2D UI: embossed stamped rim & characters with natural bevel relief + subtle glint)
	if mode == "Full" then
		root.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		root.ClipsDescendants = true

		local rootCorner = Instance.new("UICorner")
		rootCorner.CornerRadius = UDim.new(PlateStyles.CORNER_RADIUS_RATIO, 0)
		rootCorner.Parent = root

		-- Crisp stamped aluminum outer edge with clean vertical bevel
		local outerBevelGrad = Instance.new("UIGradient")
		outerBevelGrad.Rotation = 90
		outerBevelGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(224, 229, 236)),
			ColorSequenceKeypoint.new(0.35, style.metalBackColor),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(142, 148, 158)),
		})
		outerBevelGrad.Parent = root

		-- Embossed glossy black perimeter rim + vertical divider forming two rounded inner windows
		local rimBody = Instance.new("Frame")
		rimBody.Name = "StampedRimBody"
		rimBody.AnchorPoint = Vector2.new(0.5, 0.5)
		rimBody.Position = UDim2.fromScale(0.5, 0.5)
		rimBody.Size = UDim2.fromScale(0.988, 0.958)
		rimBody.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		rimBody.BorderSizePixel = 0
		rimBody.ClipsDescendants = true
		rimBody.ZIndex = 1
		rimBody.Parent = root

		local rimCorner = Instance.new("UICorner")
		rimCorner.CornerRadius = UDim.new(PlateStyles.CORNER_RADIUS_RATIO * 0.90, 0)
		rimCorner.Parent = rimBody

		-- Subtle vertical catchlight along top stamped edge of the black rim (mimics physical raised rim)
		local rimSheenGrad = Instance.new("UIGradient")
		rimSheenGrad.Rotation = 90
		rimSheenGrad.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(76, 82, 92)),
			ColorSequenceKeypoint.new(0.18, style.borderColor),
			ColorSequenceKeypoint.new(0.88, style.borderColor),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(8, 10, 12)),
		})
		rimSheenGrad.Parent = rimBody

		-- Left rounded white window (main combination)
		local mainWindow = Instance.new("Frame")
		mainWindow.Name = "MainWindow"
		mainWindow.Position = UDim2.fromScale(0.011, 0.042)
		mainWindow.Size = UDim2.fromScale(0.692, 0.916)
		mainWindow.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		mainWindow.BorderSizePixel = 0
		mainWindow.ClipsDescendants = true
		mainWindow.ZIndex = 2
		mainWindow.Parent = rimBody

		local mainWinCorner = Instance.new("UICorner")
		mainWinCorner.CornerRadius = UDim.new(PlateStyles.CORNER_RADIUS_RATIO * 0.78, 0)
		mainWinCorner.Parent = mainWindow

		addCleanRetroreflectiveFilm(mainWindow, style, true, true)
		populateMainBlock(mainWindow, letters, digits, style.textColor, GOST_FONT_BOLD, 0, "FullRelief", true)

		-- Right rounded white window (region + RUS + flag)
		local regionWindow = Instance.new("Frame")
		regionWindow.Name = "RegionWindow"
		regionWindow.Position = UDim2.fromScale(0.715, 0.042)
		regionWindow.Size = UDim2.fromScale(0.274, 0.916)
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

		populateRegionBlock(regionWindow, region, style.textColor, style, GOST_FONT_BOLD, 0, "FullRelief", true, borderThick)

		if options.showBoltHoles == true then
			createBoltHole(rimBody, 0.5 - PlateStyles.BOLT_OFFSET_X_RATIO, style)
			createBoltHole(rimBody, 0.5 + PlateStyles.BOLT_OFFSET_X_RATIO, style)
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
		regBg.Position = UDim2.fromScale(0.712, 0.02)
		regBg.Size = UDim2.fromScale(0.282, 0.96)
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

	-- Stamped drop-shadows printed on the white film right below the 3D embossed characters
	populateMainBlock(film, letters, digits, style.textColor, GOST_FONT_BOLD, 0, "ShadowOnly", false)
	local shadowRegionBox = Instance.new("Frame")
	shadowRegionBox.Name = "RegionShadowSection"
	shadowRegionBox.BackgroundTransparency = 1
	shadowRegionBox.Position = UDim2.fromScale(0.716, 0.042)
	shadowRegionBox.Size = UDim2.fromScale(0.268, 0.916)
	shadowRegionBox.ZIndex = 3
	shadowRegionBox.Parent = film
	populateRegionBlock(shadowRegionBox, region, style.textColor, style, GOST_FONT_BOLD, 0, "ShadowOnly", false, borderThick)

	local divider = Instance.new("Frame")
	divider.Name = "GostDivider"
	divider.BackgroundColor3 = style.dividerColor
	divider.BorderSizePixel = 0
	divider.Position = UDim2.fromScale(0.703, 0.02)
	divider.Size = UDim2.fromScale(0.011, 0.96)
	divider.ZIndex = 4
	divider.Parent = film

	if style.showFlag then
		local flagContainer = Instance.new("Frame")
		flagContainer.Name = "FlagSection"
		flagContainer.BackgroundTransparency = 1
		flagContainer.Position = UDim2.fromScale(0.716, 0.042)
		flagContainer.Size = UDim2.fromScale(0.268, 0.916)
		flagContainer.ZIndex = 3
		flagContainer.Parent = film

		local footer = Instance.new("Frame")
		footer.Name = "FlagFooter"
		footer.BackgroundTransparency = 1
		footer.Position = UDim2.fromScale(0.05, 0.64)
		footer.Size = UDim2.fromScale(0.88, 0.29)
		footer.ZIndex = 3
		footer.Parent = flagContainer

		createTricolorFlag(footer, borderThick)
	end

	if options.showBoltHoles ~= false then
		createBoltHole(film, 0.5 - PlateStyles.BOLT_OFFSET_X_RATIO, style)
		createBoltHole(film, 0.5 + PlateStyles.BOLT_OFFSET_X_RATIO, style)
	end

	root.Parent = container
	return root
end

return table.freeze(PlateGuiBuilder)
