-- Apply enabled contact protections before ESP/prompt work enters the FIFO.
-- No WaitForChild, room-entry requirement, or per-frame workspace scan here.
local Touch = { CanTouch = false }
local Rules = {
    GiggleCeiling = { Toggle = "BypassGiggle", Properties = Touch },
    GloomPile = { Toggle = "BypassGloombatEggs", Properties = Touch },
    Snare = { Toggle = "BypassSnare", Properties = Touch },
    BananaPeel = { Toggle = "BypassBanana", Properties = Touch },
    NannerPeel = { Toggle = "BypassBanana", Properties = Touch },
    Lava = { Toggle = "BypassKillbricks", Properties = Touch },
    Seek_Arm = { Toggle = "BypassSeekObstructions", Properties = Touch },
    ChandelierObstruction = { Toggle = "BypassSeekObstructions", Properties = Touch },
    SeekFloodline = { Toggle = "BypassSeekObstructions", Properties = { CanTouch = false, CanCollide = true } },
    ScaryWall = { Toggle = "BypassSeekingWall", Properties = { CanTouch = false, CanCollide = false } },
    JeffTheKiller = { Toggle = "BypassJeff", Properties = { CanTouch = false, CanCollide = false } },
    DoorFake = { Toggle = "BypassDupe", FakeDoor = true },
    FakeDoor = { Toggle = "BypassDupe", FakeDoor = true },
    SideroomSpace = { Toggle = "BypassVacuum", Collision = true },
}

return function(Context)
    local Workspace, Rooms, Player = Context.Workspace, Context.Rooms, Context.Player
    local IsOn = Context.IsOn
    local Tasks, Clock = Context.Task or task, Context.Clock or os.clock
    local Controller = { Active = true }
    -- Signal callbacks reference their Instances, so weak keys alone cannot
    -- release records. Every exit path below disconnects and removes them.
    local Roots = setmetatable({}, { __mode = "k" })
    local Records = setmetatable({}, { __mode = "k" })
    -- An archived room may still be in Workspace and in Main's old FIFO. These
    -- boolean weak entries do not reference keys through values/callbacks.
    local RetiredRooms = setmetatable({}, { __mode = "k" })
    local Connections = {}
    local Stream, Scheduled, LastStreamKey, LastStreamAt

    local function Cancel(Thread)
        if not Thread or coroutine.status(Thread) == "dead" then return end
        if Thread == coroutine.running() then
            -- A native request can synchronously fire a room/unload callback.
            -- Cancel it from outside that callback if it subsequently yields.
            Tasks.defer(function() pcall(Tasks.cancel, Thread) end)
        else
            pcall(Tasks.cancel, Thread)
        end
    end

    local function StopStream()
        local Previous = Stream
        Stream = nil
        if Previous then
            local Thread = Previous.Thread
            table.clear(Previous)
            Cancel(Thread)
        end
    end

    local function RoomOf(Object)
        local Parent = Object
        while Parent and Parent ~= Workspace do
            if Parent.Parent == Rooms then return Parent end
            Parent = Parent.Parent
        end
        return nil
    end

    local function InWorkspace(Object)
        if not Object then return false end
        local Parent = Object
        while Parent and Parent ~= Workspace do
            if RetiredRooms[Parent] then return false end
            Parent = Parent.Parent
        end
        return Parent == Workspace
    end

    function Controller:IsDupeDoor(Object)
        if not Object or not Object.Parent then return false end
        if Object.Name ~= "DoorFake" and Object.Name ~= "FakeDoor" then return false end
        -- Decorative/boarded doors reuse these names. A real Dupe door has
        -- its own physical Hidden trigger; the name alone is not sufficient.
        local Hidden = Object:FindFirstChild("Hidden")
        return Hidden ~= nil and Hidden:IsA("BasePart")
    end

    local function HasPathName(Object, Root, Name)
        local Parent = Object
        while Parent and Parent ~= Root do
            if Parent.Name == Name then return true end
            Parent = Parent.Parent
        end
        return false
    end

    local function DesiredProperties(Object)
        local Desired = {}
        local IsPart, IsPrompt = Object:IsA("BasePart"), Object:IsA("ProximityPrompt")
        local Parent = Object
        while Parent and Parent ~= Workspace do
            local Rule = Rules[Parent.Name]
            if Rule then
                Roots[Parent] = true
                if IsOn(Rule.Toggle) then
                    if Rule.FakeDoor then
                        if Controller:IsDupeDoor(Parent) then
                            if IsPart and HasPathName(Object, Parent, "Hidden") then Desired.CanTouch = false end
                            if IsPrompt and Object.Name == "UnlockPrompt"
                                and (HasPathName(Object, Parent, "Lock") or HasPathName(Object, Parent, "LockPart")) then
                                Desired.Enabled = false
                            end
                        end
                    elseif Rule.Collision then
                        if IsPart and HasPathName(Object, Parent, "Collision") then
                            Desired.CanTouch, Desired.CanCollide = false, true
                        end
                    elseif IsPart then
                        for Property, Value in pairs(Rule.Properties) do Desired[Property] = Value end
                    end
                end
            end
            Parent = Parent.Parent
        end
        return Desired
    end

    local function Restore(Object, Record)
        if Records[Object] ~= Record then return end
        Records[Object] = nil
        for _, Connection in pairs(Record.Signals) do Connection:Disconnect() end
        if Record.Ancestry then Record.Ancestry:Disconnect() end
        for Property, Value in pairs(Record.Original) do
            pcall(function() Object[Property] = Value end)
        end
        table.clear(Record.Signals)
        table.clear(Record.Original)
        Record.Ancestry, Record.Room = nil, nil
    end

    function Controller:Apply(Object)
        if not self.Active or not Object then return end
        local Record, Room = Records[Object], RoomOf(Object)
        local IsInWorkspace = InWorkspace(Object)
        if Record and Room and IsInWorkspace then Record.Room = Room end
        if not IsInWorkspace or (Record and Record.Room and Record.Room.Parent ~= Rooms) then
            if Record then Restore(Object, Record) end
            Roots[Object] = nil
            return
        end
        if not Object:IsA("BasePart") and not Object:IsA("ProximityPrompt") then return end
        local Desired = DesiredProperties(Object)
        if not next(Desired) then
            if Record then Restore(Object, Record) end
            return
        end
        if not Record then
            Record = { Original = {}, Signals = {} }
            Records[Object] = Record
            Record.Ancestry = Object.AncestryChanged:Connect(function()
                if self.Active and Records[Object] == Record then self:Apply(Object) end
            end)
        end
        Record.Room = Room
        for Property, Original in pairs(Record.Original) do
            if not self.Active or Records[Object] ~= Record then return end
            if Desired[Property] == nil then
                Record.Signals[Property]:Disconnect()
                Record.Signals[Property], Record.Original[Property] = nil, nil
                Object[Property] = Original
            end
        end
        for Property, Value in pairs(Desired) do
            if not self.Active or Records[Object] ~= Record then return end
            if Record.Original[Property] == nil then
                Record.Original[Property] = Object[Property]
                Record.Signals[Property] = Object:GetPropertyChangedSignal(Property):Connect(function()
                    if self.Active and Records[Object] == Record then self:Apply(Object) end
                end)
            end
            if Object[Property] ~= Value then Object[Property] = Value end
        end
    end

    function Controller:Observe(Object)
        if not self.Active or not InWorkspace(Object) then return end
        -- A streamed trigger can arrive after its lock/prompt. Revisit that
        -- door immediately so all of its protection becomes ready together.
        if Object.Name == "Hidden" and Object.Parent
            and (Object.Parent.Name == "DoorFake" or Object.Parent.Name == "FakeDoor") then
            Object = Object.Parent
        end
        if Rules[Object.Name] then
            Roots[Object] = true
            self:Apply(Object)
            for _, Part in ipairs(Object:GetDescendants()) do self:Apply(Part) end
        else
            self:Apply(Object)
        end
    end

    function Controller:Scan(Container)
        if not self.Active or not InWorkspace(Container) then return end
        if Rules[Container.Name] then self:Observe(Container) end
        for _, Object in ipairs(Container:GetDescendants()) do
            if Rules[Object.Name] then self:Observe(Object) end
        end
    end

    local function CurrentRoomNumber()
        return tonumber(Player:GetAttribute("CurrentRoom"))
            or (Context.LatestRoom and tonumber(Context.LatestRoom.Value)) or 0
    end

    function Controller:RequestAhead()
        if not self.Active then return end
        if not Workspace.StreamingEnabled then StopStream(); return end
        local Enabled = false
        for _, Rule in pairs(Rules) do if IsOn(Rule.Toggle) then Enabled = true; break end end
        if not Enabled then StopStream(); return end
        local Number = CurrentRoomNumber()
        if Stream and Stream.Number ~= Number then StopStream() end
        local Current = Rooms:FindFirstChild(tostring(Number))
        local Next = Rooms:FindFirstChild(tostring(Number + 1))
        local Target = Next and (Next:FindFirstChild("RoomEntrance") or Next:FindFirstChild("RoomExit"))
            or (Current and Current:FindFirstChild("RoomExit"))
        if not Target or not Target:IsA("BasePart") or not InWorkspace(Target) then
            StopStream()
            return
        end
        if Stream then Stream.Pending = true; return end
        local Key, Now = Number + 1, Clock()
        -- Coalesce room-added, room-number and config events for the same door.
        -- Only the last request is retained; backtracking to another door is free
        -- to request again, and the same door can be retried after one second.
        if LastStreamKey == Key and Now - LastStreamAt < 1 then return end
        LastStreamKey, LastStreamAt = Key, Now
        -- Keep a value position, never a target Instance/room across the yield.
        local State = { Number = Number, RoomName = RoomOf(Target).Name, Position = Target.Position }
        Stream = State
        State.Thread = coroutine.create(function()
            if not self.Active or Stream ~= State then return end
            -- This can only stream instances that the server has created.
            pcall(function() Player:RequestStreamAroundAsync(State.Position, 2) end)
            if not self.Active or Stream ~= State then return end
            local Pending = State.Pending
            Stream = nil
            table.clear(State)
            if CurrentRoomNumber() == Number then self:Scan(Rooms:FindFirstChild(tostring(Number + 1))) end
            if Pending then self:ScheduleAhead() end
        end)
        Tasks.spawn(State.Thread)
    end

    function Controller:ScheduleAhead()
        if not self.Active then return end
        if Stream and Stream.Number ~= CurrentRoomNumber() then StopStream() end
        if Scheduled then return end
        Scheduled = coroutine.create(function()
            Scheduled = nil
            if self.Active then self:RequestAhead() end
        end)
        Tasks.defer(Scheduled)
    end

    function Controller:Release(Container)
        if not Container then return end
        for Object, Record in pairs(Records) do
            if Object == Container or Object:IsDescendantOf(Container) then Restore(Object, Record) end
        end
        for Root in pairs(Roots) do
            if Root == Container or Root:IsDescendantOf(Container) then Roots[Root] = nil end
        end
        if Stream and (Container == Rooms or Container.Name == Stream.RoomName) then StopStream() end
    end

    function Controller:Refresh()
        if not self.Active then return end
        for Object in pairs(Records) do self:Apply(Object) end
        for Root in pairs(Roots) do
            if InWorkspace(Root) then self:Observe(Root) else Roots[Root] = nil end
        end
        self:ScheduleAhead()
    end

    function Controller:Destroy()
        if not self.Active then return end
        self.Active = false
        for _, Connection in ipairs(Connections) do Connection:Disconnect() end
        table.clear(Connections)
        local Deferred = Scheduled
        Scheduled, LastStreamKey, LastStreamAt = nil, nil, nil
        Cancel(Deferred)
        StopStream()
        for Object, Record in pairs(Records) do Restore(Object, Record) end
        table.clear(Roots)
        table.clear(RetiredRooms)
    end
    Controller.Disconnect = Controller.Destroy

    function Controller:GetStats()
        local RootCount, RecordCount, SignalCount = 0, 0, 0
        for _ in pairs(Roots) do RootCount += 1 end
        for _, Record in pairs(Records) do
            RecordCount += 1
            if Record.Ancestry then SignalCount += 1 end
            for _ in pairs(Record.Signals) do SignalCount += 1 end
        end
        return {
            Roots = RootCount, Records = RecordCount, ObjectConnections = SignalCount,
            Connections = #Connections, CooldownEntries = LastStreamKey ~= nil and 1 or 0,
            StreamBusy = Stream ~= nil, StreamPending = Stream ~= nil and Stream.Pending == true,
            Scheduled = Scheduled ~= nil,
        }
    end

    -- Subscribe before taking the initial snapshot so streaming during the scan
    -- cannot leave an unprotected gap. Late hitboxes use the same immediate path.
    table.insert(Connections, Workspace.DescendantAdded:Connect(function(Object) Controller:Observe(Object) end))
    table.insert(Connections, Workspace.DescendantRemoving:Connect(function(Object)
        Roots[Object] = nil
        RetiredRooms[Object] = nil
        if Records[Object] then Restore(Object, Records[Object]) end
        if Object == Rooms or (Stream and Object.Parent == Rooms and Object.Name == Stream.RoomName) then StopStream() end
    end))
    table.insert(Connections, Rooms.ChildAdded:Connect(function(Room)
        RetiredRooms[Room] = nil
        Controller:Scan(Room)
        Controller:ScheduleAhead()
    end))
    table.insert(Connections, Rooms.ChildRemoved:Connect(function(Room)
        if Controller.Active and Room:IsDescendantOf(Workspace) then RetiredRooms[Room] = true end
        Controller:Release(Room)
        Controller:ScheduleAhead()
    end))
    table.insert(Connections, Player:GetAttributeChangedSignal("CurrentRoom"):Connect(function() Controller:ScheduleAhead() end))
    if Context.LatestRoom then
        table.insert(Connections, Context.LatestRoom:GetPropertyChangedSignal("Value"):Connect(function() Controller:ScheduleAhead() end))
    end
    if Context.LastRoom then
        table.insert(Connections, Context.LastRoom:GetPropertyChangedSignal("Value"):Connect(function() Controller:ScheduleAhead() end))
    end
    Controller:Scan(Rooms)
    for _, Object in ipairs(Workspace:GetChildren()) do
        if Rules[Object.Name] then Controller:Observe(Object) end
    end
    Controller:ScheduleAhead()
    return Controller
end
