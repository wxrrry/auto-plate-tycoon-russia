--!strict
--[[
	PlateauBuilder: Builds an elevated natural plateau with clean basement cutouts
	for all 8 cooperative garages (2 rows x 4), the central ГСК asphalt street
	with concrete curbs, and a SpawnLocation.
]]

local Workspace = game:GetService("Workspace")
local BuildUtils = require(script.Parent.BuildUtils)

local PlateauBuilder = {}

local PLATEAU_SIZE = 440
local HALF_SIZE = PLATEAU_SIZE / 2
local ROW_Z = 35
local CUTOUT_HALF_X = 10.6
local CUTOUT_HALF_Z = 14.6
local GARAGE_X_CENTERS = { -48, -16, 16, 48 }

--- Builds a horizontal terrain layer (EarthBase or GrassSurface) with 8 garage basement cutouts.
local function buildLayerWithCooperativeCutouts(
	parent: Instance,
	prefix: string,
	centerY: number,
	height: number,
	color: Color3,
	material: Enum.Material
)
	local northRowMinZ = -ROW_Z - CUTOUT_HALF_Z -- -49.6
	local northRowMaxZ = -ROW_Z + CUTOUT_HALF_Z -- -20.4
	local southRowMinZ = ROW_Z - CUTOUT_HALF_Z -- +20.4
	local southRowMaxZ = ROW_Z + CUTOUT_HALF_Z -- +49.6

	local function addStrip(name: string, minX: number, maxX: number, minZ: number, maxZ: number)
		local w = maxX - minX
		local d = maxZ - minZ
		if w <= 0 or d <= 0 then
			return
		end
		BuildUtils.createPart({
			Name = prefix .. "_" .. name,
			Size = Vector3.new(w, height, d),
			Position = Vector3.new((minX + maxX) / 2, centerY, (minZ + maxZ) / 2),
			Color = color,
			Material = material,
			Parent = parent,
		})
	end

	-- Full-width Z bands outside and between the two garage rows
	addStrip("NorthOuter", -HALF_SIZE, HALF_SIZE, -HALF_SIZE, northRowMinZ)
	addStrip("CenterStreetBand", -HALF_SIZE, HALF_SIZE, northRowMaxZ, southRowMinZ)
	addStrip("SouthOuter", -HALF_SIZE, HALF_SIZE, southRowMaxZ, HALF_SIZE)

	-- X-blocks between the 4 basement cutouts in each row
	local xIntervals = {
		{ -HALF_SIZE, GARAGE_X_CENTERS[1] - CUTOUT_HALF_X },
		{ GARAGE_X_CENTERS[1] + CUTOUT_HALF_X, GARAGE_X_CENTERS[2] - CUTOUT_HALF_X },
		{ GARAGE_X_CENTERS[2] + CUTOUT_HALF_X, GARAGE_X_CENTERS[3] - CUTOUT_HALF_X },
		{ GARAGE_X_CENTERS[3] + CUTOUT_HALF_X, GARAGE_X_CENTERS[4] - CUTOUT_HALF_X },
		{ GARAGE_X_CENTERS[4] + CUTOUT_HALF_X, HALF_SIZE },
	}

	for idx, span in xIntervals do
		addStrip(string.format("NorthRowGap_%d", idx), span[1], span[2], northRowMinZ, northRowMaxZ)
		addStrip(string.format("SouthRowGap_%d", idx), span[1], span[2], southRowMinZ, southRowMaxZ)
	end
end

--- Builds the plateau world geometry, central ГСК street, and SpawnLocation.
function PlateauBuilder.build(parent: Instance?): Model
	local targetParent = parent or Workspace
	local existing = targetParent:FindFirstChild("Plateau")
	if existing then
		existing:Destroy()
	end

	local model = Instance.new("Model")
	model.Name = "Plateau"

	-- Deep rocky/earth base (Y = -20 to -2) with 8 basement cutouts
	buildLayerWithCooperativeCutouts(
		model,
		"EarthBase",
		-11,
		18,
		Color3.fromRGB(78, 72, 64),
		Enum.Material.Ground
	)

	-- Lower bedrock ledge below basement floor level
	BuildUtils.createPart({
		Name = "BedrockLedge",
		Size = Vector3.new(PLATEAU_SIZE + 8, 6, PLATEAU_SIZE + 8),
		Position = Vector3.new(0, -23, 0),
		Color = Color3.fromRGB(62, 60, 58),
		Material = Enum.Material.Slate,
		Parent = model,
	})

	-- Top grass meadow layer (Y = -2 to 0) with 8 basement cutouts
	buildLayerWithCooperativeCutouts(
		model,
		"GrassSurface",
		-1,
		2,
		Color3.fromRGB(84, 106, 66),
		Enum.Material.Grass
	)

	-- Central ГСК asphalt street (X = -86 to +78, Z = -18 to +18)
	local streetMinX = -96
	local streetMaxX = 76
	local streetWidthZ = 36
	local streetLengthX = streetMaxX - streetMinX
	local streetCenterX = (streetMinX + streetMaxX) / 2

	BuildUtils.createPart({
		Name = "CoopStreetAsphalt",
		Size = Vector3.new(streetLengthX, 0.2, streetWidthZ),
		Position = Vector3.new(streetCenterX, 0.05, 0),
		Color = Color3.fromRGB(56, 58, 62),
		Material = Enum.Material.Asphalt,
		Parent = model,
	})

	-- Concrete curbs along the ends/edges of the street
	BuildUtils.createPart({
		Name = "StreetEndCurbEast",
		Size = Vector3.new(0.6, 0.35, streetWidthZ + 1.2),
		Position = Vector3.new(streetMaxX + 0.3, 0.175, 0),
		Color = Color3.fromRGB(148, 146, 140),
		Material = Enum.Material.Concrete,
		Parent = model,
	})

	-- SpawnLocation on the central ГСК street
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "MainSpawn"
	spawn.Size = Vector3.new(6, 0.2, 6)
	spawn.CFrame = CFrame.new(-68, 0.15, 0) * CFrame.Angles(0, -math.pi / 2, 0)
	spawn.Anchored = true
	spawn.CanCollide = false
	spawn.Transparency = 1
	spawn.Duration = 0
	spawn.Enabled = true
	spawn.Parent = model

	model.Parent = targetParent
	return model
end

return PlateauBuilder
