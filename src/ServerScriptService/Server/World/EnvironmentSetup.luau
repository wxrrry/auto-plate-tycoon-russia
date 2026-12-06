--!strict
--[[
	EnvironmentSetup: Configures crisp snowy Russian winter night lighting,
	starry sky, cold moonlit atmosphere, soft holiday bloom, and snowy clouds.
]]

local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

local EnvironmentSetup = {}

local MANAGED_CLASSES = {
	Sky = true,
	Atmosphere = true,
	BloomEffect = true,
	ColorCorrectionEffect = true,
	SunRaysEffect = true,
	DepthOfFieldEffect = true,
}

--- Applies winter night sky, atmosphere, clouds, and post-processing effects.
function EnvironmentSetup.apply()
	for _, child in Lighting:GetChildren() do
		if MANAGED_CLASSES[child.ClassName] then
			child:Destroy()
		end
	end

	Lighting.ClockTime = 21.8 -- Cozy Moscow winter night
	Lighting.GeographicLatitude = 55.75
	Lighting.Brightness = 1.15
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.45
	Lighting.Ambient = Color3.fromRGB(48, 58, 78)
	Lighting.OutdoorAmbient = Color3.fromRGB(72, 86, 114)
	Lighting.ColorShift_Top = Color3.fromRGB(150, 182, 235)
	Lighting.ColorShift_Bottom = Color3.fromRGB(54, 66, 92)
	Lighting.EnvironmentDiffuseScale = 0.55
	Lighting.EnvironmentSpecularScale = 0.45
	Lighting.ExposureCompensation = 0.02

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
	atmosphere.Color = Color3.fromRGB(128, 148, 184)
	atmosphere.Decay = Color3.fromRGB(56, 72, 104)
	atmosphere.Glare = 0.15
	atmosphere.Haze = 2.1
	atmosphere.Parent = Lighting

	local bloom = Instance.new("BloomEffect")
	bloom.Name = "SubtleBloom"
	bloom.Intensity = 0.38
	bloom.Size = 18
	bloom.Threshold = 2.35 -- High threshold: only Neon lamps/windows/ornaments bloom, never snow
	bloom.Parent = Lighting

	local colorCorrection = Instance.new("ColorCorrectionEffect")
	colorCorrection.Name = "FilmicTone"
	colorCorrection.Brightness = 0.03
	colorCorrection.Contrast = 0.12
	colorCorrection.Saturation = 0.1
	colorCorrection.TintColor = Color3.fromRGB(238, 244, 255)
	colorCorrection.Parent = Lighting

	local dof = Instance.new("DepthOfFieldEffect")
	dof.Name = "CityDepth"
	dof.FarIntensity = 0.14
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
	clouds.Cover = 0.58
	clouds.Density = 0.74
	clouds.Color = Color3.fromRGB(145, 162, 192)
	clouds.Enabled = true
	clouds.Parent = terrain
end

return EnvironmentSetup
