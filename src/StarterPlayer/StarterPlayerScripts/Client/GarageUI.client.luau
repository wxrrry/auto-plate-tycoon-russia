local P=game:GetService("Players").LocalPlayer
local RS=game:GetService("ReplicatedStorage")
local C=require(RS:WaitForChild("Shared"):WaitForChild("Catalog"))
local remote=RS:WaitForChild("PlateActions")
local UIS=game:GetService("UserInputService")
local Tween=game:GetService("TweenService")
local Art=require(script.Parent:WaitForChild("Artwork"))
local perkArt={9,4,10,11,12,13,14,15,1}
task.spawn(Art.world)
local dim,base,panel,line,white,gray,gold,green,blue,red,cyan="1b2935","293b4b","354c5f","637e91","f5faff","cad8e3","f6c66b","72dda3","76bff0","f47c78","81dce5"
local color=Color3.fromHex
local d,trade,invite,rows,page,selected,draft,confirm
local opening=false
local tab,filter,sort,query,vehicle,scroll=1,1,1,"",1,0
local render,open,inventory
local function obj(kind,parent,props)
 local o=Instance.new(kind)
 for k,v in props do o[k]=v end
 o.Parent=parent return o
end
local gui=obj("ScreenGui",P:WaitForChild("PlayerGui"),{Name="PlateClub",ResetOnSpawn=false,DisplayOrder=12,ZIndexBehavior=Enum.ZIndexBehavior.Sibling})
local canvas=obj("Frame",gui,{Size=UDim2.fromScale(1,1),BackgroundTransparency=1})
local root=obj("Frame",canvas,{Size=UDim2.fromOffset(1280,680),Position=UDim2.fromScale(.5,.5),AnchorPoint=Vector2.new(.5,.5),BackgroundTransparency=1})
local scale=obj("UIScale",root,{})
local function resize()
 local size=canvas.AbsoluteSize
 scale.Scale=math.min(size.X/1280,size.Y/680)
end
resize() canvas:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
local function box(parent,x,y,w,h,bg,edge,r,kind)
 local f=obj(kind or "Frame",parent,{Position=UDim2.fromOffset(x,y),Size=UDim2.fromOffset(w,h),BackgroundColor3=color(bg or dim),BackgroundTransparency=bg and 0 or 1,BorderSizePixel=0})
 if r~=0 then obj("UICorner",f,{CornerRadius=UDim.new(0,r or 9)}) end
 if edge then obj("UIStroke",f,{Color=color(edge),Thickness=edge==line and 1 or 1.35,ApplyStrokeMode=Enum.ApplyStrokeMode.Border}) end
 return f
end
local function grad(o,a,b,angle)
 return obj("UIGradient",o,{Rotation=angle or 90,Color=ColorSequence.new(color(a),color(b))})
end
local function label(f,x,y,w,h,s,size,c,left)
 local t=box(f,x,y,w,h,nil,nil,0,"TextLabel")
 t.Font=Enum.Font.GothamBold t.TextColor3=color(c or white) t.Text=s t.TextSize=size
 t.TextXAlignment=left and Enum.TextXAlignment.Left or Enum.TextXAlignment.Center
 t.TextScaled=true obj("UITextSizeConstraint",t,{MaxTextSize=size,MinTextSize=5})
 return t
end
local function sound(rare)
 if not d or not d.settings[rare and 6 or 5] then return end
 local a=obj("Sound",gui,{SoundId=rare and "rbxasset://sounds/electronicpingshort.wav" or "rbxasset://sounds/switch.wav",Volume=d.settings[12]/14})
 a:Play() game.Debris:AddItem(a,3)
end
local tones={[green]="14713f",[red]="a52539",[blue]="165ba8",[gold]="da8315",[cyan]="147489"}
local function btn(f,x,y,w,h,s,c,fn,size)
 local b=box(f,x,y,w,h,white,c or line,7,"TextButton")
 b.Text="" b.AutoButtonColor=false
 local top=if c then color(c):Lerp(color(tones[c]),c==gold and .14 or .52) else color("425e73")
 local bottom=color(c and tones[c] or "304453")
 obj("UIGradient",b,{Rotation=90,Color=ColorSequence.new(top,bottom)})
 if s~="" then label(b,5,1,w-10,h-2,s,size or 16,c==gold and "381d09" or white) end
 local oldColor,oldWidth
 b.MouseEnter:Connect(function()
  oldColor,oldWidth=b.UIStroke.Color,b.UIStroke.Thickness
  b.UIStroke.Thickness=2 b.UIStroke.Color=color(white)
 end)
 b.MouseLeave:Connect(function() if oldColor then b.UIStroke.Thickness=oldWidth b.UIStroke.Color=oldColor end end)
 b.Activated:Connect(function() sound(false) fn() end)
 return b
end
local function input(f,x,y,w,h,placeholder,value,fn)
 local b=box(f,x,y,w,h,dim,line,7,"TextBox")
 b.ClearTextOnFocus=false b.Text=value b.PlaceholderText=placeholder b.TextSize=16 b.Font=Enum.Font.GothamMedium b.TextColor3=color(white)
 b.FocusLost:Connect(function() fn(b.Text) end)
 return b
end
local function cash(n)
 local s=tostring(math.floor(n)):reverse():gsub("(%d%d%d)","%1 "):reverse():gsub("^ ","")
 return "$"..s
end
local function plate(f,x,y,w,v)
 local h=w*112/520
 y+=w*.047
 if not v then label(f,x,y,w,h,"＋",22,gray) return end
 if Art.plate(f,x,y,w,v) then return end
 local border=box(f,x-2,y-2,w+4,h+4,"111519",nil,4)
 local a=box(border,2,2,w,h,white,nil,3)
 grad(a,"ffffff","e3e7ea")
 label(a,1,0,w*.72,h,v.num,h*.78,"111923")
 box(a,w*.725,0,1,h,"252935",nil,0)
 label(a,w*.73,0,w*.26,h*.67,tostring(v.reg),h*.6,"111923")
 label(a,w*.74,h*.63,w*.14,h*.31,"RUS",h*.23,"111923")
 for i,col in {white,"295dcb","dc2f38"} do box(a,w*.89,h*(.65+.09*(i-1)),w*.085,h*.09,col,nil,0) end
end
local function bar(f,x,y,w,h,n,c)
 local a=box(f,x,y,w,h,dim,nil,5)
 if n>0 then box(a,1,1,(w-2)*math.min(1,n),h-2,c,nil,5) end
 return a
end
local function list(f,x,y,w,h,length)
 local a=box(f,x,y,w,h,nil,nil,0,"ScrollingFrame")
 a.ScrollBarThickness=5 a.ScrollBarImageColor3=color(gray) a.CanvasSize=UDim2.fromOffset(0,length)
 a.CanvasPosition=Vector2.new(0,scroll)
 a:GetPropertyChangedSignal("CanvasPosition"):Connect(function() scroll=a.CanvasPosition.Y end)
 return a
end
local toast
local function notice(s)
 if toast then toast:Destroy() end
 toast=box(root,425,5,430,40,dim,gold) toast.ZIndex=20
 label(toast,8,1,414,38,s,17,gold)
 game.Debris:AddItem(toast,3)
end
local function fire(...) remote:FireServer(...) end
local function mounted(n)
 for _,v in d.items do if v.mount==n then return v end end
end
local function choose()
 return C.find(d,selected) or mounted(vehicle) or d.items[1]
end
local function tabs(f,names,active,fn,y,width)
 local w=(width or 1016)/#names
 for i,name in names do btn(f,17+(i-1)*w,y or 68,w-10,46,name,i==active and gold or nil,function() scroll=0 fn(i) end,17) end
end
local function switch(i) tab=i render() end
local function ask(msg,fn) confirm={msg,fn} render() end
local function roll(n)
 if d.settings[2] and d.cash>=C.roll(d)*n and #d.items+n<=C.cap(d) then
  local a=box(root,489,233,302,126,base,gold) a.ZIndex=15
  local reel=box(a,12,19,278,88)
  task.spawn(function()
   for _=1,9 do
    reel:ClearAllChildren()
    plate(reel,11,4,256,{num=string.format("A %03d AA",math.random(999)),reg=777,r=4})
    task.wait(.052)
   end
   a:Destroy() fire("roll",n)
  end)
 else fire("roll",n) end
end
local nav={{"🎰","ВЫБИТЬ",gold},{"🛠","ТЮНИНГ",blue},{"🏠","ГАРАЖ",cyan},{"💼","НОМЕРА",blue},{"🏆","ТОП",gold},{"🛒","МАГАЗИН",green},{"🎁","КВЕСТЫ","cb81ff"},{"⇄","ОБМЕН",cyan}}
local function hud(f)
 for i,a in nav do
  local b=btn(f,14+(i-1)%2*81,144+math.floor((i-1)/2)*82,72,72,"",nil,function() open(i) end)
  b.UIStroke.Color=color(a[3]):Lerp(color(line),.4) b.UIStroke.Thickness=1.5
  local pic=Art.icon(b,i,3,2,66)
  if pic then pic.ImageTransparency=.1 end
  local tag=box(b,1,50,70,21,"172c3c",nil,4)
  tag.BackgroundTransparency=.08
  if not pic then label(b,2,1,68,48,a[1],35) end
  label(b,2,50,68,20,a[2],13)
 end
 local h=box(f,8,575,1264,98,base,line,13)
 Art.hero(h,0,0,1264,98,.9)
 h.BackgroundTransparency=.08
 local hum=P.Character and P.Character:FindFirstChildOfClass("Humanoid")
 label(h,14,6,195,24,"🍀  РЕДКИЕ   "..(45+6*d.u[1]).."%",15,green,true)
 bar(h,14,36,184,13,hum and hum.Health/math.max(1,hum.MaxHealth) or 0,red)
 label(h,14,52,190,20,"★  LVL "..C.level(d).."     "..d.xp%500 .." / 500 XP",14,gold,true)
 bar(h,14,76,184,9,d.xp%500/500,gold)
 local v=mounted(1)
 local a=box(h,212,-25,220,116,dim,gold)
 label(a,5,4,210,21,d.champion and "♛ КОРОЛЬ НОМЕРОВ" or "ТЕКУЩИЙ НОМЕР",14,gold)
 plate(a,33,30,154,v)
 btn(a,10,86,200,23,v and "СНЯТЬ" or "УСТАНОВИТЬ",nil,function() if v then fire("mount",v.id,1) else open(4,3) end end,13)
 btn(h,446,10,174,36,"🎲  "..cash(C.roll(d)),green,function() roll(1) end)
 btn(h,446,53,174,35,"УЛУЧШИТЬ",blue,function() selected=v and v.id open(4) end)
 if d.settings[9] then
  for i=1,6 do
   local p=d.items[i]
   local b=btn(h,635+(i-1)*71,16,63,66,"",nil,function() selected=p and p.id open(4) end)
   if p then b.UIStroke.Color=color(C.colors[p.r]) end
   label(b,4,2,55,17,tostring(i)..(p and p.mount and "   ✓" or ""),13,gray,true)
   plate(b,6,29,51,p)
  end
 end
 label(h,1070,9,180,35,cash(d.cash),24,green,true)
 label(h,1070,51,117,34,"💼 "..#d.items.."/"..C.cap(d),16,white,true)
 btn(h,1200,48,48,39,"⚙",nil,function() open(9) end,25)
end

local function collection(f)
 tabs(f,{"МОИ НОМЕРА","СТЕЛЛАЖИ","УСТАНОВКА НА АВТО"},tab,switch)
 local filters={"Все","Легенды","Спецсерии","77 / 777","★"}
 for i,name in filters do btn(f,17+(i-1)*88,128,81,31,name,filter==i and gold or nil,function() filter=i scroll=0 render() end,13) end
 input(f,463,128,210,31,"Поиск по номеру",query,function(t) if query~=t then query=t scroll=0 render() end end)
 btn(f,685,128,143,31,({"По редкости","По цене","По уровню","Новые"})[sort],nil,function() sort=sort%4+1 render() end,14)
 label(f,839,128,183,31,#d.items.." / "..C.cap(d).." мест",16,green)
 local items={}
 local key=query:upper():gsub("%s","")
 for ru,en in {["А"]="A",["В"]="B",["Е"]="E",["К"]="K",["М"]="M",["Н"]="H",["О"]="O",["Р"]="P",["С"]="C",["Т"]="T",["У"]="Y",["Х"]="X"} do key=key:gsub(ru,en):gsub(utf8.char(utf8.codepoint(ru)+32),en) end
 for i=#d.items,1,-1 do
  local p=d.items[i]
  if (filter==1 or filter==2 and p.r==4 or filter==3 and p.r==5 or filter==4 and (p.reg==77 or p.reg==777) or filter==5 and p.star)
   and (d.settings[3] or p.r>1) and (tab~=2 or not p.mount) and (p.num..p.reg):gsub(" ",""):find(key,1,true) then table.insert(items,p) end
 end
 if sort~=4 then
  local function value(v) return ({v.r,C.value(d,v),v.l})[sort] end
  table.sort(items,function(a,b) return value(a)>value(b) end)
 end
 local v=C.find(d,selected)
 if not table.find(items,v) then v=items[1] end
 local grid=list(f,14,171,694,363,math.ceil(#items/4)*120+5)
 if #items==0 then label(grid,10,90,660,54,"Нет номеров по этим условиям",20,gray) end
 for i,p in items do
  local edge=d.settings[7] and C.colors[p.r] or gray
  local b=btn(grid,4+(i-1)%4*171,4+math.floor((i-1)/4)*120,159,108,"",nil,function() selected=p.id render() end)
  b.UIStroke.Color=color(p==v and gold or edge) b.UIStroke.Thickness=p==v and 2 or 1
  b.UIGradient.Color=ColorSequence.new(color(panel),color(edge):Lerp(color(base),.86))
  label(b,7,3,145,20,(p.star and "★  " or "")..(p.mount and "✓ АВТО "..p.mount or cash(C.value(d,p))),13,p.mount and green or gray,true)
  plate(b,15,32,129,p)
  label(b,4,81,151,23,"LVL "..p.l.."  •  "..C.names[p.r],14,edge)
 end
 btn(f,18,546,330,37,"＋  ВЫБИТЬ НОМЕР",green,function() open(1) end)
 btn(f,360,546,337,37,d.u[4]==5 and "СТЕЛЛАЖИ  MAX" or "+50 МЕСТ   "..cash(C.price(d,4)),nil,function() fire("buy",4) end)
 local a=box(f,717,174,305,410,panel,line)
 Art.hero(a,3,3,299,132,.42)
 label(a,6,6,293,28,"ИНСПЕКЦИЯ  /  АВТО "..vehicle,16)
 if not v then return end
 plate(a,38,53,229,v)
 local function action(op,arg) fire(op,v.id,arg) end
 label(a,10,138,285,26,C.names[v.r].."    •    LVL "..v.l.." / 5",19,C.colors[v.r])
 label(a,7,169,291,23,"Доход  +"..cash(100*v.r*v.l).."/мин   ·   Шанс "..(60+10*d.u[7]).."%",14,gray)
 btn(a,12,202,183,34,"АВТО "..vehicle.."   ⇄",nil,function() if d.u[6]==0 then open(3,2) else vehicle=3-vehicle render() end end)
 btn(a,206,202,87,34,v.star and "★" or "☆",gold,function() action("fav") end,22)
 btn(a,12,246,281,34,v.mount==vehicle and "СНЯТЬ С АВТО" or "УСТАНОВИТЬ НА АВТО",green,function() action("mount",vehicle) end)
 btn(a,12,289,281,34,v.l==5 and "MAX" or "УЛУЧШИТЬ   "..cash(C.cost(d,v)),blue,function() action("tune") end)
 btn(a,12,333,104,62,"ОБМЕН",nil,function() selected=v.id open(8) end)
 btn(a,126,333,167,62,"Продать "..cash(C.value(d,v)),red,function()
  if d.settings[1] then ask("Продать "..v.num.." за "..cash(C.value(d,v)).."?",function() action("sell") end) else action("sell") end
 end)
end
local function upgrades(f)
 tabs(f,{"👤   ПЕРСОНАЖ","🔧   ГАРАЖ","⚡   СТАНКИ И ВЕРСТАКИ"},tab,switch)
 local first=({1,4,7})[tab]
 for j=0,5 do
  local i=(first+j-1)%9+1
  local spec=C.perks[i]
  local lv=d.u[i]
  local a=box(f,17+j%3*248,130+math.floor(j/3)*232,236,220,white,j<3 and "7194b0" or line)
  grad(a,"45647b","2b3f50")
  label(a,7,5,222,28,string.upper(spec[2]),18)
  local art=box(a,3,32,230,82,white,nil,0)
  grad(art,"2c4354","49748d",30)
  Art.hero(art,0,0,230,82,.48)
  if not Art.icon(art,perkArt[i],75,1,80) then require(script.Parent.Preview)(art,i) end
  label(a,7,113,222,30,spec[3],15,white)
  label(a,9,147,94,22,"УР. "..lv.." / "..spec[5],14,gray,true)
  for n=1,spec[5] do local w=119/spec[5] box(a,105+(n-1)*w,153,w-4,10,n<=lv and green or dim) end
  btn(a,10,176,216,34,lv==spec[5] and "МАКСИМУМ" or "УЛУЧШИТЬ  "..cash(C.price(d,i)),lv<spec[5] and (tab==1 and green or gold) or nil,function() fire("buy",i) end,15)
 end
 local a=box(f,765,130,257,452,panel,line)
 label(a,10,10,237,33,"АКТИВНЫЕ БОНУСЫ",18,gold)
 for i,s in {"🍀   Удача   +"..6*d.u[1].."%","💼   Мест   "..C.cap(d),"💵   Продажа   +"..10*d.u[3].."%","📦   Полки   +"..cash(150*d.u[4]).."/мин","⚡   Шанс тюнинга   "..(60+10*d.u[7]).."%","⚙   Скидка   "..15*d.u[8].."%","🚘   Машин   "..1+d.u[6]} do label(a,15,18+i*36,226,32,s,17,white,true) end
 btn(a,12,311,233,37,"К ГАРАЖУ",blue,function() fire("home") open() end)
 btn(a,12,357,233,37,"СБРОС НАВЫКОВ",nil,function() ask("Сбросить навыки персонажа с возвратом денег?",function() fire("reset") end) end)
 btn(a,12,403,233,37,"БЫСТРЫЙ АПГРЕЙД",gold,function()
  local best
  for i=first,first+2 do if d.u[i]<C.perks[i][5] and (not best or C.price(d,i)<C.price(d,best)) then best=i end end
  if best then ask(C.perks[best][2].." за "..cash(C.price(d,best)).."?",function() fire("buy",best) end) else notice("Ветка прокачана") end
 end)
end

local function avatar(f,x,y,id)
 local a=box(f,x,y,44,44,dim,line,7,"ImageLabel")
 a.Image="rbxthumb://type=AvatarHeadShot&id="..id.."&w=100&h=100"
end
local period=1
local function roster(f)
 if page==5 then
  tabs(f,{"🏆   КОЛЛЕКЦИЯ","★   УРОВЕНЬ","💵   БАЛАНС"},tab,function(i) tab=i rows={} fire("scores",period,tab) render() end)
  tabs(f,{"Всё время","Неделя","Сезон • 28 дн."},period,function(i) period=i rows={} fire("scores",period,tab) render() end,123,620)
  btn(f,648,123,375,46,"🎁  НАГРАДЫ СЕЗОНА",gold,function()
   ask("Топ коллекций • #1 $50 000 • #2–3 $25 000 • до #100 $5 000. Забрать?",function() fire("claim") end)
  end)
  label(f,22,174,990,32,"МЕСТО                ИГРОК                                               ЛУЧШИЙ НОМЕР             ЦЕННОСТЬ             LVL              БАЛАНС",15,gray,true)
  table.sort(rows,function(a,b) return a[tab+2]>b[tab+2] end)
 else label(f,24,77,990,50,"Выбери партнёра на этом сервере",22,gray,true) end
 local area=list(f,15,209,1010,308,#rows*72+8)
 local n=0
 for i,r in rows do
  if page==8 and r[2]==P.UserId then continue end
  local function row(parent,y,own)
   local edge=own and cyan or ({gold,"c5d3e2","d68d57"})[i] or line
   local a=box(parent,4,y,990,62,own and "164466" or panel,edge)
   label(a,4,0,74,62,"#"..i,21,edge)
   avatar(a,84,9,r[2])
   label(a,142,4,246,31,r[1],19,white,true)
   label(a,142,33,240,23,own and "ВАШЕ МЕСТО" or r[8] and "Рекорд" or r[7].." номеров",14,gray,true)
   if r[6] then plate(a,406,11,128,r[6]) end
   label(a,552,0,161,62,r[8] and tab~=1 and "—" or cash(r[3]),18,green)
   label(a,721,0,77,62,r[8] and tab~=2 and "—" or tostring(r[4]),18,gold)
   if page==8 then btn(a,809,10,166,42,"ПРИГЛАСИТЬ",blue,function() fire("invite",r[1]) end)
   else label(a,810,0,170,62,r[8] and tab~=3 and "—" or cash(r[5]),18,green) end
  end
  row(area,5+n*72) n+=1
  if page==5 and r[2]==P.UserId then row(f,526,true) end
 end
 if page==8 then
  if n==0 then label(area,5,85,980,60,"Пока ты один на сервере",23,gray) end
  btn(f,20,530,995,46,"ОБНОВИТЬ СПИСОК",nil,function() fire("board") end)
 end
end
local picking=false
local function deal(f)
 local t=trade
 local function offer(op,x) fire(op,x,t.rev) end
 for i,a in {t.mine,t.theirs} do
  local mine=i==1
  local b=box(f,mine and 21 or 571,75,448,355,panel,a.ready and green or line)
  avatar(b,14,10,mine and P.UserId or t.uid)
  label(b,69,9,355,44,(mine and P.Name or t.name)..(a.ok and "  ✓✓" or a.ready and "  ✓" or ""),20,a.ready and green or white,true)
  for j=1,4 do
   local v=a.list[j]
   local slot=btn(b,14+(j-1)%2*215,66+math.floor((j-1)/2)*96,202,85,"",nil,function()
    if not mine then return end
    if v then offer("offer",v.id) else picking=true scroll=0 render() end
   end)
   plate(slot,29,12,144,v)
   label(slot,4,62,194,19,v and "LVL "..v.l or mine and "Добавить номер" or "Пусто",13,gray)
  end
  if mine then
   input(b,14,262,420,36,"Сумма • Enter",tostring(a.cash),function(s) if tonumber(s)~=a.cash then offer("money",tonumber(s)) end end)
   btn(b,14,307,420,36,a.ready and "✓ ГОТОВ   /   ИЗМЕНИТЬ" or "ГОТОВ",a.ready and green or gold,function() offer("ready") end)
  else
   label(b,10,260,428,40,cash(a.cash),22,green)
   label(b,10,306,428,35,a.ready and "✓ ГОТОВ" or "Выбирает номера…",18,gray)
  end
 end
 label(f,472,167,96,124,"⇄",66,cyan)
 label(f,22,434,996,49,table.concat(t.log,"\n"),15,gray,true)
 for i,s in {"Добавь ещё","Согласен","Меняем номера?"} do btn(f,22+(i-1)*178,487,166,30,s,nil,function() offer("phrase",i) end,14) end
 btn(f,22,532,244,46,"ОТМЕНИТЬ",red,function() offer("cancel") end)
 btn(f,288,532,729,46,t.mine.ok and "ОЖИДАНИЕ ПАРТНЁРА" or "ПОДТВЕРДИТЬ ОБМЕН",blue,function()
  if t.mine.ready and t.theirs.ready then offer("accept") else notice("Оба игрока должны быть готовы") end
 end)
 if picking then
  local a=box(f,17,68,1006,515,base,cyan)
  btn(a,14,12,978,40,"← К ПРЕДЛОЖЕНИЮ",nil,function() picking=false render() end)
  local area=list(a,14,65,981,440,math.ceil(#d.items/5)*103)
  for j,v in d.items do
   local b=btn(area,4+(j-1)%5*193,4+math.floor((j-1)/5)*103,182,91,"",nil,function() picking=false offer("offer",v.id) render() end)
   plate(b,21,10,140,v)
   label(b,4,60,174,25,(v.star or v.mount) and "Защищён" or "LVL "..v.l,15,gray)
  end
 end
end
local function settings(f)
 tabs(f,{"⚙  ОСНОВНЫЕ","🔊  ЗВУК","🎨  ГРАФИКА","🔒  ПРИВАТНОСТЬ"},tab,switch)
 local groups={{1,2,3,4},{5,6,12},{7,8,9},{10,11}}
 for j,i in groups[tab] do
  local a=box(f,19,131+(j-1)*76,1000,64,panel,line)
  label(a,16,5,600,54,C.labels[i],19,white,true)
  local v=draft[i]
  if i==12 then
   for k=0,10 do btn(a,641+k*31,15,26,34,tostring(k),k<=v and blue or nil,function() draft[i]=k render() end,13) end
  elseif i==11 then btn(a,708,13,275,38,({"Все","Только друзья","Никто"})[v],blue,function() draft[i]=v%3+1 render() end)
  else btn(a,832,13,151,38,v and "ВКЛ.   ●" or "○   ВЫКЛ.",v and green or red,function() draft[i]=not v render() end) end
 end
 local promo=input(f,20,463,310,44,"Введи промокод","",function() end)
 btn(f,342,463,222,44,"АКТИВИРОВАТЬ",blue,function() fire("code",promo.Text:upper()) end)
 btn(f,20,534,482,46,"ПО УМОЛЧАНИЮ",red,function() draft=table.clone(C.settings) render() end)
 btn(f,518,534,500,46,"СОХРАНИТЬ И ЗАКРЫТЬ",green,function() fire("settings",draft) open() end)
end

local function shop(f)
 if page==7 then
  for i,q in C.quests do
   local n=d.q[i]
   local a=box(f,20,78+(i-1)*126,999,109,panel,line)
   Art.icon(a,({1,2,10,3})[i],10,10,89)
   label(a,116,8,532,41,q[1],22,white,true)
   bar(a,116,66,435,12,n<0 and 1 or n/q[2],green)
   label(a,558,52,115,40,math.min(q[2],n<0 and q[2] or n).." / "..q[2],17,gray)
   btn(a,686,24,290,60,n<0 and "✓ ПОЛУЧЕНО" or "ЗАБРАТЬ  "..cash(q[3]),n>=q[2] and green or nil,function() fire("quest",i) end)
  end
  return
 end
 if page==6 then
  for i,k in {4,5,6,7,8,9} do
   local a=box(f,18+(i-1)%3*337,76+math.floor((i-1)/3)*257,324,242,panel,line)
   local s=C.perks[k]
   Art.hero(a,2,2,320,96,.4)
   if not Art.icon(a,perkArt[k],116,3,92) then label(a,10,9,304,82,s[1],61) end
   label(a,10,96,304,37,s[2],24,gold)
   label(a,12,135,300,35,s[3],16,gray)
   btn(a,14,183,296,44,d.u[k]==s[5] and "MAX" or "КУПИТЬ   "..cash(C.price(d,k)),green,function() fire("buy",k) end)
  end
  return
 end
 local a=box(f,20,80,998,323,white,line)
 grad(a,"283e5b","101d2d",35)
 Art.hero(a,0,0,998,323,0)
 local shade=box(a,21,49,495,225,"061327",nil,14)
 shade.BackgroundTransparency=.23
 label(a,35,63,466,37,"ПОСЛЕДНИЙ НОМЕР",18,white)
 local v=d.items[#d.items]
 plate(a,52,98,432,v)
 label(a,32,213,470,48,v and C.names[v.r] or "Выбей первый номер",28,v and C.colors[v.r] or gray)
 local rates={55-6*d.u[1],27+6*d.u[1],13-2*d.u[5],4+2*d.u[5],1}
 for i,n in rates do label(f,17+(i-1)*201,418,200,43,C.names[i].."  "..n.."%",17,C.colors[i]) end
 btn(f,20,480,486,78,"ВЫБИТЬ   ×1     "..cash(C.roll(d)),green,function() roll(1) end,22)
 btn(f,523,480,495,78,d.u[9]==0 and "ОТКРЫТЬ ТЕРМИНАЛ  ×5" or "ВЫБИТЬ   ×5     "..cash(C.roll(d)*5),gold,function() if d.u[9]==0 then open(3,3) else roll(5) end end,21)
end
local layer
local titles={"🎰   ВЫБИТЬ НОМЕР","🛠   УЛУЧШЕНИЯ","🔧   ПРОКАЧКА ГАРАЖА","🚘   МОЯ КОЛЛЕКЦИЯ","🏆   РЕКОРДЫ ИГРОКОВ","🛒   АВТО-ЛАРЁК","🎁   ЗАДАНИЯ","⇄   ОБМЕН","⚙   НАСТРОЙКИ ИГРЫ"}
open=function(id,n)
 if trade and id~=8 then fire("cancel") return end
 opening=id~=nil and not page
 page=id tab=n or (id==3 and 2 or 1)
 filter=1 query="" scroll=0 confirm=nil picking=false
 if id==9 then draft=table.clone(d.settings) end
 if id==5 then rows={} fire("scores",period,tab) elseif id==8 then rows={} fire("board") end
 render()
end
render=function()
 if layer then layer:Destroy() end
 layer=box(root,0,0,1280,680)
 if not page then hud(layer)
 else
  local shade=box(layer,-3000,-3000,7280,6680,"040b16",nil,0)
  shade.BackgroundTransparency=.75 shade.Active=true
  box(layer,115,46,1050,608,"020812").BackgroundTransparency=.35
  local f=box(layer,120,40,1040,598,base,"7891a9",13)
  if opening then opening=false f.Position=UDim2.fromOffset(120,58) Tween:Create(f,TweenInfo.new(.16),{Position=UDim2.fromOffset(120,40)}):Play() end
  Art.hero(f,1,1,1038,596,.965)
  local title=box(f,2,2,1036,52,white)
  grad(title,"476578","263d52",10)
  Art.hero(title,0,0,1036,52,.82)
  Art.icon(title,page==9 and 16 or page,8,4,44)
  label(title,66,0,546,52,titles[page]:gsub("^.-   ",""),24,white,true)
  label(title,628,7,193,38,cash(d.cash),21,green)
  label(title,833,7,129,38,"★ LVL "..C.level(d),18,gold)
  btn(title,982,8,39,36,"×",red,function() open() end,27)
  if trade then deal(f)
  elseif page==4 then collection(f)
  elseif page==2 or page==3 then upgrades(f)
  elseif page==5 or page==8 then roster(f)
  elseif page==9 then settings(f)
  else shop(f) end
 end
 if invite and not trade then
  local a=box(layer,814,51,438,107,base,cyan)
  label(a,8,5,422,39,invite.." предлагает обмен",18)
  btn(a,10,53,203,42,"ПРИНЯТЬ",green,function() fire("join",invite) end)
  btn(a,225,53,203,42,"ОТКЛОНИТЬ",red,function() fire("decline") end)
 end
 if confirm then
  local shield=box(layer,0,0,1280,680,dim,nil,0) shield.Active=true shield.BackgroundTransparency=.26
  local a=box(shield,340,245,600,190,base,gold)
  label(a,15,13,570,85,confirm[1],22)
  btn(a,18,116,273,50,"ОТМЕНА",nil,function() confirm=nil render() end)
  btn(a,310,116,272,50,"ПОДТВЕРДИТЬ",green,function() local cb=confirm[2] confirm=nil render() cb() end)
 end
end
rows={}
remote.OnClientEvent:Connect(function(state,msg,offer,request,board,range,metric)
 if msg then notice(msg) end
 if board then
  if page==5 and range==period and metric==tab or page==8 and not range then rows=board render() end
  return
 end
 if not state then return end
 local prior=trade
 d=state trade=offer invite=request
 if msg and msg:sub(1,3)=="★" and d.items[#d.items] and d.items[#d.items].r>=4 then sound(true) end
 if trade then page=8 confirm=nil elseif prior then page=nil picking=false end
 game.Lighting.GlobalShadows=d.settings[8]
 render()
end)
UIS.InputBegan:Connect(function(key,used)
 if used or not d then return end
 if key.KeyCode==Enum.KeyCode.B then if page then open() else open(4) end
 elseif not page then
  local i=key.KeyCode.Value-Enum.KeyCode.One.Value+1
  if i>=1 and i<=6 and d.items[i] then selected=d.items[i].id open(4) end
 end
end)
game:GetService("ProximityPromptService").PromptTriggered:Connect(function(prompt,player)
 if d and player==P and prompt.Name=="OpenShopPrompt" then open(6) end
end)
local function character(c)
 local hum=c:WaitForChild("Humanoid",10)
 if hum then hum.HealthChanged:Connect(function() if d and not page then render() end end) end
end
P.CharacterAdded:Connect(character)
if P.Character then task.spawn(character,P.Character) end
repeat fire("sync") task.wait(2) until d
