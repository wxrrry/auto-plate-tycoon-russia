--!strict
--[[
	EnvironmentSetup: Configures realistic sky, atmosphere, volumetric clouds,
	depth of field, and post-processing lighting for a grounded Russian late-afternoon setting.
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

--- Applies sky, atmosphere, clouds, and post-processing effects.
function EnvironmentSetup.apply()
	for _, child in Lighting:GetChildren() do
		if MANAGED_CLASSES[child.ClassName] then
			child:Destroy()
		end
	end

	Lighting.ClockTime = 16.8 -- Golden late-afternoon Moscow sun
	Lighting.GeographicLatitude = 55.75
	Lighting.Brightness = 2.4
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.32
	Lighting.Ambient = Color3.fromRGB(56, 62, 72)
	Lighting.OutdoorAmbient = Color3.fromRGB(116, 124, 138)
	Lighting.ColorShift_Top = Color3.fromRGB(255, 238, 212)
	Lighting.ColorShift_Bottom = Color3.fromRGB(102, 114, 130)
	Lighting.EnvironmentDiffuseScale = 0.85
	Lighting.EnvironmentSpecularScale = 0.95
	Lighting.ExposureCompensation = 0.1

	local sky = Instance.new("Sky")
	sky.Name = "MainSky"
	sky.CelestialBodiesShown = true
	sky.SunAngularSize = 15
	sky.MoonAngularSize = 9
	sky.StarCount = 2500
	sky.Parent = Lighting

	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Name = "MainAtmosphere"
	atmosphere.Density = 0.31
	atmosphere.Offset = 0.18
	atmosphere.Color = Color3.fromRGB(208, 216, 228)
	atmosphere.Decay = Color3.fromRGB(142, 156, 178)
	atmosphere.Glare = 0.3
	atmosphere.Haze = 1.65
	atmosphere.Parent = Lighting

	local bloom = Instance.new("BloomEffect")
	bloom.Name = "SubtleBloom"
	bloom.Intensity = 0.36
	bloom.Size = 22
	bloom.Threshold = 1.35
	bloom.Parent = Lighting

	local colorCorrection = Instance.new("ColorCorrectionEffect")
	colorCorrection.Name = "FilmicTone"
	colorCorrection.Brightness = 0.02
	colorCorrection.Contrast = 0.1
	colorCorrection.Saturation = 0.08
	colorCorrection.TintColor = Color3.fromRGB(255, 252, 246)
	colorCorrection.Parent = Lighting

	local sunRays = Instance.new("SunRaysEffect")
	sunRays.Name = "SoftSunRays"
	sunRays.Intensity = 0.11
	sunRays.Spread = 0.7
	sunRays.Parent = Lighting

	local dof = Instance.new("DepthOfFieldEffect")
	dof.Name = "CityDepth"
	dof.FarIntensity = 0.12
	dof.FocusDistance = 65
	dof.InFocusRadius = 110
	dof.NearIntensity = 0
	dof.Parent = Lighting

	-- Volumetric clouds under Workspace.Terrain
	local terrain = Workspace.Terrain
	for _, child in terrain:GetChildren() do
		if child:IsA("Clouds") then
			child:Destroy()
		end
	end

	local clouds = Instance.new("Clouds")
	clouds.Name = "MainClouds"
	clouds.Cover = 0.48
	clouds.Density = 0.68
	clouds.Color = Color3.fromRGB(252, 244, 232)
	clouds.Enabled = true
	clouds.Parent = terrain
end

return EnvironmentSetup
