-- source: Games/Doors/RoomProtection.luau

-- Offline lifetime checks against the production controller. Removed rooms are
-- deliberately kept alive by the fixture; cleanup must not depend on GC/Destroy.
local Passed = 0
local function test(Name, Run)
    local Ok, Err = pcall(Run)
    assert(Ok, Name .. ": " .. tostring(Err))
    Passed += 1
    print("PASS " .. Name)
end
local Factory = assert(loadstring(source("Games/Doors/RoomProtection.luau"), "Doors/RoomProtection"))()

local function scheduler()
    local S = { Now = 0, Jobs = {}, Serial = 0, CancelCount = 0 }
    local function thread(Callback)
        return type(Callback) == "thread" and Callback or coroutine.create(Callback)
    end
    local function enqueue(Thread, Delay, Arguments)
        S.Serial += 1
        table.insert(S.Jobs, { Thread = Thread, At = S.Now + Delay, Serial = S.Serial, Arguments = Arguments })
    end
    local function resume(Thread, Arguments)
        local Result = table.pack(coroutine.resume(Thread, table.unpack(Arguments or {}, 1, Arguments and Arguments.n or 0)))
        assert(Result[1], tostring(Result[2]))
        if coroutine.status(Thread) ~= "dead" then
            assert(type(Result[2]) == "number", "The native mock must yield a virtual delay")
            enqueue(Thread, Result[2])
        end
    end
    S.Task = {
        spawn = function(Callback, ...)
            local Thread = thread(Callback)
            resume(Thread, table.pack(...))
            return Thread
        end,
        defer = function(Callback, ...)
            local Thread = thread(Callback)
            enqueue(Thread, 0, table.pack(...))
            return Thread
        end,
        cancel = function(Thread)
            assert(Thread ~= coroutine.running(), "A task cannot cancel itself")
            S.CancelCount += 1
            for Index = #S.Jobs, 1, -1 do
                if S.Jobs[Index].Thread == Thread then table.remove(S.Jobs, Index) end
            end
            if coroutine.status(Thread) == "suspended" then coroutine.close(Thread) end
        end,
        wait = function(Delay) return coroutine.yield(Delay) end,
    }
    function S:Advance(Delta)
        local Target, Budget = self.Now + Delta, 1000
        while true do
            local First
            for Index, Job in ipairs(self.Jobs) do
                local Previous = First and self.Jobs[First]
                if Job.At <= Target and (not Previous or Job.At < Previous.At
                    or (Job.At == Previous.At and Job.Serial < Previous.Serial)) then First = Index end
            end
            if not First then break end
            Budget -= 1
            assert(Budget > 0, "The offline task queue did not become idle")
            local Job = table.remove(self.Jobs, First)
            self.Now = Job.At
            resume(Job.Thread, Job.Arguments)
        end
        self.Now = Target
    end
    function S:Flush() self:Advance(0) end
    function S:Pending() return #self.Jobs end
    return S
end

local function signal(F)
    local Signal = { Listeners = {} }
    table.insert(F.Signals, Signal)
    function Signal:Connect(Callback)
        local Connection = { Connected = true }
        self.Listeners[Connection] = Callback
        function Connection:Disconnect()
            self.Connected = false
            Signal.Listeners[self] = nil
        end
        return Connection
    end
    function Signal:Callbacks()
        local Result = {}
        for _, Callback in pairs(self.Listeners) do table.insert(Result, Callback) end
        return Result
    end
    function Signal:Fire(...)
        local Snapshot = table.clone(self.Listeners)
        for Connection, Callback in pairs(Snapshot) do
            if Connection.Connected then Callback(...) end
        end
    end
    function Signal:Count()
        local Count = 0
        for _ in pairs(self.Listeners) do Count += 1 end
        return Count
    end
    function Signal:Clear()
        for Connection in pairs(self.Listeners) do Connection:Disconnect() end
    end
    return Signal
end

local function ancestors(Object)
    local Result = {}
    while Object do table.insert(Result, Object); Object = Object.Parent end
    return Result
end
local function instance(F, Class, Name, Parent, Initial)
    local Properties = { ClassName = Class, Name = Name, CanTouch = true, CanCollide = true, Enabled = true }
    for Key, Value in pairs(Initial or {}) do Properties[Key] = Value end
    local Methods, Children, Attributes, PropertySignals, AttributeSignals, Signals = {}, {}, {}, {}, {}, {}
    local function newSignal()
        local Signal = signal(F)
        table.insert(Signals, Signal)
        return Signal
    end
    for _, Name in ipairs({ "AncestryChanged", "ChildAdded", "ChildRemoved", "DescendantAdded", "DescendantRemoving" }) do
        Properties[Name] = newSignal()
    end
    function Methods:IsA(Kind)
        return Class == Kind or (Class == "Part" and Kind == "BasePart") or Kind == "Instance"
    end
    function Methods:GetChildren() return table.clone(Children) end
    function Methods:GetDescendants()
        local Result = {}
        for _, Child in ipairs(Children) do
            table.insert(Result, Child)
            for _, Descendant in ipairs(Child:GetDescendants()) do table.insert(Result, Descendant) end
        end
        return Result
    end
    function Methods:IsDescendantOf(Ancestor)
        local Parent = self.Parent
        while Parent do
            if Parent == Ancestor then return true end
            Parent = Parent.Parent
        end
        return false
    end
    function Methods:FindFirstChild(ChildName)
        for _, Child in ipairs(Children) do if Child.Name == ChildName then return Child end end
        return nil
    end
    function Methods:GetPropertyChangedSignal(Property)
        if not PropertySignals[Property] then PropertySignals[Property] = newSignal() end
        return PropertySignals[Property]
    end
    function Methods:GetAttributeChangedSignal(Attribute)
        if not AttributeSignals[Attribute] then AttributeSignals[Attribute] = newSignal() end
        return AttributeSignals[Attribute]
    end
    function Methods:GetAttribute(Attribute) return Attributes[Attribute] end
    function Methods:SetAttribute(Attribute, Value)
        if Attributes[Attribute] == Value then return end
        Attributes[Attribute] = Value
        if AttributeSignals[Attribute] then AttributeSignals[Attribute]:Fire() end
    end
    function Methods:ListenerCount()
        local Count = 0
        for _, Signal in ipairs(Signals) do Count += Signal:Count() end
        return Count
    end
    function Methods:Destroy()
        F.DestroyCalls += 1
        self.Parent = nil
        for _, Child in ipairs(self:GetChildren()) do Child:Destroy() end
        for _, Signal in ipairs(Signals) do Signal:Clear() end
    end
    local Object = setmetatable({}, {
        __index = function(_, Key) return Methods[Key] or Properties[Key] end,
        __newindex = function(Self, Key, Value)
            if Properties[Key] == Value then return end
            if Key ~= "Parent" then
                Properties[Key] = Value
                if PropertySignals[Key] then PropertySignals[Key]:Fire() end
                return
            end
            local Previous = Properties.Parent
            local OldAncestors, NewAncestors = ancestors(Previous), ancestors(Value)
            local Moved = Self:GetDescendants()
            table.insert(Moved, 1, Self)
            -- Roblox removal notifications occur before Parent changes. Shared
            -- ancestors do not see a descendant leave during an internal move.
            for _, Ancestor in ipairs(OldAncestors) do
                if not table.find(NewAncestors, Ancestor) then
                    for _, Node in ipairs(Moved) do Ancestor.DescendantRemoving:Fire(Node) end
                end
            end
            if Previous then table.remove(Previous._Children, assert(table.find(Previous._Children, Self))) end
            Properties.Parent = Value
            if Previous then Previous.ChildRemoved:Fire(Self) end
            if Value then table.insert(Value._Children, Self); Value.ChildAdded:Fire(Self) end
            if not F.SuppressAncestry then
                for _, Node in ipairs(Moved) do Node.AncestryChanged:Fire(Node, Node.Parent) end
            end
            for _, Ancestor in ipairs(NewAncestors) do
                if not table.find(OldAncestors, Ancestor) then
                    for _, Node in ipairs(Moved) do Ancestor.DescendantAdded:Fire(Node) end
                end
            end
        end,
    })
    Object._Children = Children
    if Parent then Object.Parent = Parent end
    return Object
end

local function fixture(Config)
    Config = Config or {}
    local F = { Scheduler = scheduler(), Signals = {}, Toggles = {}, DestroyCalls = 0, Requests = {}, Returns = 0 }
    function F:Node(Class, Name, Parent, Initial) return instance(self, Class, Name, Parent, Initial) end
    F.World = F:Node("Workspace", "Workspace", nil, { StreamingEnabled = Config.Streaming == true })
    F.Rooms = F:Node("Folder", "CurrentRooms", F.World)
    F.Player = F:Node("Player", "LocalPlayer")
    F.Player:SetAttribute("CurrentRoom", 0)
    F.Latest = F:Node("IntValue", "LatestRoom", nil, { Value = 0 })
    F.Last = F:Node("IntValue", "LastRoom", nil, { Value = 0 })
    F.Player.RequestStreamAroundAsync = function(_, Position, Timeout)
        assert(type(Position) == "number", "Streaming must receive the copied position, never an Instance")
        assert(Timeout == 2, "The native stream timeout changed")
        table.insert(F.Requests, Position)
        if F.OnStream then F.OnStream(Position) end
        if F.StreamDelay then F.Scheduler.Task.wait(F.StreamDelay) end
        if F.StreamError then error("mock stream failure") end
        F.Returns += 1
    end
    function F:Start()
        self.Controller = Factory({
            Workspace = self.World, Rooms = self.Rooms, Player = self.Player,
            LatestRoom = self.Latest, LastRoom = self.Last,
            IsOn = function(Name) return self.Toggles[Name] ~= false end,
            Task = self.Scheduler.Task, Clock = function() return self.Scheduler.Now end,
        })
        self.Baseline = self.Controller:GetStats().Connections
        return self.Controller
    end
    function F:Room(Number, Detached)
        local Room = self:Node("Model", tostring(Number))
        self:Node("Part", "RoomEntrance", Room, { Position = Number * 10 })
        self:Node("Part", "RoomExit", Room, { Position = Number * 10 + 1 })
        local Floodline = self:Node("Model", "SeekFloodline", Room)
        local Hit = self:Node("Part", "Hitbox", Floodline, { CanCollide = false })
        local Snare = self:Node("Part", "Snare", Room)
        local Door = self:Node("Model", "DoorFake", Room)
        local Hidden = self:Node("Part", "Hidden", Door)
        local Lock = self:Node("Folder", "Lock", Door)
        local Prompt = self:Node("ProximityPrompt", "UnlockPrompt", Lock)
        if not Detached then Room.Parent = self.Rooms end
        return { Model = Room, Hit = Hit, Snare = Snare, Door = Door, Hidden = Hidden, Prompt = Prompt }
    end
    function F:ListenerCount()
        local Count = 0
        for _, Signal in ipairs(self.Signals) do Count += Signal:Count() end
        return Count
    end
    function F:AssertProtected(Room)
        assert(not Room.Hit.CanTouch and Room.Hit.CanCollide, "Floodline contact protection was delayed/lost")
        assert(not Room.Snare.CanTouch and not Room.Hidden.CanTouch and not Room.Prompt.Enabled,
            "Contact/prompt protection was delayed/lost")
    end
    function F:AssertReleased(Room)
        assert(Room.Hit.CanTouch and not Room.Hit.CanCollide, "Floodline originals were not restored")
        assert(Room.Snare.CanTouch and Room.Hidden.CanTouch and Room.Prompt.Enabled, "Original contact/prompt values were not restored")
        assert(Room.Model:ListenerCount() == 0)
        for _, Object in ipairs(Room.Model:GetDescendants()) do
            assert(Object:ListenerCount() == 0, "A removed object retained listeners: " .. Object.Name)
        end
    end
    function F:AssertEmpty()
        local Stats = self.Controller:GetStats()
        assert(Stats.Roots == 0 and Stats.Records == 0 and Stats.ObjectConnections == 0, "Removed room data was retained")
        assert(self:ListenerCount() == self.Baseline, "Per-object listeners outlived their room")
        assert(Stats.CooldownEntries <= 1, "The stream cooldown grew with room history")
        assert(self.DestroyCalls == 0, "Protection cleanup must not destroy game Instances")
    end
    function F:AssertDestroyed()
        local Stats = self.Controller:GetStats()
        assert(not self.Controller.Active and Stats.Roots == 0 and Stats.Records == 0 and Stats.ObjectConnections == 0)
        assert(Stats.Connections == 0 and Stats.CooldownEntries == 0 and not Stats.StreamBusy and not Stats.StreamPending and not Stats.Scheduled)
        assert(self:ListenerCount() == 0, "Controller destruction left a listener connected")
        assert(self.Scheduler:Pending() == 0, "Controller destruction left a task pending")
        assert(self.DestroyCalls == 0, "Controller destruction deleted game Instances")
    end
    if not Config.Manual then F:Start() end
    return F
end

test("initial snapshot and late triggers protect immediately, including real Dupe prompts", function()
    local F = fixture({ Manual = true })
    local Room = F:Room(0)
    Room.Hidden.Parent = nil
    F:Start()
    assert(Room.Prompt.Enabled, "A decorative door without Hidden was treated as Dupe")
    Room.Hidden.Parent = Room.Door
    F:AssertProtected(Room)
    assert(F.Scheduler:Pending() == 1, "The contact path should not require a spawned protection task")
    assert(F.Controller:GetStats().Records == 4 and F.Controller:GetStats().ObjectConnections == 9)
    F.Controller:Destroy()
    F:AssertReleased(Room)
    F:AssertDestroyed()
end)

test("one thousand non-destroyed room cycles release records and listeners after every removal", function()
    local F = fixture()
    F.Scheduler:Flush()
    local RetainedRooms = {}
    for Number = 1, 1000 do
        local Room = F:Room(Number)
        table.insert(RetainedRooms, Room)
        F:AssertProtected(Room)
        local Stats = F.Controller:GetStats()
        assert(Stats.Roots == 3 and Stats.Records == 4 and Stats.ObjectConnections == 9)
        assert(F:ListenerCount() == F.Baseline + 9, "Listeners accumulated across room generations")
        Room.Model.Parent = nil
        F:AssertReleased(Room)
        F:AssertEmpty()
        assert(F.Scheduler:Pending() <= 1, "Room removal accumulated deferred work")
        F.Scheduler:Flush()
    end
    assert(#RetainedRooms == 1000)
    F.Controller:Destroy()
    F:AssertDestroyed()
end)

test("room reparenting inside Workspace retires data and re-entry reconnects exactly once", function()
    local F = fixture()
    local Storage = F:Node("Folder", "InactiveRooms", F.World)
    local Room = F:Room(0)
    for _ = 1, 200 do
        F:AssertProtected(Room)
        Room.Model.Parent = Storage
        F:AssertReleased(Room)
        F:AssertEmpty()
        F.Controller:Scan(Room.Model)
        for _, Object in ipairs(Room.Model:GetDescendants()) do
            F.Controller:Observe(Object)
            F.Controller:Apply(Object)
        end
        F.Controller:Refresh()
        F:AssertReleased(Room)
        F:AssertEmpty()
        Room.Model.Parent = F.Rooms
        F:AssertProtected(Room)
        assert(F.Controller:GetStats().ObjectConnections == 9, "Re-entry duplicated listeners")
    end
    F.Controller:Destroy()
    F:AssertReleased(Room)
    F:AssertDestroyed()
end)

test("non-destroy streaming cleanup does not depend on per-object AncestryChanged", function()
    local F = fixture()
    local Room = F:Room(0)
    F.SuppressAncestry = true
    Room.Model.Parent = nil
    F:AssertReleased(Room)
    F:AssertEmpty()
    F.Controller:Scan(Room.Model)
    for _, Object in ipairs(Room.Model:GetDescendants()) do
        F.Controller:Observe(Object)
        F.Controller:Apply(Object)
    end
    F:AssertEmpty()
    Room.Model.Parent = F.Rooms
    F:AssertProtected(Room)
    F.Controller:Destroy()
    F:AssertReleased(Room)
    F:AssertDestroyed()
end)

for _, Deferred in ipairs({ false, true }) do
    test((Deferred and "deferred" or "immediate") .. " room transfer survives source archive and restores on destination detach", function()
        local F = fixture()
        local Storage = F:Node("Folder", "InactiveRooms", F.World)
        local Source = F:Node("Model", "0", F.Rooms)
        local Destination = F:Node("Model", "1", F.Rooms)
        local Hazard = F:Node("Model", "SeekFloodline", Source)
        local Hit = F:Node("Part", "Hitbox", Hazard, { CanCollide = false })
        F.Scheduler:Flush()
        assert(not Hit.CanTouch and Hit.CanCollide and Hit:ListenerCount() == 3)
        F.SuppressAncestry = Deferred
        Hazard.Parent = Destination
        F.SuppressAncestry = false
        if Deferred then
            for _, Callback in ipairs(Hit.AncestryChanged:Callbacks()) do F.Scheduler.Task.defer(Callback) end
        end
        Source.Parent = Storage
        assert(not Hit.CanTouch and Hit.CanCollide, "Source archive restored a hazard in a loaded destination")
        F.Scheduler:Flush()
        assert(not Hit.CanTouch and Hit.CanCollide, "Queued ancestry restored a hazard in a loaded destination")
        local Stats = F.Controller:GetStats()
        assert(Stats.Records == 1 and Stats.ObjectConnections == 3 and Hit:ListenerCount() == 3,
            "Transfer released the record or duplicated its listeners")
        for _ = 1, 3 do
            Hit.CanTouch, Hit.CanCollide = true, false
            assert(not Hit.CanTouch and Hit.CanCollide, "Transferred hazard property drift was not repaired")
        end
        Destination.Parent = nil
        assert(Hit.CanTouch and not Hit.CanCollide and Hit:ListenerCount() == 0,
            "Destination detach lost the game originals or retained listeners")
        F:AssertEmpty()
        F.Controller:Destroy()
        F:AssertDestroyed()
    end)
end

test("transfer into an archived destination restores originals and cannot promote its hazards", function()
    local F = fixture()
    local Storage = F:Node("Folder", "InactiveRooms", F.World)
    local Source = F:Node("Model", "0", F.Rooms)
    local Destination = F:Node("Model", "1", F.Rooms)
    local Hazard = F:Node("Model", "SeekFloodline", Source)
    local Hit = F:Node("Part", "Hitbox", Hazard, { CanCollide = false })
    assert(not Hit.CanTouch and Hit.CanCollide)
    Destination.Parent = Storage
    Hazard.Parent = Destination
    assert(Hit.CanTouch and not Hit.CanCollide and Hit:ListenerCount() == 0)
    F.Controller:Apply(Hit)
    F.Controller:Observe(Hazard)
    F.Controller:Scan(Destination)
    F.Controller:Refresh()
    F.Scheduler:Flush()
    assert(Hit.CanTouch and not Hit.CanCollide and Hit:ListenerCount() == 0,
        "An archived destination was promoted back into protection")
    F:AssertEmpty()
    Destination.Parent = F.Rooms
    assert(not Hit.CanTouch and Hit.CanCollide and Hit:ListenerCount() == 3)
    Destination.Parent = nil
    assert(Hit.CanTouch and not Hit.CanCollide and Hit:ListenerCount() == 0)
    F:AssertEmpty()
    F.Controller:Destroy()
    F:AssertDestroyed()
end)

test("individual subtree departure, property drift, toggle-off and safe reparent restore originals", function()
    local F = fixture()
    local Room = F:Room(0)
    Room.Hit.CanTouch, Room.Hit.CanCollide = true, false
    F:AssertProtected(Room)
    local Safe = F:Node("Folder", "Safe", Room.Model)
    Room.Hit.Parent = Safe
    assert(Room.Hit.CanTouch and not Room.Hit.CanCollide and Room.Hit:ListenerCount() == 0)
    Room.Hit.Parent = Room.Model:FindFirstChild("SeekFloodline")
    -- Exercise the public immediate observation path after an internal move;
    -- Workspace.DescendantAdded does not fire when the common ancestor stays.
    F.Controller:Observe(Room.Hit)
    F:AssertProtected(Room)
    F.Toggles.BypassSeekObstructions, F.Toggles.BypassSnare, F.Toggles.BypassDupe = false, false, false
    F.Controller:Refresh()
    F:AssertReleased(Room)
    assert(F.Controller:GetStats().Records == 0)
    F.Toggles.BypassSeekObstructions, F.Toggles.BypassSnare, F.Toggles.BypassDupe = true, true, true
    F.Controller:Refresh()
    F:AssertProtected(Room)
    Room.Door.Parent = nil
    assert(Room.Hidden.CanTouch and Room.Prompt.Enabled and Room.Hidden:ListenerCount() == 0 and Room.Prompt:ListenerCount() == 0)
    Room.Model.Parent = nil
    F:AssertEmpty()
    F.Controller:Destroy()
    F:AssertDestroyed()
end)

test("false original values and global hazards survive repeated toggle and controller cleanup", function()
    local F = fixture()
    local Jeff = F:Node("Model", "JeffTheKiller", F.World)
    local Hit = F:Node("Part", "Hitbox", Jeff, { CanTouch = false, CanCollide = true })
    assert(not Hit.CanTouch and not Hit.CanCollide)
    F.Toggles.BypassJeff = false
    F.Controller:Refresh()
    assert(not Hit.CanTouch and Hit.CanCollide and Hit:ListenerCount() == 0)
    F.Toggles.BypassJeff = true
    F.Controller:Refresh()
    assert(not Hit.CanCollide)
    Jeff.Parent = nil
    assert(not Hit.CanTouch and Hit.CanCollide and Hit:ListenerCount() == 0)
    F:AssertEmpty()
    Jeff.Parent = F.World
    assert(not Hit.CanCollide)
    F.Controller:Destroy()
    assert(not Hit.CanTouch and Hit.CanCollide)
    F:AssertDestroyed()
end)

test("already queued callbacks cannot resurrect a removed record or modify a replacement", function()
    local F = fixture()
    local Room = F:Room(0)
    local OldCallbacks = Room.Hit:GetPropertyChangedSignal("CanTouch"):Callbacks()
    for _, Callback in ipairs(Room.Hit.AncestryChanged:Callbacks()) do table.insert(OldCallbacks, Callback) end
    Room.Model.Parent = nil
    for _, Callback in ipairs(OldCallbacks) do Callback() end
    F:AssertReleased(Room)
    F:AssertEmpty()
    Room.Model.Parent = F.Rooms
    F:AssertProtected(Room)
    for _, Callback in ipairs(OldCallbacks) do Callback() end
    assert(F.Controller:GetStats().Records == 4 and F.Controller:GetStats().ObjectConnections == 9)
    F.Controller:Destroy()
    for _, Callback in ipairs(OldCallbacks) do Callback() end
    F:AssertReleased(Room)
    F:AssertDestroyed()
end)

test("unload during a property write cannot install another listener on the released record", function()
    local F = fixture()
    local Room = F:Room(0, true)
    local External = {}
    for _, Property in ipairs({ "CanTouch", "CanCollide" }) do
        table.insert(External, Room.Hit:GetPropertyChangedSignal(Property):Connect(function()
            F.Controller:Destroy()
        end))
    end
    Room.Model.Parent = F.Rooms
    for _, Connection in ipairs(External) do Connection:Disconnect() end
    F:AssertReleased(Room)
    F:AssertDestroyed()
end)

test("one thousand streamed door requests keep one cooldown entry and allow backtrack and one-second retry", function()
    local F = fixture({ Streaming = true })
    local Previous = F:Room(0)
    F.Scheduler:Flush()
    assert(#F.Requests == 1)
    for Number = 1, 1000 do
        local Room = F:Room(Number)
        F.Player:SetAttribute("CurrentRoom", Number)
        F.Scheduler:Flush()
        assert(#F.Requests == Number + 1)
        assert(F.Controller:GetStats().CooldownEntries == 1)
        Previous.Model.Parent = nil
        F:AssertReleased(Previous)
        assert(F.Controller:GetStats().Records == 4 and F:ListenerCount() == F.Baseline + 9)
        F.Scheduler:Flush()
        Previous = Room
    end
    local Earlier = F:Room(999)
    F.Player:SetAttribute("CurrentRoom", 999)
    F.Scheduler:Flush()
    assert(#F.Requests == 1002, "Backtracking was blocked by room history")
    F.Controller:RequestAhead()
    assert(#F.Requests == 1002, "Duplicate events bypassed the cooldown")
    F.Scheduler:Advance(0.99)
    F.Controller:RequestAhead()
    assert(#F.Requests == 1002)
    F.Scheduler:Advance(0.01)
    F.Controller:RequestAhead()
    assert(#F.Requests == 1003, "The same room could not retry after one second")
    F.Player:SetAttribute("CurrentRoom", 1000)
    F.Scheduler:Flush()
    F.Player:SetAttribute("CurrentRoom", 999)
    F.Scheduler:Flush()
    assert(#F.Requests == 1005, "Forward/backward requests kept obsolete cooldowns")
    F.Controller:Destroy()
    F:AssertReleased(Previous)
    F:AssertReleased(Earlier)
    F:AssertDestroyed()
end)

test("pending stream is coalesced, superseded immediately and cancelled when its room leaves", function()
    local F = fixture({ Streaming = true })
    local First = F:Room(0)
    F.StreamDelay = 100
    F.Scheduler:Flush()
    assert(#F.Requests == 1 and F.Scheduler:Pending() == 1)
    for _ = 1, 100 do F.Controller:RequestAhead(); F.Controller:ScheduleAhead() end
    assert(F.Controller:GetStats().StreamPending and F.Scheduler:Pending() == 2)
    local Next = F:Room(1)
    F.Player:SetAttribute("CurrentRoom", 1)
    assert(F.Scheduler.CancelCount == 1 and not F.Controller:GetStats().StreamBusy)
    F.Scheduler:Flush()
    assert(#F.Requests == 2 and F.Scheduler:Pending() == 1)
    local Storage = F:Node("Folder", "Storage", F.World)
    Next.Model.Parent = Storage
    assert(F.Scheduler.CancelCount == 2 and not F.Controller:GetStats().StreamBusy)
    F:AssertReleased(Next)
    F.Scheduler:Flush()
    assert(F.Scheduler:Pending() == 0 and #F.Requests == 2)
    F.Scheduler:Advance(200)
    assert(F.Returns == 0, "An obsolete native stream resumed after cancellation")
    F.Controller:Destroy()
    F:AssertReleased(First)
    F:AssertDestroyed()
end)

test("stream completion scans newly arrived hitboxes and stream errors permit a one-second retry", function()
    local F = fixture({ Streaming = true })
    F:Room(0)
    local Next = F:Room(1)
    F.StreamDelay = 0.2
    F.Scheduler:Flush()
    local Added = F:Node("Part", "LateHitbox", Next.Model:FindFirstChild("SeekFloodline"))
    assert(not Added.CanTouch and Added.CanCollide, "A yielding stream delayed contact protection")
    F.Controller:RequestAhead()
    F.Scheduler:Advance(0.2)
    assert(F.Returns == 1 and not F.Controller:GetStats().StreamBusy and F.Scheduler:Pending() == 0)
    F.StreamDelay, F.StreamError = nil, true
    F.Scheduler:Advance(0.8)
    F.Controller:RequestAhead()
    assert(#F.Requests == 2 and not F.Controller:GetStats().StreamBusy)
    F.Controller:RequestAhead()
    assert(#F.Requests == 2)
    F.Scheduler:Advance(1)
    F.Controller:RequestAhead()
    assert(#F.Requests == 3)
    F.Controller:Destroy()
    F:AssertDestroyed()
end)

test("destroy cancels deferred scheduling and a suspended stream with no late mutation", function()
    for _, Started in ipairs({ false, true }) do
        local F = fixture({ Streaming = true })
        local Room = F:Room(0)
        F.StreamDelay = 100
        if Started then
            F.Scheduler:Flush()
            F.Controller:RequestAhead()
            F.Controller:ScheduleAhead()
        end
        F.Controller:Destroy()
        F:AssertReleased(Room)
        F:AssertDestroyed()
        F.Controller:Destroy()
        F.Controller:ScheduleAhead()
        F.Controller:RequestAhead()
        F.Controller:Refresh()
        F.Scheduler:Advance(200)
        assert(F.Returns == 0 and #F.Requests == (Started and 1 or 0))
        F:AssertDestroyed()
    end
end)

test("unload fired from the native stream callback cancels that worker after it yields", function()
    local F = fixture({ Streaming = true })
    local Room = F:Room(0)
    F.StreamDelay = 100
    F.OnStream = function() F.Controller:Destroy() end
    F.Scheduler:Flush()
    F:AssertReleased(Room)
    F:AssertDestroyed()
    F.Scheduler:Advance(200)
    assert(F.Returns == 0)
end)

test("optional LastRoom and LatestRoom updates coalesce and disconnect on unload", function()
    local F = fixture({ Streaming = true })
    F:Room(5)
    F.Player:SetAttribute("CurrentRoom", nil)
    F.Latest.Value = 5
    for Number = 1, 100 do F.Last.Value = Number end
    assert(F.Scheduler:Pending() == 1)
    F.Scheduler:Flush()
    assert(#F.Requests == 1 and F.Requests[1] == 51)
    F.Controller:Destroy()
    F.Last.Value, F.Latest.Value = 101, 6
    F:AssertDestroyed()
end)

print("room protection lifecycle: " .. Passed .. " checks passed")
