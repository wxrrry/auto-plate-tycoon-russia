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

local PlatePreview3D = {}

local function isRareOrBetter(rarity: string): boolean
	return rarity == "Rare" or rarity == "Epic" or rarity == "Legendary"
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
		local halfW = (plateWidth * 1.10) * 0.5
		local halfH = (plateHeight * 1.24) * 0.5
		camDist = math.max(halfH / tanY, halfW / tanX) * 1.18
	end

	local function applyCameraPose()
		local yaw = math.sin(elapsed * 1.05) * math.rad(13)
		local pitch = math.sin(elapsed * 0.72) * math.rad(5)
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
			local regCenterX = -(plateWidth * 0.992 * (0.853 - 0.5))
			local regZ = -(plateThickness / 2 + 0.0042)
			createShowcasePart(
				"ViewportRegionBox",
				Vector3.new(plateWidth * 0.278, plateHeight * 0.90, 0.003),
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
			showBoltHoles = true,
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
