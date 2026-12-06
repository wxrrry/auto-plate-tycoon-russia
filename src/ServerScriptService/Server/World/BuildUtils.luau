--!strict
--[[
	BuildUtils: Shared geometry and prop construction helpers for world building.
	Supports blocks, wedges, cylinders, spheres, surface decals/textures, and signs.
]]

local BuildUtils = {}

export type PartSpec = {
	Name: string?,
	Size: Vector3,
	CFrame: CFrame?,
	Position: Vector3?,
	Color: Color3?,
	Material: Enum.Material?,
	Shape: Enum.PartType?,
	Reflectance: number?,
	Anchored: boolean?,
	CanCollide: boolean?,
	Transparency: number?,
	CastShadow: boolean?,
	Parent: Instance?,
}

--- Creates a configured Part with sensible world-building defaults (Anchored = true, Smooth surfaces).
function BuildUtils.createPart(spec: PartSpec): Part
	local part = Instance.new("Part")
	part.Name = spec.Name or "Part"
	if spec.Shape then
		part.Shape = spec.Shape
	end
	part.Size = spec.Size
	if spec.CFrame then
		part.CFrame = spec.CFrame
	elseif spec.Position then
		part.Position = spec.Position
	end
	part.Color = spec.Color or Color3.fromRGB(163, 162, 165)
	part.Material = spec.Material or Enum.Material.Plastic
	if spec.Reflectance then
		part.Reflectance = spec.Reflectance
	end
	part.Anchored = if spec.Anchored ~= nil then spec.Anchored else true
	part.CanCollide = if spec.CanCollide ~= nil then spec.CanCollide else true
	part.Transparency = spec.Transparency or 0
	part.CastShadow = if spec.CastShadow ~= nil then spec.CastShadow else true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = spec.Parent
	return part
end

--- Creates a configured Cylinder Part (in Roblox, Cylinder axis is along local X).
function BuildUtils.createCylinder(spec: PartSpec): Part
	spec.Shape = Enum.PartType.Cylinder
	return BuildUtils.createPart(spec)
end

--- Creates an upright vertical Cylinder whose height is along Y (rotates local X -> world Y).
function BuildUtils.createVerticalCylinder(
	name: string,
	radius: number,
	height: number,
	centerPos: Vector3,
	color: Color3,
	material: Enum.Material,
	parent: Instance?,
	canCollide: boolean?,
	castShadow: boolean?
): Part
	return BuildUtils.createPart({
		Name = name,
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(height, radius * 2, radius * 2),
		CFrame = CFrame.new(centerPos) * CFrame.Angles(0, 0, math.pi / 2),
		Color = color,
		Material = material,
		CanCollide = canCollide,
		CastShadow = castShadow,
		Parent = parent,
	})
end

--- Creates a configured Ball/Sphere Part.
function BuildUtils.createBall(spec: PartSpec): Part
	spec.Shape = Enum.PartType.Ball
	return BuildUtils.createPart(spec)
end

--- Creates a configured WedgePart with sensible defaults.
function BuildUtils.createWedge(spec: PartSpec): WedgePart
	local wedge = Instance.new("WedgePart")
	wedge.Name = spec.Name or "Wedge"
	wedge.Size = spec.Size
	if spec.CFrame then
		wedge.CFrame = spec.CFrame
	elseif spec.Position then
		wedge.Position = spec.Position
	end
	wedge.Color = spec.Color or Color3.fromRGB(163, 162, 165)
	wedge.Material = spec.Material or Enum.Material.Plastic
	wedge.Anchored = if spec.Anchored ~= nil then spec.Anchored else true
	wedge.CanCollide = if spec.CanCollide ~= nil then spec.CanCollide else true
	wedge.Transparency = spec.Transparency or 0
	wedge.CastShadow = if spec.CastShadow ~= nil then spec.CastShadow else true
	wedge.TopSurface = Enum.SurfaceType.Smooth
	wedge.BottomSurface = Enum.SurfaceType.Smooth
	wedge.Parent = spec.Parent
	return wedge
end

--- Adds a crisp SurfaceGui sign label to a part face.
function BuildUtils.attachSignGui(
	part: BasePart,
	face: Enum.NormalId,
	text: string,
	bgColor: Color3,
	textColor: Color3,
	borderColor: Color3?,
	canvasSize: Vector2?
): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Adornee = part
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = canvasSize or Vector2.new(400, 120)
	gui.LightInfluence = 0.2
	gui.Parent = part

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = bgColor
	label.BorderSizePixel = if borderColor then 4 else 0
	if borderColor then
		label.BorderColor3 = borderColor
	end
	label.Text = text
	label.TextColor3 = textColor
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Parent = gui

	return gui
end

--- Ensures a Folder exists under parent and returns it.
function BuildUtils.getOrCreateFolder(parent: Instance, name: string): Folder
	local existing = parent:FindFirstChild(name)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

return BuildUtils
