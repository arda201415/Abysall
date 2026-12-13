-- source: Games/Doors/Main.luau

local Base, Passed, Failed = getfenv(), 0, 0
local Main = source("Games/Doors/Main.luau"):gsub("\r\n", "\n")

local function section(First, Last)
    local Start = assert(Main:find(First, 1, true), "Missing source start " .. First)
    local Finish = assert(Main:find(Last, Start + #First, true), "Missing source end " .. Last)
    return Main:sub(Start, Finish - 1)
end

local AutoPlay = section('Globals.AutoPlayRunning = false\nGlobals.AutoPlayState = ""', "\nlocal PromptCooldown =")
local Unload = section("Library:OnUnload(function()", "\nwhile not Unloaded and not Globals.MainUI do")

local function check(Name, Callback)
    local Ok, Err = pcall(Callback)
    if Ok then
        Passed += 1
        print("PASS " .. Name)
    else
        Failed += 1
        print("FAIL " .. Name .. ": " .. tostring(Err))
    end
end

local Vector = {}
local function vector(X, Y, Z)
    return setmetatable({ X = X, Y = Y or 0, Z = Z or 0 }, Vector)
end
function Vector.__sub(A, B) return vector(A.X - B.X, A.Y - B.Y, A.Z - B.Z) end
function Vector.__add(A, B) return vector(A.X + B.X, A.Y + B.Y, A.Z + B.Z) end
function Vector.__mul(A, Scale) return vector(A.X * Scale, A.Y * Scale, A.Z * Scale) end
function Vector.__index(Self, Key)
    local Length = math.sqrt(Self.X * Self.X + Self.Y * Self.Y + Self.Z * Self.Z)
    if Key == "Magnitude" then return Length end
    if Key == "Unit" then return vector(Self.X / Length, Self.Y / Length, Self.Z / Length) end
    return nil
end

local Instances = setmetatable({}, { __mode = "k" })
local function node(Class, Name, Parent)
    local Object = { ClassName = Class, Name = Name, Parent = Parent, Children = {}, Lookups = {},
        Attributes = {}, Position = vector(0) }
    Instances[Object] = true
    if Parent then table.insert(Parent.Children, Object) end
    function Object:IsA(Kind)
        return Kind == self.ClassName or Kind == "Instance" or (self.ClassName == "Part" and Kind == "BasePart")
    end
    function Object:GetPivot()
        self.PivotReads = (self.PivotReads or 0) + 1
        return { Position = self.Position }
    end
    function Object:GetDescendants()
        local Result = {}
        for _, Child in ipairs(self.Children) do
            table.insert(Result, Child)
            for _, Descendant in ipairs(Child:GetDescendants()) do table.insert(Result, Descendant) end
        end
        return Result
    end
    function Object:FindFirstChild(ChildName, Recursive)
        table.insert(self.Lookups, { Name = ChildName, Recursive = Recursive })
        for _, Child in ipairs(Recursive and self:GetDescendants() or self.Children) do
            if Child.Name == ChildName then return Child end
        end
        return nil
    end
    function Object:FindFirstChildOfClass(Kind)
        for _, Child in ipairs(self.Children) do if Child:IsA(Kind) then return Child end end
        return nil
    end
    function Object:GetAttribute(Key) return self.Attributes[Key] end
    function Object:SetAttribute(Key, Value) self.Attributes[Key] = Value end
    function Object:Destroy() self.Parent = nil end
    return Object
end

local function fixture()
    local F = { Clock = 0, Moves = {}, Computations = {}, DestroyedPaths = 0, Fired = {}, Notices = {},
        RemotesFired = 0, GameSpeedResets = 0, ESPSpeeds = {}, Errors = {} }
    F.World = node("Workspace", "Workspace")
    F.Rooms = node("Folder", "CurrentRooms", F.World)
    F.Player = {}
    F.Toggle = { Value = true }
    F.Globals = { BreakerBoxFinishedNotified = true, OldFog = 100,
        DroneStampedeState = { CachedClockLabels = {}, CachedTimeValues = {}, CachedArchivesClocks = {} },
        SeekNodesFolder = node("Folder", "SeekNodes", F.World),
        RoomsNodesFolder = node("Folder", "RoomsNodes", F.World) }
    for _, Name in ipairs({ "ObjectQueue", "HandlingObjects", "ProcessedObjects", "QueuedSet", "Stuck",
        "HonchoBoxes", "FogInstances", "FogConnections" }) do F.Globals[Name] = {} end
    F.Objects = { Entities = {}, Prompts = {}, SeekBridges = {} }
    F.Session = { ESPLibrary = { Unload = function() table.insert(F.ESPSpeeds, F.Humanoid.WalkSpeed) end } }
    F.GameGlobals = { Abysall = F.Session }
    function F:Respawn(Speed)
        local Character = node("Model", "Character", self.World)
        local Root = node("Part", "HumanoidRootPart", Character)
        local Humanoid = node("Humanoid", "Humanoid", Character)
        Humanoid.Health, Humanoid.WalkSpeed = 100, Speed
        function Humanoid:MoveTo(Position)
            table.insert(F.Moves, { Humanoid = self, Position = Position, Thread = coroutine.running() })
            if F.OnMove then F.OnMove(Position, Root) else Root.Position = Position end
        end
        self.Player.Character, self.Root, self.Humanoid = Character, Root, Humanoid
        if self.Environment then
            self.Environment.Character, self.Environment.Humanoid = Character, Humanoid
        end
        return Humanoid
    end
    F:Respawn(16)
    function F.Player:DistanceFromCharacter(Position) return (Position - F.Root.Position).Magnitude end
    function F.Player:GetAttribute() return nil end
    local Environment = setmetatable({
        Abysall = F.Session, getgenv = function() return F.GameGlobals end,
        LocalPlayer = F.Player, Globals = F.Globals, Objects = F.Objects,
        CurrentRooms = F.Rooms, Toggles = { AutoPlay = F.Toggle },
        Character = F.Player.Character, Humanoid = F.Humanoid, OldJump = true, OldSlide = false,
        RoomResources = { Active = true, Destroy = function(Self) Self.Active = false end },
        DetachDoorsHooks = function() end, RestoreCreakModels = function() end,
        -- Keep native type(). Mock Instances are tables recognized only by typeof().
        typeof = function(Value)
            if Instances[Value] then return "Instance" end
            if getmetatable(Value) == Vector then return "Vector3" end
            return Base.typeof(Value)
        end,
        Vector3 = { new = vector }, tick = function() return F.Clock end,
        warn = function() end,
        pcall = function(Callback, ...)
            local Result = table.pack(Base.pcall(Callback, ...))
            if not Result[1] then table.insert(F.Errors, tostring(Result[2])) end
            return table.unpack(Result, 1, Result.n)
        end,
        task = {
            wait = function(Seconds)
                local Delay = Seconds or 1 / 60
                F.Clock += Delay
                if F.OnWait then F.OnWait(Delay) end
                return Delay
            end,
            spawn = function() error("Unexpected AutoPlay worker in synchronous fixture") end,
        },
        OnChange = function(Name, Callback)
            assert(Name == "AutoPlay" and F.ToggleChanged == nil, "Expected one Auto Play toggle")
            F.ToggleChanged = Callback
        end,
        Library = { OnUnload = function(_, Callback) F.Unload = Callback end },
        Functions = {
            RestoreInfinitePromptHolds = function() end, StopVelocityManipulation = function() end,
            ApplyPositionSpoof = function() end,
            GetCurrentSpeed = function()
                F.GameSpeedResets += 1
                return 29
            end,
            Notify = function(Message) table.insert(F.Notices, Message) end,
            FirePrompt = function(Prompt)
                table.insert(F.Fired, Prompt)
                if F.OnFire then F.OnFire(Prompt) end
            end,
        },
        RemotesFolder = { EBF = { FireServer = function() F.RemotesFired += 1 end } },
        Services = { Workspace = F.World, Lighting = { FogEnd = 100 }, PathfindingService = {
            CreatePath = function(_, Settings)
                F.PathSettings = Settings
                local Path = {}
                function Path:ComputeAsync(From, To)
                    table.insert(F.Computations, { From = From, To = To })
                    self.Target = To
                end
                function Path:GetWaypoints() return F.PathWaypoints or { { Position = self.Target } } end
                function Path:Destroy() F.DestroyedPaths += 1 end
                return Path
            end,
        } },
    }, { __index = Base })
    for _, Name in ipairs({ "Connections", "ESPConnections", "RoomESPOptions", "ESPBlacklist", "RoomNodeOwners",
        "PartProperties", "FakePrompts", "DroneWalkedIntoParents", "WaterParts", "ForgetProcessing", "ForgetNotified",
        "DupeDoorWatchers", "LiveEntitiesSeen", "PromptCooldown", "PromptsToFire", "Modules", "FakeEvents", "CreakModels" }) do
        Environment[Name] = {}
    end
    F.Environment = Environment
    local Text = "local Session = Abysall\nlocal Unloaded = false\n" .. AutoPlay .. "\n" .. Unload .. [[
return {
    WalkToInstance = AutoPlayWalkToInstance, FirePromptIn = AutoPlayFirePromptIn,
    Breaker = AutoPlayBreaker, EnsureWalkSpeed = AutoPlayEnsureWalkSpeed,
    RestoreWalkSpeed = AutoPlayRestoreWalkSpeed, AvoidFigure = AutoPlayAvoidFigure, On = AutoPlayOn,
}
]]
    F.API = setfenv(assert(loadstring(Text, "Doors/AutoPlay")), Environment)()
    function F:Disable()
        self.Toggle.Value = false
        self.ToggleChanged(false)
    end
    return F
end

local function workerFixture()
    local F = fixture()
    local Scheduler = { Jobs = {}, Started = {}, Cancelled = {}, PromptThreads = {} }
    local function resume(Thread, Delay)
        local Ok, Wait = coroutine.resume(Thread, Delay)
        assert(Ok, tostring(Wait))
        if coroutine.status(Thread) ~= "dead" then
            assert(type(Wait) == "number" and Wait > 0, "Worker yielded without a positive task.wait")
            table.insert(Scheduler.Jobs, { Thread = Thread, At = F.Clock + Wait, Delay = Wait })
        end
    end
    F.Environment.task = {
        spawn = function(Callback)
            local Thread = if type(Callback) == "thread" then Callback else coroutine.create(Callback)
            assert(F.Globals.AutoPlayThread == Thread, "Worker started before its thread was registered")
            table.insert(Scheduler.Started, Thread)
            resume(Thread)
            return Thread
        end,
        wait = function(Seconds) return coroutine.yield(Seconds or 1 / 60) end,
        cancel = function(Thread)
            assert(Thread ~= coroutine.running(), "Stop attempted to cancel its current worker")
            Scheduler.Cancelled[Thread] = true
            assert(coroutine.close(Thread))
        end,
    }
    function Scheduler:Advance(Seconds)
        local Target, Budget = F.Clock + Seconds, 10000
        while true do
            local First
            for Index, Job in ipairs(self.Jobs) do
                if Job.At <= Target and (not First or Job.At < self.Jobs[First].At) then First = Index end
            end
            if not First then break end
            Budget -= 1
            assert(Budget > 0, "Auto Play worker exceeded the virtual scheduler budget")
            local Job = table.remove(self.Jobs, First)
            F.Clock = Job.At
            if not self.Cancelled[Job.Thread] then resume(Job.Thread, Job.Delay) end
        end
        F.Clock = Target
    end
    F.Scheduler = Scheduler
    F.Environment.LatestRoom = { Value = 1 }
    local Room = node("Model", "1", F.Rooms)
    node("ProximityPrompt", "UnlockPrompt", Room)
    node("ProximityPrompt", "SkullPrompt", Room)
    local Door = node("Model", "Door", Room)
    node("Part", "Door", Door).Position = vector(12)
    F.DoorOpens = 0
    Door.ClientOpen = {
        FireServer = function() F.DoorOpens += 1 end,
        Fire = function() F.DoorOpens += 1 end,
    }
    F.OnFire = function() table.insert(Scheduler.PromptThreads, coroutine.running()) end
    function F:Enable()
        self.Toggle.Value = true
        self.ToggleChanged(true)
    end
    return F
end

check("Auto Play walks to a BasePart through path computation and MoveTo", function()
    local F = fixture()
    local Target = node("Part", "Door", F.World)
    Target.Position = vector(12, 3, -8)
    assert(type(Target) == "table", "Fixture must retain native type semantics")
    assert(F.API.WalkToInstance(Target, 2), "Valid BasePart was rejected")
    assert(#F.Computations == 1 and F.Computations[1].To == Target.Position, "Target never reached path computation")
    assert(#F.Moves == 1 and F.Moves[1].Position == Target.Position, "Humanoid never moved to the path waypoint")
    assert(F.DestroyedPaths == 1 and F.PathSettings.AgentCanJump == true and F.PathSettings.AgentCanClimb == false)
end)

check("Auto Play resolves a Model pivot without a PrimaryPart", function()
    local F = fixture()
    local Target = node("Model", "Door", F.World)
    Target.Position = vector(-10, 4, 6)
    assert(Target.PrimaryPart == nil and F.API.WalkToInstance(Target, 2), "Valid Model was rejected")
    assert(Target.PivotReads == 1 and #F.Computations == 1 and F.Computations[1].To == Target.Position)
    assert(#F.Moves == 1 and F.Moves[1].Position == Target.Position)
end)

check("Auto Play rejects non-Instances and Instances without a position", function()
    local F = fixture()
    assert(not F.API.WalkToInstance(nil))
    for _, Target in ipairs({ false, 12, "Door", {}, vector(2), node("Folder", "Room") }) do
        assert(not F.API.WalkToInstance(Target), "Invalid movement target was accepted")
    end
    assert(#F.Computations == 0 and #F.Moves == 0)
end)

check("Auto Play dispatches matching room prompts up to its limit", function()
    local F = fixture()
    local Room = node("Model", "1", F.Rooms)
    local Host = node("Part", "Host", Room)
    node("ProximityPrompt", "IgnorePrompt", Host)
    local First = node("ProximityPrompt", "UnlockPrompt", Host)
    local Second = node("ProximityPrompt", "UnlockPrompt", Room)
    node("ProximityPrompt", "UnlockPrompt", Room)
    local Count = F.API.FirePromptIn(Room, function(Prompt) return Prompt.Name == "UnlockPrompt" end, 2)
    assert(Count == 2 and #F.Fired == 2, "Room prompt selection or limit failed")
    assert(F.Fired[1] == First and F.Fired[2] == Second)
end)

check("Auto Play dispatches every room prompt when predicate and limit are absent", function()
    local F = fixture()
    local Room = node("Model", "1", F.Rooms)
    local First = node("ProximityPrompt", "ModulePrompt", Room)
    local Second = node("ProximityPrompt", "FusesPrompt", Room)
    assert(F.API.FirePromptIn(Room) == 2, "Valid room was rejected")
    assert(#F.Fired == 2 and F.Fired[1] == First and F.Fired[2] == Second)
    assert(F.API.FirePromptIn({}) == 0 and F.API.FirePromptIn(nil) == 0)
end)

check("Auto Play prompt dispatch observes toggle-off before and during traversal", function()
    for _, Enabled in ipairs({ false, true }) do
        local F = fixture()
        local Room = node("Model", "1", F.Rooms)
        node("ProximityPrompt", "UnlockPrompt", Room)
        node("ProximityPrompt", "UnlockPrompt", Room)
        F.Toggle.Value = Enabled
        F.OnFire = function() F:Disable() end
        local Expected = if Enabled then 1 else 0
        assert(F.API.FirePromptIn(Room) == Expected and #F.Fired == Expected, "Dispatch ignored toggle state")
    end
end)

check("Auto Play breaker lookup searches the supplied room recursively", function()
    local F = fixture()
    local Room = node("Model", "100", F.Rooms)
    local Breaker = node("Model", "ElevatorBreaker", node("Folder", "Assets", Room))
    Breaker.Position = vector(10)
    assert(F.API.Breaker(Room))
    local Lookup = assert(Room.Lookups[1], "Supplied room never received FindFirstChild")
    assert(Lookup.Name == "ElevatorBreaker" and Lookup.Recursive == true)
    assert(#F.Rooms.Lookups == 0, "Existing room breaker was missed and fallback lookup ran")
    assert(#F.Computations == 1 and F.Computations[1].To == Breaker.Position)
end)

check("Auto Play toggle-off restores its Humanoid's original WalkSpeed", function()
    local F = fixture()
    F.Humanoid.WalkSpeed = 0
    F.API.EnsureWalkSpeed()
    F.API.EnsureWalkSpeed()
    assert(F.Humanoid.WalkSpeed == 16, "Zero-speed Humanoid was never enabled for MoveTo")
    F:Disable()
    assert(F.Humanoid.WalkSpeed == 0, "Repeated setup overwrote the original WalkSpeed")
    F.API.RestoreWalkSpeed()
    assert(F.Humanoid.WalkSpeed == 0)
end)

check("Auto Play restores each Humanoid's own WalkSpeed across respawn", function()
    for _, Speed in ipairs({ 8, 0.5 }) do
        local F = fixture()
        local Old = F.Humanoid
        Old.WalkSpeed = 0
        F.API.EnsureWalkSpeed()
        local New = F:Respawn(Speed)
        F.API.EnsureWalkSpeed()
        assert(New.WalkSpeed == (if Speed < 1 then 16 else Speed), "Respawn speed setup failed")
        F:Disable()
        assert(Old.WalkSpeed == 0, "Original Humanoid retained Auto Play's speed")
        assert(New.WalkSpeed == Speed, "Old Humanoid's baseline was written onto the respawn")
    end
end)

check("Auto Play restores its previous Humanoid while Character is absent", function()
    local F = fixture()
    local Humanoid = F.Humanoid
    Humanoid.WalkSpeed = 0
    F.API.EnsureWalkSpeed()
    F.Player.Character = nil
    F:Disable()
    assert(Humanoid.WalkSpeed == 0, "Restoration depended on the current Character")
end)

check("Main full unload preserves restored speed and resets an untouched Humanoid", function()
    for _, Speed in ipairs({ 0, 8 }) do
        local F = fixture()
        F.Humanoid.WalkSpeed, F.Humanoid.JumpPower = Speed, 77
        F.API.EnsureWalkSpeed()
        assert(F.Humanoid.WalkSpeed == (if Speed == 0 then 16 else Speed))
        F.Unload()
        assert(#F.Errors == 0, table.concat(F.Errors, "\n"))
        local ExpectedSpeed = if Speed == 0 then 0 else 29
        local ExpectedResets = if Speed == 0 then 0 else 1
        assert(F.GameSpeedResets == ExpectedResets, "Unload speed-reset guard lost ownership of the baseline")
        assert(F.Humanoid.WalkSpeed == ExpectedSpeed, "Late unload reset overwrote the restored baseline")
        assert(F.Humanoid.JumpPower == 5, "Full unload never reached its late Humanoid cleanup")
        assert(#F.ESPSpeeds > 0, "Full unload never reached ESP cleanup")
        for _, ObservedSpeed in ipairs(F.ESPSpeeds) do
            assert(ObservedSpeed == ExpectedSpeed, "Cleanup observed the wrong final WalkSpeed")
        end
        assert(not F.Environment.RoomResources.Active and F.GameGlobals.Abysall == nil)
        assert(not F.API.On() and not F.Globals.AutoPlayRunning)
    end
end)

check("Auto Play withdraws from Figure within 60 studs while preserving speed", function()
    for _, Distance in ipairs({ 61, 60, 20, 0 }) do
        local F = fixture()
        F.Humanoid.WalkSpeed = 21
        local Figure = node("Model", "Figure", F.World)
        Figure.PrimaryPart = node("Part", "HumanoidRootPart", Figure)
        Figure.PrimaryPart.Position = vector(Distance)
        table.insert(F.Objects.Entities, Figure)
        assert(F.API.AvoidFigure() == (Distance <= 60))
        if Distance <= 60 then
            assert(#F.Moves == 1 and (F.Moves[1].Position - Figure.PrimaryPart.Position).Magnitude >= 60)
        else
            assert(#F.Moves == 0)
        end
        assert(F.Humanoid.WalkSpeed == 21, "Figure avoidance changed WalkSpeed")
    end
end)

check("Auto Play clears a stationary Figure boundary before resuming a safe waypoint", function()
    for _, Distance in ipairs({ 20, 60 }) do
        for _, ArrivalTolerance in ipairs({ 0, 1 }) do
            local F = fixture()
            F.Humanoid.WalkSpeed = 21
            F.Root.Position = vector(-Distance)
            local Target = node("Part", "Door", F.World)
            Target.Position = vector(-100)
            local Figure = node("Model", "Figure", F.World)
            Figure.PrimaryPart = node("Part", "HumanoidRootPart", Figure)
            table.insert(F.Objects.Entities, Figure)
            local Withdrawals, Progress = 0, 0
            F.OnMove = function(Position, Root)
                if Position == Target.Position then
                    Progress += 1
                    assert((Root.Position - Figure.PrimaryPart.Position).Magnitude > 60,
                        "Waypoint resumed inside the Figure activation boundary")
                    Root.Position = Position
                else
                    Withdrawals += 1
                    local Direction = (Figure.PrimaryPart.Position - Position).Unit
                    Root.Position = Position + Direction * ArrivalTolerance
                end
                assert(F.Humanoid.WalkSpeed == 21, "Figure clearance changed WalkSpeed")
            end
            assert(F.API.WalkToInstance(Target, 2), "Stationary Figure trapped walking at the retreat boundary")
            assert(Withdrawals == 1 and Progress == 1 and F.Root.Position == Target.Position,
                "Walking kept retreating after reaching the safe side of the boundary")
            assert(F.Clock <= 0.2 and F.DestroyedPaths == 1 and #F.Errors == 0)
        end
    end
end)

check("Auto Play pauses waypoint progress while Figure approaches during a walk", function()
    local F = fixture()
    F.Humanoid.WalkSpeed = 21
    local Target = node("Part", "Door", F.World)
    Target.Position = vector(-100)
    local Figure = node("Model", "Figure", F.World)
    Figure.PrimaryPart = node("Part", "HumanoidRootPart", Figure)
    Figure.PrimaryPart.Position = vector(61)
    table.insert(F.Objects.Entities, Figure)
    local Waits, Withdrawals = 0, 0
    F.OnMove = function(Position, Root)
        if Waits == 0 then
            assert(Figure.PrimaryPart.Position.X == 61 and Position == Target.Position)
        elseif Waits <= 2 then
            assert(Figure.PrimaryPart.Position.X == 20 and Position ~= Target.Position,
                "Waypoint progress continued while Figure was close")
            assert((Position - Figure.PrimaryPart.Position).Magnitude >= 60 and Position.X < Root.Position.X,
                "Withdrawal target failed to preserve the 60-stud distance")
            Withdrawals += 1
        else
            assert(Waits == 3 and Figure.PrimaryPart.Position.X == 80 and Position == Target.Position,
                "Waypoint progress failed to resume after Figure moved away")
            Root.Position = Position
        end
        assert(F.Humanoid.WalkSpeed == 21, "Walking avoidance changed WalkSpeed")
    end
    F.OnWait = function()
        Waits += 1
        if Waits == 1 then Figure.PrimaryPart.Position = vector(20) end
        if Waits == 3 then Figure.PrimaryPart.Position = vector(80) end
        assert(Waits <= 3, "Walk failed to finish after Figure moved away")
    end
    assert(F.API.WalkToInstance(Target, 2), "Walking did not resume after Figure withdrawal")
    assert(Waits == 3 and Withdrawals == 2 and #F.Moves == 4, "Walking skipped a live Figure check")
    assert(F.Root.Position == Target.Position and F.Humanoid.WalkSpeed == 21 and F.DestroyedPaths == 1)
    assert(#F.Errors == 0, table.concat(F.Errors, "\n"))
end)

check("Auto Play direct fallback requires arrival and times out when movement stalls", function()
    for _, Arrives in ipairs({ false, true }) do
        local F = fixture()
        local Target = node("Part", "Door", F.World)
        Target.Position = vector(30)
        F.PathWaypoints = {}
        F.OnMove = function(Position, Root)
            if Arrives and F.Clock >= 0.2 then Root.Position = Position end
        end
        assert(F.API.WalkToInstance(Target, 5) == Arrives, "Fallback reported the wrong arrival result")
        if Arrives then
            assert(F.Root.Position == Target.Position and F.Clock >= 0.2 and F.Clock < 5,
                "Fallback success lacked observed arrival")
        else
            assert(F.Root.Position.X == 0 and F.Clock > 5 and F.Clock <= 5.2,
                "Stalled fallback failed to honor its timeout")
        end
        assert(#F.Computations == 1 and F.DestroyedPaths == 1 and #F.Moves > 0)
        for _, Move in ipairs(F.Moves) do assert(Move.Position == Target.Position, "Fallback lost its destination") end
        assert(#F.Errors == 0, table.concat(F.Errors, "\n"))
    end
end)

check("Auto Play rapid off/on closes the suspended worker before replacement actions", function()
    local F = workerFixture()
    F:Enable()
    local Old = assert(F.Globals.AutoPlayThread, "Toggle-on did not register its worker")
    assert(coroutine.status(Old) == "suspended" and #F.Fired == 1, "Worker never suspended during prompt wait")
    F:Disable()
    assert(F.Scheduler.Cancelled[Old] and coroutine.status(Old) == "dead", "Toggle-off left its worker resumable")
    assert(F.Globals.AutoPlayThread == nil and not F.Globals.AutoPlayRunning)
    local Stops = #F.Moves
    assert(Stops == 1 and F.Moves[Stops].Position == F.Root.Position,
        "Toggle-off left the Humanoid moving toward its last waypoint")
    F:Enable()
    local New = assert(F.Globals.AutoPlayThread)
    assert(New ~= Old and #F.Scheduler.Started == 2, "Rapid toggle failed to start exactly one replacement")
    assert(F.Scheduler.Started[1] == Old and F.Scheduler.Started[2] == New)
    local BeforeResume = #F.Fired
    F.Scheduler:Advance(0.7)
    assert(#F.Fired > BeforeResume and #F.Moves > 0, "Replacement never progressed through prompts and movement")
    for Index = BeforeResume + 1, #F.Fired do
        assert(F.Scheduler.PromptThreads[Index] == New, "Retired worker dispatched another prompt")
    end
    for Index = Stops + 1, #F.Moves do assert(F.Moves[Index].Thread == New, "Retired worker issued another MoveTo") end
    assert(F.Globals.AutoPlayThread == New and F.Globals.AutoPlayRunning)
    F.Toggle.Value = false
    F.Scheduler:Advance(1)
    assert(coroutine.status(New) == "dead" and not F.Scheduler.Cancelled[New], "Worker did not finish normally")
    assert(F.Globals.AutoPlayThread == nil and not F.Globals.AutoPlayRunning and F.Globals.AutoPlayState == "")
    assert(#F.Errors == 0, table.concat(F.Errors, "\n"))
end)

check("Main unload cancels a suspended Auto Play worker with no later actions", function()
    local F = workerFixture()
    F.Humanoid.WalkSpeed = 0
    F:Enable()
    F.Scheduler:Advance(0.7)
    local Thread = assert(F.Globals.AutoPlayThread)
    assert(coroutine.status(Thread) == "suspended" and #F.Moves > 0 and F.Humanoid.WalkSpeed == 16)
    F.Unload()
    assert(F.Scheduler.Cancelled[Thread] and coroutine.status(Thread) == "dead", "Unload retained its worker")
    assert(F.Globals.AutoPlayThread == nil and not F.Globals.AutoPlayRunning)
    assert(F.Moves[#F.Moves].Position == F.Root.Position, "Unload left the Humanoid moving toward its last waypoint")
    assert(F.Humanoid.WalkSpeed == 0 and not F.Environment.RoomResources.Active)
    local Prompts, Moves, Opens, Notices = #F.Fired, #F.Moves, F.DoorOpens, #F.Notices
    F.Scheduler:Advance(100)
    assert(#F.Fired == Prompts and #F.Moves == Moves and F.DoorOpens == Opens and #F.Notices == Notices,
        "Cancelled worker acted after unload")
    assert(#F.Scheduler.Jobs == 0 and F.Humanoid.WalkSpeed == 0 and not F.API.On())
    assert(#F.Errors == 0, table.concat(F.Errors, "\n"))
end)

check("Auto Play inline prompt restart retires its current worker without clearing the replacement", function()
    local F = workerFixture()
    F.Humanoid.WalkSpeed = 0
    local RecordPrompt = F.OnFire
    local Restarted, Old, New, StopMoves, NoticesAfterRestart = false, nil, nil, nil, nil
    F.OnFire = function()
        RecordPrompt()
        if Restarted then
            F.API.EnsureWalkSpeed()
            return
        end
        Restarted, Old = true, coroutine.running()
        F:Disable()
        StopMoves = #F.Moves
        assert(StopMoves == 1 and F.Moves[StopMoves].Thread == Old and F.Moves[StopMoves].Position == F.Root.Position,
            "Inline toggle-off failed to stop the current Humanoid")
        F:Enable()
        New = assert(F.Globals.AutoPlayThread)
        NoticesAfterRestart = #F.Notices
    end
    F:Enable()
    assert(Old and New and New ~= Old and #F.Scheduler.Started == 2)
    assert(F.Scheduler.Started[1] == Old and F.Scheduler.Started[2] == New)
    assert(coroutine.status(Old) == "dead" and not F.Scheduler.Cancelled[Old], "Current worker failed to retire itself")
    assert(F.Globals.AutoPlayThread == New and F.Globals.AutoPlayRunning, "Retired worker cleared replacement ownership")
    assert(#F.Notices == NoticesAfterRestart and #F.Moves == StopMoves, "Retired worker acted after inline restart")
    assert(#F.Fired == 2 and F.Scheduler.PromptThreads[1] == Old and F.Scheduler.PromptThreads[2] == New)
    assert(F.Humanoid.WalkSpeed == 16, "Retired worker restored the replacement's saved speed")
    F.Scheduler:Advance(0.7)
    assert(#F.Fired > 2 and #F.Moves > StopMoves, "Replacement failed to continue through prompts and movement")
    for Index = 3, #F.Fired do
        assert(F.Scheduler.PromptThreads[Index] == New, "Retired worker dispatched another prompt")
    end
    for Index = StopMoves + 1, #F.Moves do
        assert(F.Moves[Index].Thread == New, "Retired worker issued another MoveTo")
    end
    assert(F.Globals.AutoPlayThread == New and F.Globals.AutoPlayRunning and F.Humanoid.WalkSpeed == 16)
    F:Disable()
    assert(coroutine.status(New) == "dead" and F.Humanoid.WalkSpeed == 0)
    assert(#F.Errors == 0, table.concat(F.Errors, "\n"))
end)

assert(Failed == 0, tostring(Failed) .. " DOORS Auto Play checks failed")
print(tostring(Passed) .. " DOORS Auto Play checks passed")
