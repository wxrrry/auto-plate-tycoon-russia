local M={}
local C=require(game.ReplicatedStorage.Shared.Catalog)
function M.update(g,d)
 if not g then return end
 local old=g:FindFirstChild("Showroom")
 if old then old:Destroy() end
 if not d then return end
 local f=Instance.new("Folder") f.Name="Showroom" f.Parent=g
 local origin=g:GetPivot()
 local function block(x,y,z,w,h,l,color,lit)
  local p=Instance.new("Part")
  p.Anchored=true p.CanCollide=false p.Size=Vector3.new(w,h,l)
  p.CFrame=origin*CFrame.new(x,y,z) p.Color=Color3.fromHex(color)
  p.Material=lit and Enum.Material.Neon or Enum.Material.SmoothPlastic
  p.Parent=f return p
 end
 local function sign(part,v,face)
  local gui=Instance.new("SurfaceGui") gui.Face=face gui.CanvasSize=Vector2.new(520,112) gui.Parent=part
  local t=Instance.new("TextLabel") t.Size=UDim2.fromScale(1,1) t.Font=Enum.Font.GothamBold
  t.Text=v.num.." | "..v.reg t.TextScaled=true t.BackgroundColor3=Color3.fromHex("fffef3")
  t.Name="Registration" t.BorderSizePixel=0 t.BorderColor3=Color3.fromHex(C.colors[v.r]) t.Parent=gui
 end
 for i=1,1+d.u[6] do
  origin=g:GetPivot()*CFrame.new(i==1 and 3 or -5, .55,5)
  local paint=i==1 and "225399" or "ab2935"
  block(0,1.42,0,6,1.55,11,paint).CanCollide=true
  block(0,2.95,-.6,5.4,1.55,5.8,"203347").CanCollide=true
  block(0,3.8,-.6,5.55,.18,6,paint)
  block(0,1,5.62,6,.46,.32,"272933")
  block(0,1.75,5.53,3.2,.65,.1,"15202a")
  for _,side in {-1,1} do
   block(side*2.28,1.75,5.55,1.2,.58,.12,"fff1bb",true)
   block(side*2.74,2.98,-.6,.12,1.6,.28,paint)
   for _,z in {-3.45,3.45} do
    block(side*2.73,2.98,z+.01,.16,1.6,.18,paint).CFrame=origin*CFrame.new(side*2.73,2.98,-.6+z*.82)
    block(side*2.78,1,z,.82,2,2,"16191e").Shape=Enum.PartType.Cylinder
    block(side*2.78,1,z,.86,1.23,1.23,"b4bfce").Shape=Enum.PartType.Cylinder
   end
  end
  for _,v in d.items do if v.mount==i then sign(block(0,1.18,5.82,2.5,.5385,.1,"ffffff"),v,Enum.NormalId.Back) end end
 end
 origin=g:GetPivot()
 if d.u[5]>0 then
  for _,x in {-10,10} do
   local light=Instance.new("PointLight") light.Color=Color3.fromHex(x>0 and "ff43ae" or "4adfff")
   light.Brightness=d.u[5] light.Range=14 light.Parent=block(x,9,0,.18,.18,18,x>0 and "ff43ae" or "4adfff",true)
  end
 end
 for _,o in g.PlateStorageRacks:GetChildren() do if o.Name:match("^SamplePlate") then o:Destroy() end end
 for i,v in d.items do
  local slot=g.PlateStorageSlots:FindFirstChild(string.format("Slot_%03d",i))
  if slot and not v.mount then
   local plate=slot:Clone() plate.Size=Vector3.new(1.35,.291,.08) plate.Transparency=0 plate.Parent=f
   sign(plate,v,Enum.NormalId.Front) sign(plate,v,Enum.NormalId.Back)
  end
 end
end
return M
