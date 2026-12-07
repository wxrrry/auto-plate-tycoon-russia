--!strict
--[[
	PlateauBuilder: Builds the snowy winter Russian ГСК plateau with 8 basement cutouts,
	snow-dusted central street with frozen ice puddles, snowy curbs & sidewalks,
	snowdrifts across the yard, snowy surrounding hills, continuous falling snow particles,
	and MainSpawn.
]]

local Workspace = game:GetService("Workspace")
local BuildUtils = require(script.Parent.BuildUtils)

local PlateauBuilder = {}

local PLATEAU_SIZE = 960
local HALF_SIZE = PLATEAU_SIZE / 2
local ROW_Z = 35
local CUTOUT_HALF_X = 10.6
local CUTOUT_HALF_Z = 14.6
local GARAGE_X_CENTERS = { -48, -16, 16, 48 }
local COOP_Z_OFFSETS = { -132, 0, 132 }

local STREET_TOP_Y = 0.15

--- Builds a horizontal terrain layer (EarthBase or SnowSurface) with 24 garage basement cutouts
--- across all 3 cooperatives (North Z=-132, Center Z=0, South Z=+132).
local function buildLayerWithCooperativeCutouts(
	parent: Instance,
	prefix: string,
	centerY: number,
	height: number,
	color: Color3,
	material: Enum.Material
)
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

	local xIntervals = {
		{ -HALF_SIZE, GARAGE_X_CENTERS[1] - CUTOUT_HALF_X },
		{ GARAGE_X_CENTERS[1] + CUTOUT_HALF_X, GARAGE_X_CENTERS[2] - CUTOUT_HALF_X },
		{ GARAGE_X_CENTERS[2] + CUTOUT_HALF_X, GARAGE_X_CENTERS[3] - CUTOUT_HALF_X },
		{ GARAGE_X_CENTERS[3] + CUTOUT_HALF_X, GARAGE_X_CENTERS[4] - CUTOUT_HALF_X },
		{ GARAGE_X_CENTERS[4] + CUTOUT_HALF_X, HALF_SIZE },
	}

	-- Sorted Z row centers across all 3 cooperatives: -167, -97, -35, +35, +97, +167
	local rowZCenters: { number } = {}
	for _, coopZ in COOP_Z_OFFSETS do
		table.insert(rowZCenters, coopZ - ROW_Z)
		table.insert(rowZCenters, coopZ + ROW_Z)
	end

	local prevZ = -HALF_SIZE
	for rowIdx, rowCenterZ in rowZCenters do
		local rowMinZ = rowCenterZ - CUTOUT_HALF_Z
		local rowMaxZ = rowCenterZ + CUTOUT_HALF_Z
		-- Solid full-width band between previous cutout row and this cutout row
		addStrip(string.format("SolidBand_%d", rowIdx), -HALF_SIZE, HALF_SIZE, prevZ, rowMinZ)
		-- Segmented gaps between the 4 garages along this row
		for idx, span in xIntervals do
			addStrip(string.format("Row%dGap_%d", rowIdx, idx), span[1], span[2], rowMinZ, rowMaxZ)
		end
		prevZ = rowMaxZ
	end
	addStrip("SouthOuter", -HALF_SIZE, HALF_SIZE, prevZ, HALF_SIZE)
end

--- Builds the winter asphalt street for a single cooperative at `zOffset`.
local function buildCoopStreetAtZ(parent: Instance, streetFolder: Folder, zOffset: number, coopTag: string)
	local streetMinX = -88.8
	local streetMaxX = 76
	local streetWidthZ = 36
	local streetLengthX = streetMaxX - streetMinX
	local streetCenterX = (streetMinX + streetMaxX) / 2

	-- Main winter asphalt roadbed (top Y = 0.15)
	BuildUtils.createPart({
		Name = "CoopStreetAsphalt_" .. coopTag,
		Size = Vector3.new(streetLengthX, 0.2, streetWidthZ),
		Position = Vector3.new(streetCenterX, 0.05, zOffset),
		Color = Color3.fromRGB(62, 66, 72),
		Material = Enum.Material.Asphalt,
		Parent = parent,
	})

	-- Packed snow tracks along the road shoulders
	for _, zOff in { -13.2, 13.2 } do
		BuildUtils.createPart({
			Name = "RoadSnowShoulder_" .. coopTag,
			Size = Vector3.new(146, 0.04, 2.2),
			Position = Vector3.new(-4, STREET_TOP_Y + 0.02, zOffset + zOff),
			Color = Color3.fromRGB(198, 210, 226),
			Material = Enum.Material.Snow,
			CanCollide = false,
			CastShadow = false,
			Parent = streetFolder,
		})
	end

	-- Lighter worn central tire tracks
	for _, zOff in { -4.2, -1.6, 1.6, 4.2 } do
		BuildUtils.createPart({
			Name = "TireTrack_" .. coopTag,
			Size = Vector3.new(144, 0.02, 1.35),
			Position = Vector3.new(-6, STREET_TOP_Y + 0.01, zOffset + zOff),
			Color = Color3.fromRGB(50, 54, 60),
			Material = Enum.Material.Asphalt,
			CanCollide = false,
			CastShadow = false,
			Parent = streetFolder,
		})
	end

	-- Dashed center line along the cooperative street
	for xDash = -74, 58, 12 do
		BuildUtils.createPart({
			Name = "CoopStreetDash_" .. coopTag,
			Size = Vector3.new(5.5, 0.02, 0.36),
			Position = Vector3.new(xDash, STREET_TOP_Y + 0.012, zOffset),
			Color = Color3.fromRGB(218, 222, 226),
			Material = Enum.Material.Concrete,
			CanCollide = false,
			CastShadow = false,
			Parent = streetFolder,
		})
	end

	BuildUtils.createPart({
		Name = "StreetEndCurbEast_" .. coopTag,
		Size = Vector3.new(0.6, 0.35, streetWidthZ + 1.2),
		Position = Vector3.new(streetMaxX + 0.3, 0.175, zOffset),
		Color = Color3.fromRGB(154, 158, 164),
		Material = Enum.Material.Concrete,
		Parent = parent,
	})
end

--- Adds winter street asphalt, snow-dusted curbs & shoulders, frozen puddles, manholes, and markings.
local function buildDetailedStreet(parent: Instance)
	local streetFolder = BuildUtils.getOrCreateFolder(parent, "StreetDetails")

	for idx, zOff in COOP_Z_OFFSETS do
		buildCoopStreetAtZ(parent, streetFolder, zOff, tostring(idx))
	end

	-- Frozen icy patches (наледь / замёрзшие лужи)
	local icePatches = {
		{ Pos = Vector3.new(-26, 7.4), Size = Vector3.new(5.4, 3.6), Rot = 0.25 },
		{ Pos = Vector3.new(8, -9.2), Size = Vector3.new(6.6, 4.0), Rot = -0.18 },
		{ Pos = Vector3.new(30, 5.2), Size = Vector3.new(4.8, 3.1), Rot = 0.4 },
		{ Pos = Vector3.new(-54, -2.5), Size = Vector3.new(4.2, 2.6), Rot = -0.3 },
	}
	for idx, patch in icePatches do
		BuildUtils.createPart({
			Name = string.format("IcePatch_%d", idx),
			Size = Vector3.new(patch.Size.X, 0.02, patch.Size.Y),
			CFrame = CFrame.new(patch.Pos.X, STREET_TOP_Y + 0.012, patch.Pos.Y)
				* CFrame.Angles(0, patch.Rot, 0),
			Color = Color3.fromRGB(184, 214, 236),
			Material = Enum.Material.Ice,
			Reflectance = 0.35,
			Transparency = 0.22,
			CanCollide = false,
			CastShadow = false,
			Parent = streetFolder,
		})
	end

	-- Cast-iron sewer manholes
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

	-- Dashed white road center line
	for xPos = -72, 34, 10 do
		BuildUtils.createPart({
			Name = "CenterLineDash",
			Size = Vector3.new(5.0, 0.02, 0.35),
			Position = Vector3.new(xPos, STREET_TOP_Y + 0.01, 0),
			Color = Color3.fromRGB(224, 226, 230),
			Material = Enum.Material.Concrete,
			CanCollide = false,
			CastShadow = false,
			Parent = streetFolder,
		})
	end

	-- Pedestrian crosswalks near KPP & Shop Kiosk
	for _, crossX in { -63.5, 59.5 } do
		for zPos = -7.5, 7.5, 2.5 do
			BuildUtils.createPart({
				Name = "CrosswalkStripe",
				Size = Vector3.new(3.6, 0.025, 1.15),
				Position = Vector3.new(crossX, STREET_TOP_Y + 0.012, zPos),
				Color = Color3.fromRGB(232, 234, 238),
				Material = Enum.Material.Concrete,
				CanCollide = false,
				CastShadow = false,
				Parent = streetFolder,
			})
		end
	end

	-- Speed bumps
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

	-- Snow-covered concrete curbs & sidewalks along both sides of the street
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
				Color = Color3.fromRGB(224, 232, 242),
				Material = Enum.Material.Snow,
				Parent = streetFolder,
			})
			BuildUtils.createPart({
				Name = string.format("Curb_%d_%d", zSide, idx),
				Size = Vector3.new(len, 0.36, 0.45),
				Position = Vector3.new(cx, 0.18, zSide * 14.8),
				Color = Color3.fromRGB(168, 172, 178),
				Material = Enum.Material.Concrete,
				Parent = streetFolder,
			})
		end
	end
end

--- Creates a smooth stretched ellipsoid snow mound using SpecialMesh(Sphere).
local function createSnowMound(name: string, pos: Vector3, size: Vector3, rotY: number, color: Color3, parent: Instance)
	local p = BuildUtils.createPart({
		Name = name,
		Size = size,
		CFrame = CFrame.new(pos) * CFrame.Angles(0, rotY, 0),
		Color = color,
		Material = Enum.Material.Snow,
		CanCollide = false,
		CastShadow = false,
		Parent = parent,
	})
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
end

--- Builds a multi-layered wind-sculpted snowdrift cluster (main pillow + 2 overlapping lobes + tail).
local function addSculptedSnowdrift(parent: Instance, idx: number, basePos: Vector3, size: Vector3, rotY: number)
	local cf = CFrame.new(basePos) * CFrame.Angles(0, rotY, 0)
	-- Main broad pillow sunken slightly into ground so bottom edge blends cleanly
	createSnowMound(
		string.format("Snowdrift_%d_Main", idx),
		(cf * CFrame.new(0, size.Y * 0.22, 0)).Position,
		size,
		rotY,
		Color3.fromRGB(210, 220, 234),
		parent
	)
	-- Secondary offset lobe (slightly cooler blue-white shadow tone)
	createSnowMound(
		string.format("Snowdrift_%d_LobeA", idx),
		(cf * CFrame.new(size.X * 0.28, size.Y * 0.16, size.Z * 0.14)).Position,
		Vector3.new(size.X * 0.68, size.Y * 0.78, size.Z * 0.76),
		rotY + 0.35,
		Color3.fromRGB(198, 210, 228),
		parent
	)
	-- Third tapered wind-tail lobe
	createSnowMound(
		string.format("Snowdrift_%d_LobeB", idx),
		(cf * CFrame.new(-size.X * 0.30, size.Y * 0.12, -size.Z * 0.10)).Position,
		Vector3.new(size.X * 0.62, size.Y * 0.64, size.Z * 0.72),
		rotY - 0.3,
		Color3.fromRGB(216, 225, 238),
		parent
	)
end

--- Adds sculpted multi-layered snowdrifts (сугробы) across the courtyard and outer snowy hills.
local function buildWinterTerrainAndSnowdrifts(parent: Instance)
	local detailFolder = BuildUtils.getOrCreateFolder(parent, "TerrainDetails")

	-- Snow-filled alleys between garages (X = -32, 0, +32)
	for _, zPos in { -35, 35 } do
		for _, alleyX in { -32, 0, 32 } do
			BuildUtils.createPart({
				Name = "GarageAlleySnow",
				Size = Vector3.new(2.2, 0.4, 34),
				Position = Vector3.new(alleyX, 0.2, zPos),
				Color = Color3.fromRGB(206, 216, 230),
				Material = Enum.Material.Snow,
				CanCollide = false,
				CastShadow = false,
				Parent = detailFolder,
			})
		end
	end

	-- Scalloped snowbanks along the inner perimeter fence
	local fenceDrifts = {
		{ Pos = Vector3.new(0, 0.35, -55.4), Size = Vector3.new(150, 1.1, 4.4) },
		{ Pos = Vector3.new(0, 0.35, 55.4), Size = Vector3.new(150, 1.1, 4.4) },
		{ Pos = Vector3.new(75.8, 0.35, 0), Size = Vector3.new(3.8, 1.1, 108) },
	}
	for idx, d in fenceDrifts do
		BuildUtils.createPart({
			Name = string.format("FenceSnowbank_%d", idx),
			Size = d.Size,
			Position = d.Pos,
			Color = Color3.fromRGB(204, 214, 228),
			Material = Enum.Material.Snow,
			CanCollide = false,
			CastShadow = false,
			Parent = detailFolder,
		})
	end

	-- Multi-layered wind-sculpted snowdrifts across the cooperative courtyard, curbs, and outer yard
	local snowdrifts = {
		-- Near KPP & West entrance
		{ Pos = Vector3.new(-74.2, 0.15, -8.8), Size = Vector3.new(5.6, 2.2, 4.6), Rot = 0.2 },
		{ Pos = Vector3.new(-74.2, 0.15, 8.8), Size = Vector3.new(5.4, 2.0, 4.4), Rot = -0.25 },
		{ Pos = Vector3.new(-68.0, 0.15, 16.4), Size = Vector3.new(9.2, 2.6, 4.4), Rot = 0.12 },
		{ Pos = Vector3.new(-66.5, 0.15, -16.8), Size = Vector3.new(8.5, 2.3, 4.0), Rot = -0.1 },
		-- Between garage driveways along sidewalks & piers
		{ Pos = Vector3.new(-35.6, 0.15, 16.9), Size = Vector3.new(4.8, 1.9, 3.4), Rot = 0.12 },
		{ Pos = Vector3.new(-32.0, 0.15, -17.0), Size = Vector3.new(9.0, 2.2, 4.2), Rot = -0.15 },
		{ Pos = Vector3.new(32.0, 0.15, 16.8), Size = Vector3.new(9.8, 2.5, 4.4), Rot = -0.06 },
		{ Pos = Vector3.new(34.5, 0.15, -17.0), Size = Vector3.new(8.8, 2.3, 4.2), Rot = 0.18 },
		{ Pos = Vector3.new(-5.2, 0.15, -17.2), Size = Vector3.new(5.8, 2.0, 3.8), Rot = 0.25 },
		{ Pos = Vector3.new(5.2, 0.15, 17.2), Size = Vector3.new(5.6, 2.0, 3.8), Rot = -0.22 },
		-- East courtyard corners (Fire shield, Dumpsters, Kiosk sides)
		{ Pos = Vector3.new(66.5, 0.15, -15.6), Size = Vector3.new(10.5, 2.9, 5.6), Rot = 0.3 },
		{ Pos = Vector3.new(68.0, 0.15, 16.4), Size = Vector3.new(9.5, 2.7, 5.0), Rot = -0.2 },
		{ Pos = Vector3.new(73.8, 0.15, -7.2), Size = Vector3.new(4.6, 1.9, 4.2), Rot = 0.4 },
		{ Pos = Vector3.new(73.8, 0.15, 7.6), Size = Vector3.new(4.4, 1.8, 4.0), Rot = -0.35 },
		-- Large outer snowdrifts flanking KPP, highway & outer north/south perimeter
		{ Pos = Vector3.new(-84.5, 0.0, -24.0), Size = Vector3.new(12.0, 3.8, 13.0), Rot = 0.2 },
		{ Pos = Vector3.new(-84.5, 0.0, 26.0), Size = Vector3.new(13.0, 4.0, 13.0), Rot = -0.15 },
		{ Pos = Vector3.new(86.5, 0.0, -20.0), Size = Vector3.new(14.0, 4.2, 18.0), Rot = 0.1 },
		{ Pos = Vector3.new(86.5, 0.0, 22.0), Size = Vector3.new(14.0, 4.2, 18.0), Rot = -0.18 },
		{ Pos = Vector3.new(-38.0, 0.0, -198.0), Size = Vector3.new(16.0, 4.0, 10.0), Rot = 0.12 },
		{ Pos = Vector3.new(34.0, 0.0, -198.0), Size = Vector3.new(18.0, 4.2, 11.0), Rot = -0.08 },
		{ Pos = Vector3.new(-32.0, 0.0, 198.0), Size = Vector3.new(17.0, 4.0, 10.5), Rot = -0.14 },
		{ Pos = Vector3.new(36.0, 0.0, 198.0), Size = Vector3.new(16.0, 4.2, 10.5), Rot = 0.16 },
	}
	for idx, sd in snowdrifts do
		addSculptedSnowdrift(detailFolder, idx, sd.Pos, sd.Size, sd.Rot)
	end

	-- Surrounding snowy rolling hills on the far outer plateau (well beyond all 3 cooperatives & skyline)
	local hills = {
		{ Pos = Vector3.new(-340, 6, -365), Size = Vector3.new(150, 22, 110), Rot = 0.2 },
		{ Pos = Vector3.new(0, 7, -405), Size = Vector3.new(260, 24, 100), Rot = -0.05 },
		{ Pos = Vector3.new(335, 6.5, -355), Size = Vector3.new(150, 22, 115), Rot = -0.3 },
		{ Pos = Vector3.new(365, 7, 0), Size = Vector3.new(110, 24, 340), Rot = 0.1 },
		{ Pos = Vector3.new(335, 6, 360), Size = Vector3.new(155, 20, 110), Rot = 0.25 },
		{ Pos = Vector3.new(-20, 7.5, 405), Size = Vector3.new(260, 26, 105), Rot = 0.08 },
		{ Pos = Vector3.new(-345, 6.5, 360), Size = Vector3.new(145, 22, 115), Rot = -0.2 },
		{ Pos = Vector3.new(-375, 7, 0), Size = Vector3.new(110, 24, 340), Rot = -0.08 },
	}
	for idx, h in hills do
		BuildUtils.createPart({
			Name = string.format("OuterHill_%d", idx),
			Size = h.Size,
			CFrame = CFrame.new(h.Pos) * CFrame.Angles(0, h.Rot, 0),
			Color = Color3.fromRGB(192, 204, 222),
			Material = Enum.Material.Snow,
			Parent = detailFolder,
		})
		BuildUtils.createWedge({
			Name = string.format("OuterHillCrest_%d", idx),
			Size = Vector3.new(h.Size.X * 0.72, h.Size.Y * 0.55, h.Size.Z * 0.65),
			CFrame = CFrame.new(h.Pos + Vector3.new(0, h.Size.Y * 0.72, 0)) * CFrame.Angles(0, h.Rot, 0),
			Color = Color3.fromRGB(204, 214, 230),
			Material = Enum.Material.Snow,
			Parent = detailFolder,
		})
	end

	-- Distant warm park trail lanterns on the outer perimeter snow
	local outerLanterns = {
		Vector3.new(-92, 0, -78),
		Vector3.new(92, 0, -78),
		Vector3.new(94, 0, 78),
		Vector3.new(-92, 0, 78),
	}
	for idx, lPos in outerLanterns do
		BuildUtils.createVerticalCylinder(
			string.format("OuterParkLampPole_%d", idx),
			0.2,
			10.5,
			lPos + Vector3.new(0, 5.25, 0),
			Color3.fromRGB(46, 50, 56),
			Enum.Material.Metal,
			detailFolder
		)
		BuildUtils.createBall({
			Name = string.format("OuterParkLampGlobe_%d", idx),
			Size = Vector3.new(0.9, 0.9, 0.9),
			Position = lPos + Vector3.new(0, 10.8, 0),
			Color = Color3.fromRGB(255, 222, 162),
			Material = Enum.Material.Neon,
			CastShadow = false,
			Parent = detailFolder,
		})
	end
end

--- Builds continuous winter snowfall emitters covering the entire cooperative & nearby street.
local function buildSnowfall(parent: Instance)
	local snowFolder = BuildUtils.getOrCreateFolder(parent, "WinterSnowfall")

	for _, xCenter in { -65, 0, 65 } do
		for _, zCenter in { -38, 38 } do
			local emitterPart = BuildUtils.createPart({
				Name = `SnowCloud_{xCenter}_{zCenter}`,
				Size = Vector3.new(74, 1, 84),
				Position = Vector3.new(xCenter, 40, zCenter),
				Transparency = 1,
				CanCollide = false,
				CastShadow = false,
				Parent = snowFolder,
			})

			local snow = Instance.new("ParticleEmitter")
			snow.Name = "SnowflakesFine"
			snow.EmissionDirection = Enum.NormalId.Bottom
			snow.Rate = 32
			snow.Lifetime = NumberRange.new(3.5, 5.0)
			snow.Speed = NumberRange.new(7.5, 11.5)
			snow.SpreadAngle = Vector2.new(20, 20)
			snow.Acceleration = Vector3.new(2.0, -0.9, 1.1)
			snow.Drag = 0.5
			snow.RotSpeed = NumberRange.new(-50, 50)
			snow.Rotation = NumberRange.new(0, 360)
			snow.LightEmission = 0
			snow.Color = ColorSequence.new(Color3.fromRGB(218, 226, 238))
			snow.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.20),
				NumberSequenceKeypoint.new(0.8, 0.24),
				NumberSequenceKeypoint.new(1, 0.08),
			})
			snow.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.85),
				NumberSequenceKeypoint.new(0.15, 0.15),
				NumberSequenceKeypoint.new(0.85, 0.2),
				NumberSequenceKeypoint.new(1, 1),
			})
			snow.Parent = emitterPart

			local fluffy = Instance.new("ParticleEmitter")
			fluffy.Name = "SnowflakesFluffy"
			fluffy.EmissionDirection = Enum.NormalId.Bottom
			fluffy.Rate = 12
			fluffy.Lifetime = NumberRange.new(3.2, 4.5)
			fluffy.Speed = NumberRange.new(9.0, 13.0)
			fluffy.SpreadAngle = Vector2.new(14, 14)
			fluffy.Acceleration = Vector3.new(1.2, -1.3, 0.6)
			fluffy.Drag = 0.3
			fluffy.RotSpeed = NumberRange.new(-35, 35)
			fluffy.Rotation = NumberRange.new(0, 360)
			fluffy.LightEmission = 0
			fluffy.Color = ColorSequence.new(Color3.fromRGB(224, 232, 242))
			fluffy.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.38),
				NumberSequenceKeypoint.new(0.75, 0.42),
				NumberSequenceKeypoint.new(1, 0.15),
			})
			fluffy.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.9),
				NumberSequenceKeypoint.new(0.15, 0.25),
				NumberSequenceKeypoint.new(0.85, 0.3),
				NumberSequenceKeypoint.new(1, 1),
			})
			fluffy.Parent = emitterPart
		end
	end
end

--- Builds the winter plateau geometry, snowy street, snowdrifts, snowfall, and SpawnLocation.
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
		"SnowSurface",
		-1,
		2,
		Color3.fromRGB(204, 214, 228),
		Enum.Material.Snow
	)

	buildDetailedStreet(model)
	buildWinterTerrainAndSnowdrifts(model)
	buildSnowfall(model)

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
