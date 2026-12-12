--!strict
--[[
	MainMenuStage: Client-only 3D "ГСК-Тюнинг" neon garage diorama for the animated
	Main Menu. Features a dark workshop studio with a silhouetted sports SUV/coupe with
	glowing LED headlights behind the player's avatar, background 3D GOST plates, warm
	studio lighting, and deterministic arm-only Forward Kinematics (leaves head/torso/legs
	100% untouched!) so the avatar's hands smoothly animate and genuinely hold the
	legendary 3D "А 777 АА 77" plate every single frame.
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared", 10) :: Folder
local PlatesFolder = Shared:WaitForChild("Plates", 10) :: Folder
local PlateModelBuilder = require(PlatesFolder:WaitForChild("PlateModelBuilder", 10) :: ModuleScript)

export type StageHandle = {
	getCameraCFrame: (elapsed: number, mouseNormX: number, mouseNormY: number, transitionAlpha: number) -> CFrame,
	update: (elapsed: number, transitionAlpha: number, mouseNormX: number?, mouseNormY: number?) -> (),
	destroy: () -> (),
}

local STAGE_ORIGIN = Vector3.new(0, 1400, 0)
local CHAR_STAND_OFFSET = Vector3.new(1.65, 0, 0.55)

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

-- A local display car. Its lights and workshop reflections stay inside the menu stage.
local function buildShowCar(parent:Instance,origin:CFrame)
	local car=Instance.new("Model")
	car.Name="ClubSedan"
	car.Parent=parent
	local base=origin*CFrame.new(6.45,.02,-1.25)*CFrame.Angles(0,math.rad(-32),0)
	local paint=Color3.fromHex("212123")
	local black=Color3.fromHex("141B26")
	local glass=Color3.fromHex("34353A")
	local steel=Color3.fromHex("B2C6D9")
	local lamp=Color3.fromHex("FFFFFF")
	local neon=Enum.Material.Neon
	local metal=Enum.Material.Metal
	local function part(name:string,dim:Vector3,cf:CFrame,color:Color3,mat:Enum.Material?,round:boolean?)
		return makePart({name=name,size=dim,cframe=base*cf,color=color,material=mat or Enum.Material.SmoothPlastic,
			reflectance=if color==paint then .12 elseif color==glass then .24 else 0,
			shape=if round then Enum.PartType.Cylinder else nil,parent=car})
	end
	local V,C,R=Vector3.new,CFrame.new,CFrame.Angles
	local function trim(name:string,x:number,y:number,z:number,w:number,h:number,d:number,col:Color3,mat:Enum.Material?)
		return part(name,V(w,h,d),C(x,y,z),col,mat)
	end
	trim("Chassis",0,.64,0,4,.34,8.35,black)
	trim("Body",0,1.3,0,4.35,1.26,8.45,paint)
	trim("Bonnet",0,1.98,2.95,4.22,.13,2.48,paint)
	trim("Cabin",0,2.43,-.45,3.98,1.15,3.8,glass)
	trim("Roof",0,3.08,-.45,4.07,.15,3.85,paint)
	part("Windshield",V(3.88,1.36,.1),C(0,2.49,1.77)*R(math.rad(-29),0,0),glass)
	trim("Bumper",0,.82,4.29,4.52,.32,.28,black)
	trim("Chrome",0,.99,4.43,4.48,.06,.04,steel,metal)
	trim("Grille",0,1.49,4.24,2.07,.68,.08,black)
	for i=1,5 do trim("Slat",0,1.15+i*.105,4.295,1.97,.027,.035,steel,metal) end
	trim("Badge",0,1.5,4.32,.23,.26,.04,steel,metal)
	local beams:{PointLight}={}
	for _,sign in {-1,1} do
		trim("Sill",sign*2.18,1.62,0,.048,.095,8.28,black)
		trim("Pillar",sign*2,2.5,-.4,.09,1.15,.17,paint)
		trim("RearPillar",sign*2,2.5,-2.25,.1,1.15,.27,paint)
		part("Pillar",V(.14,1.4,.14),C(sign*1.98,2.48,1.76)*R(math.rad(-29),0,0),paint)
		trim("Mirror",sign*2.27,2.1,1.49,.5,.26,.27,black)
		trim("DoorSeam",sign*2.18,1.36,-.4,.026,1.08,.025,black)
		for _,z in {-.18,-1.85} do trim("Handle",sign*2.2,1.78,z,.06,.09,.38,steel,metal) end
		for _,z in {-2.7,2.73} do
			local axle=C(sign*2.08,.81,z)*R(0,0,math.pi/2)
			part("Tyre",V(.55,1.62,1.62),axle,black,Enum.Material.Rubber,true)
			part("Rim",V(.59,1.13,1.13),axle,steel,metal,true)
			part("Inset",V(.605,.99,.99),axle,black,metal,true)
			for i=1,5 do
				part("Spoke",V(.055,.105,.95),C(sign*2.4,.81,z)*R(i*math.pi/5,0,0),steel,metal)
			end
			part("Hub",V(.69,.31,.31),axle,steel,metal,true)
		end
		trim("LensFrame",sign*1.58,1.5,4.255,1.05,.64,.12,black)
		local light=trim("Headlamp",sign*1.52,1.51,4.33,.81,.45,.06,lamp,neon)
		trim("Indicator",sign*2.03,1.5,4.33,.16,.45,.06,Color3.fromHex("FF9024"),neon)
		local beam=Instance.new("PointLight",light)
		beam.Range=5.8
		beam.Color=lamp
		beam.Brightness=0
		table.insert(beams,beam)
	end
	PlateModelBuilder.build({name="ClubPlate",letters="ООО",digits="007",region="777",rarity="Rare",width=1.58,
		thickness=.045,highDetail=true,emitPointLight=false,cframe=base*C(0,.84,4.49)*R(0,math.pi,0),parent=car})
	return beams
end

local function buildNeonGarageStudio(parent: Instance)
	local origin = CFrame.new(STAGE_ORIGIN)

	-- Polished dark concrete floor with subtle reflectance & workshop floor stripes
	makePart({
		name = "Floor",
		size = Vector3.new(24, 1, 22),
		cframe = origin * CFrame.new(0, -0.5, 0),
		color = Color3.fromRGB(36, 42, 52),
		material = Enum.Material.Concrete,
		reflectance = 0.12,
		parent = parent,
	})
	makePart({
		name = "HeroPlatform",
		size = Vector3.new(5.4, 0.06, 4.4),
		cframe = origin * CFrame.new(1.65, 0.03, 0.55),
		color = Color3.fromRGB(24, 30, 40),
		material = Enum.Material.SmoothPlastic,
		parent = parent,
	})
	-- Subtle cobalt + amber floor edge neon accents under hero platform
	makePart({
		name = "PlatformTrimFront",
		size = Vector3.new(5.4, 0.06, 0.08),
		cframe = origin * CFrame.new(1.65, 0.04, 2.75),
		color = Color3.fromRGB(191, 191, 202),
		material = Enum.Material.Neon,
		parent = parent,
	})
	makePart({
		name = "PlatformTrimSide",
		size = Vector3.new(0.08, 0.06, 4.4),
		cframe = origin * CFrame.new(-1.05, 0.04, 0.55),
		color = Color3.fromRGB(251, 250, 247),
		material = Enum.Material.Neon,
		parent = parent,
	})

	-- Dark graphite-brick workshop walls & ceiling
	makePart({
		name = "BackWall",
		size = Vector3.new(24, 12, 0.8),
		cframe = origin * CFrame.new(0, 6, -6.2),
		color = Color3.fromRGB(48, 52, 62),
		material = Enum.Material.Brick,
		parent = parent,
	})
	makePart({
		name = "BackPanelAccent",
		size = Vector3.new(23.4, 2.8, 0.14),
		cframe = origin * CFrame.new(0, 1.4, -5.74),
		color = Color3.fromRGB(26, 32, 44),
		material = Enum.Material.Metal,
		parent = parent,
	})
	-- Glowing cobalt & amber neon horizontal wall strips
	makePart({
		name = "BackNeonAmber",
		size = Vector3.new(22.4, 0.10, 0.10),
		cframe = origin * CFrame.new(0, 2.86, -5.68),
		color = Color3.fromRGB(251, 250, 247),
		material = Enum.Material.Neon,
		parent = parent,
	})
	makePart({
		name = "BackNeonBlue",
		size = Vector3.new(12.5, 0.12, 0.12),
		cframe = origin * CFrame.new(1.8, 8.6, -5.68),
		color = Color3.fromRGB(191, 191, 202),
		material = Enum.Material.Neon,
		parent = parent,
	})

	makePart({
		name = "LeftWall",
		size = Vector3.new(0.8, 12, 22),
		cframe = origin * CFrame.new(-11.6, 6, 0),
		color = Color3.fromRGB(38, 42, 52),
		material = Enum.Material.Brick,
		parent = parent,
	})
	makePart({
		name = "RightWall",
		size = Vector3.new(0.8, 12, 22),
		cframe = origin * CFrame.new(11.6, 6, 0),
		color = Color3.fromRGB(38, 42, 52),
		material = Enum.Material.Brick,
		parent = parent,
	})
	makePart({
		name = "Ceiling",
		size = Vector3.new(24, 0.8, 22),
		cframe = origin * CFrame.new(0, 12.2, 0),
		color = Color3.fromRGB(24, 28, 36),
		material = Enum.Material.Concrete,
		parent = parent,
	})

	local beams=buildShowCar(parent,origin)
	local chase:{Part}={}
	for idx=1,13 do
		local x=(idx-7)*1.58
		local rail=makePart({name="WorkshopRail",size=Vector3.new(1.38,.12,.08),
			cframe=origin*CFrame.new(x,6.6,-5.65),color=Color3.fromHex("39393E"),material=Enum.Material.Neon,parent=parent})
		table.insert(chase,rail)
	end
	for _,side in {-1,1} do
		for i=1,4 do
			makePart({name="Strip",size=Vector3.new(.115,4,.1),
				cframe=origin*CFrame.new(side*(4.4+i*.52),4.67,-5.58)*CFrame.Angles(0,0,math.rad(-19)),
				color=if i==4 then Color3.fromHex("FFF9F3") else Color3.fromHex("E4E4ED"),
				material=Enum.Material.Neon,parent=parent})
		end
	end
	-- Background showcase 3D plates mounted on the brick wall behind the avatar
	local bgPlates = {
		{ X = -0.8, Y = 5.4, Letters = "ООО", Digits = "001", Region = "97", Rarity = "Epic" },
		{ X = 2.4, Y = 5.4, Letters = "ЕКХ", Digits = "777", Region = "77", Rarity = "Rare" },
	}
	for idx, bp in bgPlates do
		PlateModelBuilder.build({
			name = `BgWallPlate_{idx}`,
			letters = bp.Letters,
			digits = bp.Digits,
			region = bp.Region,
			rarity = bp.Rarity,
			width = 2.35,
			thickness = 0.05,
			highDetail = false,
			emitPointLight = false,
			cframe = origin * CFrame.new(bp.X, bp.Y, -5.62) * CFrame.Angles(0, math.pi, 0),
			parent = parent,
		})
	end

	-- Overhead studio light bar + warm key light + cool rim light
	local lampBar = makePart({
		name = "StudioLightBar",
		size = Vector3.new(7.4, 0.16, 0.42),
		cframe = origin * CFrame.new(1.6, 10.6, 1.2),
		color = Color3.fromRGB(255, 244, 224),
		material = Enum.Material.Neon,
		parent = parent,
	})
	local keyLight = Instance.new("PointLight")
	keyLight.Color = Color3.fromRGB(251, 250, 247)
	keyLight.Brightness = 2.6
	keyLight.Range = 28
	keyLight.Shadows = false
	keyLight.Parent = lampBar

	local fillAnchor = makePart({
		name = "FrontFillAnchor",
		size = Vector3.new(0.2, 0.2, 0.2),
		cframe = origin * CFrame.new(-1.5, 4.5, 5.4),
		color = Color3.fromRGB(255, 255, 255),
		material = Enum.Material.SmoothPlastic,
		transparency = 1,
		parent = parent,
	})
	local fillLight = Instance.new("PointLight")
	fillLight.Color = Color3.fromRGB(214, 234, 255)
	fillLight.Brightness = 1.7
	fillLight.Range = 24
	fillLight.Shadows = false
	fillLight.Parent = fillAnchor

	local rimAnchor = makePart({
		name = "RimLightAnchor",
		size = Vector3.new(0.2, 0.2, 0.2),
		cframe = origin * CFrame.new(1.8, 5.4, -3.2),
		color = Color3.fromRGB(255, 255, 255),
		material = Enum.Material.SmoothPlastic,
		transparency = 1,
		parent = parent,
	})
	local rimLight = Instance.new("PointLight")
	rimLight.Color = Color3.fromRGB(191, 191, 202)
	rimLight.Brightness = 2.1
	rimLight.Range = 20
	rimLight.Shadows = false
	rimLight.Parent = rimAnchor
	local warm=Color3.fromHex("FFF9F3")
	local cool=Color3.fromHex("E4E4ED")
	local blue=Color3.fromHex("39393E")
	return function(time:number,lift:number)
		local phase=(time*2.6)%18-2
		for i,rail in chase do
			local pulse=math.exp(-((i-phase)^2)*.55)
			rail.Color=blue:Lerp(cool,pulse)
		end
		rimLight.Color=cool:Lerp(warm,.22+.22*math.sin(time*.8))
		rimLight.Brightness=2.1+.5*math.sin(time*1.2)+lift
		for _,beam in beams do
			beam.Brightness=(1.15+.28*math.cos(time*.94)+lift)*math.clamp((time-.28)*3,0,1)
		end
	end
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
	torso.Color = Color3.fromRGB(26, 26, 28)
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

	-- Leave body/head/legs/accessories unanchored so Roblox's native Motor6D solver keeps the head & body
	-- 100% aligned; only HumanoidRootPart is anchored (arms are anchored individually after rig assembly).
	for _, desc in avatar:GetDescendants() do
		if desc:IsA("LuaSourceContainer") or desc:IsA("Sound") or desc:IsA("ForceField") or desc:IsA("Animator") then
			desc:Destroy()
		elseif desc:IsA("BasePart") then
			desc.Anchored = false
			desc.CanCollide = false
			desc.CanTouch = false
			desc.CanQuery = false
		end
	end

	local humanoid = avatar:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.AutoRotate = false
	end

	local hrp = avatar:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		avatar.PrimaryPart = hrp
		hrp.Anchored = true
	end

	avatar.Parent = parent
	if humanoid then
		pcall(function()
			humanoid:BuildRigFromAttachments()
		end)
	end

	-- Wait 1 physics frame so Roblox settles Head, Torso, Legs, and Accessories cleanly before arm FK
	RunService.Heartbeat:Wait()

	return avatar
end

local function findMotor(model: Model, motorName: string): Motor6D?
	for _, desc in model:GetDescendants() do
		if desc:IsA("Motor6D") and desc.Name == motorName then
			return desc
		end
	end
	return nil
end

type ArmJointSpec = {
	part0: BasePart,
	part1: BasePart,
	c0: CFrame,
	c1Inv: CFrame,
}

type PivotJointSpec = {
	part0: BasePart,
	part1: BasePart,
	pivotInPart0: Vector3,
	restChildRelToPivot: CFrame,
}

type AccessoryFollow = {
	handle: BasePart,
	parentPart: BasePart,
	relCF: CFrame,
}

--- Captures a mathematically exact identity-preserving pivot joint AFTER Roblox has settled the rig.
--- At zero rotation, `part1.CFrame` equals its exact rest world CFrame (works identically on R15 & R6!).
local function capturePivotJoint(motor: Motor6D?): PivotJointSpec?
	if not motor or not motor.Part0 or not motor.Part1 then
		return nil
	end
	local p0 = motor.Part0
	local p1 = motor.Part1
	local pivotInPart0 = motor.C0.Position
	local pivotWorldCF = p0.CFrame * CFrame.new(pivotInPart0)
	local restChildRelToPivot = pivotWorldCF:ToObjectSpace(p1.CFrame)
	p1.Anchored = true
	return {
		part0 = p0,
		part1 = p1,
		pivotInPart0 = pivotInPart0,
		restChildRelToPivot = restChildRelToPivot,
	}
end

local function applyPivotJoint(spec: PivotJointSpec?, rotOffset: CFrame)
	if not spec then
		return
	end
	spec.part1.CFrame = spec.part0.CFrame * CFrame.new(spec.pivotInPart0) * rotOffset * spec.restChildRelToPivot
end

--- Captures every Accessory Handle welded to Head or UpperTorso/Torso so hats, hair, and glasses follow 1:1.
local function captureAccessories(avatar: Model): { AccessoryFollow }
	local follows: { AccessoryFollow } = {}
	for _, acc in avatar:GetChildren() do
		if acc:IsA("Accessory") then
			local handle = acc:FindFirstChild("Handle")
			if handle and handle:IsA("BasePart") then
				local weld = handle:FindFirstChildOfClass("Weld")
				local attachPart: BasePart? = nil
				if weld then
					if weld.Part0 == handle and weld.Part1 then
						attachPart = weld.Part1
					elseif weld.Part1 == handle and weld.Part0 then
						attachPart = weld.Part0
					end
				end
				if not attachPart then
					local head = avatar:FindFirstChild("Head")
					if head and head:IsA("BasePart") then
						attachPart = head
					end
				end
				if attachPart then
					local relCF = attachPart.CFrame:ToObjectSpace(handle.CFrame)
					handle.Anchored = true
					table.insert(follows, {
						handle = handle,
						parentPart = attachPart,
						relCF = relCF,
					})
				end
			end
		end
	end
	return follows
end

local function captureArmJoint(motor: Motor6D?): ArmJointSpec?
	if not motor or not motor.Part0 or not motor.Part1 then
		return nil
	end
	-- Anchor ONLY the animated arm part so our deterministic arm FK drives it without affecting head/torso
	motor.Part1.Anchored = true
	return {
		part0 = motor.Part0,
		part1 = motor.Part1,
		c0 = motor.C0,
		c1Inv = motor.C1:Inverse(),
	}
end

local function applyArmJoint(spec: ArmJointSpec?, rotOffset: CFrame)
	if not spec then
		return
	end
	spec.part1.CFrame = spec.part0.CFrame * spec.c0 * rotOffset * spec.c1Inv
end

--- Builds the complete client-side Main Menu neon garage stage and returns its animation handle.
function MainMenuStage.create(): StageHandle
	local existing = Workspace:FindFirstChild("LocalMainMenuStage")
	if existing then
		existing:Destroy()
	end

	local stageFolder = Instance.new("Folder")
	stageFolder.Name = "LocalMainMenuStage"
	stageFolder.Parent = Workspace

	local animateGarage=buildNeonGarageStudio(stageFolder)

	-- Subtle cinematic depth-of-field while in Main Menu (removed cleanly on destroy)
	local dof = Instance.new("DepthOfFieldEffect")
	dof.Name = "MainMenuStudioDOF"
	dof.FocusDistance = 7.6
	dof.InFocusRadius = 9.0
	dof.NearIntensity = 0
	dof.FarIntensity = 0.24
	dof.Parent = Lighting

	-- Spawn hero avatar facing the camera (+Z) with a slight confident 3/4 turn
	local avatar = spawnPlayerAvatar(stageFolder)
	local standPos = STAGE_ORIGIN + CHAR_STAND_OFFSET
	local baseAvatarCF = CFrame.new(standPos.X, standPos.Y + 3.0, standPos.Z) * CFrame.Angles(0, math.rad(166), 0)

	-- Align avatar feet cleanly to floor Y = STAGE_ORIGIN.Y + 0.06
	avatar:PivotTo(baseAvatarCF)
	local bboxCF, bboxSize = avatar:GetBoundingBox()
	local feetY = bboxCF.Position.Y - bboxSize.Y / 2
	local floorY = STAGE_ORIGIN.Y + 0.06
	baseAvatarCF = baseAvatarCF + Vector3.new(0, floorY - feetY, 0)
	avatar:PivotTo(baseAvatarCF)

	-- Capture accessories first (while settled in rest pose), then identity-preserving waist/neck pivots & arm chains
	local accessoryFollows = captureAccessories(avatar)
	local waistPivot = capturePivotJoint(findMotor(avatar, "Waist"))
	local neckPivot = capturePivotJoint(findMotor(avatar, "Neck"))

	local rShoulder = captureArmJoint(findMotor(avatar, "RightShoulder"))
	local rElbow = captureArmJoint(findMotor(avatar, "RightElbow"))
	local rWrist = captureArmJoint(findMotor(avatar, "RightWrist"))
	local lShoulder = captureArmJoint(findMotor(avatar, "LeftShoulder"))
	local lElbow = captureArmJoint(findMotor(avatar, "LeftElbow"))
	local lWrist = captureArmJoint(findMotor(avatar, "LeftWrist"))

	local r6RShoulder = captureArmJoint(findMotor(avatar, "Right Shoulder"))
	local r6LShoulder = captureArmJoint(findMotor(avatar, "Left Shoulder"))

	-- Resolve torso & real hand parts
	local torsoPart: BasePart? = nil
	local upperTorso = avatar:FindFirstChild("UpperTorso")
	local r6Torso = avatar:FindFirstChild("Torso")
	local hrpPart = avatar:FindFirstChild("HumanoidRootPart")
	if upperTorso and upperTorso:IsA("BasePart") then
		torsoPart = upperTorso
	elseif r6Torso and r6Torso:IsA("BasePart") then
		torsoPart = r6Torso
	elseif hrpPart and hrpPart:IsA("BasePart") then
		torsoPart = hrpPart
	end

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

	-- Build the legendary 3D "А 777 АА | 77" license plate held directly in both hands
	local initialPlateCF = CFrame.new(standPos.X - 0.14, STAGE_ORIGIN.Y + 3.25, standPos.Z + 1.25)
		* CFrame.Angles(math.rad(-4), math.rad(166), 0)

	local heroPlate = PlateModelBuilder.build({
		name = "MenuHeroPlate_A777AA77",
		letters = "ААА",
		digits = "777",
		region = "77",
		rarity = "Legendary",
		width = 1.98,
		thickness = 0.055,
		highDetail = true,
		emitPointLight = true,
		cframe = initialPlateCF,
		parent = stageFolder,
	})

	-- Silver dust sparkles around the legendary А777АА 77 plate
	local sparkleAnchor = makePart({
		name = "PlateSparkleAnchor",
		size = Vector3.new(2.0, 0.50, 0.25),
		cframe = initialPlateCF,
		color = Color3.fromRGB(191, 191, 202),
		material = Enum.Material.SmoothPlastic,
		transparency = 1,
		parent = stageFolder,
	})
	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Name = "SilverDust"
	sparkles.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(251, 250, 247)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(191, 191, 202)),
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
	sparkles.Rate = 16
	sparkles.Speed = NumberRange.new(0.25, 0.65)
	sparkles.SpreadAngle = Vector2.new(180, 180)
	sparkles.LightEmission = 0.9
	sparkles.Parent = sparkleAnchor

	local lastPlatePos = initialPlateCF.Position

	local function poseArmsAndPlate(elapsed: number, transitionAlpha: number, mouseNormX: number, mouseNormY: number)
		local breathe = math.sin(elapsed * 2.1)
		local gentleSway = math.sin(elapsed * 1.05)
		local lift = transitionAlpha

		-- 1. Subtle torso breathing & shoulder sway (identity-preserving pivot -> zero offset drift!)
		applyPivotJoint(
			waistPivot,
			CFrame.Angles(math.rad(breathe * 1.6 - lift * 4.5), math.rad(gentleSway * 2.8 - mouseNormX * 4.0), 0)
		)

		-- 2. Smooth head mouse-tracking + proud nod on start (identity-preserving pivot -> Head NEVER sinks!)
		local headYaw = math.rad(-mouseNormX * 14 + gentleSway * 3.0)
		local headPitch = math.rad(-mouseNormY * 8 + breathe * 1.6 + lift * 9.0)
		applyPivotJoint(neckPivot, CFrame.Angles(headPitch, headYaw, math.rad(gentleSway * 1.5)))

		-- 3. Sync all hats, hair, and glasses 1:1 with the moving head/torso
		for _, acc in accessoryFollows do
			if acc.handle.Parent and acc.parentPart.Parent then
				acc.handle.CFrame = acc.parentPart.CFrame * acc.relCF
			end
		end

		-- 4. Direct deterministic FK on both arm chains from the live breathing UpperTorso
		local shoulderPitch = math.rad(62 + breathe * 3.2 + lift * 38)
		local elbowBend = math.rad(46 + breathe * 2.2 + lift * 12)

		applyArmJoint(rShoulder, CFrame.Angles(shoulderPitch, math.rad(12 + gentleSway * 2.5), math.rad(-6)))
		applyArmJoint(rElbow, CFrame.Angles(elbowBend, 0, 0))
		applyArmJoint(rWrist, CFrame.Angles(math.rad(-8), math.rad(18), 0))

		applyArmJoint(lShoulder, CFrame.Angles(shoulderPitch, math.rad(-12 + gentleSway * 2.5), math.rad(6)))
		applyArmJoint(lElbow, CFrame.Angles(elbowBend, 0, 0))
		applyArmJoint(lWrist, CFrame.Angles(math.rad(-8), math.rad(-18), 0))

		-- R6 arm fallback
		applyArmJoint(r6RShoulder, CFrame.Angles(0, math.rad(-14), math.rad(82 + breathe * 3.0 + lift * 36)))
		applyArmJoint(r6LShoulder, CFrame.Angles(0, math.rad(14), math.rad(-82 - breathe * 3.0 - lift * 36)))

		-- Place the 3D А777АА 77 plate directly between the newly solved LeftHand & RightHand!
		local refCF = if torsoPart and torsoPart.Parent then torsoPart.CFrame else baseAvatarCF
		local forward = refCF.LookVector
		local upVec = Vector3.new(0, 1, 0)
		local plateRight = refCF.RightVector
		local centerPos = refCF.Position + forward * (1.22 + lift * 0.25) + upVec * (0.12 + breathe * 0.04 + lift * 0.72)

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

			local midHands = (leftPalm + rightPalm) * 0.5
			local forwardDist = (midHands - refCF.Position):Dot(forward)
			if forwardDist >= 0.85 then
				centerPos = midHands + forward * 0.08
			else
				centerPos = midHands + forward * (0.95 - forwardDist)
			end

			local span = rightPalm - leftPalm
			if span.Magnitude > 0.35 then
				plateRight = span.Unit
			end
		end

		local zAxisRaw = plateRight:Cross(upVec)
		local zAxis = if zAxisRaw.Magnitude > 0.01 then zAxisRaw.Unit else -forward
		if (-zAxis):Dot(forward) < 0 then
			plateRight = -plateRight
			zAxis = -zAxis
		end
		local yAxis = zAxis:Cross(plateRight).Unit
		local livePlateCF = CFrame.fromMatrix(centerPos, plateRight, yAxis, zAxis)
			* CFrame.Angles(math.rad(-4 + breathe * 1.4 - lift * 6), math.rad(gentleSway * 2.2), 0)

		lastPlatePos = livePlateCF.Position
		heroPlate:PivotTo(livePlateCF)
		sparkleAnchor.CFrame = livePlateCF
		sparkles.Rate = if transitionAlpha > 0.05 then 38 else 16
	end

	-- Apply initial frame immediately
	poseArmsAndPlate(0, 0, 0, 0)

	local destroyed = false

	local handle: StageHandle = {
		getCameraCFrame = function(
			elapsed: number,
			mouseNormX: number,
			mouseNormY: number,
			transitionAlpha: number
		): CFrame
			local camera=Workspace.CurrentCamera
			local vp=if camera then camera.ViewportSize else Vector2.new(1280,720)
			local aspect=vp.X/math.max(1,vp.Y)
			local portrait=aspect<1.1
			local intro=math.exp(-elapsed*1.65)
			local wave=math.sin(elapsed*.37)
			local drift=1.34*wave+mouseNormX*.4
			local depth=9.55+math.cos(elapsed*.42)*.68+intro*1.1
			local anchor=if portrait then Vector3.new(1.65,.96,.6) else Vector3.new(1.65-math.min(2.6,aspect*1.39),2.87,.6)
			local look=anchor+Vector3.new(.18*mouseNormX,-.12*mouseNormY,0)
			local pos=Vector3.new((if portrait then 1.65 else -.34)+drift+intro*3.4,3.18+.34*math.sin(elapsed*.58)-intro*1.48-mouseNormY*.27,depth)
			local idlePos=STAGE_ORIGIN+pos
			local idleLook=STAGE_ORIGIN+look

			if transitionAlpha <= 0 then
				return CFrame.lookAt(idlePos, idleLook)
			end

			local t = math.clamp(transitionAlpha, 0, 1)
			local eased = if t < 0.5 then 4 * t * t * t else 1 - math.pow(-2 * t + 2, 3) / 2
			local zoomPos = lastPlatePos + Vector3.new(-0.08, 0.10, 2.15)
			local zoomLook = lastPlatePos

			return CFrame.lookAt(idlePos:Lerp(zoomPos, eased), idleLook:Lerp(zoomLook, eased))
		end,

		update = function(elapsed: number, transitionAlpha: number, mouseNormX: number?, mouseNormY: number?)
			if destroyed then
				return
			end
			animateGarage(elapsed,transitionAlpha)
			poseArmsAndPlate(elapsed, transitionAlpha, mouseNormX or 0, mouseNormY or 0)
		end,

		destroy = function()
			if destroyed then
				return
			end
			destroyed = true
			if dof.Parent then
				dof:Destroy()
			end
			stageFolder:Destroy()
		end,
	}

	return handle
end

return MainMenuStage
