--!strict
--[[
	MainMenuStage: Client-only 3D Russian garage diorama built far off-map for the
	animated Main Menu. Spawns the local player's avatar standing inside a cozy brick
	garage holding the legendary 3D GOST license plate "А 777 АА 77", with warm studio
	lighting, floating golden dust, idle character/plate animations, and cinematic
	camera parallax & transition dolly.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared", 10) :: Folder
local PlatesFolder = Shared:WaitForChild("Plates", 10) :: Folder
local PlateModelBuilder = require(PlatesFolder:WaitForChild("PlateModelBuilder", 10) :: ModuleScript)

export type StageHandle = {
	getCameraCFrame: (elapsed: number, mouseNormX: number, mouseNormY: number, transitionAlpha: number) -> CFrame,
	update: (elapsed: number, transitionAlpha: number) -> (),
	destroy: () -> (),
}

local STAGE_ORIGIN = Vector3.new(0, 1400, 0)
local CHAR_STAND_OFFSET = Vector3.new(1.55, 0, 0.35)
local CAMERA_BASE_OFFSET = Vector3.new(0.15, 3.65, 8.15)
local CAMERA_LOOK_OFFSET = Vector3.new(0.45, 3.35, 0.35)

local MainMenuStage = {}

local function makePart(props: {
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	parent: Instance,
	shape: Enum.PartType?,
	transparency: number?,
	reflectance: number?,
	castShadow: boolean?,
}): Part
	local p = Instance.new("Part")
	p.Name = props.name
	if props.shape then
		p.Shape = props.shape
	end
	p.Size = props.size
	p.CFrame = props.cframe
	p.Color = props.color
	p.Material = props.material
	p.Transparency = props.transparency or 0
	if props.reflectance then
		p.Reflectance = props.reflectance
	end
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = props.castShadow == true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = props.parent
	return p
end

local function buildGarageRoom(parent: Instance)
	local origin = CFrame.new(STAGE_ORIGIN)

	-- Concrete floor + dark rubber workshop mat
	makePart({
		name = "Floor",
		size = Vector3.new(20, 1, 18),
		cframe = origin * CFrame.new(0, -0.5, 1),
		color = Color3.fromRGB(78, 82, 88),
		material = Enum.Material.Concrete,
		parent = parent,
	})
	makePart({
		name = "RubberMat",
		size = Vector3.new(5.6, 0.05, 4.2),
		cframe = origin * CFrame.new(1.55, 0.025, 0.4),
		color = Color3.fromRGB(34, 38, 44),
		material = Enum.Material.SmoothPlastic,
		parent = parent,
	})

	-- Brick back wall & side walls
	makePart({
		name = "BackWall",
		size = Vector3.new(20, 11, 0.8),
		cframe = origin * CFrame.new(0, 5.5, -4.6),
		color = Color3.fromRGB(134, 72, 56),
		material = Enum.Material.Brick,
		parent = parent,
	})
	-- Lower painted wainscot strip on back wall
	makePart({
		name = "BackWainscot",
		size = Vector3.new(19.6, 2.6, 0.12),
		cframe = origin * CFrame.new(0, 1.3, -4.16),
		color = Color3.fromRGB(48, 66, 76),
		material = Enum.Material.Concrete,
		parent = parent,
	})
	makePart({
		name = "BackWainscotStripe",
		size = Vector3.new(19.6, 0.14, 0.14),
		cframe = origin * CFrame.new(0, 2.62, -4.15),
		color = Color3.fromRGB(224, 174, 52),
		material = Enum.Material.SmoothPlastic,
		parent = parent,
	})

	makePart({
		name = "LeftWall",
		size = Vector3.new(0.8, 11, 18),
		cframe = origin * CFrame.new(-9.6, 5.5, 1),
		color = Color3.fromRGB(118, 66, 54),
		material = Enum.Material.Brick,
		parent = parent,
	})
	makePart({
		name = "RightWall",
		size = Vector3.new(0.8, 11, 18),
		cframe = origin * CFrame.new(9.6, 5.5, 1),
		color = Color3.fromRGB(118, 66, 54),
		material = Enum.Material.Brick,
		parent = parent,
	})
	makePart({
		name = "Ceiling",
		size = Vector3.new(20, 0.8, 18),
		cframe = origin * CFrame.new(0, 11.2, 1),
		color = Color3.fromRGB(54, 58, 64),
		material = Enum.Material.Concrete,
		parent = parent,
	})

	-- Steel ceiling beams
	for _, zOff in { -2.2, 1.8, 5.8 } do
		makePart({
			name = "RoofBeam",
			size = Vector3.new(19.2, 0.42, 0.36),
			cframe = origin * CFrame.new(0, 10.6, zOff),
			color = Color3.fromRGB(52, 58, 68),
			material = Enum.Material.Metal,
			parent = parent,
		})
	end

	-- Garage metal shelf on the right background
	local shelfBase = origin * CFrame.new(5.6, 0, -2.8)
	for _, sx in { -1.7, 1.7 } do
		for _, sz in { -0.6, 0.6 } do
			makePart({
				name = "ShelfPost",
				size = Vector3.new(0.12, 6.2, 0.12),
				cframe = shelfBase * CFrame.new(sx, 3.1, sz),
				color = Color3.fromRGB(64, 72, 84),
				material = Enum.Material.Metal,
				parent = parent,
			})
		end
	end
	for _, sy in { 1.2, 3.0, 4.8, 6.1 } do
		makePart({
			name = "ShelfBoard",
			size = Vector3.new(3.6, 0.12, 1.35),
			cframe = shelfBase * CFrame.new(0, sy, 0),
			color = Color3.fromRGB(84, 92, 104),
			material = Enum.Material.Metal,
			parent = parent,
		})
	end

	-- Red toolbox & oil canister on shelf
	makePart({
		name = "RedToolbox",
		size = Vector3.new(1.3, 0.65, 0.72),
		cframe = shelfBase * CFrame.new(-0.7, 3.38, 0),
		color = Color3.fromRGB(188, 44, 42),
		material = Enum.Material.Metal,
		parent = parent,
	})
	makePart({
		name = "OilCanister",
		size = Vector3.new(0.55, 0.85, 0.36),
		cframe = shelfBase * CFrame.new(0.85, 3.48, 0.05) * CFrame.Angles(0, math.rad(-14), 0),
		color = Color3.fromRGB(228, 174, 38),
		material = Enum.Material.SmoothPlastic,
		parent = parent,
	})

	-- Stacked spare tires on the right floor
	for idx = 0, 2 do
		makePart({
			name = `SpareTire_{idx + 1}`,
			size = Vector3.new(0.62, 1.85, 1.85),
			cframe = origin * CFrame.new(5.8 + (idx % 2) * 0.08, 0.31 + idx * 0.62, 0.5) * CFrame.Angles(0, 0, math.pi / 2),
			color = Color3.fromRGB(30, 32, 36),
			material = Enum.Material.SmoothPlastic,
			shape = Enum.PartType.Cylinder,
			parent = parent,
		})
	end

	-- Vintage garage metal sign on back wall ("ГСК УДАЧА · БОКС №77")
	local signBoard = makePart({
		name = "GarageWallSign",
		size = Vector3.new(5.2, 1.35, 0.12),
		cframe = origin * CFrame.new(1.55, 6.85, -4.12),
		color = Color3.fromRGB(26, 36, 52),
		material = Enum.Material.Metal,
		parent = parent,
	})
	local signGui = Instance.new("SurfaceGui")
	signGui.Name = "WallSignGui"
	signGui.Face = Enum.NormalId.Front
	signGui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	signGui.CanvasSize = Vector2.new(520, 135)
	signGui.LightInfluence = 0.25
	signGui.Parent = signBoard

	local signFrame = Instance.new("Frame")
	signFrame.Size = UDim2.fromScale(1, 1)
	signFrame.BackgroundColor3 = Color3.fromRGB(22, 32, 48)
	signFrame.BorderSizePixel = 0
	signFrame.Parent = signGui

	local signStroke = Instance.new("UIStroke")
	signStroke.Color = Color3.fromRGB(245, 190, 48)
	signStroke.Thickness = 5
	signStroke.Parent = signFrame

	local signLabel = Instance.new("TextLabel")
	signLabel.Size = UDim2.fromScale(1, 1)
	signLabel.BackgroundTransparency = 1
	signLabel.Font = Enum.Font.GothamBold
	signLabel.Text = "ГСК «УДАЧА»  ·  БОКС №77"
	signLabel.TextColor3 = Color3.fromRGB(244, 247, 252)
	signLabel.TextSize = 36
	signLabel.Parent = signFrame

	-- Overhead warm fluorescent lamp bar
	local lampFixture = makePart({
		name = "GarageFluorescentBar",
		size = Vector3.new(6.2, 0.16, 0.34),
		cframe = origin * CFrame.new(1.5, 9.85, 0.8),
		color = Color3.fromRGB(255, 240, 206),
		material = Enum.Material.Neon,
		parent = parent,
	})
	local keyLight = Instance.new("PointLight")
	keyLight.Name = "KeyLight"
	keyLight.Color = Color3.fromRGB(255, 232, 192)
	keyLight.Brightness = 2.6
	keyLight.Range = 28
	keyLight.Shadows = false
	keyLight.Parent = lampFixture

	-- Warm golden rim/accent light from left-front (highlights the plate & avatar)
	local frontLightAnchor = makePart({
		name = "FrontFillLightAnchor",
		size = Vector3.new(0.2, 0.2, 0.2),
		cframe = origin * CFrame.new(-1.8, 4.8, 5.2),
		color = Color3.fromRGB(255, 255, 255),
		material = Enum.Material.SmoothPlastic,
		transparency = 1,
		parent = parent,
	})
	local fillLight = Instance.new("PointLight")
	fillLight.Color = Color3.fromRGB(214, 230, 255)
	fillLight.Brightness = 1.6
	fillLight.Range = 22
	fillLight.Shadows = false
	fillLight.Parent = frontLightAnchor

	-- Subtle blue rim light behind avatar to separate silhouette from brick wall
	local rimLightAnchor = makePart({
		name = "RimLightAnchor",
		size = Vector3.new(0.2, 0.2, 0.2),
		cframe = origin * CFrame.new(1.6, 5.2, -2.5),
		color = Color3.fromRGB(255, 255, 255),
		material = Enum.Material.SmoothPlastic,
		transparency = 1,
		parent = parent,
	})
	local rimLight = Instance.new("PointLight")
	rimLight.Color = Color3.fromRGB(78, 154, 255)
	rimLight.Brightness = 1.75
	rimLight.Range = 16
	rimLight.Shadows = false
	rimLight.Parent = rimLightAnchor
end

local function buildFallbackMannequin(parent: Instance): Model
	local model = Instance.new("Model")
	model.Name = "MenuFallbackAvatar"

	local hrp = Instance.new("Part")
	hrp.Name = "HumanoidRootPart"
	hrp.Size = Vector3.new(2, 2, 1)
	hrp.Transparency = 1
	hrp.Anchored = true
	hrp.CanCollide = false
	hrp.Parent = model

	local torso = Instance.new("Part")
	torso.Name = "UpperTorso"
	torso.Size = Vector3.new(2, 2, 1)
	torso.Color = Color3.fromRGB(36, 86, 178)
	torso.Material = Enum.Material.SmoothPlastic
	torso.Anchored = true
	torso.CanCollide = false
	torso.CFrame = hrp.CFrame
	torso.Parent = model

	local head = Instance.new("Part")
	head.Name = "Head"
	head.Size = Vector3.new(1.2, 1.2, 1.2)
	head.Shape = Enum.PartType.Ball
	head.Color = Color3.fromRGB(242, 206, 172)
	head.Material = Enum.Material.SmoothPlastic
	head.Anchored = true
	head.CanCollide = false
	head.CFrame = hrp.CFrame * CFrame.new(0, 1.65, 0)
	head.Parent = model

	for _, sx in { -0.5, 0.5 } do
		local leg = Instance.new("Part")
		leg.Name = if sx < 0 then "LeftLeg" else "RightLeg"
		leg.Size = Vector3.new(0.85, 2, 0.9)
		leg.Color = Color3.fromRGB(38, 44, 56)
		leg.Material = Enum.Material.SmoothPlastic
		leg.Anchored = true
		leg.CanCollide = false
		leg.CFrame = hrp.CFrame * CFrame.new(sx, -2, 0)
		leg.Parent = model
	end

	model.PrimaryPart = hrp
	model.Parent = parent
	return model
end

local function spawnPlayerAvatar(parent: Instance): Model
	local localPlayer = Players.LocalPlayer
	local avatar: Model? = nil

	if localPlayer and localPlayer.UserId > 0 then
		local ok, created = pcall(function()
			return Players:CreateHumanoidModelFromUserId(localPlayer.UserId)
		end)
		if ok and typeof(created) == "Instance" and created:IsA("Model") then
			avatar = created
		end
	end

	-- Fallback: clone live character if UserId lookup failed (e.g. offline Studio)
	if not avatar and localPlayer and localPlayer.Character then
		local prevArchivable = localPlayer.Character.Archivable
		localPlayer.Character.Archivable = true
		local cloned = localPlayer.Character:Clone()
		localPlayer.Character.Archivable = prevArchivable
		if cloned then
			avatar = cloned
		end
	end

	if not avatar then
		return buildFallbackMannequin(parent)
	end

	avatar.Name = "MenuHeroAvatar"

	-- Remove scripts/sounds/forcefields/animators inside the display avatar so it stays purely visual
	-- Anchor every BasePart so our deterministic Forward Kinematics (FK) solver drives the pose cleanly every frame
	for _, desc in avatar:GetDescendants() do
		if desc:IsA("LuaSourceContainer") or desc:IsA("Sound") or desc:IsA("ForceField") or desc:IsA("Animator") then
			desc:Destroy()
		elseif desc:IsA("BasePart") then
			desc.Anchored = true
			desc.CanCollide = false
			desc.CanTouch = false
			desc.CanQuery = false
		end
	end

	local humanoid = avatar:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.AutoRotate = false
		humanoid.EvaluateStateMachine = false
	end

	local hrp = avatar:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		avatar.PrimaryPart = hrp
	end

	avatar.Parent = parent
	return avatar
end

type JointLink = {
	joint: JointInstance,
	isMotor: boolean,
	part0: BasePart,
	part1: BasePart,
}

--- Collects all Motor6D and Weld joints in topological order starting from `rootPart`
--- so we can deterministically solve all limb & accessory CFrames without relying on physics.
local function buildRigFKOrder(model: Model, rootPart: BasePart): { JointLink }
	local byPart: { [BasePart]: { JointInstance } } = {}
	for _, desc in model:GetDescendants() do
		if desc:IsA("Motor6D") or desc:IsA("Weld") then
			local p0 = desc.Part0
			local p1 = desc.Part1
			if p0 and p1 and p0 ~= p1 then
				if not byPart[p0] then
					byPart[p0] = {}
				end
				table.insert(byPart[p0], desc)
				if not byPart[p1] then
					byPart[p1] = {}
				end
				table.insert(byPart[p1], desc)
			end
		end
	end

	local ordered: { JointLink } = {}
	local visited: { [BasePart]: boolean } = { [rootPart] = true }
	local queue: { BasePart } = { rootPart }
	local head = 1

	while head <= #queue do
		local current = queue[head]
		head += 1
		local joints = byPart[current]
		if joints then
			for _, j in joints do
				local p0 = j.Part0
				local p1 = j.Part1
				if p0 and p1 then
					if p0 == current and not visited[p1] then
						visited[p1] = true
						table.insert(ordered, {
							joint = j,
							isMotor = j:IsA("Motor6D"),
							part0 = p0,
							part1 = p1,
						})
						table.insert(queue, p1)
					elseif p1 == current and not visited[p0] then
						-- Reverse weld direction (common for some AccessoryWelds where Part0 = Handle, Part1 = Head)
						visited[p0] = true
						table.insert(ordered, {
							joint = j,
							isMotor = false,
							part0 = p1,
							part1 = p0,
						})
						table.insert(queue, p0)
					end
				end
			end
		end
	end

	return ordered
end

local function solveRigFK(ordered: { JointLink })
	for _, link in ordered do
		local j = link.joint
		if j.Part0 == link.part0 then
			if link.isMotor then
				local motor = j :: Motor6D
				link.part1.CFrame = link.part0.CFrame * motor.C0 * motor.Transform * motor.C1:Inverse()
			else
				link.part1.CFrame = link.part0.CFrame * j.C0 * j.C1:Inverse()
			end
		else
			-- Reversed weld: Part0 = child, Part1 = parent
			link.part1.CFrame = link.part0.CFrame * j.C1 * j.C0:Inverse()
		end
	end
end

local function findMotor(model: Model, motorName: string): Motor6D?
	for _, desc in model:GetDescendants() do
		if desc:IsA("Motor6D") and desc.Name == motorName then
			return desc
		end
	end
	return nil
end

--- Builds the complete client-side Main Menu garage stage and returns its animation handle.
function MainMenuStage.create(): StageHandle
	local existing = Workspace:FindFirstChild("LocalMainMenuStage")
	if existing then
		existing:Destroy()
	end

	local stageFolder = Instance.new("Folder")
	stageFolder.Name = "LocalMainMenuStage"
	stageFolder.Parent = Workspace

	buildGarageRoom(stageFolder)

	-- Spawn hero avatar facing the camera (+Z) with a slight confident 3/4 turn
	local avatar = spawnPlayerAvatar(stageFolder)
	local standPos = STAGE_ORIGIN + CHAR_STAND_OFFSET
	local baseAvatarCF = CFrame.new(standPos.X, standPos.Y + 3.0, standPos.Z) * CFrame.Angles(0, math.rad(168), 0)

	-- Align avatar feet cleanly to floor Y = STAGE_ORIGIN.Y + 0.05
	avatar:PivotTo(baseAvatarCF)
	local bboxCF, bboxSize = avatar:GetBoundingBox()
	local feetY = bboxCF.Position.Y - bboxSize.Y / 2
	local floorY = STAGE_ORIGIN.Y + 0.05
	local yAdjust = floorY - feetY
	baseAvatarCF = baseAvatarCF + Vector3.new(0, yAdjust, 0)
	avatar:PivotTo(baseAvatarCF)

	-- Capture R15 or R6 joints for procedural holding & breathing pose
	local r15RightShoulder = findMotor(avatar, "RightShoulder")
	local r15LeftShoulder = findMotor(avatar, "LeftShoulder")
	local r15RightElbow = findMotor(avatar, "RightElbow")
	local r15LeftElbow = findMotor(avatar, "LeftElbow")
	local r15RightWrist = findMotor(avatar, "RightWrist")
	local r15LeftWrist = findMotor(avatar, "LeftWrist")
	local r15Waist = findMotor(avatar, "Waist")
	local neckMotor = findMotor(avatar, "Neck")

	local r6RightShoulder = findMotor(avatar, "Right Shoulder")
	local r6LeftShoulder = findMotor(avatar, "Left Shoulder")

	local baseC0: { [Motor6D]: CFrame } = {}
	for _, motor in {
		r15RightShoulder,
		r15LeftShoulder,
		r15RightElbow,
		r15LeftElbow,
		r15RightWrist,
		r15LeftWrist,
		r15Waist,
		neckMotor,
		r6RightShoulder,
		r6LeftShoulder,
	} do
		if motor then
			baseC0[motor] = motor.C0
		end
	end

	-- Resolve real hand parts (R15 LeftHand/RightHand, or R6 Left Arm/Right Arm)
	local leftHandPart: BasePart? = nil
	local rightHandPart: BasePart? = nil
	local isR6Hands = false

	local r15LH = avatar:FindFirstChild("LeftHand")
	local r15RH = avatar:FindFirstChild("RightHand")
	if r15LH and r15LH:IsA("BasePart") and r15RH and r15RH:IsA("BasePart") then
		leftHandPart = r15LH
		rightHandPart = r15RH
	else
		local r6LA = avatar:FindFirstChild("Left Arm")
		local r6RA = avatar:FindFirstChild("Right Arm")
		if r6LA and r6LA:IsA("BasePart") and r6RA and r6RA:IsA("BasePart") then
			leftHandPart = r6LA
			rightHandPart = r6RA
			isR6Hands = true
		end
	end

	-- Compute initial world anchor in front of character chest for the 3D "А 777 АА 77" plate
	local chestY = STAGE_ORIGIN.Y + 3.22
	local plateBaseCF = CFrame.new(standPos.X - 0.14, chestY, standPos.Z + 1.12)
		* CFrame.Angles(math.rad(-4), math.rad(180 - 12), 0)

	local heroPlate = PlateModelBuilder.build({
		name = "MenuHeroPlate_A777AA77",
		letters = "ААА",
		digits = "777",
		region = "77",
		rarity = "Legendary",
		width = 1.88,
		thickness = 0.055,
		highDetail = true,
		emitPointLight = true,
		cframe = plateBaseCF,
		parent = stageFolder,
	})

	-- Golden dust sparkles around the legendary А777АА 77 plate
	local sparkleAnchor = makePart({
		name = "PlateSparkleAnchor",
		size = Vector3.new(1.9, 0.50, 0.25),
		cframe = plateBaseCF,
		color = Color3.fromRGB(255, 220, 120),
		material = Enum.Material.SmoothPlastic,
		transparency = 1,
		parent = stageFolder,
	})
	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Name = "GoldDust"
	sparkles.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 232, 130)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(245, 178, 42)),
	})
	sparkles.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.03),
		NumberSequenceKeypoint.new(0.4, 0.08),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparkles.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.25, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	sparkles.Lifetime = NumberRange.new(1.4, 2.4)
	sparkles.Rate = 14
	sparkles.Speed = NumberRange.new(0.25, 0.65)
	sparkles.SpreadAngle = Vector2.new(180, 180)
	sparkles.LightEmission = 0.9
	sparkles.Parent = sparkleAnchor

	-- Build deterministic FK traversal order from HumanoidRootPart
	local hrpPart = avatar:FindFirstChild("HumanoidRootPart")
	local rigOrder: { JointLink } = if hrpPart and hrpPart:IsA("BasePart")
		then buildRigFKOrder(avatar, hrpPart)
		else {}

	-- Reset any inherited Motor6D.Transform to identity so our procedural pose is clean
	for _, link in rigOrder do
		if link.isMotor then
			(link.joint :: Motor6D).Transform = CFrame.identity
		end
	end

	local lastPlatePos = plateBaseCF.Position

	local function computeHandHeldPlateCFrame(elapsed: number, breathe: number, gentleSway: number, lift: number): CFrame
		if leftHandPart and rightHandPart and leftHandPart.Parent and rightHandPart.Parent then
			local leftPalm: Vector3
			local rightPalm: Vector3
			if isR6Hands then
				leftPalm = (leftHandPart.CFrame * CFrame.new(0, -0.82, 0)).Position
				rightPalm = (rightHandPart.CFrame * CFrame.new(0, -0.82, 0)).Position
			else
				leftPalm = leftHandPart.Position
				rightPalm = rightHandPart.Position
			end

			local spanVec = rightPalm - leftPalm
			if spanVec.Magnitude > 0.35 then
				local xAxis = spanVec.Unit
				local worldUp = Vector3.new(0, 1, 0)
				local zAxisRaw = xAxis:Cross(worldUp)
				if zAxisRaw.Magnitude > 0.01 then
					local zAxis = zAxisRaw.Unit
					-- Ensure plate front (-zAxis) always faces forward away from the avatar (toward camera)
					if hrpPart and hrpPart:IsA("BasePart") then
						if (-zAxis):Dot(hrpPart.CFrame.LookVector) < 0 then
							xAxis = -xAxis
							zAxis = -zAxis
						end
					end
					local yAxis = zAxis:Cross(xAxis).Unit
					local forwardDir = -zAxis
					local centerPos = (leftPalm + rightPalm) * 0.5 + forwardDir * 0.14
					local tilt = CFrame.Angles(math.rad(-4 + breathe * 1.2 - lift * 6), 0, 0)
					return CFrame.fromMatrix(centerPos, xAxis, yAxis, zAxis) * tilt
				end
			end
		end

		-- Fallback if avatar has no standard hand parts
		local plateBobY = breathe * 0.032 + lift * 1.05
		local plateBobZ = lift * 0.28
		local plateYaw = math.rad(180 - 12 + gentleSway * 4.5)
		local platePitch = math.rad(-4 + breathe * 1.4 - lift * 8)
		local plateRoll = math.rad(math.sin(elapsed * 0.7) * 1.2)
		return CFrame.new(standPos.X - 0.14, chestY + plateBobY, standPos.Z + 1.12 + plateBobZ)
			* CFrame.Angles(platePitch, plateYaw, plateRoll)
	end

	local function applyJointPose(elapsed: number, transitionAlpha: number)
		local breathe = math.sin(elapsed * 1.9)
		local gentleSway = math.sin(elapsed * 1.05)
		local lift = transitionAlpha * 0.32

		-- R15 arms reaching forward & elbows bent so both palms grip the left/right edges of А777АА 77
		if r15RightShoulder and baseC0[r15RightShoulder] then
			r15RightShoulder.C0 = baseC0[r15RightShoulder]
				* CFrame.Angles(
					math.rad(54 + breathe * 2.2 + lift * 65),
					math.rad(12 + gentleSway * 1.8),
					math.rad(-4)
				)
		end
		if r15LeftShoulder and baseC0[r15LeftShoulder] then
			r15LeftShoulder.C0 = baseC0[r15LeftShoulder]
				* CFrame.Angles(
					math.rad(54 + breathe * 2.2 + lift * 65),
					math.rad(-12 + gentleSway * 1.8),
					math.rad(4)
				)
		end
		if r15RightElbow and baseC0[r15RightElbow] then
			r15RightElbow.C0 = baseC0[r15RightElbow] * CFrame.Angles(math.rad(52 + breathe * 1.5 + lift * 14), 0, 0)
		end
		if r15LeftElbow and baseC0[r15LeftElbow] then
			r15LeftElbow.C0 = baseC0[r15LeftElbow] * CFrame.Angles(math.rad(52 + breathe * 1.5 + lift * 14), 0, 0)
		end
		if r15RightWrist and baseC0[r15RightWrist] then
			r15RightWrist.C0 = baseC0[r15RightWrist] * CFrame.Angles(math.rad(-8), math.rad(18), 0)
		end
		if r15LeftWrist and baseC0[r15LeftWrist] then
			r15LeftWrist.C0 = baseC0[r15LeftWrist] * CFrame.Angles(math.rad(-8), math.rad(-18), 0)
		end
		if r15Waist and baseC0[r15Waist] then
			r15Waist.C0 = baseC0[r15Waist]
				* CFrame.Angles(math.rad(breathe * 1.4 - lift * 6), math.rad(gentleSway * 2.8), 0)
		end

		-- R6 arms fallback
		if r6RightShoulder and baseC0[r6RightShoulder] then
			r6RightShoulder.C0 = baseC0[r6RightShoulder]
				* CFrame.Angles(0, math.rad(-14), math.rad(78 + breathe * 2.4 + lift * 52))
		end
		if r6LeftShoulder and baseC0[r6LeftShoulder] then
			r6LeftShoulder.C0 = baseC0[r6LeftShoulder]
				* CFrame.Angles(0, math.rad(14), math.rad(-78 - breathe * 2.4 - lift * 52))
		end

		-- Subtle proud head look toward camera
		if neckMotor and baseC0[neckMotor] then
			neckMotor.C0 = baseC0[neckMotor]
				* CFrame.Angles(math.rad(-2 + breathe * 1.6 + lift * 10), math.rad(-8 + gentleSway * 4.2), 0)
		end

		-- Deterministically solve all limb & accessory world CFrames before reading hand positions
		solveRigFK(rigOrder)

		-- Lock 3D А777АА 77 plate directly between the character's left and right hands
		local livePlateCF = computeHandHeldPlateCFrame(elapsed, breathe, gentleSway, lift)
		lastPlatePos = livePlateCF.Position

		heroPlate:PivotTo(livePlateCF)
		sparkleAnchor.CFrame = livePlateCF
		sparkles.Rate = if transitionAlpha > 0.05 then 34 else 14
	end

	-- Apply initial pose immediately so frame 0 looks crisp
	applyJointPose(0, 0)

	local destroyed = false

	local handle: StageHandle = {
		getCameraCFrame = function(
			elapsed: number,
			mouseNormX: number,
			mouseNormY: number,
			transitionAlpha: number
		): CFrame
			-- Gentle idle studio camera breathing + subtle mouse parallax
			local idleX = math.sin(elapsed * 0.55) * 0.18 + mouseNormX * 0.42
			local idleY = math.cos(elapsed * 0.72) * 0.09 - mouseNormY * 0.22
			local idlePos = STAGE_ORIGIN + CAMERA_BASE_OFFSET + Vector3.new(idleX, idleY, 0)
			local idleLook = STAGE_ORIGIN + CAMERA_LOOK_OFFSET + Vector3.new(mouseNormX * 0.12, -mouseNormY * 0.08, 0)

			if transitionAlpha <= 0 then
				return CFrame.lookAt(idlePos, idleLook)
			end

			-- Smooth cubic-eased dolly-in toward the glowing А777АА 77 plate held in hands
			local t = math.clamp(transitionAlpha, 0, 1)
			local eased = if t < 0.5 then 4 * t * t * t else 1 - math.pow(-2 * t + 2, 3) / 2
			local zoomPos = lastPlatePos + Vector3.new(-0.08, 0.12, 2.25)
			local zoomLook = lastPlatePos

			local finalPos = idlePos:Lerp(zoomPos, eased)
			local finalLook = idleLook:Lerp(zoomLook, eased)
			return CFrame.lookAt(finalPos, finalLook)
		end,

		update = function(elapsed: number, transitionAlpha: number)
			if destroyed then
				return
			end
			applyJointPose(elapsed, transitionAlpha)
		end,

		destroy = function()
			if destroyed then
				return
			end
			destroyed = true
			stageFolder:Destroy()
		end,
	}

	return handle
end

return MainMenuStage
