--!strict
local map = require(script:WaitForChild("Map") :: ModuleScript)
local function loadAtlas(): Content
 local parts: {string} = {}
 for i=0,map.count-1 do
  parts[i+1]=require(script:WaitForChild("Data"..i) :: ModuleScript)
 end
 local raw=game:GetService("EncodingService"):Base64Decode(buffer.fromstring(table.concat(parts)))
 local size=Vector2.new(map.width,map.height)
 assert(buffer.len(raw)==map.width*map.height*4,"Invalid HUD atlas")
 local image=assert(game:GetService("AssetService"):CreateEditableImage({Size=size}))
 image:WritePixelsBuffer(Vector2.zero,size,raw)
 return Content.fromObject(image)
end
local ok,source=pcall(loadAtlas)
if not ok then warn("ReferenceArt unavailable",source) end
return function(parent:Instance,id:number,x:number,y:number,w:number,h:number,z:number): ImageLabel?
 if not ok then return nil end
 local rect=map.rects[id]
 if not rect then return nil end
 local pic=Instance.new("ImageLabel")
 pic.Name="Illustration"..id
 pic.BackgroundTransparency=1
 pic.ImageContent=source
 pic.ImageRectOffset=Vector2.new(rect[1],rect[2])
 pic.ImageRectSize=Vector2.new(rect[3],rect[4])
 -- Preserve the source aspect ratio and avoid enlarging low-resolution sprites.
 local ratio=math.min(1,w/rect[3],h/rect[4])
 local rw,rh=math.round(rect[3]*ratio),math.round(rect[4]*ratio)
 pic.Position=UDim2.fromOffset(x+math.floor((w-rw)/2),y+math.floor((h-rh)/2))
 pic.Size=UDim2.fromOffset(rw,rh)
 if ratio==1 then pic.ResampleMode=Enum.ResamplerMode.Pixelated end
 pic.ZIndex=z
 local rounded=Instance.new("UICorner")
 rounded.CornerRadius=if id==8 then UDim.new(.48,0) else UDim.new(0,5)
 rounded.Parent=pic
 pic.Parent=parent
 return pic
end
