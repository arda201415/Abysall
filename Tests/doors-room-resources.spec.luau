-- source: Games/Doors/RoomResources.luau

local Base, Passed, Failed = getfenv(), 0, 0
local function check(Name, Fn)
    local Ok, Err = pcall(Fn)
    if Ok then Passed += 1; print("PASS " .. Name)
    else Failed += 1; print("FAIL " .. Name .. ": " .. tostring(Err)) end
end

-- Immediate native-style spawn, cancellable waits, and optionally queued signals.
local function scheduler()
    local S = { Time = 0, Jobs = {}, Cancelled = {}, Cancels = 0 }
    function S:Queue(Thread, At, Args)
        table.insert(self.Jobs, { Thread = Thread, At = At, Args = Args })
    end
    function S:Resume(Thread, Args)
        if self.Cancelled[Thread] then return end
        local Result = table.pack(coroutine.resume(Thread, table.unpack(Args or {}, 1, Args and Args.n or 0)))
        assert(Result[1], tostring(Result[2]))
        if coroutine.status(Thread) ~= "dead" then
            assert(type(Result[2]) == "number", "Unexpected worker yield")
            self:Queue(Thread, self.Time + Result[2])
        end
    end
    function S:Advance(Delta)
        local Target, Budget = self.Time + Delta, 20000
        while true do
            local First
            for Index, Job in ipairs(self.Jobs) do
                if Job.At <= Target and (not First or Job.At < self.Jobs[First].At) then First = Index end
            end
            if not First then break end
            Budget -= 1
            assert(Budget > 0, "Worker queue did not settle")
            local Job = table.remove(self.Jobs, First)
            self.Time = Job.At
            self:Resume(Job.Thread, Job.Args)
        end
        self.Time = Target
    end
    S.Task = {
        spawn = function(Fn, ...)
            local Thread = if type(Fn) == "thread" then Fn else coroutine.create(Fn)
            if S.QueueSpawns then S:Queue(Thread, S.Time, table.pack(...))
            else S:Resume(Thread, table.pack(...)) end
            return Thread
        end,
        defer = function(Fn, ...)
            local Thread = coroutine.create(Fn)
            S:Queue(Thread, S.Time, table.pack(...))
            return Thread
        end,
        wait = function(Delay) return coroutine.yield(Delay or 1 / 60) end,
        cancel = function(Thread)
            assert(Thread ~= coroutine.running(), "A resource tried to cancel its own running coroutine")
            S.Cancelled[Thread], S.Cancels = true, S.Cancels + 1
            for Index = #S.Jobs, 1, -1 do
                if S.Jobs[Index].Thread == Thread then table.remove(S.Jobs, Index) end
            end
            if coroutine.status(Thread) == "suspended" then assert(coroutine.close(Thread)) end
        end,
    }
    return S
end

local function signal(S)
    local Signal = { Listeners = {} }
    function Signal:Connect(Fn)
        local Connection = { Kind = "RBXScriptConnection", Connected = true, Fn = Fn }
        function Connection:Disconnect()
            self.Connected = false
            local Index = table.find(Signal.Listeners, self)
            if Index then table.remove(Signal.Listeners, Index) end
        end
        table.insert(self.Listeners, Connection)
        return Connection
    end
    function Signal:Fire(...)
        for _, Connection in ipairs(table.clone(self.Listeners)) do
            if Connection.Connected then
                if self.Deferred then S.Task.defer(Connection.Fn, ...)
                else S:Resume(coroutine.create(Connection.Fn), table.pack(...)) end
            end
        end
    end
    function Signal:Count() return #self.Listeners end
    return Signal
end

local function node(S, Name, Parent)
    local Properties = { Kind = "Instance", Name = Name, DestroyCount = 0 }
    local Children, Attributes, Methods = {}, {}, {}
    Properties.ChildRemoved, Properties.DescendantRemoving = signal(S), signal(S)
    Properties.ChildAdded, Properties.DescendantAdded = signal(S), signal(S)
    local AttributeSignals = {}
    function Methods:IsDescendantOf(Ancestor)
        local Cursor = self.Parent
        while Cursor do
            if Cursor == Ancestor then return true end
            Cursor = Cursor.Parent
        end
        return false
    end
    function Methods:GetAttributeChangedSignal(Key)
        AttributeSignals[Key] = AttributeSignals[Key] or signal(S)
        return AttributeSignals[Key]
    end
    function Methods:SetAttribute(Key, Value)
        Attributes[Key] = Value
        self:GetAttributeChangedSignal(Key):Fire()
    end
    function Methods:GetDescendants()
        assert(self.Name ~= "Workspace", "A lifecycle event scanned the entire world")
        local Result = {}
        local function Visit(Item)
            for _, Child in ipairs(Item.Children) do table.insert(Result, Child); Visit(Child) end
        end
        Visit(self)
        return Result
    end
    function Methods:Destroy()
        self.DestroyCount += 1
        self.Parent = nil
        for _, Child in ipairs(table.clone(Children)) do Child:Destroy() end
    end
    local Object = setmetatable({}, {
        __index = function(_, Key) return Methods[Key] or Properties[Key] end,
        __newindex = function(Self, Key, Value)
            if Key ~= "Parent" then Properties[Key] = Value; return end
            local Previous = Properties.Parent
            if Previous == Value then return end
            local Ancestor = Previous
            while Ancestor and Ancestor.Parent do Ancestor = Ancestor.Parent end
            local NextAncestor = Value
            while NextAncestor and NextAncestor.Parent do NextAncestor = NextAncestor.Parent end
            if Ancestor ~= NextAncestor and Ancestor and Ancestor.Name == "Workspace" then
                local function Removing(Item)
                    Ancestor.DescendantRemoving:Fire(Item)
                    for _, Child in ipairs(table.clone(Item.Children)) do Removing(Child) end
                end
                Removing(Self)
            end
            if Previous then
                -- Deliver before the parent mutation as an adversarial event order.
                Previous.ChildRemoved:Fire(Self)
                local Index = table.find(Previous.Children, Self)
                if Index then table.remove(Previous.Children, Index) end
            end
            Properties.Parent = Value
            if Value then
                table.insert(Value.Children, Self)
                Value.ChildAdded:Fire(Self)
            end
            if Ancestor ~= NextAncestor and NextAncestor and NextAncestor.Name == "Workspace" then
                local function Added(Item)
                    NextAncestor.DescendantAdded:Fire(Item)
                    for _, Child in ipairs(table.clone(Item.Children)) do Added(Child) end
                end
                Added(Self)
            end
        end,
    })
    Object.Children = Children
    if Parent then Object.Parent = Parent end
    return Object
end

local Module = source("Games/Doors/RoomResources.luau")
local function fixture(Options)
    Options = Options or {}
    local F = { S = scheduler(), Objects = {}, Legacy = {}, Forgotten = {}, Current = true, Sweeps = 0 }
    function F:Node(Name, Parent) return node(self.S, Name, Parent) end
    F.World = F:Node("Workspace")
    F.Rooms, F.Nodes, F.Player = F:Node("CurrentRooms", F.World), F:Node("Generated", F.World), F:Node("Player")
    F.Heartbeat = signal(F.S)
    local Env = setmetatable({
        typeof = function(Value)
            if type(Value) == "table" and Value.Kind then return Value.Kind end
            return typeof(Value)
        end,
        task = F.S.Task,
    }, { __index = Base })
    local Factory = setfenv(assert(loadstring(Module, "Doors/RoomResources")), Env)()
    F.Context = {
        Workspace = F.World, Rooms = F.Rooms, Player = F.Player,
        RunService = { Heartbeat = F.Heartbeat }, Objects = F.Objects, Connections = F.Legacy,
        ForgetESP = function(Object)
            F.Forgotten[Object] = (F.Forgotten[Object] or 0) + 1
            if F.OnForget then F.OnForget(Object) end
        end,
        OnSweep = function() F.Sweeps += 1; if F.AfterSweep then F.AfterSweep() end end,
        IsCurrent = function() return F.Current end,
    }
    if not Options.NativeTask then F.Context[Options.TaskAlias and "Task" or "Tasks"] = F.S.Task end
    F.M = Factory(F.Context)
    F.BaseConnections = F.M:GetStats().Connections
    function F:Room(Name) return self:Node(Name or "1", self.Rooms) end
    function F:Beat(Delta) self.Heartbeat:Fire(Delta or 0.5); self.S:Advance(0) end
    return F
end

local function sameStats(Actual, Expected)
    for _, Key in ipairs({ "Scopes", "Connections", "Tasks", "Instances" }) do
        assert(Actual[Key] == Expected[Key], Key .. ": expected " .. Expected[Key] .. ", got " .. Actual[Key])
    end
end

check("native spawn is immediate, forwards nil arguments, and forgets completed/error jobs", function()
    for _, Options in ipairs({ {}, { TaskAlias = true }, { NativeTask = true } }) do
        local F = fixture(Options)
        local Owner, Started = F:Room(), false
        local Thread = F.M:Spawn(Owner, function(A, B, C)
            assert(A == 7 and B == nil and C == "tail")
            Started = true
            F.S.Task.wait(2)
        end, 7, nil, "tail")
        assert(Started and type(Thread) == "thread", "Spawn was deferred")
        assert(F.M:GetStats().Tasks == 1)
        F.S:Advance(2)
        assert(F.M:GetStats().Tasks == 0, "Completed coroutine was retained")
        local Ok = pcall(function() F.M:Spawn(Owner, function() error("expected worker failure") end) end)
        assert(not Ok and F.M:GetStats().Tasks == 0, "Failed worker stayed registered")
        F:Beat()
        assert(F.M:GetStats().Scopes == 0, "An empty finished scope accumulated")
        F.M:Destroy()
    end
end)

check("room detach cancels waits and guards queued tasks/signals without destroying game instances", function()
    local F = fixture()
    local Room = F:Room()
    local Owner = F:Node("Owner", F:Node("Assets", Room))
    local Helper = F:Node("Global beam", F.Nodes)
    local Event, Calls = signal(F.S), 0
    Event.Deferred = true
    F.M:TrackInstance(Owner, Helper)
    local Connection = F.M:Connect(Owner, Event, function() Calls += 1 end)
    Event:Fire()
    F.M:Spawn(Owner, function() F.S.Task.wait(10); Calls += 100 end)
    F.S.QueueSpawns = true
    F.M:Spawn(Owner, function() Calls += 1000 end)
    Room.Parent = nil
    assert(Owner.Parent ~= nil and Room.DestroyCount == 0 and Owner.DestroyCount == 0)
    assert(not Connection.Connected and Helper.DestroyCount == 1)
    F.S:Advance(20)
    assert(Calls == 0 and F.M:GetStats().Tasks == 0)
    assert(F.Forgotten[Owner] == 1 and not F.M:IsAlive(Owner))
    Room.Parent = F.World
    local Late = F:Node("Late source", Room)
    assert(F.M:Spawn(Late, function() Calls += 1 end) == nil, "A retired room accepted a new scope")
    assert(F.M:Connect(Late, Event, function() Calls += 1 end) == nil)
    local RejectedHelper, RejectedConnection = F:Node("Rejected helper", F.Nodes), Event:Connect(function() end)
    assert(F.M:TrackInstance(Late, RejectedHelper) == RejectedHelper and RejectedHelper.DestroyCount == 1)
    assert(F.M:TrackConnection(Late, RejectedConnection) == RejectedConnection and not RejectedConnection.Connected)
    F.M:Release(Owner)
    assert(Helper.DestroyCount == 1 and F.Forgotten[Owner] == 1)
    F.M:Destroy()
end)

check("the same room and source can return without reviving callbacks from the previous lifetime", function()
    for _, ViaWorkspace in ipairs({ false, true }) do
        local F = fixture()
        local Room, PeerRoom, Event = F:Room("1"), F:Room("2"), signal(F.S)
        local Owner, Peer = F:Node("Reused source", Room), F:Node("Loaded peer", PeerRoom)
        F.Objects.Parts, F.Objects.Nodes = { Peer, Owner }, {}
        local Map = F.M:AddMap({ [Peer] = true })
        F.M:Connect(Peer, F.Heartbeat, function() end)
        local PeerHelper = F.M:TrackInstance(Peer, F:Node("Peer helper", F.Nodes))
        local Baseline = F.M:GetStats()
        local OldCalls, NewCalls = 0, 0
        Event.Deferred = true
        local OldHelper = F.M:TrackInstance(Owner, F:Node("Old helper", F.Nodes))
        local OldPath = F.M:TrackInstance(Room, F:Node("Old room path"))
        table.insert(F.Objects.Nodes, OldHelper)
        Map[Owner] = OldHelper
        local OldConnection = F.M:Connect(Owner, Event, function() OldCalls += 1 end)
        local OldOnce = F.M:Once(Owner, Event, function() OldCalls += 10 end)
        Event:Fire()
        F.M:Spawn(Owner, function() F.S.Task.wait(10); OldCalls += 100 end)
        F.S.QueueSpawns = true
        F.M:Spawn(Owner, function() OldCalls += 1000 end)
        Room.Parent = nil
        assert(Owner.Parent == Room and not F.M:IsAlive(Room) and not F.M:IsAlive(Owner))
        assert(OldHelper.DestroyCount == 1 and OldPath.DestroyCount == 1)
        assert(not OldConnection.Connected and not OldOnce.Connected)
        assert(Map[Owner] == nil and #F.Objects.Parts == 1 and #F.Objects.Nodes == 0)
        sameStats(F.M:GetStats(), Baseline)

        -- Match Main's listener order: its room/object queues run after the registry.
        local SawRoom, SawOwner = 0, 0
        local RoomObserver = F.Rooms.ChildAdded:Connect(function(Added)
            if Added == Room then
                assert(F.M:IsAlive(Room) and F.M:IsAlive(Owner), "The room queue saw a retired lifetime")
                SawRoom += 1
            end
        end)
        local WorldObserver = F.World.DescendantAdded:Connect(function(Added)
            if Added == Owner and Room.Parent == F.Rooms then
                assert(F.M:IsAlive(Owner), "The object queue ran before the release guard cleared")
                SawOwner += 1
            end
        end)
        if ViaWorkspace then
            Room.Parent = F.World
            assert(not F.M:IsAlive(Owner), "A retired room outside CurrentRooms became active")
        end
        Room.Parent = F.Rooms
        assert(SawRoom == 1 and SawOwner == (if ViaWorkspace then 0 else 1))
        assert(F.M:IsAlive(Room) and F.M:IsAlive(Owner))
        F.S.QueueSpawns = false
        local NewHelper = F.M:TrackInstance(Owner, F:Node("New helper", F.Nodes))
        local NewPath = F.M:TrackInstance(Room, F:Node("New room path"))
        local NewConnection = F.M:Connect(Owner, Event, function() NewCalls += 1 end)
        assert(NewConnection and NewConnection.Connected)
        assert(F.M:Spawn(Owner, function()
            NewCalls += 1
            F.S.Task.wait(1)
            NewCalls += 1
        end))
        table.insert(F.Objects.Parts, Owner)
        table.insert(F.Objects.Nodes, NewHelper)
        Map[Owner] = NewHelper
        F.S:Advance(20)
        assert(OldCalls == 0 and NewCalls == 2, "Old callbacks entered a replacement scope")
        Event:Fire()
        F.S:Advance(0)
        assert(OldCalls == 0 and NewCalls == 3)
        F.M:Sweep()
        assert(Map[Owner] == NewHelper and #F.Objects.Parts == 2 and #F.Objects.Nodes == 1)
        assert(NewHelper.DestroyCount == 0 and NewPath.DestroyCount == 0)
        Room.Parent = nil
        sameStats(F.M:GetStats(), Baseline)
        assert(F.Forgotten[Owner] == 2 and F.Forgotten[Room] == 2)
        assert(NewHelper.DestroyCount == 1 and NewPath.DestroyCount == 1)
        assert(F.M:IsAlive(Peer) and PeerHelper.DestroyCount == 0 and PeerRoom.DestroyCount == 0)
        assert(Owner.DestroyCount == 0 and Room.DestroyCount == 0)
        RoomObserver:Disconnect()
        WorldObserver:Disconnect()
        F.M:Destroy()
    end
end)

check("an explicit live release stays blocked until the same source really leaves and returns", function()
    local F = fixture()
    local Room, Event, OldCalls, NewCalls = F:Room(), signal(F.S), 0, 0
    local Owner = F:Node("Released while parented", Room)
    Event.Deferred = true
    F.M:Connect(Owner, Event, function() OldCalls += 1 end)
    Event:Fire()
    F.M:Release(Owner)
    F:Node("New child", Owner)
    F:Node("Unrelated object", F.World)
    F:Beat()
    assert(not F.M:IsAlive(Owner) and Owner.Parent == Room)
    assert(F.M:Spawn(Owner, function() error("Released owner revived without an add event") end) == nil)
    assert(F.M:Connect(Owner, Event, function() OldCalls += 10 end) == nil)
    Owner.Parent = nil
    F:Beat()
    Owner.Parent = Room
    assert(F.M:IsAlive(Owner))
    local Helper = F.M:TrackInstance(Owner, F:Node("New lifetime helper", F.Nodes))
    local Connection = F.M:Connect(Owner, Event, function() NewCalls += 1 end)
    assert(Connection and Connection.Connected and Helper.DestroyCount == 0)
    F.M:Spawn(Owner, function() NewCalls += 1 end)
    F.S:Advance(0)
    assert(OldCalls == 0 and NewCalls == 1)
    Event:Fire()
    F.S:Advance(0)
    assert(OldCalls == 0 and NewCalls == 2)
    F.M:Destroy()
end)

check("live room transfers preserve the same scope when its former room is archived", function()
    for _, Refresh in ipairs({ "ChildRemoved", "IsAlive", "Sweep", "DeferredRemoval" }) do
        local F = fixture()
        local RoomA, RoomB, Event = F:Room("A"), F:Room("B"), signal(F.S)
        local Container = F:Node("Moving container", RoomA)
        local Owner, Stayer, Peer = F:Node("Transferred owner", Container), F:Node("Still in A", RoomA), F:Node("Loaded peer", RoomB)
        F.M:Connect(Peer, F.Heartbeat, function() end)
        local PeerHelper = F.M:TrackInstance(Peer, F:Node("Peer helper", F.Nodes))
        local Calls, Ticks, StaleCalls = 0, 0, 0
        Event.Deferred = true
        local Connection = F.M:Connect(Owner, Event, function() Calls += 1 end)
        local Helper = F.M:TrackInstance(Owner, F:Node("Global helper", F.Nodes))
        local Path = F.M:TrackInstance(Owner, F:Node("Unparented path"))
        local Worker = F.M:Spawn(Owner, function()
            while true do
                F.S.Task.wait(1)
                if not F.M:IsAlive(Owner) then return end
                Ticks += 1
            end
        end)
        local TransferredBaseline = F.M:GetStats()
        local StaleConnection = F.M:Connect(Stayer, Event, function() StaleCalls += 1 end)
        local StaleHelper = F.M:TrackInstance(Stayer, F:Node("Old room helper", F.Nodes))
        F.M:Spawn(Stayer, function() F.S.Task.wait(10); StaleCalls += 100 end)
        F.Objects.Parts, F.Objects.Nodes = { Stayer, Owner, Peer }, { StaleHelper, Helper, PeerHelper }
        local Map = F.M:AddMap({ [Stayer] = StaleHelper, [Owner] = Helper, [Peer] = PeerHelper })
        Event:Fire()
        Container.Parent = RoomB
        if Refresh == "IsAlive" then assert(F.M:IsAlive(Owner))
        elseif Refresh == "Sweep" then F.M:Sweep() end
        if Refresh == "DeferredRemoval" then F.Rooms.ChildRemoved.Deferred = true end
        -- The fixture emits ChildRemoved before RoomA.Parent changes. Cached A
        -- owners must be checked against their current ancestry at that point.
        RoomA.Parent = F.World
        assert(Owner:IsDescendantOf(RoomB) and F.M:IsAlive(Owner), Refresh .. " discarded a live transfer")
        if Refresh == "DeferredRemoval" then F.S:Advance(0) end
        assert(Connection.Connected and coroutine.status(Worker) == "suspended")
        assert(Helper.DestroyCount == 0 and Path.DestroyCount == 0 and not F.Forgotten[Owner])
        assert(not F.M:IsAlive(Stayer) and StaleHelper.DestroyCount == 1 and not StaleConnection.Connected)
        assert(Stayer:IsDescendantOf(F.World) and F.Forgotten[Stayer] == 1)
        assert(#F.Objects.Parts == 2 and F.Objects.Parts[1] == Owner and F.Objects.Parts[2] == Peer)
        assert(#F.Objects.Nodes == 2 and Map[Owner] == Helper and Map[Stayer] == nil)
        sameStats(F.M:GetStats(), TransferredBaseline)
        F.S:Advance(2)
        assert(Calls == 1 and Ticks == 2 and StaleCalls == 0, "The original scope lost its pending work")
        Event:Fire()
        F.S:Advance(0)
        assert(Calls == 2 and Connection.Connected)
        sameStats(F.M:GetStats(), TransferredBaseline)
        Event:Fire()
        RoomB.Parent = F.World
        F.S:Advance(20)
        assert(Calls == 2 and Ticks == 2 and StaleCalls == 0)
        assert(not Connection.Connected and coroutine.status(Worker) == "dead")
        assert(Helper.DestroyCount == 1 and Path.DestroyCount == 1 and PeerHelper.DestroyCount == 1)
        assert(F.Forgotten[Owner] == 1 and #F.Objects.Parts == 0 and #F.Objects.Nodes == 0 and not next(Map))
        sameStats(F.M:GetStats(), { Scopes = 0, Connections = F.BaseConnections, Tasks = 0, Instances = 0 })
        assert(Owner.DestroyCount == 0 and Stayer.DestroyCount == 0 and RoomA.DestroyCount == 0 and RoomB.DestroyCount == 0)
        F.M:Destroy()
    end
end)

check("room cache refresh never promotes an archived destination or an orphaned former room", function()
    for _, Destination in ipairs({ "ArchivedRoom", "Workspace" }) do
        local F = fixture()
        local RoomA, RoomB, Event, Calls = F:Room("A"), F:Room("B"), signal(F.S), 0
        local Owner = F:Node("Scoped source", RoomA)
        local Helper = F.M:TrackInstance(Owner, F:Node("Owned helper", F.Nodes))
        Event.Deferred = true
        local Connection = F.M:Connect(Owner, Event, function() Calls += 1 end)
        F.M:Spawn(Owner, function() F.S.Task.wait(10); Calls += 100 end)
        Event:Fire()
        if Destination == "ArchivedRoom" then
            RoomB.Parent = F.World
            Owner.Parent = RoomB
            assert(not F.M:IsAlive(Owner), "The cached live room hid an archived destination")
            F.M:Sweep()
            assert(RoomA.Parent == F.Rooms)
        else
            Owner.Parent = F.World
            assert(F.M:IsAlive(Owner))
            RoomA.Parent = F.World
        end
        assert(Owner:IsDescendantOf(F.World) and not F.M:IsAlive(Owner))
        assert(Helper.DestroyCount == 1 and not Connection.Connected and F.Forgotten[Owner] == 1)
        assert(F.M:Spawn(Owner, function() Calls += 1000 end) == nil)
        F.S:Advance(20)
        assert(Calls == 0 and Owner.DestroyCount == 0)
        sameStats(F.M:GetStats(), { Scopes = 0, Connections = F.BaseConnections, Tasks = 0, Instances = 0 })
        F.M:Destroy()
    end
end)

check("yielding signal callbacks and one-shot callbacks belong to the owner", function()
    local F = fixture()
    local Owner, Event, Calls = F:Room(), signal(F.S), 0
    local Connection = F.M:Connect(Owner, Event, function()
        Calls += 1
        F.S.Task.wait(10)
        Calls += 100
    end)
    Event:Fire()
    assert(F.M:GetStats().Tasks == 1 and Calls == 1)
    F.M:Release(Owner)
    F.S:Advance(20)
    assert(Calls == 1 and not Connection.Connected)

    local Other, OnceEvent = F:Room("2"), signal(F.S)
    OnceEvent.Deferred = true
    local Once = F.M:Once(Other, OnceEvent, function(Value)
        assert(Value == "first")
        Calls += 1
        F.S.Task.wait(10)
        Calls += 100
    end)
    OnceEvent:Fire("first")
    OnceEvent:Fire("second")
    F.S:Advance(0)
    assert(not Once.Connected and F.M:GetStats().Tasks == 1 and Calls == 2)
    assert(F.M:GetStats().Connections == F.BaseConnections, "Once kept a disconnected scope connection")
    F.M:Release(Other)
    F.S:Advance(20)
    assert(Calls == 2 and F.M:GetStats().Tasks == 0)
    F.M:Destroy()
end)

check("unparented helpers survive sweeps and retry paths release idempotently", function()
    local F = fixture()
    local Owner = F:Room()
    local Pending
    for _ = 1, 1000 do
        Pending = F.M:TrackInstance(Owner, F:Node("Path"))
        F.M:Sweep()
        assert(Pending.Parent == nil and Pending.DestroyCount == 0 and F.M:GetStats().Instances == 1)
        assert(F.M:ReleaseInstance(Owner, Pending) == Pending)
        F.M:ReleaseInstance(Owner, Pending)
        assert(Pending.DestroyCount == 1 and F.M:GetStats().Instances == 0)
    end
    Pending = F.M:TrackInstance(Owner, F:Node("Pending ComputeAsync path"))
    Owner.Parent = nil
    F.M:ReleaseInstance(Owner, Pending)
    assert(Pending.DestroyCount == 1 and F.M:GetStats().Instances == 0)
    F.M:Destroy()
end)

check("release from the current worker is safe and old callbacks never enter a new scope", function()
    local F = fixture()
    local Owner, Event, Calls = F:Room(), signal(F.S), 0
    Event.Deferred = true
    F.M:Connect(Owner, Event, function() Calls += 100 end)
    Event:Fire()
    F.M:Spawn(Owner, function()
        F.M:Release(Owner)
        F.S.Task.wait(1)
        if F.M:IsAlive(Owner) then Calls += 1000 end
    end)
    F.M:Spawn(Owner, function() Calls += 10000 end)
    local NewOwner = F:Room("2")
    F.M:Connect(NewOwner, Event, function() Calls += 1 end)
    F.S:Advance(2)
    assert(Calls == 0 and not F.M:IsAlive(Owner) and F.M:IsAlive(NewOwner))
    Event:Fire()
    F.S:Advance(0)
    assert(Calls == 1)
    F.M:Destroy()
end)

check("dynamic category arrays compact stably and maps prune only Instance keys or values", function()
    local F = fixture()
    local KeepRoom, OldRoom = F:Room("1"), F:Room("5000")
    local A, B = F:Node("A", KeepRoom), F:Node("B", KeepRoom)
    local Old = F:Node("Old", OldRoom)
    local Ordinary = { Value = Old }
    F.Objects.Items = { A, Old, B }
    local Map = F.M:AddMap({ [A] = "live", [Old] = true, staleValue = Old,
        number = 5000, text = "5000", flag = false, nested = Ordinary, [Ordinary] = "ordinary key" })
    local PrunedBeforeCallback = false
    F.AfterSweep = function() PrunedBeforeCallback = Map[Old] == nil and Map.staleValue == nil and #F.Objects.Items == 2 end
    OldRoom.Parent = nil
    assert(Old.Parent == OldRoom and #F.Objects.Items == 2)
    assert(F.Objects.Items[1] == A and F.Objects.Items[2] == B and PrunedBeforeCallback)
    assert(Map[A] == "live" and Map.number == 5000 and Map.text == "5000" and Map.flag == false)
    assert(Map.nested == Ordinary and Map[Ordinary] == "ordinary key" and Ordinary.Value == Old)
    assert(F.Forgotten[Old] == 1)
    F.Objects.Items = { B, Old, A }
    F.Objects.NewCategory = { Old, A }
    F.M:Sweep()
    assert(F.Objects.Items[1] == B and F.Objects.Items[2] == A and #F.Objects.Items == 2)
    assert(#F.Objects.NewCategory == 1 and F.Objects.NewCategory[1] == A)
    Map[A], Map.liveValue = true, B
    F.M:TrackInstance(A, F:Node("Helper", F.Nodes))
    F.M:Release(A)
    assert(Map[A] == nil and Map.liveValue == B and #F.Objects.Items == 1)
    assert(A.DestroyCount == 0 and KeepRoom.DestroyCount == 0 and F.M:IsAlive(B))
    F.M:Destroy()
end)

check("map-only ESP targets are forgotten once when their retired room remains inside Workspace", function()
    local F = fixture()
    local Room = F:Room()
    local Target, ValueTarget = F:Node("Wheel pump ESP", Room), F:Node("Value-only ESP", Room)
    local Options = F.M:AddMap({ [Target] = { Text = "Wheel" }, scalar = 42 })
    local Values = F.M:AddMap({ keyTarget = Target, [Target] = true, valueTarget = ValueTarget, scalar = false })
    local Baseline = F.M:GetStats()
    F.OnForget = function(Object)
        -- Main's ForgetObjectESP removes its RoomESPOptions entry itself.
        Options[Object], Values[Object] = nil, nil
    end
    Room.Parent = F.World
    assert(Target:IsDescendantOf(F.World) and ValueTarget:IsDescendantOf(F.World))
    assert(not F.M:IsAlive(Target) and F.Forgotten[Target] == 1 and F.Forgotten[ValueTarget] == 1,
        string.format("map-only cleanup: target alive=%s forgotten=%s, value target alive=%s forgotten=%s; value entry=%s",
            tostring(F.M:IsAlive(Target)), tostring(F.Forgotten[Target]), tostring(F.M:IsAlive(ValueTarget)),
            tostring(F.Forgotten[ValueTarget]), tostring(Values.valueTarget)))
    assert(Options[Target] == nil and Values[Target] == nil and Values.keyTarget == nil and Values.valueTarget == nil,
        string.format("map-only entries remain: options=%s, target key=%s, alias=%s, value=%s; forgotten target=%s/value=%s",
            tostring(Options[Target]), tostring(Values[Target]), tostring(Values.keyTarget), tostring(Values.valueTarget),
            tostring(F.Forgotten[Target]), tostring(F.Forgotten[ValueTarget])))
    assert(Options.scalar == 42 and Values.scalar == false)
    F.M:Sweep()
    assert(F.Forgotten[Target] == 1 and F.Forgotten[ValueTarget] == 1)
    sameStats(F.M:GetStats(), Baseline)
    F.M:Destroy()
end)

check("cross-map callback mutations cannot skip notifications or erase live replacements", function()
    -- Any first notification deletes references in every registered map. All
    -- stale targets must still receive cleanup, regardless of traversal order.
    for Seed = 1, 20 do
        math.randomseed(Seed)
        local G = fixture()
        local OldRoom, LoadedRoom = G:Room("Archived"), G:Room("Loaded")
        local Live, Targets, Order, Caches, Entries = G:Node("Live replacement", LoadedRoom), {}, {}, {}, {}
        for Index = 1, 8 do
            Targets[Index], Order[Index] = G:Node("Map target " .. Index, OldRoom), Index
        end
        for Index = #Order, 2, -1 do
            local Other = math.random(Index)
            Order[Index], Order[Other] = Order[Other], Order[Index]
        end
        for Index = 1, 4 do Caches[Index] = { scalar = Index, flag = false } end
        for _, Index in ipairs(Order) do
            local Cache, Other, Key = Caches[(Index - 1) % 4 + 1], Caches[Index % 4 + 1], "alias_" .. Index
            Cache[Targets[Index]], Other[Key] = true, Targets[Index]
            table.insert(Entries, { Cache, Targets[Index] })
            table.insert(Entries, { Other, Key })
        end
        Caches[1].replacement = Targets[1]
        for Index = 1, 4 do G.M:AddMap(Caches[Index]) end
        local Initial = G.M:GetStats()
        local Source = ({ "map", "array", "scope" })[Seed % 3 + 1]
        local Helper
        if Source == "array" then G.Objects.Parts = { Targets[1] }
        elseif Source == "scope" then
            Helper = G.M:TrackInstance(Targets[1], G:Node("Owned helper", G.Nodes))
            Caches[4][Helper] = "generated helper"
            table.insert(Entries, { Caches[4], Helper })
        end
        G.OnForget = function()
            for _, Entry in ipairs(Entries) do Entry[1][Entry[2]] = nil end
            Caches[1].replacement = Live
        end
        OldRoom.Parent = G.World
        for Index, Object in ipairs(Targets) do
            assert(G.Forgotten[Object] == 1,
                string.format("seed %d first callback from %s: target %d forgotten=%s", Seed, Source, Index, tostring(G.Forgotten[Object])))
        end
        assert(Caches[1].replacement == Live and not G.Forgotten[Live], "Cleanup erased a callback's live replacement")
        for Index, Cache in ipairs(Caches) do assert(Cache.scalar == Index and Cache.flag == false) end
        for _, Entry in ipairs(Entries) do assert(Entry[1][Entry[2]] == nil) end
        if Helper then
            assert(Helper.DestroyCount == 1 and G.Forgotten[Helper] == 1,
                "A helper destroyed during the sweep missed its map cleanup notification")
        end
        sameStats(G.M:GetStats(), Initial)
        G.M:Sweep()
        for _, Object in ipairs(Targets) do assert(G.Forgotten[Object] == 1) end
        G.M:Destroy()
    end
end)

check("central removal batching and room transitions sweep without per-object listeners or timers", function()
    local F = fixture()
    local Room = F:Room()
    local Owner, Peer = F:Node("Owner", Room), F:Node("Peer", Room)
    F.Objects.Parts = { Owner, Peer }
    local Map = F.M:AddMap({ [Owner] = true, [Peer] = true })
    local Baseline = F.M:GetStats().Connections
    F.M:Spawn(Owner, function() F.S.Task.wait(100) end)
    Owner.Parent = nil
    assert(F.Sweeps == 0, "DescendantRemoving ran a sweep for each object")
    F:Beat(0.01)
    assert(#F.Objects.Parts == 1 and Map[Owner] == nil and F.M:GetStats().Tasks == 0)
    assert(F.M:GetStats().Connections == Baseline)
    Peer.Parent = nil
    F.Player:SetAttribute("CurrentRoom", 2)
    assert(#F.Objects.Parts == 0 and Map[Peer] == nil)
    F.Objects.Parts = { Owner }
    local Before = F.Sweeps
    F:Beat(0.49)
    assert(F.Sweeps == Before)
    F:Beat(0.01)
    assert(F.Sweeps == Before + 1 and #F.Objects.Parts == 0)
    F.M:Destroy()
end)

check("legacy compaction preserves controllers, named entries, and connected scope signals", function()
    local F = fixture()
    local Owner, Event = F:Room(), signal(F.S)
    local Dead, Live, Named = Event:Connect(function() end), Event:Connect(function() end), Event:Connect(function() end)
    Dead:Disconnect()
    local Controller = setmetatable({}, { __index = function(_, Key)
        assert(Key ~= "Connected", "A resource controller was treated as an RBX connection")
    end })
    F.Legacy[1], F.Legacy[2], F.Legacy[3] = Dead, Controller, Live
    F.Legacy.Controller, F.Legacy.Named, F.Legacy.DeadNamed = Controller, Named, Dead
    local Scoped = F.M:TrackConnection(Owner, Event:Connect(function() end))
    assert(#F.Legacy == 3, "Scoped connection was also added to the legacy array")
    F.M:Sweep()
    assert(#F.Legacy == 2 and F.Legacy[1] == Controller and F.Legacy[2] == Live)
    assert(F.Legacy.Controller == Controller and F.Legacy.Named == Named and F.Legacy.DeadNamed == Dead)
    assert(F.M:GetStats().Connections == F.BaseConnections + 3)
    Scoped:Disconnect()
    F.M:Sweep()
    assert(F.M:GetStats().Connections == F.BaseConnections + 2 and F.M:GetStats().Scopes == 0)
    F.M:Destroy()
    assert(Live.Connected and Named.Connected, "The manager destroyed externally owned legacy connections")
end)

check("thousands of room lifetimes return to the loaded-peer baseline and allow backtracking", function()
    local F = fixture()
    F.Objects.Parts, F.Objects.Nodes = {}, {}
    local Seen, Water, Inverse = F.M:AddMap({}), F.M:AddMap({ marker = "keep" }), F.M:AddMap({})
    local Peers = {}
    for Index = 1, 3 do
        local Room = F:Room(tostring(Index))
        local Owner = F:Node("Loaded peer", Room)
        local Helper = F.M:TrackInstance(Owner, F:Node("Loaded helper", F.Nodes))
        F.M:Connect(Owner, F.Heartbeat, function() end)
        F.M:Spawn(Owner, function() while F.M:IsAlive(Owner) do F.S.Task.wait(100) end end)
        table.insert(F.Objects.Parts, Owner)
        table.insert(F.Objects.Nodes, Helper)
        Seen[Owner], Water[Owner] = true, Helper
        table.insert(Peers, { Room = Room, Owner = Owner, Helper = Helper })
    end
    local Baseline = F.M:GetStats()
    for Index = 1, 2000 do
        local Room = F:Room(tostring(Index + 100))
        local Owner = F:Node("Source", F:Node("Assets", Room))
        local Other = F:Node("Second scope", Room)
        local Helper = F.M:TrackInstance(Owner, F:Node("Global path node", F.Nodes))
        local Attachment = F.M:TrackInstance(Other, F:Node("Global beam", F.Nodes))
        F.M:Connect(Owner, F.Heartbeat, function() end)
        F.M:Connect(Other, F.Heartbeat, function() end)
        F.M:Spawn(Owner, function() while F.M:IsAlive(Owner) do F.S.Task.wait(100) end end)
        F.M:Spawn(Other, function() F.S.Task.wait(100) end)
        table.insert(F.Objects.Parts, Owner)
        table.insert(F.Objects.Parts, Other)
        table.insert(F.Objects.Nodes, Helper)
        table.insert(F.Objects.Nodes, Attachment)
        Seen[Owner], Seen[Other], Water[Owner], Inverse[Helper] = true, true, Helper, Owner
        local Dead = F.Heartbeat:Connect(function() end)
        Dead:Disconnect()
        table.insert(F.Legacy, Dead)
        Room.Parent = nil
        assert(Owner.Parent ~= nil and Other.Parent == Room and Room.DestroyCount == 0)
        assert(Owner.DestroyCount == 0 and Other.DestroyCount == 0)
        assert(Helper.DestroyCount == 1 and Attachment.DestroyCount == 1)
        assert(Seen[Owner] == nil and Seen[Other] == nil and Water[Owner] == nil and Inverse[Helper] == nil)
        assert(#F.Objects.Parts == 3 and #F.Objects.Nodes == 3 and #F.Legacy == 0)
        if Index % 100 == 0 then sameStats(F.M:GetStats(), Baseline) end
    end
    for _, Index in ipairs({ 2000, 1, 5000, 2, 1 }) do
        F.Player:SetAttribute("CurrentRoom", Index)
        sameStats(F.M:GetStats(), Baseline)
    end
    for _, Peer in ipairs(Peers) do
        assert(F.M:IsAlive(Peer.Owner) and Peer.Helper.DestroyCount == 0 and Peer.Room.DestroyCount == 0)
        assert(Seen[Peer.Owner] and Water[Peer.Owner] == Peer.Helper and not F.Forgotten[Peer.Owner])
    end
    assert(Water.marker == "keep" and #F.Nodes.Children == 3 and #F.S.Jobs == 3)
    F.M:Destroy()
end)

check("Destroy and supersession stop owned work, clear stats, and preserve restoration inputs", function()
    for _, Supersede in ipairs({ false, true }) do
        local F = fixture()
        local Room, Event, Calls = F:Room(), signal(F.S), 0
        local Owner = F:Node("Live game part", Room)
        local Helper = F.M:TrackInstance(Owner, F:Node("Generated", F.Nodes))
        F.Objects.Parts = { Owner }
        local Map = F.M:AddMap({ [Owner] = "restore" })
        Event.Deferred = true
        F.M:Connect(Owner, Event, function() Calls += 1 end)
        Event:Fire()
        F.M:Spawn(Owner, function() F.S.Task.wait(10); Calls += 100 end)
        if Supersede then F.Current = false; F:Beat(0.01) else F.M:Destroy() end
        F.M:Disconnect()
        F.M:Destroy()
        F.S:Advance(20)
        assert(not F.M.Active and Calls == 0 and Helper.DestroyCount == 1)
        sameStats(F.M:GetStats(), { Scopes = 0, Connections = 0, Tasks = 0, Instances = 0 })
        assert(F.Heartbeat:Count() == 0 and F.World.DescendantRemoving:Count() == 0)
        assert(F.World.DescendantAdded:Count() == 0 and F.Rooms.ChildAdded:Count() == 0)
        assert(F.Rooms.ChildRemoved:Count() == 0 and F.Player:GetAttributeChangedSignal("CurrentRoom"):Count() == 0)
        assert(Room.DestroyCount == 0 and Owner.DestroyCount == 0 and Owner.Parent == Room)
        assert(F.Objects.Parts[1] == Owner and Map[Owner] == "restore", "Destroy erased Main's restore data")
        F.M:Sweep()
        F.M:Release(Owner)
        assert(not F.M:IsAlive(Owner) and F.M:Spawn(Owner, function() error("after destroy") end) == nil)
    end
end)

print(string.format("%d passed, %d failed", Passed, Failed))
assert(Failed == 0, "DOORS room resource regressions failed")
