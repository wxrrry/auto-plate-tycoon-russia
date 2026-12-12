--!strict
--[[
	MainMenuController: Orchestrates the animated Main Menu on client entry.
	Hides gameplay HUD, freezes character movement, locks the camera to the local
	3D garage stage where the player's avatar holds the legendary "А 777 АА 77"
	plate, drives smooth idle/parallax animations, and runs a cinematic camera
	transition onto the live map when "НАЧАТЬ ИГРУ" is pressed.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local ClientRoot = script.Parent.Parent
local UIFolder = ClientRoot:WaitForChild("UI", 10) :: Folder
local ViewsFolder = UIFolder:WaitForChild("Views", 10) :: Folder
local MainMenuFolder = UIFolder:WaitForChild("MainMenu", 10) :: Folder

local HudView = require(ViewsFolder:WaitForChild("HudView", 10) :: ModuleScript)
local MainMenuStage = require(MainMenuFolder:WaitForChild("MainMenuStage", 10) :: ModuleScript)
local MainMenuView = require(MainMenuFolder:WaitForChild("MainMenuView", 10) :: ModuleScript)

local RENDER_BIND_NAME = "AutoPlateMainMenuCamera"
local MENU_FOV = 50
local DEFAULT_FOV = 70
local DOLLY_DURATION = 0.82
local CURTAIN_IN_DELAY = 0.50
local CURTAIN_IN_DURATION = 0.34
local MAP_SWOOP_DURATION = 0.90

local MainMenuController = {}

local initialized = false

local function getCamera(): Camera
	local cam = Workspace.CurrentCamera
	while not cam do
		Workspace:GetPropertyChangedSignal("CurrentCamera"):Wait()
		cam = Workspace.CurrentCamera
	end
	return cam
end

--- Initializes and displays the animated Main Menu on join.
function MainMenuController.init()
	if initialized then
		return
	end
	initialized = true

	local localPlayer = Players.LocalPlayer
	if not localPlayer then
		return
	end

	-- Hide gameplay HUD while the Main Menu is open
	HudView.setVisible(false)

	local camera = getCamera()
	local savedFov = if camera.FieldOfView > 0 then camera.FieldOfView else DEFAULT_FOV

	-- Track & freeze local character movement until the player enters the map
	local menuActive = true
	local savedWalkSpeed = 16
	local savedJumpPower = 50
	local savedJumpHeight = 7.2
	local hasSavedMovement = false

	local function freezeCharacter(character: Model?)
		if not menuActive or not character then
			return
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if not humanoid then
			humanoid = character:WaitForChild("Humanoid", 5) :: Humanoid?
		end
		if not humanoid or not menuActive then
			return
		end
		if not hasSavedMovement then
			if humanoid.WalkSpeed > 0 then
				savedWalkSpeed = humanoid.WalkSpeed
			end
			if humanoid.JumpPower > 0 then
				savedJumpPower = humanoid.JumpPower
			end
			if humanoid.JumpHeight > 0 then
				savedJumpHeight = humanoid.JumpHeight
			end
			hasSavedMovement = true
		end
		humanoid.WalkSpeed = 0
		humanoid.JumpPower = 0
		humanoid.JumpHeight = 0
	end

	local function restoreCharacterMovement()
		local character = localPlayer.Character
		if not character then
			return
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.WalkSpeed = savedWalkSpeed
			humanoid.JumpPower = savedJumpPower
			humanoid.JumpHeight = savedJumpHeight
		end
	end

	local charAddedConn = localPlayer.CharacterAdded:Connect(function(char)
		task.defer(freezeCharacter, char)
	end)
	task.spawn(freezeCharacter, localPlayer.Character)

	-- Build 3D garage stage & UI overlay
	local stage = MainMenuStage.create()
	local transitioning = false
	local transitionStartTime = 0
	local startTime = os.clock()
	local smoothMouseX = 0
	local smoothMouseY = 0

	local view: MainMenuView.MenuViewHandle
	local inputConn: RBXScriptConnection? = nil

	local function startTransition(destination:string?)
		if transitioning then
			return
		end
		transitioning = true
		transitionStartTime = os.clock()

		if inputConn then
			inputConn:Disconnect()
			inputConn = nil
		end

		view.setButtonBusy(true)
		view.playExit()

		task.spawn(function()
			-- Let the hero raise the А777АА 77 plate & camera dolly in
			task.wait(CURTAIN_IN_DELAY)
			local fadeInTween = view.tweenCurtain(0, CURTAIN_IN_DURATION)
			fadeInTween.Completed:Wait()

			-- Clean up menu 3D stage & switch to aerial reveal over the player on the map
			pcall(function()
				RunService:UnbindFromRenderStep(RENDER_BIND_NAME)
			end)
			stage.destroy()

			menuActive = false
			charAddedConn:Disconnect()
			restoreCharacterMovement()

			local character = localPlayer.Character or localPlayer.CharacterAdded:Wait()
			local hrp = character:WaitForChild("HumanoidRootPart", 8) :: BasePart?
			local humanoid = character:WaitForChild("Humanoid", 8) :: Humanoid?

			local cam = getCamera()

			if hrp and humanoid then
				cam.CameraType = Enum.CameraType.Scriptable
				local focusPos = hrp.Position + Vector3.new(0, 2.2, 0)
				local backDir = -hrp.CFrame.LookVector
				local startPos = hrp.Position + backDir * 24 + Vector3.new(8, 20, 0)
				local endPos = hrp.Position + backDir * 11.5 + Vector3.new(0, 4.6, 0)

				cam.CFrame = CFrame.lookAt(startPos, focusPos)
				cam.FieldOfView = MENU_FOV

				-- Lift curtain as camera swoops down smoothly onto the map
				view.tweenCurtain(1, 0.42)

				local swoopStart = os.clock()
				while true do
					local dtAlpha = math.clamp((os.clock() - swoopStart) / MAP_SWOOP_DURATION, 0, 1)
					local eased = 1 - math.pow(1 - dtAlpha, 3)

					local liveFocus = hrp.Position + Vector3.new(0, 2.2, 0)
					local liveBack = -hrp.CFrame.LookVector
					local liveStart = hrp.Position + liveBack * 24 + Vector3.new(8, 20, 0)
					local liveEnd = hrp.Position + liveBack * 11.5 + Vector3.new(0, 4.6, 0)

					cam.CFrame = CFrame.lookAt(liveStart:Lerp(liveEnd, eased), liveFocus)
					cam.FieldOfView = MENU_FOV + (savedFov - MENU_FOV) * eased

					if dtAlpha >= 1 then
						break
					end
					RunService.RenderStepped:Wait()
				end

				cam.CameraSubject = humanoid
				cam.CameraType = Enum.CameraType.Custom
				cam.FieldOfView = savedFov
			else
				cam.CameraType = Enum.CameraType.Custom
				cam.FieldOfView = savedFov
				view.tweenCurtain(1, 0.35).Completed:Wait()
			end

			-- Show gameplay HUD and dispose Main Menu GUI
			HudView.setVisible(true)
			view.destroy()
			local drive=require(script.Parent.DriveController)
			if destination then drive.show(destination) else drive.welcome() end
		end)
	end

	view = MainMenuView.mount(startTransition)

	-- Allow Enter or Space to start the game
	inputConn = UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed or transitioning then
			return
		end
		if input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.Space then
			startTransition()
		end
	end)

	-- Lock camera to the garage stage and animate avatar + plate + subtle parallax
	RunService:BindToRenderStep(RENDER_BIND_NAME, Enum.RenderPriority.Camera.Value + 1, function(dt: number)
		local cam = Workspace.CurrentCamera
		if not cam then
			return
		end

		local now = os.clock()
		local elapsed = now - startTime
		local transitionAlpha = 0
		if transitioning then
			transitionAlpha = math.clamp((now - transitionStartTime) / DOLLY_DURATION, 0, 1)
		end

		local vp = cam.ViewportSize
		local targetMouseX = 0
		local targetMouseY = 0
		if vp.X > 0 and vp.Y > 0 then
			local m = UserInputService:GetMouseLocation()
			targetMouseX = math.clamp((m.X / vp.X) * 2 - 1, -1, 1)
			targetMouseY = math.clamp((m.Y / vp.Y) * 2 - 1, -1, 1)
		end

		local lerpFactor = math.clamp(dt * 4.5, 0, 1)
		smoothMouseX += (targetMouseX - smoothMouseX) * lerpFactor
		smoothMouseY += (targetMouseY - smoothMouseY) * lerpFactor

		stage.update(elapsed, transitionAlpha, smoothMouseX, smoothMouseY)

		cam.CameraType = Enum.CameraType.Scriptable
		cam.FieldOfView = MENU_FOV - transitionAlpha * 6
		cam.CFrame = stage.getCameraCFrame(elapsed, smoothMouseX, smoothMouseY, transitionAlpha)
	end)

	-- Play staggered entrance animation & lift opening curtain
	task.defer(function()
		view.playEntrance()
	end)
end

return MainMenuController
