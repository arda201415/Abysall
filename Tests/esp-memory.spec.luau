-- source: Components/ESP.luau
-- Exercises resource ownership, not native Roblox/process memory or GC timing.

local Passed = 0
local function test(Name, Run)
	local Ok, Err = pcall(Run)
	assert(Ok, Name .. ": " .. tostring(Err))
	Passed += 1
end

local function count(Values)
	local Total = 0
	for _ in pairs(Values) do Total += 1 end
	return Total
end

local ObjectTables = {
	"Objects", "TotalObjects", "ElementsEnabled", "TransparencyEnabled", "Highlights", "Labels",
	"Frames", "Lines", "ArrowsTable", "ColorTable", "TextTable", "ConnectionsTable", "ErrorCount",
}

local function empty(Library)
	for _, Name in ipairs(ObjectTables) do
		assert(next(Library[Name]) == nil, "retained " .. Name)
	end
end

local Vector = {}
local function vector(X, Y, Z)
	return setmetatable({ X = X or 0, Y = Y or 0, Z = Z or 0 }, Vector)
end
function Vector.__index(Self, Name)
	if Name == "Magnitude" then return math.sqrt(Self.X ^ 2 + Self.Y ^ 2 + Self.Z ^ 2) end
	if Name == "Unit" then
		local Length = Self.Magnitude
		return Length == 0 and vector() or Self / Length
	end
	return Vector[Name]
end
function Vector.__add(A, B) return vector(A.X + B.X, A.Y + B.Y, A.Z + B.Z) end
function Vector.__sub(A, B) return vector(A.X - B.X, A.Y - B.Y, A.Z - B.Z) end
function Vector.__unm(A) return vector(-A.X, -A.Y, -A.Z) end
function Vector.__mul(A, B) return vector(A.X * B, A.Y * B, A.Z * B) end
function Vector.__div(A, B) return vector(A.X / B, A.Y / B, A.Z / B) end
function Vector:Dot(B) return self.X * B.X + self.Y * B.Y + self.Z * B.Z end

local function makeESP()
	local State = {
		Now = 0, Instances = {}, Connections = {}, Tweens = {}, Tasks = {}, Globals = {}, Warnings = {},
		CreatedTweens = 0, CancelledTweens = 0, DestroyedTweens = 0, CreatedConnections = {},
	}
	local function signal(Name)
		local Signal = { Connections = {} }
		function Signal:Connect(Callback)
			local Connection = { Connected = true, Callback = Callback, SignalName = Name }
			function Connection:Disconnect()
				self.Connected, self.Callback = false, nil
				Signal.Connections[self], State.Connections[self] = nil, nil
			end
			self.Connections[Connection], State.Connections[Connection] = true, true
			State.CreatedConnections[Name] = (State.CreatedConnections[Name] or 0) + 1
			return Connection
		end
		function Signal:Once(Callback)
			local Connection
			Connection = self:Connect(function(...)
				Connection:Disconnect()
				Callback(...)
			end)
			return Connection
		end
		function Signal:Fire(...)
			local Snapshot = {}
			for Connection in pairs(self.Connections) do table.insert(Snapshot, Connection) end
			for _, Connection in ipairs(Snapshot) do
				if Connection.Connected then Connection.Callback(...) end
			end
		end
		function Signal:DisconnectAll()
			for Connection in pairs(self.Connections) do Connection:Disconnect() end
		end
		return Signal
	end

	local Methods, InstanceMeta = {}, {}
	local function instance(Class, Parent)
		local Object = setmetatable({
			ClassName = Class, Children = {}, Destroyed = false, RenderCount = 0,
			Position = vector(10, 20, 30),
		}, InstanceMeta)
		State.Instances[Object] = true
		Object.Parent = Parent
		return Object
	end
	function InstanceMeta.__index(Self, Name)
		if Name == "Parent" then return rawget(Self, "_Parent") end
		return Methods[Name]
	end
	function InstanceMeta.__newindex(Self, Name, Value)
		if Name == "Parent" then
			local Previous = rawget(Self, "_Parent")
			if Previous then Previous.Children[Self] = nil end
			rawset(Self, "_Parent", Value)
			if Value then Value.Children[Self] = true end
		else
			rawset(Self, Name, Value)
		end
	end
	function Methods:IsA(Name)
		return self.ClassName == Name or (self.ClassName == "Part" and Name == "BasePart")
	end
	function Methods:IsDescendantOf(Ancestor)
		local Parent = self.Parent
		while Parent do
			if Parent == Ancestor then return true end
			Parent = Parent.Parent
		end
		return false
	end
	function Methods:GetPivot()
		self.RenderCount += 1
		assert(not self.FailRender, "simulated object render failure")
		assert(not self.Destroyed, "rendered destroyed target")
		return { Position = self.Position }
	end
	function Methods:Destroy()
		if self.Destroyed then return end
		self.Destroyed = true
		while next(self.Children) do next(self.Children):Destroy() end
		self.Parent = nil
		State.Instances[self] = nil
	end
	function Methods:Clone()
		local Copy = instance(self.ClassName)
		for Name, Value in pairs(self) do
			if Name ~= "Children" and Name ~= "_Parent" then Copy[Name] = Value end
		end
		for Child in pairs(self.Children) do Child:Clone().Parent = Copy end
		return Copy
	end

	local Game = instance("DataModel")
	local World = instance("Workspace", Game)
	local Hidden = instance("Folder")
	local CameraChanged, Heartbeat, RenderStepped = signal("Camera"), signal("Heartbeat"), signal("Rainbow")
	local Camera = {
		CFrame = { Position = vector(), LookVector = vector(0, 0, -1) },
		ViewportSize = vector(800, 600), ScreenPoint = vector(640, 360, 10), OnScreen = true,
		WorldToViewportPoint = function(Self) return Self.ScreenPoint, Self.OnScreen end,
	}
	World.CurrentCamera = Camera
	function World:GetPropertyChangedSignal() return CameraChanged end
	local Services = {
		Players = { LocalPlayer = { GetMouse = function() return { X = 15 } end } },
		CoreGui = instance("CoreGui"),
		RunService = { Heartbeat = Heartbeat, RenderStepped = RenderStepped },
		UserInputService = { GetMouseLocation = function() return vector(15, 20) end },
		TweenService = {},
	}
	function Game:GetService(Name) return Services[Name] end
	function Services.TweenService:Create(Target, Info, Props)
		local Tween = { Target = Target, Props = Props, Duration = Info.Time, Completed = signal("Tween") }
		State.CreatedTweens += 1
		State.Tweens[Tween] = true
		function Tween:Play()
			self.Playing, self.FinishAt = true, State.Now + self.Duration
		end
		function Tween:Cancel()
			State.CancelledTweens += 1
			self.Playing = false
			-- Roblox cancellation also fires Completed; disconnected owners must stay inert.
			self.Completed:Fire("Cancelled")
		end
		function Tween:Destroy()
			assert(not self.Destroyed, "tween destroyed twice")
			self.Destroyed, self.Playing = true, false
			self.Completed:DisconnectAll()
			self.Target, self.Props = nil, nil
			State.Tweens[self] = nil
			State.DestroyedTweens += 1
		end
		function Tween:Complete()
			assert(not self.Target.Destroyed, "live tween retained destroyed GUI")
			for Name, Value in pairs(self.Props) do self.Target[Name] = Value end
			self.Playing = false
			self.Completed:Fire("Completed")
		end
		return Tween
	end

	local function schedule(Kind, Delay, Callback)
		local Task = { Kind = Kind, At = State.Now + Delay, Callback = Callback }
		State.Tasks[Task] = true
		return Task
	end
	local function resume(Task)
		local Callback = Task.Callback
		Task.Callback, State.Tasks[Task] = nil, nil
		if Callback then Callback() end
	end
	local function udim2(XS, XO, YS, YO)
		return { X = { Scale = XS, Offset = XO }, Y = { Scale = YS, Offset = YO } }
	end
	local Env = {
		game = Game, workspace = World, getgenv = function() return State.Globals end,
		gethui = function() return Hidden end, Instance = { new = instance },
		Enum = {
			Font = { RobotoCondensed = "font" }, EasingStyle = { Quad = "quad" },
			HighlightDepthMode = { AlwaysOnTop = "always" }, ApplyStrokeMode = { Border = "border" },
		},
		Color3 = { new = vector, fromRGB = vector, fromHSV = vector },
		Vector2 = { new = vector }, TweenInfo = { new = function(Time) return { Time = Time } end },
		UDim2 = { new = udim2, fromScale = function(X, Y) return udim2(X, 0, Y, 0) end },
		warn = function(Message) table.insert(State.Warnings, Message) end,
		task = {
			spawn = function(Callback) return schedule("worker", 0, Callback) end,
			delay = function(Delay, Callback) return schedule("timer", Delay, Callback) end,
			cancel = function(Task)
				assert(State.Tasks[Task], "task already finished")
				Task.Callback, State.Tasks[Task] = nil, nil
			end,
		},
	}
	function State:Target(Parent) return instance("Part", Parent or World) end
	function State:Room() return instance("Model", World) end
	function State:Pending(Kind)
		local Total = 0
		for Task in pairs(self.Tasks) do
			if Kind == nil or Task.Kind == Kind then Total += 1 end
		end
		return Total
	end
	function State:Callbacks(Kind)
		local Callbacks = {}
		if Kind == "tween" then
			for Connection in pairs(self.Connections) do
				if Connection.SignalName == "Tween" then table.insert(Callbacks, Connection.Callback) end
			end
		else
			for Task in pairs(self.Tasks) do
				if Task.Kind == Kind then table.insert(Callbacks, Task.Callback) end
			end
		end
		return Callbacks
	end
	function State:RunWorkers()
		local Tasks = {}
		for Task in pairs(self.Tasks) do
			if Task.Kind == "worker" then table.insert(Tasks, Task) end
		end
		for _, Task in ipairs(Tasks) do resume(Task) end
	end
	function State:Step(Delta)
		self.Now += Delta
		self:RunWorkers()
		Heartbeat:Fire(Delta)
		RenderStepped:Fire(Delta)
		local Tweens, Timers = {}, {}
		for Tween in pairs(self.Tweens) do
			if Tween.Playing and Tween.FinishAt <= self.Now then table.insert(Tweens, Tween) end
		end
		for _, Tween in ipairs(Tweens) do
			if not Tween.Destroyed then Tween:Complete() end
		end
		for Task in pairs(self.Tasks) do
			if Task.Kind == "timer" and Task.At <= self.Now then table.insert(Timers, Task) end
		end
		for _, Task in ipairs(Timers) do resume(Task) end
	end
	function State:GUI()
		local Total = 0
		for Object in pairs(self.Instances) do
			if Object.ClassName ~= "Part" and Object.ClassName ~= "Model" and Object.ClassName ~= "Workspace"
				and Object.ClassName ~= "DataModel" and Object.ClassName ~= "CoreGui" then Total += 1 end
		end
		return Total
	end
	function State:Add(Object, Text)
		self.Library:AddESP({ Object = Object, Text = Text or "target", Color = vector(1, 0, 0) })
	end
	function State:Unloaded()
		empty(self.Library)
		assert(self:GUI() == self.SharedGUI, "unload retained owned GUI/template")
		assert(count(self.Connections) == 0, "unload retained live connections")
		assert(count(self.Tweens) == 0 and self.CreatedTweens == self.DestroyedTweens, "unload retained tweens")
		assert(self:Pending() == 0, "unload retained queued tasks")
		assert(not Hidden.Destroyed and self.Globals.ESPLibrary == nil)
	end
	State.Heartbeat, State.Camera, State.World = Heartbeat, Camera, World
	State.SharedGUI = State:GUI()
	local Chunk = assert(loadstring(source("Components/ESP.luau")))
	setfenv(Chunk, setmetatable(Env, { __index = getfenv() }))
	State.Library = Chunk()
	State.BaselineGUI = State:GUI()
	return State
end

test("3,000 re-adds of the same instance dispose the entire preceding fade generation", function()
	local State = makeESP()
	local Library, Target = State.Library, State:Target()
	Library:SetFadeTime(120)
	Library:SetArrows(true)
	State:Add(Target)
	State:Step(1 / 60)
	for _ = 1, 3000 do
		local Frame, Label = Library.Frames[Target], Library.Labels[Target]
		local Line, Stroke = Library.Lines[Target][1], Library.Lines[Target][2]
		local Arrow, Highlight = Library.ArrowsTable[Target], Library.Highlights[Target]
		Library:RemoveESP(Target)
		assert(State:Pending("timer") == 1, "ordinary removal lost its fade timer")
		State:Add(Target, "replacement")
		assert(Frame.Destroyed and Label.Destroyed and Line.Destroyed and Stroke.Destroyed)
		assert(Arrow.Destroyed and Highlight.Destroyed, "re-add retained old adornments")
		State:Step(1 / 60)
		assert(#Library.TotalObjects == 1 and Library.TotalObjects[1] == Target, "duplicate target list entry")
		for _, Name in ipairs(ObjectTables) do assert(count(Library[Name]) <= 1, "growing " .. Name) end
		assert(#Library.ConnectionsTable[Target] == 0, "per-target disconnected connections accumulated")
		assert(State:GUI() == State.BaselineGUI + 7, "old owned GUI survived replacement")
		assert(count(State.Tweens) <= 7 and count(State.Connections) <= 10, "old tween/callback survived replacement")
		assert(State:Pending() == 0, "old fade timer/worker survived replacement")
	end
	assert(State.CreatedConnections.Heartbeat == 1, "render scheduler grew with re-adds")
	assert(State.CancelledTweens > 3000, "test did not exercise unfinished fades")
	Library:ForgetESP(Target)
	Library:ForgetESP(Target)
	empty(Library)
	assert(State:GUI() == State.BaselineGUI and count(State.Tweens) == 0 and State:Pending() == 0)
	Library:Unload()
	State:Unloaded()
end)

test("400 departing rooms with 6,400 targets keep caches and live resources bounded", function()
	local State = makeESP()
	local Library = State.Library
	Library:SetFadeTime(60)
	Library:SetArrows(true)
	for RoomNumber = 1, 400 do
		local Room, Targets = State:Room(), {}
		for Index = 1, 16 do
			Targets[Index] = State:Target(Room)
			State:Add(Targets[Index])
		end
		State:Step(1 / 60)
		for Index, Target in ipairs(Targets) do
			if Index % 2 == 0 then
				Library:RemoveESP(Target)
				State:Add(Target, "re-enabled")
			end
		end
		State:Step(1 / 60)
		assert(#Library.TotalObjects == 16 and count(Library.Objects) == 16)
		assert(State:GUI() <= State.BaselineGUI + 16 * 7, "GUI grew across room " .. RoomNumber)
		assert(count(State.Tweens) <= 16 * 7 and count(State.Connections) <= 3 + 16 * 7)
		for Index, Target in ipairs(Targets) do
			if Index % 3 == 0 then
				Library:ForgetESP(Target)
			elseif Index % 3 == 1 then
				Library:RemoveESP(Target)
			end
		end
		-- The sweep must visit fading entries even on a frame below the render limit.
		Room:Destroy()
		State:Step(1 / 1000)
		empty(Library)
		assert(State:GUI() == State.BaselineGUI, "departed room retained GUI")
		assert(count(State.Tweens) == 0 and State:Pending() == 0, "departed room retained async owners")
		assert(count(State.Connections) == 3, "departed room retained connections")
	end
	assert(State.CreatedConnections.Heartbeat == 1, "one scheduler must serve all rooms")
	Library:Unload()
	State:Unloaded()
end)

test("cancelled workers, tween callbacks and old timers cannot affect replacement generations", function()
	local State = makeESP()
	local Library, Target = State.Library, State:Target()
	Library:SetFadeTime(20)
	State:Add(Target, "old")
	local OldWorker, OldCompletions = State:Callbacks("worker")[1], State:Callbacks("tween")
	Library:RemoveESP(Target)
	local OldRemoval = State:Callbacks("timer")[1]
	State:Add(Target, "replacement")
	local Replacement = Library.Frames[Target]
	local SchedulerCount = State.CreatedConnections.Heartbeat
	OldWorker()
	for _, Callback in ipairs(OldCompletions) do Callback() end
	assert(Library.TransparencyEnabled[Target] == false, "old completion changed replacement")
	assert(State.CreatedConnections.Heartbeat == SchedulerCount, "cancelled worker attached another scheduler")
	Library:RemoveESP(Target)
	OldRemoval()
	assert(Library.Frames[Target] == Replacement and not Replacement.Destroyed, "old timer destroyed newer fade")
	local Timers, Completions = State:Callbacks("timer"), State:Callbacks("tween")
	Library:ForgetESP(Target)
	assert(State:Pending() == 0 and count(State.Tweens) == 0)
	State:Add(Target, "pending unload")
	local Workers = State:Callbacks("worker")
	for _, Callback in ipairs(State:Callbacks("tween")) do table.insert(Completions, Callback) end
	Library:Unload()
	for _, Callback in ipairs(Workers) do Callback() end
	for _, Callback in ipairs(Timers) do Callback() end
	for _, Callback in ipairs(Completions) do Callback() end
	Library:Unload()
	State:Unloaded()
end)

test("ordinary RemoveESP preserves the fade while ForgetESP immediately disposes a pending fade", function()
	local State = makeESP()
	local Library, Target = State.Library, State:Target()
	Library:SetFadeTime(2)
	State:Add(Target)
	State:Step(1 / 60)
	State:Step(2)
	assert(Library.TransparencyEnabled[Target] == true and count(State.Tweens) == 0)
	local Frame = Library.Frames[Target]
	Library:RemoveESP(Target)
	State:Step(1)
	assert(not Frame.Destroyed and Library.ElementsEnabled[Target] == false)
	State:Step(1.06)
	assert(Frame.Destroyed)
	empty(Library)
	State:Add(Target)
	Library:RemoveESP(Target)
	Library:ForgetESP(Target)
	empty(Library)
	assert(State:Pending() == 0 and count(State.Tweens) == 0)
	Library:Unload()
	State:Unloaded()
end)

test("targets destroyed before their worker starts cannot attach or retain GUI", function()
	local State = makeESP()
	local Target = State:Target()
	State:Add(Target)
	Target:Destroy()
	State:RunWorkers()
	empty(State.Library)
	assert(State:GUI() == State.BaselineGUI and count(State.Tweens) == 0)
	assert(State.CreatedConnections.Heartbeat == nil, "dead queued target attached scheduler")
	State.Library:Unload()
	State:Unloaded()
end)

test("destroyed fading targets are swept even when their first render worker never started", function()
	local State = makeESP()
	local Target = State:Target()
	State.Library:SetFadeTime(3600)
	State:Add(Target)
	State.Library:RemoveESP(Target)
	assert(State:Pending("worker") == 0 and State:Pending("timer") == 1)
	Target:Destroy()
	State:Step(1 / 1000)
	empty(State.Library)
	assert(State:GUI() == State.BaselineGUI and count(State.Tweens) == 0 and State:Pending() == 0)
	State.Library:Unload()
	State:Unloaded()
end)

test("5,000 color updates for inactive/destroyed instances cannot create instance caches", function()
	local State = makeESP()
	local Library, Color = State.Library, vector(0, 1, 0)
	for _ = 1, 5000 do
		local Target = State:Target()
		Library:UpdateObjectColor(Target, Color)
		Library:SetColorTable(Target, Color)
		Target:Destroy()
		Library:UpdateObjectColor(Target, Color)
		Library:SetColorTable(Target, Color)
	end
	empty(Library)
	local Target = State:Target()
	State:Add(Target)
	Library:UpdateObjectColor(Target, Color)
	assert(Library.ColorTable[Target] == Color and Library.Labels[Target].TextColor3 == Color)
	Library:SetColorTable(Target, Color)
	Target:Destroy()
	Library:UpdateObjectColor(Target, Color)
	empty(Library)
	Library:SetColorTable("named palette", Color)
	assert(Library.ColorTable["named palette"] == Color, "named colors lost compatibility")
	Library:Unload()
	Library:UpdateObjectColor(Target, Color)
	Library:SetColorTable(Target, Color)
	Library:SetColorTable("after unload", Color)
	State:Unloaded()
end)

test("shared scheduler preserves render output/cadence and isolates a failing target", function()
	local State = makeESP()
	local Library, Good, Bad = State.Library, State:Target(), State:Target()
	Library:SetShowDistance(true)
	Library:SetTracers(true)
	Library:SetArrows(true)
	Library:SetRenderLimit(10)
	State:Add(Good, "visible")
	State:Add(Bad)
	Bad.FailRender = true
	State:Step(0.05)
	assert(Good.RenderCount == 0, "render rate limit was ignored")
	State:Step(0.05)
	assert(Good.RenderCount == 1 and Library.Frames[Good].Visible)
	assert(Library.Frames[Good].Position.X.Offset == State.Camera.ScreenPoint.X)
	assert(Library.Labels[Good].Text:find("visible", 1, true) and Library.Labels[Good].Text:find("[37]", 1, true))
	assert(Library.Lines[Good][1].Visible and Library.Lines[Good][1].Size.X.Offset > 0)
	State:Step(0.1)
	assert(Library.ArrowsTable[Good].Visible == false, "on-screen arrow visibility changed")
	State:Step(0.1)
	assert(#State.Warnings == 1 and Library.ElementsEnabled[Bad] == false)
	State.Camera.OnScreen = false
	State:Step(0.1)
	assert(Good.RenderCount == 4 and not Library.Frames[Good].Visible)
	assert(Library.Highlights[Good] == nil and Library.ArrowsTable[Good].Visible == true)
	assert(Library.ArrowsTable[Good].Position and count(State.Tweens) == 0)
	State.Camera.OnScreen = true
	State:Step(0.1)
	assert(Library.Highlights[Good] and Library.Frames[Good].Visible)
	Library:Unload()
	State:Unloaded()
end)

print("ESP memory lifecycle: " .. Passed .. " checks passed (3,000 re-adds; 400 rooms / 6,400 targets; 5,000 inactive color updates)")
