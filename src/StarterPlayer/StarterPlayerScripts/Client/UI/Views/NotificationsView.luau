--!strict
local Players=game:GetService("Players")
local Tween=game:GetService("TweenService")
local K=require(script.Parent.DashboardKit)
local Theme=require(script.Parent.Parent.Theme)
local art=require(script.Parent.Parent.ReferenceArt)

export type ToastSpec = {
	tag: string,
	title: string,
	message: string,
	accentColor: Color3,
	duration: number?,
	iconKey: string?,
	highlight: boolean?,
}

type Entry={spec:ToastSpec,count:number,time:string}
type Card={frame:Frame,entry:Entry,counter:TextLabel,meter:Frame,timer:Tween?,generation:number}
local N={}
local history:{Entry}={}
local cards:{Card}={}
local host:Frame
local limit=3
local icons:{[string]:string}={
	icon_roll_press="roll",icon_coin_rub="money",icon_autosell_tag="cart",icon_upgrade_wrench="tune",
	icon_auto_turbo="icon_auto_turbo",icon_garage_box="bag",icon_teleport="key",icon_lock="icon_lock",club="trophy",
}
local motion=TweenInfo.new(Theme.Motion.Standard,Theme.Motion.Ease,Theme.Motion.Direction)
local changed=Instance.new("BindableEvent")
N.changed=changed.Event
function N.history() return table.clone(history) end

local function arrange()
	for i,item in cards do
		Tween:Create(item.frame,motion,{Position=UDim2.fromOffset(0,(i-1)*106)}):Play()
	end
end

local function remove(item:Card)
	local index=table.find(cards,item)
	if not index then return end
	table.remove(cards,index)
	if item.timer then item.timer:Cancel() end
	Tween:Create(item.frame,motion,{Position=UDim2.fromOffset(405,item.frame.Position.Y.Offset)}):Play()
	task.delay(.23,function() item.frame:Destroy() end)
	arrange()
end

function N.mount()
	if host then return end
	local gui=Instance.new("ScreenGui")
	gui.ResetOnSpawn=false
	gui.DisplayOrder=94
	gui.Name="NotificationsGui"
	gui.ZIndexBehavior=Enum.ZIndexBehavior.Sibling
	host=K.box(gui,0,0,374,0,K.base)
	host.BackgroundTransparency=1
	host.AnchorPoint=Vector2.new(1,0)
	host.Position=UDim2.new(1,-14,0,64)
	local scale=Instance.new("UIScale",host)
	gui.Parent=Players.LocalPlayer:WaitForChild("PlayerGui")
	local unbind=Theme.bindViewportChanged(function(v:Vector2)
		scale.Scale=math.min(1.08,(v.X-20)/374,math.max(.77,v.Y/640))
		host.Position=if v.X<500 then UDim2.new(1,-10,0,54) else UDim2.new(1,-14,0,64)
		limit=if v.Y<395 then 1 elseif v.Y<570 or v.X<600 then 2 else 3
		while #cards>limit do remove(cards[#cards]) end
	end)
	gui.Destroying:Connect(unbind)
end

local function countdown(item:Card)
	item.generation+=1
	local stamp=item.generation
	local seconds=math.clamp(item.entry.spec.duration or 3.8,1,15)
	if item.timer then item.timer:Cancel() end
	item.meter.Size=UDim2.fromScale(1,1)
	local timer=Tween:Create(item.meter,TweenInfo.new(seconds,Enum.EasingStyle.Linear),{Size=UDim2.fromScale(0,1)})
	item.timer=timer
	timer:Play()
	task.delay(seconds,function() if item.generation==stamp then remove(item) end end)
end

local enabled=true
function N.setEnabled(value:boolean)
	enabled=value
	if not value then
		for _,item in table.clone(cards) do remove(item) end
	end
end
function N.isEnabled():boolean return enabled end
function N.showToast(spec:ToastSpec)
	N.mount()
	local time=os.date("%H:%M:%S") :: string
	for i,item in cards do
		local prior=item.entry.spec
		if prior.tag==spec.tag and prior.title==spec.title and prior.message==spec.message then
			item.entry.count+=1
			item.entry.time=time
			item.counter.Text="x"..item.entry.count
			table.remove(cards,i)
			table.insert(cards,1,item)
			local pos=table.find(history,item.entry)
			if pos then table.remove(history,pos) end
			table.insert(history,1,item.entry)
			countdown(item)
			arrange()
			changed:Fire()
			return
		end
	end
	local entry={spec=spec,count=1,time=time}
	table.insert(history,1,entry)
	if #history>30 then table.remove(history) end
	changed:Fire()
	if not enabled and spec.tag~="ГСК" and spec.tag~="ОШИБКА" and spec.tag~="ОБМЕН" and spec.tag~="КЛУБ" then return end
	local color=if spec.highlight then K.gold else spec.accentColor:Lerp(K.white,.4)
	local f=K.surface(host,405,0,374,96)
	f.Name="Notice_"..spec.tag
	if spec.highlight then Theme.stripes(f,245,5,3) end
	K.box(f,5,14,4,66,color,2)
	local tile=K.box(f,17,17,58,58,K.base:Lerp(color,.16),12,color)
	local id=if spec.tag=="УРОВЕНЬ" then "trophy" else icons[spec.iconKey or ""] or "bell"
	if not art(tile,id,4,5,50,48,3) then K.text(tile,4,5,50,48,"!",color,26,true) end
	K.text(f,86,6,154,17,spec.tag,color,12)
	local counter=K.text(f,294,6,40,17,"",K.gold,13,true)
	K.text(f,339,5,26,20,"X",K.muted,12,true)
	K.text(f,86,23,274,24,spec.title,K.white,18)
	local message=K.text(f,86,48,274,36,spec.message,K.muted,14)
	message.TextWrapped=true
	message.TextYAlignment=Enum.TextYAlignment.Top
	local track=K.box(f,18,88,338,3,K.raised,2)
	local item:Card={frame=f,entry=entry,counter=counter,meter=K.box(track,0,0,338,3,color,2),generation=0,timer=nil}
	local hit=Instance.new("TextButton")
	hit.Text=""
	hit.BackgroundTransparency=1
	hit.Size=UDim2.fromScale(1,1)
	hit.ZIndex=10
	hit.Parent=f
	hit.Activated:Connect(function() remove(item) end)
	table.insert(cards,1,item)
	if #cards>limit then remove(cards[#cards]) end
	countdown(item)
	arrange()
end
return N
