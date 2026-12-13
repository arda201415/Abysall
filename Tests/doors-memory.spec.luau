-- source: Games/Doors/Main.luau
-- source: Games/Doors/RoomResources.luau
-- Offline ownership regressions: execute production sections, not copies of them.
local Base, Passed, Failed = getfenv(), 0, 0
local function check(Name, Fn)
    local Ok, Err = pcall(Fn)
    if Ok then Passed += 1; print("PASS " .. Name)
    else Failed += 1; print("FAIL " .. Name .. ": " .. tostring(Err)) end
end
local function section(Text, First, Last)
    local Start = assert(Text:find(First, 1, true), "Missing source start: " .. First)
    local Finish = assert(Text:find(Last, Start + #First, true), "Missing source end: " .. Last)
    return Text:sub(Start, Finish - 1)
end
local Main = source("Games/Doors/Main.luau"):gsub("\r\n", "\n")
local Resources = source("Games/Doors/RoomResources.luau")
assert(loadstring(Main, "Doors/full"))
local Objects = section(Main, "local Objects = {", "\nGlobals.IncompatibleMessage")
local ESP = section(Main, "local ESPBlacklist =", "\nFunctions.GetLibraryCode =")
local Init = section(Main, "local ResourceSource =", "\nlocal CreakModels =")
local NotificationWait = section(Main, "Functions.WaitNotificationSource =", "\nfunction NotificationLibrary:Notify")
local Fog = section(Main, "Globals.FogInstances = {}", "\nGlobals.SeekNodesFolder =")
    .. section(Main, "Connections.FogHandler =", "\nlocal RusherAliases =")
    .. section(Main, 'OnChange("RemoveCameraFog",', '\nOnChange("RemoveCutscenes",')
local Movement = section(Main, "Functions.RoomsAutoWalk = {}", "\nGroupboxes.Floors_Completion =")
local PromptHolds = section(Main, "Functions.IsInfiniteItemPrompt =", "\nlocal function GetHiddenContainer")
local RoomCaches = section(Main, "local DroneWalkedIntoParents, DroneMovedConn =", "\nlocal TpNextDoorThread =")
local Water = section(Main, 'OnChange("BypassWater",', "\nFunctions.GetNextClosedDoor =")
local LiveEntities = section(Main, "local LiveEntitiesSeen =", '\nOnChange("DoorESPToggle",')
local DoorChanges = section(Main, 'OnChange("DoorESPToggle",', '\nOnChange("HidingSpotESPToggle",')
local Handle = section(Main, "Functions.HandleObject = function(Object)", "\nConnections.PromptAnimationFixer1 =")
local Queue = section(Main, "Globals.ObjectQueue = {}", "\ndo\n\tlocal InitialDescendants")
local Added = section(Main, "Connections.InstanceHandler =", "\nfor _, Player in Services.Players:GetPlayers()")
local EntitySpawns = section(Main, "local RusherAliases =", "\nlocal LastClean =")
local Cleaner = section(Main, "local LastClean = tick()", "\nlocal LastPromptFix =")
local Unload = section(Main, "Library:OnUnload(function()", "\nend)") .. "\nend)"

local function scheduler()
    local S = { Now = 0, Jobs = {}, Cancels = 0 }
    function S:Resume(Thread, Args)
        local Result = table.pack(coroutine.resume(Thread, table.unpack(Args or {}, 1, Args and Args.n or 0)))
        assert(Result[1], tostring(Result[2]))
        if coroutine.status(Thread) ~= "dead" then
            assert(type(Result[2]) == "number", "Unexpected worker yield")
            table.insert(self.Jobs, { Thread = Thread, At = self.Now + Result[2] })
        end
    end
    function S:Advance(Delta)
        local Target, Budget = self.Now + Delta, 10000
        while true do
            local First
            for I, Job in ipairs(self.Jobs) do
                if Job.At <= Target and (not First or Job.At < self.Jobs[First].At) then First = I end
            end
            if not First then break end
            Budget -= 1; assert(Budget > 0, "Workers did not settle")
            local Job = table.remove(self.Jobs, First)
            self.Now = Job.At
            self:Resume(Job.Thread)
        end
        self.Now = Target
    end
    S.Task = {
        spawn = function(Fn, ...)
            local Thread = if type(Fn) == "thread" then Fn else coroutine.create(Fn)
            S:Resume(Thread, table.pack(...))
            return Thread
        end,
        defer = function(Fn, ...)
            local Args = table.pack(...)
            local Thread = coroutine.create(function() Fn(table.unpack(Args, 1, Args.n)) end)
            table.insert(S.Jobs, { Thread = Thread, At = S.Now })
            return Thread
        end,
        wait = function(Delay) return coroutine.yield(Delay or 1 / 60) end,
        cancel = function(Thread)
            assert(Thread ~= coroutine.running(), "Worker cancelled itself")
            S.Cancels += 1
            for I = #S.Jobs, 1, -1 do
                if S.Jobs[I].Thread == Thread then table.remove(S.Jobs, I) end
            end
            if coroutine.status(Thread) == "suspended" then assert(coroutine.close(Thread)) end
        end,
    }
    return S
end
local function signal(S)
    local Event = { Listeners = {}, Created = 0 }
    function Event:Connect(Fn)
        self.Created += 1
        local C = { Kind = "RBXScriptConnection", Connected = true, Fn = Fn }
        function C:Disconnect()
            self.Connected, self.Fn = false, nil
            local I = table.find(Event.Listeners, self)
            if I then table.remove(Event.Listeners, I) end
        end
        table.insert(self.Listeners, C)
        return C
    end
    function Event:Once(Fn)
        local C
        C = self:Connect(function(...) C:Disconnect(); Fn(...) end)
        return C
    end
    function Event:Fire(...)
        for _, C in ipairs(table.clone(self.Listeners)) do
            if C.Connected then S.Task.spawn(C.Fn, ...) end
        end
    end
    function Event:Count() return #self.Listeners end
    return Event
end
local Vector = {}
local function vector(X, Y, Z) return setmetatable({ X = X or 0, Y = Y or 0, Z = Z or 0 }, Vector) end
function Vector.__index(Self, Key)
    return Key == "Magnitude" and math.sqrt(Self.X ^ 2 + Self.Y ^ 2 + Self.Z ^ 2) or Vector[Key]
end
function Vector.__add(A, B) return vector(A.X + B.X, A.Y + B.Y, A.Z + B.Z) end
function Vector.__sub(A, B) return vector(A.X - B.X, A.Y - B.Y, A.Z - B.Z) end
local Frame = {}
local function frame(X, Y, Z) return setmetatable({ Position = vector(X, Y, Z) }, Frame) end
function Frame.__mul(A, B)
    local P = A.Position + B.Position
    return frame(P.X, P.Y, P.Z)
end
local function instance(S, Class, Name, Parent)
    local P = { Kind = "Instance", ClassName = Class, Name = Name or Class, DestroyCount = 0,
        Position = vector(), CFrame = frame(), Size = vector(1, 1, 1) }
    local Children, Attrs, Signals, Properties, Methods = {}, {}, {}, {}, {}
    for _, Key in ipairs({ "ChildAdded", "ChildRemoved", "DescendantAdded", "DescendantRemoving", "Destroying", "Played" }) do
        P[Key] = signal(S)
    end
    function Methods:IsA(Kind)
        return Kind == Class or Kind == "Instance" or (Class == "Part" and Kind == "BasePart")
    end
    function Methods:GetChildren() return table.clone(Children) end
    function Methods:GetDescendants()
        local All = {}
        for _, Child in ipairs(Children) do
            table.insert(All, Child)
            for _, Desc in ipairs(Child:GetDescendants()) do table.insert(All, Desc) end
        end
        return All
    end
    function Methods:IsDescendantOf(Ancestor)
        local Cursor = self.Parent
        while Cursor do
            if Cursor == Ancestor then return true end
            Cursor = Cursor.Parent
        end
        return false
    end
    function Methods:FindFirstChild(Key, Recursive)
        for _, Child in ipairs(Recursive and self:GetDescendants() or Children) do
            if Child.Name == Key then return Child end
        end
        return nil
    end
    function Methods:WaitForChild(Key, Timeout)
        local Child = self:FindFirstChild(Key)
        if not Child then S.Task.wait(Timeout or 10); Child = self:FindFirstChild(Key) end
        return Child
    end
    function Methods:GetAttribute(Key) return Attrs[Key] end
    function Methods:HasTag() return false end
    function Methods:GetPropertyChangedSignal(Key)
        Properties[Key] = Properties[Key] or signal(S)
        return Properties[Key]
    end
    function Methods:GetAttributeChangedSignal(Key)
        Signals[Key] = Signals[Key] or signal(S)
        return Signals[Key]
    end
    function Methods:SetAttribute(Key, Value)
        if Attrs[Key] == Value then return end
        Attrs[Key] = Value
        self:GetAttributeChangedSignal(Key):Fire()
    end
    function Methods:ClearAllChildren() for _, Child in ipairs(self:GetChildren()) do Child:Destroy() end end
    function Methods:Destroy()
        if self.DestroyCount > 0 then return end
        self.DestroyCount += 1
        self.Destroying:Fire()
        self:ClearAllChildren()
        self.Parent = nil
        for _, Event in pairs(P) do
            if type(Event) == "table" and Event.Listeners then
                for _, C in ipairs(table.clone(Event.Listeners)) do C:Disconnect() end
            end
        end
    end
    local function Descendants(Event, Item)
        Event:Fire(Item)
        for _, Child in ipairs(Item:GetDescendants()) do Event:Fire(Child) end
    end
    local Object = setmetatable({}, {
        __index = function(Self, Key)
            if P[Key] ~= nil then return P[Key] end
            return Methods[Key] or Self:FindFirstChild(Key)
        end,
        __newindex = function(Self, Key, Value)
            if Key ~= "Parent" then
                local Changed = P[Key] ~= Value
                P[Key] = Value
                if Changed and Properties[Key] then Properties[Key]:Fire() end
                return
            end
            local Previous = P.Parent
            if Previous == Value then return end
            -- Roblox emits descendant events only for ancestors actually entered
            -- or left; moving a room inside Workspace does not re-add its tree.
            local Before, After = {}, {}
            local Cursor = Previous
            while Cursor do Before[Cursor] = true; Cursor = Cursor.Parent end
            Cursor = Value
            while Cursor do After[Cursor] = true; Cursor = Cursor.Parent end
            Cursor = Previous
            while Cursor do
                if not After[Cursor] then Descendants(Cursor.DescendantRemoving, Self) end
                Cursor = Cursor.Parent
            end
            if Previous then table.remove(Previous._Children, assert(table.find(Previous._Children, Self))) end
            P.Parent = Value
            if Previous then Previous.ChildRemoved:Fire(Self) end
            if Value then
                table.insert(Value._Children, Self)
                Value.ChildAdded:Fire(Self)
                Cursor = Value
                while Cursor do
                    if not Before[Cursor] then Descendants(Cursor.DescendantAdded, Self) end
                    Cursor = Cursor.Parent
                end
            end
        end,
    })
    Object._Children = Children
    if Parent then Object.Parent = Parent end
    return Object
end

local function fixture()
    local F = { S = scheduler(), Functions = {}, Globals = {}, Connections = {}, Toggles = {}, Changes = {} }
    local S = F.S
    function F:Node(Class, Name, Parent) return instance(S, Class, Name, Parent) end
    F.Game = F:Node("DataModel", "game")
    F.World = F:Node("Workspace", "Workspace", F.Game)
    F.Lighting = F:Node("Lighting", "Lighting", F.Game)
    F.ReplicatedStorage = F:Node("ReplicatedStorage", "ReplicatedStorage", F.Game)
    F.Lighting.FogEnd = 100
    F.Rooms, F.Player = F:Node("Folder", "CurrentRooms", F.World), F:Node("Player", "Player")
    F.Heartbeat, F.Render = signal(S), signal(S)
    F.Player:SetAttribute("CurrentRoom", 1)
    F.Player.DistanceFromCharacter = function() return 0 end
    F.Globals.SeekNodesFolder = F:Node("Folder", "SeekNodes", F.World)
    F.Globals.RoomsNodesFolder = F:Node("Folder", "RoomsNodes", F.World)
    F.Globals.HonchoBoxes = {}
    F.Globals.DroneStampedeState = { CachedClockLabels = {}, CachedTimeValues = {}, CachedArchivesClocks = {} }
    -- ESP's public contract: color updates do not register unseen objects;
    -- ordinary RemoveESP retains an updatable fading entry, ForgetESP cannot.
    F.ESP = { Active = {}, ColorTable = {}, Objects = {}, Forgotten = {} }
    function F.ESP:AddESP(Options)
        if self.Active[Options.Object] then return end
        self.Active[Options.Object] = table.clone(Options)
        self.ColorTable[Options.Object] = Options.Color
        self.Objects[Options.Object] = Options.Object
    end
    function F.ESP:RemoveESP(Object) self.Active[Object] = nil end
    function F.ESP:ForgetESP(Object)
        self.Active[Object], self.ColorTable[Object], self.Objects[Object] = nil, nil, nil
        self.Forgotten[Object] = true
    end
    function F.ESP:UpdateObjectColor(Object, Value)
        if self.ColorTable[Object] == nil then return end
        self.ColorTable[Object] = Value
        if self.Active[Object] then self.Active[Object].Color = Value end
    end
    function F.ESP:Unload()
        table.clear(self.Active)
        table.clear(self.ColorTable)
        table.clear(self.Objects)
    end
    local Option = { Value = "red" }
    function Option:OnChanged(Fn) self.Callback = Fn; Fn(self.Value) end
    F.Options = { DoorESPColor = Option, LiveEntitiesESPColor = table.clone(Option),
        EntityESPColor = { Value = "red" }, EntityESPOptions = { Value = { Monument = true } },
        EntityList = { Value = {} }, ShowSeekPathColor = { Value = "cyan" } }
    F.Session = { ESPLibrary = F.ESP, FetchModules = function() return { RoomResources = Resources } end }
    F.GlobalEnv = { Abysall = F.Session }
    for _, Key in ipairs({ "DoorESPToggle", "DoorReachToggle", "ShowSeekPathToggle" }) do F.Toggles[Key] = { Value = true } end
    local Sequence = { new = function(...) return { ... } end }
    local Env = setmetatable({
        task = S.Task, tick = function() return S.Now end,
        typeof = function(Value) return type(Value) == "table" and Value.Kind or typeof(Value) end,
        Instance = { new = function(Class, Parent) return F:Node(Class, Class, Parent) end },
        Vector3 = { new = vector, one = vector(1, 1, 1), zero = vector() }, CFrame = { new = frame },
        Color3 = { fromRGB = function(...) return { ... } end },
        Enum = { Material = { Plastic = "Plastic", Neon = "Neon", ForceField = "ForceField" },
            PartType = { Ball = "Ball" }, PathStatus = { Success = "Success" } },
        ColorSequence = Sequence, ColorSequenceKeypoint = Sequence,
        NumberSequence = Sequence, NumberSequenceKeypoint = Sequence,
        Services = { Workspace = F.World, RunService = { Heartbeat = F.Heartbeat, RenderStepped = F.Render }, Lighting = F.Lighting },
        CurrentRooms = F.Rooms, LocalPlayer = F.Player, Session = F.Session, Abysall = F.Session,
        getgenv = function() return F.GlobalEnv end, game = F.Game, Floor = "Hotel", ItemNames = {}, HidingSpotLabels = {},
        Entities = { MonumentEntity = { Alias = "Monument" } }, EntityESPLabels = {}, TrackCreakModel = function() end,
        Functions = F.Functions, Globals = F.Globals, Connections = F.Connections, ESPConnections = {},
        PartProperties = {}, RoomProtection = { Observe = function() end },
        Options = F.Options, Toggles = F.Toggles,
        ToggleOn = function(Key) return F.Toggles[Key] and F.Toggles[Key].Value == true end,
        OnChange = function(Key, Fn) F.Changes[Key] = Fn end,
        Library = { OnUnload = function(_, Fn) F.UnloadCallback = Fn end },
        CreakModels = {}, CreakTouchState = {}, Modules = {}, FakeEvents = {}, FakePrompts = {},
        DupeDoorWatchers = {}, PromptCooldown = {}, PromptsToFire = {},
        RestoreCreakModels = function() end, DetachDoorsHooks = function() end,
        AutoPlaySavedWalkSpeed = {},
        AutoPlayRestoreWalkSpeed = function() end, -- AutoPlay has no saved speeds in this fixture.
    }, { __index = Base })
    F.Session.RunModule = function(Text, Name) return setfenv(assert(loadstring(Text, Name)), Env)() end
    for _, Name in ipairs({ "RestoreInfinitePromptHolds", "StopVelocityManipulation", "ApplyPositionSpoof" }) do
        F.Functions[Name] = function() end
    end
    F.Functions.GetMinecart = function() return nil end
    F.Functions.Notify = function() end
    local Chunk = "local Unloaded = false\nlocal RoomResources\n" .. Objects .. PromptHolds .. NotificationWait .. ESP .. Fog .. Init
        .. RoomCaches .. Water .. LiveEntities .. DoorChanges .. Movement .. Handle .. Queue .. Added .. EntitySpawns .. Cleaner .. Unload
        .. "\nreturn { Objects = Objects, Manager = RoomResources, RoomOptions = RoomESPOptions, Blacklist = ESPBlacklist,"
        .. " NodeOwners = RoomNodeOwners, WaterParts = WaterParts, LiveEntitiesSeen = LiveEntitiesSeen,"
        .. " LiveEntitiesState = function() return LiveEntitiesFolder, LiveEntitiesConn end }"
    local Actual = setfenv(assert(loadstring(Chunk, "Doors/memory-runtime")), Env)()
    F.Objects, F.M, F.RoomOptions, F.Blacklist = Actual.Objects, Actual.Manager, Actual.RoomOptions, Actual.Blacklist
    F.Env, F.NodeOwners, F.WaterParts = Env, Actual.NodeOwners, Actual.WaterParts
    F.LiveEntitiesSeen, F.LiveEntitiesState = Actual.LiveEntitiesSeen, Actual.LiveEntitiesState
    function F:Room(Name) return self:Node("Model", Name or "1", self.Rooms) end
    function F:Beat(Delta) S:Advance(Delta or 0.6); self.Heartbeat:Fire(Delta or 0.6) end
    function F:Draw() self.Render:Fire(); assert(self.Globals.HandleErrors == 0, self.Globals.HandleErrorLast) end
    function F:Handle(Object) self.Functions.HandleObject(Object) end
    function F:Unload() self.UnloadCallback() end
    function F:SetToggle(Key, Value)
        self.Toggles[Key] = self.Toggles[Key] or {}
        self.Toggles[Key].Value = Value
        if self.Changes[Key] then self.Changes[Key](Value) end
    end
    function F:Door(Room, MissingOpen)
        local Door = self:Node("Model", "Door")
        local Part = self:Node("Part", "Door", Door)
        if not MissingOpen then self:Node("Sound", "Open", Part) end
        local Remote = self:Node("RemoteEvent", "ClientOpen", Door)
        Remote.Calls, Remote.FireServer = 0, function(Self) Self.Calls += 1 end
        Door.Parent = Room
        return Door, Remote
    end
    function F:Light(Folder) return self:Node("Part", "SeekGuidingLight", Folder) end
    return F
end
local function count(Map) local N = 0; for _ in pairs(Map) do N += 1 end; return N end
local function helpers(F) return #F.Globals.SeekNodesFolder:GetChildren() end

local function movementFixture()
    local F = fixture()
    local E = F.Env
    F.Paths, F.Moves, F.Warnings, F.Mode = {}, {}, {}, "success"
    E.Character = F:Node("Model", "Character", F.World)
    F.Root = F:Node("Part", "HumanoidRootPart", E.Character)
    E.RootPart, E.Collision, E.CollisionPart, E.LatestRoom = F.Root, F.Root, F.Root, { Value = 1 }
    E.Humanoid = { MoveTo = function(_, Position) table.insert(F.Moves, Position) end }
    E.warn = function(Message) table.insert(F.Warnings, Message) end
    F.Functions.GetCurrentSpeed = function() return 15 end
    F.Player.DistanceFromCharacter = function(_, Position) return (Position - F.Root.Position).Magnitude end
    for Key, Value in pairs({ RoomsAutoWalkPathfindTimeout = 0.05, RoomsAutoWalkShowPathColor = "green", ShowEyestalkPathColor = "cyan" }) do
        F.Options[Key] = { Value = Value }
    end
    E.Services.PathfindingService = { CreatePath = function(_, Settings)
        local Path = F:Node("Path", "Path")
        Path.Status, Path.Settings, Path.DisposeCalls = "Success", Settings, 0
        local Destroy = Path.Destroy
        Path.Destroy = function(Self) Self.DisposeCalls += 1; Destroy(Self) end
        Path.ComputeAsync = function(Self, From, To)
            Self.From, Self.To = From, To
            if F.ComputeDelay then F.S.Task.wait(F.ComputeDelay) end
            assert(Self.DestroyCount == 0, "Destroyed path resumed ComputeAsync")
            if F.Mode == "error" then error("native path failed") end
            Self.Computed = true
        end
        Path.GetWaypoints = function(Self)
            assert(Self.Computed and Self.DestroyCount == 0, "Waypoints read outside path lifetime")
            return F.Mode == "no path" and {} or F.Waypoints or { { Position = vector(2, 0, 0) } }
        end
        table.insert(F.Paths, Path)
        return Path
    end }
    F.Game.GetService = function(_, Name)
        assert(Name == "PathfindingService")
        return E.Services.PathfindingService
    end
    function F:PathRoom(Name, RawName)
        local Room = self:Node("Model", Name or "1")
        if RawName then Room:SetAttribute("RawName", RawName) end
        self:Node("Part", "RoomEntrance", Room)
        local Exit = self:Node("Part", "RoomExit", Room)
        Exit.Position = vector(30, 0, 0)
        Room.Parent = self.Rooms
        return Room, Exit
    end
    return F
end

check("repeated room ESP toggles and re-adds keep one shared listener and no Destroying closures", function()
    local F = fixture()
    local Object = F:Node("Part", "HighlightPart", F:Room())
    Object:SetAttribute("ParentRoom", 1)
    table.insert(F.Objects.Doors, Object)
    local Changed = F.Player:GetAttributeChangedSignal("CurrentRoom")
    local Baseline = Changed:Count()
    for I = 1, 300 do
        F.Changes.DoorESPToggle(true)
        F.Functions.AddESP({ Object = Object, Text = "Door", Color = "red" }, true)
        F.Player:SetAttribute("CurrentRoom", I % 2 + 1)
        F.Changes.DoorESPToggle(false)
        assert(F.RoomOptions[Object] == nil and F.ESP.Active[Object] == nil)
    end
    assert(Changed:Count() == Baseline and Changed.Created == Baseline, "CurrentRoom listener growth")
    assert(Object.Destroying.Created == 0 and next(F.Connections) ~= nil, "Per-add Destroying closure")
    F:Unload()
    assert(Changed:Count() == 0)
end)

check("hidden room color changes survive visibility transitions including a pending fade", function()
    local F = fixture()
    local Object = F:Node("Part", "HighlightPart", F:Room("3"))
    Object:SetAttribute("ParentRoom", 3)
    table.insert(F.Objects.Doors, Object)
    F.Changes.DoorESPToggle(true)
    assert(not F.ESP.Active[Object] and F.RoomOptions[Object])
    F.Options.DoorESPColor.Value = "blue"
    F.Options.DoorESPColor.Callback("blue")
    F.Player:SetAttribute("CurrentRoom", 3)
    assert(F.ESP.Active[Object].Color == "blue", "Hidden room restored an old color")
    F.Player:SetAttribute("CurrentRoom", 1)
    F.Options.DoorESPColor.Value = "green"
    F.Options.DoorESPColor.Callback("green")
    F.Player:SetAttribute("CurrentRoom", 3)
    assert(F.ESP.Active[Object].Color == "green", "Room refresh reverted the latest hidden color")
    F:Unload()
end)

check("immediate remove/re-add uses the newest options instead of a fading generation's color", function()
    local F = fixture()
    local Object = F:Node("Part", "Item", F:Room())
    Object:SetAttribute("ParentRoom", 1)
    F.Functions.AddESP({ Object = Object, Text = "Item", Color = "blue" }, true)
    F.Functions.RemoveESP(Object)
    F.Functions.AddESP({ Object = Object, Text = "Item", Color = "green" }, true)
    assert(F.ESP.Active[Object].Color == "green", "Re-add inherited the fading generation's color")
    F:Unload()
end)

check("room sweeps forget ESP and prune strong room options while retaining loaded peers", function()
    local F = fixture()
    local OldRoom, PeerRoom = F:Room(), F:Room("2")
    local Old, Peer = F:Node("Part", "Old", OldRoom), F:Node("Part", "Peer", PeerRoom)
    for _, Object in ipairs({ Old, Peer }) do
        Object:SetAttribute("ParentRoom", tonumber(Object.Parent.Name))
        table.insert(F.Objects.Items, Object)
        F.Functions.AddESP({ Object = Object, Text = Object.Name, Color = "red" }, true)
    end
    F.Functions.BlacklistESP(Old)
    OldRoom.Parent = nil
    F:Beat()
    assert(Old.Parent == OldRoom and Old.DestroyCount == 0 and OldRoom.DestroyCount == 0)
    assert(F.RoomOptions[Old] == nil and F.Blacklist[Old] == nil and F.ESP.ColorTable[Old] == nil)
    assert(F.ESP.Forgotten[Old] and #F.Objects.Items == 1 and F.Objects.Items[1] == Peer)
    assert(F.RoomOptions[Peer] and F.M:IsAlive(Peer))
    F:Unload()
end)

check("real Monument spawns forget nested ESP targets in Workspace and ReplicatedStorage archives", function()
    for _, InWorkspace in ipairs({ true, false }) do
        local F = fixture()
        F:SetToggle("EntityESPToggle", true)
        local Room, PeerRoom = F:Room(), F:Room("2")
        local Entity = F:Node("Model", "MonumentEntity")
        local Top = F:Node("Part", "Top", Entity)
        Entity.PrimaryPart = Top
        Entity.Parent = F.World
        Entity.Parent = Room
        F.S:Advance(0.1)
        local Peer = F:Node("Part", "Peer", PeerRoom)
        F.Functions.AddESP({ Object = Peer, Text = "Peer", Color = "blue" }, false)
        assert(F.Objects.Entities[1] == Entity and F.ESP.Objects[Top] == Top, "Monument spawn did not register its nested target")
        assert(F.ESP.Objects[Entity] == nil and F.RoomOptions[Top] == nil)
        Room.Parent = F:Node("Folder", "Archive", InWorkspace and F.World or F.ReplicatedStorage)
        F.M:Sweep()
        assert(Top:IsDescendantOf(F.Env.game) and Top:IsDescendantOf(F.World) == InWorkspace)
        assert(F.ESP.Forgotten[Top] and F.ESP.Active[Top] == nil, "Nested ESP survived its room lifetime")
        assert(F.ESP.Objects[Top] == nil and F.ESP.ColorTable[Top] == nil and #F.Objects.Entities == 0)
        assert(F.ESP.Active[Peer] and F.ESP.Objects[Peer] == Peer and not F.ESP.Forgotten[Peer])
        assert(Top.Parent == Entity and Entity.Parent == Room and Top.DestroyCount == 0)
        assert(Entity.DestroyCount == 0 and Room.DestroyCount == 0 and Peer.DestroyCount == 0)
        F:Unload()
        assert(next(F.ESP.Objects) == nil)
    end
end)

check("the real LiveEntities watcher replaces a retired folder before the cleaner runs", function()
    local F = fixture()
    local Room = F:Room()
    local Folder = F:Node("Folder", "LiveEntities", Room)
    local Old = F:Node("Model", "Old", Folder)
    F:SetToggle("LiveEntitiesESPToggle", true)
    local Cached, Connection = F.LiveEntitiesState()
    assert(Cached == Folder and Connection.Connected and F.ESP.Active[Old])
    Room.Parent = F:Node("Folder", "Archive", F.World)
    assert(Folder.Parent == Room and not Connection.Connected and F.LiveEntitiesState() == Folder)
    local Replacement = F:Node("Folder", "LiveEntities")
    local Existing = F:Node("Model", "Existing", Replacement)
    Replacement.Parent = F.World
    local Latest = F:Node("Model", "Latest", Replacement)
    for _ = 1, 5 do F.Changes.LiveEntitiesESPToggle(true) end
    assert(F.LiveEntitiesState() == Replacement and Replacement.DescendantAdded.Created == 1)
    assert(F.ESP.Active[Existing] and F.ESP.Active[Latest] and #F.Objects.LiveEntities == 2)
    assert(F.LiveEntitiesSeen[Old] == nil and F.ESP.Forgotten[Old] and Folder.DescendantAdded:Count() == 0)
    F:Unload()
    assert(Replacement.DescendantAdded:Count() == 0 and Latest.Destroying:Count() == 0 and Existing.Destroying:Count() == 0)
    assert(F.World.DescendantAdded:Count() == 0 and next(F.LiveEntitiesSeen) == nil and F.M:GetStats().Connections == 0)
    assert(Room.DestroyCount == 0 and Old.DestroyCount == 0 and Replacement.DestroyCount == 0)
end)

check("a loaded LiveEntities folder reconnects once when its cached listener is disconnected", function()
    local F = fixture()
    local Folder = F:Node("Folder", "LiveEntities", F.World)
    local Existing = F:Node("Model", "Existing", Folder)
    F:SetToggle("LiveEntitiesESPToggle", true)
    local _, Previous = F.LiveEntitiesState()
    Previous:Disconnect()
    for _ = 1, 5 do F.Changes.LiveEntitiesESPToggle(true) end
    local Cached, Connection = F.LiveEntitiesState()
    assert(Cached == Folder and Connection.Connected and Connection ~= Previous)
    assert(Folder.DescendantAdded.Created == 2 and Folder.DescendantAdded:Count() == 1)
    local Latest = F:Node("Model", "Latest", Folder)
    assert(F.ESP.Active[Existing] and F.ESP.Active[Latest] and #F.Objects.LiveEntities == 2)
    F:Unload()
    assert(Folder.DescendantAdded:Count() == 0 and Existing.Destroying:Count() == 0 and Latest.Destroying:Count() == 0)
    assert(F.M:GetStats().Connections == 0 and next(F.LiveEntitiesSeen) == nil)
end)

check("the cleaner releases the private LiveEntities cache and the room queue rebinds an internal return once", function()
    local F = fixture()
    local Room = F:Room()
    local Folder = F:Node("Folder", "LiveEntities", Room)
    local Entity = F:Node("Model", "Resident", Folder)
    F:SetToggle("LiveEntitiesESPToggle", true)
    local _, Previous = F.LiveEntitiesState()
    Room.Parent = F:Node("Folder", "Archive", F.World)
    F:Beat()
    local Cached, Connection = F.LiveEntitiesState()
    assert(Cached == nil and Connection == nil and not Previous.Connected, "Cleaner retained the retired folder or connection")
    assert(next(F.LiveEntitiesSeen) == nil and #F.Objects.LiveEntities == 0 and F.ESP.Forgotten[Entity])
    local Additions = 0
    local Observer = F.World.DescendantAdded:Connect(function(Object)
        if Object == Room or Object == Folder or Object == Entity then Additions += 1 end
    end)
    Room.Parent = F.Rooms
    F:Draw()
    Cached, Connection = F.LiveEntitiesState()
    assert(Additions == 0 and Cached == Folder and Connection.Connected and Connection ~= Previous)
    assert(F.ESP.Active[Entity] and F.LiveEntitiesSeen[Entity] and #F.Objects.LiveEntities == 1)
    for _ = 1, 5 do F.Changes.LiveEntitiesESPToggle(true) end
    assert(Folder.DescendantAdded.Created == 2 and Folder.DescendantAdded:Count() == 1)
    local Latest = F:Node("Model", "Latest", Folder)
    assert(F.ESP.Active[Latest] and #F.Objects.LiveEntities == 2)
    Observer:Disconnect(); F:Unload()
    assert(Folder.DescendantAdded:Count() == 0 and Entity.Destroying:Count() == 0 and Latest.Destroying:Count() == 0)
    assert(F.World.DescendantAdded:Count() == 0 and F.Rooms.ChildAdded:Count() == 0 and F.Heartbeat:Count() == 0)
    assert(next(F.LiveEntitiesSeen) == nil and next(F.ESP.Objects) == nil and Room.DestroyCount == 0 and Entity.DestroyCount == 0)
end)

check("real Door handler stops heartbeat and removes helpers on nonnil-parent room detach", function()
    local F = fixture()
    local Room = F:Room()
    local Door, Remote = F:Door(Room)
    F:Handle(Door)
    F:Beat()
    assert(Remote.Calls == 1 and #F.Objects.Doors == 1, "Door reach/ESP fixture never ran")
    local Helper = F.Objects.Doors[1]
    Room.Parent = F:Node("Folder", "StreamedOut")
    assert(Door.Parent == Room and Room.Parent ~= nil and not F.M:IsAlive(Door))
    for _ = 1, 10 do F:Beat() end
    assert(Remote.Calls == 1 and Helper.DestroyCount == 1 and #F.Objects.Doors == 0)
    assert(Door.DestroyCount == 0 and Door.Door.DestroyCount == 0)
    assert(F.M:GetStats().Tasks == 0 and F.M:GetStats().Instances == 0)
    F:Unload()
end)

check("PathLights use child events, independent chains, and release every helper without polling", function()
    local F = fixture()
    local RoomA, RoomB = F:Room(), F:Room("2")
    local A, B = F:Node("Folder", "PathLights", RoomA), F:Node("Folder", "PathLights", RoomB)
    local LightA, LightB = F:Light(A), F:Light(B)
    F:Handle(A); F:Handle(B)
    assert(helpers(F) == 4 and #F.Objects.SeekHighlights == 2)
    local BeamA, BeamB = F.Objects.SeekHighlights[1], F.Objects.SeekHighlights[2]
    assert(BeamA.Attachment0.Parent == BeamA.Attachment1.Parent)
    assert(BeamB.Attachment0.Parent == BeamB.Attachment1.Parent, "Sources share PreviousNode")
    F:Light(A)
    assert(helpers(F) == 6 and #F.Objects.SeekHighlights == 3, "ChildAdded did not create a node")
    assert(F.Objects.SeekHighlights[3].Attachment1.Parent == BeamA.Attachment0.Parent)
    assert(LightA:GetAttribute("Highlighted") == nil and LightB:GetAttribute("Highlighted") == nil)
    F:Beat(30)
    assert(helpers(F) == 6 and #F.S.Jobs == 0 and F.M:GetStats().Tasks == 0, "Orphan polling worker")
    RoomA.Parent = nil
    assert(helpers(F) == 2 and #F.Objects.SeekHighlights == 1 and BeamA.DestroyCount == 1)
    F:Light(A)
    assert(helpers(F) == 2 and F.M:IsAlive(B))
    RoomB.Parent = nil
    assert(helpers(F) == 0 and #F.Objects.PathLights == 0 and F.M:GetStats().Instances == 0)
    F:Unload()
end)

check("ending a Seek chase releases helpers and keeps loaded light sources ready for the next chase", function()
    local F = fixture()
    local Room = F:Room()
    local A, B = F:Node("Folder", "PathLights", Room), F:Node("Folder", "PathLights", Room)
    local First, Second = F:Light(A), F:Light(B)
    F:Handle(A); F:Handle(B)
    local OldBeams = table.clone(F.Objects.SeekHighlights)
    local Seek = F:Node("Model", "SeekMovingNewClone", Room)
    F:Handle(Seek)
    Seek:Destroy(); F.M:Sweep()
    assert(helpers(F) == 0 and #F.Objects.SeekHighlights == 0 and F.M:GetStats().Instances == 0)
    assert(First.Parent == A and Second.Parent == B and First.DestroyCount == 0 and Second.DestroyCount == 0)
    assert(A.ChildAdded:Count() == 1 and B.ChildAdded:Count() == 1 and F.M:IsAlive(A) and F.M:IsAlive(B))
    F:Light(A); F:Light(B)
    assert(helpers(F) == 4 and #F.Objects.SeekHighlights == 2)
    for _, Beam in ipairs(F.Objects.SeekHighlights) do
        assert(Beam.Attachment0.Parent == Beam.Attachment1.Parent, "New chase linked to a destroyed node")
    end
    for _, Beam in ipairs(OldBeams) do assert(Beam.DestroyCount == 1) end
    Room.Parent = nil
    assert(helpers(F) == 0 and F.M:GetStats().Instances == 0)
    F:Unload()
end)

check("duplicate queue events handle once; detached PathLights can rebuild on later reentry", function()
    local F = fixture()
    local Room = F:Room()
    local Folder = F:Node("Folder", "PathLights")
    local Light = F:Light(Folder)
    Folder.Parent = Room
    for _ = 1, 100 do F.Functions.QueueObject(Folder) end
    F:Draw()
    assert(#F.Objects.PathLights == 1 and helpers(F) == 2 and Folder.ChildAdded:Count() == 1)
    for _ = 1, 100 do F.Functions.QueueObject(Folder) end
    F:Draw()
    assert(F.Globals.QueueCount == 0 and helpers(F) == 2 and F.Globals.QueueFinished == 2)
    Folder.Parent = nil
    F:Beat()
    assert(helpers(F) == 0 and F.Globals.ProcessedObjects[Folder] == nil and F.RoomOptions[Folder] == nil)
    Folder.Parent = Room
    F:Draw()
    assert(#F.Objects.PathLights == 1 and helpers(F) == 2, "Reentry did not rebuild path helpers")
    assert(Light:GetAttribute("Highlighted") == nil and Folder.ChildAdded:Count() == 1)
    F:Unload()
end)

check("one hundred queued room lifetimes return to the listener, helper, and cache baseline", function()
    local F = fixture()
    local Baseline = F.M:GetStats()
    for I = 1, 100 do
        local Room = F:Room(tostring(I))
        local Folder = F:Node("Folder", "PathLights")
        F:Light(Folder); Folder.Parent = Room
        F:Door(Room)
        F:Draw()
        assert(helpers(F) == 2 and #F.Objects.Doors == 1 and F.Globals.QueueCount == 0)
        Room.Parent = nil
        F:Beat()
        local Stats = F.M:GetStats()
        assert(Stats.Scopes == Baseline.Scopes and Stats.Connections == Baseline.Connections)
        assert(Stats.Tasks == 0 and Stats.Instances == 0 and helpers(F) == 0)
        assert(next(F.RoomOptions) == nil and next(F.Globals.ProcessedObjects) == nil)
        assert(next(F.Globals.QueuedSet) == nil and #F.Objects.Doors == 0 and #F.Objects.PathLights == 0)
        assert(next(F.ESP.Active) == nil and next(F.ESP.ColorTable) == nil and #F.S.Jobs == 0)
    end
    F:Unload()
end)

check("central cleaner drops cancelled in-flight handlers and pending detached queue entries", function()
    local F = fixture()
    local Room = F:Room()
    local Door = F:Door(Room, true)
    F:Draw()
    assert(F.Globals.QueueInFlight == 1 and #F.S.Jobs == 1, "Door wait did not suspend")
    local Queued = F:Node("Folder", "PathLights", Room)
    assert(F.Globals.QueuedSet[Queued] and F.Globals.QueueCount > 0)
    Room.Parent = nil
    F:Beat()
    assert(F.S.Cancels > 0 and #F.S.Jobs == 0 and F.M:GetStats().Tasks == 0)
    assert(F.Globals.QueueInFlight == 0 and F.Globals.QueueCount == 0 and next(F.Globals.ObjectQueue) == nil)
    assert(next(F.Globals.HandlingObjects) == nil and next(F.Globals.QueuedSet) == nil, "Cancelled queue references survived")
    F.S:Advance(30)
    assert(Door.DestroyCount == 0 and helpers(F) == 0 and F.Globals.HandleErrors == 0)
    F:Unload()
end)

check("actual unload cancels workers, empties queues and room caches, and disconnects listeners", function()
    local F = fixture()
    local Room = F:Room()
    local Door, Remote = F:Door(Room, true)
    F:Draw()
    F:Node("Folder", "PathLights", Room)
    assert(F.Globals.QueueCount > 0 and F.Globals.QueueInFlight == 1 and #F.S.Jobs == 1)
    F:Unload()
    F:Beat(30); F:Draw()
    local Stats = F.M:GetStats()
    assert(Stats.Scopes == 0 and Stats.Tasks == 0 and Stats.Connections == 0 and Stats.Instances == 0)
    assert(#F.S.Jobs == 0 and F.Heartbeat:Count() == 0 and F.Render:Count() == 0)
    assert(F.Player:GetAttributeChangedSignal("CurrentRoom"):Count() == 0 and F.World.DescendantAdded:Count() == 0)
    assert(next(F.Globals.ObjectQueue) == nil and next(F.Globals.ProcessedObjects) == nil)
    assert(next(F.Globals.HandlingObjects) == nil and count(F.RoomOptions) == 0 and next(F.ESP.ColorTable) == nil)
    assert(next(F.Globals.QueuedSet) == nil, "Unload retained queued source instances")
    assert(Remote.Calls == 0 and Door.DestroyCount == 0 and Room.DestroyCount == 0)
end)

check("fog detach/reentry restores density without Destroying closures or retained connections", function()
    local F = fixture()
    F:SetToggle("RemoveCameraFog", true)
    local Fog = F:Node("Atmosphere", "Atmosphere")
    local Baseline = #F.Connections
    for _ = 1, 100 do
        Fog.Density = 0.4; Fog.Parent = F.Lighting
        F.Functions.WatchFog(Fog)
        assert(Fog.Density == 0 and #F.Globals.FogInstances == 1)
        Fog.Density = 0.6
        assert(Fog.Density == 0 and Fog:GetAttribute("Density_Old") == 0.6)
        Fog.Parent = nil
        assert(Fog.Density == 0.6 and next(F.Globals.FogConnections) == nil)
        assert(#F.Globals.FogInstances == 0 and #F.Connections == Baseline)
        assert(Fog:GetPropertyChangedSignal("Density"):Count() == 0 and Fog.Destroying.Created == 0)
    end
    Fog.Parent = F.Lighting
    local Cache = F.Globals.DroneStampedeState.CachedTimeValues
    Cache[1] = F:Node("NumberValue", "Clock", F.World)
    F:Unload()
    assert(Fog.Density == 0.6 and Fog.DestroyCount == 0 and next(Cache) == nil)
    assert(next(F.Globals.FogConnections) == nil and #F.Globals.FogInstances == 0)
    assert(Fog:GetPropertyChangedSignal("Density"):Count() == 0 and F.Lighting.DescendantRemoving:Count() == 0)
    assert(F.Lighting.DescendantAdded:Count() == 0)
end)

check("Rooms paths release native failures and computed paths while normal movement still uses MoveTo", function()
    for _, Mode in ipairs({ "error", "no path", "success" }) do
        local F = movementFixture()
        F.Mode, F.Env.Floor = Mode, "Rooms"
        local Room, Exit = F:PathRoom()
        F:SetToggle("RoomsAutoWalk", true)
        F:Beat()
        local Path = assert(F.Paths[1], "PathfindingService was not called")
        assert(Path.From == F.Root.Position and Path.To == Exit.Position and Path.DisposeCalls == 1)
        if Mode == "error" then
            assert(#F.Warnings == 1 and #F.Moves == 0 and F.M:GetStats().Instances == 0)
        elseif Mode == "no path" then
            assert(F.Moves[1] == Exit.Position and F.M:GetStats().Instances == 0)
        else
            assert(#F.Globals.RoomsNodesFolder:GetChildren() == 1 and F.Globals.RoomsAutoWalkActive)
            F:Draw(); F.S:Advance(0.02)
            assert(F.Moves[1].X == 2 and not F.Globals.RoomsAutoWalkActive)
        end
        assert(F.Globals.RoomsAutoWalkOwner == nil and F.M:GetStats().Tasks == 0)
        assert(F.Render:Count() == 1 and Room.DestroyCount == 0)
        F:Unload()
    end
end)

check("target detach cancels movement waits and render steps, removes stuck nodes, and permits the next target", function()
    local F = movementFixture()
    F.Env.Floor, F.Waypoints = "Rooms", { { Position = vector(20, 0, 0) } }
    local Room = F:PathRoom()
    F:SetToggle("RoomsAutoWalk", true)
    F:Beat(); F:Draw(); F.S:Advance(0.1)
    local Stuck = assert(F.Globals.RoomsNodesFolder:FindFirstChild("StuckPart"), "Timeout never made a stuck node")
    F.Heartbeat:Fire(0)
    assert(F.Render:Count() == 2 and F.M:GetStats().Tasks == 1 and #F.S.Jobs == 1)
    local Moves = #F.Moves
    Room.Parent = nil
    assert(F.S.Cancels > 0 and F.Render:Count() == 1 and #F.S.Jobs == 0)
    assert(Stuck.DestroyCount == 1 and #F.Globals.RoomsNodesFolder:GetChildren() == 0 and next(F.NodeOwners) == nil)
    F:Beat()
    assert(not F.Globals.RoomsAutoWalkActive and F.Globals.RoomsAutoWalkOwner == nil)
    assert(#F.Moves == Moves and F.M:GetStats().Instances == 0)
    local NextRoom = F:PathRoom("2")
    F.Env.LatestRoom.Value = 2
    F:Beat(); F:Draw()
    assert(#F.Paths == 3 and #F.Moves > Moves and F.Globals.RoomsAutoWalkActive)
    F:Unload()
    assert(F.Render:Count() == 0 and #F.S.Jobs == 0 and F.M:GetStats().Instances == 0)
    assert(Room.DestroyCount == 0 and NextRoom.DestroyCount == 0)
end)

check("Eyestalk rooms cancel pending paths, release failed retries, and rebuild helpers for each reentry", function()
    local F = movementFixture()
    F:SetToggle("ShowEyestalkPathToggle", true)
    F.ComputeDelay = 10
    local Room = F:PathRoom("1", "Eyestalk")
    assert(F.M:GetStats().Tasks == 1 and F.M:GetStats().Instances == 1)
    Room.Parent = nil
    F.S:Advance(11)
    assert(F.Paths[1].DisposeCalls == 1 and #F.S.Jobs == 0 and helpers(F) == 0)
    F.ComputeDelay, F.Mode = nil, "error"
    Room.Parent = F.Rooms
    F.S:Advance(0.6)
    assert(#F.Paths >= 4 and F.M:GetStats().Instances == 0 and #F.S.Jobs == 1)
    Room.Parent = nil
    F.Mode, F.Waypoints = "success", { { Position = vector(2) }, { Position = vector(6) } }
    for _ = 1, 2 do
        Room.Parent = F.Rooms; F.S:Advance(0.1)
        assert(helpers(F) == 4 and #F.Objects.EyestalkHighlights == 2 and Room:GetAttribute("PathFound") == nil)
        assert(F.M:GetStats().Tasks == 0 and #F.S.Jobs == 0)
        Room.Parent = nil
        assert(helpers(F) == 0 and #F.Objects.EyestalkHighlights == 0 and F.M:GetStats().Instances == 0)
    end
    for _, Path in ipairs(F.Paths) do assert(Path.DisposeCalls == 1) end
    assert(Room.DestroyCount == 0)
    F:Unload()
end)

check("archived rooms return within Workspace through the room queue and rebuild PathLights once", function()
    local F = fixture()
    local Archive = F:Node("Folder", "Archive", F.World)
    local Room = F:Node("Model", "1")
    local Folder = F:Node("Folder", "PathLights", Room)
    local Light = F:Light(Folder)
    Room.Parent = F.Rooms; F:Draw()
    local Added = 0
    local C = F.World.DescendantAdded:Connect(function(Object)
        if Object == Room or Object == Folder or Object == Light then Added += 1 end
    end)
    local Beam = F.Objects.SeekHighlights[1]
    Room.Parent = Archive
    assert(Room:IsDescendantOf(F.World) and helpers(F) == 0 and Beam.DestroyCount == 1)
    Room.Parent = F.Rooms; F:Draw()
    assert(Added == 0, "Mock emitted Workspace additions for an internal move")
    assert(helpers(F) == 2 and #F.Objects.PathLights == 1 and Folder.ChildAdded:Count() == 1)
    F:Draw(); assert(helpers(F) == 2 and F.Objects.SeekHighlights[1] ~= Beam)
    C:Disconnect(); F:Unload()
end)

check("archived prompts restore false values and reapply reach from the original settings", function()
    local F = fixture()
    F:SetToggle("InstantPrompts", true)
    F.Options.PromptReachSlider = { Value = 2 }
    local Room = F:Node("Model", "1")
    local Prompt = F:Node("ProximityPrompt", "ActivateEventPrompt", Room)
    Prompt.HoldDuration, Prompt.MaxActivationDistance, Prompt.RequiresLineOfSight = 2, 10, false
    Room.Parent = F.Rooms; F:Draw()
    assert(Prompt.HoldDuration == 0 and Prompt.MaxActivationDistance == 20 and #F.Objects.Prompts == 1)
    Prompt.RequiresLineOfSight = true
    Room.Parent = F:Node("Folder", "Archive", F.World)
    assert(Prompt.HoldDuration == 2 and Prompt.MaxActivationDistance == 10 and Prompt.RequiresLineOfSight == false)
    assert(#F.Objects.Prompts == 0 and Prompt.DestroyCount == 0)
    Room.Parent = F.Rooms; F:Draw()
    assert(Prompt.HoldDuration == 0 and Prompt.MaxActivationDistance == 20 and Prompt:GetAttribute("MaxActivationDistance_Old") == 10)
    F:Unload()
    assert(Prompt.HoldDuration == 2 and Prompt.MaxActivationDistance == 10 and Prompt.RequiresLineOfSight == false)
end)

check("one hundred water bypass toggles release platforms while their room and water stay loaded", function()
    local F = fixture()
    F.Env.LatestRoom = { Value = 1 }
    local Room = F:Room()
    local Water = F:Node("Part", "Water", Room)
    F.M:Sweep()
    local Baseline = F.M:GetStats()
    for _ = 1, 100 do
        F:SetToggle("BypassWater", true); F.S:Advance(3)
        local Platform = assert(F.WaterParts[Water], "Water bypass platform was not created")
        assert(Platform.Parent == Room and F.M:GetStats().Instances == 1)
        F:SetToggle("BypassWater", false); F.M:Sweep()
        local Stats = F.M:GetStats()
        assert(Platform.DestroyCount == 1 and next(F.WaterParts) == nil and Stats.Instances == 0)
        assert(Stats.Scopes == Baseline.Scopes and Stats.Connections == Baseline.Connections and Stats.Tasks == 0)
        assert(#F.S.Jobs == 0 and Water.Parent == Room and Water.DestroyCount == 0 and Room.DestroyCount == 0)
    end
    F:Unload()
end)

check("persistent notification waits release archived sources and stop on unload", function()
    local F = fixture()
    local Room, Peer = F:Room(), F:Room("2")
    local Source = F:Node("Model", "Entity", Room)
    local Other = F:Node("Model", "Entity", Peer)
    local First = F.S.Task.spawn(F.Functions.WaitNotificationSource, Source)
    local Second = F.S.Task.spawn(F.Functions.WaitNotificationSource, Other)
    F.S:Advance(0.2)
    assert(coroutine.status(First) == "suspended" and coroutine.status(Second) == "suspended")
    Room.Parent = F:Node("Folder", "Archive", F.World)
    F.S:Advance(0.15)
    assert(Source.Parent == Room and Source.DestroyCount == 0 and coroutine.status(First) == "dead")
    assert(coroutine.status(Second) == "suspended" and #F.S.Jobs == 1)
    local Stale = F.S.Task.spawn(F.Functions.WaitNotificationSource, Source)
    assert(coroutine.status(Stale) == "dead", "An already retired source installed a wait")
    F:Unload(); F.S:Advance(0.15)
    assert(coroutine.status(Second) == "dead" and #F.S.Jobs == 0)
    assert(Other.DestroyCount == 0 and Peer.DestroyCount == 0)
end)

print(string.format("%d passed, %d failed", Passed, Failed))
assert(Failed == 0, "DOORS Main memory regressions failed")
