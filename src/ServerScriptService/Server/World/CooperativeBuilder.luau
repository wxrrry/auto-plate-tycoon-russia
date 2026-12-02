--!strict
--[[
	CooperativeBuilder: Builds the full Russian ГСК (Garage Cooperative) layout:
	8 garages in 2 opposing rows, concrete perimeter fence, KPP guard booth with
	barrier & entrance sign, street light poles, fire shield, and birch trees.
]]

local InsertService = game:GetService("InsertService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local BuildUtils = require(script.Parent.BuildUtils)
local RussianGarageBuilder = require(script.Parent.RussianGarageBuilder)

local CooperativeBuilder = {}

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

local function buildPerimeterFence(parent: Instance)
	local fenceFolder = BuildUtils.getOrCreateFolder(parent, "PerimeterFence")
	local fenceColor = Color3.fromRGB(146, 144, 138)
	local postColor = Color3.fromRGB(122, 120, 114)
	local height = 7.5

	local function addSegment(name: string, p1: Vector3, p2: Vector3)
		local delta = p2 - p1
		local len = delta.Magnitude
		local mid = (p1 + p2) / 2
		local look = CFrame.lookAt(mid, p2)
		BuildUtils.createPart({
			Name = name,
			Size = Vector3.new(0.45, height, len),
			CFrame = look * CFrame.new(0, height / 2, 0),
			Color = fenceColor,
			Material = Enum.Material.Concrete,
			Parent = fenceFolder,
		})
	end

	-- North, South, East continuous perimeter walls
	addSegment("FenceNorth", Vector3.new(-78, 0, -58), Vector3.new(78, 0, -58))
	addSegment("FenceSouth", Vector3.new(-78, 0, 58), Vector3.new(78, 0, 58))
	addSegment("FenceEast", Vector3.new(78, 0, -58), Vector3.new(78, 0, 58))

	-- West wall split around the main cooperative entrance (Z = -10 to +10)
	addSegment("FenceWestNorth", Vector3.new(-78, 0, -58), Vector3.new(-78, 0, -10))
	addSegment("FenceWestSouth", Vector3.new(-78, 0, 10), Vector3.new(-78, 0, 58))

	-- Closed metal cooperative gates across the West entrance
	BuildUtils.createPart({
		Name = "CoopClosedGate",
		Size = Vector3.new(0.35, height, 20.0),
		Position = Vector3.new(-78, height / 2, 0),
		Color = Color3.fromRGB(54, 62, 72),
		Material = Enum.Material.Metal,
		Parent = fenceFolder,
	})

	-- Tall invisible boundary walls so players cannot climb/jump out of the cooperative
	local barrierHeight = 40
	local barriers = {
		{ Size = Vector3.new(158, barrierHeight, 2), Pos = Vector3.new(0, barrierHeight / 2, -58.5) },
		{ Size = Vector3.new(158, barrierHeight, 2), Pos = Vector3.new(0, barrierHeight / 2, 58.5) },
		{ Size = Vector3.new(2, barrierHeight, 118), Pos = Vector3.new(-78.5, barrierHeight / 2, 0) },
		{ Size = Vector3.new(2, barrierHeight, 118), Pos = Vector3.new(78.5, barrierHeight / 2, 0) },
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

	-- Corner & entrance posts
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
			Size = Vector3.new(1.1, height + 0.6, 1.1),
			Position = pos + Vector3.new(0, (height + 0.6) / 2, 0),
			Color = postColor,
			Material = Enum.Material.Concrete,
			Parent = fenceFolder,
		})
	end
end

local function buildEntranceCheckpoint(parent: Instance)
	local kppFolder = BuildUtils.getOrCreateFolder(parent, "EntranceKPP")

	-- Overhead entrance arch sign: "ГСК «АВТОЛЮБИТЕЛЬ»"
	for _, zPos in { -10, 10 } do
		BuildUtils.createPart({
			Name = "ArchPillar",
			Size = Vector3.new(1.0, 13.5, 1.0),
			Position = Vector3.new(-78, 6.75, zPos),
			Color = Color3.fromRGB(54, 58, 64),
			Material = Enum.Material.Metal,
			Parent = kppFolder,
		})
	end

	local signBoard = BuildUtils.createPart({
		Name = "CoopSignBoard",
		Size = Vector3.new(0.6, 3.0, 21.0),
		Position = Vector3.new(-78, 12.2, 0),
		Color = Color3.fromRGB(32, 68, 122),
		Material = Enum.Material.Metal,
		Parent = kppFolder,
	})

	for _, face in { Enum.NormalId.Left, Enum.NormalId.Right } do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 50
		gui.Parent = signBoard

		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundColor3 = Color3.fromRGB(28, 62, 114)
		label.BorderSizePixel = 2
		label.BorderColor3 = Color3.fromRGB(230, 234, 240)
		label.Text = "ГСК «АВТОЛЮБИТЕЛЬ»"
		label.TextColor3 = Color3.fromRGB(242, 244, 248)
		label.Font = Enum.Font.GothamBold
		label.TextScaled = true
		label.Parent = gui
	end

	-- Detailed Guard Booth (КПП / Будка сторожа) at X = -73.5, Z = -13.5
	local boothPos = Vector3.new(-73.5, 0, -13.5)
	-- Concrete plinth
	BuildUtils.createPart({
		Name = "GuardBoothBase",
		Size = Vector3.new(7.4, 0.4, 7.4),
		Position = boothPos + Vector3.new(0, 0.2, 0),
		Color = Color3.fromRGB(132, 130, 124),
		Material = Enum.Material.Concrete,
		Parent = kppFolder,
	})

	-- Hollow booth walls so interior & guard are visible through the window
	-- Back wall (-Z)
	BuildUtils.createPart({
		Name = "BoothWallBack",
		Size = Vector3.new(6.8, 7.6, 0.5),
		Position = boothPos + Vector3.new(0, 4.2, -3.15),
		Color = Color3.fromRGB(168, 152, 134),
		Material = Enum.Material.Brick,
		Parent = kppFolder,
	})
	-- Left wall (-X)
	BuildUtils.createPart({
		Name = "BoothWallLeft",
		Size = Vector3.new(0.5, 7.6, 6.8),
		Position = boothPos + Vector3.new(-3.15, 4.2, 0),
		Color = Color3.fromRGB(168, 152, 134),
		Material = Enum.Material.Brick,
		Parent = kppFolder,
	})
	-- Right wall (+X) with metal door
	BuildUtils.createPart({
		Name = "BoothWallRight",
		Size = Vector3.new(0.5, 7.6, 6.8),
		Position = boothPos + Vector3.new(3.15, 4.2, 0),
		Color = Color3.fromRGB(168, 152, 134),
		Material = Enum.Material.Brick,
		Parent = kppFolder,
	})
	BuildUtils.createPart({
		Name = "BoothDoor",
		Size = Vector3.new(0.14, 6.2, 2.8),
		Position = boothPos + Vector3.new(3.42, 3.5, -1.2),
		Color = Color3.fromRGB(58, 72, 86),
		Material = Enum.Material.Metal,
		Parent = kppFolder,
	})
	-- Front wall (+Z, facing the road) with wide observation window opening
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
	-- Window sill & glass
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

	-- Sloped metal roof with front visor
	BuildUtils.createPart({
		Name = "GuardBoothRoof",
		Size = Vector3.new(7.8, 0.45, 8.2),
		Position = boothPos + Vector3.new(0, 8.2, 0.3),
		Color = Color3.fromRGB(54, 58, 62),
		Material = Enum.Material.Metal,
		Parent = kppFolder,
	})

	-- "КПП / ОХРАНА" sign above window (+Z = NormalId.Back)
	local kppSign = BuildUtils.createPart({
		Name = "KPPSign",
		Size = Vector3.new(4.6, 1.0, 0.12),
		Position = boothPos + Vector3.new(0, 7.1, 3.45),
		Color = Color3.fromRGB(28, 62, 118),
		Material = Enum.Material.SmoothPlastic,
		Parent = kppFolder,
	})
	local kppGui = Instance.new("SurfaceGui")
	kppGui.Adornee = kppSign
	kppGui.Face = Enum.NormalId.Back
	kppGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	kppGui.CanvasSize = Vector2.new(320, 70)
	kppGui.LightInfluence = 0
	kppGui.Parent = kppSign
	local kppLabel = Instance.new("TextLabel")
	kppLabel.Size = UDim2.fromScale(1, 1)
	kppLabel.BackgroundColor3 = Color3.fromRGB(28, 62, 118)
	kppLabel.BorderSizePixel = 2
	kppLabel.BorderColor3 = Color3.fromRGB(235, 240, 248)
	kppLabel.Text = "КПП // ОХРАНА"
	kppLabel.TextColor3 = Color3.fromRGB(245, 248, 255)
	kppLabel.Font = Enum.Font.GothamBold
	kppLabel.TextScaled = true
	kppLabel.Parent = kppGui

	-- Interior desk, lamp, and Security Guard NPC (Сторож)
	local boothLamp = BuildUtils.createPart({
		Name = "BoothLamp",
		Size = Vector3.new(1.6, 0.16, 0.4),
		Position = boothPos + Vector3.new(0, 7.8, 0.5),
		Color = Color3.fromRGB(255, 224, 168),
		Material = Enum.Material.Neon,
		Parent = kppFolder,
	})
	local boothLight = Instance.new("PointLight")
	boothLight.Color = Color3.fromRGB(255, 218, 158)
	boothLight.Brightness = 1.4
	boothLight.Range = 16
	boothLight.Parent = boothLamp

	BuildUtils.createPart({
		Name = "BoothDesk",
		Size = Vector3.new(4.2, 0.18, 1.8),
		Position = boothPos + Vector3.new(0, 2.8, 1.9),
		Color = Color3.fromRGB(122, 92, 62),
		Material = Enum.Material.Wood,
		Parent = kppFolder,
	})

	-- Security Guard NPC from Creator Store (asset 109861458350818) standing behind the desk
	local guardFloorPos = boothPos + Vector3.new(0, 0.4, 0.8)
	loadAssetModel(
		109861458350818,
		"GuardNPC",
		guardFloorPos,
		guardFloorPos + Vector3.new(0, 0, 5),
		kppFolder,
		function()
			-- Minimal fallback if offline/asset unavailable
			BuildUtils.createPart({
				Name = "GuardFallback",
				Size = Vector3.new(1.8, 4.5, 1.0),
				Position = guardFloorPos + Vector3.new(0, 2.25, 0),
				Color = Color3.fromRGB(36, 52, 82),
				Material = Enum.Material.Fabric,
				Parent = kppFolder,
			})
		end
	)

	-- Lowered barrier gate (шлагбаум) in closed position
	BuildUtils.createPart({
		Name = "BarrierPost",
		Size = Vector3.new(0.8, 3.2, 0.8),
		Position = Vector3.new(-75, 1.6, -9.5),
		Color = Color3.fromRGB(204, 148, 36),
		Material = Enum.Material.Metal,
		Parent = kppFolder,
	})
	BuildUtils.createPart({
		Name = "BarrierArm",
		Size = Vector3.new(0.24, 0.3, 18.5),
		Position = Vector3.new(-75, 2.8, 0),
		Color = Color3.fromRGB(214, 48, 44),
		Material = Enum.Material.Metal,
		Parent = kppFolder,
	})
end

local function buildStreetProps(parent: Instance)
	local propsFolder = BuildUtils.getOrCreateFolder(parent, "StreetProps")

	-- Street light poles along the central road
	for _, xPos in { -32, 0, 32 } do
		for _, zSign in { -1, 1 } do
			local zPos = zSign * 17.0
			BuildUtils.createPart({
				Name = "LightPole",
				Size = Vector3.new(0.45, 16.0, 0.45),
				Position = Vector3.new(xPos, 8.0, zPos),
				Color = Color3.fromRGB(64, 68, 74),
				Material = Enum.Material.Metal,
				Parent = propsFolder,
			})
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
				Size = Vector3.new(0.8, 0.25, 1.4),
				Position = Vector3.new(xPos, 15.6, zPos - zSign * 2.8),
				Color = Color3.fromRGB(255, 226, 175),
				Material = Enum.Material.Neon,
				Parent = propsFolder,
			})
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(255, 220, 165)
			light.Brightness = 1.4
			light.Range = 36
			light.Shadows = true
			light.Parent = lamp
		end
	end

	-- Fire safety shield (пожарный щит) at East-North corner
	BuildUtils.createPart({
		Name = "FireShieldBoard",
		Size = Vector3.new(0.3, 4.5, 5.5),
		Position = Vector3.new(75.2, 3.5, -13.0),
		Color = Color3.fromRGB(186, 36, 34),
		Material = Enum.Material.Wood,
		Parent = propsFolder,
	})
	BuildUtils.createPart({
		Name = "FireSandBox",
		Size = Vector3.new(2.2, 1.8, 3.2),
		Position = Vector3.new(73.8, 0.9, -13.0),
		Color = Color3.fromRGB(186, 36, 34),
		Material = Enum.Material.Metal,
		Parent = propsFolder,
	})

	-- Dumpster containers at East-South corner
	for i, zPos in { 10.5, 14.8 } do
		BuildUtils.createPart({
			Name = string.format("Dumpster_%d", i),
			Size = Vector3.new(3.2, 3.2, 3.6),
			Position = Vector3.new(73.2, 1.6, zPos),
			Color = Color3.fromRGB(58, 92, 66),
			Material = Enum.Material.Metal,
			Parent = propsFolder,
		})
	end

	-- Shop Kiosk (Ларёк / Магазин) at the East end of the ГСК street (facing -X)
	local kioskPos = Vector3.new(70.5, 0, 0)
	local kioskFolder = BuildUtils.getOrCreateFolder(propsFolder, "ShopKiosk")

	-- Concrete step podium
	BuildUtils.createPart({
		Name = "KioskBase",
		Size = Vector3.new(10.5, 0.45, 13.0),
		Position = kioskPos + Vector3.new(-0.5, 0.225, 0),
		Color = Color3.fromRGB(136, 134, 128),
		Material = Enum.Material.Concrete,
		Parent = kioskFolder,
	})
	-- Back, North, South walls
	BuildUtils.createPart({
		Name = "KioskBackWall",
		Size = Vector3.new(0.5, 8.6, 11.4),
		Position = kioskPos + Vector3.new(4.2, 4.75, 0),
		Color = Color3.fromRGB(224, 226, 230),
		Material = Enum.Material.Metal,
		Parent = kioskFolder,
	})
	for _, zSign in { -1, 1 } do
		BuildUtils.createPart({
			Name = "KioskSideWall",
			Size = Vector3.new(8.8, 8.6, 0.5),
			Position = kioskPos + Vector3.new(0, 4.75, zSign * 5.45),
			Color = Color3.fromRGB(224, 226, 230),
			Material = Enum.Material.Metal,
			Parent = kioskFolder,
		})
	end
	-- Front wall (-X, facing the cooperative street) with wide shop window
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
	-- Exterior counter sill & shop window glass
	BuildUtils.createPart({
		Name = "KioskCounterSill",
		Size = Vector3.new(1.3, 0.22, 8.6),
		Position = kioskPos + Vector3.new(-4.4, 3.7, 0),
		Color = Color3.fromRGB(214, 216, 220),
		Material = Enum.Material.SmoothPlastic,
		Parent = kioskFolder,
	})
	BuildUtils.createPart({
		Name = "KioskWindowGlass",
		Size = Vector3.new(0.1, 3.2, 8.6),
		Position = kioskPos + Vector3.new(-4.15, 5.25, 0),
		Color = Color3.fromRGB(165, 205, 230),
		Material = Enum.Material.Glass,
		Transparency = 0.72,
		CanCollide = false,
		Parent = kioskFolder,
	})

	-- Overhanging kiosk roof & fascia
	BuildUtils.createPart({
		Name = "KioskRoof",
		Size = Vector3.new(11.4, 0.55, 12.8),
		Position = kioskPos + Vector3.new(-0.8, 9.3, 0),
		Color = Color3.fromRGB(48, 52, 58),
		Material = Enum.Material.Metal,
		Parent = kioskFolder,
	})

	-- Bright Shop Sign facing -X (Enum.NormalId.Left)
	local shopSign = BuildUtils.createPart({
		Name = "KioskSign",
		Size = Vector3.new(0.16, 1.8, 10.6),
		Position = kioskPos + Vector3.new(-4.5, 8.1, 0),
		Color = Color3.fromRGB(242, 186, 38),
		Material = Enum.Material.SmoothPlastic,
		Parent = kioskFolder,
	})
	local shopGui = Instance.new("SurfaceGui")
	shopGui.Adornee = shopSign
	shopGui.Face = Enum.NormalId.Left
	shopGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	shopGui.CanvasSize = Vector2.new(640, 110)
	shopGui.LightInfluence = 0
	shopGui.Parent = shopSign
	local shopLabel = Instance.new("TextLabel")
	shopLabel.Size = UDim2.fromScale(1, 1)
	shopLabel.BackgroundColor3 = Color3.fromRGB(242, 186, 38)
	shopLabel.BorderSizePixel = 4
	shopLabel.BorderColor3 = Color3.fromRGB(28, 62, 118)
	shopLabel.Text = "АВТО-ЛАРЁК // МАГАЗИН"
	shopLabel.TextColor3 = Color3.fromRGB(24, 30, 42)
	shopLabel.Font = Enum.Font.GothamBold
	shopLabel.TextScaled = true
	shopLabel.Parent = shopGui

	-- Interior kiosk light, shelves, items, and Prompt
	local kioskLamp = BuildUtils.createPart({
		Name = "KioskLamp",
		Size = Vector3.new(0.4, 0.16, 4.2),
		Position = kioskPos + Vector3.new(-1.0, 8.9, 0),
		Color = Color3.fromRGB(255, 232, 184),
		Material = Enum.Material.Neon,
		Parent = kioskFolder,
	})
	local kioskLight = Instance.new("PointLight")
	kioskLight.Color = Color3.fromRGB(255, 228, 178)
	kioskLight.Brightness = 1.6
	kioskLight.Range = 20
	kioskLight.Parent = kioskLamp

	-- Back shelf inside kiosk with colorful goods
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
			Parent = kioskFolder,
		})
		BuildUtils.createPart({
			Name = string.format("KioskTopBox_%d", i),
			Size = Vector3.new(0.9, 0.75, 0.9),
			Position = kioskPos + Vector3.new(3.1, 6.85, -3.6 + (i - 1) * 1.2),
			Color = Color3.fromRGB(178, 144, 104),
			Material = Enum.Material.Cardboard,
			Parent = kioskFolder,
		})
	end

	-- Rolled-up metal shutter box above the shop window
	BuildUtils.createPart({
		Name = "KioskShutterBox",
		Size = Vector3.new(0.65, 0.75, 9.2),
		Position = kioskPos + Vector3.new(-4.45, 7.05, 0),
		Color = Color3.fromRGB(156, 160, 166),
		Material = Enum.Material.Metal,
		Parent = kioskFolder,
	})

	-- Canopy spotlights illuminating the shop sign & counter
	for _, zOff in { -3.2, 0, 3.2 } do
		BuildUtils.createPart({
			Name = "KioskCanopyArm",
			Size = Vector3.new(1.1, 0.12, 0.12),
			Position = kioskPos + Vector3.new(-5.1, 9.15, zOff),
			Color = DARK_STEEL_COLOR,
			Material = Enum.Material.Metal,
			Parent = kioskFolder,
		})
		BuildUtils.createPart({
			Name = "KioskCanopyBulb",
			Size = Vector3.new(0.45, 0.16, 0.45),
			Position = kioskPos + Vector3.new(-5.6, 9.0, zOff),
			Color = Color3.fromRGB(255, 232, 178),
			Material = Enum.Material.Neon,
			Parent = kioskFolder,
		})
	end

	-- Exterior beverage fridge on the left side of the kiosk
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
		Size = Vector3.new(0.1, 3.8, 1.7),
		Position = kioskPos + Vector3.new(-4.32, 3.3, -6.9),
		Color = Color3.fromRGB(155, 210, 240),
		Material = Enum.Material.Neon,
		Parent = kioskFolder,
	})

	-- AC outdoor unit on the right side wall
	BuildUtils.createPart({
		Name = "KioskACUnit",
		Size = Vector3.new(2.2, 1.6, 0.9),
		Position = kioskPos + Vector3.new(0, 6.8, 6.1),
		Color = Color3.fromRGB(218, 220, 224),
		Material = Enum.Material.Metal,
		Parent = kioskFolder,
	})

	-- Trash bin beside the kiosk step
	BuildUtils.createPart({
		Name = "KioskTrashBin",
		Size = Vector3.new(1.2, 1.8, 1.2),
		Position = kioskPos + Vector3.new(-5.0, 1.35, 5.5),
		Color = Color3.fromRGB(54, 96, 66),
		Material = Enum.Material.Metal,
		Parent = kioskFolder,
	})

	-- Vendor NPC from Creator Store (asset 190248582) behind the kiosk counter
	local vendorFloorPos = kioskPos + Vector3.new(-1.8, 0.45, 0)
	loadAssetModel(
		190248582,
		"VendorNPC",
		vendorFloorPos,
		vendorFloorPos + Vector3.new(-6, 0, 0),
		kioskFolder,
		function()
			BuildUtils.createPart({
				Name = "VendorFallback",
				Size = Vector3.new(1.0, 4.5, 1.8),
				Position = vendorFloorPos + Vector3.new(0, 2.25, 0),
				Color = Color3.fromRGB(64, 96, 148),
				Material = Enum.Material.Fabric,
				Parent = kioskFolder,
			})
		end
	)

	-- Interactive Prompt for the Shop Kiosk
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
	shopPrompt.ActionText = "Открыть магазин"
	shopPrompt.ObjectText = "Авто-ларёк"
	shopPrompt.MaxActivationDistance = 10
	shopPrompt.HoldDuration = 0
	shopPrompt.Parent = shopPromptPart

	-- Yellow-and-blue cooperative info board near KPP entrance (like in reference photo)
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

	-- Overhead black power lines along the street poles
	for _, zPos in { -17.0, 17.0 } do
		BuildUtils.createPart({
			Name = "PowerLine",
			Size = Vector3.new(124, 0.14, 0.14),
			Position = Vector3.new(0, 15.6, zPos),
			Color = Color3.fromRGB(22, 24, 28),
			Material = Enum.Material.Metal,
			CastShadow = false,
			Parent = propsFolder,
		})
	end
end

local function buildBirchTrees(parent: Instance)
	local treesFolder = BuildUtils.getOrCreateFolder(parent, "PineTrees")
	local treeCoords = {
		Vector3.new(-88, 0, -45),
		Vector3.new(-88, 0, -18),
		Vector3.new(-88, 0, 20),
		Vector3.new(-88, 0, 48),
		Vector3.new(-42, 0, -70),
		Vector3.new(12, 0, -72),
		Vector3.new(58, 0, -68),
		Vector3.new(-35, 0, 70),
		Vector3.new(28, 0, 72),
		Vector3.new(90, 0, -35),
		Vector3.new(90, 0, 0),
		Vector3.new(90, 0, 35),
	}

	for idx, pos in treeCoords do
		local trunkHeight = 14 + (idx % 3) * 3
		BuildUtils.createPart({
			Name = string.format("PineTrunk_%d", idx),
			Size = Vector3.new(1.5, trunkHeight, 1.5),
			Position = pos + Vector3.new(0, trunkHeight / 2, 0),
			Color = Color3.fromRGB(82, 56, 38),
			Material = Enum.Material.Wood,
			Parent = treesFolder,
		})
		-- 3 tiered spruce foliage layers
		for tier = 1, 3 do
			local tierWidth = 11.5 - (tier - 1) * 2.8
			local tierY = trunkHeight * 0.55 + (tier - 1) * 3.8
			BuildUtils.createPart({
				Name = string.format("PineFoliage_%d_%d", idx, tier),
				Size = Vector3.new(tierWidth, 3.4, tierWidth),
				Position = pos + Vector3.new(0, tierY, 0),
				Color = Color3.fromRGB(36, 76, 44),
				Material = Enum.Material.Grass,
				Parent = treesFolder,
			})
		end
	end
end

local function buildBackgroundBuildings(parent: Instance)
	local bgFolder = BuildUtils.getOrCreateFolder(parent, "BackgroundBuildings")

	-- Outer asphalt road running past the West KPP gate
	BuildUtils.createPart({
		Name = "OuterCityRoad",
		Size = Vector3.new(26, 0.18, 340),
		Position = Vector3.new(-102, 0.04, 0),
		Color = Color3.fromRGB(54, 56, 60),
		Material = Enum.Material.Asphalt,
		Parent = bgFolder,
	})

	local litColors = {
		Color3.fromRGB(252, 224, 148),
		Color3.fromRGB(168, 222, 248),
		Color3.fromRGB(224, 186, 242),
		Color3.fromRGB(248, 242, 220),
	}

	-- Helper to build a tall Russian panel apartment block (многоэтажка)
	local function addPanelHouse(name: string, center: Vector3, rotationY: number, width: number, floors: number, wallColor: Color3)
		local depth = 26
		local floorHeight = 7.0
		local totalHeight = floors * floorHeight
		local baseCF = CFrame.new(center) * CFrame.Angles(0, rotationY, 0)

		BuildUtils.createPart({
			Name = name .. "_Body",
			Size = Vector3.new(width, totalHeight, depth),
			CFrame = baseCF * CFrame.new(0, totalHeight / 2, 0),
			Color = wallColor,
			Material = Enum.Material.Concrete,
			Parent = bgFolder,
		})

		-- Roof parapet & elevator shaft
		BuildUtils.createPart({
			Name = name .. "_RoofTrim",
			Size = Vector3.new(width + 0.8, 1.2, depth + 0.8),
			CFrame = baseCF * CFrame.new(0, totalHeight + 0.6, 0),
			Color = Color3.fromRGB(92, 96, 102),
			Material = Enum.Material.Concrete,
			Parent = bgFolder,
		})
		BuildUtils.createPart({
			Name = name .. "_RoofBox",
			Size = Vector3.new(8, 5, 8),
			CFrame = baseCF * CFrame.new(0, totalHeight + 3.5, 0),
			Color = Color3.fromRGB(132, 134, 138),
			Material = Enum.Material.Concrete,
			Parent = bgFolder,
		})

		-- Dense window grid on both long faces
		local cols = math.floor(width / 6.5)
		for _, zSign in { -1, 1 } do
			for floorIdx = 1, floors do
				for colIdx = 1, cols do
					local xOff = -width / 2 + 3.5 + (colIdx - 1) * ((width - 7) / math.max(1, cols - 1))
					local yPos = (floorIdx - 0.5) * floorHeight
					local seed = (floorIdx * 7 + colIdx * 13 + (if zSign > 0 then 3 else 11))
					local isLit = (seed % 4 == 0)
					local winColor = if isLit
						then litColors[(seed % #litColors) + 1]
						else Color3.fromRGB(46, 54, 66)
					BuildUtils.createPart({
						Name = "Win",
						Size = Vector3.new(3.4, 3.6, 0.25),
						CFrame = baseCF * CFrame.new(xOff, yPos, zSign * (depth / 2 + 0.05)),
						Color = winColor,
						Material = if isLit then Enum.Material.Neon else Enum.Material.Glass,
						CastShadow = false,
						Parent = bgFolder,
					})
				end
			end
		end
	end

	-- Tall 9-12 story Russian apartment skyline surrounding the cooperative
	addPanelHouse("PanelNorth_1", Vector3.new(-74, 0, -112), 0, 72, 9, Color3.fromRGB(168, 170, 174))
	addPanelHouse("PanelNorth_2", Vector3.new(8, 0, -118), 0, 82, 11, Color3.fromRGB(180, 176, 168))
	addPanelHouse("PanelNorth_3", Vector3.new(96, 0, -108), math.rad(-12), 68, 8, Color3.fromRGB(162, 166, 172))

	addPanelHouse("PanelSouth_1", Vector3.new(-68, 0, 112), 0, 74, 10, Color3.fromRGB(164, 168, 174))
	addPanelHouse("PanelSouth_2", Vector3.new(18, 0, 116), 0, 84, 9, Color3.fromRGB(178, 174, 166))
	addPanelHouse("PanelSouth_3", Vector3.new(102, 0, 104), math.rad(14), 64, 8, Color3.fromRGB(168, 172, 176))

	addPanelHouse("PanelWest_1", Vector3.new(-142, 0, -48), math.pi / 2, 76, 10, Color3.fromRGB(172, 170, 166))
	addPanelHouse("PanelWest_2", Vector3.new(-142, 0, 44), math.pi / 2, 78, 9, Color3.fromRGB(164, 168, 172))

	addPanelHouse("PanelEast_1", Vector3.new(128, 0, -40), math.pi / 2, 72, 10, Color3.fromRGB(174, 172, 168))
	addPanelHouse("PanelEast_2", Vector3.new(128, 0, 44), math.pi / 2, 74, 8, Color3.fromRGB(168, 170, 174))
end

--- Builds the entire cooperative and returns the list of created garage models.
function CooperativeBuilder.build(parent: Instance?): { Model }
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
	buildBirchTrees(coopFolder)
	buildBackgroundBuildings(coopFolder)

	local garages: { Model } = {}
	local garageNumber = 45
	local paletteIndex = 0

	-- North row (facing +Z toward the central street)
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

	-- South row (rotated 180 deg, facing -Z toward the central street)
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

	return garages
end

return CooperativeBuilder
