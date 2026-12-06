--!strict
--[[
	EnvironmentSetup: Configures Moscow Time (UTC+3) continuous day/night cycle
	with smooth atmospheric transitions (Night, Dawn, Winter Day, Sunset), starry sky,
	and high Bloom threshold so snow never glows.
]]

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local EnvironmentSetup = {}

local MSK_OFFSET_SECONDS = 3 * 3600

local MANAGED_CLASSES = {
	Sky = true,
	Atmosphere = true,
	BloomEffect = true,
	ColorCorrectionEffect = true,
	SunRaysEffect = true,
	DepthOfFieldEffect = true,
}

type LightingKeyframe = {
	hour: number,
	brightness: number,
	ambient: Color3,
	outdoor: Color3,
	shiftTop: Color3,
	shiftBottom: Color3,
	atmoColor: Color3,
	atmoDecay: Color3,
	exposure: number,
}

local KEYFRAMES: { LightingKeyframe } = {
	{
		hour = 0,
		brightness = 1.15,
		ambient = Color3.fromRGB(48, 58, 78),
		outdoor = Color3.fromRGB(72, 86, 114),
		shiftTop = Color3.fromRGB(150, 182, 235),
		shiftBottom = Color3.fromRGB(54, 66, 92),
		atmoColor = Color3.fromRGB(128, 148, 184),
		atmoDecay = Color3.fromRGB(56, 72, 104),
		exposure = 0.02,
	},
	{
		hour = 5.5,
		brightness = 1.15,
		ambient = Color3.fromRGB(50, 60, 82),
		outdoor = Color3.fromRGB(76, 90, 118),
		shiftTop = Color3.fromRGB(154, 184, 235),
		shiftBottom = Color3.fromRGB(56, 68, 94),
		atmoColor = Color3.fromRGB(134, 152, 188),
		atmoDecay = Color3.fromRGB(62, 76, 108),
		exposure = 0.02,
	},
	{
		hour = 8.0,
		brightness = 1.65,
		ambient = Color3.fromRGB(88, 92, 114),
		outdoor = Color3.fromRGB(138, 142, 170),
		shiftTop = Color3.fromRGB(244, 206, 186),
		shiftBottom = Color3.fromRGB(92, 102, 128),
		atmoColor = Color3.fromRGB(214, 192, 204),
		atmoDecay = Color3.fromRGB(142, 134, 162),
		exposure = 0.0,
	},
	{
		hour = 12.5,
		brightness = 2.05,
		ambient = Color3.fromRGB(108, 120, 142),
		outdoor = Color3.fromRGB(152, 166, 188),
		shiftTop = Color3.fromRGB(238, 244, 255),
		shiftBottom = Color3.fromRGB(116, 128, 148),
		atmoColor = Color3.fromRGB(204, 220, 240),
		atmoDecay = Color3.fromRGB(152, 168, 192),
		exposure = -0.06,
	},
	{
		hour = 16.5,
		brightness = 1.6,
		ambient = Color3.fromRGB(84, 82, 104),
		outdoor = Color3.fromRGB(132, 128, 154),
		shiftTop = Color3.fromRGB(252, 210, 172),
		shiftBottom = Color3.fromRGB(88, 92, 120),
		atmoColor = Color3.fromRGB(204, 176, 186),
		atmoDecay = Color3.fromRGB(122, 112, 144),
		exposure = 0.0,
	},
	{
		hour = 19.5,
		brightness = 1.2,
		ambient = Color3.fromRGB(52, 62, 84),
		outdoor = Color3.fromRGB(78, 92, 120),
		shiftTop = Color3.fromRGB(156, 184, 235),
		shiftBottom = Color3.fromRGB(58, 70, 96),
		atmoColor = Color3.fromRGB(132, 150, 186),
		atmoDecay = Color3.fromRGB(60, 74, 106),
		exposure = 0.02,
	},
	{
		hour = 24.0,
		brightness = 1.15,
		ambient = Color3.fromRGB(48, 58, 78),
		outdoor = Color3.fromRGB(72, 86, 114),
		shiftTop = Color3.fromRGB(150, 182, 235),
		shiftBottom = Color3.fromRGB(54, 66, 92),
		atmoColor = Color3.fromRGB(128, 148, 184),
		atmoDecay = Color3.fromRGB(56, 72, 104),
		exposure = 0.02,
	},
}

local cycleConn: RBXScriptConnection? = nil
local managedAtmo: Atmosphere? = nil
local managedClouds: Clouds? = nil

--- Returns current Moscow Time (UTC+3) as fractional hours [0..24).
function EnvironmentSetup.getMoscowClockTime(): number
	local mskSeconds = (os.time() + MSK_OFFSET_SECONDS) % 86400
	return mskSeconds / 3600
end

local function applyClockState(clockHour: number)
	Lighting.ClockTime = clockHour

	local k1 = KEYFRAMES[1]
	local k2 = KEYFRAMES[#KEYFRAMES]
	for i = 1, #KEYFRAMES - 1 do
		if clockHour >= KEYFRAMES[i].hour and clockHour <= KEYFRAMES[i + 1].hour then
			k1 = KEYFRAMES[i]
			k2 = KEYFRAMES[i + 1]
			break
		end
	end

	local span = math.max(0.001, k2.hour - k1.hour)
	local alpha = math.clamp((clockHour - k1.hour) / span, 0, 1)

	Lighting.Brightness = k1.brightness + (k2.brightness - k1.brightness) * alpha
	Lighting.Ambient = k1.ambient:Lerp(k2.ambient, alpha)
	Lighting.OutdoorAmbient = k1.outdoor:Lerp(k2.outdoor, alpha)
	Lighting.ColorShift_Top = k1.shiftTop:Lerp(k2.shiftTop, alpha)
	Lighting.ColorShift_Bottom = k1.shiftBottom:Lerp(k2.shiftBottom, alpha)
	Lighting.ExposureCompensation = k1.exposure + (k2.exposure - k1.exposure) * alpha

	if managedAtmo then
		managedAtmo.Color = k1.atmoColor:Lerp(k2.atmoColor, alpha)
		managedAtmo.Decay = k1.atmoDecay:Lerp(k2.atmoDecay, alpha)
	end
	if managedClouds then
		local isNight = clockHour < 6.5 or clockHour > 18.5
		local targetCloud = if isNight then Color3.fromRGB(142, 158, 188) else Color3.fromRGB(240, 244, 250)
		managedClouds.Color = targetCloud
	end
end

--- Applies initial sky, atmosphere, clouds, and post-processing effects synced to Moscow Time.
function EnvironmentSetup.apply()
	for _, child in Lighting:GetChildren() do
		if MANAGED_CLASSES[child.ClassName] then
			child:Destroy()
		end
	end

	Lighting.GeographicLatitude = 55.75
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.45
	Lighting.EnvironmentDiffuseScale = 0.55
	Lighting.EnvironmentSpecularScale = 0.45

	local sky = Instance.new("Sky")
	sky.Name = "MainSky"
	sky.CelestialBodiesShown = true
	sky.SunAngularSize = 11
	sky.MoonAngularSize = 14
	sky.StarCount = 3500
	sky.Parent = Lighting

	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Name = "MainAtmosphere"
	atmosphere.Density = 0.34
	atmosphere.Offset = 0.14
	atmosphere.Glare = 0.15
	atmosphere.Haze = 2.0
	atmosphere.Parent = Lighting
	managedAtmo = atmosphere

	local bloom = Instance.new("BloomEffect")
	bloom.Name = "SubtleBloom"
	bloom.Intensity = 0.38
	bloom.Size = 18
	bloom.Threshold = 2.35
	bloom.Parent = Lighting

	local colorCorrection = Instance.new("ColorCorrectionEffect")
	colorCorrection.Name = "FilmicTone"
	colorCorrection.Brightness = 0.02
	colorCorrection.Contrast = 0.1
	colorCorrection.Saturation = 0.08
	colorCorrection.TintColor = Color3.fromRGB(240, 246, 255)
	colorCorrection.Parent = Lighting

	local dof = Instance.new("DepthOfFieldEffect")
	dof.Name = "CityDepth"
	dof.FarIntensity = 0.12
	dof.FocusDistance = 70
	dof.InFocusRadius = 115
	dof.NearIntensity = 0
	dof.Parent = Lighting

	local terrain = Workspace.Terrain
	for _, child in terrain:GetChildren() do
		if child:IsA("Clouds") then
			child:Destroy()
		end
	end

	local clouds = Instance.new("Clouds")
	clouds.Name = "MainClouds"
	clouds.Cover = 0.56
	clouds.Density = 0.72
	clouds.Color = Color3.fromRGB(145, 162, 192)
	clouds.Enabled = true
	clouds.Parent = terrain
	managedClouds = clouds

	applyClockState(EnvironmentSetup.getMoscowClockTime())

	-- Continuously synchronize Lighting.ClockTime & atmosphere to Moscow Time (UTC+3)
	if cycleConn then
		cycleConn:Disconnect()
	end
	local acc = 0
	cycleConn = RunService.Heartbeat:Connect(function(dt: number)
		acc += dt
		if acc >= 1.0 then
			acc = 0
			applyClockState(EnvironmentSetup.getMoscowClockTime())
		end
	end)
end

return EnvironmentSetup
