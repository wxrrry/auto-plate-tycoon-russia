--!strict
--[[
	PlateModelBuilder: Constructs an authentic, deeply embossed 3D Russian GOST R 50577-2018
	license plate Model with physical rounded stamped aluminum body, raised 3D perimeter
	border rim & divider, multi-layer volumetric embossed characters, metallic mounting bolts,
	realistic lighting response, and optional Neon rarity perimeter glow.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ConfigFolder = Shared:WaitForChild("Config")
local PlatesFolder = Shared:WaitForChild("Plates")

local PlateConfig = require(ConfigFolder:WaitForChild("PlateConfig") :: ModuleScript)
local PlateRarityConfig = require(ConfigFolder:WaitForChild("PlateRarityConfig") :: ModuleScript)
local PlateStyles = require(PlatesFolder:WaitForChild("PlateStyles") :: ModuleScript)
local PlateGuiBuilder = require(PlatesFolder:WaitForChild("PlateGuiBuilder") :: ModuleScript)

export type PlateModelSpec = {
	name: string?,
	letters: string,
	digits: string,
	region: string,
	rarity: string?,
	plateType: string?,
	width: number?,
	thickness: number?,
	cframe: CFrame,
	includeBolts: boolean?,
	highDetail: boolean?,
	emitPointLight: boolean?,
	parent: Instance?,
}

local PlateModelBuilder = {}

local function createPlatePart(
	name: string,
	size: Vector3,
	worldCF: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?,
	parent: Instance,
	transparency: number?,
	reflectance: number?,
	castShadow: boolean?
): Part
	local part = Instance.new("Part")
	part.Name = name
	if shape then
		part.Shape = shape
	end
	part.Size = size
	part.CFrame = worldCF
	part.Color = color
	part.Material = material
	part.Transparency = transparency or 0
	if reflectance then
		part.Reflectance = reflectance
	end
	part.Anchored = true
	part.CanCollide = false
	part.CastShadow = castShadow == true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function buildRoundedSlab(
	parent: Instance,
	prefix: string,
	originCF: CFrame,
	width: number,
	height: number,
	thickness: number,
	radius: number,
	color: Color3,
	material: Enum.Material,
	reflectance: number?
)
	local innerW = math.max(0.05, width - 2 * radius)
	local innerH = math.max(0.02, height - 2 * radius)

	createPlatePart(
		`{prefix}_Core`,
		Vector3.new(innerW, height, thickness),
		originCF,
		color,
		material,
		nil,
		parent,
		0,
		reflectance,
		false
	)

	for _, sx in { -1, 1 } do
		createPlatePart(
			`{prefix}_Side_{if sx < 0 then "L" else "R"}`,
			Vector3.new(radius, innerH, thickness),
			originCF * CFrame.new(sx * (width / 2 - radius / 2), 0, 0),
			color,
			material,
			nil,
			parent,
			0,
			reflectance,
			false
		)
	end

	local cylOrient = CFrame.Angles(0, math.pi / 2, 0)
	local cornerIdx = 0
	for _, sx in { -1, 1 } do
		for _, sy in { -1, 1 } do
			cornerIdx += 1
			createPlatePart(
				`{prefix}_Corner_{cornerIdx}`,
				Vector3.new(thickness, radius * 2, radius * 2),
				originCF * CFrame.new(sx * (width / 2 - radius), sy * (height / 2 - radius), 0) * cylOrient,
				color,
				material,
				Enum.PartType.Cylinder,
				parent,
				0,
				reflectance,
				false
			)
		end
	end
end

--- Builds the physically raised 3D stamped GOST rim around the perimeter plus vertical divider.
local function buildStampedBorderRim(
	parent: Instance,
	baseCF: CFrame,
	width: number,
	height: number,
	cornerRadius: number,
	thickness: number,
	rimDepth: number,
	style: PlateStyles.PlateStyleSpec,
	castShadow: boolean
)
	local edgeBevelInset = height * 0.010
	local rimBarWidth = height * 0.036
	local rimOuterW = width - edgeBevelInset * 2
	local rimOuterH = height - edgeBevelInset * 2
	local rimOuterR = math.max(rimBarWidth * 1.15, cornerRadius - edgeBevelInset)
	local rimMidR = rimOuterR - rimBarWidth / 2
	local rimZ = -(thickness / 2 + 0.003 + rimDepth / 2)
	local rimColor = style.borderColor
	-- Zero Reflectance on black border prevents blue skybox tint
	local rimReflectance = 0

	local flatSpanW = math.max(0.02, rimOuterW - 2 * rimOuterR)
	local flatSpanH = math.max(0.01, rimOuterH - 2 * rimOuterR)

	-- Top & bottom raised stamped rails
	for _, sy in { -1, 1 } do
		createPlatePart(
			if sy > 0 then "Rim_Top" else "Rim_Bottom",
			Vector3.new(flatSpanW, rimBarWidth, rimDepth),
			baseCF * CFrame.new(0, sy * (rimOuterH / 2 - rimBarWidth / 2), rimZ),
			rimColor,
			Enum.Material.SmoothPlastic,
			nil,
			parent,
			0,
			rimReflectance,
			castShadow
		)
	end

	-- Left & right raised stamped rails
	for _, sx in { -1, 1 } do
		createPlatePart(
			if sx < 0 then "Rim_Left" else "Rim_Right",
			Vector3.new(rimBarWidth, flatSpanH, rimDepth),
			baseCF * CFrame.new(sx * (rimOuterW / 2 - rimBarWidth / 2), 0, rimZ),
			rimColor,
			Enum.Material.SmoothPlastic,
			nil,
			parent,
			0,
			rimReflectance,
			castShadow
		)
	end

	-- Smooth 5-segment rounded corner arcs seamlessly joining the rails
	local arcSteps = 5
	local stepAngle = (math.pi / 2) / arcSteps
	local segLen = 2 * rimMidR * math.sin(stepAngle / 2) + rimBarWidth * 0.36
	local cx = rimOuterW / 2 - rimOuterR
	local cy = rimOuterH / 2 - rimOuterR

	local arcIdx = 0
	for _, sx in { -1, 1 } do
		for _, sy in { -1, 1 } do
			for i = 1, arcSteps do
				arcIdx += 1
				local a = (i - 0.5) * stepAngle
				local dx = sx * math.cos(a) * rimMidR
				local dy = sy * math.sin(a) * rimMidR
				local tangentAngle = math.atan2(dx, -dy)
				createPlatePart(
					`Rim_Arc_{arcIdx}`,
					Vector3.new(segLen, rimBarWidth, rimDepth),
					baseCF * CFrame.new(sx * cx + dx, sy * cy + dy, rimZ) * CFrame.Angles(0, 0, tangentAngle),
					rimColor,
					Enum.Material.SmoothPlastic,
					nil,
					parent,
					0,
					rimReflectance,
					castShadow
				)
			end
		end
	end

	-- Raised vertical divider connecting top & bottom rails.
	-- On NormalId.Front (-Z), local +X maps to GUI left (u=0) and local -X maps to GUI right (u=1).
	local dividerLocalX = -(width * 0.992 * (PlateStyles.DIVIDER_X_RATIO - 0.5))
	createPlatePart(
		"Rim_Divider",
		Vector3.new(rimBarWidth * 0.92, rimOuterH - rimBarWidth, rimDepth),
		baseCF * CFrame.new(dividerLocalX, 0, rimZ),
		style.dividerColor,
		Enum.Material.SmoothPlastic,
		nil,
		parent,
		0,
		rimReflectance,
		castShadow
	)
end

local function createSurfaceGuiLayer(
	name: string,
	facePart: BasePart,
	canvasSize: Vector2,
	lightInfluence: number,
	brightness: number?
): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Name = name
	gui.Adornee = facePart
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = canvasSize
	gui.LightInfluence = lightInfluence
	gui.Brightness = brightness or 1
	gui.Parent = facePart
	return gui
end

--- Builds a complete 3D Russian license plate Model oriented so `Enum.NormalId.Front` (-Z)
--- points along `spec.cframe.LookVector`.
function PlateModelBuilder.build(spec: PlateModelSpec): Model
	local style = PlateStyles.get(spec.plateType)
	local width = spec.width or 1.76
	local height = width / PlateStyles.ASPECT_RATIO
	local thickness = spec.thickness or 0.045
	local cornerRadius = height * PlateStyles.CORNER_RADIUS_RATIO
	-- Deeper 3D stamped protrusion for rim, divider, and black characters
	local rimDepth = math.clamp(height * 0.072, 0.024, 0.060)
	local isHighDetail = spec.highDetail == true
	-- High-res 780x168 SurfaceGui canvas (exact 520:112 GOST aspect) for crisp RoadNumbers atlas rendering.
	local canvasSize = Vector2.new(780, 168)
	local strokeScale = 0.25
	local baseCF = spec.cframe

	local model = Instance.new("Model")
	model.Name = spec.name or "RussianPlateModel"

	-- 1. Optional colored Neon glow border strictly outside the outer metal edge (bold shelf frame)
	local rarityColor = if spec.rarity then PlateConfig.RARITY_COLORS[spec.rarity] else nil
	if rarityColor then
		local glowMargin = math.clamp(height * 0.115, 0.040, 0.120)
		local glowThickness = thickness * 0.85
		local glowOrigin = baseCF * CFrame.new(0, 0, thickness * 0.14)
		buildRoundedSlab(
			model,
			"RarityGlow",
			glowOrigin,
			width + glowMargin * 2,
			height + glowMargin * 2,
			glowThickness,
			cornerRadius + glowMargin,
			rarityColor,
			Enum.Material.Neon,
			nil
		)
	end

	-- 2. Stamped brushed aluminum backing plate (0 Reflectance avoids blue skybox cast)
	buildRoundedSlab(
		model,
		"AluminumPlate",
		baseCF,
		width,
		height,
		thickness,
		cornerRadius,
		style.metalBackColor,
		Enum.Material.Metal,
		0
	)

	-- 3. Retroreflective base plate film (flags, bolt holes, holograms, sheen & specular glaze)
	local facePart = createPlatePart(
		"PlateFaceCanvas",
		Vector3.new(width, height, 0.004),
		baseCF * CFrame.new(0, 0, -(thickness / 2 + 0.002)),
		style.backgroundColor,
		Enum.Material.SmoothPlastic,
		nil,
		model,
		1,
		nil,
		false
	)
	facePart:SetAttribute("PlateCanvas", true)
	model.PrimaryPart = facePart

	-- Retroreflective coating stays bright and crisp even in shelf shadows / at distance
	local baseGui = createSurfaceGuiLayer("PlateBaseGui", facePart, canvasSize, 0.22, 1.15)
	PlateGuiBuilder.buildFace(baseGui, {
		letters = spec.letters,
		digits = spec.digits,
		region = spec.region,
		plateType = spec.plateType,
		renderMode = "BaseOnly",
		showBoltHoles = false,
		showHolograms = isHighDetail,
		borderThicknessScale = if isHighDetail then 7 else 3.5,
	})

	-- 4. Physical raised 3D stamped GOST border rim & vertical divider
	buildStampedBorderRim(model, baseCF, width, height, cornerRadius, thickness, rimDepth, style, isHighDetail)

	-- 5. Pronounced 3-layer volumetric 3D embossed characters extruded forward nearly flush with the rim
	local embossHeight = rimDepth * 0.92
	local embossSteps = 3
	local baseFrontZ = -(thickness / 2 + 0.004)
	for step = 1, embossSteps do
		local frac = step / embossSteps
		local zPos = baseFrontZ - embossHeight * frac
		local layerColor = if step == embossSteps
			then style.textColor
			else style.embossSideColor:Lerp(style.textColor, (step - 1) / embossSteps)

		local embossPart = createPlatePart(
			`PlateEmbossLayer_{step}`,
			Vector3.new(width, height, 0.002),
			baseCF * CFrame.new(0, 0, zPos),
			style.textColor,
			Enum.Material.SmoothPlastic,
			nil,
			model,
			1,
			nil,
			false
		)
		embossPart:SetAttribute("PlateCanvas", true)

		local embossGui = createSurfaceGuiLayer(
			`PlateEmbossGui_{step}`,
			embossPart,
			canvasSize,
			if step == embossSteps then 0.25 else 0.35,
			1.0
		)
		PlateGuiBuilder.buildFace(embossGui, {
			letters = spec.letters,
			digits = spec.digits,
			region = spec.region,
			plateType = spec.plateType,
			renderMode = "EmbossLayer",
			layerColor = layerColor,
			glyphStrokeThickness = strokeScale,
		})
	end

	-- 6. Mounting bolts omitted to keep clean GOST face matching shelf & UI reference
	if false and spec.includeBolts ~= false then
		local washerDiam = math.max(0.022, height * 0.068)
		local washerLen = 0.003
		local boltDiam = math.max(0.016, height * 0.048)
		local boltLen = math.max(0.010, rimDepth * 0.72)
		local cylOrient = CFrame.Angles(0, math.pi / 2, 0)

		local boltPositions = {
			{ name = "Left", x = width * (0.5 - PlateStyles.BOLT_LEFT_X_RATIO) },
			{ name = "Right", x = -width * (PlateStyles.BOLT_RIGHT_X_RATIO - 0.5) },
		}
		for _, bp in boltPositions do
			-- Dark recessed washer
			createPlatePart(
				`Washer{bp.name}`,
				Vector3.new(washerLen, washerDiam, washerDiam),
				baseCF * CFrame.new(bp.x, 0, baseFrontZ - washerLen * 0.4) * cylOrient,
				Color3.fromRGB(68, 72, 80),
				Enum.Material.Metal,
				Enum.PartType.Cylinder,
				model,
				0,
				0.1,
				false
			)
			-- Metallic hex/round bolt head
			createPlatePart(
				`Bolt{bp.name}`,
				Vector3.new(boltLen, boltDiam, boltDiam),
				baseCF * CFrame.new(bp.x, 0, baseFrontZ - washerLen - boltLen * 0.4) * cylOrient,
				Color3.fromRGB(212, 218, 226),
				Enum.Material.Metal,
				Enum.PartType.Cylinder,
				model,
				0,
				0.28,
				isHighDetail
			)
		end
	end

	-- 7. Subtle wall ambient light for Rare+ showcased plates
	if spec.emitPointLight and rarityColor and spec.rarity and PlateRarityConfig.isRareOrBetter(spec.rarity) then
		local light = Instance.new("PointLight")
		light.Color = rarityColor
		light.Brightness = if spec.rarity == "Mythic"
			then 1.15
			elseif spec.rarity == "Legendary" then 0.85
			elseif spec.rarity == "Epic" then 0.60
			else 0.42
		light.Range = 5.5
		light.Shadows = false
		light.Parent = facePart
	end

	-- 8. Gentle floating sparkle particles around all non-Common plates
	if rarityColor and spec.rarity ~= "Common" then
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = "RaritySparkles"
		emitter.Color = ColorSequence.new(rarityColor:Lerp(Color3.fromRGB(255, 255, 255), 0.35))
		emitter.LightEmission = 0.85
		emitter.LightInfluence = 0.2
		emitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.22, math.clamp(height * 0.24, 0.14, 0.30)),
			NumberSequenceKeypoint.new(1, 0),
		})
		emitter.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.08),
			NumberSequenceKeypoint.new(0.7, 0.25),
			NumberSequenceKeypoint.new(1, 1),
		})
		emitter.Lifetime = NumberRange.new(1.3, 2.3)
		emitter.Rate = if spec.rarity == "Mythic"
			then 55
			elseif spec.rarity == "Legendary" then 42
			elseif spec.rarity == "Epic" then 30
			elseif spec.rarity == "Rare" then 20
			else 12
		emitter.Speed = NumberRange.new(0.28, 0.75)
		emitter.SpreadAngle = Vector2.new(180, 180)
		emitter.Acceleration = Vector3.new(0, 0.22, 0)
		emitter.EmissionDirection = Enum.NormalId.Front
		emitter.Parent = facePart
	end

	if spec.parent then
		model.Parent = spec.parent
	end

	return model
end

return PlateModelBuilder
