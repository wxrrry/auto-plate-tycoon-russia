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
local gold=Color3.fromRGB(255,208,99)
local green=Color3.fromRGB(132,232,146)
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
local function list(f:Instance,y:number,h:number)
 local a=Instance.new("ScrollingFrame")
 a.Position=UDim2.fromOffset(14,y) a.Size=UDim2.fromOffset(952,h)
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
local scale=Instance.new("UIScale") scale.Parent=window
local function resize()
 scale.Scale=math.clamp(math.min((shade.AbsoluteSize.X-18)/980,(shade.AbsoluteSize.Y-20)/580),.25,1.2)
end
shade:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
local page=""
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
local function board(f:Frame)
 for i,name in {"ПО НОМЕРАМ","ПО УРОВНЮ","БОГАТЕЙШИЕ"} do
  local tab=button(f,16+(i-1)*318,68,310,48,name,if metric==i then gold else nil,function() metric=i show("Leaderboard") end)
  art(tab,32+i,20,7,30,34,6)
 end
 for i,name in {"Global","Server"} do
  button(f,16+(i-1)*178,127,168,42,if i==1 then "Весь мир" else "Сервер",if scope==name then c.Primary else nil,function() scope=name show("Leaderboard") end)
 end
 local desc=txt(f,400,128,560,40,"Загрузка рейтинга…",c.TextSecondary)
 local area=list(f,184,314)
 task.spawn(function()
  local r=api.getLeaderboard(scope,({"Collection","Level","Balance"})[metric])
  if not area.Parent then return end
  if not r.ok then desc.Text="Рейтинг недоступен. Выбери вкладку ещё раз" return end
  desc.Text=if r.isFallback then "Доступны результаты сервера" else "ТОП-100   /   "..#r.entries.." игроков"
  local function line(parent:Instance,y:number,name:string,id:number,rank:number?,value:number?,extra:string?,own:boolean)
   local edge=if own then c.PrimaryAccent else ({gold,Color3.fromHex("bacddd"),Color3.fromHex("d7915d")})[rank or 0] or c.Border
   local row=box(parent,4,y,935,55,if own then c.InfoBg else c.Surface,edge)
   if rank and rank<=3 then art(row,26+rank,9,10,35,30,2) end
   txt(row,44,0,60,55,if rank then "#"..rank else "—",edge:Lerp(c.TextPrimary,.35))
   head(row,id,109,5)
   txt(row,165,0,284,55,name)
   txt(row,460,0,260,55,extra or "",c.TextSecondary,15)
   txt(row,723,0,200,55,if not value then "—" elseif metric==3 then theme.formatCurrency(value) else theme.formatNumber(value),green,20)
  end
  for i,rw in r.entries do line(area,3+(i-1)*63,rw.displayName,rw.userId,rw.rank,rw.value,rw.extraText,false) end
  line(f,512,"Вы   /   "..me.Name,me.UserId,r.myRank,r.myValue,"Ваше место",true)
 end)
end
local function goals(f:Frame,d:any)
 for i,q in quests do
  local a=box(f,17,70+(i-1)*125,946,112,c.Surface,c.BorderLight)
  art(a,({14,11,10,21})[i],10,14,205,84,2)
  local count=if q.key=="collection" then #d.plates else d.stats[q.key]
  local done=d.achievements["ClubQuest"..i]~=nil
  txt(a,225,12,435,35,q.title.."    "..math.min(count,q.goal).." / "..q.goal,c.TextPrimary,19)
  local bar=box(a,250,66,384,13,c.Background)
  if count>0 then box(bar,0,0,384*math.min(1,count/q.goal),13,green) end
  if done then txt(a,675,26,250,60,"ПОЛУЧЕНО",green)
  elseif count<q.goal then txt(a,675,26,250,60,theme.formatCurrency(q.reward),gold,21)
  else button(a,674,29,253,52,"ЗАБРАТЬ  "..theme.formatCurrency(q.reward),c.Success,function()
   if send("quest",i) then notify("Награда получена") end
  end) end
 end
end
local private=false
local function settings(f:Frame)
 local lighting=game:GetService("Lighting")
 local hud=me.PlayerGui:FindFirstChild("HudGui")
 local tiles=hud and hud:FindFirstChild("LeftTileDock")
 local options={
  {"Звук и музыка","Фоновая музыка",audio.isMusicEnabled(),function() audio.toggleMusic() end,24},
  {"Графика","Тени в гараже",lighting.GlobalShadows,function() lighting.GlobalShadows=not lighting.GlobalShadows end,25},
  {"Основные","Боковое меню",tiles and tiles.Visible,function() if tiles then tiles.Visible=not tiles.Visible tiles:SetAttribute("Hidden",not tiles.Visible) end end,23},
  {"Приватность","Запросы на обмен",not private,function() if send("privacy",not private) then private=not private end end,26},
 }
 for i,opt in options do
  local a=box(f,18+(i-1)%2*477,77+math.floor((i-1)/2)*190,465,175,c.Surface,c.BorderLight)
  if i==1 then
   txt(a,13,134,275,32,"Звуки игры")
   button(a,299,129,145,42,if audio.effectsOn() then "ВКЛ." else "ВЫКЛ.",if audio.effectsOn() then c.Success else c.Danger,function() audio.toggleEffects() show("Settings") end)
  end
  art(a,opt[5] :: number,18,16,36,34,2)
  txt(a,65,13,362,41,opt[1] :: string,gold,20)
  txt(a,13,69,275,48,opt[2] :: string)
  button(a,299,69,145,48,if opt[3] then "ВКЛ." else "ВЫКЛ.",if opt[3] then c.Success else c.Danger,function()
   local toggle=opt[4] :: ()->()
   toggle()
   show("Settings")
  end)
 end
 button(f,20,479,454,65,"ТОРГОВЛЯ  /  ОБМЕН",c.Primary,function() show("Trade") end)
 button(f,493,479,465,65,"ГОТОВО",c.Success,function() show("") end)
end

local function tradeView(f:Frame,d:any)
 local session=trade
 if not session then
  txt(f,15,74,948,40,"Выбери партнёра на этом сервере",gold,21)
  local area=list(f,125,373)
  local n=0
  for _,p in players:GetPlayers() do
   if p==me then continue end
   local row=box(area,3,n*74+3,934,64,c.Surface,c.Border)
   n+=1
   head(row,p.UserId,12,10)
   txt(row,72,8,420,48,p.Name)
   button(row,645,10,278,44,"Пригласить",c.Primary,function()
    if send("invite",p.Name) then notify("Запрос отправлен") end
   end)
  end
  if n==0 then txt(area,8,105,920,44,"Второй игрок пока не подключился",c.TextSecondary,21) end
  button(f,17,510,460,48,"< Назад",nil,function() show("Settings") end)
  button(f,500,510,460,48,"Обновить список",c.Primary,function() show("Trade") end)
  return
 end
 local function drawPlate(parent:Instance,v:any)
  local h=plate.create({width=158,height=48,letters=v.letters,digits=v.digits,region=v.region,rarity=v.rarity,showFooter=false,showStarBadge=false,zIndex=7})
  h.root.Position=UDim2.fromOffset(14,12) h.root.Parent=parent
 end
 local function pick()
  local modal=box(f,8,65,964,505,c.Background,c.BorderLight)
  modal.Active=true modal.ZIndex=10
  button(modal,14,9,934,45,"< Назад к обмену",nil,function() modal:Destroy() end)
  local area=list(modal,63,431)
  local n=0
  for _,v in d.plates do
   if v.locked or v.placement then continue end
   local b=button(area,3+n%5*187,4+math.floor(n/5)*78,185,69,"",nil,function() send("item",v.id) end)
   drawPlate(b,v) n+=1
  end
  if n==0 then txt(area,0,50,925,42,"Для обмена нужен свободный номер без замка",gold) end
 end
 for i,a in {session.mine,session.theirs} do
  local mine=i==1
  local side=box(f,if mine then 15 else 540,72,425,355,c.Surface,if a.ready then green else c.BorderLight)
  head(side,if mine then me.UserId else session.uid,14,9)
  txt(side,65,9,345,44,if mine then "ВАШЕ ПРЕДЛОЖЕНИЕ" else session.partner)
  for j=1,4 do
   local v=a.items[j]
   local b=button(side,14+(j-1)%2*202,68+math.floor((j-1)/2)*82,192,71,if v then "" elseif mine then "+ Добавить номер" else "Пусто",nil,function()
    if not mine then return end
    if v then send("item",v.id) else pick() end
   end)
   if v then drawPlate(b,v) end
  end
  if mine then
   local amt=Instance.new("TextBox")
   amt.Position=UDim2.fromOffset(14,236) amt.Size=UDim2.fromOffset(260,44)
   amt.BackgroundColor3=c.Background amt.TextColor3=green amt.Font=theme.Fonts.Bold amt.TextSize=20
   amt.Text=tostring(a.cash) amt.PlaceholderText="Сумма" amt.Parent=side
   theme.addCorner(amt,theme.Radii.Small)
   button(side,284,236,123,44,"Внести",c.Primary,function() send("money",tonumber(amt.Text)) end)
   button(side,14,293,393,47,if a.ready then "ГОТОВ / изменить" else "ГОТОВ",if a.ready then c.Success else gold,function() send("ready") end)
  else
   txt(side,12,234,400,45,theme.formatCurrency(a.cash),green,20)
   txt(side,12,291,400,48,if a.confirmed then "ПОДТВЕРЖДЕНО" elseif a.ready then "ГОТОВ" else "Выбирает номера…",if a.ready then green else c.TextSecondary,20)
  end
 end
 if not art(f,44,442,188,96,80,3) then txt(f,442,185,96,60,"< >",gold,29) end
 txt(f,16,430,941,44,table.concat(session.log,"\n"),c.TextSecondary,15)
 for i,t in {"Добавь номер","Добавь денег","Согласен"} do
  button(f,18+(i-1)*164,476,155,42,t,nil,function() send("phrase",i) end)
 end
 button(f,18,526,483,44,"ОТМЕНИТЬ",c.Danger,function() send("cancel") end)
 button(f,519,476,442,94,if session.mine.confirmed then "ЖДЁМ ПАРТНЁРА" else "ПОДТВЕРДИТЬ ОБМЕН",c.Primary,function() send("confirm") end)
end
local titles={Leaderboard="ТОП ИГРОКОВ   /   РЕЙТИНГ",Quests="КВЕСТЫ   /   НАГРАДЫ",Trade="ТОРГОВЛЯ   /   ОБМЕН",Settings="НАСТРОЙКИ ИГРЫ"}
show=function(id:string)
 if id=="" and trade then send("cancel") return end
 page=id
 for _,o in window:GetChildren() do if o:IsA("GuiObject") then o:Destroy() end end
 shade.Visible=page~=""
 if not shade.Visible then return end
 resize()
 local d=state.getSnapshot()
 if not d then shade.Visible=false return end
 local title=box(window,2,2,976,54,c.Surface,c.Border)
 art(title,({Leaderboard=30,Quests=7,Trade=43,Settings=23})[id],9,6,47,41,2)
 txt(title,65,6,435,42,(titles :: any)[id],c.TextPrimary,22).TextXAlignment=Enum.TextXAlignment.Left
 txt(title,524,6,235,42,theme.formatCurrency(d.balance),green,21)
 txt(title,767,6,135,42,"LVL "..d.level,gold,19)
 button(title,921,5,45,44,"X",c.Danger,function() show("") end)
 if page=="Leaderboard" then board(window)
 elseif page=="Quests" then goals(window,d)
 elseif page=="Settings" then settings(window)
 else tradeView(window,d) end
end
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
