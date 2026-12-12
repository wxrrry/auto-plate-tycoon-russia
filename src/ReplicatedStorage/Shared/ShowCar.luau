--!strict
-- The same local coordinate system is used in the showroom and the owner's bay.
local V=require(script.Parent.Config.Vehicles)
local Car={}
local vec=Vector3.new
local at,rotate=CFrame.new,CFrame.Angles
local dark,chrome,glass=Color3.fromHex("151D28"),Color3.fromHex("BBCBDC"),Color3.fromHex("243D55")
local ice,light,red,gold=Color3.fromHex("5DE8FF"),Color3.fromHex("FFF8DC"),Color3.fromHex("FF3726"),Color3.fromHex("FFBA31")
local metal,neon=Enum.Material.Metal,Enum.Material.Neon
function Car.build(parent:Instance,base:CFrame,spec:V.Car,build:V.Build,stage:boolean):Model
 local model=Instance.new("Model")
 model.Name="OwnerShowcaseCar"
 local function part(name:string,size:Vector3,cf:CFrame,color:Color3,material:Enum.Material?,round:boolean?):Part
  local p=Instance.new("Part")
  p.Name=name
  p.Anchored=true
  p.CanTouch=false
  p.CanCollide=not stage and name=="Body"
  p.CanQuery=p.CanCollide
  p.Material=material or Enum.Material.SmoothPlastic
  if round then p.Shape=Enum.PartType.Cylinder end
  p.Size=size
  p.CFrame=base*cf
  p.Color=color
  p.Reflectance=if material==metal then .16 else 0
  p.Parent=model
  return p
 end
 local l=build.levels
 local paint=Color3.fromHex(V.paints[build.paint])
 local suv=spec.body=="suv"
 local sport=spec.body=="touring"
 local hatch=spec.body=="hatch" or spec.body=="rally"
 local rim=l.grip or 0
 local radius=if suv then 1.04 else .88
 local h=(if suv then .29 elseif sport then -.08 else 0)-(l.suspension or 0)*.036
 local rear=if hatch then -3.88 else -4.92
 local back=if suv or hatch then rear+.49 else -2.72
 local top=if suv then 3.91 elseif sport then 3.08 else 3.44
 local height=top-2.04
 local mid=(back+1.65)/2
 local depth=1.65-back
 local function body(x:number,y:number,z:number):CFrame return at(x,y+h,z) end
 model.PrimaryPart=part("Body",vec(4.62,1.26,5-rear),body(0,1.38,(rear+5)/2),paint)
 part("Belt",vec(4.69,.09,5-rear),body(0,1.92,(rear+5)/2),chrome,metal)
 part("Hood",vec(4.46,.17,2.53),body(0,2.035,3.7)*rotate(.035,0,0),paint)
 part("Glass",vec(4.17,height,depth),body(0,2.04+height/2,mid),glass,metal)
 part("Roof",vec(4.31,.16,depth+.19),body(0,top,mid),paint)
 part("Windshield",vec(4.18,height*1.24,.15),body(0,2.04+height/2,1.65+height*.34)*rotate(-.61,0,0),glass,metal)
 part("RearWindow",vec(4.14,height*1.07,.15),body(0,2.04+height/2,back-height*.18)*rotate(.35,0,0),glass,metal)
 part("Grille",vec(4.56,.63,.1),body(0,1.57,5),dark)
 for i=1,4 do part("Fin",vec(2.12,.044,.08),body(0,1.21+i*.14,5.06),chrome,metal) end
 part("Badge",vec(.24,.24,.08),body(0,1.58,5.12)*rotate(0,0,.785),gold,metal)
 for _,z in {5.03,rear} do part("Bumper",vec(4.71,.29,.26),body(0,1.03,z),dark,metal) end
 for _,s in {-1,1} do
  for _,z in {mid,back,1.65} do
   local r=if z==mid then 0 elseif z==back then .35 else -.61
   part("Pillar",vec(.135,height/math.cos(r),.17),body(s*2.1,2.04+height/2,z-height*.5*math.tan(r))*rotate(r,0,0),if z==mid then dark else paint)
  end
  part("Mirror",vec(.47,.24,.31),body(s*2.37,2.28,1.71),paint)
  part("Trim",vec(.05,.095,4.14),body(s*2.33,1.31,.17),dark)
  part("Grip",vec(.07,.1,.44),body(s*2.34,1.77,mid+.34),chrome,metal)
  part("Headlamp",vec(1,.41,.13),body(s*1.68,1.59,5.065),if l.electronics then ice else light,neon)
  part("Tail",vec(1.33,.46,.09),body(s*1.56,1.56,rear-.025),red,neon)
  part("Signal",vec(.17,.42,.12),body(s*2.21,1.59,5.07),gold,neon)
  for _,z in {rear+1.45,3.27} do
   local axle=at(s*2.21,radius,z)
   local wheel=2*radius
   part("Tyre",vec(.67,wheel,wheel),axle,dark,Enum.Material.Rubber,true)
   part("Rim",vec(.06,wheel*.72,wheel*.72),axle*at(.34*s,0,0),chrome,metal,true)
   part("Hub",vec(.06,wheel*.61,wheel*.61),axle*at(.38*s,0,0),dark,metal,true)
   for i=1,3+rim do
    part("Spoke",vec(.05,wheel*.58,.087),axle*at(.42*s,0,0)*rotate(math.pi*i/(3+rim),0,0),if rim>3 then gold else chrome,metal)
   end
   part("Cap",vec(.07,.28,.28),axle*at(.46*s,0,0),paint,metal,true)
  end
  if suv then part("Rail",vec(.11,.15,depth),body(s*1.7,top+.15,mid),chrome,metal) end
  if l.transmission then part("Skirt",vec(.18,.13+l.transmission*.035,3.97),body(s*2.35,.8,.42),dark,metal) end
  if l.turbo then part("Exhaust",vec(.49+l.turbo*.1,.26,.26),body(s*1.58,.74,rear)*rotate(0,math.pi/2,0),chrome,metal,true) end
  if l.nitro then part("Nozzle",vec(.5+l.nitro*.12,.16,.16),body(s*1.58,.74,rear-.06)*rotate(0,math.pi/2,0),ice,neon,true) end
  if l.electronics then part("LED",vec(.12,.06,l.electronics*.64),body(s*2.34,.72,.44),ice,neon) end
  if l.special then
   for _,p in {{top+.086,mid,depth},{2.14,3.69,2.4}} do
    part("Stripe",vec(.18+l.special*.085,.035,p[3]),body(s*.54,p[1],p[2])*rotate(if p[1]<3 then .035 else 0,0,0),gold)
   end
  end
 end
 for i=1,l.engine or 0 do part("Vent",vec(1.64,.11,.14),body(0,2.18-i*.009,2.65+i*.23),dark) end
 if l.aero or spec.body=="rally" then
  local lift=.33+(l.aero or 0)*.088
  local y=if hatch or suv then top else 2
  for _,s in {-1,1} do part("Bracket",vec(.14,lift,.23),body(s*1.51,y+lift/2,rear+.46),dark) end
  part("Spoiler",vec(4.75,.15,.65),body(0,y+lift,rear+.46),paint)
 end
 if stage then
  for i,t in {{13.7,dark},{13.52,gold},{13.31,dark},{12.7,chrome},{12.61,glass}} do
   part("Podium",vec(.12,t[1],t[1]),at(0,-.56+i*.098,0)*rotate(0,0,math.pi/2),t[2],if i==2 then neon else metal,true)
  end
 end
 model.Parent=parent
 return model
end
return Car
