--!strict
local players=game:GetService("Players")
local me=players.LocalPlayer
local rs=game:GetService("ReplicatedStorage")
local quests=require(rs.Shared.Config.ClubQuests)
local api=require(script.Parent.LaptopApi)
local state=require(script.Parent.StateController)
local audio=require(script.Parent.AudioController)
local ui=script.Parent.Parent:WaitForChild("UI")
local theme=require(ui:WaitForChild("Theme") :: ModuleScript)
local art=require(ui:WaitForChild("ReferenceArt") :: ModuleScript)
local widgets=require(ui:WaitForChild("Components"):WaitForChild("UiWidgets") :: ModuleScript)
local plate=require(ui:WaitForChild("Components"):WaitForChild("GostPlateWidget") :: ModuleScript)
local c=theme.Colors
local gold=theme.Colors.AccentAmber
local green=theme.Club.Mint
local root=Instance.new("ScreenGui")
root.Name="GarageClub"
root.DisplayOrder=91
root.ResetOnSpawn=false
root.ZIndexBehavior=Enum.ZIndexBehavior.Sibling
root.Parent=me:WaitForChild("PlayerGui")
local function box(f:Instance,x:number,y:number,w:number,h:number,bg:Color3,edge:Color3?):Frame
 local a=Instance.new("Frame")
 a.Position=UDim2.fromOffset(x,y)
 a.Size=UDim2.fromOffset(w,h)
 a.BackgroundColor3=bg
 a.BorderSizePixel=0
 theme.addCorner(a,theme.Radii.Medium)
 if edge then theme.addStroke(a,edge,1.5,.1) end
 a.Parent=f
 return a
end
local function txt(f:Instance,x:number,y:number,w:number,h:number,s:string,col:Color3?,sz:number?)
 local a=Instance.new("TextLabel")
 a.BackgroundTransparency=1 a.Position=UDim2.fromOffset(x,y) a.Size=UDim2.fromOffset(w,h)
 a.Font=theme.Fonts.Bold a.TextColor3=col or c.TextPrimary a.Text=s
 a.TextScaled=true
 local max=Instance.new("UITextSizeConstraint")
 max.MaxTextSize=sz or 17 max.Parent=a
 a.Parent=f
 return a
end
local function button(f:Instance,x:number,y:number,w:number,h:number,s:string,bg:Color3?,fn:()->())
 local b=widgets.createButton({name="Action",text=s,size=UDim2.fromOffset(w,h),bgColor=bg or c.SurfaceElevated,
  borderColor=if bg==gold then gold else c.BorderLight,textColor=if bg==gold then c.TextDark else c.TextPrimary,textSize=15})
 b.button.Position=UDim2.fromOffset(x,y)
 b.button.Parent=f
 b.button.Activated:Connect(function() audio.cue("tab") fn() end)
 return b.button
end
local function list(f:Instance,y:number)
 local a=Instance.new("ScrollingFrame")
 a.Position=UDim2.fromOffset(8,y) a.Size=UDim2.new(1,-16,1,-y-8)
 a.ScrollingDirection=Enum.ScrollingDirection.Y a.ScrollBarImageColor3=gold
 a.ScrollBarThickness=5 a.BackgroundTransparency=1 a.BorderSizePixel=0
 a.CanvasSize=UDim2.fromOffset(0,0) a.AutomaticCanvasSize=Enum.AutomaticSize.Y a.Parent=f
 return a
end
local function head(f:Instance,id:number,x:number,y:number)
 local a=Instance.new("ImageLabel")
 a.Image="rbxthumb://type=AvatarHeadShot&id="..id.."&w=100&h=100"
 a.Position=UDim2.fromOffset(x,y) a.Size=UDim2.fromOffset(44,44) a.BackgroundColor3=c.Background
 theme.addCorner(a,theme.Radii.Small) a.Parent=f
end
local shade=box(root,0,0,0,0,Color3.new(),nil)
shade.Size=UDim2.fromScale(1,1) shade.BackgroundTransparency=.52 shade.Active=true shade.Visible=false
local window=box(shade,0,0,980,580,c.Background,c.BorderLight)
window.AnchorPoint=Vector2.new(.5,.5) window.Position=UDim2.fromScale(.5,.5)
local page=""
local width=960
local narrow=false
local size=theme.Layout
local touch=size.Touch
local gap=size.Gap
local K=require(ui.Views.DashboardKit)
local notices=require(ui.Views.NotificationsView)
local function notify(s:string)
 notices.showToast({tag="КЛУБ",title="Гаражный клуб",message=s,accentColor=gold,iconKey="club"})
end
local trade:any=nil
local function send(op:string,arg:any?):boolean
 local r=api.club(op,arg,if trade then trade.rev else nil)
 if not r.ok then notify(r.error or "Не удалось выполнить действие") end
 return r.ok
end
local show:(string)->()
local metric,scope=1,"Global"
local function board(f:ScrollingFrame)
 local cell=math.floor(width/3)
 for i,name in {"НОМЕРА","УРОВЕНЬ","БОГАТСТВО"} do
  local tab=button(f,2+(i-1)*cell,4,cell-4,size.Tab,name,if metric==i then gold else nil,function() metric=i show("Leaderboard") end)
  if not narrow then art(tab,({"bag","trophy","money"})[i],12,6,36,36,6) end
 end
 local half=math.floor(width/2)
 local filter=if narrow then half else 170
 for i,name in {"Global","Server"} do
  button(f,2+(i-1)*filter,60,filter-4,touch,if i==1 then "Весь мир" else "Сервер",if scope==name then c.Primary else nil,function() scope=name show("Leaderboard") end)
 end
 local desc=txt(f,if narrow then 0 else filter*2,if narrow then 106 else 60,if narrow then width else width-filter*2,if narrow then 32 else 44,"Загрузка рейтинга…",c.TextSecondary,15)
 local start=if narrow then 140 else 116
 local w=width-4
 local which=metric
 local where=scope
 task.spawn(function()
  local r=api.getLeaderboard(where,({"Collection","Level","Balance"})[which])
  if not f.Parent then return end
  if not r.ok then desc.Text="Рейтинг недоступен. Выбери вкладку ещё раз" return end
  desc.Text=if r.isFallback then "Доступны результаты сервера" else "ТОП-100   /   "..#r.entries.." игроков"
  local function line(y:number,name:string,id:number,rank:number?,value:number?,extra:string?,own:boolean)
   local edge=if own then c.PrimaryAccent else ({gold,theme.Club.Silver,theme.Club.Bronze})[rank or 0] or c.Border
   local bg=if own then c.InfoBg elseif rank and rank<=3 then c.Surface:Lerp(edge,.12) else c.Surface
   local row=box(f,2,y,w,58,bg,edge)
   if not narrow and rank and rank<=3 then art(row,"trophy",8,10,38,38,2) end
   local x=if narrow then 2 else 50
   txt(row,x,0,44,58,if rank then "#"..rank else "–",edge:Lerp(c.TextPrimary,.5),16)
   head(row,id,x+46,7)
   local amount=math.floor(w*.28)
   txt(row,x+98,5,w-amount-x-102,24,name,c.TextPrimary,16).TextXAlignment=Enum.TextXAlignment.Left
   txt(row,x+98,29,w-amount-x-102,24,extra or "",c.TextSecondary,13).TextXAlignment=Enum.TextXAlignment.Left
   txt(row,w-amount,0,amount-6,58,if not value then "–" elseif which==3 then theme.formatCurrency(value) else theme.formatNumber(value),green,20)
  end
  line(start,me.Name,me.UserId,r.myRank,r.myValue,"Ваше место",true)
  for i,rw in r.entries do line(start+i*66,rw.displayName,rw.userId,rw.rank,rw.value,rw.extraText,false) end
 end)
end

local function goals(f:ScrollingFrame,d:any)
 local w=width-4
 button(f,2,4,w,touch,"Ежедневные задания и сезон",c.Primary,function() show("") require(script.Parent.DriveController).show("Progress") end)
 local h=if narrow then 144 else 112
 for i,q in quests do
  local a=K.surface(f,2,56+(i-1)*(h+gap),w,h)
  local left=if narrow then 72 else math.floor(w*.24)
  art(a,({"roll","money","bag","rewards"})[i] or "gift",gap,gap,left-gap*2,if narrow then 60 else h-16,2)
  local count=if q.key=="collection" then #d.plates else d.stats[q.key] or 0
  local done=d.achievements["ClubQuest"..i]~=nil
  local span=if narrow then w-left-gap else math.floor(w*.44)
  txt(a,left,8,span,38,q.title,c.TextPrimary,19)
  txt(a,left,46,span,24,math.min(count,q.goal).." / "..q.goal,gold,15)
  local bar=box(a,left,73,span,8,c.Background)
  if count>0 then box(bar,0,0,span*math.min(1,count/q.goal),8,green) end
  local x=if narrow then gap else left+span+gap
  local y=if narrow then 90 else 32
  local bw=w-x-gap
  if done then txt(a,x,y,bw,touch,"ПОЛУЧЕНО",green)
  elseif count<q.goal then txt(a,x,y,bw,touch,"Награда   "..theme.formatCurrency(q.reward),gold,18)
  else button(a,x,y,bw,touch,"ЗАБРАТЬ  "..theme.formatCurrency(q.reward),c.Success,function()
   if send("quest",i) then notify("Награда получена") end
  end) end
 end
end

local private=false
local showOther=true
local watch:RBXScriptConnection?=nil
local function plateVisibility(node:Instance)
 if not (node:IsA("SurfaceGui") or node:IsA("BasePart") or node:IsA("ParticleEmitter") or node:IsA("PointLight")) then return end
 local plate=node:FindFirstAncestor("OwnerCarFrontPlate")
 if not plate or not plate.Parent or plate.Parent:GetAttribute("ShowcaseOwner")==me.UserId then return end
 if node:IsA("BasePart") then node.LocalTransparencyModifier=if showOther then 0 else 1
 elseif node:IsA("SurfaceGui") or node:IsA("ParticleEmitter") or node:IsA("PointLight") then node.Enabled=showOther end
end
local function togglePlates()
 showOther=not showOther
 if watch then watch:Disconnect() watch=nil end
 if not showOther then watch=workspace.DescendantAdded:Connect(plateVisibility) end
 for _,node in workspace:GetDescendants() do
  if node.Name=="OwnerCarFrontPlate" then for _,part in node:GetDescendants() do plateVisibility(part) end end
 end
end
local function settings(f:ScrollingFrame)
 local lighting=game:GetService("Lighting")
 local hud=me.PlayerGui:FindFirstChild("HudGui")
 local tiles=hud and hud:FindFirstChild("LeftTileDock")
 local options:{
  {name:string,group:string,icon:string,on:boolean,change:()->()}
 }={
  {name="Фоновая музыка",group="ЗВУК",icon="bell",on=audio.isMusicEnabled(),change=audio.toggleMusic},
  {name="Звуки игры",group="ЗВУК",icon="dice",on=audio.effectsOn(),change=audio.toggleEffects},
  {name="Уведомления",group="ЖУРНАЛ",icon="bell",on=notices.isEnabled(),change=function() notices.setEnabled(not notices.isEnabled()) end},
  {name="Номера других игроков",group="ГРАФИКА",icon="number",on=showOther,change=togglePlates},
  {name="Тени в гараже",group="ГРАФИКА",icon="garage",on=lighting.GlobalShadows,change=function() lighting.GlobalShadows=not lighting.GlobalShadows end},
  {name="Боковое меню",group="ИНТЕРФЕЙС",icon="settings",on=tiles~=nil and not tiles:GetAttribute("Hidden"),change=function()
   if tiles and tiles:IsA("GuiObject") then
    tiles.Visible=tiles:GetAttribute("Hidden")==true
    tiles:SetAttribute("Hidden",not tiles.Visible)
   end
  end},
  {name="Запросы на обмен",group="ПРИВАТНОСТЬ",icon="swap",on=not private,change=function() if send("privacy",not private) then private=not private end end},
 }
 local w=width-4
 local rowWidth=if narrow then w else math.floor(w*.64)
 local step=if narrow then 76 else 74
 local switch=if narrow then 70 else 112
 for i,opt in options do
  local a=K.surface(f,2,4+(i-1)*step,rowWidth,step-gap)
  art(a,opt.icon,8,12,44,44,2)
  local slider=i<=2
  local span=if slider then rowWidth-72 else rowWidth-switch-78
  if slider then
   local music=i==1
   local label=txt(a,60,2,span,20,opt.name,gold,14)
   local track=Instance.new("TextButton")
   track.Name=opt.name
   track.Position=UDim2.fromOffset(60,22)
   track.Size=UDim2.fromOffset(span,touch)
   track.Text=opt.name
   track.TextTransparency=1
   track.BackgroundTransparency=1
   track.Parent=a
   local rail=box(track,0,16,span,12,c.Background,c.Border)
   local fill=box(rail,0,0,span,12,c.PrimaryAccent)
   local knob=box(rail,0,-5,22,22,c.TextPrimary)
   local function display(value:number)
    label.Text=opt.name.."    "..math.round(value*100).."%"
    fill.Size=UDim2.fromScale(value,1)
    knob.Position=UDim2.fromOffset((span-22)*value,-5)
   end
   display(audio.volume(music))
   local drag:InputObject?=nil
   local function change(input:InputObject)
    local value=math.clamp((input.Position.X-track.AbsolutePosition.X-11)/(span-22),0,1)
    audio.setVolume(music,value)
    display(value)
   end
   track.InputBegan:Connect(function(input)
    if input.UserInputType==Enum.UserInputType.MouseButton1 or input.UserInputType==Enum.UserInputType.Touch then drag=input change(input) end
   end)
   local input=game:GetService("UserInputService")
   local moving=input.InputChanged:Connect(function(v)
    if drag and (v==drag or (drag.UserInputType==Enum.UserInputType.MouseButton1 and v.UserInputType==Enum.UserInputType.MouseMovement)) then change(v) end
   end)
   local ended=input.InputEnded:Connect(function(v) if drag==v then drag=nil end end)
   track.Destroying:Once(function() moving:Disconnect() ended:Disconnect() end)
   continue
  end
  txt(a,60,8,span,19,opt.group,gold,12).TextXAlignment=Enum.TextXAlignment.Left
  txt(a,60,26,span,34,opt.name,c.TextPrimary,18).TextXAlignment=Enum.TextXAlignment.Left
  button(a,rowWidth-switch-gap,math.floor((step-gap-touch)/2),switch,touch,if opt.on then "ВКЛ." else "ВЫКЛ.",if opt.on then c.Success else c.Danger,function()
   opt.change()
   if page=="Settings" then show(page) end
  end)
 end
 if not narrow then
  local info=K.surface(f,rowWidth+14,4,w-rowWidth-12,#options*step-gap)
  local span=w-rowWidth-12
  theme.stripes(info,16,16,3)
  txt(info,57,10,span-65,36,"МОЙ ГАРАЖ",gold,20)
  art(info,"sedan",8,70,span-16,146,3)
  txt(info,10,230,span-20,44,me.DisplayName,c.TextPrimary,22)
  txt(info,10,282,span-20,38,"Гаражный клуб   /   Россия",c.TextSecondary,14)
  txt(info,10,335,span-20,50,"Изменения применяются сразу",green,14)
 end
 local half=math.floor(w/2)
 button(f,2,#options*step+8,half-4,size.Tab,"ОБМЕН",c.Primary,function() show("Trade") end)
 button(f,half+6,#options*step+8,half-4,size.Tab,"ГОТОВО",c.Success,function() show("") end)
end
local function tradeView(f:ScrollingFrame,d:any)
 local session=trade
 local w=width-4
 local half=math.floor(w/2)
 if not session then
  button(f,2,4,half-4,touch,"Назад",nil,function() show("Settings") end)
  button(f,half+6,4,half-4,touch,"Обновить",c.Primary,function() show("Trade") end)
  txt(f,2,56,w,40,"Выбери партнёра на этом сервере",gold,19)
  local n=0
  for _,p in players:GetPlayers() do
   if p==me then continue end
   local row=box(f,2,n*74+100,w,64,c.Surface,c.Border)
   n+=1
   head(row,p.UserId,8,10)
   txt(row,56,8,w-185,48,p.Name)
   button(row,w-124,10,116,touch,"Пригласить",c.Primary,function()
    if send("invite",p.Name) then notify("Запрос отправлен") end
   end)
  end
  if n==0 then
   art(f,"swap",half-60,114,120,120,4)
   txt(f,2,248,w,44,"Второй игрок пока не подключился",c.TextSecondary,19)
  end
  return
 end
 local function drawPlate(parent:Instance,v:any,bw:number)
  local pw=math.min(164,bw-10)
  local h=plate.create({width=pw,height=math.round(pw*.29),letters=v.letters,digits=v.digits,region=v.region,rarity=v.rarity,showFooter=false,showStarBadge=false,zIndex=7})
  h.root.AnchorPoint=Vector2.new(.5,.5)
  h.root.Position=UDim2.fromScale(.5,.5)
  h.root.Parent=parent
  theme.addCorner(parent :: GuiObject,theme.Radii.Medium)
  theme.addStroke(parent :: GuiObject,theme.getRarityColor(v.rarity),2,0)
 end
 local function pick()
  local modal=box(window,8,62,width+2,0,c.Background,c.BorderLight)
  modal.Size=UDim2.new(1,-16,1,-70)
  modal.Active=true modal.ZIndex=10
  button(modal,6,6,w-6,touch,"Назад к обмену",nil,function() modal:Destroy() end)
  local area=list(modal,56)
  local cols=math.max(1,math.floor((w-16)/180))
  local cell=math.floor((w-16)/cols)
  local n=0
  for _,v in d.plates do
   local mounted=false
   for _,id in d.drive.mounts do if id==v.id then mounted=true break end end
   if mounted or v.locked or v.placement or v.paid or v.bound then continue end
   local b=button(area,3+n%cols*cell,4+math.floor(n/cols)*76,cell-gap,68,"",nil,function() send("item",v.id) end)
   drawPlate(b,v,cell-gap) n+=1
  end
  if n==0 then txt(area,0,50,w-18,52,"Для обмена нужен свободный номер без замка",gold) end
 end
 local sideWidth=if narrow then w else half-42
 for i,a in {session.mine,session.theirs} do
  local mine=i==1
  local x=if mine or narrow then 2 else w-sideWidth+2
  local y=if narrow and not mine then 368 else 4
  local side=box(f,x,y,sideWidth,354,c.Surface,if a.ready then green else c.BorderLight)
  head(side,if mine then me.UserId else session.uid,10,9)
  txt(side,61,9,sideWidth-70,44,if mine then "ВАШЕ ПРЕДЛОЖЕНИЕ" else session.partner)
  local cell=math.floor((sideWidth-16)/2)
  for j=1,4 do
   local v=a.items[j]
   local b=button(side,12+(j-1)%2*cell,68+math.floor((j-1)/2)*82,cell-gap,71,if v then "" elseif mine then "+ Номер" else "Пусто",nil,function()
    if not mine then return end
    if v then send("item",v.id) else pick() end
   end)
   if v then drawPlate(b,v,cell-gap) end
  end
  if mine then
   local amt=Instance.new("TextBox")
   amt.Position=UDim2.fromOffset(12,236) amt.Size=UDim2.fromOffset(sideWidth-138,touch)
   amt.BackgroundColor3=c.Background amt.TextColor3=green amt.Font=theme.Fonts.Bold amt.TextSize=theme.Type.Heading
   amt.Text=tostring(a.cash) amt.PlaceholderText="Сумма" amt.Parent=side
   theme.addCorner(amt,theme.Radii.Small)
   button(side,sideWidth-118,236,106,touch,"Внести",c.Primary,function() send("money",tonumber(amt.Text)) end)
   button(side,12,292,sideWidth-24,size.Tab,if a.ready then "ГОТОВ / изменить" else "ГОТОВ",if a.ready then c.Success else gold,function() send("ready") end)
  else
   txt(side,12,234,sideWidth-24,45,theme.formatCurrency(a.cash),green,20)
   txt(side,12,291,sideWidth-24,48,if a.confirmed then "ПОДТВЕРЖДЕНО" elseif a.ready then "ГОТОВ" else "Выбирает номера…",if a.ready then green else c.TextSecondary,20)
  end
 end
 if not narrow then art(f,"swap",half-34,136,68,76,3) end
 local y=if narrow then 728 else 364
 txt(f,2,y,w,42,table.concat(session.log,"\n"),c.TextSecondary,15)
 local cell=math.floor(w/3)
 for i,t in {"Ещё номер","Ещё денег","Согласен"} do
  button(f,2+(i-1)*cell,y+46,cell-4,touch,t,nil,function() send("phrase",i) end)
 end
 local ready=session.mine.ready and session.theirs.ready and not session.mine.confirmed
 button(f,2,y+98,math.floor(w*.32)-4,size.Tab,"ОТМЕНА",c.Danger,function() send("cancel") end)
 button(f,math.floor(w*.32)+6,y+98,math.floor(w*.68)-4,size.Tab,
  if session.mine.confirmed then "ЖДЁМ ПАРТНЁРА" elseif ready then "ПОДТВЕРДИТЬ ОБМЕН" else "ЖДЁМ ГОТОВНОСТИ",
  if ready then c.Primary else c.SurfaceElevated,function() if ready then send("confirm") end end).Interactable=ready
end

local titles:{[string]:string}={Leaderboard="ТОП ИГРОКОВ",Quests="КВЕСТЫ И НАГРАДЫ",Trade="ОБМЕН",Settings="НАСТРОЙКИ ИГРЫ"}
local symbols:{[string]:string}={Leaderboard="trophy",Quests="gift",Trade="swap",Settings="settings"}
local content:ScrollingFrame?=nil
show=function(id:string)
 if id=="" and trade then send("cancel") return end
 local same=page==id
 local position=if same and content then content.CanvasPosition else Vector2.zero
 page=id
 for _,o in window:GetChildren() do if o:IsA("GuiObject") then o:Destroy() end end
 content=nil
 shade.Visible=page~=""
 if not shade.Visible then return end
 local d=state.getSnapshot()
 if not d then shade.Visible=false return end
 local vp=shade.AbsoluteSize
 local outer=math.min(980,math.max(296,vp.X-16))
 width=outer-24
 narrow=width<690
 window.Size=UDim2.fromOffset(outer,math.min(600,math.max(180,vp.Y-16)))
 if not same then theme.enter(window,UDim2.fromScale(.5,.5)) end
 local title=box(window,2,2,outer-4,54,c.Surface,c.Border)
 art(title,symbols[id],8,5,44,44,2)
 txt(title,60,6,if narrow then outer-124 else 315,42,titles[id],c.TextPrimary,21).TextXAlignment=Enum.TextXAlignment.Left
 if not narrow then
  txt(title,outer-368,6,180,42,theme.formatCurrency(d.balance),green,19)
  txt(title,outer-188,6,110,42,"LVL "..d.level,gold,17)
 end
 button(title,outer-56,5,touch,touch,"X",c.Danger,function() show("") end)
 local body=list(window,62)
 content=body
 if page=="Leaderboard" then board(body)
 elseif page=="Quests" then goals(body,d)
 elseif page=="Settings" then settings(body)
 else tradeView(body,d) end
 body.CanvasPosition=position
end
local version=0
shade:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
 version+=1
 local key=version
 task.delay(theme.Motion.Fast,function()
  if key==version and page~="" and root.Parent then show(page) end
 end)
end)
local prompt:Frame?=nil
local event=rs:WaitForChild("Remotes"):WaitForChild("Events"):WaitForChild("ClubUpdate") :: RemoteEvent
event.OnClientEvent:Connect(function(kind:string,value:any)
 if prompt then prompt:Destroy() prompt=nil end
 if kind=="Trade" then trade=value show("Trade")
 elseif kind=="Closed" then trade=nil show("") notify(value)
 elseif kind=="Invite" then
  local p=box(root,0,10,320,109,c.Background,gold)
  p.AnchorPoint=Vector2.new(.5,0) p.Position=UDim2.new(.5,0,0,12) p.ZIndex=6 prompt=p
  txt(p,8,6,304,42,value.." предлагает обмен",gold)
  button(p,9,54,146,44,"Принять",c.Success,function() p:Destroy() send("join",value) end)
  button(p,165,54,146,44,"Отмена",c.Danger,function() p:Destroy() send("decline") end)
 end
end)
state.onStateChanged(function() if page=="Quests" then show(page) end end)
return {show=show}
