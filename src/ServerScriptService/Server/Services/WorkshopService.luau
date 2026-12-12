--!strict
-- The physical plot belongs to one player only for the lifetime of the session.
local TweenService = game:GetService("TweenService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config.Workshop)
local Kit = require(Shared.WorkshopKit)
local Economy = require(script.Parent.EconomyService)
local Workshop = {}
type Account = {garage: Model, since: number, due: number, rate: number, accrued: number, key: string}
local accounts: {[Player]: Account} = {}

local function accrue(account: Account, now: number)
	account.accrued += (now - account.since) * account.rate
	account.since = now
end

function Workshop.payDue(now: number)
	for player, account in accounts do
		if now < account.due or account.garage:GetAttribute("OwnerUserId") ~= player.UserId then continue end
		accrue(account, now)
		local whole = math.floor(account.accrued)
		account.due += Config.interval * (1 + math.floor((now - account.due) / Config.interval))
		-- Book first because addMoney notifies profile listeners synchronously.
		account.accrued -= whole
		if whole > 0 and not Economy.addMoney(player, whole) then account.accrued += whole end
	end
end

local function attachLift(garage: Model, group: Instance, travel: number, getCar: () -> Model?)
	local controls = group:FindFirstChild("Controls")
	local deck = group:FindFirstChild("LiftDeck")
	if not controls or not controls:IsA("BasePart") or not deck or not deck:IsA("Model") then return end
	local height = Instance.new("NumberValue")
	height.Name = "Height"
	height.Value = travel
	height.Parent = group
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "HydraulicControl"
	prompt.ObjectText = "Подъёмник"
	prompt.ActionText = "Опустить авто"
	prompt.RequiresLineOfSight = false
	prompt.MaxActivationDistance = 6
	prompt.HoldDuration = .3
	prompt.Parent = controls
	local previous = travel
	local origin = garage:GetPivot()
	height.Changed:Connect(function(value: number)
		deck:PivotTo(origin * CFrame.new(0, value, 0))
		local car = getCar()
		if car then car:PivotTo(car:GetPivot() + Vector3.new(0, value - previous, 0)) end
		previous = value
	end)
	prompt.Triggered:Connect(function(player: Player)
		if not prompt.Enabled or garage:GetAttribute("OwnerUserId") ~= player.UserId then return end
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if not root or not root:IsA("BasePart") or (root.Position - controls.Position).Magnitude > 8 then return end
		prompt.Enabled = false
		local up = height.Value < travel / 2
		local motion = TweenService:Create(height, TweenInfo.new(1.35, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), {Value = if up then travel else 0})
		motion.Completed:Once(function()
			if group.Parent ~= garage then return end
			prompt.ActionText = if up then "Опустить авто" else "Поднять авто"
			prompt.Enabled = true
		end)
		motion:Play()
	end)
end

function Workshop.update(player: Player, garage: Model, profile: any, getCar: () -> Model?): number
	local now = os.clock()
	local account = accounts[player]
	if not account or account.garage ~= garage then
		account = {garage = garage, since = now, due = now + Config.interval, rate = 0, accrued = 0, key = ""}
		accounts[player] = account
	end
	accrue(account, now)
	account.rate = Config.income(profile)
	local levels = profile.drive.workshop
	local tiers = {}
	for i, zone in Config.zones do tiers[i] = tostring(levels[zone.id]) end
	local key = table.concat(tiers, ":")
	if key ~= account.key then
		local number = string.match(garage.Name, "%d+") or "45"
		Kit.apply(garage, garage:GetPivot(), levels, number)
		local lift = garage:FindFirstChild("Renovation_lift")
		if lift and levels.lift >= 2 and not lift:FindFirstChild("Height") then
			attachLift(garage, lift, Kit.liftStroke[levels.lift], getCar)
		end
		account.key = key
	end
	local lift = garage:FindFirstChild("Renovation_lift")
	local height = lift and lift:FindFirstChild("Height")
	return if height and height:IsA("NumberValue") then height.Value else 0
end

function Workshop.release(player: Player, garage: Model)
	accounts[player] = nil
	Kit.apply(garage, garage:GetPivot(), {}, string.match(garage.Name, "%d+") or "45")
end
return Workshop
