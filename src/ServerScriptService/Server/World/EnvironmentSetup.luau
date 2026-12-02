--!strict
--[[
	EnvironmentSetup: Configures realistic sky, atmosphere, volumetric clouds,
	and post-processing lighting for a grounded Russian late-afternoon setting.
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
}

--- Applies sky, atmosphere, clouds, and post-processing effects.
function EnvironmentSetup.apply()
	-- Remove any existing managed lighting effects to avoid duplicates
	for _, child in Lighting:GetChildren() do
		if MANAGED_CLASSES[child.ClassName] then
			child:Destroy()
		end
	end

	Lighting.ClockTime = 16.5
	Lighting.GeographicLatitude = 55.75 -- Moscow latitude for natural sun angle
	Lighting.Brightness = 2.2
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.35
	Lighting.Ambient = Color3.fromRGB(58, 62, 70)
	Lighting.OutdoorAmbient = Color3.fromRGB(110, 118, 130)
	Lighting.ColorShift_Top = Color3.fromRGB(255, 244, 224)
	Lighting.ColorShift_Bottom = Color3.fromRGB(108, 118, 132)
	Lighting.EnvironmentDiffuseScale = 0.75
	Lighting.EnvironmentSpecularScale = 0.85
	Lighting.ExposureCompensation = 0.08

	local sky = Instance.new("Sky")
	sky.Name = "MainSky"
	sky.CelestialBodiesShown = true
	sky.SunAngularSize = 14
	sky.MoonAngularSize = 8
	sky.StarCount = 2500
	sky.Parent = Lighting

	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Name = "MainAtmosphere"
	atmosphere.Density = 0.28
	atmosphere.Offset = 0.15
	atmosphere.Color = Color3.fromRGB(204, 214, 226)
	atmosphere.Decay = Color3.fromRGB(145, 160, 180)
	atmosphere.Glare = 0.25
	atmosphere.Haze = 1.4
	atmosphere.Parent = Lighting

	local bloom = Instance.new("BloomEffect")
	bloom.Name = "SubtleBloom"
	bloom.Intensity = 0.32
	bloom.Size = 20
	bloom.Threshold = 1.45
	bloom.Parent = Lighting

	local colorCorrection = Instance.new("ColorCorrectionEffect")
	colorCorrection.Name = "FilmicTone"
	colorCorrection.Brightness = 0.02
	colorCorrection.Contrast = 0.08
	colorCorrection.Saturation = 0.05
	colorCorrection.Parent = Lighting

	local sunRays = Instance.new("SunRaysEffect")
	sunRays.Name = "SoftSunRays"
	sunRays.Intensity = 0.08
	sunRays.Spread = 0.65
	sunRays.Parent = Lighting

	-- Clouds must be parented to Workspace.Terrain in Roblox
	local terrain = Workspace.Terrain
	for _, child in terrain:GetChildren() do
		if child:IsA("Clouds") then
			child:Destroy()
		end
	end

	local clouds = Instance.new("Clouds")
	clouds.Name = "MainClouds"
	clouds.Cover = 0.42
	clouds.Density = 0.65
	clouds.Color = Color3.fromRGB(250, 246, 238)
	clouds.Enabled = true
	clouds.Parent = terrain
end

return EnvironmentSetup
