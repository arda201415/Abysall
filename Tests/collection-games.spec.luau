-- source: Games/DepthIncremental/Main.luau
-- source: Games/BloxFruits/Main.luau
-- Offline regressions exercise complete modules, including UI callbacks and unload.
local Base = getfenv()
local Checks = 0
local function check(Name, Callback)
    local Ok, Err = pcall(Callback)
    assert(Ok, Name .. ": " .. tostring(Err))
    Checks += 1
    print("PASS " .. Name)
end

local Vec = {}
local function vector3(X, Y, Z) return setmetatable({ X = X or 0, Y = Y or 0, Z = Z or 0 }, Vec) end
function Vec.__add(A, B) return vector3(A.X + B.X, A.Y + B.Y, A.Z + B.Z) end
function Vec.__sub(A, B) return vector3(A.X - B.X, A.Y - B.Y, A.Z - B.Z) end
function Vec.__mul(A, B) return vector3(A.X * B, A.Y * B, A.Z * B) end
function Vec.__index(A, Key)
    if Key == "Magnitude" then return math.sqrt(A.X^2 + A.Y^2 + A.Z^2) end
    if Key == "Unit" then local M = A.Magnitude; return vector3(A.X / M, A.Y / M, A.Z / M) end
end
local Frame = {}
local function frame(Position, Rotation) return setmetatable({ Position = Position or vector3(), Rotation = Rotation or "original" }, Frame) end
function Frame.__sub(A, B) return frame(A.Position - B, A.Rotation) end
function Frame.__add(A, B) return frame(A.Position + B, A.Rotation) end
local function at(Actual, X, Y, Z)
    assert(math.abs(Actual.X - X) < 1e-6 and math.abs(Actual.Y - Y) < 1e-6 and math.abs(Actual.Z - Z) < 1e-6,
        string.format("position (%g,%g,%g), expected (%g,%g,%g)", Actual.X, Actual.Y, Actual.Z, X, Y, Z))
end

local function signal()
    local List = {}
    local Signal = {}
    local function connect(Callback, Once)
        local Connection = { Connected = true }
        function Connection:Disconnect() self.Connected = false end
        table.insert(List, { Connection = Connection, Callback = Callback, Once = Once })
        return Connection
    end
    function Signal:Connect(Callback) return connect(Callback, false) end
    function Signal:Once(Callback) return connect(Callback, true) end
    function Signal:Fire(...)
        local Snapshot = table.clone(List)
        for _, Row in ipairs(Snapshot) do
            if Row.Connection.Connected then
                if Row.Once then Row.Connection:Disconnect() end
                Row.Callback(...)
            end
        end
    end
    function Signal:Count()
        local Count = 0
        for _, Row in ipairs(List) do if Row.Connection.Connected then Count += 1 end end
        return Count
    end
    return Signal
end

local function fixture(Path)
    local All, Time, Buttons, Notices = {}, 100, {}, {}
    local Methods = {}
    function Methods:IsA(Kind)
        return self.ClassName == Kind or (self.ClassName == "Part" and Kind == "BasePart")
    end
    function Methods:IsDescendantOf(Ancestor)
        local Parent = self.Parent
        while Parent do if Parent == Ancestor then return true end; Parent = Parent.Parent end
        return false
    end
    function Methods:GetChildren()
        local Result = {}
        for _, Object in ipairs(All) do if Object.Parent == self then table.insert(Result, Object) end end
        return Result
    end
    function Methods:GetDescendants()
        local Result = {}
        for _, Object in ipairs(All) do if Object:IsDescendantOf(self) then table.insert(Result, Object) end end
        return Result
    end
    function Methods:FindFirstChild(Name)
        for _, Object in ipairs(self:GetChildren()) do if Object.Name == Name then return Object end end
        return nil
    end
    function Methods:FindFirstChildWhichIsA(Kind, Recursive)
        for _, Object in ipairs(Recursive and self:GetDescendants() or self:GetChildren()) do
            if Object:IsA(Kind) then return Object end
        end
        return nil
    end
    function Methods:FindFirstChildOfClass(Kind) return self:FindFirstChildWhichIsA(Kind) end
    function Methods:FindFirstAncestorOfClass(Kind)
        local Parent = self.Parent
        while Parent do if Parent:IsA(Kind) then return Parent end; Parent = Parent.Parent end
        return nil
    end
    function Methods:GetFullName()
        return (self.Parent and self.Parent:GetFullName() .. "." or "") .. self.Name
    end
    function Methods:GetPivot() return frame(self.Position or vector3()) end
    function Methods:Destroy()
        self.Destroying:Fire()
        for _, Child in ipairs(self:GetChildren()) do Child:Destroy() end
        self.Parent = nil
    end
    local World
    local function instance(Class, Name, Parent, Position)
        local Properties = { ClassName = Class, Name = Name, Destroying = signal(), Writes = 0 }
        if Position then Properties.Position, Properties.CFrame = Position, frame(Position) end
        local Object = setmetatable({}, {
            __index = function(_, Key) return Methods[Key] or Properties[Key] end,
            __newindex = function(Self, Key, Value)
                Properties[Key] = Value
                if Key == "CFrame" then Properties.Position = Value.Position; Properties.Writes += 1 end
                if Key == "WalkSpeed" then Properties.Writes += 1 end
                if Key == "Parent" and Value and World and Self:IsDescendantOf(World) then World.DescendantAdded:Fire(Self) end
            end,
        })
        table.insert(All, Object)
        Object.Parent = Parent
        return Object
    end
    World = instance("Workspace", "Workspace")
    World.DescendantAdded = signal()
    local Heartbeat = signal()
    local Player = { CharacterAdded = signal(), CharacterRemoving = signal() }
    local Players = { LocalPlayer = Player, PlayerAdded = signal(), List = { Player } }
    function Players:GetPlayers() return self.List end
    function Players:GetPlayerFromCharacter(Character)
        for _, Other in ipairs(self.List) do if Other.Character == Character then return Other end end
        return nil
    end
    local Controls, Options = {}, {}
    local function control(Value)
        local Control = { Value = Value }
        function Control:OnChanged(Callback) self.Callback = Callback; Callback(self.Value) end
        function Control:SetValue(NewValue) self.Value = NewValue; if self.Callback then self.Callback(NewValue) end end
        function Control:AddColorPicker(Id, Info) Options[Id] = control(Info.Default); return self end
        return Control
    end
    local Group = {}
    function Group:AddToggle(Id, Info) Controls[Id] = control(Info.Default); return Controls[Id] end
    function Group:AddSlider(Id, Info) Options[Id] = control(Info.Default); return Options[Id] end
    Group.AddInput = Group.AddSlider
    function Group:AddLabel(Text)
        return { Text = Text, SetText = function(Self, NewText) Self.Text = NewText end }
    end
    function Group:AddButton(Text, Callback) Buttons[Text] = Callback end
    local Tab = { AddLeftGroupbox = function() return Group end, AddRightGroupbox = function() return Group end }
    local Window = { AddTab = function() return Tab end }
    local Library = { Toggles = Controls, Options = Options }
    function Library:CreateWindow() return Window end
    function Library:Notify(Text) table.insert(Notices, Text) end
    function Library:OnUnload(Callback) self.UnloadCallback = Callback end
    function Library:Unload() self.UnloadCallback() end
    local ESP = { ElementsEnabled = {}, Text = {}, Colors = {}, AddCount = 0 }
    function ESP:AddESP(Parameters)
        if self.FailNext then self.FailNext = false; error("simulated ESP creation failure") end
        if self.ElementsEnabled[Parameters.Object] then return end
        self.ElementsEnabled[Parameters.Object] = true
        self.Text[Parameters.Object], self.Colors[Parameters.Object] = Parameters.Text, Parameters.Color
        self.AddCount += 1
    end
    function ESP:RemoveESP(Object) self.ElementsEnabled[Object] = false end
    function ESP:UpdateObjectText(Object, Text) self.Text[Object] = Text end
    function ESP:UpdateObjectColor(Object, Color) self.Colors[Object] = Color end
    function ESP:Unload() self.Unloaded = true; table.clear(self.ElementsEnabled) end
    local function nothing() end
    local Session = { ESPLibrary = ESP, Environment = {}, Interface = {
        Library = Library, ApplyInfoTab = nothing, ApplySettingsTab = nothing, ApplyAddons = nothing,
    } }
    local Globals = { Abysall = Session }
    local Services = { Players = Players, Workspace = World, RunService = { Heartbeat = Heartbeat } }
    local Env = setmetatable({
        Abysall = Session, getgenv = function() return Globals end,
        game = { GetService = function(_, Name) return assert(Services[Name], Name) end },
        tick = function() return Time end,
        Color3 = { fromRGB = function(...) return table.concat({ ... }, ",") end },
        Vector3 = { new = vector3 },
        CFrame = { lookAt = function(Position) return frame(Position, "lookAt") end },
        task = { wait = nothing },
    }, { __index = Base })
    local function character(Speed, WithRoot)
        local Character = instance("Model", "Character", World)
        local Human = instance("Humanoid", "Humanoid", Character)
        Human.Health, Human.WalkSpeed = 100, Speed or 16
        Human.Writes = 0
        local Root = WithRoot ~= false and instance("Part", "HumanoidRootPart", Character, vector3(30, 50, 70)) or nil
        Player.Character = Character
        return Character, Human, Root
    end
    local Character, Human, Root = character(16)
    setfenv(assert(loadstring(source(Path), Path)), Env)()
    return {
        World = World, Player = Player, Players = Players, Character = Character, Human = Human, Root = Root,
        ESP = ESP, Session = Session, Globals = Globals, Environment = Env, Controls = Controls, Options = Options,
        New = instance, CharacterAt = character, Buttons = Buttons, Library = Library,
        Set = function(Id, Value) assert(Controls[Id] or Options[Id], Id):SetValue(Value) end,
        Step = function(Delta) Time += Delta; Heartbeat:Fire(Delta) end,
        Unload = function() Library:Unload() end,
        Connections = function() return Heartbeat:Count() + World.DescendantAdded:Count() end,
    }
end

local Depth, Blox = "Games/DepthIncremental/Main.luau", "Games/BloxFruits/Main.luau"
local function worm(F, Name, Position)
    local Model = F.New("Model", Name or "WormModel", F.World)
    local Part = F.New("Part", "Body", Model, Position or vector3(10, 20, 30))
    Model.PrimaryPart = Part
    return Model, Part
end

check("Depth ignores empty/streaming models until physical geometry exists", function()
    local F = fixture(Depth)
    local Empty = F.New("Model", "WormModel", F.World)
    F.Set("AutoWormTeleport", true); F.Step(1)
    assert(F.Root.Writes == 0)
    F.New("Part", "Body", Empty, vector3(4, 8, 12))
    F.Step(0.5)
    at(F.Root.Position, 4, 13, 12)
    assert(F.Root.CFrame.Rotation == "original")
    F.Unload()
end)

check("Depth exact-name parts beat partial-name models", function()
    local F = fixture(Depth)
    worm(F, "WormModelPreview", vector3(1, 2, 3))
    F.New("Part", "WormModel", F.World, vector3(9, 18, 27))
    F.Buttons["Teleport to Worm Now"]()
    at(F.Root.Position, 9, 23, 27)
    F.Unload()
end)

for _, Mode in ipairs({ "rename", "reparent", "empty" }) do
    check("Depth invalidates cached targets on " .. Mode, function()
        local F = fixture(Depth)
        local Old, Part = worm(F)
        F.Set("AutoWormTeleport", true)
        if Mode == "rename" then Old.Name = "Retired"
        elseif Mode == "reparent" then Old.Parent = F.New("Folder", "Pool")
        else Part.Parent = nil; Old.PrimaryPart = nil end
        worm(F, "WormModel", vector3(99, 88, 77))
        F.Step(0.1)
        at(F.Root.Position, 99, 93, 77)
        F.Unload()
    end)
end

check("Depth same-path replacement is immediate during the old cooldown", function()
    local F = fixture(Depth)
    local Old = worm(F)
    F.Set("WormTeleportCooldown", 30); F.Set("AutoWormTeleport", true)
    Old:Destroy()
    worm(F, "WormModel", vector3(11, 20, 30))
    F.Step(0.05)
    at(F.Root.Position, 11, 25, 30)
    assert(F.Root.Writes == 2)
    F.Unload()
end)

check("Depth never teleports an arbitrary limb instead of a missing root", function()
    local F = fixture(Depth)
    local Character = F.CharacterAt(16, false)
    local Limb = F.New("Part", "Hand", Character, vector3(8, 9, 10))
    worm(F)
    F.Set("AutoWormTeleport", true); F.Step(1)
    assert(Limb.Writes == 0)
    F.Unload()
end)

check("Blox speed restoration keeps a separate original for every respawn", function()
    local F = fixture(Blox)
    F.Set("BloxWalkSpeed", 90); F.Set("BloxLoopWalkSpeed", true)
    local _, Second = F.CharacterAt(35)
    F.Step(0.1)
    assert(F.Human.WalkSpeed == 90 and Second.WalkSpeed == 90)
    F.Set("BloxLoopWalkSpeed", false)
    assert(F.Human.WalkSpeed == 16 and Second.WalkSpeed == 35)
    Second.WalkSpeed = 42
    F.Set("BloxLoopWalkSpeed", true); F.Unload()
    assert(Second.WalkSpeed == 42)
end)

check("Blox can restore a speed when the current character is absent", function()
    local F = fixture(Blox)
    F.Step(1); assert(F.Human.Writes == 0)
    F.Set("BloxLoopWalkSpeed", true)
    F.Player.Character = nil
    F.Set("BloxLoopWalkSpeed", false)
    assert(F.Human.WalkSpeed == 16)
    F.Unload()
end)

local function pumpkin(F)
    local Folder = F.New("Folder", "PumpkinHunt", F.World)
    local Model = F.New("Model", "PumpkinBlue", Folder)
    F.New("Part", "Body", Model, vector3(2, 3, 4))
    return Model, Folder
end

for _, Order in ipairs({ "NameFirst", "PumpkinFirst" }) do
    check("Blox ESP ownership, priority and fallback: " .. Order, function()
        local F = fixture(Blox)
        local Target = pumpkin(F)
        F.Set("BloxNameFilter", "Pumpkin")
        if Order == "NameFirst" then F.Set("BloxNameFilterESP", true) end
        F.Set("PumpkinESP", true); F.Set("BloxNameFilterESP", true)
        assert(F.ESP.ElementsEnabled[Target] and F.ESP.Text[Target] == "Pumpkin")
        assert(Target.Destroying:Count() == 1, "owners must share one destroy listener")
        F.Set("BloxNameFilterColor", "blue")
        assert(F.ESP.Colors[Target] ~= "blue", "lower-priority color must not overwrite pumpkin")
        F.Set("BloxNameFilterESP", false)
        assert(F.ESP.ElementsEnabled[Target] and F.ESP.Text[Target] == "Pumpkin")
        F.Step(1)
        assert(F.ESP.ElementsEnabled[Target])
        F.Set("BloxNameFilterESP", true); F.Set("PumpkinESP", false)
        assert(F.ESP.ElementsEnabled[Target] and F.ESP.Text[Target] == "PumpkinBlue" and F.ESP.Colors[Target] == "blue")
        F.Set("BloxNameFilterESP", false)
        assert(not F.ESP.ElementsEnabled[Target] and Target.Destroying:Count() == 0)
        F.Unload()
    end)
end

check("Blox filter edits do not erase another owner's ESP", function()
    local F = fixture(Blox)
    local Target = pumpkin(F)
    F.Set("BloxNameFilter", "Pumpkin"); F.Set("BloxNameFilterESP", true); F.Set("PumpkinESP", true)
    F.Set("BloxNameFilter", "Fruit")
    assert(F.ESP.ElementsEnabled[Target] and F.ESP.Text[Target] == "Pumpkin")
    F.Unload()
    assert(Target.Destroying:Count() == 0)
end)

check("Blox retries failed ESP creation instead of marking it as successful", function()
    local F = fixture(Blox)
    local Target = pumpkin(F)
    F.ESP.FailNext = true
    F.Set("PumpkinESP", true)
    assert(not F.ESP.ElementsEnabled[Target])
    F.Step(1)
    assert(F.ESP.ElementsEnabled[Target] and Target.Destroying:Count() == 1)
    Target:Destroy()
    assert(not F.ESP.ElementsEnabled[Target])
    F.Unload()
end)

check("Blox ignores player descendants and releases streamed-out pumpkin ownership", function()
    local F = fixture(Blox)
    local PlayerPart = F.New("Part", "Fruit", F.Character, vector3())
    local Fruit = F.New("Part", "Fruit", F.World, vector3())
    local Target = pumpkin(F)
    F.Set("BloxNameFilter", "Fruit, Pumpkin"); F.Set("BloxNameFilterESP", true); F.Set("PumpkinESP", true)
    assert(not F.ESP.ElementsEnabled[PlayerPart] and F.ESP.ElementsEnabled[Fruit])
    Target.Parent = F.World
    F.Step(1)
    assert(F.ESP.ElementsEnabled[Target] and F.ESP.Text[Target] == "PumpkinBlue")
    Target.Name = "Retired"
    F.Step(1)
    assert(not F.ESP.ElementsEnabled[Target])
    F.Unload()
end)

for _, Path in ipairs({ Depth, Blox }) do
    check(Path .. ": stale and repeated unload preserve replacement globals", function()
        local F = fixture(Path)
        local Replacement = { ESPLibrary = {} }
        F.Environment.Abysall, F.Globals.Abysall = Replacement, Replacement
        F.Globals.abysall, F.Globals.mspaint = "new-addon", "new-addon"
        F.Unload(); F.Unload(); F.Step(2)
        assert(F.ESP.Unloaded and F.Connections() == 0)
        assert(F.Globals.Abysall == Replacement and F.Globals.abysall == "new-addon" and F.Globals.mspaint == "new-addon")
    end)
end

print(string.format("%d collection game regression checks passed", Checks))
