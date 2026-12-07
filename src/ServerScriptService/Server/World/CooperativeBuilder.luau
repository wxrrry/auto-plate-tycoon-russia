--!strict
--[[
	CooperativeBuilder: Builds the full Russian ГСК (Garage Cooperative) layout:
	8 garages in 2 opposing rows, Soviet ПО-2 concrete perimeter fence,
	detailed KPP guard booth with striped barrier & CCTV, realistic street light poles
	with sagging wires, detailed Auto-Larek shop kiosk with coffee machine, parked
	classic Russian cars with license plates, rest bench & notice board, tire station,
	fire shield with tools, dumpster enclosure, and delegates nature/city to CityAndNatureBuilder.
]]

local InsertService = game:GetService("InsertService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared", 10)
assert(Shared, "[CooperativeBuilder] ReplicatedStorage.Shared did not load within 10s")
local PlatesFolder = Shared:WaitForChild("Plates", 10)
assert(PlatesFolder, "[CooperativeBuilder] Shared.Plates did not load within 10s")
local PlateModelBuilderModule = PlatesFolder:WaitForChild("PlateModelBuilder", 10)
assert(PlateModelBuilderModule and PlateModelBuilderModule:IsA("ModuleScript"), "[CooperativeBuilder] Missing PlateModelBuilder")
local PlateModelBuilder = require(PlateModelBuilderModule)

local BuildUtils = require(script.Parent.BuildUtils)
local CityAndNatureBuilder = require(script.Parent.CityAndNatureBuilder)
local RussianGarageBuilder = require(script.Parent.RussianGarageBuilder)

local CooperativeBuilder = {}

local skyAnimConnection: RBXScriptConnection? = nil

--- Finds a pre-inserted model in ServerStorage/ReplicatedStorage (e.g. Assets/<name>) if present.
local function findLocalAsset(modelName: string, assetId: number): Model?
	local idStr = tostring(assetId)
	for _, container in { ServerStorage, ReplicatedStorage } do
		local assets = container:FindFirstChild("Assets")
		local searchRoot = assets or container
		local found = searchRoot:FindFirstChild(modelName) or searchRoot:FindFirstChild(idStr)
		if found and found:IsA("Model") then
			return found:Clone()
		end
	end
	return nil
end

--- Places a loaded Model anchored and flush on floorPos facing lookAtPos.
local function placeModelOnFloor(targetModel: Model, modelName: string, floorPos: Vector3, lookAtPos: Vector3, parent: Instance)
	targetModel.Name = modelName
	for _, desc in targetModel:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.Anchored = true
		end
	end

	targetModel.Parent = parent

	local flatLookAt = Vector3.new(lookAtPos.X, floorPos.Y, lookAtPos.Z)
	targetModel:PivotTo(CFrame.lookAt(floorPos, flatLookAt))

	local boxCF, boxSize = targetModel:GetBoundingBox()
	local currentBottomY = boxCF.Position.Y - boxSize.Y / 2
	local deltaY = floorPos.Y - currentBottomY
	targetModel:PivotTo(targetModel:GetPivot() + Vector3.new(0, deltaY, 0))
end

--- Loads a model from local Assets or Creator Store, anchors it, and places it flush on floorPos.
local function loadAssetModel(
	assetId: number,
	modelName: string,
	floorPos: Vector3,
	lookAtPos: Vector3,
	parent: Instance,
	fallbackFn: (() -> ())?
)
	local localClone = findLocalAsset(modelName, assetId)
	if localClone then
		placeModelOnFloor(localClone, modelName, floorPos, lookAtPos, parent)
		return
	end

	task.spawn(function()
		local ok, container = pcall(function()
			return InsertService:LoadAsset(assetId)
		end)
		if not ok or not container then
			warn(string.format("[CooperativeBuilder] Failed to load asset %d (%s): %s", assetId, modelName, tostring(container)))
			if fallbackFn then
				fallbackFn()
			end
			return
		end

		local targetModel: Model
		local firstChild = container:GetChildren()[1]
		if #container:GetChildren() == 1 and firstChild:IsA("Model") then
			targetModel = firstChild
		else
			targetModel = Instance.new("Model")
			for _, child in container:GetChildren() do
				child.Parent = targetModel
			end
		end

		placeModelOnFloor(targetModel, modelName, floorPos, lookAtPos, parent)
		container:Destroy()
	end)
end

local GARAGE_X_CENTERS = { -48, -16, 16, 48 }
local ROW_Z_OFFSET = 35
local DARK_STEEL_COLOR = Color3.fromRGB(46, 50, 54)

local GATE_PALETTE = {
	Color3.fromRGB(58, 86, 104), -- Weathered blue-teal
	Color3.fromRGB(64, 92, 74), -- Soviet dark green
	Color3.fromRGB(108, 56, 52), -- Muted burgundy
	Color3.fromRGB(68, 72, 78), -- Graphite gray
	Color3.fromRGB(88, 96, 68), -- Olive khaki
	Color3.fromRGB(54, 78, 108), -- Deep blue
	Color3.fromRGB(98, 84, 64), -- Warm brown-ochre
	Color3.fromRGB(76, 86, 92), -- Steel slate
}

--- Builds Soviet ПО-2 diamond-patterned concrete perimeter fence + invisible containment barriers.
local function buildPerimeterFence(parent: Instance)
	local fenceFolder = BuildUtils.getOrCreateFolder(parent, "PerimeterFence")
	local fenceColor = Color3.fromRGB(148, 146, 140)
	local ribColor = Color3.fromRGB(132, 130, 124)
	local postColor = Color3.fromRGB(122, 120, 114)
	local height = 7.5

	local function addSegment(name: string, p1: Vector3, p2: Vector3)
		local delta = p2 - p1
		local len = delta.Magnitude
		local mid = (p1 + p2) / 2
		local look = CFrame.lookAt(mid, p2)

		-- Main concrete panel
		BuildUtils.createPart({
			Name = name,
			Size = Vector3.new(0.45, height, len),
			CFrame = look * CFrame.new(0, height / 2, 0),
			Color = fenceColor,
			Material = Enum.Material.Concrete,
			Parent = fenceFolder,
		})

		-- Top & bottom horizontal concrete coping rails + snow cap on fence top
		BuildUtils.createPart({
			Name = name .. "_TopCap",
			Size = Vector3.new(0.7, 0.35, len),
			CFrame = look * CFrame.new(0, height + 0.15, 0),
			Color = postColor,
			Material = Enum.Material.Concrete,
			Parent = fenceFolder,
		})
		BuildUtils.createPart({
			Name = name .. "_SnowCap",
			Size = Vector3.new(0.64, 0.32, len),
			CFrame = look * CFrame.new(0, height + 0.44, 0),
			Color = Color3.fromRGB(208, 218, 232),
			Material = Enum.Material.Snow,
			CanCollide = false,
			CastShadow = false,
			Parent = fenceFolder,
		})
		BuildUtils.createPart({
			Name = name .. "_Plinth",
			Size = Vector3.new(0.68, 0.85, len),
			CFrame = look * CFrame.new(0, 0.425, 0),
			Color = ribColor,
			Material = Enum.Material.Concrete,
			Parent = fenceFolder,
		})

		-- Intermediate concrete posts & diamond relief squares (ПО-2 texture) every 12 studs
		local bayCount = math.max(1, math.floor(len / 12))
		local bayLen = len / bayCount
		for b = 1, bayCount do
			local zLocal = -len / 2 + (b - 0.5) * bayLen
			if b < bayCount then
				BuildUtils.createPart({
					Name = "IntermediatePost",
					Size = Vector3.new(0.95, height + 0.45, 0.95),
					CFrame = look * CFrame.new(0, (height + 0.45) / 2, zLocal + bayLen / 2),
					Color = postColor,
					Material = Enum.Material.Concrete,
					Parent = fenceFolder,
				})
			end
			-- Signature PO-2 diagonal diamond relief bosses on each bay
			for _, dOff in { -bayLen * 0.25, bayLen * 0.25 } do
				BuildUtils.createPart({
					Name = "PO2Diamond",
					Size = Vector3.new(0.58, 2.2, 2.2),
					CFrame = look * CFrame.new(0, height * 0.52, zLocal + dOff) * CFrame.Angles(math.rad(45), 0, 0),
					Color = ribColor,
					Material = Enum.Material.Concrete,
					CastShadow = false,
					Parent = fenceFolder,
				})
			end
		end
	end

	addSegment("FenceNorth", Vector3.new(-78, 0, -58), Vector3.new(78, 0, -58))
	addSegment("FenceSouth", Vector3.new(-78, 0, 58), Vector3.new(78, 0, 58))
	addSegment("FenceEast", Vector3.new(78, 0, -58), Vector3.new(78, 0, 58))
	addSegment("FenceWestNorth", Vector3.new(-78, 0, -58), Vector3.new(-78, 0, -10))
	addSegment("FenceWestSouth", Vector3.new(-78, 0, 10), Vector3.new(-78, 0, 58))

	-- Open West entrance (no closed metal gate blocking the road so players can travel between all 3 cooperatives)
	-- Tall invisible outer world containment barriers enclosing all 3 cooperatives + connecting highway
	local barrierHeight = 40
	local barriers = {
		{ Size = Vector3.new(200, barrierHeight, 2), Pos = Vector3.new(-19, barrierHeight / 2, -193.5) },
		{ Size = Vector3.new(200, barrierHeight, 2), Pos = Vector3.new(-19, barrierHeight / 2, 193.5) },
		{ Size = Vector3.new(2, barrierHeight, 390), Pos = Vector3.new(-116.5, barrierHeight / 2, 0) },
		{ Size = Vector3.new(2, barrierHeight, 390), Pos = Vector3.new(78.8, barrierHeight / 2, 0) },
	}
	for idx, spec in barriers do
		BuildUtils.createPart({
			Name = string.format("PerimeterBarrier_%d", idx),
			Size = spec.Size,
			Position = spec.Pos,
			Transparency = 1,
			CanCollide = true,
			CastShadow = false,
			Parent = fenceFolder,
		})
	end

	-- Corner & entrance concrete posts
	for _, pos in {
		Vector3.new(-78, 0, -58),
		Vector3.new(78, 0, -58),
		Vector3.new(78, 0, 58),
		Vector3.new(-78, 0, 58),
		Vector3.new(-78, 0, -10),
		Vector3.new(-78, 0, 10),
	} do
		BuildUtils.createPart({
			Name = "FencePost",
			Size = Vector3.new(1.25, height + 0.8, 1.25),
			Position = pos + Vector3.new(0, (height + 0.8) / 2, 0),
			Color = postColor,
			Material = Enum.Material.Concrete,
			Parent = fenceFolder,
		})
	end
end

--- Builds a stylized multi-part winter NPC fallback (Guard or Vendor) flush on floorPos.
local function buildFallbackNPC(
	parent: Instance,
	modelName: string,
	floorPos: Vector3,
	lookAtPos: Vector3,
	isGuard: boolean
): Model
	local npc = Instance.new("Model")
	npc.Name = modelName
	local flatLookAt = Vector3.new(lookAtPos.X, floorPos.Y, lookAtPos.Z)
	local cf = CFrame.lookAt(floorPos, flatLookAt)

	local bootColor = Color3.fromRGB(28, 30, 34)
	local pantsColor = if isGuard then Color3.fromRGB(32, 40, 56) else Color3.fromRGB(44, 52, 66)
	local coatColor = if isGuard then Color3.fromRGB(34, 52, 86) else Color3.fromRGB(38, 108, 128)
	local skinColor = Color3.fromRGB(238, 198, 170)

	local function addPart(
		name: string,
		size: Vector3,
		offset: CFrame,
		color: Color3,
		material: Enum.Material,
		canCollide: boolean,
		castShadow: boolean
	)
		BuildUtils.createPart({
			Name = name,
			Size = size,
			CFrame = cf * offset,
			Color = color,
			Material = material,
			CanCollide = canCollide,
			CastShadow = castShadow,
			Parent = npc,
		})
	end

	for _, xSign in { -1, 1 } do
		addPart("Boot", Vector3.new(0.54, 0.44, 0.78), CFrame.new(xSign * 0.34, 0.22, -0.06), bootColor, Enum.Material.Rubber, true, false)
		addPart("Leg", Vector3.new(0.50, 1.50, 0.54), CFrame.new(xSign * 0.34, 1.19, 0), pantsColor, Enum.Material.Fabric, true, false)
	end

	addPart("Torso", Vector3.new(1.52, 1.85, 0.90), CFrame.new(0, 2.86, 0), coatColor, Enum.Material.Fabric, true, true)
	if isGuard then
		addPart("Belt", Vector3.new(1.56, 0.22, 0.94), CFrame.new(0, 2.18, 0), bootColor, Enum.Material.SmoothPlastic, false, false)
		addPart("BeltBuckle", Vector3.new(0.28, 0.20, 0.08), CFrame.new(0, 2.18, -0.49), Color3.fromRGB(218, 182, 64), Enum.Material.Metal, false, false)
		addPart("ReflectiveStripe", Vector3.new(1.55, 0.14, 0.92), CFrame.new(0, 2.95, 0), Color3.fromRGB(218, 224, 234), Enum.Material.Neon, false, false)
		addPart("GuardBadge", Vector3.new(0.28, 0.30, 0.06), CFrame.new(-0.42, 3.35, -0.46), Color3.fromRGB(228, 184, 56), Enum.Material.Metal, false, false)
		addPart("FurCollar", Vector3.new(1.24, 0.26, 0.94), CFrame.new(0, 3.82, 0), Color3.fromRGB(64, 68, 76), Enum.Material.Fabric, false, false)
	else
		addPart("VendorApron", Vector3.new(1.18, 1.48, 0.10), CFrame.new(0, 2.60, -0.48), Color3.fromRGB(238, 240, 244), Enum.Material.Fabric, false, false)
		addPart("ApronPocket", Vector3.new(0.76, 0.44, 0.06), CFrame.new(0, 2.26, -0.54), Color3.fromRGB(242, 186, 46), Enum.Material.Fabric, false, false)
		addPart("NameTag", Vector3.new(0.36, 0.18, 0.04), CFrame.new(-0.32, 3.12, -0.54), Color3.fromRGB(28, 62, 118), Enum.Material.SmoothPlastic, false, false)
		addPart("KnitScarf", Vector3.new(1.20, 0.28, 0.94), CFrame.new(0, 3.82, 0), Color3.fromRGB(196, 54, 48), Enum.Material.Fabric, false, false)
	end

	for _, xSign in { -1, 1 } do
		addPart("Arm", Vector3.new(0.42, 1.42, 0.46), CFrame.new(xSign * 1.00, 2.96, 0), coatColor, Enum.Material.Fabric, false, false)
		addPart("Glove", Vector3.new(0.40, 0.34, 0.42), CFrame.new(xSign * 1.00, 2.10, 0), bootColor, Enum.Material.Fabric, false, false)
	end

	addPart("Head", Vector3.new(1.02, 1.02, 1.02), CFrame.new(0, 4.38, 0), skinColor, Enum.Material.SmoothPlastic, true, false)
	for _, xSign in { -1, 1 } do
		addPart("Eye", Vector3.new(0.14, 0.14, 0.06), CFrame.new(xSign * 0.22, 4.46, -0.52), Color3.fromRGB(26, 28, 32), Enum.Material.SmoothPlastic, false, false)
	end
	addPart("Nose", Vector3.new(0.14, 0.18, 0.14), CFrame.new(0, 4.36, -0.54), Color3.fromRGB(224, 174, 146), Enum.Material.SmoothPlastic, false, false)
	addPart("Mustache", Vector3.new(0.48, 0.12, 0.08), CFrame.new(0, 4.18, -0.53), Color3.fromRGB(84, 72, 62), Enum.Material.Fabric, false, false)

	if isGuard then
		addPart("UshankaCrown", Vector3.new(1.12, 0.48, 1.12), CFrame.new(0, 5.04, 0), Color3.fromRGB(36, 40, 48), Enum.Material.Fabric, false, false)
		addPart("UshankaVisor", Vector3.new(1.14, 0.34, 0.18), CFrame.new(0, 4.98, -0.56), Color3.fromRGB(68, 72, 80), Enum.Material.Fabric, false, false)
		addPart("UshankaCockade", Vector3.new(0.22, 0.22, 0.06), CFrame.new(0, 5.00, -0.66), Color3.fromRGB(228, 184, 56), Enum.Material.Metal, false, false)
		for _, xSign in { -1, 1 } do
			addPart("UshankaEarFlap", Vector3.new(0.16, 0.56, 0.42), CFrame.new(xSign * 0.58, 4.64, 0.04), Color3.fromRGB(68, 72, 80), Enum.Material.Fabric, false, false)
		end
	else
		addPart("VendorCap", Vector3.new(1.10, 0.46, 1.10), CFrame.new(0, 5.02, 0), Color3.fromRGB(196, 54, 48), Enum.Material.Fabric, false, false)
		addPart("VendorCapTrim", Vector3.new(1.16, 0.22, 1.16), CFrame.new(0, 4.86, 0), Color3.fromRGB(238, 242, 248), Enum.Material.Fabric, false, false)
		addPart("VendorCapPom", Vector3.new(0.28, 0.28, 0.28), CFrame.new(0, 5.34, 0), Color3.fromRGB(238, 242, 248), Enum.Material.Fabric, false, false)
	end

	npc.Parent = parent
	return npc
end

local function buildEntranceCheckpoint(parent: Instance)
	local kppFolder = BuildUtils.getOrCreateFolder(parent, "EntranceKPP")

	-- Overhead entrance arch sign: "ГСК «АВТОЛЮБИТЕЛЬ»"
	-- Pillars sit cleanly outside the signboard so the sign text is never clipped
	for _, zPos in { -10.7, 10.7 } do
		BuildUtils.createPart({
			Name = "ArchPillar",
			Size = Vector3.new(1.1, 13.6, 1.1),
			Position = Vector3.new(-78, 6.8, zPos),
			Color = Color3.fromRGB(54, 58, 64),
			Material = Enum.Material.Metal,
			Parent = kppFolder,
		})
	end

	BuildUtils.createPart({
		Name = "ArchCrossBeam",
		Size = Vector3.new(1.1, 0.6, 22.5),
		Position = Vector3.new(-78, 13.9, 0),
		Color = Color3.fromRGB(54, 58, 64),
		Material = Enum.Material.Metal,
		Parent = kppFolder,
	})

	for _, zMount in { -6.5, 6.5 } do
		BuildUtils.createPart({
			Name = "ArchSignMount",
			Size = Vector3.new(0.4, 0.2, 0.4),
			Position = Vector3.new(-78, 13.5, zMount),
			Color = Color3.fromRGB(42, 46, 52),
			Material = Enum.Material.Metal,
			Parent = kppFolder,
		})
	end

	local signBoard = BuildUtils.createPart({
		Name = "CoopSignBoard",
		Size = Vector3.new(0.7, 2.8, 19.6),
		Position = Vector3.new(-78, 12.0, 0),
		Color = Color3.fromRGB(32, 68, 122),
		Material = Enum.Material.Metal,
		Parent = kppFolder,
	})

	for _, face in { Enum.NormalId.Left, Enum.NormalId.Right } do
		BuildUtils.attachSignGui(
			signBoard,
			face,
			"ГСК «АВТОЛЮБИТЕЛЬ»",
			Color3.fromRGB(28, 62, 114),
			Color3.fromRGB(242, 244, 248),
			Color3.fromRGB(230, 234, 240),
			Vector2.new(680, 100)
		)
	end

	-- Arch CCTV surveillance cameras & amber warning beacon
	for _, zSign in { -1, 1 } do
		BuildUtils.createPart({
			Name = "CCTVCamera",
			Size = Vector3.new(0.95, 0.42, 0.42),
			CFrame = CFrame.new(-77.2, 11.4, zSign * 8.6) * CFrame.Angles(0, zSign * math.rad(-20), math.rad(-18)),
			Color = Color3.fromRGB(224, 226, 230),
			Material = Enum.Material.SmoothPlastic,
			Parent = kppFolder,
		})
	end
	BuildUtils.createVerticalCylinder(
		"KPPBeacon",
		0.32,
		0.55,
		Vector3.new(-77.5, 13.95, 0),
		Color3.fromRGB(255, 165, 32),
		Enum.Material.Neon,
		kppFolder
	)

	-- Festive New Year garland bulbs along KPP arch crossbeam & pillar wreaths
	local archGarlandColors = {
		Color3.fromRGB(255, 78, 72),
		Color3.fromRGB(255, 210, 66),
		Color3.fromRGB(72, 224, 128),
		Color3.fromRGB(76, 178, 255),
	}
	for gIdx = 1, 13 do
		local gz = -9.6 + (gIdx - 1) * 1.6
		BuildUtils.createBall({
			Name = "ArchGarlandBulb",
			Size = Vector3.new(0.36, 0.36, 0.36),
			Position = Vector3.new(-78, 13.48, gz),
			Color = archGarlandColors[((gIdx - 1) % #archGarlandColors) + 1],
			Material = Enum.Material.Neon,
			CanCollide = false,
			CastShadow = false,
			Parent = kppFolder,
		})
	end
	for _, zPillar in { -10.7, 10.7 } do
		BuildUtils.createVerticalCylinder(
			"ArchPillarWreath",
			0.95,
			0.35,
			Vector3.new(-77.4, 8.8, zPillar),
			Color3.fromRGB(34, 96, 48),
			Enum.Material.LeafyGrass,
			kppFolder,
			false,
			false
		)
	end

	-- Detailed Guard Booth (КПП / Будка сторожа) at X = -73.5, Z = -13.5
	local boothPos = Vector3.new(-73.5, 0, -13.5)
	BuildUtils.createPart({
		Name = "GuardBoothBase",
		Size = Vector3.new(7.4, 0.4, 7.4),
		Position = boothPos + Vector3.new(0, 0.2, 0),
		Color = Color3.fromRGB(132, 130, 124),
		Material = Enum.Material.Concrete,
		Parent = kppFolder,
	})
	BuildUtils.createPart({
		Name = "BoothWallBack",
		Size = Vector3.new(6.8, 7.6, 0.5),
		Position = boothPos + Vector3.new(0, 4.2, -3.15),
		Color = Color3.fromRGB(168, 152, 134),
		Material = Enum.Material.Brick,
		Parent = kppFolder,
	})
	BuildUtils.createPart({
		Name = "BoothWallLeft",
		Size = Vector3.new(0.5, 7.6, 5.8),
		Position = boothPos + Vector3.new(-3.15, 4.2, 0),
		Color = Color3.fromRGB(168, 152, 134),
		Material = Enum.Material.Brick,
		Parent = kppFolder,
	})
	BuildUtils.createPart({
		Name = "BoothWallRight",
		Size = Vector3.new(0.5, 7.6, 5.8),
		Position = boothPos + Vector3.new(3.15, 4.2, 0),
		Color = Color3.fromRGB(168, 152, 134),
		Material = Enum.Material.Brick,
		Parent = kppFolder,
	})
	BuildUtils.createPart({
		Name = "BoothDoor",
		Size = Vector3.new(0.14, 6.2, 2.8),
		Position = boothPos + Vector3.new(3.48, 3.5, -1.2),
		Color = Color3.fromRGB(58, 72, 86),
		Material = Enum.Material.Metal,
		Parent = kppFolder,
	})
	BuildUtils.createPart({
		Name = "BoothFrontLower",
		Size = Vector3.new(6.8, 3.2, 0.5),
		Position = boothPos + Vector3.new(0, 2.0, 3.15),
		Color = Color3.fromRGB(168, 152, 134),
		Material = Enum.Material.Brick,
		Parent = kppFolder,
	})
	BuildUtils.createPart({
		Name = "BoothFrontUpper",
		Size = Vector3.new(6.8, 1.8, 0.5),
		Position = boothPos + Vector3.new(0, 7.1, 3.15),
		Color = Color3.fromRGB(168, 152, 134),
		Material = Enum.Material.Brick,
		Parent = kppFolder,
	})
	for _, xSign in { -1, 1 } do
		BuildUtils.createPart({
			Name = "BoothFrontPillar",
			Size = Vector3.new(1.1, 2.6, 0.5),
			Position = boothPos + Vector3.new(xSign * 2.85, 4.9, 3.15),
			Color = Color3.fromRGB(168, 152, 134),
			Material = Enum.Material.Brick,
			Parent = kppFolder,
		})
	end
	BuildUtils.createPart({
		Name = "BoothWindowSill",
		Size = Vector3.new(4.8, 0.2, 0.9),
		Position = boothPos + Vector3.new(0, 3.65, 3.25),
		Color = Color3.fromRGB(124, 122, 118),
		Material = Enum.Material.Concrete,
		Parent = kppFolder,
	})
	BuildUtils.createPart({
		Name = "BoothWindowGlass",
		Size = Vector3.new(4.6, 2.6, 0.1),
		Position = boothPos + Vector3.new(0, 4.95, 3.15),
		Color = Color3.fromRGB(150, 190, 215),
		Material = Enum.Material.Glass,
		Transparency = 0.65,
		CanCollide = false,
		Parent = kppFolder,
	})
	BuildUtils.createPart({
		Name = "GuardBoothRoof",
		Size = Vector3.new(7.8, 0.45, 8.2),
		Position = boothPos + Vector3.new(0, 8.225, 0.3),
		Color = Color3.fromRGB(54, 58, 62),
		Material = Enum.Material.Metal,
		Parent = kppFolder,
	})
	BuildUtils.createPart({
		Name = "GuardBoothRoofSnow",
		Size = Vector3.new(7.5, 0.44, 7.9),
		Position = boothPos + Vector3.new(0, 8.67, 0.3),
		Color = Color3.fromRGB(208, 218, 232),
		Material = Enum.Material.Snow,
		CanCollide = false,
		CastShadow = false,
		Parent = kppFolder,
	})

	local kppSign = BuildUtils.createPart({
		Name = "KPPSign",
		Size = Vector3.new(4.6, 1.0, 0.12),
		Position = boothPos + Vector3.new(0, 7.1, 3.45),
		Color = Color3.fromRGB(28, 62, 118),
		Material = Enum.Material.SmoothPlastic,
		Parent = kppFolder,
	})
	BuildUtils.attachSignGui(
		kppSign,
		Enum.NormalId.Back,
		"КПП // ОХРАНА",
		Color3.fromRGB(28, 62, 118),
		Color3.fromRGB(245, 248, 255),
		Color3.fromRGB(235, 240, 248),
		Vector2.new(320, 70)
	)

	-- Interior lamp, desk, logbook, mug & AC box
	local boothLamp = BuildUtils.createPart({
		Name = "BoothLamp",
		Size = Vector3.new(1.6, 0.16, 0.4),
		Position = boothPos + Vector3.new(0, 7.8, 0.5),
		Color = Color3.fromRGB(255, 224, 168),
		Material = Enum.Material.Neon,
		CanCollide = false,
		CastShadow = false,
		Parent = kppFolder,
	})
	local boothLight = Instance.new("PointLight")
	boothLight.Color = Color3.fromRGB(255, 218, 158)
	boothLight.Brightness = 1.4
	boothLight.Range = 16
	boothLight.Shadows = false
	boothLight.Parent = boothLamp

	BuildUtils.createPart({
		Name = "BoothDesk",
		Size = Vector3.new(4.2, 0.18, 1.8),
		Position = boothPos + Vector3.new(0, 2.8, 1.9),
		Color = Color3.fromRGB(122, 92, 62),
		Material = Enum.Material.Wood,
		Parent = kppFolder,
	})
	-- Guard logbook & coffee mug on desk
	BuildUtils.createPart({
		Name = "GuardLogbook",
		Size = Vector3.new(0.85, 0.08, 0.65),
		Position = boothPos + Vector3.new(-0.9, 2.93, 1.9),
		Color = Color3.fromRGB(48, 72, 122),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		CastShadow = false,
		Parent = kppFolder,
	})
	BuildUtils.createVerticalCylinder(
		"GuardMug",
		0.14,
		0.28,
		boothPos + Vector3.new(1.2, 3.03, 1.85),
		Color3.fromRGB(224, 224, 220),
		Enum.Material.SmoothPlastic,
		kppFolder,
		false,
		false
	)

	-- Security Guard NPC from Creator Store (asset 109861458350818)
	local guardFloorPos = boothPos + Vector3.new(0, 0.4, 0.15)
	loadAssetModel(
		109861458350818,
		"GuardNPC",
		guardFloorPos,
		guardFloorPos + Vector3.new(0, 0, 5),
		kppFolder,
		function()
			buildFallbackNPC(kppFolder, "GuardFallback", guardFloorPos, guardFloorPos + Vector3.new(0, 0, 5), true)
		end
	)

	-- Striped red-and-white animated barrier gate (шлагбаум) wrapped in a pivotable Model for LivingWorldService
	local barriersFolder = BuildUtils.getOrCreateFolder(parent, "AnimatedKppBarriers")
	BuildUtils.createPart({
		Name = "BarrierPost",
		Size = Vector3.new(0.85, 3.4, 0.85),
		Position = Vector3.new(-75, 1.7, -9.0),
		Color = Color3.fromRGB(214, 152, 32),
		Material = Enum.Material.Metal,
		Parent = kppFolder,
	})
	local barrierModel = Instance.new("Model")
	barrierModel.Name = "KppBarrierArm_1"
	local pivotPart = BuildUtils.createPart({
		Name = "Pivot",
		Size = Vector3.new(0.4, 0.4, 0.4),
		Position = Vector3.new(-75, 2.8, -9.0),
		Color = DARK_STEEL_COLOR,
		Material = Enum.Material.Metal,
		CanCollide = false,
		CastShadow = false,
		Parent = barrierModel,
	})
	barrierModel.PrimaryPart = pivotPart
	barrierModel:SetAttribute("TriggerX", -75)
	barrierModel:SetAttribute("TriggerZ", 0)
	BuildUtils.createPart({
		Name = "BarrierCounterweight",
		Size = Vector3.new(0.55, 0.65, 1.0),
		Position = Vector3.new(-75, 2.8, -9.55),
		Color = DARK_STEEL_COLOR,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = barrierModel,
	})
	local stripeCount = 12
	local armLen = 18.0
	local segLen = armLen / stripeCount
	for s = 1, stripeCount do
		local zPos = -8.75 + (s - 0.5) * segLen
		BuildUtils.createPart({
			Name = "BarrierArmStripe",
			Size = Vector3.new(0.24, 0.3, segLen),
			Position = Vector3.new(-75, 2.8, zPos),
			Color = if s % 2 == 1 then Color3.fromRGB(218, 44, 40) else Color3.fromRGB(242, 244, 248),
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			CastShadow = false,
			Parent = barrierModel,
		})
	end
	barrierModel.Parent = barriersFolder

	-- Concrete safety bollards along KPP sidewalk
	for _, zPos in { -9.5, 9.5 } do
		BuildUtils.createVerticalCylinder(
			"KPPBollard",
			0.32,
			2.4,
			Vector3.new(-72.2, 1.2, zPos),
			Color3.fromRGB(224, 178, 36),
			Enum.Material.Metal,
			kppFolder
		)
	end
end

--- Builds a detailed parked stylized classic Russian car with Russian license plates.
local function buildParkedCar(
	parent: Instance,
	name: string,
	origin: Vector3,
	rotationY: number,
	bodyColor: Color3,
	plateLetters: string,
	plateDigits: string,
	plateRegion: string,
	scale: number?
)
	local s = scale or 1.0
	local carModel = Instance.new("Model")
	carModel.Name = name
	local cf = CFrame.new(origin) * CFrame.Angles(0, rotationY, 0)

	-- Lower chassis / body
	BuildUtils.createPart({
		Name = "BodyLower",
		Size = Vector3.new(6.2 * s, 2.1 * s, 13.6 * s),
		CFrame = cf * CFrame.new(0, 1.9 * s, 0),
		Color = bodyColor,
		Material = Enum.Material.SmoothPlastic,
		Reflectance = 0.15,
		Parent = carModel,
	})
	-- Cabin / greenhouse + snow dusting on roof and hood
	BuildUtils.createPart({
		Name = "Cabin",
		Size = Vector3.new(5.5 * s, 1.8 * s, 6.8 * s),
		CFrame = cf * CFrame.new(0, 3.85 * s, -0.3 * s),
		Color = bodyColor,
		Material = Enum.Material.SmoothPlastic,
		Reflectance = 0.15,
		Parent = carModel,
	})
	BuildUtils.createPart({
		Name = "CarRoofSnow",
		Size = Vector3.new(5.1 * s, 0.18 * s, 6.3 * s),
		CFrame = cf * CFrame.new(0, 4.82 * s, -0.3 * s),
		Color = Color3.fromRGB(208, 218, 232),
		Material = Enum.Material.Snow,
		CanCollide = false,
		CastShadow = false,
		Parent = carModel,
	})
	BuildUtils.createPart({
		Name = "CarHoodSnow",
		Size = Vector3.new(5.6 * s, 0.14 * s, 3.3 * s),
		CFrame = cf * CFrame.new(0, 3.0 * s, 4.9 * s),
		Color = Color3.fromRGB(208, 218, 232),
		Material = Enum.Material.Snow,
		CanCollide = false,
		CastShadow = false,
		Parent = carModel,
	})
	-- Tinted windshields
	BuildUtils.createPart({
		Name = "WindshieldFront",
		Size = Vector3.new(5.1 * s, 1.4 * s, 0.15 * s),
		CFrame = cf * CFrame.new(0, 3.8 * s, 3.12 * s),
		Color = Color3.fromRGB(48, 66, 82),
		Material = Enum.Material.Glass,
		Reflectance = 0.35,
		Parent = carModel,
	})
	BuildUtils.createPart({
		Name = "WindshieldRear",
		Size = Vector3.new(5.1 * s, 1.4 * s, 0.15 * s),
		CFrame = cf * CFrame.new(0, 3.8 * s, -3.72 * s),
		Color = Color3.fromRGB(48, 66, 82),
		Material = Enum.Material.Glass,
		Reflectance = 0.35,
		Parent = carModel,
	})
	-- Bumpers
	for _, zSign in { -1, 1 } do
		BuildUtils.createPart({
			Name = "Bumper",
			Size = Vector3.new(6.3 * s, 0.55 * s, 0.45 * s),
			CFrame = cf * CFrame.new(0, 1.15 * s, zSign * 6.95 * s),
			Color = Color3.fromRGB(36, 38, 42),
			Material = Enum.Material.Metal,
			Parent = carModel,
		})
	end
	-- Headlights & taillights
	for _, xSign in { -1, 1 } do
		BuildUtils.createPart({
			Name = "Headlight",
			Size = Vector3.new(1.0 * s, 0.55 * s, 0.15 * s),
			CFrame = cf * CFrame.new(xSign * 2.1 * s, 2.1 * s, 6.84 * s),
			Color = Color3.fromRGB(255, 242, 200),
			Material = Enum.Material.Neon,
			CastShadow = false,
			Parent = carModel,
		})
		BuildUtils.createPart({
			Name = "Taillight",
			Size = Vector3.new(1.1 * s, 0.5 * s, 0.15 * s),
			CFrame = cf * CFrame.new(xSign * 2.05 * s, 2.1 * s, -6.84 * s),
			Color = Color3.fromRGB(215, 42, 40),
			Material = Enum.Material.Neon,
			CastShadow = false,
			Parent = carModel,
		})
	end
	-- Authentic GOST R 50577-2018 license plates front (+Z) & rear (-Z)
	for _, zSign in { -1, 1 } do
		local rotY = if zSign > 0 then math.pi else 0
		PlateModelBuilder.build({
			name = if zSign > 0 then "CarLicensePlateFront" else "CarLicensePlateRear",
			letters = plateLetters,
			digits = plateDigits,
			region = plateRegion,
			width = 2.55 * s,
			thickness = 0.06,
			cframe = cf * CFrame.new(0, 1.74 * s, zSign * 6.84 * s) * CFrame.Angles(0, rotY, 0),
			includeBolts = true,
			highDetail = true,
			emitPointLight = false,
			parent = carModel,
		})
	end
	-- 4 Cylindrical Wheels + alloy rims
	for _, xSign in { -1, 1 } do
		for _, zOff in { -4.1 * s, 4.1 * s } do
			BuildUtils.createCylinder({
				Name = "Wheel",
				Size = Vector3.new(0.85 * s, 2.3 * s, 2.3 * s),
				CFrame = cf * CFrame.new(xSign * 2.95 * s, 1.15 * s, zOff),
				Color = Color3.fromRGB(28, 28, 30),
				Material = Enum.Material.Rubber,
				Parent = carModel,
			})
			BuildUtils.createCylinder({
				Name = "Rim",
				Size = Vector3.new(0.92 * s, 1.35 * s, 1.35 * s),
				CFrame = cf * CFrame.new(xSign * 2.95 * s, 1.15 * s, zOff),
				Color = Color3.fromRGB(184, 188, 194),
				Material = Enum.Material.Metal,
				CastShadow = false,
				Parent = carModel,
			})
		end
	end

	carModel.Parent = parent
end

local function buildStreetProps(parent: Instance)
	local propsFolder = BuildUtils.getOrCreateFolder(parent, "StreetProps")

	-- Realistic cylindrical street light poles with tapered bases along the central road
	for _, xPos in { -32, 0, 32 } do
		for _, zSign in { -1, 1 } do
			local zPos = zSign * 17.0
			BuildUtils.createVerticalCylinder(
				"PoleConcreteBase",
				0.55,
				1.4,
				Vector3.new(xPos, 0.7, zPos),
				Color3.fromRGB(132, 130, 124),
				Enum.Material.Concrete,
				propsFolder
			)
			BuildUtils.createVerticalCylinder(
				"LightPole",
				0.24,
				15.5,
				Vector3.new(xPos, 8.2, zPos),
				Color3.fromRGB(64, 68, 74),
				Enum.Material.Metal,
				propsFolder
			)
			BuildUtils.createPart({
				Name = "LightArm",
				Size = Vector3.new(0.3, 0.3, 3.2),
				Position = Vector3.new(xPos, 15.8, zPos - zSign * 1.4),
				Color = Color3.fromRGB(64, 68, 74),
				Material = Enum.Material.Metal,
				Parent = propsFolder,
			})
			local lamp = BuildUtils.createPart({
				Name = "StreetLampBulb",
				Size = Vector3.new(0.85, 0.25, 1.45),
				Position = Vector3.new(xPos, 15.6, zPos - zSign * 2.8),
				Color = Color3.fromRGB(255, 226, 175),
				Material = Enum.Material.Neon,
				CanCollide = false,
				CastShadow = false,
				Parent = propsFolder,
			})
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(255, 218, 160)
			light.Brightness = 2.15
			light.Range = 48
			light.Shadows = true
			light.Parent = lamp
		end
	end

	-- Sagging catenary power lines + festive New Year garland bulbs anchored strictly to real LightPoles
	local garlandColors = {
		Color3.fromRGB(255, 78, 72),
		Color3.fromRGB(255, 210, 66),
		Color3.fromRGB(72, 224, 128),
		Color3.fromRGB(76, 178, 255),
	}
	local poleXs = { -32, 0, 32 }
	local sag = 0.95
	for _, zPos in { -17.0, 17.0 } do
		for i = 1, #poleXs - 1 do
			local x1, x2 = poleXs[i], poleXs[i + 1]
			local steps = 6
			for s = 1, steps do
				local t1 = (s - 1) / steps
				local t2 = s / steps
				local tMid = (t1 + t2) / 2
				local p1 = Vector3.new(x1 + (x2 - x1) * t1, 15.6 - math.sin(t1 * math.pi) * sag, zPos)
				local p2 = Vector3.new(x1 + (x2 - x1) * t2, 15.6 - math.sin(t2 * math.pi) * sag, zPos)
				local pMid = Vector3.new(x1 + (x2 - x1) * tMid, 15.6 - math.sin(tMid * math.pi) * sag, zPos)
				local len = (p2 - p1).Magnitude
				BuildUtils.createPart({
					Name = "PowerWireSegment",
					Size = Vector3.new(0.11, 0.11, len + 0.05),
					CFrame = CFrame.lookAt((p1 + p2) / 2, p2),
					Color = Color3.fromRGB(24, 26, 30),
					Material = Enum.Material.Metal,
					CanCollide = false,
					CastShadow = false,
					Parent = propsFolder,
				})
				BuildUtils.createBall({
					Name = "StreetGarlandBulb",
					Size = Vector3.new(0.42, 0.42, 0.42),
					Position = pMid - Vector3.new(0, 0.28, 0),
					Color = garlandColors[((i + s) % #garlandColors) + 1],
					Material = Enum.Material.Neon,
					CanCollide = false,
					CastShadow = false,
					Parent = propsFolder,
				})
			end
		end
	end

	-- Fire safety shield (пожарный щит) with 3D bucket, crowbar, hose reel & sand label
	BuildUtils.createPart({
		Name = "FireShieldBoard",
		Size = Vector3.new(0.3, 4.5, 5.5),
		Position = Vector3.new(75.2, 3.5, -13.0),
		Color = Color3.fromRGB(186, 36, 34),
		Material = Enum.Material.Wood,
		Parent = propsFolder,
	})
	BuildUtils.createPart({
		Name = "FireBucket",
		Size = Vector3.new(0.65, 1.0, 0.65),
		CFrame = CFrame.new(74.9, 3.9, -14.2) * CFrame.Angles(0, 0, math.rad(12)),
		Color = Color3.fromRGB(218, 44, 40),
		Material = Enum.Material.Metal,
		Parent = propsFolder,
	})
	BuildUtils.createPart({
		Name = "FireCrowbar",
		Size = Vector3.new(0.16, 2.8, 0.16),
		Position = Vector3.new(74.95, 3.6, -12.6),
		Color = DARK_STEEL_COLOR,
		Material = Enum.Material.Metal,
		Parent = propsFolder,
	})
	BuildUtils.createCylinder({
		Name = "FireHoseReel",
		Size = Vector3.new(0.45, 1.5, 1.5),
		Position = Vector3.new(74.85, 3.6, -11.4),
		Color = Color3.fromRGB(210, 206, 198),
		Material = Enum.Material.Fabric,
		Parent = propsFolder,
	})
	local sandBox = BuildUtils.createPart({
		Name = "FireSandBox",
		Size = Vector3.new(2.2, 1.8, 3.2),
		Position = Vector3.new(73.8, 0.9, -13.0),
		Color = Color3.fromRGB(186, 36, 34),
		Material = Enum.Material.Metal,
		Parent = propsFolder,
	})
	BuildUtils.attachSignGui(
		sandBox,
		Enum.NormalId.Left,
		"ПЕСОК",
		Color3.fromRGB(186, 36, 34),
		Color3.fromRGB(245, 245, 240),
		nil,
		Vector2.new(240, 120)
	)

	-- Corrugated dumpster enclosure & detailed dumpsters at East-South corner
	BuildUtils.createPart({
		Name = "DumpsterScreenBack",
		Size = Vector3.new(0.22, 4.8, 10.2),
		Position = Vector3.new(75.3, 2.4, 12.6),
		Color = Color3.fromRGB(112, 118, 124),
		Material = Enum.Material.Metal,
		Parent = propsFolder,
	})
	for i, zPos in { 10.3, 14.9 } do
		BuildUtils.createPart({
			Name = string.format("Dumpster_%d", i),
			Size = Vector3.new(3.2, 3.0, 3.6),
			Position = Vector3.new(72.8, 1.65, zPos),
			Color = Color3.fromRGB(58, 92, 66),
			Material = Enum.Material.Metal,
			Parent = propsFolder,
		})
		BuildUtils.createPart({
			Name = string.format("DumpsterLid_%d", i),
			Size = Vector3.new(3.4, 0.25, 3.75),
			CFrame = CFrame.new(72.8, 3.2, zPos) * CFrame.Angles(0, 0, math.rad(if i == 1 then -12 else 0)),
			Color = Color3.fromRGB(36, 40, 44),
			Material = Enum.Material.Metal,
			Parent = propsFolder,
		})
	end

	-- Rest bench, trash bin & community notice board on North sidewalk (X = 0, Z = -16.2)
	local benchPos = Vector3.new(0, 0.28, -16.2)
	BuildUtils.createPart({
		Name = "RestBenchSeat",
		Size = Vector3.new(6.2, 0.22, 1.5),
		Position = benchPos + Vector3.new(0, 1.35, 0),
		Color = Color3.fromRGB(134, 92, 54),
		Material = Enum.Material.WoodPlanks,
		Parent = propsFolder,
	})
	BuildUtils.createPart({
		Name = "RestBenchBack",
		Size = Vector3.new(6.2, 1.1, 0.2),
		Position = benchPos + Vector3.new(0, 2.2, -0.68),
		Color = Color3.fromRGB(134, 92, 54),
		Material = Enum.Material.WoodPlanks,
		Parent = propsFolder,
	})
	for _, xOff in { -2.6, 2.6 } do
		BuildUtils.createPart({
			Name = "RestBenchLeg",
			Size = Vector3.new(0.28, 1.24, 1.4),
			Position = benchPos + Vector3.new(xOff, 0.62, 0),
			Color = DARK_STEEL_COLOR,
			Material = Enum.Material.Metal,
			Parent = propsFolder,
		})
	end
	BuildUtils.createVerticalCylinder(
		"BenchTrashBin",
		0.55,
		1.5,
		benchPos + Vector3.new(4.2, 0.75, 0),
		Color3.fromRGB(54, 96, 66),
		Enum.Material.Metal,
		propsFolder
	)

	-- ГСК Directional Signpost beside the North rest bench
	local dirPostPos = Vector3.new(-5.2, 0.28, -16.2)
	BuildUtils.createVerticalCylinder(
		"DirectionSignPost",
		0.18,
		6.8,
		dirPostPos + Vector3.new(0, 3.4, 0),
		DARK_STEEL_COLOR,
		Enum.Material.Metal,
		propsFolder
	)
	local dirSign = BuildUtils.createPart({
		Name = "DirectionSignBoard",
		Size = Vector3.new(4.6, 1.8, 0.24),
		Position = dirPostPos + Vector3.new(0, 5.6, 0.30),
		Color = Color3.fromRGB(28, 62, 118),
		Material = Enum.Material.Metal,
		Parent = propsFolder,
	})
	BuildUtils.attachSignGui(
		dirSign,
		Enum.NormalId.Back,
		"<< КПП · БОКСЫ 45–52 · ЁЛКА И ЛАРЁК >>",
		Color3.fromRGB(28, 62, 118),
		Color3.fromRGB(246, 248, 252),
		Color3.fromRGB(242, 188, 42),
		Vector2.new(520, 120)
	)

	-- Self-Service Car Wash / Vacuum Post ("АВТОМОЙКА / ПЫЛЕСОС") on South sidewalk (X = -32, Z = 16.2)
	local washPos = Vector3.new(-32, 0.28, 16.2)
	local washKiosk = BuildUtils.createPart({
		Name = "SelfWashTerminal",
		Size = Vector3.new(2.2, 4.2, 1.3),
		Position = washPos + Vector3.new(0, 2.1, 0),
		Color = Color3.fromRGB(36, 98, 168),
		Material = Enum.Material.Metal,
		Parent = propsFolder,
	})
	BuildUtils.attachSignGui(
		washKiosk,
		Enum.NormalId.Front,
		"ПЫЛЕСОС\nИ ВОСК 24/7",
		Color3.fromRGB(36, 98, 168),
		Color3.fromRGB(246, 224, 92),
		Color3.fromRGB(242, 244, 248),
		Vector2.new(220, 140)
	)
	BuildUtils.createPart({
		Name = "SelfWashRoof",
		Size = Vector3.new(2.5, 0.25, 1.7),
		Position = washPos + Vector3.new(0, 4.325, -0.1),
		Color = Color3.fromRGB(242, 188, 42),
		Material = Enum.Material.Metal,
		Parent = propsFolder,
	})
	BuildUtils.createPart({
		Name = "SelfWashRoofSnow",
		Size = Vector3.new(2.3, 0.22, 1.5),
		Position = washPos + Vector3.new(0, 4.56, -0.1),
		Color = Color3.fromRGB(208, 218, 232),
		Material = Enum.Material.Snow,
		CanCollide = false,
		CastShadow = false,
		Parent = propsFolder,
	})

	-- Garage alley utility details (electrical boxes ЩЭ-ГСК & fuel canisters in X = -32, 0, +32 alleys)
	for _, zSide in { -1, 1 } do
		for _, alleyX in { -32, 0, 32 } do
			local boxPos = Vector3.new(alleyX, 0.4, zSide * 26.0)
			BuildUtils.createVerticalCylinder(
				"AlleyElecPost",
				0.14,
				3.4,
				boxPos + Vector3.new(0, 1.7, 0),
				DARK_STEEL_COLOR,
				Enum.Material.Metal,
				propsFolder
			)
			BuildUtils.createPart({
				Name = "AlleyElecBox",
				Size = Vector3.new(1.1, 1.5, 0.65),
				Position = boxPos + Vector3.new(0, 2.7, 0),
				Color = Color3.fromRGB(168, 172, 178),
				Material = Enum.Material.Metal,
				Parent = propsFolder,
			})
			BuildUtils.createPart({
				Name = "AlleyElecStripe",
				Size = Vector3.new(0.85, 0.22, 0.06),
				Position = boxPos + Vector3.new(0, 2.7, -zSide * 0.35),
				Color = Color3.fromRGB(238, 178, 36),
				Material = Enum.Material.SmoothPlastic,
				CanCollide = false,
				CastShadow = false,
				Parent = propsFolder,
			})
		end
	end

	-- Showcase Leaderboard / Auction Board on South sidewalk (X = 0, Z = 16.3)
	local boardPos = Vector3.new(0, 0.28, 16.3)
	for _, xOff in { -4.4, 4.4 } do
		BuildUtils.createPart({
			Name = "AuctionBoardLeg",
			Size = Vector3.new(0.35, 6.2, 0.35),
			Position = boardPos + Vector3.new(xOff, 3.1, 0.35),
			Color = DARK_STEEL_COLOR,
			Material = Enum.Material.Metal,
			Parent = propsFolder,
		})
	end
	local auctionBoard = BuildUtils.createPart({
		Name = "AuctionShowcaseBoard",
		Size = Vector3.new(9.6, 4.4, 0.35),
		Position = boardPos + Vector3.new(0, 4.6, 0),
		Color = Color3.fromRGB(24, 34, 52),
		Material = Enum.Material.SmoothPlastic,
		Parent = propsFolder,
	})
	BuildUtils.attachSignGui(
		auctionBoard,
		Enum.NormalId.Front,
		"ТОП КОЛЛЕКЦИОНЕРОВ ГСК\nАУКЦИОН И ТОРГИ НОМЕРОВ — СКОРО",
		Color3.fromRGB(24, 36, 58),
		Color3.fromRGB(244, 206, 64),
		Color3.fromRGB(64, 134, 224),
		Vector2.new(560, 250)
	)

	-- Air / Tire Pump Station ("ПОДКАЧКА ШИН") at North sidewalk (X = 32, Z = -15.6)
	local airPos = Vector3.new(32, 0.28, -15.6)
	local airBox = BuildUtils.createPart({
		Name = "TireAirStation",
		Size = Vector3.new(2.2, 3.8, 1.4),
		Position = airPos + Vector3.new(-2.8, 1.9, 0),
		Color = Color3.fromRGB(38, 92, 158),
		Material = Enum.Material.Metal,
		Parent = propsFolder,
	})
	BuildUtils.attachSignGui(
		airBox,
		Enum.NormalId.Back,
		"ПОДКАЧКА\nШИН",
		Color3.fromRGB(38, 92, 158),
		Color3.fromRGB(245, 248, 255),
		Color3.fromRGB(242, 190, 46),
		Vector2.new(220, 260)
	)
	for t = 1, 3 do
		BuildUtils.createVerticalCylinder(
			string.format("StreetTire_%d", t),
			1.1,
			0.65,
			airPos + Vector3.new(-5.2, 0.32 + (t - 1) * 0.65, 0),
			Color3.fromRGB(32, 32, 34),
			Enum.Material.Rubber,
			propsFolder
		)
	end

	-- Two Parked Classic Russian Cars in the cooperative courtyard (clear of 100-deg gate arcs & driveways)
	buildParkedCar(propsFolder, "ParkedCar_Zhiguli", Vector3.new(32.0, 0.15, 11.4), math.rad(90), Color3.fromRGB(168, 52, 46), "ААА", "777", "77", 0.80)
	buildParkedCar(propsFolder, "ParkedCar_Niva", Vector3.new(-32.0, 0.15, -11.4), math.rad(-90), Color3.fromRGB(224, 222, 212), "ООО", "001", "97", 0.80)

	-- Shop Kiosk (Ларёк / Магазин) at the East end of the ГСК street (facing -X)
	local kioskPos = Vector3.new(70.5, 0, 0)
	local kioskFolder = BuildUtils.getOrCreateFolder(propsFolder, "ShopKiosk")

	BuildUtils.createPart({
		Name = "KioskBase",
		Size = Vector3.new(10.5, 0.45, 13.0),
		Position = kioskPos + Vector3.new(-0.5, 0.225, 0),
		Color = Color3.fromRGB(136, 134, 128),
		Material = Enum.Material.Concrete,
		Parent = kioskFolder,
	})
	BuildUtils.createPart({
		Name = "KioskBackWall",
		Size = Vector3.new(0.5, 8.6, 11.4),
		Position = kioskPos + Vector3.new(4.2, 4.75, 0),
		Color = Color3.fromRGB(224, 226, 230),
		Material = Enum.Material.Metal,
		Parent = kioskFolder,
	})
	for _, zSign in { -1, 1 } do
		-- Sized strictly between Front (-3.9) and Back (3.95) walls to avoid corner Z-fighting
		BuildUtils.createPart({
			Name = "KioskSideWall",
			Size = Vector3.new(7.85, 8.6, 0.5),
			Position = kioskPos + Vector3.new(0.025, 4.75, zSign * 5.45),
			Color = Color3.fromRGB(224, 226, 230),
			Material = Enum.Material.Metal,
			Parent = kioskFolder,
		})
	end
	BuildUtils.createPart({
		Name = "KioskFrontLower",
		Size = Vector3.new(0.5, 3.2, 11.4),
		Position = kioskPos + Vector3.new(-4.15, 2.05, 0),
		Color = Color3.fromRGB(36, 82, 148),
		Material = Enum.Material.Metal,
		Parent = kioskFolder,
	})
	BuildUtils.createPart({
		Name = "KioskFrontUpper",
		Size = Vector3.new(0.5, 2.2, 11.4),
		Position = kioskPos + Vector3.new(-4.15, 7.95, 0),
		Color = Color3.fromRGB(36, 82, 148),
		Material = Enum.Material.Metal,
		Parent = kioskFolder,
	})
	for _, zSign in { -1, 1 } do
		BuildUtils.createPart({
			Name = "KioskFrontPillar",
			Size = Vector3.new(0.5, 3.2, 1.4),
			Position = kioskPos + Vector3.new(-4.15, 5.25, zSign * 5.0),
			Color = Color3.fromRGB(36, 82, 148),
			Material = Enum.Material.Metal,
			Parent = kioskFolder,
		})
	end
	BuildUtils.createPart({
		Name = "KioskCounterSill",
		Size = Vector3.new(1.3, 0.22, 8.56),
		Position = kioskPos + Vector3.new(-4.4, 3.76, 0),
		Color = Color3.fromRGB(214, 216, 220),
		Material = Enum.Material.SmoothPlastic,
		Parent = kioskFolder,
	})
	BuildUtils.createPart({
		Name = "KioskWindowGlass",
		Size = Vector3.new(0.1, 2.98, 8.56),
		Position = kioskPos + Vector3.new(-4.15, 5.36, 0),
		Color = Color3.fromRGB(165, 205, 230),
		Material = Enum.Material.Glass,
		Transparency = 0.72,
		CanCollide = false,
		Parent = kioskFolder,
	})
	BuildUtils.createPart({
		Name = "KioskRoof",
		Size = Vector3.new(11.4, 0.55, 12.8),
		Position = kioskPos + Vector3.new(-0.8, 9.325, 0),
		Color = Color3.fromRGB(48, 52, 58),
		Material = Enum.Material.Metal,
		Parent = kioskFolder,
	})
	BuildUtils.createPart({
		Name = "KioskRoofSnow",
		Size = Vector3.new(11.0, 0.48, 12.4),
		Position = kioskPos + Vector3.new(-0.8, 9.84, 0),
		Color = Color3.fromRGB(208, 218, 232),
		Material = Enum.Material.Snow,
		CanCollide = false,
		CastShadow = false,
		Parent = kioskFolder,
	})

	-- Striped fabric awning over the shop counter (cleanly in front of shutter box)
	for a = 1, 9 do
		local zOff = -4.0 + (a - 1) * 1.0
		BuildUtils.createPart({
			Name = "KioskAwningStripe",
			Size = Vector3.new(1.9, 0.14, 0.94),
			CFrame = CFrame.new(kioskPos + Vector3.new(-5.76, 6.46, zOff)) * CFrame.Angles(0, 0, math.rad(16)),
			Color = if a % 2 == 1 then Color3.fromRGB(214, 52, 46) else Color3.fromRGB(244, 244, 240),
			Material = Enum.Material.Fabric,
			CastShadow = false,
			Parent = kioskFolder,
		})
	end

	local shopSign = BuildUtils.createPart({
		Name = "KioskSign",
		Size = Vector3.new(0.16, 1.62, 10.6),
		Position = kioskPos + Vector3.new(-4.52, 8.14, 0),
		Color = Color3.fromRGB(242, 186, 38),
		Material = Enum.Material.SmoothPlastic,
		Parent = kioskFolder,
	})
	BuildUtils.attachSignGui(
		shopSign,
		Enum.NormalId.Left,
		"ЧАЙНАЯ ЛАВКА // МАГАЗИН",
		Color3.fromRGB(242, 186, 38),
		Color3.fromRGB(24, 30, 42),
		Color3.fromRGB(28, 62, 118),
		Vector2.new(640, 110)
	)

	-- Coffee Vending Machine ("КОФЕ 24/7") next to the kiosk
	local coffeeMachine = BuildUtils.createPart({
		Name = "CoffeeVendingMachine",
		Size = Vector3.new(2.0, 5.2, 2.2),
		Position = kioskPos + Vector3.new(-3.2, 3.05, 6.9),
		Color = Color3.fromRGB(48, 34, 28),
		Material = Enum.Material.Metal,
		Parent = kioskFolder,
	})
	BuildUtils.attachSignGui(
		coffeeMachine,
		Enum.NormalId.Left,
		"КОФЕ\n24/7",
		Color3.fromRGB(48, 34, 28),
		Color3.fromRGB(246, 206, 98),
		Color3.fromRGB(214, 152, 48),
		Vector2.new(200, 320)
	)

	-- Wooden shipping pallet & cylindrical oil drums beside the kiosk
	BuildUtils.createPart({
		Name = "KioskPallet",
		Size = Vector3.new(3.0, 0.35, 3.4),
		Position = kioskPos + Vector3.new(-0.2, 0.32, -8.8),
		Color = Color3.fromRGB(138, 106, 68),
		Material = Enum.Material.WoodPlanks,
		Parent = kioskFolder,
	})
	for d, zOff in { -7.9, -9.7 } do
		BuildUtils.createVerticalCylinder(
			string.format("KioskOilDrum_%d", d),
			0.75,
			2.6,
			kioskPos + Vector3.new(-0.2, 1.8, zOff),
			if d == 1 then Color3.fromRGB(46, 102, 156) else Color3.fromRGB(186, 52, 46),
			Enum.Material.Metal,
			kioskFolder
		)
	end

	local kioskLamp = BuildUtils.createPart({
		Name = "KioskLamp",
		Size = Vector3.new(0.4, 0.16, 4.2),
		Position = kioskPos + Vector3.new(-1.0, 8.9, 0),
		Color = Color3.fromRGB(255, 232, 184),
		Material = Enum.Material.Neon,
		CanCollide = false,
		CastShadow = false,
		Parent = kioskFolder,
	})
	local kioskLight = Instance.new("PointLight")
	kioskLight.Color = Color3.fromRGB(255, 228, 178)
	kioskLight.Brightness = 1.6
	kioskLight.Range = 20
	kioskLight.Shadows = false
	kioskLight.Parent = kioskLamp

	for _, levelY in { 2.4, 4.4, 6.4 } do
		BuildUtils.createPart({
			Name = "KioskShelf",
			Size = Vector3.new(1.4, 0.14, 9.6),
			Position = kioskPos + Vector3.new(3.1, levelY, 0),
			Color = Color3.fromRGB(140, 110, 78),
			Material = Enum.Material.Wood,
			Parent = kioskFolder,
		})
	end
	local itemColors = {
		Color3.fromRGB(204, 52, 48),
		Color3.fromRGB(48, 122, 194),
		Color3.fromRGB(224, 176, 42),
		Color3.fromRGB(62, 156, 86),
	}
	for i = 1, 7 do
		BuildUtils.createPart({
			Name = string.format("KioskItem_%d", i),
			Size = Vector3.new(0.65, 1.0, 0.65),
			Position = kioskPos + Vector3.new(3.1, 4.95, -3.6 + (i - 1) * 1.2),
			Color = itemColors[((i - 1) % #itemColors) + 1],
			Material = Enum.Material.Plastic,
			CanCollide = false,
			CastShadow = false,
			Parent = kioskFolder,
		})
		BuildUtils.createPart({
			Name = string.format("KioskTopBox_%d", i),
			Size = Vector3.new(0.9, 0.75, 0.9),
			Position = kioskPos + Vector3.new(3.1, 6.85, -3.6 + (i - 1) * 1.2),
			Color = Color3.fromRGB(178, 144, 104),
			Material = Enum.Material.Cardboard,
			CanCollide = false,
			CastShadow = false,
			Parent = kioskFolder,
		})
	end

	BuildUtils.createPart({
		Name = "KioskShutterBox",
		Size = Vector3.new(0.36, 0.52, 8.8),
		Position = kioskPos + Vector3.new(-4.60, 6.94, 0),
		Color = Color3.fromRGB(156, 160, 166),
		Material = Enum.Material.Metal,
		Parent = kioskFolder,
	})

	for _, zOff in { -3.2, 0, 3.2 } do
		BuildUtils.createPart({
			Name = "KioskCanopyArm",
			Size = Vector3.new(1.1, 0.12, 0.12),
			Position = kioskPos + Vector3.new(-5.1, 8.98, zOff),
			Color = DARK_STEEL_COLOR,
			Material = Enum.Material.Metal,
			CanCollide = false,
			CastShadow = false,
			Parent = kioskFolder,
		})
		BuildUtils.createPart({
			Name = "KioskCanopyBulb",
			Size = Vector3.new(0.45, 0.16, 0.45),
			Position = kioskPos + Vector3.new(-5.6, 8.83, zOff),
			Color = Color3.fromRGB(255, 232, 178),
			Material = Enum.Material.Neon,
			CanCollide = false,
			CastShadow = false,
			Parent = kioskFolder,
		})
	end

	BuildUtils.createPart({
		Name = "KioskDrinkFridge",
		Size = Vector3.new(2.2, 5.4, 2.2),
		Position = kioskPos + Vector3.new(-3.2, 3.15, -6.9),
		Color = Color3.fromRGB(228, 232, 238),
		Material = Enum.Material.Metal,
		Parent = kioskFolder,
	})
	BuildUtils.createPart({
		Name = "KioskDrinkFridgeGlass",
		Size = Vector3.new(0.08, 3.8, 1.7),
		Position = kioskPos + Vector3.new(-4.35, 3.3, -6.9),
		Color = Color3.fromRGB(155, 210, 240),
		Material = Enum.Material.Neon,
		Parent = kioskFolder,
	})
	BuildUtils.createPart({
		Name = "KioskACUnit",
		Size = Vector3.new(2.2, 1.6, 0.9),
		Position = kioskPos + Vector3.new(0, 6.8, 6.18),
		Color = Color3.fromRGB(218, 220, 224),
		Material = Enum.Material.Metal,
		Parent = kioskFolder,
	})
	BuildUtils.createVerticalCylinder(
		"KioskTrashBin",
		0.6,
		1.8,
		kioskPos + Vector3.new(-5.0, 1.35, 5.5),
		Color3.fromRGB(54, 96, 66),
		Enum.Material.Metal,
		kioskFolder
	)

	-- Vendor NPC behind kiosk counter
	local vendorFloorPos = kioskPos + Vector3.new(-1.8, 0.45, 0)
	loadAssetModel(
		190248582,
		"VendorNPC",
		vendorFloorPos,
		vendorFloorPos + Vector3.new(-6, 0, 0),
		kioskFolder,
		function()
			buildFallbackNPC(kioskFolder, "VendorFallback", vendorFloorPos, vendorFloorPos + Vector3.new(-6, 0, 0), false)
		end
	)

	local shopPromptPart = BuildUtils.createPart({
		Name = "KioskPromptAnchor",
		Size = Vector3.new(2, 3, 6),
		Position = kioskPos + Vector3.new(-5.5, 3.0, 0),
		Transparency = 1,
		CanCollide = false,
		CastShadow = false,
		Parent = kioskFolder,
	})
	local shopPrompt = Instance.new("ProximityPrompt")
	shopPrompt.Name = "OpenShopPrompt"
	shopPrompt.ActionText = "Открыть Чайную лавку"
	shopPrompt.ObjectText = "Чайная лавка"
	shopPrompt.KeyboardKeyCode = Enum.KeyCode.E
	shopPrompt.MaxActivationDistance = 10
	shopPrompt.HoldDuration = 0
	shopPrompt.RequiresLineOfSight = false
	shopPrompt.Parent = shopPromptPart

	-- Yellow-and-blue cooperative info board near KPP entrance
	local infoBoard = BuildUtils.createPart({
		Name = "CoopInfoBoard",
		Size = Vector3.new(0.4, 5.2, 8.2),
		Position = Vector3.new(-71.5, 4.0, 12.5),
		Color = Color3.fromRGB(32, 46, 86),
		Material = Enum.Material.Metal,
		Parent = propsFolder,
	})
	for _, zOff in { -3.4, 3.4 } do
		BuildUtils.createPart({
			Name = "CoopInfoLeg",
			Size = Vector3.new(0.3, 2.0, 0.3),
			Position = Vector3.new(-71.5, 1.0, 12.5 + zOff),
			Color = DARK_STEEL_COLOR,
			Material = Enum.Material.Metal,
			Parent = propsFolder,
		})
	end
	local infoGui = Instance.new("SurfaceGui")
	infoGui.Face = Enum.NormalId.Right
	infoGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	infoGui.CanvasSize = Vector2.new(420, 260)
	infoGui.LightInfluence = 0
	infoGui.Parent = infoBoard
	local infoBg = Instance.new("Frame")
	infoBg.Size = UDim2.fromScale(1, 1)
	infoBg.BackgroundColor3 = Color3.fromRGB(34, 46, 88)
	infoBg.BorderSizePixel = 6
	infoBg.BorderColor3 = Color3.fromRGB(238, 192, 44)
	infoBg.Parent = infoGui
	local infoTitle = Instance.new("TextLabel")
	infoTitle.Size = UDim2.fromScale(0.9, 0.32)
	infoTitle.Position = UDim2.fromScale(0.05, 0.08)
	infoTitle.BackgroundColor3 = Color3.fromRGB(238, 192, 44)
	infoTitle.BorderSizePixel = 0
	infoTitle.Text = "ДОБРО ПОЖАЛОВАТЬ В ГСК"
	infoTitle.TextColor3 = Color3.fromRGB(22, 28, 42)
	infoTitle.Font = Enum.Font.GothamBold
	infoTitle.TextScaled = true
	infoTitle.Parent = infoBg
	local infoBody = Instance.new("TextLabel")
	infoBody.Size = UDim2.fromScale(0.9, 0.5)
	infoBody.Position = UDim2.fromScale(0.05, 0.44)
	infoBody.BackgroundTransparency = 1
	infoBody.Text = "ЗАНИМАЙТЕ СВОБОДНЫЙ БОКС\nСОБИРАЙТЕ РЕДКИЕ НОМЕРА"
	infoBody.TextColor3 = Color3.fromRGB(242, 245, 250)
	infoBody.Font = Enum.Font.GothamBold
	infoBody.TextScaled = true
	infoBody.Parent = infoBg
end

--- Builds the centerpiece Russian New Year Tree (Новогодняя ёлка) plaza with garlands, gifts & snowman.
local function buildNewYearTreePlaza(parent: Instance)
	local holidayFolder = BuildUtils.getOrCreateFolder(parent, "NewYearPlaza")
	local center = Vector3.new(44, 0.15, 0)

	-- Snowy timber & ice podium around the tree
	BuildUtils.createPart({
		Name = "TreePodiumBase",
		Size = Vector3.new(11.0, 0.45, 11.0),
		Position = center + Vector3.new(0, 0.225, 0),
		Color = Color3.fromRGB(116, 82, 52),
		Material = Enum.Material.WoodPlanks,
		Parent = holidayFolder,
	})
	BuildUtils.createPart({
		Name = "TreePodiumSnow",
		Size = Vector3.new(10.4, 0.22, 10.4),
		Position = center + Vector3.new(0, 0.56, 0),
		Color = Color3.fromRGB(208, 218, 232),
		Material = Enum.Material.Snow,
		CanCollide = false,
		CastShadow = false,
		Parent = holidayFolder,
	})

	-- Corner festive bollards around the tree
	for _, xSign in { -1, 1 } do
		for _, zSign in { -1, 1 } do
			local postPos = center + Vector3.new(xSign * 5.1, 0.45, zSign * 5.1)
			BuildUtils.createVerticalCylinder(
				"TreeFencePost",
				0.22,
				2.4,
				postPos + Vector3.new(0, 1.2, 0),
				Color3.fromRGB(168, 42, 38),
				Enum.Material.Metal,
				holidayFolder
			)
			BuildUtils.createBall({
				Name = "TreeFenceBulb",
				Size = Vector3.new(0.55, 0.55, 0.55),
				Position = postPos + Vector3.new(0, 2.55, 0),
				Color = Color3.fromRGB(255, 214, 110),
				Material = Enum.Material.Neon,
				CanCollide = false,
				CastShadow = false,
				Parent = holidayFolder,
			})
		end
	end

	-- Tree trunk
	BuildUtils.createVerticalCylinder(
		"NewYearTreeTrunk",
		0.95,
		4.0,
		center + Vector3.new(0, 2.5, 0),
		Color3.fromRGB(78, 52, 36),
		Enum.Material.Wood,
		holidayFolder
	)

	-- 9 lush 8-point evergreen & snow-dusted tiers tapering smoothly to the top
	local bulbColors = {
		Color3.fromRGB(255, 68, 64),
		Color3.fromRGB(255, 208, 62),
		Color3.fromRGB(68, 178, 255),
		Color3.fromRGB(82, 236, 138),
		Color3.fromRGB(246, 118, 224),
	}
	local tierCount = 9
	for tier = 1, tierCount do
		local tierY = 3.2 + (tier - 1) * 1.85
		local tierWidth = 9.8 - (tier - 1) * 1.02
		local rotY = tier * 0.32

		-- Two crossed layers (45 deg offset) per tier give a rich 8-pointed bough silhouette
		for _, subRot in { 0, math.pi / 4 } do
			BuildUtils.createPart({
				Name = string.format("TreeTier_%d", tier),
				Size = Vector3.new(tierWidth, 1.55, tierWidth),
				CFrame = CFrame.new(center + Vector3.new(0, tierY, 0)) * CFrame.Angles(0, rotY + subRot, 0),
				Color = Color3.fromRGB(20 + tier * 2, 74 + tier * 3, 42),
				Material = Enum.Material.LeafyGrass,
				Parent = holidayFolder,
			})
			BuildUtils.createPart({
				Name = string.format("TreeSnow_%d", tier),
				Size = Vector3.new(tierWidth * 0.92, 0.3, tierWidth * 0.92),
				CFrame = CFrame.new(center + Vector3.new(0, tierY + 0.85, 0)) * CFrame.Angles(0, rotY + subRot, 0),
				Color = Color3.fromRGB(210, 220, 234),
				Material = Enum.Material.Snow,
				CanCollide = false,
				CastShadow = false,
				Parent = holidayFolder,
			})
		end

		-- Glowing ornaments & garland bulbs around the perimeter of this tier
		local bulbsOnTier = math.max(4, 11 - tier)
		local radius = tierWidth * 0.56
		for b = 1, bulbsOnTier do
			local angle = (b / bulbsOnTier) * math.pi * 2 + rotY
			local bx = math.cos(angle) * radius
			local bz = math.sin(angle) * radius
			BuildUtils.createBall({
				Name = string.format("TreeOrnament_%d_%d", tier, b),
				Size = Vector3.new(0.56, 0.56, 0.56),
				Position = center + Vector3.new(bx, tierY - 0.1, bz),
				Color = bulbColors[((tier + b) % #bulbColors) + 1],
				Material = Enum.Material.Neon,
				CanCollide = false,
				CastShadow = false,
				Parent = holidayFolder,
			})
		end
	end

	-- Glowing red star topper & festive warm PointLight
	local topY = 3.2 + (tierCount - 1) * 1.85 + 2.1
	local starCore = BuildUtils.createPart({
		Name = "TreeStarCore",
		Size = Vector3.new(1.5, 1.5, 0.45),
		CFrame = CFrame.new(center + Vector3.new(0, topY, 0)) * CFrame.Angles(0, 0, math.rad(45)),
		Color = Color3.fromRGB(255, 58, 52),
		Material = Enum.Material.Neon,
		CanCollide = false,
		CastShadow = false,
		Parent = holidayFolder,
	})
	BuildUtils.createPart({
		Name = "TreeStarCross",
		Size = Vector3.new(1.5, 1.5, 0.45),
		CFrame = CFrame.new(center + Vector3.new(0, topY, 0)) * CFrame.Angles(0, math.pi / 2, math.rad(45)),
		Color = Color3.fromRGB(255, 58, 52),
		Material = Enum.Material.Neon,
		CanCollide = false,
		CastShadow = false,
		Parent = holidayFolder,
	})
	local treeGlow = Instance.new("PointLight")
	treeGlow.Color = Color3.fromRGB(255, 206, 128)
	treeGlow.Brightness = 2.8
	treeGlow.Range = 50
	treeGlow.Shadows = true
	treeGlow.Parent = starCore

	-- Wrapped colorful gift boxes under the tree
	local gifts = {
		{ Off = Vector3.new(-2.8, 0.63, 2.2), Size = Vector3.new(1.5, 1.2, 1.5), Box = Color3.fromRGB(214, 48, 48), Ribbon = Color3.fromRGB(246, 204, 56) },
		{ Off = Vector3.new(2.7, 0.63, 2.5), Size = Vector3.new(1.8, 1.4, 1.4), Box = Color3.fromRGB(46, 118, 204), Ribbon = Color3.fromRGB(242, 244, 248) },
		{ Off = Vector3.new(-2.4, 0.63, -2.6), Size = Vector3.new(1.4, 1.1, 1.6), Box = Color3.fromRGB(54, 162, 88), Ribbon = Color3.fromRGB(246, 204, 56) },
		{ Off = Vector3.new(2.5, 0.63, -2.4), Size = Vector3.new(1.6, 1.6, 1.6), Box = Color3.fromRGB(232, 178, 42), Ribbon = Color3.fromRGB(214, 48, 48) },
	}
	for idx, g in gifts do
		local gPos = center + g.Off + Vector3.new(0, g.Size.Y / 2, 0)
		BuildUtils.createPart({
			Name = string.format("GiftBox_%d", idx),
			Size = g.Size,
			Position = gPos,
			Color = g.Box,
			Material = Enum.Material.SmoothPlastic,
			Parent = holidayFolder,
		})
		BuildUtils.createPart({
			Name = string.format("GiftRibbon_%d", idx),
			Size = Vector3.new(g.Size.X + 0.08, g.Size.Y + 0.08, 0.25),
			Position = gPos,
			Color = g.Ribbon,
			Material = Enum.Material.Neon,
			CanCollide = false,
			CastShadow = false,
			Parent = holidayFolder,
		})
	end

	-- Cheerful Russian Snowman (Снеговик) beside the tree facing -X
	local smPos = center + Vector3.new(-6.6, 0, 3.8)
	BuildUtils.createBall({
		Name = "SnowmanBottom",
		Size = Vector3.new(2.6, 2.3, 2.6),
		Position = smPos + Vector3.new(0, 1.15, 0),
		Color = Color3.fromRGB(242, 246, 254),
		Material = Enum.Material.Snow,
		Parent = holidayFolder,
	})
	BuildUtils.createBall({
		Name = "SnowmanMiddle",
		Size = Vector3.new(1.9, 1.8, 1.9),
		Position = smPos + Vector3.new(0, 2.8, 0),
		Color = Color3.fromRGB(242, 246, 254),
		Material = Enum.Material.Snow,
		Parent = holidayFolder,
	})
	BuildUtils.createBall({
		Name = "SnowmanHead",
		Size = Vector3.new(1.35, 1.35, 1.35),
		Position = smPos + Vector3.new(0, 4.15, 0),
		Color = Color3.fromRGB(244, 248, 255),
		Material = Enum.Material.Snow,
		Parent = holidayFolder,
	})
	-- Red scarf & carrot nose & metal bucket hat
	BuildUtils.createVerticalCylinder(
		"SnowmanScarf",
		0.72,
		0.32,
		smPos + Vector3.new(0, 3.55, 0),
		Color3.fromRGB(214, 46, 44),
		Enum.Material.Fabric,
		holidayFolder,
		false,
		false
	)
	BuildUtils.createPart({
		Name = "SnowmanCarrotNose",
		Size = Vector3.new(0.65, 0.18, 0.18),
		Position = smPos + Vector3.new(-0.82, 4.15, 0),
		Color = Color3.fromRGB(242, 118, 32),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		CastShadow = false,
		Parent = holidayFolder,
	})
	BuildUtils.createVerticalCylinder(
		"SnowmanBucketHat",
		0.56,
		0.95,
		smPos + Vector3.new(0, 5.15, 0),
		Color3.fromRGB(98, 104, 112),
		Enum.Material.Metal,
		holidayFolder,
		false,
		false
	)
	-- Coal eyes, chest buttons & twig arms
	for _, zEye in { -0.22, 0.22 } do
		BuildUtils.createBall({
			Name = "SnowmanEye",
			Size = Vector3.new(0.16, 0.16, 0.16),
			Position = smPos + Vector3.new(-0.62, 4.35, zEye),
			Color = Color3.fromRGB(24, 24, 28),
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			CastShadow = false,
			Parent = holidayFolder,
		})
	end
	for b = 1, 3 do
		BuildUtils.createBall({
			Name = "SnowmanButton",
			Size = Vector3.new(0.18, 0.18, 0.18),
			Position = smPos + Vector3.new(-0.92, 2.3 + (b - 1) * 0.42, 0),
			Color = Color3.fromRGB(24, 24, 28),
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			CastShadow = false,
			Parent = holidayFolder,
		})
	end
	for _, zSide in { -1, 1 } do
		BuildUtils.createPart({
			Name = "SnowmanArm",
			Size = Vector3.new(0.14, 0.14, 1.35),
			CFrame = CFrame.new(smPos + Vector3.new(0, 2.95, zSide * 1.25)) * CFrame.Angles(zSide * math.rad(-24), 0, 0),
			Color = Color3.fromRGB(88, 58, 36),
			Material = Enum.Material.Wood,
			CanCollide = false,
			CastShadow = false,
			Parent = holidayFolder,
		})
	end

	-- 2 Cozy Plaza Benches flanking the New Year Tree + Glowing Approach Lantern Pillars
	for _, zSide in { -1, 1 } do
		local bPos = center + Vector3.new(0, 0, zSide * 8.6)
		BuildUtils.createPart({
			Name = "PlazaBenchSeat",
			Size = Vector3.new(5.2, 0.22, 1.4),
			Position = bPos + Vector3.new(0, 1.25, 0),
			Color = Color3.fromRGB(134, 92, 54),
			Material = Enum.Material.WoodPlanks,
			Parent = holidayFolder,
		})
		for _, xLeg in { -2.1, 2.1 } do
			BuildUtils.createPart({
				Name = "PlazaBenchLeg",
				Size = Vector3.new(0.26, 1.14, 1.3),
				Position = bPos + Vector3.new(xLeg, 0.57, 0),
				Color = DARK_STEEL_COLOR,
				Material = Enum.Material.Metal,
				Parent = holidayFolder,
			})
		end

		-- Glowing warm approach lantern pillar on West side of the tree
		local lPos = center + Vector3.new(-7.4, 0, zSide * 4.8)
		BuildUtils.createVerticalCylinder(
			"PlazaLanternPole",
			0.18,
			6.2,
			lPos + Vector3.new(0, 3.1, 0),
			DARK_STEEL_COLOR,
			Enum.Material.Metal,
			holidayFolder
		)
		local lanternGlobe = BuildUtils.createBall({
			Name = "PlazaLanternGlobe",
			Size = Vector3.new(0.95, 0.95, 0.95),
			Position = lPos + Vector3.new(0, 6.5, 0),
			Color = Color3.fromRGB(255, 224, 152),
			Material = Enum.Material.Neon,
			CastShadow = false,
			Parent = holidayFolder,
		})
		local pLight = Instance.new("PointLight")
		pLight.Color = Color3.fromRGB(255, 212, 138)
		pLight.Brightness = 1.4
		pLight.Range = 22
		pLight.Shadows = false
		pLight.Parent = lanternGlobe
	end
end

--- Builds animated New Year sky objects: Ded Moroz flying sleigh + reindeer, sky lanterns, and stars.
local function buildFlyingNewYearSkyObjects(parent: Instance)
	local skyFolder = BuildUtils.getOrCreateFolder(parent, "NewYearSky")

	local function addSkyPart(spec: BuildUtils.PartSpec, targetParent: Instance): Part
		spec.CanCollide = false
		spec.CastShadow = false
		spec.Parent = targetParent
		return BuildUtils.createPart(spec)
	end

	-- 1. Flying Ded Moroz Sleigh with 3 Reindeer (-Z is forward along lookAt)
	local sleighModel = Instance.new("Model")
	sleighModel.Name = "DedMorozSleigh"
	sleighModel.Parent = skyFolder

	local sleighOrigin = Vector3.new(0, 62, 0)
	local rootPart = addSkyPart({
		Name = "SleighRoot",
		Size = Vector3.new(1, 1, 1),
		Position = sleighOrigin,
		Transparency = 1,
	}, sleighModel)
	sleighModel.PrimaryPart = rootPart

	-- Main red wooden sleigh hull & backrest
	addSkyPart({
		Name = "SleighBase",
		Size = Vector3.new(3.8, 1.2, 6.2),
		Position = sleighOrigin + Vector3.new(0, 0.8, 3.2),
		Color = Color3.fromRGB(192, 34, 38),
		Material = Enum.Material.Wood,
	}, sleighModel)
	addSkyPart({
		Name = "SleighBack",
		Size = Vector3.new(3.8, 2.2, 0.4),
		Position = sleighOrigin + Vector3.new(0, 2.5, 6.1),
		Color = Color3.fromRGB(192, 34, 38),
		Material = Enum.Material.Wood,
	}, sleighModel)
	addSkyPart({
		Name = "SleighBackTrim",
		Size = Vector3.new(4.0, 0.28, 0.48),
		Position = sleighOrigin + Vector3.new(0, 3.74, 6.1),
		Color = Color3.fromRGB(255, 212, 86),
		Material = Enum.Material.Neon,
	}, sleighModel)
	addSkyPart({
		Name = "SleighFrontHood",
		Size = Vector3.new(3.8, 1.35, 0.38),
		CFrame = CFrame.new(sleighOrigin + Vector3.new(0, 1.85, 0.2)) * CFrame.Angles(math.rad(-22), 0, 0),
		Color = Color3.fromRGB(192, 34, 38),
		Material = Enum.Material.Wood,
	}, sleighModel)

	for _, xSign in { -1, 1 } do
		addSkyPart({
			Name = "SleighSide",
			Size = Vector3.new(0.32, 1.15, 5.5),
			Position = sleighOrigin + Vector3.new(xSign * 1.74, 1.98, 3.35),
			Color = Color3.fromRGB(192, 34, 38),
			Material = Enum.Material.Wood,
		}, sleighModel)
		addSkyPart({
			Name = "SleighSideGoldTrim",
			Size = Vector3.new(0.38, 0.22, 5.6),
			Position = sleighOrigin + Vector3.new(xSign * 1.74, 2.66, 3.35),
			Color = Color3.fromRGB(255, 212, 86),
			Material = Enum.Material.Neon,
		}, sleighModel)
		-- Glowing golden sleigh runners
		addSkyPart({
			Name = "SleighRunner",
			Size = Vector3.new(0.24, 0.24, 7.6),
			Position = sleighOrigin + Vector3.new(xSign * 1.55, -0.15, 3.0),
			Color = Color3.fromRGB(255, 214, 92),
			Material = Enum.Material.Neon,
		}, sleighModel)
		addSkyPart({
			Name = "SleighRunnerCurledTip",
			Size = Vector3.new(0.24, 0.24, 1.5),
			CFrame = CFrame.new(sleighOrigin + Vector3.new(xSign * 1.55, 0.35, -1.2)) * CFrame.Angles(math.rad(-42), 0, 0),
			Color = Color3.fromRGB(255, 214, 92),
			Material = Enum.Material.Neon,
		}, sleighModel)
	end

	-- Gift sack & festive boxes in rear of sleigh
	addSkyPart({
		Name = "SleighGiftSack",
		Size = Vector3.new(2.2, 2.0, 2.0),
		Position = sleighOrigin + Vector3.new(0, 2.2, 4.7),
		Color = Color3.fromRGB(172, 38, 44),
		Material = Enum.Material.Fabric,
	}, sleighModel)
	local sackGifts = {
		{ Off = Vector3.new(-0.9, 2.1, 4.0), Color = Color3.fromRGB(54, 168, 94) },
		{ Off = Vector3.new(0.95, 2.2, 4.1), Color = Color3.fromRGB(48, 132, 224) },
		{ Off = Vector3.new(0.1, 3.35, 4.7), Color = Color3.fromRGB(244, 198, 56) },
	}
	for idx, g in sackGifts do
		addSkyPart({
			Name = string.format("SleighGift_%d", idx),
			Size = Vector3.new(0.95, 0.95, 0.95),
			Position = sleighOrigin + g.Off,
			Color = g.Color,
			Material = Enum.Material.SmoothPlastic,
		}, sleighModel)
	end

	-- Ded Moroz figure sitting inside sleigh
	addSkyPart({
		Name = "DedMorozCoat",
		Size = Vector3.new(1.5, 1.85, 1.15),
		Position = sleighOrigin + Vector3.new(0, 2.35, 2.3),
		Color = Color3.fromRGB(204, 34, 42),
		Material = Enum.Material.Fabric,
	}, sleighModel)
	addSkyPart({
		Name = "DedMorozCollar",
		Size = Vector3.new(1.68, 0.36, 1.3),
		Position = sleighOrigin + Vector3.new(0, 3.25, 2.3),
		Color = Color3.fromRGB(242, 246, 252),
		Material = Enum.Material.Fabric,
	}, sleighModel)
	addSkyPart({
		Name = "DedMorozHead",
		Size = Vector3.new(0.9, 0.9, 0.9),
		Position = sleighOrigin + Vector3.new(0, 3.85, 2.3),
		Color = Color3.fromRGB(246, 208, 182),
		Material = Enum.Material.SmoothPlastic,
	}, sleighModel)
	addSkyPart({
		Name = "DedMorozBeard",
		Size = Vector3.new(0.75, 0.85, 0.35),
		Position = sleighOrigin + Vector3.new(0, 3.55, 1.82),
		Color = Color3.fromRGB(246, 248, 252),
		Material = Enum.Material.Fabric,
	}, sleighModel)
	addSkyPart({
		Name = "DedMorozHat",
		Size = Vector3.new(0.98, 0.72, 0.98),
		Position = sleighOrigin + Vector3.new(0, 4.48, 2.3),
		Color = Color3.fromRGB(204, 34, 42),
		Material = Enum.Material.Fabric,
	}, sleighModel)

	local sleighLight = Instance.new("PointLight")
	sleighLight.Color = Color3.fromRGB(255, 218, 128)
	sleighLight.Brightness = 2.4
	sleighLight.Range = 42
	sleighLight.Shadows = false
	sleighLight.Parent = rootPart

	-- Stardust trail behind the sleigh
	local trailEmitterPart = addSkyPart({
		Name = "StardustEmitter",
		Size = Vector3.new(2.0, 1.0, 0.5),
		Position = sleighOrigin + Vector3.new(0, 0.8, 6.9),
		Transparency = 1,
	}, sleighModel)
	local stardust = Instance.new("ParticleEmitter")
	stardust.Name = "MagicStardust"
	stardust.Color = ColorSequence.new(Color3.fromRGB(255, 224, 118), Color3.fromRGB(165, 232, 255))
	stardust.LightEmission = 1
	stardust.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.15),
		NumberSequenceKeypoint.new(0.6, 0.7),
		NumberSequenceKeypoint.new(1, 0),
	})
	stardust.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(1, 1),
	})
	stardust.Lifetime = NumberRange.new(1.5, 2.4)
	stardust.Rate = 30
	stardust.Speed = NumberRange.new(1.2, 3.2)
	stardust.SpreadAngle = Vector2.new(25, 25)
	stardust.Parent = trailEmitterPart

	-- 3 Flying Reindeer in V-formation ahead of the sleigh
	local reindeerSpecs = {
		{ Offset = Vector3.new(-2.1, 0.7, -5.2), IsLeader = false },
		{ Offset = Vector3.new(2.1, 0.7, -5.2), IsLeader = false },
		{ Offset = Vector3.new(0, 1.2, -10.5), IsLeader = true },
	}
	for idx, spec in reindeerSpecs do
		local dPos = sleighOrigin + spec.Offset
		addSkyPart({
			Name = string.format("ReindeerBody_%d", idx),
			Size = Vector3.new(1.15, 1.05, 2.5),
			Position = dPos,
			Color = Color3.fromRGB(134, 86, 52),
			Material = Enum.Material.SmoothPlastic,
		}, sleighModel)
		addSkyPart({
			Name = string.format("ReindeerNeck_%d", idx),
			Size = Vector3.new(0.68, 1.35, 0.75),
			CFrame = CFrame.new(dPos + Vector3.new(0, 0.85, -1.15)) * CFrame.Angles(math.rad(28), 0, 0),
			Color = Color3.fromRGB(134, 86, 52),
			Material = Enum.Material.SmoothPlastic,
		}, sleighModel)
		addSkyPart({
			Name = string.format("ReindeerHead_%d", idx),
			Size = Vector3.new(0.72, 0.72, 1.18),
			Position = dPos + Vector3.new(0, 1.45, -1.75),
			Color = Color3.fromRGB(148, 96, 58),
			Material = Enum.Material.SmoothPlastic,
		}, sleighModel)
		for _, antlerX in { -0.28, 0.28 } do
			addSkyPart({
				Name = string.format("ReindeerAntler_%d", idx),
				Size = Vector3.new(0.14, 1.05, 0.14),
				CFrame = CFrame.new(dPos + Vector3.new(antlerX, 2.25, -1.45)) * CFrame.Angles(math.rad(-14), 0, antlerX * 0.45),
				Color = Color3.fromRGB(232, 198, 134),
				Material = Enum.Material.Metal,
			}, sleighModel)
		end
		for _, legZ in { -0.85, 0.85 } do
			for _, legX in { -0.4, 0.4 } do
				addSkyPart({
					Name = string.format("ReindeerLeg_%d", idx),
					Size = Vector3.new(0.24, 0.9, 0.24),
					CFrame = CFrame.new(dPos + Vector3.new(legX, -0.75, legZ)) * CFrame.Angles(math.rad(-25), 0, 0),
					Color = Color3.fromRGB(98, 62, 38),
					Material = Enum.Material.SmoothPlastic,
				}, sleighModel)
			end
		end
		if spec.IsLeader then
			local nose = addSkyPart({
				Name = "LeaderRedNose",
				Size = Vector3.new(0.42, 0.42, 0.42),
				Position = dPos + Vector3.new(0, 1.42, -2.42),
				Color = Color3.fromRGB(255, 58, 52),
				Material = Enum.Material.Neon,
			}, sleighModel)
			local noseLight = Instance.new("PointLight")
			noseLight.Color = Color3.fromRGB(255, 72, 64)
			noseLight.Brightness = 1.8
			noseLight.Range = 20
			noseLight.Shadows = false
			noseLight.Parent = nose
		end
	end

	-- Glowing golden reins connecting sleigh dash to the reindeer team
	for _, xSign in { -1, 1 } do
		addSkyPart({
			Name = "SleighRein",
			Size = Vector3.new(0.1, 0.1, 10.6),
			CFrame = CFrame.lookAt(
				sleighOrigin + Vector3.new(xSign * 1.1, 1.85, 0.1),
				sleighOrigin + Vector3.new(xSign * 0.35, 1.5, -10.5)
			) * CFrame.new(0, 0, -5.3),
			Color = Color3.fromRGB(255, 212, 86),
			Material = Enum.Material.Neon,
		}, sleighModel)
	end

	-- 2. Floating Glowing Sky Lanterns (Небесные фонарики) & Shimmering Sky Stars
	type SkyFloater = {
		Model: Model,
		BasePos: Vector3,
		DriftRadius: Vector2,
		Speed: number,
		Phase: number,
		SpinSpeed: number,
	}
	local floaters: { SkyFloater } = {}

	local lanternConfigs = {
		{ Pos = Vector3.new(-48, 42, -22), Phase = 0.0, Color = Color3.fromRGB(255, 168, 64) },
		{ Pos = Vector3.new(-16, 48, 28), Phase = 1.1, Color = Color3.fromRGB(255, 146, 58) },
		{ Pos = Vector3.new(22, 44, -26), Phase = 2.2, Color = Color3.fromRGB(255, 186, 82) },
		{ Pos = Vector3.new(54, 50, 18), Phase = 3.1, Color = Color3.fromRGB(255, 154, 62) },
		{ Pos = Vector3.new(-66, 46, 12), Phase = 4.0, Color = Color3.fromRGB(255, 178, 74) },
		{ Pos = Vector3.new(8, 54, -4), Phase = 4.9, Color = Color3.fromRGB(255, 162, 68) },
		{ Pos = Vector3.new(40, 40, -10), Phase = 5.6, Color = Color3.fromRGB(255, 192, 92) },
		{ Pos = Vector3.new(-30, 52, -36), Phase = 2.7, Color = Color3.fromRGB(255, 152, 64) },
	}
	for idx, cfg in lanternConfigs do
		local lantern = Instance.new("Model")
		lantern.Name = string.format("SkyLantern_%d", idx)
		lantern.Parent = skyFolder

		local body = addSkyPart({
			Name = "LanternBody",
			Size = Vector3.new(1.5, 2.1, 1.5),
			Position = cfg.Pos,
			Color = cfg.Color,
			Material = Enum.Material.Neon,
		}, lantern)
		addSkyPart({
			Name = "LanternRim",
			Size = Vector3.new(1.25, 0.22, 1.25),
			Position = cfg.Pos + Vector3.new(0, -1.1, 0),
			Color = Color3.fromRGB(168, 42, 38),
			Material = Enum.Material.SmoothPlastic,
		}, lantern)
		lantern.PrimaryPart = body

		local glow = Instance.new("PointLight")
		glow.Color = cfg.Color
		glow.Brightness = 1.1
		glow.Range = 16
		glow.Shadows = false
		glow.Parent = body

		table.insert(floaters, {
			Model = lantern,
			BasePos = cfg.Pos,
			DriftRadius = Vector2.new(5.5, 4.0),
			Speed = 0.24 + (idx % 3) * 0.05,
			Phase = cfg.Phase,
			SpinSpeed = 0.35,
		})
	end

	local starConfigs = {
		{ Pos = Vector3.new(-36, 62, 0), Phase = 0.4, Color = Color3.fromRGB(255, 224, 118) },
		{ Pos = Vector3.new(18, 66, -18), Phase = 1.8, Color = Color3.fromRGB(162, 232, 255) },
		{ Pos = Vector3.new(58, 58, 12), Phase = 3.2, Color = Color3.fromRGB(255, 218, 104) },
		{ Pos = Vector3.new(-60, 56, 26), Phase = 4.6, Color = Color3.fromRGB(178, 238, 255) },
	}
	for idx, cfg in starConfigs do
		local star = Instance.new("Model")
		star.Name = string.format("SkyStar_%d", idx)
		star.Parent = skyFolder

		local core = addSkyPart({
			Name = "StarCore",
			Size = Vector3.new(1.0, 1.0, 1.0),
			Position = cfg.Pos,
			Color = cfg.Color,
			Material = Enum.Material.Neon,
		}, star)
		star.PrimaryPart = core

		for _, rayAngle in {
			CFrame.Angles(0, 0, 0),
			CFrame.Angles(0, 0, math.rad(90)),
			CFrame.Angles(0, math.rad(90), 0),
			CFrame.Angles(math.rad(45), 0, math.rad(45)),
			CFrame.Angles(math.rad(-45), 0, math.rad(-45)),
		} do
			addSkyPart({
				Name = "StarRay",
				Size = Vector3.new(0.28, 3.8, 0.28),
				CFrame = CFrame.new(cfg.Pos) * rayAngle,
				Color = cfg.Color,
				Material = Enum.Material.Neon,
			}, star)
		end

		table.insert(floaters, {
			Model = star,
			BasePos = cfg.Pos,
			DriftRadius = Vector2.new(3.0, 3.0),
			Speed = 0.2,
			Phase = cfg.Phase,
			SpinSpeed = 0.75,
		})
	end

	-- Sky decorations over ГСК №2 «КРАСНЫЙ МОТОР» (Z = -132): warm crimson & golden sky lanterns + stars
	local motorSkySpecs = {
		{ Pos = Vector3.new(-42, 46, -132), Color = Color3.fromRGB(255, 112, 68), Phase = 0.4, Kind = "Lantern" },
		{ Pos = Vector3.new(-8, 52, -148), Color = Color3.fromRGB(255, 198, 72), Phase = 1.6, Kind = "Star" },
		{ Pos = Vector3.new(26, 48, -118), Color = Color3.fromRGB(255, 92, 64), Phase = 2.8, Kind = "Lantern" },
		{ Pos = Vector3.new(52, 54, -136), Color = Color3.fromRGB(255, 214, 96), Phase = 3.9, Kind = "Star" },
		{ Pos = Vector3.new(-28, 56, -114), Color = Color3.fromRGB(255, 168, 54), Phase = 5.1, Kind = "Lantern" },
		{ Pos = Vector3.new(12, 60, -132), Color = Color3.fromRGB(255, 226, 128), Phase = 0.9, Kind = "Star" },
	}
	for idx, cfg in motorSkySpecs do
		local obj = Instance.new("Model")
		obj.Name = string.format("MotorSky_%d", idx)
		obj.Parent = skyFolder
		if cfg.Kind == "Lantern" then
			local body = addSkyPart({
				Name = "LanternBody",
				Size = Vector3.new(2.2, 3.0, 2.2),
				Position = cfg.Pos,
				Color = cfg.Color,
				Material = Enum.Material.Neon,
				Transparency = 0.1,
			}, obj)
			obj.PrimaryPart = body
			addSkyPart({
				Name = "LanternRim",
				Size = Vector3.new(2.4, 0.32, 2.4),
				Position = cfg.Pos + Vector3.new(0, 1.55, 0),
				Color = Color3.fromRGB(245, 190, 48),
				Material = Enum.Material.Metal,
			}, obj)
		else
			local core = addSkyPart({
				Name = "StarCore",
				Size = Vector3.new(1.1, 1.1, 1.1),
				Position = cfg.Pos,
				Color = cfg.Color,
				Material = Enum.Material.Neon,
			}, obj)
			obj.PrimaryPart = core
			for _, rayAngle in { CFrame.Angles(0, 0, 0), CFrame.Angles(0, 0, math.rad(90)), CFrame.Angles(0, math.rad(90), 0) } do
				addSkyPart({
					Name = "StarRay",
					Size = Vector3.new(0.32, 4.2, 0.32),
					CFrame = CFrame.new(cfg.Pos) * rayAngle,
					Color = cfg.Color,
					Material = Enum.Material.Neon,
				}, obj)
			end
		end
		table.insert(floaters, {
			Model = obj,
			BasePos = cfg.Pos,
			DriftRadius = Vector2.new(3.6, 3.2),
			Speed = 0.22,
			Phase = cfg.Phase,
			SpinSpeed = 0.55,
		})
	end

	-- Sky decorations over ГСК №3 «ПОЛЯРНЫЙ» (Z = +132): Aurora Borealis ribbons + icy-cyan stars
	local auroraSpecs = {
		{ Pos = Vector3.new(-10, 74, 122), Size = Vector3.new(118, 9.5, 1.6), RotY = math.rad(10), Color = Color3.fromRGB(64, 238, 192), Phase = 0.3 },
		{ Pos = Vector3.new(8, 82, 138), Size = Vector3.new(126, 10.5, 1.6), RotY = math.rad(-8), Color = Color3.fromRGB(78, 196, 255), Phase = 1.9 },
		{ Pos = Vector3.new(-4, 89, 148), Size = Vector3.new(104, 8.0, 1.6), RotY = math.rad(5), Color = Color3.fromRGB(154, 118, 255), Phase = 3.4 },
	}
	for idx, a in auroraSpecs do
		local ribbon = Instance.new("Model")
		ribbon.Name = string.format("PolarAurora_%d", idx)
		ribbon.Parent = skyFolder
		local band = addSkyPart({
			Name = "AuroraBand",
			Size = a.Size,
			CFrame = CFrame.new(a.Pos) * CFrame.Angles(math.rad(12), a.RotY, 0),
			Color = a.Color,
			Material = Enum.Material.Neon,
			Transparency = 0.58,
		}, ribbon)
		ribbon.PrimaryPart = band
		table.insert(floaters, {
			Model = ribbon,
			BasePos = a.Pos,
			DriftRadius = Vector2.new(5.0, 2.5),
			Speed = 0.12,
			Phase = a.Phase,
			SpinSpeed = 0.04,
		})
	end

	local polarStarSpecs = {
		{ Pos = Vector3.new(-46, 48, 128), Color = Color3.fromRGB(142, 232, 255), Phase = 0.7 },
		{ Pos = Vector3.new(-12, 54, 146), Color = Color3.fromRGB(186, 244, 255), Phase = 2.1 },
		{ Pos = Vector3.new(22, 50, 118), Color = Color3.fromRGB(98, 238, 212), Phase = 3.5 },
		{ Pos = Vector3.new(54, 56, 136), Color = Color3.fromRGB(172, 218, 255), Phase = 4.8 },
		{ Pos = Vector3.new(4, 58, 132), Color = Color3.fromRGB(220, 246, 255), Phase = 1.3 },
	}
	for idx, cfg in polarStarSpecs do
		local star = Instance.new("Model")
		star.Name = string.format("PolarSkyStar_%d", idx)
		star.Parent = skyFolder
		local core = addSkyPart({
			Name = "StarCore",
			Size = Vector3.new(1.0, 1.0, 1.0),
			Position = cfg.Pos,
			Color = cfg.Color,
			Material = Enum.Material.Neon,
		}, star)
		star.PrimaryPart = core
		for _, rayAngle in {
			CFrame.Angles(0, 0, 0),
			CFrame.Angles(0, 0, math.rad(90)),
			CFrame.Angles(0, math.rad(90), 0),
			CFrame.Angles(math.rad(45), 0, math.rad(45)),
		} do
			addSkyPart({
				Name = "StarRay",
				Size = Vector3.new(0.28, 4.0, 0.28),
				CFrame = CFrame.new(cfg.Pos) * rayAngle,
				Color = cfg.Color,
				Material = Enum.Material.Neon,
			}, star)
		end
		table.insert(floaters, {
			Model = star,
			BasePos = cfg.Pos,
			DriftRadius = Vector2.new(3.4, 3.4),
			Speed = 0.19,
			Phase = cfg.Phase,
			SpinSpeed = 0.65,
		})
	end

	local startTime = os.clock()
	skyAnimConnection = RunService.Heartbeat:Connect(function()
		if not skyFolder.Parent or not sleighModel.Parent then
			if skyAnimConnection then
				skyAnimConnection:Disconnect()
				skyAnimConnection = nil
			end
			return
		end

		local t = os.clock() - startTime
		local theta = t * 0.16
		local pos = Vector3.new(
			88 * math.cos(theta),
			63 + 5.5 * math.sin(theta * 2),
			54 * math.sin(theta)
		)
		local tangent = Vector3.new(
			-88 * math.sin(theta),
			11 * math.cos(theta * 2),
			54 * math.cos(theta)
		).Unit
		local sleighCF = CFrame.lookAt(pos, pos + tangent) * CFrame.Angles(0, 0, math.rad(-8))
		sleighModel:PivotTo(sleighCF)

		for _, item in floaters do
			local angle = t * item.Speed + item.Phase
			local offset = Vector3.new(
				math.cos(angle) * item.DriftRadius.X,
				math.sin(t * 0.8 + item.Phase) * 2.4,
				math.sin(angle) * item.DriftRadius.Y
			)
			item.Model:PivotTo(
				CFrame.new(item.BasePos + offset) * CFrame.Angles(0, t * item.SpinSpeed + item.Phase, 0)
			)
		end
	end)
end

type SatelliteCoopTheme = {
	styleKind: "Motor" | "Polar",
	title: string,
	archColor: Color3,
	signBg: Color3,
	signBorder: Color3,
	fenceColor: Color3,
	boothColor: Color3,
	boothMaterial: Enum.Material,
	boothRoofColor: Color3,
	lampPoleColor: Color3,
	lampGlowColor: Color3,
	treeOrnamentColor: Color3,
	hasSnowman: boolean,
	gatePalette: { Color3 },
}

--- Builds a themed satellite 8-garage cooperative at `zCenter` connected directly to the west highway,
--- complete with custom-styled fence, KPP arch, guard booth, animated barrier arm, themed lamps,
--- courtyard benches, festive spruce centerpiece, and 8 garages with distinct gate colors.
local function buildSatelliteCooperative(
	coopFolder: Folder,
	zCenter: number,
	coopIdx: number,
	theme: SatelliteCoopTheme,
	startGarageNumber: number,
	garages: { Model }
)
	local satFolder = BuildUtils.getOrCreateFolder(coopFolder, string.format("SatelliteCoop_%d", coopIdx))
	local barriersFolder = BuildUtils.getOrCreateFolder(coopFolder, "AnimatedKppBarriers")

	local fenceH = 7.5

	local function addFenceWall(name: string, p1: Vector3, p2: Vector3)
		local delta = p2 - p1
		local len = delta.Magnitude
		local mid = (p1 + p2) / 2
		local look = CFrame.lookAt(mid, p2)
		BuildUtils.createPart({
			Name = name,
			Size = Vector3.new(0.45, fenceH, len),
			CFrame = look * CFrame.new(0, fenceH / 2, 0),
			Color = theme.fenceColor,
			Material = Enum.Material.Concrete,
			Parent = satFolder,
		})
		BuildUtils.createPart({
			Name = name .. "_AccentStripe",
			Size = Vector3.new(0.50, 0.42, len),
			CFrame = look * CFrame.new(0, fenceH - 0.85, 0),
			Color = theme.archColor,
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			CastShadow = false,
			Parent = satFolder,
		})
		BuildUtils.createPart({
			Name = name .. "_SnowCap",
			Size = Vector3.new(0.64, 0.32, len),
			CFrame = look * CFrame.new(0, fenceH + 0.25, 0),
			Color = Color3.fromRGB(208, 218, 232),
			Material = Enum.Material.Snow,
			CanCollide = false,
			CastShadow = false,
			Parent = satFolder,
		})
	end

	addFenceWall("FenceNorth", Vector3.new(-78, 0, zCenter - 58), Vector3.new(78, 0, zCenter - 58))
	addFenceWall("FenceSouth", Vector3.new(-78, 0, zCenter + 58), Vector3.new(78, 0, zCenter + 58))
	addFenceWall("FenceEast", Vector3.new(78, 0, zCenter - 58), Vector3.new(78, 0, zCenter + 58))
	addFenceWall("FenceWestNorth", Vector3.new(-78, 0, zCenter - 58), Vector3.new(-78, 0, zCenter - 10))
	addFenceWall("FenceWestSouth", Vector3.new(-78, 0, zCenter + 10), Vector3.new(-78, 0, zCenter + 58))

	-- Themed KPP Arch + sign for this satellite cooperative
	for _, zOff in { -10.7, 10.7 } do
		BuildUtils.createPart({
			Name = "ArchPillar",
			Size = Vector3.new(1.15, 13.8, 1.15),
			Position = Vector3.new(-78, 6.9, zCenter + zOff),
			Color = theme.archColor,
			Material = Enum.Material.Metal,
			Parent = satFolder,
		})
	end
	BuildUtils.createPart({
		Name = "ArchCrossBeam",
		Size = Vector3.new(1.15, 0.65, 22.6),
		Position = Vector3.new(-78, 14.0, zCenter),
		Color = theme.archColor,
		Material = Enum.Material.Metal,
		Parent = satFolder,
	})
	local signBoard = BuildUtils.createPart({
		Name = "CoopSignBoard",
		Size = Vector3.new(0.7, 2.9, 19.8),
		Position = Vector3.new(-78, 12.0, zCenter),
		Color = theme.signBg,
		Material = Enum.Material.Metal,
		Parent = satFolder,
	})
	for _, face in { Enum.NormalId.Left, Enum.NormalId.Right } do
		BuildUtils.attachSignGui(
			signBoard,
			face,
			theme.title,
			theme.signBg,
			Color3.fromRGB(246, 248, 252),
			theme.signBorder,
			Vector2.new(720, 104)
		)
	end

	-- Themed KPP Guard Booth
	BuildUtils.createPart({
		Name = "GuardBooth",
		Size = Vector3.new(5.0, 5.4, 4.6),
		Position = Vector3.new(-73.5, 2.7, zCenter - 13.5),
		Color = theme.boothColor,
		Material = theme.boothMaterial,
		Parent = satFolder,
	})
	BuildUtils.createPart({
		Name = "GuardBoothWindow",
		Size = Vector3.new(0.2, 1.8, 2.6),
		Position = Vector3.new(-76.02, 3.2, zCenter - 13.5),
		Color = Color3.fromRGB(255, 224, 158),
		Material = Enum.Material.Neon,
		CastShadow = false,
		Parent = satFolder,
	})
	BuildUtils.createPart({
		Name = "GuardBoothRoof",
		Size = Vector3.new(5.8, 0.55, 5.4),
		Position = Vector3.new(-73.5, 5.65, zCenter - 13.5),
		Color = theme.boothRoofColor,
		Material = Enum.Material.Metal,
		Parent = satFolder,
	})

	-- Animated KPP Barrier Arm
	BuildUtils.createPart({
		Name = "BarrierPost",
		Size = Vector3.new(0.85, 3.4, 0.85),
		Position = Vector3.new(-75, 1.7, zCenter - 9.0),
		Color = theme.signBorder,
		Material = Enum.Material.Metal,
		Parent = satFolder,
	})
	local barrierModel = Instance.new("Model")
	barrierModel.Name = string.format("KppBarrierArm_%d", coopIdx)
	local pivotPart = BuildUtils.createPart({
		Name = "Pivot",
		Size = Vector3.new(0.4, 0.4, 0.4),
		Position = Vector3.new(-75, 2.8, zCenter - 9.0),
		Color = DARK_STEEL_COLOR,
		Material = Enum.Material.Metal,
		CanCollide = false,
		CastShadow = false,
		Parent = barrierModel,
	})
	barrierModel.PrimaryPart = pivotPart
	barrierModel:SetAttribute("TriggerX", -75)
	barrierModel:SetAttribute("TriggerZ", zCenter)
	local stripeCount = 12
	local armLen = 18.0
	local segLen = armLen / stripeCount
	for s = 1, stripeCount do
		local zPos = (zCenter - 8.75) + (s - 0.5) * segLen
		BuildUtils.createPart({
			Name = "BarrierArmStripe",
			Size = Vector3.new(0.24, 0.3, segLen),
			Position = Vector3.new(-75, 2.8, zPos),
			Color = if s % 2 == 1 then Color3.fromRGB(218, 44, 40) else Color3.fromRGB(242, 244, 248),
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			CastShadow = false,
			Parent = barrierModel,
		})
	end
	barrierModel.Parent = barriersFolder

	-- Themed street lamps placed strictly in the clear alleys between garages ({ -64.5, -32, 0, 32, 64.5 })
	-- so no pole ever blocks a garage gate, number plate, or owner portrait!
	for _, xLamp in { -64.5, -32, 0, 32, 64.5 } do
		for _, zSign in { -1, 1 } do
			BuildUtils.createVerticalCylinder(
				"SatLampPole",
				0.22,
				14.0,
				Vector3.new(xLamp, 7.0, zCenter + zSign * 15.2),
				theme.lampPoleColor,
				Enum.Material.Metal,
				satFolder
			)
			local head = BuildUtils.createPart({
				Name = "SatLampHead",
				Size = Vector3.new(1.15, 0.24, 0.68),
				Position = Vector3.new(xLamp, 13.8, zCenter + zSign * 13.8),
				Color = theme.lampGlowColor,
				Material = Enum.Material.Neon,
				CanCollide = false,
				CastShadow = false,
				Parent = satFolder,
			})
			local light = Instance.new("PointLight")
			light.Color = theme.lampGlowColor
			light.Brightness = 1.85
			light.Range = 40
			light.Shadows = false
			light.Parent = head
		end

		-- Overhead sagging festive garland strung between opposite street lamps
		local bulbCount = 9
		for b = 1, bulbCount do
			local frac = b / (bulbCount + 1)
			local zBulb = (zCenter - 14.5) + frac * 29.0
			local sag = math.sin(frac * math.pi) * 1.65
			local bulbCol = if b % 2 == 1 then theme.treeOrnamentColor else theme.lampGlowColor
			BuildUtils.createBall({
				Name = "SatStreetGarlandBulb",
				Size = Vector3.new(0.42, 0.42, 0.42),
				Position = Vector3.new(xLamp, 13.4 - sag, zBulb),
				Color = bulbCol,
				Material = Enum.Material.Neon,
				CanCollide = false,
				CastShadow = false,
				Parent = satFolder,
			})
		end
	end

	-- Unique themed street decor placed strictly in clear entrance/plaza/alley zones (zero garage overlap!)
	if theme.styleKind == "Motor" then
		-- 1. Red-and-gold Tire Inflation Station ("ПОДКАЧКА ШИН") in west entrance bay (X = -69.5, clear of garage edge X=-63)
		local airPos = Vector3.new(-69.5, 0.15, zCenter + 15.2)
		BuildUtils.createPart({
			Name = "AirStationBody",
			Size = Vector3.new(2.2, 4.4, 1.4),
			Position = airPos + Vector3.new(0, 2.2, 0),
			Color = Color3.fromRGB(168, 42, 40),
			Material = Enum.Material.Metal,
			Parent = satFolder,
		})
		local airSign = BuildUtils.createPart({
			Name = "AirStationSign",
			Size = Vector3.new(2.4, 0.85, 0.2),
			Position = airPos + Vector3.new(0, 4.85, -0.55),
			Color = Color3.fromRGB(32, 36, 44),
			Material = Enum.Material.Metal,
			Parent = satFolder,
		})
		BuildUtils.attachSignGui(
			airSign,
			Enum.NormalId.Front,
			"ПОДКАЧКА ШИН",
			Color3.fromRGB(134, 34, 34),
			Color3.fromRGB(255, 224, 112),
			nil,
			Vector2.new(260, 72)
		)

		-- 2. Industrial red/amber oil drums & racing tire stacks in clear west & east end zones (outside [-63..+63])
		for _, cluster in {
			{ X = -70.5, Z = zCenter + 11.4 },
			{ X = 67.0, Z = zCenter + 14.0 },
		} do
			for bIdx = 0, 1 do
				BuildUtils.createVerticalCylinder(
					"MotorOilDrum",
					0.82,
					2.4,
					Vector3.new(cluster.X + bIdx * 1.85, 1.35, cluster.Z),
					if bIdx == 0 then Color3.fromRGB(176, 46, 42) else Color3.fromRGB(224, 168, 42),
					Enum.Material.Metal,
					satFolder
				)
			end
			for tIdx = 0, 2 do
				BuildUtils.createVerticalCylinder(
					"MotorTireStack",
					1.0,
					0.62,
					Vector3.new(cluster.X + 3.7, 0.46 + tIdx * 0.62, cluster.Z),
					Color3.fromRGB(28, 30, 34),
					Enum.Material.Rubber,
					satFolder
				)
			end
		end

		-- 3. Parked vintage crimson coupe centered on the middle alley (X = 0, clear of all garage gates & portraits)
		buildParkedCar(
			satFolder,
			"MotorShowCar",
			Vector3.new(0, 0.15, zCenter + 10.6),
			math.rad(90),
			Color3.fromRGB(158, 38, 38),
			"МОР",
			"530",
			"77",
			0.78
		)
	else
		-- 1. Cozy Arctic Tea Pavilion ("ЧАЙНАЯ «ПОЛЯРНИК»") in west entrance bay (X = -70.2, clear of garage edge X=-63)
		local teaPos = Vector3.new(-70.2, 0.15, zCenter + 15.2)
		BuildUtils.createPart({
			Name = "TeaPavilionBody",
			Size = Vector3.new(6.6, 5.2, 4.4),
			Position = teaPos + Vector3.new(0, 2.6, 0),
			Color = Color3.fromRGB(92, 66, 46),
			Material = Enum.Material.Wood,
			Parent = satFolder,
		})
		BuildUtils.createPart({
			Name = "TeaPavilionRoof",
			Size = Vector3.new(7.4, 0.55, 5.2),
			Position = teaPos + Vector3.new(0, 5.45, 0),
			Color = Color3.fromRGB(214, 226, 240),
			Material = Enum.Material.Snow,
			Parent = satFolder,
		})
		local teaWindow = BuildUtils.createPart({
			Name = "TeaPavilionWindow",
			Size = Vector3.new(3.4, 2.0, 0.2),
			Position = teaPos + Vector3.new(0, 2.9, -2.22),
			Color = Color3.fromRGB(255, 224, 154),
			Material = Enum.Material.Neon,
			CastShadow = false,
			Parent = satFolder,
		})
		local teaPrompt = Instance.new("ProximityPrompt")
		teaPrompt.Name = "OpenShopPrompt"
		teaPrompt.ActionText = "Открыть Чайную лавку"
		teaPrompt.ObjectText = "Чайная лавка «Полярник»"
		teaPrompt.KeyboardKeyCode = Enum.KeyCode.E
		teaPrompt.MaxActivationDistance = 10
		teaPrompt.HoldDuration = 0
		teaPrompt.RequiresLineOfSight = false
		teaPrompt.Parent = teaWindow
		local teaSign = BuildUtils.createPart({
			Name = "TeaPavilionSign",
			Size = Vector3.new(6.0, 1.0, 0.2),
			Position = teaPos + Vector3.new(0, 4.75, -2.28),
			Color = Color3.fromRGB(22, 68, 96),
			Material = Enum.Material.Metal,
			Parent = satFolder,
		})
		BuildUtils.attachSignGui(
			teaSign,
			Enum.NormalId.Front,
			"ЧАЙНАЯ «ПОЛЯРНИК»  ·  ГОРЯЧИЙ ЧАЙ",
			Color3.fromRGB(20, 64, 92),
			Color3.fromRGB(238, 246, 255),
			Color3.fromRGB(168, 224, 248),
			Vector2.new(440, 72)
		)

		-- 2. Glowing ice crystal bollards strictly centered in the 3 clear alleys ({ -32, 0, +32 })
		for _, xIce in { -32, 0, 32 } do
			BuildUtils.createPart({
				Name = "PolarIceCrystal",
				Size = Vector3.new(0.95, 3.0, 0.95),
				CFrame = CFrame.new(Vector3.new(xIce, 1.65, zCenter + 16.6)) * CFrame.Angles(0, math.rad(45), 0),
				Color = Color3.fromRGB(142, 226, 255),
				Material = Enum.Material.Ice,
				Transparency = 0.22,
				Parent = satFolder,
			})
			BuildUtils.createPart({
				Name = "PolarIceCore",
				Size = Vector3.new(0.4, 2.3, 0.4),
				Position = Vector3.new(xIce, 1.55, zCenter + 16.6),
				Color = Color3.fromRGB(168, 238, 255),
				Material = Enum.Material.Neon,
				CanCollide = false,
				CastShadow = false,
				Parent = satFolder,
			})
		end

		-- 3. Illuminated Ice Archway framing the polar tree & snowman plaza (center of avenue, clear of garages)
		for _, zArch in { -5.2, 5.2 } do
			BuildUtils.createPart({
				Name = "PolarIceArchPillar",
				Size = Vector3.new(1.3, 8.2, 1.3),
				Position = Vector3.new(46, 4.25, zCenter + zArch),
				Color = Color3.fromRGB(158, 228, 252),
				Material = Enum.Material.Ice,
				Transparency = 0.2,
				Parent = satFolder,
			})
		end
		BuildUtils.createPart({
			Name = "PolarIceArchTop",
			Size = Vector3.new(1.5, 1.2, 12.2),
			Position = Vector3.new(46, 8.6, zCenter),
			Color = Color3.fromRGB(178, 236, 255),
			Material = Enum.Material.Neon,
			Transparency = 0.25,
			CastShadow = false,
			Parent = satFolder,
		})

		-- 4. Parked white winter car centered on the middle alley (X = 0, clear of all garage gates & portraits)
		buildParkedCar(
			satFolder,
			"PolarShowCar",
			Vector3.new(0, 0.15, zCenter + 10.6),
			math.rad(90),
			Color3.fromRGB(224, 230, 238),
			"СЕВ",
			"610",
			"77",
			0.78
		)
	end

	-- Themed courtyard benches placed around the east festive tree plaza (completely clear of all garage facades!)
	for _, zBenchSign in { -1, 1 } do
		BuildUtils.createPart({
			Name = "SatBenchSeat",
			Size = Vector3.new(4.2, 0.24, 1.3),
			Position = Vector3.new(54, 1.2, zCenter + zBenchSign * 7.2),
			Color = theme.boothRoofColor,
			Material = Enum.Material.Wood,
			Parent = satFolder,
		})
		BuildUtils.createPart({
			Name = "SatBenchBack",
			Size = Vector3.new(4.2, 1.1, 0.2),
			Position = Vector3.new(54, 1.85, zCenter + zBenchSign * 7.8),
			Color = theme.boothRoofColor,
			Material = Enum.Material.Wood,
			Parent = satFolder,
		})
	end

	-- Themed courtyard festive spruce tree near the east plaza (clear of overpass at X=66)
	local treeBase = Vector3.new(54, 0.15, zCenter)
	BuildUtils.createVerticalCylinder(
		"SatTreeTrunk",
		0.55,
		3.0,
		treeBase + Vector3.new(0, 1.5, 0),
		Color3.fromRGB(86, 56, 36),
		Enum.Material.Wood,
		satFolder
	)
	for tier = 1, 4 do
		local tierSize = 6.2 - (tier - 1) * 1.25
		local tierY = 3.1 + (tier - 1) * 1.9
		BuildUtils.createPart({
			Name = string.format("SatTreeTier_%d", tier),
			Size = Vector3.new(tierSize, 1.8, tierSize),
			CFrame = CFrame.new(treeBase + Vector3.new(0, tierY, 0)) * CFrame.Angles(0, math.rad(tier * 24), 0),
			Color = Color3.fromRGB(28, 76, 48),
			Material = Enum.Material.LeafyGrass,
			CanCollide = false,
			Parent = satFolder,
		})
		BuildUtils.createPart({
			Name = string.format("SatTreeGlow_%d", tier),
			Size = Vector3.new(tierSize + 0.14, 0.2, tierSize + 0.14),
			CFrame = CFrame.new(treeBase + Vector3.new(0, tierY - 0.4, 0)) * CFrame.Angles(0, math.rad(tier * 24), 0),
			Color = theme.treeOrnamentColor,
			Material = Enum.Material.Neon,
			CanCollide = false,
			CastShadow = false,
			Parent = satFolder,
		})
	end
	BuildUtils.createPart({
		Name = "SatTreeStar",
		Size = Vector3.new(1.1, 1.1, 1.1),
		CFrame = CFrame.new(treeBase + Vector3.new(0, 10.6, 0)) * CFrame.Angles(0, math.rad(45), math.rad(45)),
		Color = theme.treeOrnamentColor,
		Material = Enum.Material.Neon,
		CanCollide = false,
		CastShadow = false,
		Parent = satFolder,
	})

	-- Bonus polar snowman for ГСК №3 «ПОЛЯРНЫЙ»
	if theme.hasSnowman then
		local smPos = Vector3.new(54, 0.15, zCenter + 6.5)
		local radii = { { y = 1.1, r = 2.2 }, { y = 2.8, r = 1.6 }, { y = 4.1, r = 1.1 } }
		for idx, b in radii do
			BuildUtils.createBall({
				Name = string.format("PolarSnowman_%d", idx),
				Size = Vector3.new(b.r, b.r, b.r),
				Position = smPos + Vector3.new(0, b.y, 0),
				Color = Color3.fromRGB(236, 242, 250),
				Material = Enum.Material.Snow,
				Parent = satFolder,
			})
		end
	end

	-- 8 Garages in 2 opposing rows with themed gate palette
	local garageNumber = startGarageNumber
	local paletteIndex = 0
	for _, xPos in GARAGE_X_CENTERS do
		paletteIndex = (paletteIndex % #theme.gatePalette) + 1
		local garage = RussianGarageBuilder.build({
			Name = string.format("Garage_%d", garageNumber),
			Origin = Vector3.new(xPos, 0, zCenter - ROW_Z_OFFSET),
			RotationY = 0,
			GarageNumber = tostring(garageNumber),
			GateColor = theme.gatePalette[paletteIndex],
			Parent = coopFolder,
		})
		table.insert(garages, garage)
		garageNumber += 1
	end
	for _, xPos in GARAGE_X_CENTERS do
		paletteIndex = (paletteIndex % #theme.gatePalette) + 1
		local garage = RussianGarageBuilder.build({
			Name = string.format("Garage_%d", garageNumber),
			Origin = Vector3.new(xPos, 0, zCenter + ROW_Z_OFFSET),
			RotationY = math.pi,
			GarageNumber = tostring(garageNumber),
			GateColor = theme.gatePalette[paletteIndex],
			Parent = coopFolder,
		})
		table.insert(garages, garage)
		garageNumber += 1
	end
end

--- Builds all 3 connected cooperatives (24 garages total) and returns the list of created garage models.
function CooperativeBuilder.build(parent: Instance?): { Model }
	if skyAnimConnection then
		skyAnimConnection:Disconnect()
		skyAnimConnection = nil
	end

	local targetParent = parent or Workspace
	local existing = targetParent:FindFirstChild("GarageCooperative")
	if existing then
		existing:Destroy()
	end

	local coopFolder = Instance.new("Folder")
	coopFolder.Name = "GarageCooperative"
	coopFolder.Parent = targetParent

	buildPerimeterFence(coopFolder)
	buildEntranceCheckpoint(coopFolder)
	buildStreetProps(coopFolder)
	buildNewYearTreePlaza(coopFolder)
	buildFlyingNewYearSkyObjects(coopFolder)
	CityAndNatureBuilder.buildNature(coopFolder)
	CityAndNatureBuilder.buildCitySkyline(coopFolder)

	local garages: { Model } = {}
	local garageNumber = 45
	local paletteIndex = 0

	-- Cooperative 1 (Center, Z = 0): ГСК №1 «АВТОЛЮБИТЕЛЬ» · Boxes 45..52
	for _, xPos in GARAGE_X_CENTERS do
		paletteIndex += 1
		local garage = RussianGarageBuilder.build({
			Name = string.format("Garage_%d", garageNumber),
			Origin = Vector3.new(xPos, 0, -ROW_Z_OFFSET),
			RotationY = 0,
			GarageNumber = tostring(garageNumber),
			GateColor = GATE_PALETTE[paletteIndex],
			Parent = coopFolder,
		})
		table.insert(garages, garage)
		garageNumber += 1
	end
	for _, xPos in GARAGE_X_CENTERS do
		paletteIndex += 1
		local garage = RussianGarageBuilder.build({
			Name = string.format("Garage_%d", garageNumber),
			Origin = Vector3.new(xPos, 0, ROW_Z_OFFSET),
			RotationY = math.pi,
			GarageNumber = tostring(garageNumber),
			GateColor = GATE_PALETTE[paletteIndex],
			Parent = coopFolder,
		})
		table.insert(garages, garage)
		garageNumber += 1
	end

	-- Cooperative 2 (North, Z = -132): ГСК №2 «КРАСНЫЙ МОТОР» (Industrial crimson & amber theme)
	buildSatelliteCooperative(coopFolder, -132, 2, {
		styleKind = "Motor",
		title = "ГСК «КРАСНЫЙ МОТОР»  ·  БОКСЫ 53–60",
		archColor = Color3.fromRGB(134, 42, 42),
		signBg = Color3.fromRGB(112, 30, 32),
		signBorder = Color3.fromRGB(245, 190, 48),
		fenceColor = Color3.fromRGB(154, 138, 130),
		boothColor = Color3.fromRGB(142, 74, 58),
		boothMaterial = Enum.Material.Brick,
		boothRoofColor = Color3.fromRGB(118, 36, 36),
		lampPoleColor = Color3.fromRGB(88, 36, 36),
		lampGlowColor = Color3.fromRGB(255, 198, 112),
		treeOrnamentColor = Color3.fromRGB(255, 186, 56),
		hasSnowman = false,
		gatePalette = {
			Color3.fromRGB(136, 46, 44),
			Color3.fromRGB(112, 64, 48),
			Color3.fromRGB(72, 66, 64),
			Color3.fromRGB(152, 82, 46),
			Color3.fromRGB(98, 42, 46),
			Color3.fromRGB(86, 76, 62),
			Color3.fromRGB(128, 52, 48),
			Color3.fromRGB(64, 58, 60),
		},
	}, 53, garages)

	-- Cooperative 3 (South, Z = +132): ГСК №3 «ПОЛЯРНЫЙ» (Arctic teal & ice-blue theme)
	buildSatelliteCooperative(coopFolder, 132, 3, {
		styleKind = "Polar",
		title = "ГСК «ПОЛЯРНЫЙ»  ·  БОКСЫ 61–68",
		archColor = Color3.fromRGB(32, 92, 116),
		signBg = Color3.fromRGB(20, 68, 96),
		signBorder = Color3.fromRGB(168, 224, 248),
		fenceColor = Color3.fromRGB(142, 152, 162),
		boothColor = Color3.fromRGB(206, 220, 232),
		boothMaterial = Enum.Material.Concrete,
		boothRoofColor = Color3.fromRGB(34, 86, 112),
		lampPoleColor = Color3.fromRGB(44, 72, 94),
		lampGlowColor = Color3.fromRGB(186, 230, 255),
		treeOrnamentColor = Color3.fromRGB(118, 212, 255),
		hasSnowman = true,
		gatePalette = {
			Color3.fromRGB(42, 102, 126),
			Color3.fromRGB(48, 116, 102),
			Color3.fromRGB(64, 88, 124),
			Color3.fromRGB(108, 126, 142),
			Color3.fromRGB(38, 86, 114),
			Color3.fromRGB(58, 108, 96),
			Color3.fromRGB(76, 104, 136),
			Color3.fromRGB(92, 118, 128),
		},
	}, 61, garages)

	return garages
end

return CooperativeBuilder
