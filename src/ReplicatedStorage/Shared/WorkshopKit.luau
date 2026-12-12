--!strict
-- All geometry is in the bay's local coordinates. The same kit is used in the world and the preview.
local Config=require(script.Parent.Config.Workshop)
local Kit={}
local vec,at,rot=Vector3.new,CFrame.new,CFrame.Angles
local metal,led,mat,plate=Enum.Material.Metal,Enum.Material.Neon,Enum.Material.SmoothPlastic,Enum.Material.DiamondPlate
local function hex(s:string):Color3 return Color3.fromHex(s) end
local ink,steel,graphite,silver=hex("101824"),hex("35465A"),hex("1D2D40"),hex("9EB4C8")
local white,amber,ice,ruby,brass=hex("EDFAFF"),hex("FFAB23"),hex("67DFFF"),hex("CC342D"),hex("E9AD42")
local oak=hex("C08349")
Kit.ink=ink
Kit.amber=amber
Kit.steel=steel
Kit.white=white
Kit.liftStroke={0,1.3,2.85}
function Kit.accent(number:string):Color3
 local n=tonumber(number) or 45
 return if n>=61 then ice elseif n>=53 then hex("FF6847") else amber
end
type Place=(string,number,number,number,number,number,number,Color3,Enum.Material?,CFrame?,Enum.PartType?)->Part
local function maker(parent:Instance,cf:CFrame):Place
 return function(name,x,y,z,w,h,d,color,material,turn,shape)
  local p=Instance.new("Part")
  p.Name=name
  if shape then p.Shape=shape end
  p.Size=vec(w,h,d)
  p.CFrame=cf*at(x,y,z)*(turn or CFrame.identity)
  p.Anchored=true
  p.CanCollide=false
  p.CanTouch=false
  p.CanQuery=false
  p.CastShadow=false
  p.Material=material or metal
  p.Color=color
  p.TopSurface=Enum.SurfaceType.Smooth
  p.BottomSurface=Enum.SurfaceType.Smooth
  p.Parent=parent
  return p
 end
end
local function sign(part:Part,text:string,fg:Color3,bg:Color3,face:Enum.NormalId?)
 local gui=Instance.new("SurfaceGui")
 gui.Name="Enamel"
 gui.Face=face or Enum.NormalId.Back
 gui.Adornee=part
 gui.SizingMode=Enum.SurfaceGuiSizingMode.PixelsPerStud
 gui.PixelsPerStud=52
 gui.LightInfluence=.18
 gui.MaxDistance=85
 gui.Parent=part
 local label=Instance.new("TextLabel")
 label.Size=UDim2.fromScale(1,1)
 label.BackgroundColor3=bg
 label.BorderSizePixel=0
 label.TextColor3=fg
 label.Font=Enum.Font.GothamBlack
 label.TextScaled=true
 label.Text=text
 label.Parent=gui
end
local function spill(p:Part,color:Color3,power:number,radius:number)
 local light=Instance.new("PointLight")
 light.Color=color light.Range=radius light.Brightness=power light.Shadows=false
 light.Parent=p
end

function Kit.gate(leaf:Model,center:CFrame,accent:Color3)
 local put=maker(leaf,center)
 put("WindowRubber",0,2.83,.14,7.44,1.84,.12,ink)
 for _,x in {-1.78,1.78} do
  put("SmokedPane",x,2.83,.23,3.38,1.46,.08,hex("2F5066"),Enum.Material.Glass)
  put("GlassCatch",x,3.46,.28,3.36,.065,.045,ice,led)
  put("Reflection",x-.69,2.82,.285,.28,1.46,.035,hex("54778D"),mat,rot(0,0,-.4))
 end
 put("DoorPinstripe",0,1.49,.145,8.2,.25,.07,accent,mat)
 put("DoorSill",0,-3.52,.14,8.2,.09,.07,silver)
end

-- Permanent details remain visible on vacant plots.
function Kit.base(garage:Model,number:string)
 local root=Instance.new("Folder")
 root.Name="WorkshopShell"
 local put=maker(root,CFrame.identity)
 local a=Kit.accent(number)
 for _,s in {-1,1} do
  put("PillarCap",14.4*s,7.58,17.17,.71,14.06,.22,graphite)
  put("LintelWing",9.6*s,12.37,17.12,8.4,1.86,.24,graphite)
  put("WingInset",9.6*s,12.39,17.28,7.8,1.26,.1,ink)
  for i=0,2 do
   put("FasciaChevron",s*(7+i*.85),12.38,17.36,.48,1.08,.08,a,mat,rot(0,0,-s*.42))
  end
  put("ThresholdLamp",s*8.83,6.1,17.11,.36,9.1,.21,graphite)
  put("ThresholdLight",s*8.83,8.79,17.23,.14,3.38,.05,white,led)
  put("CornerGuard",s*8.83,2.84,17.23,.28,2.43,.05,a)
  -- A continuous shoulder line ties the computer, the racks and the workbench together.
  put("ServiceRail",s*13.85,10.48,0,.22,.52,32,graphite)
  put("RailTrim",s*13.72,10.42,0,.045,.11,32,a,mat)
  put("CeilingCarrier",s*5.2,12.18,1.85,.37,.46,28.3,steel)
  put("BayLine",s*3.48,.564,0,.095,.023,12.8,silver,mat)
  put("WheelStop",s*2.15,.66,-5.66,1.6,.21,.38,ink,plate)
  put("StopMarker",s*2.15,.78,-5.66,1.12,.038,.28,a,mat)
 end
 put("DoorBrow",0,10.97,17.23,18.3,.43,.42,graphite)
 put("DoorLight",0,10.96,17.46,15.88,.085,.05,white,led)
 put("CarrierEnd",0,12.2,-12.22,10.75,.39,.2,graphite)
 -- Back-wall exhaust stack and apron clear of the stairway.
 put("Extractor",-8.52,10.05,-15.73,6.18,2.52,.46,graphite)
 for j=-2,2 do
  put("Louver",-8.52,10.05+j*.38,-15.45,5.57,.14,.31,silver,metal,rot(.34,0,0))
 end
 put("ExhaustLine",-8.52,8.69,-15.77,6.18,.16,.28,a,mat)
 for _,z in {-15.26,-13.7} do
  put("CompressorFoot",-3.8,.74,z,1.14,.38,.28,ink)
 end
 put("StationTrim",-11.77,3.05,12.4,.09,.15,4.6,a)
 put("StationHood",-13.42,7.48,12.45,1.06,.15,5.08,steel)
 put("StationLED",-13.18,7.38,12.45,.52,.08,4.8,ice,led)
 sign(put("StationSign",-13.88,8.25,12.45,.18,.88,4.9,ink),"ТЕРМИНАЛ",ice,ink,Enum.NormalId.Right)
 sign(put("ShopLegend",4.45,10.24,-15.86,14.5,1.78,.22,ink),"ГСК    /    МАСТЕРСКАЯ    "..number,white,ink)
 put("ShopUnderline",4.45,9.28,-15.86,14.5,.1,.22,a,led)
 local board=put("WorkshopBoard",-11.18,6.16,17.16,3.36,1.58,.32,ink)
 sign(board,"МОЙ БОКС",ink,a)
 put("BoardCasing",-11.18,5.25,17.18,3.36,.28,.38,steel)
 put("BoardLED",-11.18,5.26,17.38,2.9,.08,.04,ice,led)
 root.Parent=garage
end

local function front(put:Place,l:number,a:Color3)
 for _,s in {-1,1} do
  put("SteelPost",s*9.39,5.7,17.15,.62,10.28,.3,steel)
  put("PostFlute",s*9.39,5.7,17.32,.16,9.82,.06,silver)
  put("UprightLamp",s*14.4,7.5,17.32,.17,12.82,.09,a,led)
  if l>=2 then
   put("Bracket",s*11.1,12.18,18.32,.26,.25,3.44,ink,metal,rot(-.72,0,0))
   put("AwningFill",s*8.85,13.16,18.68,6.4,.1,.19,white,led)
  end
  if l>=3 then
   for j=0,2 do put("CrownFlash",s*(6.36+j*.69),14.02,20.15,.38,.77,.1,a,led,rot(0,0,-s*.5)) end
  end
 end
 if l>=2 then
  put("Awning",0,13.45,18.52,25.64,.42,3.04,graphite).CastShadow=true
  put("AwningLip",0,13.51,20.08,25.86,.18,.13,a,led)
  put("AwningDrip",0,13.24,20.06,25.86,.15,.13,ink)
 end
 if l>=3 then
  sign(put("Crown",0,14.07,20,10.64,1.08,.32,ink),"ГСК    /    ТЮНИНГ",white,ink)
  put("CrownRail",0,14.02,19.92,16.9,1.0,.38,ink)
  put("CrownAccent",0,14.57,19.96,17,.11,.44,a,led)
 end
end
local function floor(put:Place,l:number,a:Color3)
 for _,s in {-1,1} do
  put("Guide",s*3.82,.566,.4,.24,.03,14.8,a,mat)
  put("EndGuide",s*3.12,.566,7.95,1.64,.03,.24,a,mat)
  if l>=2 then
   put("ServiceTile",s*5.27,.568,1.06,2.48,.034,17.4,graphite,plate)
   put("TileEdge",s*6.52,.568,1.06,.13,.034,17.4,steel)
   for i=-3,4 do put("Joint",s*5.27,.589,i*2,2.48,.018,.055,ink,mat) end
  end
  if l>=3 then
   put("FloorGlow",s*3.6,.573,0,.07,.032,12.8,ice,led)
   for i=1,5 do put("PitArrow",s*5.2,.607,3+i*.93,1.77,.028,.44,a,mat,rot(0,s*.33,0)) end
   put("LandingMark",s*2.8,.565,13.85,4.35,.028,.18,white,mat)
  end
 end
end
local function light(put:Place,l:number,a:Color3)
 for _,s in {-1,1} do
  put("LongDiffuser",s*5.2,11.89,1,.28,.14,26,white,led)
  if l>=3 then
   local lamp=put("Wash",s*13.71,10.16,0,.16,.13,30,if s==1 then a else ice,led)
   spill(lamp,if s==1 then a else ice,1.32,14)
  end
 end
 if l>=2 then
  -- Regular point-up hexagons in the horizontal plane. Shared edges occur only once.
  local r=2.74
  local span=math.sqrt(3)*r
  for i=-1,1 do
   local z=span*i
   put("CeilingTruss",0,11.99,z,10.52,.24,.16,graphite)
   for k=0,5 do
    if i>-1 and k==4 then continue end
    local angle=(k+.5)*math.pi/3
    local x=math.cos(angle)*span/2
    local mid=z+math.sin(angle)*span/2
    local turn=rot(0,-angle,0)
    put("HoneycombFrame",x,11.8,mid,.29,.21,r+.09,ink,metal,turn)
    put("HoneycombTube",x,11.66,mid,.17,.1,r+.065,if l==3 and i~=0 then ice else white,led,turn)
   end
  end
 end
end
local function bench(put:Place,l:number,a:Color3)
 put("ToolCabinet",1.76,2.28,-14.35,3.22,1.84,1.94,ruby)
 for i=0,2 do
  put("Drawer",1.76,1.72+i*.54,-13.35,3.05,.47,.12,graphite)
  put("Pull",1.76,1.8+i*.54,-13.26,2.7,.08,.08,silver)
 end
 if l>=2 then
  put("CabinetTop",1.74,7.8,-15.24,4.46,.91,1.47,steel)
  put("TaskLight",1.74,7.3,-14.86,4.24,.11,.51,white,led)
  for i=0,4 do
   put("Bin",.04+i*.85,7.83,-14.46,.76,.62,.18,if i%2==0 then a else ruby)
   put("BinPull",.04+i*.85,7.85,-14.34,.4,.12,.08,ink)
  end
  put("BenchEdge",1.75,3.36,-13.16,4.2,.16,.085,a)
 end
 if l>=3 then
  put("MachineBase",7.44,1.96,-10.51,4.5,2.82,2.72,graphite,plate)
  put("MachineBed",7.44,3.42,-10.51,4.7,.23,2.85,silver)
  put("BedClamp",7.44,3.6,-10.47,3.15,.16,1.35,steel)
  for _,s in {-1,1} do put("GuidePost",7.44+s*1.84,4.85,-10.6,.34,2.8,1.38,steel) end
  put("Bridge",7.44,6.18,-10.6,4.54,.72,1.85,a)
  put("Carriage",7.06,5.48,-10.45,1.08,1.03,1.15,graphite)
  put("MillHead",7.06,4.63,-10.45,.98,.46,.46,silver,metal,rot(0,0,math.pi/2),Enum.PartType.Cylinder)
  put("Coolant",7.44,5.76,-9.89,3.14,.095,.18,ice,led)
  sign(put("CNC",7.44,2.02,-9.12,3,.75,.1,ink),"ГСК   /   ЧПУ",white,ink)
 end
end
local function gallery(put:Place,l:number,a:Color3)
 for _,s in {-1,1} do
  put("GalleryEdge",-13.79,6.35,3+s*7.3,.3,4.32,.22,graphite)
  put("Uplight",-13.61,6.36,3+s*7.3,.065,3.84,.1,if l>=2 then amber else ice,led)
 end
 put("DisplaySill",-13.54,4.32,3,.88,.18,14.82,ink)
 put("DisplayBand",-13.09,4.32,3,.05,.08,14.65,a,led)
 if l>=2 then
  for _,y in {4.56,6.4,8.22} do put("BrassTrim",-13.78,y,3,.17,.105,14.47,brass) end
  for _,z in {.6,5.4} do put("Divider",-13.79,6.36,z,.16,3.55,.09,brass) end
 end
 if l>=3 then
  put("CupShelf",-13.21,2.06,3,1.5,.2,9.65,oak,Enum.Material.Wood)
  for _,z in {-.36,3,6.36} do
   put("Bracket",-13.77,1.54,z,.32,1,.48,ink)
   put("Pedestal",-13.05,2.31,z,.81,.3,.81,ink)
   put("Stem",-13.05,2.72,z,.58,.21,.21,brass,metal,rot(0,0,math.pi/2),Enum.PartType.Cylinder)
   put("Cup",-13.05,3.13,z,.88,.88,.88,brass,metal,nil,Enum.PartType.Ball)
   put("Rim",-13.05,3.47,z,.16,1.02,1.02,amber,metal,rot(0,0,math.pi/2),Enum.PartType.Cylinder)
   for _,s in {-1,1} do put("Ear",-13.05,3.13,z+s*.48,.18,.52,.12,brass,metal,rot(s*.4,0,0)) end
  end
 end
end
local function lift(parent:Instance,origin:CFrame,l:number,a:Color3)
 local put=maker(parent,origin)
 local deck=Instance.new("Model")
 deck.Name="LiftDeck"
 local rail=maker(deck,origin)
 for _,s in {-1,1} do
  local x=s*2.22
  rail("Ramp",x,.724,0,1.34,.205,11.2,steel,plate)
  rail("DeckTrim",x+s*.68,.733,0,.09,.162,11.2,a)
  for _,dir in {-1,1} do
   rail("Approach",x,.67,dir*6.06,1.34,.125,1.02,steel,plate,rot(dir*.19,0,0))
  end
  if l>=2 then
   local post=s*4.28
   put("AnchorFoot",post,.652,-1.45,1.5,.204,2.15,ink)
   put("Column",post,4.86,-1.45,.76,8.31,1.07,hex("225CA0"))
   put("Piston",post-s*.415,4.66,-1.45,.14,7.68,.74,silver)
   put("Cap",post,9.08,-1.45,1,.22,1.25,ink)
   put("PostReflector",post,7.72,-.9,.41,1.84,.05,white,led)
   rail("Slide",post-s*.54,1.13,-1.45,.29,1.12,1,ink)
   rail("Support",s*2.96,.736,-1.45,1.62,.205,.8,amber)
  end
 end
 if l>=2 then
  put("Controls",4.28,4.04,-.68,.82,1.28,.47,ink)
  put("Status",4.28,4.3,-.425,.56,.27,.06,ice,led)
 end
 if l==3 then
  put("Overhead",0,9.44,-1.45,9.51,.59,1.22,hex("225CA0"))
  put("Strip",0,9.096,-1.45,7.5,.12,.43,white,led)
  sign(put("LiftName",0,9.44,-.8,4.72,.5,.1,ink),"ГСК    /    PRO",amber,ink)
 end
 deck.WorldPivot=origin
 deck:PivotTo(origin*at(0,Kit.liftStroke[l],0))
 deck.Parent=parent
end
local installers:{[string]:(Place,number,Color3)->()}={front=front,floor=floor,bench=bench,light=light,gallery=gallery}
function Kit.apply(garage:Model,origin:CFrame,levels:Config.LevelsMap,number:string)
 local accent=Kit.accent(number)
 for _,zone in Config.zones do
  local id=zone.id
  local level=levels[id] or 0
  local name="Renovation_"..id
  local old=garage:FindFirstChild(name)
  if old and old:GetAttribute("Tier")==level then continue end
  if old then old:Destroy() end
  if level==0 then continue end
  local group=Instance.new("Folder")
  group.Name=name
  group:SetAttribute("Tier",level)
  if id=="lift" then lift(group,origin,level,accent)
  else installers[id](maker(group,origin),level,accent) end
  group.Parent=garage
 end
 local label=garage:FindFirstChild("WorkshopRank",true)
 if label and label:IsA("TextLabel") then label.Text="УР. "..Config.rank(levels) end
end
return Kit
