--!strict
--[[
	PlateauBuilder: Builds the Russian ГСК plateau with 8 basement cutouts,
	multi-layered weathered asphalt street, curbs & sidewalks, road markings,
	puddles, speed bumps, drainage gravel strips, natural terrain variation,
	surrounding rolling hills, and MainSpawn.
]]

local Workspace = game:GetService("Workspace")
local BuildUtils = require(script.Parent.BuildUtils)

local PlateauBuilder = {}

local PLATEAU_SIZE = 460
local HALF_SIZE = PLATEAU_SIZE / 2
local ROW_Z = 35
local CUTOUT_HALF_X = 10.6
local CUTOUT_HALF_Z = 14.6
local GARAGE_X_CENTERS = { -48, -16, 16, 48 }

local STREET_TOP_Y = 0.15

--- Builds a horizontal terrain layer (EarthBase or GrassSurface) with 8 garage basement cutouts.
local function buildLayerWithCooperativeCutouts(
	parent: Instance,
	prefix: string,
	centerY: number,
	height: number,
	color: Color3,
	material: Enum.Material
)
	local northRowMinZ = -ROW_Z - CUTOUT_HALF_Z
	local northRowMaxZ = -ROW_Z + CUTOUT_HALF_Z
	local southRowMinZ = ROW_Z - CUTOUT_HALF_Z
	local southRowMaxZ = ROW_Z + CUTOUT_HALF_Z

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

	addStrip("NorthOuter", -HALF_SIZE, HALF_SIZE, -HALF_SIZE, northRowMinZ)
	addStrip("CenterStreetBand", -HALF_SIZE, HALF_SIZE, northRowMaxZ, southRowMinZ)
	addStrip("SouthOuter", -HALF_SIZE, HALF_SIZE, southRowMaxZ, HALF_SIZE)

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

--- Adds textured street asphalt, worn tire tracks, repair patches, puddles, manholes, markings, and curbs.
local function buildDetailedStreet(parent: Instance)
	local streetFolder = BuildUtils.getOrCreateFolder(parent, "StreetDetails")

	local streetMinX = -96
	local streetMaxX = 76
	local streetWidthZ = 36
	local streetLengthX = streetMaxX - streetMinX
	local streetCenterX = (streetMinX + streetMaxX) / 2

	-- Main asphalt roadbed (top Y = 0.15)
	BuildUtils.createPart({
		Name = "CoopStreetAsphalt",
		Size = Vector3.new(streetLengthX, 0.2, streetWidthZ),
		Position = Vector3.new(streetCenterX, 0.05, 0),
		Color = Color3.fromRGB(54, 56, 60),
		Material = Enum.Material.Asphalt,
		Parent = parent,
	})

	-- Lighter worn central lane & tire tracks
	for _, zOff in { -4.2, -1.6, 1.6, 4.2 } do
		BuildUtils.createPart({
			Name = "TireTrack",
			Size = Vector3.new(146, 0.02, 1.35),
			Position = Vector3.new(-8, STREET_TOP_Y + 0.005, zOff),
			Color = Color3.fromRGB(64, 66, 70),
			Material = Enum.Material.Asphalt,
			CanCollide = false,
			CastShadow = false,
			Parent = streetFolder,
		})
	end

	-- Asphalt repair patches (латки на асфальте)
	local patches = {
		{ Pos = Vector3.new(-42, 3.5), Size = Vector3.new(6.5, 4.2) },
		{ Pos = Vector3.new(-14, -5.0), Size = Vector3.new(5.2, 3.6) },
		{ Pos = Vector3.new(12, 6.8), Size = Vector3.new(7.4, 4.0) },
		{ Pos = Vector3.new(34, -3.2), Size = Vector3.new(5.8, 4.5) },
		{ Pos = Vector3.new(-60, -8.5), Size = Vector3.new(4.8, 3.2) },
		{ Pos = Vector3.new(52, 8.2), Size = Vector3.new(6.0, 3.4) },
	}
	for idx, p in patches do
		BuildUtils.createPart({
			Name = string.format("AsphaltPatch_%d", idx),
			Size = Vector3.new(p.Size.X, 0.03, p.Size.Y),
			Position = Vector3.new(p.Pos.X, STREET_TOP_Y + 0.01, p.Pos.Y),
			Color = Color3.fromRGB(42, 44, 48),
			Material = Enum.Material.Pavement,
			CanCollide = false,
			CastShadow = false,
			Parent = streetFolder,
		})
	end

	-- Reflective rainwater puddles (лужи)
	local puddles = {
		{ Pos = Vector3.new(-26, 7.4), Size = Vector3.new(5.2, 3.4), Rot = 0.25 },
		{ Pos = Vector3.new(8, -9.2), Size = Vector3.new(6.4, 3.8), Rot = -0.18 },
		{ Pos = Vector3.new(41, 4.8), Size = Vector3.new(4.4, 2.9), Rot = 0.4 },
		{ Pos = Vector3.new(-54, -2.5), Size = Vector3.new(3.8, 2.4), Rot = -0.3 },
	}
	for idx, puddle in puddles do
		BuildUtils.createPart({
			Name = string.format("RainPuddle_%d", idx),
			Size = Vector3.new(puddle.Size.X, 0.015, puddle.Size.Y),
			CFrame = CFrame.new(puddle.Pos.X, STREET_TOP_Y + 0.012, puddle.Pos.Y)
				* CFrame.Angles(0, puddle.Rot, 0),
			Color = Color3.fromRGB(48, 58, 68),
			Material = Enum.Material.Glass,
			Reflectance = 0.72,
			Transparency = 0.32,
			CanCollide = false,
			CastShadow = false,
			Parent = streetFolder,
		})
	end

	-- Cast-iron sewer manholes (канализационные люки)
	local manholes = {
		Vector3.new(-50, 0.155, -8.5),
		Vector3.new(-10, 0.155, 8.5),
		Vector3.new(26, 0.155, -8.5),
		Vector3.new(58, 0.155, 7.5),
	}
	for idx, pos in manholes do
		BuildUtils.createVerticalCylinder(
			string.format("ManholeRim_%d", idx),
			1.25,
			0.05,
			pos,
			Color3.fromRGB(92, 94, 96),
			Enum.Material.Concrete,
			streetFolder,
			false
		)
		BuildUtils.createVerticalCylinder(
			string.format("ManholeCover_%d", idx),
			1.05,
			0.07,
			pos,
			Color3.fromRGB(44, 46, 50),
			Enum.Material.Metal,
			streetFolder,
			false
		)
	end

	-- Dashed white road center line (разметка)
	for xPos = -72, 46, 10 do
		BuildUtils.createPart({
			Name = "CenterLineDash",
			Size = Vector3.new(5.0, 0.02, 0.35),
			Position = Vector3.new(xPos, STREET_TOP_Y + 0.01, 0),
			Color = Color3.fromRGB(224, 224, 220),
			Material = Enum.Material.Concrete,
			CanCollide = false,
			CastShadow = false,
			Parent = streetFolder,
		})
	end

	-- Pedestrian crosswalks (пешеходные переходы) near KPP & Shop Kiosk
	for _, crossX in { -63.5, 57.5 } do
		for zPos = -7.5, 7.5, 2.5 do
			BuildUtils.createPart({
				Name = "CrosswalkStripe",
				Size = Vector3.new(3.6, 0.025, 1.15),
				Position = Vector3.new(crossX, STREET_TOP_Y + 0.012, zPos),
				Color = Color3.fromRGB(232, 232, 226),
				Material = Enum.Material.Concrete,
				CanCollide = false,
				CastShadow = false,
				Parent = streetFolder,
			})
		end
	end

	-- Speed bumps (лежачие полицейские) with yellow/black segments
	for _, bumpX in { -68.5, 2.0 } do
		local segmentCount = 12
		local totalW = 15.6
		local segW = totalW / segmentCount
		for i = 1, segmentCount do
			local zPos = -totalW / 2 + (i - 0.5) * segW
			local isYellow = (i % 2 == 0)
			BuildUtils.createPart({
				Name = "SpeedBumpSegment",
				Size = Vector3.new(1.1, 0.14, segW - 0.04),
				Position = Vector3.new(bumpX, STREET_TOP_Y + 0.07, zPos),
				Color = if isYellow then Color3.fromRGB(232, 184, 34) else Color3.fromRGB(32, 34, 38),
				Material = Enum.Material.Rubber,
				Parent = streetFolder,
			})
		end
	end

	-- Concrete curbs & raised sidewalks along both sides of the street, leaving clean gaps for all 8 garage ramps
	-- Garages are at -48, -16, +16, +48; ramps span +-9.5 around each center.
	local curbSegments = {
		{ -77.5, -58.2 },
		{ -37.8, -26.2 },
		{ -5.8, 5.8 },
		{ 26.2, 37.8 },
		{ 58.2, 75.5 },
	}
	for _, zSide in { -1, 1 } do
		for idx, span in curbSegments do
			local len = span[2] - span[1]
			local cx = (span[1] + span[2]) / 2
			BuildUtils.createPart({
				Name = string.format("Sidewalk_%d_%d", zSide, idx),
				Size = Vector3.new(len, 0.28, 3.2),
				Position = Vector3.new(cx, 0.14, zSide * 16.4),
				Color = Color3.fromRGB(142, 140, 134),
				Material = Enum.Material.Concrete,
				Parent = streetFolder,
			})
			BuildUtils.createPart({
				Name = string.format("Curb_%d_%d", zSide, idx),
				Size = Vector3.new(len, 0.36, 0.45),
				Position = Vector3.new(cx, 0.18, zSide * 14.8),
				Color = Color3.fromRGB(168, 166, 158),
				Material = Enum.Material.Concrete,
				Parent = streetFolder,
			})
		end
	end

	-- East curb behind the shop kiosk
	BuildUtils.createPart({
		Name = "StreetEndCurbEast",
		Size = Vector3.new(0.6, 0.35, streetWidthZ + 1.2),
		Position = Vector3.new(streetMaxX + 0.3, 0.175, 0),
		Color = Color3.fromRGB(148, 146, 140),
		Material = Enum.Material.Concrete,
		Parent = parent,
	})
end

--- Adds gravel drainage strips between garages and natural grass/soil patches around the cooperative.
local function buildNaturalTerrainDetails(parent: Instance)
	local detailFolder = BuildUtils.getOrCreateFolder(parent, "TerrainDetails")

	-- Crushed pebble/gravel strips in the 2-stud alleys between garages (X = -32, 0, +32)
	for _, zPos in { -35, 35 } do
		for _, alleyX in { -32, 0, 32 } do
			BuildUtils.createPart({
				Name = "GarageAlleyGravel",
				Size = Vector3.new(2.2, 0.08, 34),
				Position = Vector3.new(alleyX, 0.04, zPos),
				Color = Color3.fromRGB(118, 114, 108),
				Material = Enum.Material.Pebble,
				CanCollide = false,
				CastShadow = false,
				Parent = detailFolder,
			})
		end
	end

	-- Gravel shoulder along the inner perimeter fence
	local gravelStrips = {
		{ Pos = Vector3.new(0, 0.04, -55.8), Size = Vector3.new(152, 0.08, 4.0) },
		{ Pos = Vector3.new(0, 0.04, 55.8), Size = Vector3.new(152, 0.08, 4.0) },
		{ Pos = Vector3.new(76.0, 0.04, 0), Size = Vector3.new(3.6, 0.08, 108) },
	}
	for idx, g in gravelStrips do
		BuildUtils.createPart({
			Name = string.format("FenceGravel_%d", idx),
			Size = g.Size,
			Position = g.Pos,
			Color = Color3.fromRGB(112, 108, 100),
			Material = Enum.Material.Pebble,
			CanCollide = false,
			CastShadow = false,
			Parent = detailFolder,
		})
	end

	-- Outer leafy grass & soil patches to break up flat meadow color
	local grassPatches = {
		{ Pos = Vector3.new(-130, 0.03, -82), Size = Vector3.new(44, 0.06, 26), Mat = Enum.Material.LeafyGrass, Col = Color3.fromRGB(72, 94, 54) },
		{ Pos = Vector3.new(-52, 0.03, -84), Size = Vector3.new(54, 0.06, 22), Mat = Enum.Material.LeafyGrass, Col = Color3.fromRGB(76, 98, 58) },
		{ Pos = Vector3.new(44, 0.03, -82), Size = Vector3.new(48, 0.06, 24), Mat = Enum.Material.LeafyGrass, Col = Color3.fromRGB(68, 90, 52) },
		{ Pos = Vector3.new(-36, 0.03, 82), Size = Vector3.new(50, 0.06, 22), Mat = Enum.Material.LeafyGrass, Col = Color3.fromRGB(74, 96, 56) },
		{ Pos = Vector3.new(48, 0.03, 84), Size = Vector3.new(42, 0.06, 20), Mat = Enum.Material.LeafyGrass, Col = Color3.fromRGB(70, 92, 54) },
		{ Pos = Vector3.new(102, 0.03, -18), Size = Vector3.new(20, 0.06, 56), Mat = Enum.Material.Mud, Col = Color3.fromRGB(88, 76, 62) },
		{ Pos = Vector3.new(-126, 0.03, 18), Size = Vector3.new(22, 0.06, 48), Mat = Enum.Material.LeafyGrass, Col = Color3.fromRGB(76, 98, 58) },
	}
	for idx, patch in grassPatches do
		BuildUtils.createPart({
			Name = string.format("GrassPatch_%d", idx),
			Size = patch.Size,
			Position = patch.Pos,
			Color = patch.Col,
			Material = patch.Mat,
			CanCollide = false,
			CastShadow = false,
			Parent = detailFolder,
		})
	end

	-- Distant rolling hills & rock outcrops on the outer edges of the plateau
	local hills = {
		{ Pos = Vector3.new(-175, 4, -170), Size = Vector3.new(95, 16, 75), Rot = 0.2 },
		{ Pos = Vector3.new(0, 5, -185), Size = Vector3.new(140, 18, 70), Rot = -0.05 },
		{ Pos = Vector3.new(168, 4.5, -165), Size = Vector3.new(100, 17, 80), Rot = -0.3 },
		{ Pos = Vector3.new(182, 5, 0), Size = Vector3.new(75, 18, 160), Rot = 0.1 },
		{ Pos = Vector3.new(165, 4, 172), Size = Vector3.new(110, 15, 75), Rot = 0.25 },
		{ Pos = Vector3.new(-20, 5.5, 185), Size = Vector3.new(150, 20, 70), Rot = 0.08 },
		{ Pos = Vector3.new(-182, 4.5, 168), Size = Vector3.new(95, 16, 80), Rot = -0.2 },
	}
	for idx, h in hills do
		BuildUtils.createPart({
			Name = string.format("OuterHill_%d", idx),
			Size = h.Size,
			CFrame = CFrame.new(h.Pos) * CFrame.Angles(0, h.Rot, 0),
			Color = Color3.fromRGB(78, 100, 60),
			Material = Enum.Material.Grass,
			Parent = detailFolder,
		})
		-- Sloped wedge crest on top of the hill
		BuildUtils.createWedge({
			Name = string.format("OuterHillCrest_%d", idx),
			Size = Vector3.new(h.Size.X * 0.72, h.Size.Y * 0.55, h.Size.Z * 0.65),
			CFrame = CFrame.new(h.Pos + Vector3.new(0, h.Size.Y * 0.72, 0)) * CFrame.Angles(0, h.Rot, 0),
			Color = Color3.fromRGB(72, 94, 56),
			Material = Enum.Material.LeafyGrass,
			Parent = detailFolder,
		})
	end
end

--- Builds the plateau world geometry, detailed central ГСК street, terrain details, and SpawnLocation.
function PlateauBuilder.build(parent: Instance?): Model
	local targetParent = parent or Workspace
	local existing = targetParent:FindFirstChild("Plateau")
	if existing then
		existing:Destroy()
	end

	local model = Instance.new("Model")
	model.Name = "Plateau"

	buildLayerWithCooperativeCutouts(
		model,
		"EarthBase",
		-11,
		18,
		Color3.fromRGB(78, 72, 64),
		Enum.Material.Ground
	)

	BuildUtils.createPart({
		Name = "BedrockLedge",
		Size = Vector3.new(PLATEAU_SIZE + 8, 6, PLATEAU_SIZE + 8),
		Position = Vector3.new(0, -23, 0),
		Color = Color3.fromRGB(62, 60, 58),
		Material = Enum.Material.Slate,
		Parent = model,
	})

	buildLayerWithCooperativeCutouts(
		model,
		"GrassSurface",
		-1,
		2,
		Color3.fromRGB(84, 106, 66),
		Enum.Material.Grass
	)

	buildDetailedStreet(model)
	buildNaturalTerrainDetails(model)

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
