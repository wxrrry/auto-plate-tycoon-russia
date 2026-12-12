--!strict
local Players=game:GetService("Players")
local Core=game:GetService("StarterGui")
local Actions=game:GetService("ContextActionService")
local Input=game:GetService("UserInputService")
local art=require(script.Parent.Parent.ReferenceArt)
local K=require(script.Parent.DashboardKit)
local Theme=require(script.Parent.Parent.Theme)
local Notices=require(script.Parent.NotificationsView)
local me=Players.LocalPlayer

return function(hud:ScreenGui)
	local gui=Instance.new("ScreenGui")
	gui.Name="ServerBoard"
	gui.DisplayOrder=99
	gui.Enabled=false
	gui.ResetOnSpawn=false
	gui.ZIndexBehavior=Enum.ZIndexBehavior.Sibling
	gui.Parent=hud.Parent
	local shade=K.box(gui,0,0,1,1,K.base)
	shade.BackgroundTransparency=.36
	shade.Size=UDim2.fromScale(1,1)
	shade.Active=true
	local panel=K.surface(shade,0,0,744,474)
	panel.AnchorPoint=Vector2.new(.5,.5)
	panel.Position=UDim2.fromScale(.5,.5)
	local scale=Instance.new("UIScale",panel)
	local function close() gui.Enabled=false end
	local function toggle()
		if hud.Enabled and not Input:GetFocusedTextBox() then gui.Enabled=not gui.Enabled end
	end
	local launch=K.button(hud,0,0,166,44,"",K.base,toggle)
	launch.AnchorPoint=Vector2.new(1,0)
	launch.Position=UDim2.new(1,-12,0,9)
	local key=K.text(launch,6,0,154,44,"",K.ice,14,true)
	key.ZIndex=7
	local w,height=744,474
	local connections:{RBXScriptConnection}={}
	local function bind(signal:RBXScriptSignal,fn:any)
		table.insert(connections,signal:Connect(fn))
	end
	local trophy=art(panel,"trophy",13,10,40,43,3)
	local title=K.text(panel,60,10,384,44,"",K.white,21)
	local cross=K.button(panel,684,11,45,44,"X",Theme.Colors.Danger,close)
	local log=false
	local sort="BoardLevel"
	local small=false
	local headers=K.box(panel,14,66,716,42,K.base,8)
	local list=Instance.new("ScrollingFrame")
	list.BorderSizePixel=0
	list.BackgroundTransparency=1
	list.ScrollBarThickness=4
	list.ScrollBarImageColor3=K.line
	list.ScrollingDirection=Enum.ScrollingDirection.Y
	list.Parent=panel
	local function read(p:Player,field:string):number
		return tonumber(p:GetAttribute(field)) or 0
	end
	local caption:TextLabel
	local lastHeader=""
	local function refresh()
		local group=Players:GetPlayers()
		local online=#group.." / "..Players.MaxPlayers
		key.Text=(if Input.TouchEnabled then "" else "TAB    ").."ИГРОКИ   "..online
		if not gui.Enabled then return end
		caption.Text=if log then "Игроки" else "Журнал"
		local inner=w-36
		title.Text=if log then "ЖУРНАЛ СОБЫТИЙ" else "ИГРОКИ    "..online
		list:ClearAllChildren()

		headers.Visible=not log
		list.Position=UDim2.fromOffset(14,if log then 70 else 116)
		list.Size=UDim2.fromOffset(w-28,height-(if log then 84 else 130))
		if log then
			local records=Notices.history()
			if #records==0 then K.text(list,0,92,inner,48,"Здесь появятся уведомления",K.muted,18,true) end
			for i,e in records do
				local row=K.box(list,2,(i-1)*90+2,inner-4,82,K.base,9)
				local color=e.spec.accentColor:Lerp(K.white,.24)
				K.box(row,5,12,4,58,color,2)
				K.text(row,18,4,inner-126,20,e.spec.tag..(if e.count>1 then "  x"..e.count else ""),color,12)
				K.text(row,inner-100,4,90,20,e.time,K.muted,12,true)
				K.text(row,18,24,inner-36,22,e.spec.title,K.white,16)
				K.text(row,18,46,inner-36,32,e.spec.message,K.muted,14).TextWrapped=true
			end
			list.CanvasSize=UDim2.fromOffset(0,90*#records)
			return
		end
		local x=if small then 0 else 252
		local unit=if small then math.floor((inner-4)/3) else 148
		local keyName=sort.."/"..w
		if keyName~=lastHeader then
			lastHeader=keyName
			for _,node in headers:GetChildren() do if node:IsA("GuiObject") then node:Destroy() end end
			if not small then K.text(headers,16,0,218,44,"ИГРОК  /  БОКС",K.muted,13) end
			for i,field in {"BoardLevel","BoardCount","BoardCash"} do
				local label=({"Уровень","Номера","Баланс"})[i]
				K.button(headers,x+(i-1)*unit,0,unit-4,Theme.Layout.Touch,label,if sort==field then K.gold else K.raised,function()
					sort=field
					list.CanvasPosition=Vector2.zero
					refresh()
				end)
			end
		end
		table.sort(group,function(a,b)
			local aa,bb=read(a,sort),read(b,sort)
			return if aa==bb then a.UserId<b.UserId else aa>bb
		end)
		local step=if small then 142 else 108
		for i,p in group do
			local mine=p==me
			local row=K.box(list,2,(i-1)*step+2,inner-4,step-7,if mine then Color3.fromHex("214866") else K.base,9,if mine then K.ice else nil)
			K.text(row,3,7,32,44,tostring(i),if i<=3 then K.gold else K.muted,16,true)
			K.avatar(row,p.UserId,37,8,43)
			local space=if small then inner-98 else 160
			K.text(row,89,6,space,24,p.DisplayName..(if mine then "  (вы)" else ""),K.white,16)
			K.text(row,89,30,space,20,"@"..p.Name.."   /   Бокс "..tostring(p:GetAttribute("BoardGarage") or "-"),K.muted,12)
			local y=if small then 53 else 12
			local ready=p:GetAttribute("BoardLevel")~=nil
			K.text(row,x,y,unit,32,if ready then "УР. "..read(p,"BoardLevel") else "-",K.gold,16,true)
			K.text(row,x+unit,y,unit,32,if ready then tostring(read(p,"BoardCount")) else "-",K.ice,16,true)
			K.text(row,x+unit*2,y,unit,32,if ready then Theme.formatCurrency(read(p,"BoardCash")) else "-",K.mint,17,true)
			if not mine then
				K.button(row,8,step-56,inner-20,Theme.Layout.Touch,"Пригласить в обмен",Theme.Colors.Primary,function()
					local result=require(script.Parent.Parent.Parent.Controllers.LaptopApi).club("invite",p.Name)
					if result.ok then close() end
					Notices.showToast({tag="ОБМЕН",title=p.DisplayName,message=if result.ok then "Приглашение отправлено" else result.error or "Игрок недоступен",accentColor=K.gold,iconKey="club"})
				end)
			else
				K.button(row,8,step-56,inner-20,Theme.Layout.Touch,"Мой гараж",K.raised,function()
					close()
					require(script.Parent.Parent.Parent.Controllers.DriveController).show("Garage")
				end)
			end
		end
		list.CanvasSize=UDim2.fromOffset(0,step*#group)
	end
	local switch=K.button(panel,496,11,178,44,"",K.raised,function()
		log=not log
		list.CanvasPosition=Vector2.zero
		refresh()
	end)
	caption=K.text(switch,4,0,170,43,"Журнал",K.white,14,true)
	caption.Size=UDim2.new(1,-8,1,0)
	caption.ZIndex=7
	local unbind=Theme.bindViewportChanged(function(v:Vector2)
		small=v.X<768
		w=if small then math.min(v.X-16,560) else 744
		height=math.clamp(v.Y-80,200,474)
		panel.Size=UDim2.fromOffset(w,height)
		scale.Scale=1
		launch.Size=UDim2.fromOffset(if small then 122 else 166,44)
		key.Size=UDim2.new(1,-12,1,0)
		if trophy then trophy.Visible=not small end
		title.Position=UDim2.fromOffset(if small then 8 else 60,10)
		title.Size=UDim2.fromOffset(if small then w-170 else 384,44)
		cross.Position=UDim2.fromOffset(w-56,11)
		switch.Position=UDim2.fromOffset(w-(if small then 154 else 248),11)
		switch.Size=UDim2.fromOffset(if small then 90 else 178,44)
		headers.Size=UDim2.fromOffset(w-28,Theme.Layout.Touch)
		refresh()
	end)
	gui:GetPropertyChangedSignal("Enabled"):Connect(function()
		if gui.Enabled then Theme.enter(panel,UDim2.fromScale(.5,.5)) refresh() end
	end)
	hud:GetPropertyChangedSignal("Enabled"):Connect(function() if not hud.Enabled then close() end end)
	bind(Notices.changed,function() if gui.Enabled and log then refresh() end end)
	local pending=false
	local function schedule()
		if pending then return end
		pending=true
		task.delay(.2,function()
			pending=false
			if gui.Parent then refresh() end
		end)
	end
	local function watch(p:Player)
		for _,field in {"BoardLevel","BoardCount","BoardCash","BoardGarage"} do
			bind(p:GetAttributeChangedSignal(field),function() if gui.Enabled and not log then schedule() end end)
		end
		schedule()
	end
	bind(Players.PlayerAdded,watch)
	bind(Players.PlayerRemoving,schedule)
	hud.Destroying:Connect(function()
		unbind()
		for _,c in connections do c:Disconnect() end
		Actions:UnbindAction("ToggleServerBoard")
		gui:Destroy()
	end)
	for _,p in Players:GetPlayers() do watch(p) end
	task.spawn(function()
		for _=1,10 do
			if pcall(function() Core:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList,false) end) then break end
			task.wait(.5)
		end
	end)
	Actions:BindActionAtPriority("ToggleServerBoard",function(_,state)
		if Input:GetFocusedTextBox() or not hud.Enabled then return Enum.ContextActionResult.Pass end
		if state==Enum.UserInputState.Begin then toggle() end
		return Enum.ContextActionResult.Sink
	end,false,Enum.ContextActionPriority.High.Value+1,Enum.KeyCode.Tab)
end
