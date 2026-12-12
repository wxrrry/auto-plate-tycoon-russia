--!strict
local Players=game:GetService("Players")
local TweenService=game:GetService("TweenService")
local ui=script.Parent.Parent
local K=require(ui.Views.DashboardKit)
local Theme=require(ui.Theme)
local art=require(ui.ReferenceArt)
local audio=require(ui.Parent.Controllers.AudioController)
export type MenuViewHandle = {
	screenGui: ScreenGui,
	playEntrance: () -> (),
	playExit: () -> (),
	tweenCurtain: (targetTransparency: number, duration: number) -> Tween,
	setButtonBusy: (busy: boolean) -> (),
	destroy: () -> (),
}

local MainMenuView = {}


function MainMenuView.mount(onPlayClicked:(string?)->()):MenuViewHandle
	local me=Players.LocalPlayer
	local playerGui=me:WaitForChild("PlayerGui")
	local old=playerGui:FindFirstChild("MainMenuGui")
	if old then old:Destroy() end
	local gui=Instance.new("ScreenGui")
	gui.Name="MainMenuGui"
	gui.DisplayOrder=100
	gui.IgnoreGuiInset=true
	gui.ResetOnSpawn=false
	gui.ZIndexBehavior=Enum.ZIndexBehavior.Sibling
	local ink=Theme.Club.Ink
	local amber=K.gold
	local cyan=Theme.Club.Glow
	local veil=K.box(gui,0,0,1,1,ink)
	veil.Size=UDim2.fromScale(1,1)
	local gradient=Instance.new("UIGradient",veil)
	gradient.Transparency=NumberSequence.new({
		NumberSequenceKeypoint.new(0,.01),NumberSequenceKeypoint.new(.24,.18),
		NumberSequenceKeypoint.new(.55,.95),NumberSequenceKeypoint.new(.82,1),NumberSequenceKeypoint.new(1,.28)})
	local panel=K.box(gui,0,0,476,468,ink)
	panel.Name="Title"
	panel.BackgroundTransparency=1
	panel.ZIndex=4
	local scale=Instance.new("UIScale",panel)
	local brand=K.box(panel,0,0,476,232,ink)
	brand.BackgroundTransparency=1
	brand.Rotation=-4
	local function stripe(host:Instance,x:number,y:number,w:number,h:number,c:Color3)
		local line=K.box(host,x,y,w,h,c,1)
		line.Rotation=-19
		return line
	end
	for i,c in {K.white,Color3.fromHex("378CFF"),Color3.fromHex("FF464C")} do stripe(brand,16*i,6,11,20,c) end
	K.text(brand,76,2,365,27,"ГСК-ТЮНИНГ    /    РОССИЯ",cyan,16)
	local function headline(y:number,w:number,word:string,top:Color3,bottom:Color3)
		for _,depth in {7,0} do
			local t=K.text(brand,depth,y+depth,w,108,word,if depth==0 then K.white else ink,103)
			t.Font=Enum.Font.GothamBlack
			t.TextStrokeColor3=ink
			t.TextStrokeTransparency=.12
			if depth==0 then
				local g=Instance.new("UIGradient",t)
				g.Color=ColorSequence.new(top,bottom)
				g.Rotation=90
			end
		end
	end
	headline(20,318,"АВТО",K.white,Color3.fromHex("BDDFFF"))
	headline(106,470,"НОМЕРА",Color3.fromHex("FFF693"),Color3.fromHex("FF890D"))
	for i=1,3 do stripe(brand,326+i*26,53,14,54,if i==3 then amber else cyan).BackgroundTransparency=(3-i)*.25 end
	K.box(brand,7,213,440,4,amber,2)
	K.text(panel,8,238,445,29,"Собирай номера. Прокачивай гараж.",K.white,18)
	local play=K.button(panel,6,284,360,76,"",Theme.Colors.Success,function() onPlayClicked(nil) end)
	play.Name="Play"
	Theme.addCorner(play,Theme.Radii.Large)
	local rim=Theme.addStroke(play,K.mint,Theme.Layout.Stroke,.25)
	local pulse=TweenService:Create(rim,TweenInfo.new(Theme.Motion.Pulse,Theme.Motion.Ease,Theme.Motion.Direction,-1,true),{Transparency=.86})
	pulse:Play()
	local playText=K.text(play,23,0,270,76,"ИГРАТЬ",K.white,33,true)
	playText.ZIndex=6
	for i=0,1 do
		for _,dir in {-1,1} do
			local slash=K.box(play,291+i*17,35+dir*7,23,6,K.white,2)
			slash.Rotation=-dir*45
			slash.ZIndex=6
		end
	end
	local music:TextButton
	local function refreshMusic()
		local on=audio.isMusicEnabled()
		music.BackgroundTransparency=1
		local mute=music:FindFirstChild("Muted") :: Frame
		mute.Visible=not on
	end
	music=K.button(panel,379,284,76,76,"",K.raised,function()
		audio.toggleMusic()
		refreshMusic()
	end)
	music.Name="Music"
	art(music,"bell",18,6,40,40,5)
	K.text(music,2,48,72,20,"ЗВУК",K.white,Theme.Type.Body,true).ZIndex=5
	local slash=K.box(music,14,26,48,4,Color3.fromHex("FF6060"),2)
	slash.Name="Muted"
	slash.Rotation=-45
	slash.ZIndex=7
	refreshMusic()
	local destinations={}
	for i,item in {{"Garage","ГАРАЖ","garage"},{"Inventory","НОМЕРА","number"},{"Store","МАГАЗИН","cart"},{"Progress","СЕЗОН","pass"}} do
		local tile=K.button(panel,6+(i-1)*114,372,106,74,"",K.base,function() onPlayClicked(item[1]) end)
		tile.Name=item[1]
		art(tile,item[3],28,3,50,45,6)
		K.text(tile,3,48,100,20,item[2],K.white,14,true).ZIndex=6
		table.insert(destinations,tile)
	end
	local hint=K.text(panel,12,448,444,20,"ENTER   /   ПРОБЕЛ",K.muted,12,true)
	hint.Visible=not game:GetService("UserInputService").TouchEnabled
	local curtain=K.box(gui,0,0,1,1,ink)
	curtain.Size=UDim2.fromScale(1,1)
	curtain.ZIndex=20
	gui.Parent=playerGui
	local function fade(target:number,duration:number)
		local t=TweenService:Create(curtain,TweenInfo.new(duration,Enum.EasingStyle.Quad),{BackgroundTransparency=target})
		t:Play()
		return t
	end
	local target=UDim2.fromScale(.07,.5)
	local entered=false
	local exiting=false
	local move:Tween?=nil
	local function slide(to:UDim2,duration:number)
		if move then move:Cancel() end
		local t=TweenService:Create(panel,TweenInfo.new(duration,Enum.EasingStyle.Quart,Enum.EasingDirection.Out),{Position=to})
		move=t
		t:Play()
	end
	local unbind=Theme.bindViewportChanged(function(v:Vector2)
		if exiting then return end
		local portrait=v.X/v.Y<1.1
		gradient.Rotation=if portrait then -90 else 0
		panel.AnchorPoint=if portrait then Vector2.new(.5,1) else Vector2.new(0,.5)
		target=if portrait then UDim2.new(.5,0,1,-18) else UDim2.fromScale(.067,.51)
		scale.Scale=if portrait then math.min(v.X/525,math.max(.6,v.Y/920)) else math.max(.6,math.min(v.X/1080,(v.Y-32)/485,1.58))
		if move then move:Cancel() end
		panel.Position=if entered then target else target+UDim2.fromOffset(-88,26)
	end)
	local musicKey=game:GetService("UserInputService").InputBegan:Connect(function(key)
		if key.KeyCode==Enum.KeyCode.M then task.defer(function() if gui.Parent then refreshMusic() end end) end
	end)
	return {
		screenGui=gui,
		playEntrance=function()
			if exiting then return end
			entered=true
			fade(1,.55)
			slide(target,.86)
		end,
		playExit=function()
			exiting=true
			audio.cue("upgrade")
			slide(target-UDim2.fromOffset(690*scale.Scale,0),.48)
		end,
		setButtonBusy=function(busy:boolean)
			play.Interactable=not busy
			music.Interactable=not busy
			for _,v in destinations do v.Interactable=not busy end
			playText.Text=if busy then "ВХОД В КЛУБ" else "ИГРАТЬ"
		end,
		tweenCurtain=fade,
		destroy=function()
			unbind()
			musicKey:Disconnect()
			pulse:Cancel()
			if move then move:Cancel() end
			gui:Destroy()
		end,
	}
end
return MainMenuView
