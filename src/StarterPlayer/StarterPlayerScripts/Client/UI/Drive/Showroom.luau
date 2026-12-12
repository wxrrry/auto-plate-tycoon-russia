--!strict
local A=require(script.Parent.Kit)
local K,T,L,button=A.K,A.T,A.L,A.button
local V=require(A.config.Vehicles)
local Shop=require(A.config.DonationShop)
local ShowCar=require(A.config.Parent.ShowCar)
local GOST=require(script.Parent.Parent.Components.GostPlateWidget)
local function stage(parent:Instance,x:number,y:number,w:number,h:number,car:V.Car,build:V.Build)
 local bg=K.surface(parent,x,y,w,h)
 local viewport=Instance.new("ViewportFrame")
 viewport.Size=UDim2.fromScale(1,1)
 viewport.BackgroundTransparency=1
 viewport.Ambient=T.Club.Silver
 viewport.LightColor=K.white
 viewport.LightDirection=Vector3.new(.45,-1,-.58)
 viewport.Parent=bg
 T.addCorner(viewport,T.Radii.Medium)
 local camera=Instance.new("Camera")
 camera.FieldOfView=31
 camera.Parent=viewport
 viewport.CurrentCamera=camera
 local world=Instance.new("WorldModel")
 world.Parent=viewport
 ShowCar.build(world,CFrame.identity,car,build,true)
 local function set(size:Vector3,pos:Vector3,color:Color3,lit:boolean?)
  local part=Instance.new("Part")
  part.Size=size
  part.Position=pos
  part.Color=color
  part.Anchored=true
  part.Material=if lit then Enum.Material.Neon else Enum.Material.Metal
  part.Parent=world
 end
 local v=Vector3.new
 set(v(96,.2,96),v(0,-.7,0),T.Club.Panel)
 set(v(72,40,.4),v(0,8,-11),T.Club.Ink)
 set(v(.4,40,72),v(11,8,0),K.base)
 for i=-6,6 do
  set(v(.45,19,.58),v(i*4,7,-10.6),K.raised)
  set(v(.55,19,.33),v(10.65,7,i*4),K.raised)
  set(v(3.2,.13,.32),v(i*4,5.4,-10),K.ice,true)
  set(v(.32,.13,3.2),v(10,5.4,i*4),T.Club.Orange,true)
  set(v(72,.07,.07),v(0,-.591,i*4),K.line)
  set(v(.07,.07,72),v(i*4,-.591,0),K.line)
 end
 local start=os.clock()
 local radius=math.max(15,26*h/w)
 local function update()
  local t=os.clock()-start
  local a=.82+.4*math.sin(t*.38)-.32*math.exp(-3*t)
  camera.CFrame=CFrame.lookAt(v(-radius*math.sin(a),1.4+radius*.245,radius*math.cos(a)),v(0,1.4,0))
 end
 update()
 local run=game:GetService("RunService").RenderStepped:Connect(update)
 viewport.Destroying:Once(function() run:Disconnect() end)
end
local function garage(c:any,car:V.Car,build:V.Build?,preview:V.Build):number
 local p,w,q,d=c.host,c.w,c.q,c.d
 local small=w<800
 local sw=if small then w else math.max(356,math.floor(w*.36))
 local vw=if small then w else w-sw-L.Margin
 local vh=if small then math.clamp(math.floor(vw*.58),182,280) else 362
 stage(p,0,0,vw,vh,car,preview)
 button(p,8,vh-52,166,L.Touch,"Прокачать бокс",K.gold,"garage",function() c.nav("Workshop") end)
 if d.mounts[car.id] then
  for _,plate in c.s.plates do
   if plate.id==d.mounts[car.id] then
    local widget=GOST.create({width=144,height=40,letters=plate.letters,digits=plate.digits,region=plate.region,
     plateType=plate.plateType,rarity=plate.rarity,showFooter=false,showStarBadge=false,zIndex=5})
    widget.root.Position=UDim2.fromOffset(vw-154,10)
    widget.root.Parent=p
    break
   end
  end
 end
 local equipped=d.selected==car.id
 local status=if equipped then "В ГАРАЖЕ" elseif build then "КУПЛЕНО" elseif car.product then "КЛУБ" else A.cash(car.cost)
 local badge=K.box(p,8,8,72,26,T.Club.Ink,L.Gap)
 K.text(badge,0,0,72,26,q.car.." / "..#V.cars,K.gold,16,true)
 local function change(n:number)
  q.car=(q.car-1+n)%#V.cars+1
  q.paint=nil q.tier=nil
  c.draw(true)
 end
 button(p,0,vh+8,56,L.Tab,"<",K.raised,nil,function() change(-1) end)
 button(p,vw-56,vh+8,56,L.Tab,">",K.raised,nil,function() change(1) end)
 K.text(p,62,vh+8,vw-124,L.Tab,status,if build then K.mint else K.gold,24,true)
 local row=if small then vh+64 else 0
 local cols=math.min(#V.paints,math.floor((sw-16)/L.Tab))
 local panelH=248+L.Tab*math.ceil(#V.paints/cols)
 local panel=K.surface(p,w-sw,row,sw,math.max(panelH,if small then 0 else vh))
 A.art(panel,car.icon,sw-94,6,86,52,2)
 K.text(panel,14,6,sw-108,36,car.title,K.white,27)
 K.text(panel,14,40,sw-96,22,A.rarity(car.rarity).."   /   "..(if build then status else "ВИТРИНА"),T.getReadableRarityTextColor(car.rarity,K.base),15)
 local icons={"engine","grip","turbo","suspension"}
 for i,n in V.statsFor(car,build) do
  local y=68+(i-1)*36
  A.art(panel,icons[i],12,y,28,28,2)
  K.text(panel,48,y,sw-166,20,V.stats[i],K.white,15)
  K.text(panel,sw-116,y,100,20,n..V.units[i],K.ice,15).TextXAlignment=Enum.TextXAlignment.Right
  A.bar(panel,48,y+22,sw-64,n/V.maxStats[i],K.gold)
 end
 K.text(panel,14,216,sw-28,22,"Цвет   /   "..V.paintNames[preview.paint].."      •      "..d.tokens.." жет.",K.muted,15)
 local pitch=math.floor((sw-16)/cols)
 for i,hex in V.paints do
  local color=Color3.fromHex(hex)
  local swatch=button(panel,8+(i-1)%cols*pitch,240+math.floor((i-1)/cols)*48,pitch-4,L.Touch,if preview.paint==i then "OK" elseif i==Shop.specialPaint then "*" else tostring(i),color,nil,function()
   q.paint=i c.draw()
  end)
  swatch.Name=V.paintNames[i]
  swatch:SetAttribute("Hint",swatch.Name)
  if i==preview.paint then T.addStroke(swatch,K.gold,2) end
 end
 local y=if small then row+panelH+8 else vh+8
 local x=w-sw
 local half=math.floor((sw-8)/2)
 local paint=build and preview.paint~=build.paint
 local special=preview.paint==Shop.specialPaint and not d.paintOwned and not d.passes.paint
 local caption=if not build then (if car.product then "Пропуск" elseif special then "Цвет в магазине" else "Купить") elseif paint then (if special then Shop.paintPrice.." жет." else "Покрасить") elseif equipped then "Номера" else "Выбрать"
 button(p,x,y,half,L.Tab,caption,A.c.Success,if paint then "spray" elseif equipped then "number" else "key",function()
  if not build then
   if special and not car.product then q.category=Shop.byKey.paint.category c.nav("Store") return end
   if car.product then q.category=Shop.byKey[car.product].category c.nav("Store")
   else c.confirm("Купить "..car.title.." за "..A.cash(car.cost).."?",function() c.act("buy",car.id,"",preview.paint) end) end
  elseif paint then
   if special and d.tokens<Shop.paintPrice then q.category=1 c.nav("Store")
   elseif special then c.confirm("Открыть цвет на всех авто за "..Shop.paintPrice.." жетонов?",function() c.act("paint",car.id,"confirm",preview.paint) end)
   else c.act("paint",car.id,"",preview.paint) end
  elseif equipped then c.nav("Inventory")
  else c.act("select",car.id) end
 end)
 button(p,x+half+8,y,sw-half-8,L.Tab,if build then "Тюнинг" else "Превью",if build then K.gold else K.raised,"tune",function() c.nav("Tree") end)
 local bottom=y+56
 local location=if not next(d.cars) then "Гараж пуст — купи первую машину" elseif d.mounts[car.id] then "Номер установлен  •  Удача ×2" else "Поставь номер, чтобы повысить удачу"
 K.text(p,0,bottom,w-(if small then 104 else 214),L.Touch,location,K.muted,16).TextWrapped=true
 button(p,if small then w-100 else w-210,bottom,if small then 100 else 210,L.Touch,if small then "В гараж" else "Перейти в гараж",A.c.Primary,"icon_teleport",c.travel)
 return bottom+L.Row
end
local function tree(c:any,car:V.Car,build:V.Build?,preview:V.Build):number
 local p,w,q=c.host,c.w,c.q
 local small=w<690
 local b=V.branches[q.branch]
 local level=if build then build.levels[b.id] or 0 else 0
 local target=q.tier or math.min(level+1,#V.factors)
 local reason=V.lockReason(build,b,target)
 local cost,parts,stars=V.cost(b,target)
 local balance=c.d.parts.." дет.     "..c.d.stars.." зв."
 K.text(p,0,0,w*.53,36,car.title,K.white,22)
 A.art(p,"parts",w*.54,1,32,32,3)
 K.text(p,w*.54+36,0,w*.46-36,36,balance,K.gold,17).TextXAlignment=Enum.TextXAlignment.Right
 local top=44
 local height=if small then 178 else 284
 local bw=if small then math.floor((w-8)/2) else math.floor(w*.225)
 local pad=if small then 0 else bw+18
 stage(p,pad,top,w-pad*2,height,car,preview)
 local base=if small then top+height+8 else top
 for i,branch in V.branches do
  local left=if small then i%2==1 else i<=5
  local x=if left then 0 else w-bw
  local y=base+(if small then math.floor((i-1)/2) else (i-1)%5)*58
  local n=if build then build.levels[branch.id] or 0 else 0
  local why=V.lockReason(build,branch,n+1)
  local color=if n>=#V.factors then K.mint elseif why then K.line else K.gold
  if not small then
   local sx=if left then bw else x-18
   K.box(p,sx,y+24,18,2,color)
   K.box(p,sx+6,y+22,6,6,color,3)
   if (i<5 and left) or (not left and i<#V.branches) then K.box(p,sx+8,y+25,2,58,color) end
  end
  local node=button(p,x,y,bw,52,branch.title,if i==q.branch then A.c.Primary elseif why then T.Club.Panel else K.raised,branch.id,function()
   q.branch=i q.tier=nil c.draw()
  end)
  local dx=math.floor((bw-56)/#V.factors)
  for j=1,#V.factors do K.box(node,48+(j-1)*dx,43,dx-2,4,if n>=j then K.gold else K.base,2).ZIndex=4 end
  T.addStroke(node,if q.branch==i then K.gold else color,if i==q.branch then 2 else 1,.12)
  A.hint(node,why or (branch.visual.."   /   "..A.cash(V.cost(branch,n+1))))
 end
 local y=base+294
 local tiers=if w>=46*#V.factors then #V.factors else math.ceil(#V.factors/2)
 local step=math.floor(w/tiers)
 for i,tier in V.tierNames do
  local tile=button(p,(i-1)%tiers*step,y+math.floor((i-1)/tiers)*52,step-2,L.Touch,tier,if target==i then K.gold elseif level>=i then A.c.Success else K.raised,nil,function() q.tier=i c.draw() end)
  A.hint(tile,if level>=i then "Куплено" else A.cash(V.cost(b,i)))
 end
 local current=V.statsFor(car,build)[b.stat]
 local projected=current+(target-level)*b.delta
 if tiers<#V.factors then y+=52 end
 local detail=K.surface(p,0,y+52,w,if small then 162 else 108)
 local tw=if small then w-20 else w-242
 K.text(detail,10,5,tw,26,b.title.." "..V.tierNames[target].."   /   "..b.visual,K.white,18)
 K.text(detail,10,32,tw,22,V.stats[b.stat].."    "..current.." > "..projected..V.units[b.stat],K.ice,16)
 K.text(detail,10,56,tw,20,A.cash(cost).."    •    "..parts.." дет.    •    "..stars.." зв.",K.gold,16)
 if not reason and (parts>c.d.parts or stars>c.d.stars) then reason="Заработай детали и звёзды в сезоне" end
 if not reason and cost>c.s.balance then reason="Не хватает рублей" end
 K.text(detail,10,79,tw,22,reason or "Доступно для установки",if reason then K.muted else K.mint,14)
 button(detail,if small then 10 else w-218,if small then 108 else 28,if small then w-20 else 206,L.Tab,if reason then (if level>=target then "Установлено" else "Закрыто") else "Улучшить",A.c.Success,if reason then "icon_lock" else "tune",function() q.tier=nil c.act("upgrade",car.id,b.id,target) end,reason)
 return y+detail.Size.Y.Offset+64
end
return function(c:any):number
 local car=V.cars[c.q.car]
 local build=c.d.cars[car.id]
 if car.product and not c.d.passes[car.product] then build=nil end
 local preview=if build then table.clone(build) else V.preview(car)
 if c.q.paint then preview.paint=c.q.paint end
 return (if c.page=="Garage" then garage else tree)(c,car,build,preview)
end
