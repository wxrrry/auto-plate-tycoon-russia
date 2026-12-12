--!strict
local ui = script.Parent.Parent
local Theme = require(ui:WaitForChild("Theme") :: ModuleScript)
local Widgets = require(ui:WaitForChild("Components"):WaitForChild("UiWidgets") :: ModuleScript)
local K = {}
K.base = Color3.fromHex("192B3D")
K.raised = Color3.fromHex("31485E")
K.line = Color3.fromHex("637D92")
K.muted = Color3.fromHex("BED0DF")
K.white = Color3.fromHex("F6FAFF")
K.gold = Color3.fromHex("FFD16A")
K.mint = Color3.fromHex("78E9B3")
K.ice = Color3.fromHex("7CD6FF")

function K.box(parent:Instance,x:number,y:number,w:number,h:number,bg:Color3,r:number?,edge:Color3?):Frame
	local a=Instance.new("Frame")
	a.BorderSizePixel=0
	a.BackgroundColor3=bg
	a.Position=UDim2.fromOffset(x,y)
	a.Size=UDim2.fromOffset(w,h)
	if r and r>0 then Theme.addCorner(a,UDim.new(0,r)) end
	if edge then Theme.addStroke(a,edge,1.3,.16) end
	a.Parent=parent
	return a
end

function K.surface(parent:Instance,x:number,y:number,w:number,h:number):Frame
	local a=K.box(parent,x,y,w,h,K.white,13,K.line)
	local g=Instance.new("UIGradient")
	g.Color=ColorSequence.new(Color3.fromHex("2B4257"),Color3.fromHex("12202F"))
	g.Rotation=80
	g.Parent=a
	return a
end

function K.text(parent:Instance,x:number,y:number,w:number,h:number,str:string,col:Color3,size:number,center:boolean?):TextLabel
	local t=Instance.new("TextLabel")
	t.Text=str
	t.BackgroundTransparency=1
	t.Position=UDim2.fromOffset(x,y)
	t.Size=UDim2.fromOffset(w,h)
	t.Font=if size>=18 then Enum.Font.GothamBlack else Enum.Font.GothamBold
	t.TextColor3=col
	t.TextXAlignment=if center then Enum.TextXAlignment.Center else Enum.TextXAlignment.Left
	t.TextScaled=true
	local cap=Instance.new("UITextSizeConstraint")
	cap.MaxTextSize=size
	cap.Parent=t
	t.Parent=parent
	return t
end

function K.button(parent:Instance,x:number,y:number,w:number,h:number,name:string,bg:Color3,cb:()->()):TextButton
	local a=Widgets.createButton({name="Action",size=UDim2.fromOffset(w,h),text=name,textSize=14,
		bgColor=bg,borderColor=bg:Lerp(K.white,.24),textColor=if bg==K.gold then K.base else K.white})
	a.button.Position=UDim2.fromOffset(x,y)
	a.button.Parent=parent
	a.button.Activated:Connect(cb)
	return a.button
end

function K.avatar(parent:Instance,id:number,x:number,y:number,size:number)
	local a=Instance.new("ImageLabel")
	a.BackgroundColor3=K.raised
	a.Image="rbxthumb://type=AvatarHeadShot&id="..id.."&w=100&h=100"
	a.Size=UDim2.fromOffset(size,size)
	a.Position=UDim2.fromOffset(x,y)
	Theme.addCorner(a,UDim.new(.5,0))
	Theme.addStroke(a,K.line,1,.1)
	a.Parent=parent
end
return K
