--!strict
--[[
	AudioController: Client-side audio engine for Auto Plate Tycoon Russia.
	1. Material-aware character movement audio: unique footsteps (Snow/Grass, Asphalt/Concrete,
	   Metal, Wood, Ice), jump takeoff, and landing sounds synced to movement speed with
	   subtle pitch/volume variation (default Roblox Running/Jumping/Landing muted cleanly).
	2. Pleasant background chill/lo-fi music playlist using official Roblox Audio Library
	   tracks with smooth TweenService crossfades and quick [M] mute toggle.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

type FootstepProfile = {
	soundId: string,
	volume: number,
	basePitch: number,
	pitchJitter: number,
}

-- Local sounds work in unpublished places.
local FOOTSTEP_PROFILES: { [string]: FootstepProfile } = {
	Snow = {
		soundId = "rbxasset://sounds/action_footsteps_plastic.mp3",
		volume = 0.32,
		basePitch = 1.02,
		pitchJitter = 0.10,
	},
	Concrete = {
		soundId = "rbxasset://sounds/action_footsteps_plastic.mp3",
		volume = 0.28,
		basePitch = 0.96,
		pitchJitter = 0.08,
	},
	Metal = {
		soundId = "rbxasset://sounds/action_footsteps_plastic.mp3",
		volume = 0.30,
		basePitch = 1.05,
		pitchJitter = 0.09,
	},
	Wood = {
		soundId = "rbxasset://sounds/action_footsteps_plastic.mp3",
		volume = 0.30,
		basePitch = 0.98,
		pitchJitter = 0.08,
	},
	Ice = {
		soundId = "rbxasset://sounds/action_footsteps_plastic.mp3",
		volume = 0.28,
		basePitch = 1.14,
		pitchJitter = 0.09,
	},
}

local JUMP_SOUND_ID = "rbxasset://sounds/action_jump.mp3"
local LAND_SOUND_ID = "rbxasset://sounds/action_jump_land.mp3"

-- Pleasant relaxing chill / cozy background tracks (official Roblox Audio Library)
local MUSIC_PLAYLIST: { { id: string, volume: number } } = {
	{ id = "rbxassetid://1848354536", volume = 0.16 }, -- Relaxed Scene
	{ id = "rbxassetid://1837879082", volume = 0.15 }, -- Paradise Falls
	{ id = "rbxassetid://1841647093", volume = 0.15 }, -- Chill Lo-Fi Groove
	{ id = "rbxassetid://1845756489", volume = 0.15 }, -- Cozy Evening
}

local STEP_DISTANCE_STUDS = 3.65

local AudioController = {}

local initialized = false
local musicMuted = false
local currentMusicSound: Sound? = nil
local currentTrackIndex = 1
local sfxGroup: SoundGroup? = nil
local musicGroup: SoundGroup? = nil
local characterConnections: { RBXScriptConnection } = {}

local function getMaterialCategory(material: Enum.Material): string
	if material == Enum.Material.Snow or material == Enum.Material.Grass or material == Enum.Material.LeafyGrass or material == Enum.Material.Ground then
		return "Snow"
	elseif material == Enum.Material.Metal or material == Enum.Material.DiamondPlate or material == Enum.Material.CorrodedMetal then
		return "Metal"
	elseif material == Enum.Material.Wood or material == Enum.Material.WoodPlanks then
		return "Wood"
	elseif material == Enum.Material.Ice or material == Enum.Material.Glacier then
		return "Ice"
	end
	return "Concrete"
end

local function playOneShot(parent: Instance, soundId: string, volume: number, pitch: number, length:number?)
	local s = Instance.new("Sound")
	s.SoundId = soundId
	s.Volume = volume
	s.PlaybackSpeed = pitch
	s.RollOffMaxDistance = 42
	s.RollOffMinDistance = 6
	if sfxGroup then
		s.SoundGroup = sfxGroup
	end
	s.Parent = parent
	s:Play()
	s.Ended:Once(function()
		s:Destroy()
	end)
	task.delay(length or 2.5, function()
		if s.Parent then
			s:Destroy()
		end
	end)
end

local cues:{[string]:{number}}={
	open={1.12,.24},close={.75,.16},tab={1.48,.13},tick={1.9,.09},
	roll={.88,.26},win={1.25,.25},rare={1.42,.29},sale={1.65,.21},
	upgrade={1.04,.26},error={.58,.22},
}
local last:{[string]:number}={}
function AudioController.cue(name:string)
	local spec=cues[name]
	if not spec or os.clock()-(last[name] or -1)<.045 then return end
	last[name]=os.clock()
	local hit=name=="tick" or name=="roll"
	local file=if hit then "action_jump_land.mp3" else "volume_slider.ogg"
	playOneShot(SoundService,"rbxasset://sounds/"..file,spec[2],spec[1],if hit then .13 else .47)
	if name=="rare" or name=="upgrade" or name=="sale" then
		for i=1,(if name=="rare" then 3 else 1) do
			task.delay(.095*i,function()
				playOneShot(SoundService,"rbxasset://sounds/volume_slider.ogg",.19,spec[1]*1.12^i,.5)
			end)
		end
	end
end

local musicVolume=1
local effectsVolume=1
function AudioController.volume(music:boolean):number
	return if music then (if musicMuted then 0 else musicVolume) else (if sfxGroup then sfxGroup.Volume else 0)
end
function AudioController.effectsOn():boolean
	return not sfxGroup or sfxGroup.Volume>0
end
function AudioController.toggleEffects()
	if sfxGroup then sfxGroup.Volume=if sfxGroup.Volume>0 then 0 else effectsVolume end
end

local function clearCharacterConnections()
	for _, conn in characterConnections do
		conn:Disconnect()
	end
	table.clear(characterConnections)
end

local function muteDefaultFootstepSounds(hrp: BasePart)
	for _, child in hrp:GetChildren() do
		if child:IsA("Sound") and (child.Name == "Running" or child.Name == "Jumping" or child.Name == "Landing") then
			child.Volume = 0
		end
	end
end

local function bindCharacterAudio(character: Model)
	clearCharacterConnections()

	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	local hrp = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	if not humanoid or not hrp then
		return
	end

	muteDefaultFootstepSounds(hrp)
	table.insert(
		characterConnections,
		hrp.ChildAdded:Connect(function(child)
			if child:IsA("Sound") and (child.Name == "Running" or child.Name == "Jumping" or child.Name == "Landing") then
				child.Volume = 0
			end
		end)
	)

	-- Unique jump & landing sounds
	table.insert(
		characterConnections,
		humanoid.StateChanged:Connect(function(_oldState, newState)
			if not hrp.Parent then
				return
			end
			if newState == Enum.HumanoidStateType.Jumping then
				local pitch = 0.96 + math.random() * 0.14
				playOneShot(hrp, JUMP_SOUND_ID, 0.24, pitch)
			elseif newState == Enum.HumanoidStateType.Landed then
				local cat = getMaterialCategory(humanoid.FloorMaterial)
				local profile = FOOTSTEP_PROFILES[cat] or FOOTSTEP_PROFILES.Concrete
				local landId = LAND_SOUND_ID
				playOneShot(hrp, landId, profile.volume * 1.25, profile.basePitch * 0.86)
			end
		end)
	)

	-- Distance-accumulated footsteps synced cleanly with actual horizontal movement
	local distanceAccum = 0
	local lastPos = hrp.Position
	table.insert(
		characterConnections,
		RunService.Heartbeat:Connect(function()
			if not hrp.Parent or not humanoid.Parent then
				return
			end
			local curPos = hrp.Position
			local flatDelta = Vector3.new(curPos.X - lastPos.X, 0, curPos.Z - lastPos.Z).Magnitude
			lastPos = curPos

			local floorMat = humanoid.FloorMaterial
			local isGrounded = floorMat ~= Enum.Material.Air
			local isMoving = humanoid.MoveDirection.Magnitude > 0.08 and flatDelta > 0.01 and flatDelta < 4.0

			if isGrounded and isMoving then
				distanceAccum += flatDelta
				if distanceAccum >= STEP_DISTANCE_STUDS then
					distanceAccum -= STEP_DISTANCE_STUDS
					local cat = getMaterialCategory(floorMat)
					local profile = FOOTSTEP_PROFILES[cat] or FOOTSTEP_PROFILES.Concrete
					local jitter = (math.random() * 2 - 1) * profile.pitchJitter
					local vol = profile.volume * (0.9 + math.random() * 0.2)
					playOneShot(hrp, profile.soundId, vol, profile.basePitch + jitter, .19)
				end
			else
				distanceAccum = math.min(distanceAccum, STEP_DISTANCE_STUDS * 0.6)
			end
		end)
	)
end

local function playNextMusicTrack()
	if not musicGroup then
		return
	end
	if currentMusicSound then
		local oldSound = currentMusicSound
		currentMusicSound = nil
		TweenService:Create(oldSound, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Volume = 0 }):Play()
		task.delay(0.85, function()
			if oldSound.Parent then
				oldSound:Destroy()
			end
		end)
	end

	local spec = MUSIC_PLAYLIST[currentTrackIndex]
	currentTrackIndex = (currentTrackIndex % #MUSIC_PLAYLIST) + 1

	local track = Instance.new("Sound")
	track.Name = "BackgroundMusicTrack"
	track.SoundId = spec.id
	track.Volume = 0
	track.Looped = false
	track.SoundGroup = musicGroup
	track.Parent = SoundService
	currentMusicSound = track

	track:Play()
	local targetVol = if musicMuted then 0 else spec.volume
	TweenService:Create(track, TweenInfo.new(1.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Volume = targetVol }):Play()

	track.Ended:Once(function()
		if currentMusicSound == track then
			playNextMusicTrack()
		end
	end)
end

--- Toggles background music mute state smoothly.
function AudioController.isMusicEnabled():boolean
	return not musicMuted
end

function AudioController.toggleMusic()
	musicMuted = not musicMuted
	if currentMusicSound then
		local prevIdx = ((currentTrackIndex - 2) % #MUSIC_PLAYLIST) + 1
		local targetVol = if musicMuted then 0 else MUSIC_PLAYLIST[prevIdx].volume
		TweenService:Create(
			currentMusicSound,
			TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Volume = targetVol }
		):Play()
	end
end

function AudioController.setVolume(music:boolean,value:number)
	local amount=math.clamp(value,0,1)
	if music and musicGroup then
		if amount>0 then musicVolume=amount end
		musicGroup.Volume=musicVolume
		if (amount==0)~=musicMuted then AudioController.toggleMusic() end
	elseif not music and sfxGroup then
		if amount>0 then effectsVolume=amount end
		sfxGroup.Volume=amount
	end
end

--- Initializes client-side movement SFX and pleasant background music.
function AudioController.init()
	if initialized then
		return
	end
	initialized = true

	local sfx = Instance.new("SoundGroup")
	sfx.Name = "AutoPlateSfxGroup"
	sfx.Volume = 1
	sfx.Parent = SoundService
	sfxGroup = sfx

	local music = Instance.new("SoundGroup")
	music.Name = "AutoPlateMusicGroup"
	music.Volume = 1
	music.Parent = SoundService
	musicGroup = music

	local localPlayer = Players.LocalPlayer
	if localPlayer then
		localPlayer.CharacterAdded:Connect(function(char)
			task.spawn(bindCharacterAudio, char)
		end)
		if localPlayer.Character then
			task.spawn(bindCharacterAudio, localPlayer.Character)
		end
	end

	-- Quick [M] shortcut to toggle background music
	UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed then
			return
		end
		if input.KeyCode == Enum.KeyCode.M then
			AudioController.toggleMusic()
		end
	end)

	-- Start pleasant background music playlist
	task.defer(playNextMusicTrack)
end

return AudioController
