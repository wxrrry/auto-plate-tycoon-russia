--!strict
local A = require(script.Parent.Kit)
local K, T = A.K, A.T
local Shared = A.config.Parent
local Config = require(A.config.Workshop)
local Vehicles = require(A.config.Vehicles)
local Kit = require(Shared.WorkshopKit)
local ShowCar = require(Shared.ShowCar)
local Proximity = require(script.Parent.Parent.Parent.Controllers.ProximityController)

-- Copy only visible geometry. Never clone the live prompts, UI, scripts or effects.
local function copyShell(model: Model, garage: Model, exterior: boolean)
	local origin = garage:GetPivot()
	local function copy(item: Instance)
		if item:IsA("BasePart") then
			if item.Transparency >= 1 then return end
			local cf = origin:ToObjectSpace(item.CFrame)
			if cf.Y < -.25 or (exterior and cf.Z < 9 and cf.Y < 12 and item.Size.Z < 10) then return end
			local p: BasePart
			if item:IsA("WedgePart") then
				p = Instance.new("WedgePart")
			else
				local block = Instance.new("Part")
				if item:IsA("Part") then block.Shape = item.Shape end
				p = block
			end
			p.Size = item.Size
			p.CFrame = cf
			p.Material = item.Material
			p.Color = item.Color
			p.Transparency = item.Transparency
			p.Anchored = true
			p.CanCollide = false
			p.Parent = model
		elseif item:IsA("Model") or item:IsA("Folder") then
			-- Mounted plates can contain thousands of glyph and bolt parts.
			if item.Name == "MountedGaragePlates" or item.Name == "PlateStorageSlots" then return end
			if item.Name == "Basement" or item.Name:match("^Renovation_") or item:GetAttribute("ShowcaseOwner") then return end
			for _, child in item:GetChildren() do copy(child) end
		end
	end
	for _, child in garage:GetChildren() do copy(child) end
end

-- While the plot is streaming, the same workshop parts can still be inspected.
local function studio(model: Model, number: string)
	Kit.base(model, number)
	local function panel(x: number, y: number, z: number, w: number, h: number, depth: number, color: Color3)
		local part = Instance.new("Part")
		part.Size = Vector3.new(w,h,depth)
		part.CFrame = CFrame.new(x,y,z)
		part.Color = color
		part.Material = Enum.Material.Concrete
		part.Anchored = true
		part.Parent = model
	end
	panel(0,.275,0,30,.55,34,Kit.steel)
	panel(0,7,-16.5,30,14,1,T.Club.Silver)
	panel(0,14.4,0,30,.45,35,Kit.steel)
	panel(0,12.5,16.5,17,3.8,1,T.Club.Silver)
	for _, s in {-1,1} do
		panel(14.5*s,7,0,1,14,34,T.Club.Silver)
		panel(11.25*s,7,16.5,5.5,14,1,T.Club.Silver)
		panel(4.2*s,5.6,16.65,8.35,10,.2,Kit.steel)
		Kit.gate(model, CFrame.new(4.2*s,5.6,16.65), Kit.accent(number))
	end
end

return function(parent: Instance, w: number, h: number, zone: Config.Zone, drive: any, tier: number)
	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "WorkshopPreview"
	viewport.Size = UDim2.fromOffset(w,h)
	viewport.BackgroundColor3 = T.Club.Panel
	viewport.BorderSizePixel = 0
	viewport.Ambient = Color3.fromRGB(180, 193, 212)
	viewport.LightColor = Color3.fromRGB(255, 242, 217)
	viewport.LightDirection = Vector3.new(.45,-1,-.58)
	T.addCorner(viewport,T.Radii.Medium)
	local world = Instance.new("WorldModel")
	world.Parent = viewport
	local model = Instance.new("Model")
	local garage = Proximity.getGarageModel()
	local number = Proximity.getGarageNumber() or "45"
	local exterior = zone.id == "front"
	if garage and garage:FindFirstChild("WorkshopShell") then copyShell(model, garage, exterior)
	else studio(model, number) end
	local levels = table.clone(drive.workshop)
	levels[zone.id] = tier
	Kit.apply(model, CFrame.identity, levels, number)
	local car = Vehicles.byId[drive.selected]
	if car and zone.id ~= "bench" and zone.id ~= "gallery" then
		local y = if levels.lift > 0 then .827 + Kit.liftStroke[levels.lift] else .63
		ShowCar.build(model, CFrame.new(0,y,0), car, drive.cars[drive.selected], true)
	end
	model.Parent = world
	local camera = Instance.new("Camera")
	camera.FieldOfView = if exterior then math.clamp(76*h/w,42,71) else math.clamp(96*h/w,54,78)
	camera.CFrame = CFrame.lookAt(zone.views[1],zone.views[2])
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	viewport.Parent = parent
end
