--!strict
--[[
	BuildUtils: Shared geometry and prop construction helpers for world building.
]]

local BuildUtils = {}

export type PartSpec = {
	Name: string?,
	Size: Vector3,
	CFrame: CFrame?,
	Position: Vector3?,
	Color: Color3?,
	Material: Enum.Material?,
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
	part.Size = spec.Size
	if spec.CFrame then
		part.CFrame = spec.CFrame
	elseif spec.Position then
		part.Position = spec.Position
	end
	part.Color = spec.Color or Color3.fromRGB(163, 162, 165)
	part.Material = spec.Material or Enum.Material.Plastic
	part.Anchored = if spec.Anchored ~= nil then spec.Anchored else true
	part.CanCollide = if spec.CanCollide ~= nil then spec.CanCollide else true
	part.Transparency = spec.Transparency or 0
	part.CastShadow = if spec.CastShadow ~= nil then spec.CastShadow else true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = spec.Parent
	return part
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
