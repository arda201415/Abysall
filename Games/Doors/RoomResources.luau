-- Own only client-created resources; loaded game rooms are never destroyed here.
return function(Context)
    local Workspace, Rooms = Context.Workspace, Context.Rooms
    local Objects, Legacy = Context.Objects or {}, Context.Connections or {}
    local Tasks = Context.Tasks or Context.Task or task
    local ForgetESP, OnSweep, IsCurrent = Context.ForgetESP, Context.OnSweep, Context.IsCurrent
    local Manager = { Active = true }
    local Scopes, Maps, Signals = {}, {}, {}
    local Released, RetiredRooms = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
    local Dirty, Elapsed, Sweeping = false, 0, false

    local function Dispose(Object, Method)
        pcall(function() Object[Method](Object) end)
    end
    local function RoomOf(Owner)
        local Parent = Owner
        while Parent and Parent ~= Workspace do
            if Parent.Parent == Rooms or RetiredRooms[Parent] then return Parent end
            Parent = Parent.Parent
        end
        return nil
    end
    function Manager:IsAlive(Owner)
        if not self.Active or typeof(Owner) ~= "Instance" or Released[Owner]
            or not Owner:IsDescendantOf(Workspace) then return false end
        local Scope = Scopes[Owner]
        local Room = RoomOf(Owner)
        if Room and RetiredRooms[Room] then return false end
        -- A transfer between loaded rooms keeps the same scope and pending work.
        if Scope and Room and Room.Parent == Rooms then Scope.Room = Room end
        Room = Scope and Scope.Room or Room
        return not Room or (Room.Parent == Rooms and not RetiredRooms[Room])
    end
    local function Forget(Owner)
        if Released[Owner] then return end
        Released[Owner] = true
        if ForgetESP then pcall(ForgetESP, Owner) end
    end
    local function Drop(Owner, Scope)
        Scopes[Owner], Scope.Active = nil, false
        -- Invalidate queued callbacks before disconnecting or destroying anything.
        Forget(Owner)
        for Connection in pairs(Scope.Connections) do Dispose(Connection, "Disconnect") end
        for Thread in pairs(Scope.Tasks) do
            -- The caller must check IsAlive after yielding if it releases itself.
            if Thread ~= coroutine.running() and coroutine.status(Thread) ~= "dead" then
                pcall(Tasks.cancel, Thread)
            end
        end
        for Helper in pairs(Scope.Instances) do Dispose(Helper, "Destroy") end
        table.clear(Scope.Connections)
        table.clear(Scope.Tasks)
        table.clear(Scope.Instances)
        Scope.Room = nil
    end
    local function Begin(Owner)
        if not Manager:IsAlive(Owner) then
            if Scopes[Owner] then Drop(Owner, Scopes[Owner]) end
            return nil
        end
        if not Scopes[Owner] then
            Scopes[Owner] = { Active = true, Room = RoomOf(Owner), Connections = {}, Tasks = {}, Instances = {} }
        end
        return Scopes[Owner]
    end
    local function Run(Owner, Scope, Fn, ...)
        if not Scope.Active or Scopes[Owner] ~= Scope or not Manager:IsAlive(Owner) then return end
        local Thread = coroutine.running()
        Scope.Tasks[Thread] = (Scope.Tasks[Thread] or 0) + 1
        local Result = table.pack(pcall(Fn, ...))
        local Depth = (Scope.Tasks[Thread] or 1) - 1
        Scope.Tasks[Thread] = if Depth > 0 then Depth else nil
        if not Result[1] then error(Result[2], 0) end
        return table.unpack(Result, 2, Result.n)
    end
    function Manager:TrackConnection(Owner, Connection)
        local Scope = Begin(Owner)
        if Scope then Scope.Connections[Connection] = true else Dispose(Connection, "Disconnect") end
        return Connection
    end
    function Manager:Connect(Owner, Signal, Callback)
        local Scope = Begin(Owner)
        if not Scope then return nil end
        local Connection = Signal:Connect(function(...) return Run(Owner, Scope, Callback, ...) end)
        Scope.Connections[Connection] = true
        return Connection
    end
    function Manager:Once(Owner, Signal, Callback)
        local Scope = Begin(Owner)
        if not Scope then return nil end
        local Connection, Fired
        Connection = Signal:Connect(function(...)
            if Fired then return end
            Fired = true
            Scope.Connections[Connection] = nil
            Dispose(Connection, "Disconnect")
            return Run(Owner, Scope, Callback, ...)
        end)
        Scope.Connections[Connection] = true
        return Connection
    end
    function Manager:Spawn(Owner, Fn, ...)
        local Scope = Begin(Owner)
        if not Scope then return nil end
        local Thread = coroutine.create(function(...) return Run(Owner, Scope, Fn, ...) end)
        -- Register before native spawn: it can run to completion before returning.
        Scope.Tasks[Thread] = 0
        Tasks.spawn(Thread, ...)
        return Thread
    end
    function Manager:TrackInstance(Owner, Helper)
        -- Paths and newly constructed helpers may legitimately have no Parent.
        local Scope = Begin(Owner)
        if Scope then Scope.Instances[Helper] = true else Dispose(Helper, "Destroy") end
        return Helper
    end
    function Manager:ReleaseInstance(Owner, Helper)
        local Scope = Scopes[Owner]
        if Scope and Scope.Instances[Helper] then
            Scope.Instances[Helper] = nil
            Dispose(Helper, "Destroy")
        end
        return Helper
    end
    function Manager:ClearInstances(Owner)
        local Scope = Scopes[Owner]
        if not self.Active or not Scope then return end
        for Helper in pairs(Scope.Instances) do
            Scope.Instances[Helper] = nil
            Dispose(Helper, "Destroy")
        end
    end
    function Manager:AddMap(Map)
        if self.Active then Maps[Map] = true end
        return Map
    end

    local function Compact(Array, Keep)
        local Length, Write = #Array, 1
        for Read = 1, Length do
            local Value = Array[Read]
            if Keep(Value) then Array[Write], Write = Value, Write + 1 end
        end
        for Index = Write, Length do Array[Index] = nil end
    end
    local function Prune(Scope)
        for Connection in pairs(Scope.Connections) do
            if not Connection.Connected then Scope.Connections[Connection] = nil end
        end
        for Thread in pairs(Scope.Tasks) do
            if coroutine.status(Thread) == "dead" then Scope.Tasks[Thread] = nil end
        end
    end
    function Manager:Sweep()
        if not self.Active or Sweeping then return end
        Sweeping, Dirty, Elapsed = true, false, 0
        -- Snapshot every map before scope/array/ESP cleanup can mutate any cache.
        local Entries = {}
        for Map in pairs(Maps) do
            for Key, Value in pairs(Map) do
                table.insert(Entries, { Map, Key, Value })
            end
        end
        for Owner, Scope in pairs(Scopes) do
            if not self:IsAlive(Owner) then Drop(Owner, Scope)
            else
                Prune(Scope)
                if not next(Scope.Connections) and not next(Scope.Tasks) and not next(Scope.Instances) then
                    Scope.Active, Scopes[Owner] = false, nil
                end
            end
        end
        for _, Array in pairs(Objects) do
            if type(Array) == "table" then
                Compact(Array, function(Object)
                    if typeof(Object) ~= "Instance" or self:IsAlive(Object) then return true end
                    Forget(Object)
                    return false
                end)
            end
        end
        for _, Entry in ipairs(Entries) do
            local Map, Key, Value = Entry[1], Entry[2], Entry[3]
            -- Evaluate after disposal so helpers destroyed in this sweep are stale.
            local StaleKey = typeof(Key) == "Instance" and not self:IsAlive(Key)
            local StaleValue = typeof(Value) == "Instance" and not self:IsAlive(Value)
            if StaleKey or StaleValue then
                if StaleKey then Forget(Key) end
                if StaleValue then Forget(Value) end
                -- A callback may replace an alias with a live cache entry.
                if Map[Key] == Value then Map[Key] = nil end
            end
        end
        Compact(Legacy, function(Connection)
            return typeof(Connection) ~= "RBXScriptConnection" or Connection.Connected
        end)
        -- Main may prune its private caches here; this callback must not yield.
        if OnSweep then pcall(OnSweep) end
        Sweeping = false
    end
    function Manager:Release(Owner)
        if not self.Active then return end
        if Scopes[Owner] then Drop(Owner, Scopes[Owner]) else Forget(Owner) end
        self:Sweep()
    end
    function Manager:GetStats()
        -- Include unique live central, legacy, and scoped RBX connections.
        local Stats = { Scopes = 0, Connections = 0, Tasks = 0, Instances = 0 }
        local Seen = {}
        local function Count(Connection)
            if typeof(Connection) == "RBXScriptConnection" and Connection.Connected and not Seen[Connection] then
                Seen[Connection] = true
                Stats.Connections += 1
            end
        end
        for _, Connection in pairs(Signals) do Count(Connection) end
        for _, Connection in pairs(Legacy or {}) do Count(Connection) end
        for _, Scope in pairs(Scopes) do
            Stats.Scopes += 1
            for Connection in pairs(Scope.Connections) do Count(Connection) end
            for Thread in pairs(Scope.Tasks) do
                if coroutine.status(Thread) ~= "dead" then Stats.Tasks += 1 end
            end
            for _ in pairs(Scope.Instances) do Stats.Instances += 1 end
        end
        return Stats
    end
    function Manager:Destroy()
        if not self.Active then return end
        self.Active = false
        for _, Connection in pairs(Signals) do Dispose(Connection, "Disconnect") end
        for Owner, Scope in pairs(Scopes) do Drop(Owner, Scope) end
        table.clear(Signals)
        table.clear(Maps)
        table.clear(Released)
        table.clear(RetiredRooms)
        Workspace, Rooms, Objects, Legacy, ForgetESP, OnSweep = nil, nil, nil, nil, nil, nil
        Tasks, IsCurrent = nil, nil
    end
    Manager.Disconnect = Manager.Destroy

    local function Returned(Object)
        if not Manager.Active or not Object:IsDescendantOf(Workspace) then return end
        local Room = RoomOf(Object)
        if Room and Room.Parent == Rooms then RetiredRooms[Room] = nil end
        if not Room or not RetiredRooms[Room] then Released[Object] = nil end
        -- Old scopes stay inactive; their queued callbacks cannot enter a new one.
    end
    table.insert(Signals, Workspace.DescendantAdded:Connect(Returned))
    table.insert(Signals, Rooms.ChildAdded:Connect(function(Room)
        if not Manager.Active or Room.Parent ~= Rooms then return end
        Returned(Room)
        -- Moving back within Workspace does not emit Workspace.DescendantAdded.
        for _, Object in ipairs(Room:GetDescendants()) do Returned(Object) end
    end))
    table.insert(Signals, Workspace.DescendantRemoving:Connect(function() Dirty = true end))
    table.insert(Signals, Rooms.ChildRemoved:Connect(function(Room)
        RetiredRooms[Room] = true
        Manager:Sweep()
    end))
    table.insert(Signals, Context.RunService.Heartbeat:Connect(function(Delta)
        if IsCurrent and not IsCurrent() then Manager:Destroy(); return end
        Elapsed += Delta
        if Dirty or Elapsed >= 0.5 then Manager:Sweep() end
    end))
    if Context.Player then
        table.insert(Signals, Context.Player:GetAttributeChangedSignal("CurrentRoom"):Connect(function() Manager:Sweep() end))
    end
    return Manager
end
