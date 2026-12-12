-- Small locally built dioramas, no asset loading required.
return function(parent,i)
 local view=Instance.new("ViewportFrame")
 view.BackgroundTransparency=1 view.Size=UDim2.fromScale(1,1)
 view.Ambient=Color3.fromRGB(165,180,210)
 view.LightDirection=Vector3.new(-.6,-1,-.4)
 view.LightColor=Color3.fromRGB(255,235,203)
 view.Parent=parent
 local cam=Instance.new("Camera") cam.FieldOfView=24
 cam.CFrame=CFrame.lookAt(Vector3.new(6,5.6,11),Vector3.new(0,1.8,0))
 cam.Parent=view view.CurrentCamera=cam
 local function part(x,y,z,w,h,l,c,rot)
  local p=Instance.new("Part")
  p.Size=Vector3.new(w,h,l) p.Color=Color3.fromHex(c)
  p.CFrame=CFrame.new(x,y,z)*CFrame.Angles(0,0,math.rad(rot or 0))
  p.Anchored=true p.Parent=view return p
 end
 local steel,dark,orange,ice="8daec6","253448","ff9e22","47e6ff"
 local function sheet(x,y,z,angle)
  part(x,y,z,2.4,.74,.1,"fff4d8",angle)
  for n=-2,2 do part(x+n*.32,y+n*.32*math.sin(math.rad(angle)),z+.07,.18,.38,.04,dark,angle) end
 end
 if i==1 then
  for x=-1,1,2 do for y=-1,1,2 do
   part(x*.56,2.55+y*.55,0,1.45,1.45,1.45,"43cf56").Shape=Enum.PartType.Ball
  end end
  part(.12,1.1,0,.2,2,.2,"48d851",20) sheet(0,.84,1,7)
 elseif i==2 or i==3 then
  for k=-1,1 do sheet(k*1.1,2.4,.1-k*.13,-k*24) end
  if i==2 then
   part(0,1,0,4.7,1.9,2,"955d37")
   for _,x in {-1.5,1.5} do part(x,1,0,.3,2,2.1,dark) part(x,1,1.1,.42,.45,.12,orange) end
  else
   for k=-2,2 do for j=1,3+k do part(k, .18+j*.24,1,.23,1,1,"ffca45",90).Shape=Enum.PartType.Cylinder end end
  end
 elseif i==4 or i==7 then
  for x=-1,1,2 do for z=-1,1,2 do part(x*2.7,1.9,z, .22,3.8,.22,steel) end end
  for n=0,2 do
   part(0,.25+n*1.65,0,5.8,.22,2.3,i==4 and steel or "ce8845")
   if i==4 then sheet(-1.25, .86+n*1.65,1,0) part(1.47,.86+n*1.65,0,1.9,1,1.7,n==1 and orange or "4678ba") end
  end
  if i==7 then part(0,2.8,-1,5.4,1.6,.15,dark)
   for n=-2,2 do part(n,2.8,-.81,.15,1,.15,steel,15) part(n,3.3,-.81,.55,.31,.2,orange,15) end
  end
 elseif i==5 then
  part(0,2,0,6,3,.18,dark)
  for n=-1,1 do part(0,2+n*.88,.15,5.5,.18,.15,n==0 and "ff64be" or ice) end
 elseif i==6 then
  for x=-1,1,2 do
   part(x*3,2,0,.4,4,.65,"328bf1")
   for z=-1,1,2 do part(x*1.75,1.25,z*.97,.5,1.1,1.1,dark).Shape=Enum.PartType.Cylinder end
  end
  part(0,.8,0,6,.22,2.8,orange) part(0,1.83,0,5.6,1,2.3,"e14b35")
  part(0,2.78,0,3,.94,2.2,dark) part(0,3.3,0,3.1,.18,2.3,"e14b35")
 elseif i==8 then
  for x=-1,1,2 do part(x*1.9,2,0,.45,4,1.35,steel) end
  part(0,.4,0,4.6,.65,2.3,dark) part(0,3.7,0,4.6,.82,2.3,orange)
  part(0,2.7,0,.8,1.4,.9,steel) part(0,2,0,2.9,.35,1.5,dark) sheet(0,1.13,1,0)
 else
  part(0,1.95,0,3.9,3.9,2,dark) part(0,2.5,1.1,3.6,1.9,.2,ice)
  for x=-1,1 do part(x*1.1,2.5,1.28,1,1.56,.2,"fff2da") part(x*1.1,2.5,1.43,.25,1,.1,"e24935",-28) end
  part(0,.8,1.1,3,.25,.3,orange) part(2.3,2,0,.25,2,.25,steel)
  part(2.3,3,0,.8,.8,.8,"ff3939").Shape=Enum.PartType.Ball
 end
end
