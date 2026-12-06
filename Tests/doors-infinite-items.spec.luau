-- source: Games/Doors/InfiniteItems.luau
-- source: Games/Doors/Main.luau

-- Offline only: execute the production controller and Main's actual prompt gates.
-- Virtual time also runs yielding native calls, deferred workers and cancellation.
local Base, Passed, Failed = getfenv(), 0, 0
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

local function section(Text, First, Last)
    local Start = assert(Text:find(First, 1, true), "Missing source start: " .. First)
    local Finish = assert(Text:find(Last, Start + #First, true), "Missing source end: " .. Last)
    return Text:sub(Start, Finish - 1)
end

local function callback(Text, First)
    return section(Text, First, "\nend)") .. "\nend)"
end

local Main = source("Games/Doors/Main.luau"):gsub("\r\n", "\n")
local Module = source("Games/Doors/InfiniteItems.luau")
assert(loadstring(Main, "Doors/full"))
local Factory = assert(loadstring(Module, "Doors/InfiniteItems"))()
local ItemNames = assert(loadstring(section(Main, "local ItemNames = {", "\n}") .. "\n}\nreturn ItemNames"))()
local Holds = section(Main, "Functions.IsInfiniteItemPrompt = function(Prompt)", "\nlocal function GetHiddenContainer")
local Dispatch = section(Main, "Functions.RawFirePrompt = Functions.FirePrompt", "\nlocal AutoInteractBlacklist")
local Gate = section(Main, "Functions.TryInfinitePrompt = function(", "\n-- Install the gate before this download")
local Trigger = section(Main, "local AutoInteractBlacklist =", "\nGlobals.LastAutoInteractFire")
local Manual = callback(Main, "Connections.PromptAnimationFixer1 =")
local Triggered = callback(Main, "Connections.InfiniteItemsHandler =")
local Changes = callback(Main, 'OnChange("InfiniteItemsToggle", function(Value)') .. "\n"
    .. callback(Main, "BindChange(Options.InfiniteItemsList, function()")
local Unload = section(Main, "Library:OnUnload(function()", "\n\tDetachDoorsHooks()") .. "\nend)"

local function scheduler()
    local S = { Now = 0, Jobs = {}, Serial = 0, Cancelled = {}, CancelCount = 0 }
    local function enqueue(Thread, Delay, Arguments)
        S.Serial += 1
        table.insert(S.Jobs, { Thread = Thread, At = S.Now + Delay, Serial = S.Serial, Arguments = Arguments })
    end
    local function resume(Thread, Arguments)
        if S.Cancelled[Thread] then return end
        local Result = table.pack(coroutine.resume(Thread, table.unpack(Arguments or {}, 1, Arguments and Arguments.n or 0)))
        assert(Result[1], tostring(Result[2]))
        if coroutine.status(Thread) ~= "dead" then
            assert(type(Result[2]) == "number" and Result[2] >= 0, "Native mock yielded without a virtual wait")
            enqueue(Thread, Result[2])
        end
    end
    function S:Spawn(Fn, ...)
        local Thread = coroutine.create(Fn)
        resume(Thread, table.pack(...))
        return Thread
    end
    function S:Drain(Target)
        local Budget = 1000
        while true do
            local First
            for Index, Job in ipairs(self.Jobs) do
                local Previous = First and self.Jobs[First]
                if Job.At <= Target and (not Previous or Job.At < Previous.At
                    or (Job.At == Previous.At and Job.Serial < Previous.Serial)) then First = Index end
            end
            if not First then break end
            Budget -= 1
            assert(Budget > 0, "Offline scheduler did not become idle")
            local Job = table.remove(self.Jobs, First)
            self.Now = Job.At
            resume(Job.Thread, Job.Arguments)
        end
        self.Now = Target
    end
    function S:Flush() self:Drain(self.Now) end
    function S:Advance(Delta)
        self:Drain(self.Now + Delta)
        if self.Heartbeat then self.Heartbeat:Fire(Delta) end
        self:Flush()
    end
    function S:Pending()
        local Count = 0
        for _, Job in ipairs(self.Jobs) do if not self.Cancelled[Job.Thread] then Count += 1 end end
        return Count
    end
    S.Task = {
        defer = function(Fn, ...)
            local Thread = coroutine.create(Fn)
            enqueue(Thread, 0, table.pack(...))
            return Thread
        end,
        cancel = function(Thread)
            S.Cancelled[Thread] = true
            S.CancelCount += 1
            if coroutine.status(Thread) == "suspended" then coroutine.close(Thread) end
        end,
        wait = function(Delay) return coroutine.yield(Delay or 1 / 60) end,
    }
    function S:After(Delay, Fn) enqueue(coroutine.create(Fn), Delay) end
    return S
end

local function signal(Scheduler)
    local Signal = { Listeners = {} }
    function Signal:Connect(Fn)
        local Connection = { Connected = true, Fn = Fn }
        function Connection:Disconnect() self.Connected = false end
        table.insert(self.Listeners, Connection)
        return Connection
    end
    function Signal:Fire(...)
        for _, Connection in ipairs(table.clone(self.Listeners)) do
            if Connection.Connected then Scheduler:Spawn(Connection.Fn, ...) end
        end
    end
    function Signal:Count()
        local Count = 0
        for _, Connection in ipairs(self.Listeners) do if Connection.Connected then Count += 1 end end
        return Count
    end
    return Signal
end

local function vector(X)
    return setmetatable({ X = X }, { __sub = function(A, B) return { Magnitude = math.abs(A.X - B.X) } end })
end

local Superclasses = {
    Tool = "BackpackItem", BackpackItem = "Model", Model = "PVInstance",
    Part = "BasePart", BasePart = "PVInstance", PVInstance = "Instance",
}

local function instance(Scheduler, Class, Name, Parent)
    local Properties = { ClassName = Class, Name = Name, Enabled = true, HoldDuration = 0.8,
        MaxActivationDistance = 20, RequiresLineOfSight = true, Position = vector(0), HoldsEnded = 0 }
    local Children, Attributes, Methods = {}, {}, {}
    Properties.ChildAdded = signal(Scheduler)
    function Methods:IsA(Kind)
        local CurrentClass = Class
        while CurrentClass do
            if CurrentClass == Kind then return true end
            CurrentClass = Superclasses[CurrentClass]
        end
        return Kind == "Instance"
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
    function Methods:FindFirstChild(ChildName, Recursive)
        for _, Child in ipairs(Recursive and self:GetDescendants() or Children) do
            if Child.Name == ChildName then return Child end
        end
        return nil
    end
    function Methods:FindFirstChildWhichIsA(Kind, Recursive)
        for _, Child in ipairs(Recursive and self:GetDescendants() or Children) do
            if Child:IsA(Kind) then return Child end
        end
        return nil
    end
    function Methods:FindFirstChildOfClass(Kind) return self:FindFirstChildWhichIsA(Kind) end
    function Methods:IsDescendantOf(Ancestor)
        local Cursor = self.Parent
        while Cursor do
            if Cursor == Ancestor then return true end
            Cursor = Cursor.Parent
        end
        return false
    end
    function Methods:GetAttribute(Key) return Attributes[Key] end
    function Methods:SetAttribute(Key, Value) Attributes[Key] = Value end
    function Methods:InputHoldEnd()
        self.HoldsEnded += 1
        self.Holding = false
    end
    function Methods:Destroy()
        self.Parent = nil
        for _, Child in ipairs(self:GetChildren()) do Child:Destroy() end
    end
    local Object = setmetatable({}, {
        __index = function(_, Key) return Methods[Key] or Properties[Key] end,
        __newindex = function(Self, Key, Value)
            if Key == "Parent" then
                local Previous = Properties.Parent
                if Previous == Value then return end
                if Previous then
                    local Index = table.find(Previous._Children, Self)
                    if Index then table.remove(Previous._Children, Index) end
                end
                Properties.Parent = Value
                if Value then
                    table.insert(Value._Children, Self)
                    Value.ChildAdded:Fire(Self)
                end
            else Properties[Key] = Value end
        end,
    })
    Object._Children = Children
    if Parent then Object.Parent = Parent end
    return Object
end

local function fixture()
    local F = { Scheduler = scheduler(), Events = {}, Notifications = {}, Diagnostics = {}, Consumed = 0,
        LockStarts = 0, LockCalls = 0, PickupStarts = 0, PickupCalls = 0, OtherCalls = 0,
        DropCalls = 0, Current = true, RecoverOnPickup = true, AnimationCalls = 0 }
    local S = F.Scheduler
    local function node(Class, Name, Parent) return instance(S, Class, Name, Parent) end
    F.World = node("Workspace", "Workspace")
    F.Drops = node("Folder", "Drops", F.World)
    F.Character = node("Model", "Character", F.World)
    F.Root = node("Part", "HumanoidRootPart", F.Character)
    F.Player = node("Player", "LocalPlayer")
    F.Player.Character = F.Character
    F.Backpack = node("Backpack", "Backpack", F.Player)
    F.Tool = node("Tool", "Lockpick", F.Character)
    F.Tool:SetAttribute("ID", "requested-item")
    F.LockHost = node("Model", "Lock", F.World)
    F.LockHost:SetAttribute("Locked", true)
    F.Lock = node("ProximityPrompt", "UnlockPrompt", F.LockHost)
    F.Lock:SetAttribute("HoldDuration_Old", F.Lock.HoldDuration)
    F.Toggles = { InfiniteItemsToggle = { Value = true }, InstantPrompts = { Value = true } }
    F.Options = { InfiniteItemsList = { Value = { Lockpicks = true } }, AutoInteractIgnoreList = { Value = {} } }
    F.Heartbeat, F.HoldBegan, F.Triggered = signal(S), signal(S), signal(S)
    S.Heartbeat = F.Heartbeat
    function F:Node(Class, Name, Parent) return node(Class, Name, Parent) end
    function F:Record(Kind, Prompt)
        table.insert(self.Events, { Kind = Kind, Prompt = Prompt, At = S.Now })
    end
    function F:MakeDrop(Settings)
        local Config = Settings or {}
        local Item = node(Config.Class or "Model", Config.Name or self.Tool.Name)
        local Drop = Item
        if Config.Wrapper then
            Drop = node(Config.Wrapper, Config.WrapperName or "ReplicatedDrop")
            Item.Parent = Drop
        end
        local ID = Config.ID
        if ID == nil then ID = self.Tool:GetAttribute("ID") end
        if ID == false then ID = nil end
        Item:SetAttribute("ID", ID)
        local Part, Pickup
        if Item:IsA("BasePart") then
            Part = Item
            Part.Position = vector(Config.Distance or 5)
        elseif not Config.NoPart then
            Part = node("Part", Config.PartName or "Handle", Item)
            Part.Position = vector(Config.Distance or 5)
            if Item:IsA("Model") and not Config.NoPrimary then Item.PrimaryPart = Part end
        end
        if not Config.NoPrompt then
            Pickup = node("ProximityPrompt", "ModulePrompt", Part or Item)
            Pickup.Enabled = Config.Enabled ~= false
        end
        Drop.Parent = self.Drops
        return Drop, Pickup, Part, Item
    end
    function F:Recover(NewTool, ID)
        local Returned = NewTool and node("Tool", self.Tool.Name) or self.Tool
        local ReturnedID = ID
        if ReturnedID == nil then ReturnedID = self.Tool:GetAttribute("ID") end
        if ReturnedID == false then ReturnedID = nil end
        Returned:SetAttribute("ID", ReturnedID)
        self.Returned = Returned
        Returned.Parent = self.Backpack
        if self.DropModel and self.DropModel ~= Returned then self.DropModel:Destroy() end
        return Returned
    end
    F.Raw = function(Prompt, ...)
        if F.RawHoldDuration ~= nil then Prompt.HoldDuration = F.RawHoldDuration end
        if Prompt == F.Lock then
            F.LockStarts += 1
            if F.LockDelay then S.Task.wait(F.LockDelay) end
            if F.LockThrows then error("native lock failed") end
            F.LockCalls += 1
            F:Record("lock", Prompt)
            -- This one-use inventory fixture deliberately consumes on a late replay.
            for _, Tool in ipairs({ F.Tool, F.Returned }) do
                if Tool and (Tool.Parent == F.Character or Tool.Parent == F.Backpack) then
                    F.Consumed += 1
                    Tool.Parent = nil
                    break
                end
            end
            if F.OnLock then F.OnLock(F) end
            F.Triggered:Fire(Prompt)
            return F.LockResult
        elseif Prompt.Name == "ModulePrompt" then
            F.PickupStarts += 1
            if F.PickupDelay then S.Task.wait(F.PickupDelay) end
            if F.PickupThrows then error("native pickup failed") end
            F.PickupCalls += 1
            F:Record("pickup", Prompt)
            if F.OnPickup then F.OnPickup(F)
            elseif F.RecoverOnPickup then F:Recover() end
        else
            F.OtherCalls += 1
            F:Record("other", Prompt)
            return "raw-result", nil, ...
        end
    end
    F.Remote = { FireServer = function(_, Tool)
        assert(Tool == F.Tool, "Drop requested for the wrong item")
        F.DropCalls += 1
        F:Record("drop", F.Lock)
        assert(F.Lock.HoldsEnded > 0 and not F.Lock.Holding, "Drop preceded native hold cancellation")
        assert(not F.Lock.Enabled, "Native prompt remained enabled during drop")
        assert(F.Drops.ChildAdded:Count() == 1, "Drop listener was installed after FireServer")
        if F.OnDrop then F.OnDrop(F) else
            F.Tool.Parent = nil
            F.DropModel, F.Pickup = F:MakeDrop()
        end
    end }
    F.Controller = Factory({
        Workspace = F.World, Player = F.Player, RunService = { Heartbeat = F.Heartbeat },
        Task = S.Task, Clock = function() return S.Now end, FirePrompt = F.Raw,
        RestorePrompt = function(Prompt) F.Functions.ApplyPromptHold(Prompt) end,
        Changed = function() F.Functions.RefreshInfinitePromptHolds() end,
        Enabled = function() return F.Toggles.InfiniteItemsToggle.Value end,
        IsCurrent = function() return F.Current end,
        GetDropRemote = function() return F.Remote end,
        Notify = function(Message) table.insert(F.Notifications, Message) end,
        Diagnostic = function(...) table.insert(F.Diagnostics, table.pack(...)) end,
    })
    F.Functions = { InfiniteItems = F.Controller, FirePrompt = F.Raw }
    F.Functions.HasItem = function(Name, Equipped)
        return F.Character:FindFirstChild(Name) or (not Equipped and F.Backpack:FindFirstChild(Name))
    end
    local Hooks, SelectionChanged, UnloadCallback = {}, nil, nil
    local Animation = { Stop = function() F.AnimationCalls += 1 end, Play = function() F.AnimationCalls += 1 end }
    F.Globals = { UseAnimation = Animation, UseAnimationBreak = Animation }
    F.Objects = { Prompts = { F.Lock } }
    local Env = setmetatable({
        Functions = F.Functions, Toggles = F.Toggles, Options = F.Options, Globals = F.Globals,
        Character = F.Character, LocalPlayer = F.Player, Drops = F.Drops, ItemNames = ItemNames, Objects = F.Objects,
        Connections = {}, FakePrompts = {}, task = S.Task, Floor = "Hotel",
        Services = { ProximityPromptService = { PromptButtonHoldBegan = F.HoldBegan, PromptTriggered = F.Triggered } },
        ToggleOn = function(Name) return F.Toggles[Name] and F.Toggles[Name].Value end,
        OnChange = function(Name, Fn) Hooks[Name] = Fn end,
        BindChange = function(_, Fn) SelectionChanged = Fn end,
        Library = {
            OnUnload = function(_, Fn) UnloadCallback = Fn end,
            Notify = function(_, Message) table.insert(F.Notifications, Message) end,
        },
    }, { __index = Base })
    F.Environment = Env
    local Text = Holds .. "\n" .. Dispatch .. "\n" .. Gate .. "\n" .. Trigger .. "\n" .. Manual .. "\n"
        .. Triggered .. "\n" .. Changes .. "\n" .. Unload
    setfenv(assert(loadstring(Text, "Doors/prompt-gates")), Env)()
    function F:Begin() return self.Controller:Begin(self.Tool, self.Lock) end
    function F:Settle() for _ = 1, 3 do S:Advance(0) end end
    function F:Advance(Delta) S:Advance(Delta); self:Settle() end
    function F:SetToggle(Name, Value)
        self.Toggles[Name].Value = Value
        if Hooks[Name] then Hooks[Name](Value) else self.Functions.RefreshInfinitePromptHolds() end
    end
    function F:Select(Value) self.Options.InfiniteItemsList.Value = Value; SelectionChanged() end
    function F:Unload() UnloadCallback() end
    function F:AssertIdle()
        assert(not self.Controller:IsBusy(), "Controller kept its busy state")
        assert(self.Controller.Replaying == nil, "Replay guard leaked after the sequence")
        assert(self.Drops.ChildAdded:Count() == 0, "Drop listener leaked")
        assert(self.Lock.Enabled, "Lock prompt enabled state was not restored")
        assert(self.Consumed == 0, "One-use item was consumed by an inventory replay")
    end
    function F:AssertReported(Reason)
        assert(#self.Notifications > 0 or #self.Diagnostics > 0, "No timeout report for " .. Reason)
    end
    function F:AssertDropReason(Reason)
        for _, Message in ipairs(self.Notifications) do
            if Message:find("Infinite Items: drop not confirmed (", 1, true) == 1
                and Message:find(Reason, 1, true) then return end
        end
        error("Missing drop timeout reason: " .. Reason)
    end
    F.Functions.RefreshInfinitePromptHolds()
    return F
end

check("one-use fixture detects a lock dispatched after inventory recovery", function()
    local F = fixture()
    F.Raw(F.Lock)
    assert(F.Consumed == 1 and F.Tool.Parent == nil)
end)

check("manual native hold is cancelled before a delayed drop", function()
    local F = fixture()
    F.Lock.Holding = true
    F.Scheduler:After(0.15, function() if F.Lock.Holding then F.Raw(F.Lock) end end)
    F.OnDrop = function()
        F.Scheduler:After(0.8, function()
            F.Tool.Parent = nil
            F.DropModel, F.Pickup = F:MakeDrop()
        end)
    end
    F.HoldBegan:Fire(F.Lock)
    F:Advance(0.4)
    assert(F.DropCalls == 1 and F.LockCalls == 0 and F.Consumed == 0)
    F:Advance(0.4)
    assert(F.LockCalls == 1 and F.PickupCalls == 0)
    F.LockHost:SetAttribute("Locked", false)
    F:Settle()
    F:AssertIdle()
end)

check("delayed parts, ModulePrompt and original tool departure all gate use", function()
    local F = fixture()
    F.OnDrop = function() F.DropModel = F:MakeDrop({ NoPart = true, NoPrompt = true }) end
    assert(F:Begin())
    F:Advance(0.6)
    local Part = F:Node("Part", "Handle", F.DropModel)
    Part.Position = vector(4)
    F:Advance(0.6)
    assert(F.LockCalls == 0, "A part without a pickup prompt confirmed the drop")
    F.Pickup = F:Node("ProximityPrompt", "ModulePrompt", Part)
    F:Advance(0.6)
    assert(F.LockCalls == 0, "Lock fired while original tool was still equipped")
    F.Tool.Parent = nil
    F:Settle()
    assert(F.LockCalls == 1 and math.abs(F.Events[#F.Events].At - 1.8) < 1e-9,
        "Use did not follow confirmed replication immediately")
    F.LockHost:SetAttribute("Locked", false)
    F:Settle()
    F:AssertIdle()
end)

check("synchronous ChildAdded chooses a new drop and has no fixed 0.35 delay", function()
    local F = fixture()
    local Existing, ExistingPickup = F:MakeDrop()
    assert(F:Begin())
    F:Settle()
    assert(F.LockCalls == 1 and F.Events[2].At == 0)
    F.LockHost:SetAttribute("Locked", false)
    F:Settle()
    assert(F.PickupCalls == 1 and F.Events[3].Prompt ~= ExistingPickup and Existing.Parent == F.Drops)
    F:AssertIdle()
end)

for _, Shape in ipairs({
    { Label = "Tool with inherited PrimaryPart", Class = "Tool" },
    { Label = "Tool with Handle and no PrimaryPart", Class = "Tool", NoPrimary = true },
    { Label = "Tool with another BasePart and no PrimaryPart", Class = "Tool", NoPrimary = true, PartName = "Grip" },
    { Label = "BasePart", Class = "Part" },
    { Label = "Model without PrimaryPart", Class = "Model", NoPrimary = true },
    { Label = "Folder wrapping a named Tool", Class = "Tool", Wrapper = "Folder" },
    { Label = "Model wrapping a named Tool", Class = "Tool", Wrapper = "Model" },
    { Label = "Folder wrapping a named Model", Class = "Model", Wrapper = "Folder" },
    { Label = "Folder wrapping a named BasePart", Class = "Part", Wrapper = "Folder" },
}) do
    check("matching drop supports " .. Shape.Label, function()
        local F = fixture()
        local Item
        F.OnDrop = function()
            F.Tool.Parent = nil
            local Part
            F.DropModel, F.Pickup, Part, Item = F:MakeDrop(Shape)
        end
        assert(F:Begin())
        if Shape.Class == "Tool" then
            assert(Item:IsA("Tool") and Item:IsA("BackpackItem") and Item:IsA("Model") and Item:IsA("PVInstance"),
                "Tool fixture lost its verified Model inheritance")
            assert((Item.PrimaryPart == nil) == (Shape.NoPrimary == true), "Tool PrimaryPart fixture was incorrect")
        end
        F:Settle()
        assert(F.LockCalls == 1 and F.PickupCalls == 0, "Usable " .. Shape.Label .. " did not confirm the drop")
        F.LockHost:SetAttribute("Locked", false)
        F:Settle()
        assert(F.PickupCalls == 1 and F.Events[#F.Events].Prompt == F.Pickup)
        F:AssertIdle()
    end)
end

check("a new drop renamed after ChildAdded is reconsidered on Heartbeat", function()
    local F = fixture()
    F.OnDrop = function()
        F.Tool.Parent = nil
        F.DropModel, F.Pickup = F:MakeDrop({ Name = "PendingReplication" })
    end
    assert(F:Begin())
    F:Advance(0.4)
    assert(F.LockCalls == 0 and F.Controller:IsBusy())
    F.DropModel.Name = F.Tool.Name
    F:Settle()
    assert(F.LockCalls == 1, "The initial name permanently excluded a new drop")
    F.LockHost:SetAttribute("Locked", false)
    F:Settle()
    F:AssertIdle()
end)

check("a new wrapper is reconsidered when its named Tool and Handle ID replicate later", function()
    local F = fixture()
    local Part
    F.OnDrop = function()
        F.DropModel = F:Node("Folder", "PendingDrop", F.Drops)
    end
    assert(F:Begin())
    F:Advance(0.4)
    local Item = F:Node("Tool", F.Tool.Name, F.DropModel)
    Part = F:Node("Part", "Handle", Item)
    Part.Position = vector(4)
    F.Pickup = F:Node("ProximityPrompt", "ModulePrompt", Part)
    F:Advance(0.4)
    assert(F.LockCalls == 0, "A replicated wrapper bypassed original inventory ownership")
    Part:SetAttribute("ID", F.Tool:GetAttribute("ID"))
    F.Tool.Parent = nil
    F:Settle()
    assert(F.LockCalls == 1, "Delayed nested Tool or Handle ID was never reconsidered")
    F.LockHost:SetAttribute("Locked", false)
    F:Settle()
    F:AssertIdle()
end)

check("a conflicting Handle ID can replicate into an exact ID before the drop deadline", function()
    local F = fixture()
    local Part
    F.OnDrop = function()
        F.DropModel, F.Pickup, Part = F:MakeDrop({ ID = false })
        Part:SetAttribute("ID", "pending-item")
    end
    assert(F:Begin())
    F:Advance(0.4)
    F.Tool.Parent = nil
    F:Settle()
    assert(F.LockCalls == 0, "The explicit pending Handle ID was treated as an absent ID")
    Part:SetAttribute("ID", F.Tool:GetAttribute("ID"))
    F:Settle()
    assert(F.LockCalls == 1, "A corrected Handle ID was never reconsidered on Heartbeat")
    F.LockHost:SetAttribute("Locked", false)
    F:Settle()
    F:AssertIdle()
end)

for _, Location in ipairs({ "root", "named Tool", "pickup", "handle" }) do
    check("exact ID on " .. Location .. " outranks a missing-ID drop and normalizes numeric IDs", function()
        local F = fixture()
        F.Tool:SetAttribute("ID", 742)
        local Other
        F.OnDrop = function()
            local Part, Item
            local Config = { ID = false }
            if Location == "named Tool" then Config.Class, Config.Wrapper = "Tool", "Folder" end
            F.DropModel, F.Pickup, Part, Item = F:MakeDrop(Config)
            local Owners = { root = F.DropModel, ["named Tool"] = Item, pickup = F.Pickup, handle = Part }
            Owners[Location]:SetAttribute("ID", "742")
            Other = F:MakeDrop({ ID = false })
            F.Tool.Parent = nil
        end
        assert(F:Begin())
        F:Settle()
        assert(F.LockCalls == 1, "A normalized exact ID was not preferred over a missing ID")
        F.LockHost:SetAttribute("Locked", false)
        F:Settle()
        assert(F.Events[#F.Events].Prompt == F.Pickup and Other.Parent == F.Drops,
            "Pickup selected the missing-ID candidate instead of the exact match")
        F:AssertIdle()
    end)
end

check("numeric dropped IDs also match an original string ID", function()
    local F = fixture()
    F.Tool:SetAttribute("ID", "742")
    F.OnDrop = function()
        F.DropModel, F.Pickup = F:MakeDrop({ ID = 742 })
        F.Tool.Parent = nil
    end
    assert(F:Begin())
    F:Settle()
    assert(F.LockCalls == 1, "Numeric drop ID did not match its string representation")
    F.LockHost:SetAttribute("Locked", false)
    F:Settle()
    F:AssertIdle()
end)

check("a unique new missing-ID drop waits until the original leaves Character and Backpack", function()
    local F = fixture()
    F.OnDrop = function() F.DropModel, F.Pickup = F:MakeDrop({ ID = false }) end
    assert(F:Begin())
    F:Advance(0.4)
    assert(F.LockCalls == 0, "Missing-ID drop authorized use while the original remained equipped")
    F.Tool.Parent = F.Backpack
    F:Advance(0.4)
    assert(F.LockCalls == 0, "Missing-ID drop authorized use while the original remained in Backpack")
    F.Tool.Parent = nil
    F:Settle()
    assert(F.LockCalls == 1, "Unique nearby missing-ID drop was rejected after original inventory departure")
    F.LockHost:SetAttribute("Locked", false)
    F:Settle()
    assert(F.PickupCalls == 1)
    F:AssertIdle()
end)

check("multiple new missing-ID drops remain ambiguous until only one remains", function()
    local F = fixture()
    local Other
    F.OnDrop = function()
        F.DropModel, F.Pickup = F:MakeDrop({ ID = false })
        Other = F:MakeDrop({ ID = false })
        F.Tool.Parent = nil
    end
    assert(F:Begin())
    F:Advance(0.4)
    assert(F.LockCalls == 0 and F.Controller:IsBusy(), "Ambiguous missing-ID drops authorized use")
    Other:Destroy()
    F:Settle()
    assert(F.LockCalls == 1, "The remaining unique missing-ID drop was not reconsidered")
    F.LockHost:SetAttribute("Locked", false)
    F:Settle()
    F:AssertIdle()
end)

for _, ID in ipairs({ false, "requested-item" }) do
    check("an old same-name drop cannot authorize use, ID=" .. tostring(ID), function()
        local F = fixture()
        local Existing, ExistingPickup = F:MakeDrop({ ID = ID })
        F.OnDrop = function() F.Tool.Parent = nil end
        assert(F:Begin())
        F:Advance(2.75)
        assert(F.Controller:IsBusy() and F.LockCalls == 0)
        F:Advance(0.25)
        assert(F.LockCalls == 0 and F.PickupCalls == 0 and Existing.Parent == F.Drops and ExistingPickup.Enabled,
            "An old drop was accepted without a new replicated drop")
        F:AssertReported("no new drop")
        F:AssertIdle()
    end)
end

check("wrong name, wrong ID, distant and disabled drops never dispatch a lock", function()
    local F = fixture()
    F.OnDrop = function()
        F:MakeDrop({ Name = "SkeletonKey" })
        F:MakeDrop({ ID = "someone-else" })
        F:MakeDrop({ Distance = 30.01 })
        F:MakeDrop({ Enabled = false })
        F.Tool.Parent = nil
    end
    F:Begin()
    F:Advance(3.1)
    assert(F.LockCalls == 0 and F.PickupCalls == 0 and #F.Notifications > 0)
    F:AssertIdle()
end)

for _, Location in ipairs({ "root", "pickup", "handle" }) do
    check("an explicit different ID on " .. Location .. " rejects an otherwise matching drop", function()
        local F = fixture()
        F.OnDrop = function()
            local Part
            F.DropModel, F.Pickup, Part = F:MakeDrop()
            local Owners = { root = F.DropModel, pickup = F.Pickup, handle = Part }
            Owners[Location]:SetAttribute("ID", "someone-else")
            F.Tool.Parent = nil
        end
        assert(F:Begin())
        F:Advance(3)
        assert(F.LockCalls == 0 and F.PickupCalls == 0, "An explicit " .. Location .. " ID mismatch authorized use")
        F:AssertReported("ID mismatch on " .. Location)
        F:AssertIdle()
    end)
end

for _, Location in ipairs({ "Handle", "inner Folder", "outer wrapper" }) do
    check("a unique deeply nested Tool completes recovery with its prompt on " .. Location, function()
        local F = fixture()
        F.OnDrop = function()
            F.DropModel = F:Node("Folder", "ReplicatedDrop")
            local Contents = F:Node("Folder", "Contents", F.DropModel)
            local Item = F:Node("Tool", F.Tool.Name, Contents)
            Item:SetAttribute("ID", F.Tool:GetAttribute("ID"))
            local Part = F:Node("Part", "Handle", Item)
            Part.Position = vector(4)
            local Parents = { Handle = Part, ["inner Folder"] = Contents, ["outer wrapper"] = F.DropModel }
            F.Pickup = F:Node("ProximityPrompt", "ModulePrompt", Parents[Location])
            F.Tool.Parent = nil
            F.DropModel.Parent = F.Drops
        end
        assert(F:Begin())
        F:Settle()
        assert(F.LockCalls == 1 and F.PickupCalls == 0 and not F.Pickup.Enabled,
            "A unique nested item or its direct ancestor prompt was rejected")
        F.LockHost:SetAttribute("Locked", false)
        F:Settle()
        assert(F.PickupCalls == 1 and F.Events[#F.Events].Prompt == F.Pickup and F.Tool.Parent == F.Backpack)
        F:AssertIdle()
        F:Advance(10)
        assert(F.LockCalls == 1 and F.PickupCalls == 1, "Nested-wrapper recovery restarted the sequence")
    end)
end

for _, Invalid in ipairs({ "same-name Folder", "partial Tool name" }) do
    check("a wrapper cannot match " .. Invalid, function()
        local F = fixture()
        F.OnDrop = function()
            F.DropModel = F:Node("Folder", "ReplicatedDrop", F.Drops)
            local Class = Invalid == "same-name Folder" and "Folder" or "Tool"
            local Name = F.Tool.Name .. (Invalid == "partial Tool name" and "Clone" or "")
            local Item = F:Node(Class, Name, F.DropModel)
            Item:SetAttribute("ID", F.Tool:GetAttribute("ID"))
            local Part = F:Node("Part", "Handle", Item)
            Part.Position = vector(4)
            F.Pickup = F:Node("ProximityPrompt", "ModulePrompt", Part)
            F.Tool.Parent = nil
        end
        assert(F:Begin())
        F:Advance(3)
        assert(F.LockCalls == 0 and F.PickupCalls == 0, "An invalid nested name authorized lock use")
        F:AssertReported(Invalid)
        F:AssertIdle()
    end)
end

for _, ID in ipairs({ false, "requested-item" }) do
    check("sibling same-name Tools within one new wrapper remain ambiguous, ID=" .. tostring(ID), function()
        local F = fixture()
        local OtherPickup
        F.OnDrop = function()
            F.DropModel, F.Pickup = F:MakeDrop({ Class = "Tool", Wrapper = "Folder", ID = ID })
            local Other = F:Node("Tool", F.Tool.Name, F.DropModel)
            if ID ~= false then Other:SetAttribute("ID", ID) end
            local Part = F:Node("Part", "Handle", Other)
            Part.Position = vector(4)
            OtherPickup = F:Node("ProximityPrompt", "ModulePrompt", Part)
            F.Tool.Parent = nil
        end
        assert(F:Begin())
        F:Advance(0.5)
        assert(F.Controller:IsBusy() and F.LockStarts == 0 and F.Pickup.Enabled and OtherPickup.Enabled,
            "A wrapper with multiple plausible named items authorized lock use")
        F:Advance(2.5)
        assert(F.LockStarts == 0 and F.PickupCalls == 0 and F.DropModel.Parent == F.Drops)
        F:AssertReported("ambiguous sibling items")
        F:AssertIdle()
    end)
end

check("a named item without a prompt cannot borrow a different-name sibling Tool's pickup", function()
    local F = fixture()
    local OtherPickup
    F.OnDrop = function()
        F.DropModel = F:MakeDrop({ Class = "Tool", Wrapper = "Folder", NoPrompt = true })
        local Other = F:Node("Tool", "SkeletonKey", F.DropModel)
        local Part = F:Node("Part", "Handle", Other)
        Part.Position = vector(4)
        OtherPickup = F:Node("ProximityPrompt", "ModulePrompt", Part)
        F.Tool.Parent = nil
    end
    assert(F:Begin())
    F:Advance(0.5)
    assert(F.Controller:IsBusy() and F.LockStarts == 0 and OtherPickup.Enabled,
        "A different-name sibling's descendant prompt confirmed the requested item")
    F:Advance(2.5)
    assert(F.LockStarts == 0 and F.PickupCalls == 0 and OtherPickup.Enabled and F.DropModel.Parent == F.Drops)
    F:AssertDropReason("waiting for the pickup prompt")
    F:AssertIdle()
end)

check("conflicting same-name matched drops remain ambiguous until only one remains", function()
    local F = fixture()
    local Other
    F.OnDrop = function()
        F.DropModel, F.Pickup = F:MakeDrop()
        Other = F:MakeDrop()
        F.Tool.Parent = nil
    end
    F:Begin()
    F:Advance(0.5)
    assert(F.LockCalls == 0 and F.Controller:IsBusy())
    Other:Destroy()
    F:Settle()
    assert(F.LockCalls == 1)
    F.LockHost:SetAttribute("Locked", false)
    F:Settle()
    F:AssertIdle()
end)

check("an unequipped original tool in Backpack is still owned and cannot confirm a drop", function()
    local F = fixture()
    F.OnDrop = function()
        F.DropModel, F.Pickup = F:MakeDrop()
        F.Tool.Parent = F.Backpack
    end
    F:Begin()
    F:Advance(0.5)
    assert(F.LockCalls == 0 and F.Controller:IsBusy())
    F.Tool.Parent = nil
    F:Settle()
    assert(F.LockCalls == 1 and F.Consumed == 0)
    F.LockHost:SetAttribute("Locked", false)
    F:Settle()
    F:AssertIdle()
end)

check("a disabled pickup becomes usable only after replication enables it", function()
    local F = fixture()
    F.OnDrop = function()
        F.Tool.Parent = nil
        F.DropModel, F.Pickup = F:MakeDrop({ Enabled = false })
    end
    F:Begin()
    F:Advance(0.6)
    assert(F.LockCalls == 0)
    F.Pickup.Enabled = true
    F:Settle()
    assert(F.LockCalls == 1)
    F.LockHost:SetAttribute("Opened", true)
    F:Settle()
    F:AssertIdle()
end)

check("inventory recovery before a deferred lock worker runs prevents consumption", function()
    local F = fixture()
    F:Begin()
    -- Keep the replicated dropped model present to isolate inventory revalidation.
    F.Tool.Parent = F.Backpack
    F:Settle()
    assert(F.LockStarts == 0 and F.Consumed == 0,
        "Deferred lock dispatched after inventory recovery; consumed=" .. F.Consumed)
    F:Advance(10)
    F:AssertIdle()
end)

check("a dropped model removed before deferred dispatch cannot authorize lock use", function()
    local F = fixture()
    F:Begin()
    F.DropModel:Destroy()
    F:Settle()
    assert(F.LockStarts == 0, "Deferred lock dispatched after its confirmed drop disappeared")
    F:Advance(7)
    F:AssertIdle()
end)

check("the original Tool can be reparented directly into Drops and recovered as the same instance", function()
    local F = fixture()
    local Part = F:Node("Part", "Handle", F.Tool)
    Part.Position = vector(4)
    local Pickup = F:Node("ProximityPrompt", "ModulePrompt", Part)
    F.OnDrop = function()
        F.DropModel, F.Pickup = F.Tool, Pickup
        F.Tool.Parent = F.Drops
    end
    assert(F:Begin())
    F:Settle()
    assert(F.Tool.Parent == F.Drops and F.LockCalls == 1 and F.PickupCalls == 0,
        "Direct Tool reparenting never confirmed a usable drop")
    F.LockHost:SetAttribute("Locked", false)
    F:Settle()
    assert(F.Returned == F.Tool and F.Tool.Parent == F.Backpack and F.PickupCalls == 1,
        "Recovery failed to preserve the directly dropped Tool instance")
    F:Advance(10)
    assert(F.LockCalls == 1 and F.PickupCalls == 1)
    F:AssertIdle()
end)

check("a new missing-ID recovery Tool before deferred lock dispatch prevents consumption", function()
    local F = fixture()
    assert(F:Begin())
    F.Returned = F:Node("Tool", F.Tool.Name, F.Backpack)
    assert(F.Returned:GetAttribute("ID") == nil and F.DropModel.Parent == F.Drops)
    F:Settle()
    assert(F.LockStarts == 0 and F.Consumed == 0, "Deferred lock consumed a returned missing-ID Tool")
    F:Advance(10)
    F:AssertIdle()
end)

for _, Competitor in ipairs({ "second missing-ID candidate", "exact-ID competitor" }) do
    check(Competitor .. " before deferred dispatch prevents use of the selected drop", function()
        local F = fixture()
        F.OnDrop = function()
            F.DropModel, F.Pickup = F:MakeDrop({ ID = false })
            F.Tool.Parent = nil
        end
        assert(F:Begin())
        assert(F.LockStarts == 0 and not F.Pickup.Enabled,
            "Initial missing-ID drop was not selected before the deferred race")
        local ID = Competitor == "exact-ID competitor" and F.Tool:GetAttribute("ID") or false
        local Other, OtherPickup = F:MakeDrop({ ID = ID })
        F:Settle()
        assert(F.LockStarts == 0 and F.Consumed == 0,
            "Deferred worker used a stale selection after " .. Competitor .. " appeared")
        F:Advance(7)
        assert(F.LockStarts == 0 and Other.Parent == F.Drops and OtherPickup.Enabled)
        for _, Event in ipairs(F.Events) do
            assert(Event.Kind ~= "pickup" or Event.Prompt ~= OtherPickup, "Recovery picked an unconfirmed competitor")
        end
        F:AssertIdle()
    end)
end

check("replacing a wrapper's inner item before deferred dispatch cannot authorize lock use", function()
    local F = fixture()
    local Item
    F.RecoverOnPickup = false
    F.OnDrop = function()
        local Part
        F.DropModel, F.Pickup, Part, Item = F:MakeDrop({ Class = "Tool", Wrapper = "Folder", NoPrompt = true })
        F.Pickup = F:Node("ProximityPrompt", "ModulePrompt", F.DropModel)
        F.Tool.Parent = nil
    end
    assert(F:Begin())
    local Wrapper, Pickup = F.DropModel, F.Pickup
    assert(F.LockStarts == 0 and not Pickup.Enabled, "The original inner item was never selected before replacement")
    Item:Destroy()
    local Replacement = F:Node("Tool", F.Tool.Name, Wrapper)
    Replacement:SetAttribute("ID", F.Tool:GetAttribute("ID"))
    local Part = F:Node("Part", "Handle", Replacement)
    Part.Position = vector(4)
    assert(Wrapper.Parent == F.Drops and Pickup.Parent == Wrapper and Replacement ~= Item,
        "Replacement changed the wrapper or its direct pickup prompt")
    F:Settle()
    assert(F.LockStarts == 0 and F.Consumed == 0, "The stable wrapper and prompt concealed a replaced inner item")
    F:Advance(3.1)
    assert(F.LockStarts == 0 and Wrapper.Parent == F.Drops and Pickup.Parent == Wrapper)
    F:AssertIdle()
end)

for _, Invalid in ipairs({ "removed pickup", "renamed pickup", "removed Handle", "distant drop", "changed ID" }) do
    check("a " .. Invalid .. " before deferred dispatch cannot authorize lock use", function()
        local F = fixture()
        assert(F:Begin())
        if Invalid == "removed pickup" then F.Pickup:Destroy()
        elseif Invalid == "renamed pickup" then F.Pickup.Name = "PendingPrompt"
        elseif Invalid == "removed Handle" then
            local Part = F.DropModel.PrimaryPart
            F.DropModel.PrimaryPart = nil
            Part:Destroy()
        elseif Invalid == "distant drop" then F.DropModel.PrimaryPart.Position = vector(30.01)
        else F.DropModel:SetAttribute("ID", "someone-else") end
        F:Settle()
        assert(F.LockStarts == 0 and F.Consumed == 0, "Deferred worker used a " .. Invalid)
        F:Advance(7)
        assert(F.LockStarts == 0)
        F:AssertIdle()
    end)
end

for _, Case in ipairs({
    { Label = "no new drop", Reason = "no new drop replicated" },
    { Label = "original still owned", Owned = true, Drop = {},
        Reason = "item is still in inventory; drop was not accepted" },
    { Label = "missing physical part", Drop = { NoPart = true, NoPrompt = true },
        Reason = "waiting for a physical part" },
    { Label = "missing ModulePrompt", Drop = { NoPrompt = true }, Reason = "waiting for the pickup prompt" },
    { Label = "explicit ID mismatch", Drop = { ID = "someone-else" },
        Reason = "drop ID conflicts with the requested item" },
    { Label = "ambiguous new drops", Drop = { ID = false }, Ambiguous = true,
        Reason = "multiple matching new drops" },
    { Label = "disabled pickup", Drop = { Enabled = false }, Reason = "pickup prompt is disabled" },
}) do
    check("drop timeout reports " .. Case.Label .. " at the three-second bound", function()
        local F = fixture()
        F.OnDrop = function()
            if Case.Drop then F.DropModel, F.Pickup = F:MakeDrop(Case.Drop) end
            if Case.Ambiguous then F:MakeDrop(Case.Drop) end
            if not Case.Owned then F.Tool.Parent = nil end
        end
        assert(F:Begin())
        F:Advance(2.75)
        assert(F.Controller:IsBusy() and F.LockStarts == 0 and #F.Notifications == 0,
            "Drop confirmation ended before its three-second deadline")
        F:Advance(0.25)
        assert(F.LockStarts == 0 and F.PickupCalls == 0)
        F:AssertDropReason(Case.Reason)
        F:AssertIdle()
        F:Advance(20)
        assert(F.LockStarts == 0 and F.PickupCalls == 0, "Timed-out confirmation restarted later")
    end)
end

for _, Confirmation in ipairs({ "Locked", "Opened", "destroyed prompt" }) do
    check("pickup waits for server confirmation: " .. Confirmation, function()
        local F = fixture()
        F:Begin()
        F:Settle()
        assert(F.LockCalls == 1 and F.PickupCalls == 0 and not F.Pickup.Enabled)
        assert(F.Tool.Parent == nil and F.DropModel.Parent == F.Drops)
        F:Advance(0.5)
        assert(F.PickupCalls == 0, "Pickup used elapsed time as unlock confirmation")
        if Confirmation == "Locked" then F.LockHost:SetAttribute("Locked", false)
        elseif Confirmation == "Opened" then F.LockHost:SetAttribute("Opened", true)
        else F.Lock:Destroy() end
        F:Settle()
        assert(F.PickupCalls == 1 and F.Tool.Parent == F.Backpack)
        F:Advance(10)
        assert(F.LockCalls == 1, "Lock was replayed after recovery")
        F:AssertIdle()
    end)
end

check("false native return without server unlock recovers once without consuming the item", function()
    local F = fixture()
    F.LockResult = false
    F:Begin()
    F:Settle()
    F:Advance(2.9)
    assert(F.LockCalls == 1 and F.PickupCalls == 0)
    F:Advance(0.2)
    assert(F.LockHost:GetAttribute("Locked") == true and F.PickupCalls == 1 and #F.Notifications > 0)
    F:Advance(20)
    assert(F.LockCalls == 1 and F.PickupCalls == 1)
    F:AssertIdle()
end)

check("delayed inventory recovery keeps the sequence busy without repeating either dispatch", function()
    local F = fixture()
    F.OnLock = function() F.LockHost:SetAttribute("Opened", true) end
    F.OnPickup = function() F.Scheduler:After(0.8, function() F:Recover(true) end) end
    F:Begin()
    F:Settle()
    assert(F.Controller:IsBusy() and F.PickupCalls == 1)
    F:Advance(0.5)
    assert(F.Controller:IsBusy() and F.LockCalls == 1 and F.PickupCalls == 1)
    F:Advance(0.31)
    assert(F.Returned ~= F.Tool and F.Returned.Parent == F.Backpack)
    F:AssertIdle()
end)

for _, Clone in ipairs({ false, true }) do
    check("recovery accepts a missing-ID " .. (Clone and "new same-name Tool" or "original Tool instance"), function()
        local F = fixture()
        local Existing = F:Node("Tool", F.Tool.Name, F.Backpack)
        F.OnLock = function() F.LockHost:SetAttribute("Locked", false) end
        F.OnPickup = function() F:Recover(Clone, false) end
        assert(F:Begin())
        F:Settle()
        assert(F.Returned ~= Existing and (F.Returned ~= F.Tool) == Clone)
        assert(F.Returned.Parent == F.Backpack and F.Returned:GetAttribute("ID") == nil,
            "Recovery fixture did not return a missing-ID Tool")
        assert(F.LockCalls == 1 and F.PickupCalls == 1)
        F:AssertIdle()
        F:Advance(10)
        assert(F.LockCalls == 1 and F.PickupCalls == 1, "Recovered item caused another dispatch")
    end)
end

check("missing pickup prompt times out and late replication cannot restart the sequence", function()
    local F = fixture()
    F.OnDrop = function()
        F.Tool.Parent = nil
        F.DropModel = F:MakeDrop({ NoPrompt = true })
    end
    F:Begin()
    F:Advance(3.1)
    F.Pickup = F:Node("ProximityPrompt", "ModulePrompt", F.DropModel)
    F:Advance(20)
    assert(F.LockCalls == 0 and F.PickupCalls == 0)
    F:AssertIdle()
end)

check("existing identical tools and a returned wrong ID do not count as recovery", function()
    local F = fixture()
    local Existing = F:Node("Tool", F.Tool.Name, F.Backpack)
    Existing:SetAttribute("ID", F.Tool:GetAttribute("ID"))
    F.OnLock = function() F.LockHost:SetAttribute("Locked", false) end
    F.RecoverOnPickup = false
    F:Begin()
    F:Settle()
    assert(F.Controller:IsBusy() and F.PickupCalls == 1)
    local Wrong = F:Node("Tool", F.Tool.Name, F.Backpack)
    Wrong:SetAttribute("ID", "wrong-item")
    F:Advance(0.4)
    assert(F.Controller:IsBusy(), "An unrelated inventory tool completed recovery")
    F:Recover(true)
    F:Settle()
    F:AssertIdle()
end)

check("missing pickup confirmation releases busy at the bounded recovery timeout", function()
    local F = fixture()
    F.OnLock = function() F.LockHost:SetAttribute("Locked", false) end
    F.RecoverOnPickup = false
    F:Begin()
    F:Settle()
    F:Advance(3.1)
    assert(F.LockCalls == 1 and F.PickupCalls == 1 and F.Pickup.Enabled and #F.Notifications > 0)
    F:Advance(20)
    assert(F.LockCalls == 1 and F.PickupCalls == 1)
    F:AssertIdle()
end)

for _, Failure in ipairs({ "drop", "lock", "pickup" }) do
    check("throwing native/remote " .. Failure .. " releases busy and restores prompts", function()
        local F = fixture()
        if Failure == "drop" then F.OnDrop = function() error("drop failed") end
        elseif Failure == "lock" then F.LockThrows = true
        else
            F.PickupThrows = true
            F.OnLock = function() F.LockHost:SetAttribute("Locked", false) end
        end
        F:Begin()
        F:Settle()
        F:Advance(7)
        assert(F.LockCalls <= 1 and F.PickupCalls <= 1 and #F.Notifications > 0)
        if F.Pickup then assert(F.Pickup.Enabled, "Pickup prompt was not restored after failure") end
        F:AssertIdle()
        if Failure == "drop" then
            F.OnDrop = nil
            F.OnLock = function() F.LockHost:SetAttribute("Opened", true) end
            assert(F:Begin(), "Failed preparation left the controller unusable")
            F:Settle()
            F:AssertIdle()
        end
    end)
end

for _, Kind in ipairs({ "lock", "pickup" }) do
    check("a blocked native " .. Kind .. " call times out and cannot complete later", function()
        local F = fixture()
        if Kind == "lock" then F.LockDelay = 60
        else
            F.PickupDelay = 60
            F.OnLock = function() F.LockHost:SetAttribute("Locked", false) end
        end
        F:Begin()
        F:Settle()
        assert(F.Controller:IsBusy())
        F:Advance(3.1)
        F:AssertIdle()
        assert(F.Scheduler.CancelCount > 0, "Suspended native worker was not cancelled")
        F:Advance(100)
        assert(F.Consumed == 0 and (Kind ~= "lock" or F.LockCalls == 0))
        assert(F.Scheduler:Pending() == 0, "A native worker survived its timeout")
    end)
end

check("native zero-hold rewrites restore the selected guard after success or failure", function()
    for _, Throws in ipairs({ false, true }) do
        local F = fixture()
        F.RawHoldDuration = 0
        F.LockThrows = Throws
        F:Begin()
        F:Settle()
        assert(F.Lock.HoldDuration == 0.15, "Native hold rewrite leaked after lock dispatch")
        if not Throws then F.LockHost:SetAttribute("Locked", false) end
        F:Settle()
        assert(F.Lock.HoldDuration == 0.15 and F.Pickup.HoldDuration == 0.8)
        F:AssertIdle()
    end
end)

check("cancelling a blocked zero-hold worker restores current settings and unload originals", function()
    local F = fixture()
    F.RawHoldDuration, F.LockDelay = 0, 60
    F:Begin()
    F:Settle()
    assert(F.Lock.HoldDuration == 0)
    F:SetToggle("InstantPrompts", false)
    F:SetToggle("InfiniteItemsToggle", false)
    F:Settle()
    assert(F.Lock.HoldDuration == 0.8, "Cancellation restored stale Instant Prompts settings")
    F:AssertIdle()
    F:Unload()
    F:Advance(100)
    assert(F.Lock.HoldDuration == 0.8 and F.LockCalls == 0 and F.Consumed == 0)
end)

for _, Stop in ipairs({ "toggle", "selection", "unload" }) do
    for _, Phase in ipairs({ "dropping", "using", "blocked use", "recovering" }) do
        check(Stop .. " during " .. Phase .. " cancels use and prevents delayed replay", function()
            local F = fixture()
            if Phase == "dropping" then
                F.OnDrop = function()
                    F.Scheduler:After(0.5, function()
                        F.Tool.Parent = nil
                        F.DropModel, F.Pickup = F:MakeDrop()
                    end)
                end
            elseif Phase == "blocked use" then F.LockDelay = 60
            elseif Phase == "recovering" then
                F.RecoverOnPickup = false
                F.OnLock = function() F.LockHost:SetAttribute("Locked", false) end
            end
            F:Begin()
            F:Settle()
            local Calls = F.LockCalls
            if Stop == "toggle" then F:SetToggle("InfiniteItemsToggle", false)
            elseif Stop == "selection" then F:Select({})
            else F:Unload() end
            F:Settle()
            if Phase == "dropping" and Stop ~= "unload" then
                assert(F.Controller:IsBusy() and F.Lock.HoldDuration >= 0.15,
                    "Cancelled delayed drop lost its recovery/hold guard")
                F:Advance(0.6)
                assert(F.PickupCalls == 1, "Cancelled delayed drop was not recovered")
            end
            if Phase == "recovering" and Stop ~= "unload" then F:Advance(3.1) end
            F:AssertIdle()
            if F.Pickup then assert(F.Pickup.Enabled, "Cancellation left pickup disabled") end
            F:Advance(100)
            assert(F.LockCalls == Calls and F.Consumed == 0, "A cancelled lock worker dispatched later")
            if Stop == "unload" then assert(F.Heartbeat:Count() == 0, "Heartbeat survived unload") end
        end)
    end
end

check("disabled toggle and empty selection keep locks/pickups gated during recovery", function()
    local F = fixture()
    F.RecoverOnPickup = false
    F:Begin()
    F:Settle()
    F:SetToggle("InfiniteItemsToggle", false)
    F:Settle()
    F:Select({})
    assert(F.Controller:IsBusy() and F.Lock.HoldDuration == 0.15)
    F:Node("Tool", "Lockpick", F.Character)
    for _, Route in ipairs({ "FirePrompt", "ForceFirePrompt", "TriggerPrompt" }) do
        F.Functions[Route](F.Lock)
        F.Functions[Route](F.Pickup)
    end
    F.HoldBegan:Fire(F.Lock)
    F.HoldBegan:Fire(F.Pickup)
    F:Settle()
    assert(F.LockCalls == 1 and F.PickupCalls == 1, "Disabled feature bypassed an active sequence")
    F:Recover()
    F:Settle()
    assert(F.Lock.HoldDuration == 0, "Finished recovery retained the temporary hold guard")
    F:AssertIdle()
end)

check("repeated disable/selection changes preserve an already pending pickup worker", function()
    local F = fixture()
    F.PickupDelay = 0.6
    F.OnLock = function() F.LockHost:SetAttribute("Locked", false) end
    F:Begin()
    F:Settle()
    assert(F.PickupStarts == 1 and F.PickupCalls == 0)
    local Cancelled = F.Scheduler.CancelCount
    F:SetToggle("InfiniteItemsToggle", false)
    F:Select({})
    F.Controller:Cancel(true)
    assert(F.Scheduler.CancelCount == Cancelled and F.Lock.HoldDuration == 0.15)
    F:Advance(0.61)
    assert(F.PickupStarts == 1 and F.PickupCalls == 1 and F.LockCalls == 1)
    F:AssertIdle()
end)

for _, Invalid in ipairs({ "session", "character", "root", "humanoid" }) do
    check("stale " .. Invalid .. " cancels without dispatching into a replacement context", function()
        local F = fixture()
        F.OnDrop = function() end
        F:Begin()
        if Invalid == "session" then F.Current = false
        elseif Invalid == "character" then F.Player.Character = nil
        elseif Invalid == "humanoid" then F:Node("Humanoid", "Humanoid", F.Character).Health = 0
        else F.Root.Parent = nil end
        F:Settle()
        F.Tool.Parent = nil
        F.DropModel, F.Pickup = F:MakeDrop()
        F:Advance(10)
        assert(F.LockCalls == 0 and F.PickupCalls == 0)
        F:AssertIdle()
    end)
end

check("replay guard is per prompt and automation cannot pick up during lock use", function()
    local F = fixture()
    local OtherLock = F:Node("ProximityPrompt", "UnlockPrompt", F.LockHost)
    local Ordinary = F:Node("ProximityPrompt", "ActivateEventPrompt", F:Node("Part", "Lever", F.World))
    F.OnLock = function()
        assert(F.Controller:IsReplaying(F.Lock) and not F.Controller:IsReplaying(OtherLock))
        assert(not F.Functions.TryInfinitePrompt(F.Lock, true), "Native lock hold was intercepted recursively")
        assert(F.Functions.TryInfinitePrompt(F.Lock), "Automation replayed the same active lock")
        assert(F.Functions.TryInfinitePrompt(OtherLock), "A second lock bypassed the per-instance guard")
        assert(not F.Functions.TryInfinitePrompt(Ordinary))
        F.Functions.FirePrompt(F.Pickup)
        F.Functions.ForceFirePrompt(F.Pickup)
        assert(F.PickupCalls == 0, "Scripted pickup bypassed the active sequence")
    end
    F:Begin()
    F:Settle()
    F.Functions.TriggerPrompt(F.Pickup)
    assert(F.PickupCalls == 0 and F.LockCalls == 1)
    F.LockHost:SetAttribute("Locked", false)
    F:Settle()
    F:AssertIdle()
end)

for _, Route in ipairs({ "FirePrompt", "ForceFirePrompt", "TriggerPrompt" }) do
    check("scripted/auto " .. Route .. " uses the controller before native dispatch", function()
        local F = fixture()
        F.OnDrop = function() end
        F.Functions[Route](F.Lock)
        F:Settle()
        assert(F.DropCalls == 1 and F.LockCalls == 0 and F.Controller:IsBusy())
        F.Tool.Parent = nil
        F.DropModel, F.Pickup = F:MakeDrop()
        F:Settle()
        assert(F.LockCalls == 1 and F.Consumed == 0)
        F.LockHost:SetAttribute("Locked", false)
        F:Settle()
        F:AssertIdle()
    end)
end

check("failed preparation never falls through to ordinary one-use consumption", function()
    local F = fixture()
    F.Remote = nil
    F.Functions.FirePrompt(F.Lock)
    F:Settle()
    assert(F.DropCalls == 0 and F.LockCalls == 0 and #F.Notifications > 0)
    F:AssertIdle()
end)

check("visible menu during controller initialization cannot consume a selected item", function()
    local F = fixture()
    local Controller = F.Functions.InfiniteItems
    F.Functions.InfiniteItems = nil
    F.Environment.Character = nil -- Game character setup may still be queued.
    F.Functions.FirePrompt(F.Lock)
    F.HoldBegan:Fire(F.Lock)
    assert(F.LockCalls == 0 and F.Consumed == 0 and #F.Notifications > 0)
    local GateOffset = assert(Main:find("Functions.TryInfinitePrompt = function(", 1, true))
    assert(GateOffset < assert(Main:find("Functions.InfiniteItems = Abysall.RunModule", 1, true)))
    F.Functions.InfiniteItems = Controller
    F:Unload()
end)

check("unselected locks and ordinary prompts retain native dispatch and return values", function()
    local F = fixture()
    F:Select({ Lockpicks = false })
    F.Functions.FirePrompt(F.Lock)
    assert(F.DropCalls == 0 and F.LockCalls == 1 and F.Consumed == 1)
    local Prompt = F:Node("ProximityPrompt", "ActivateEventPrompt", F:Node("Part", "Lever", F.World))
    local Result = table.pack(F.Functions.ForceFirePrompt(Prompt, "argument", nil, "tail"))
    assert(Result.n == 5 and Result[1] == "raw-result" and Result[2] == nil
        and Result[3] == "argument" and Result[4] == nil and Result[5] == "tail")
    assert(F.OtherCalls == 1 and not F.Controller:IsBusy())
end)

check("manual take-over is the first executable line and normal animation remains", function()
    local Body = Manual:sub(assert(Manual:find("function(Object)", 1, true)) + #"function(Object)")
    Body = Body:gsub("%-%-[^\n]*", "")
    assert(Body:match("^%s*if Functions%.TryInfinitePrompt and Functions%.TryInfinitePrompt%(Object, true%) then return end"),
        "Manual take-over must precede every other prompt/item check")
    local F = fixture()
    local Calls = 0
    F.Functions.TryInfinitePrompt = function() Calls += 1; return true end
    F.HoldBegan:Fire(setmetatable({}, { __index = function() error("Read prompt before take-over") end }))
    assert(Calls == 1 and F.AnimationCalls == 0)
    F.Functions.TryInfinitePrompt = function() return false end
    F.HoldBegan:Fire(F.Lock)
    assert(F.AnimationCalls > 0, "Manual animation callback was removed")
end)

check("Instant Prompts hold guard applies only to selected possible locks", function()
    local F = fixture()
    local Ordinary = F:Node("ProximityPrompt", "ActivateEventPrompt", F:Node("Part", "Lever", F.World))
    local Pickup = F:Node("ProximityPrompt", "ModulePrompt", F.LockHost)
    local Fake = F:Node("ProximityPrompt", "UnlockPrompt", F.LockHost)
    Fake:SetAttribute("FakePrompt", true)
    assert(F.Functions.IsInfiniteItemPrompt(F.Lock))
    assert(not F.Functions.IsInfiniteItemPrompt(Ordinary) and not F.Functions.IsInfiniteItemPrompt(Pickup)
        and not F.Functions.IsInfiniteItemPrompt(Fake))
    for _, Selected in ipairs({ true, false }) do
        for _, Enabled in ipairs({ true, false }) do
            for _, Instant in ipairs({ true, false }) do
                for _, Original in ipairs({ 0, 0.08, 0.8 }) do
                    F.Options.InfiniteItemsList.Value = { Lockpicks = Selected }
                    F.Toggles.InfiniteItemsToggle.Value = Enabled
                    F.Toggles.InstantPrompts.Value = Instant
                    for _, Prompt in ipairs({ F.Lock, Ordinary, Pickup }) do
                        Prompt:SetAttribute("HoldDuration_Old", Original)
                        F.Functions.ApplyPromptHold(Prompt)
                        local Expected = Instant and 0 or Original
                        if Prompt == F.Lock and Selected and Enabled then Expected = math.max(Expected, 0.15) end
                        assert(Prompt.HoldDuration == Expected, "Incorrect hold for " .. Prompt.Name)
                        assert(Prompt:GetAttribute("HoldDuration_Old") == Original, "Original hold was overwritten")
                    end
                end
            end
        end
    end
    for _, Name in ipairs({ "RiftPrompt", "StarRiftPrompt" }) do
        local Rift = F:Node("ProximityPrompt", Name, F.LockHost)
        Rift:SetAttribute("HoldDuration_Old", 0.8)
        Rift.HoldDuration = 0.7
        F.Functions.ApplyPromptHold(Rift)
        assert(Rift.HoldDuration == 0.7, "Rift hold was changed")
    end
end)

check("selection/toggle refresh and unload restore saved prompt holds", function()
    local F = fixture()
    local Ordinary = F:Node("ProximityPrompt", "ActivateEventPrompt", F:Node("Part", "Lever", F.World))
    Ordinary:SetAttribute("HoldDuration_Old", 0)
    table.insert(F.Objects.Prompts, Ordinary)
    F.Functions.RefreshInfinitePromptHolds()
    assert(F.Lock.HoldDuration == 0.15 and Ordinary.HoldDuration == 0)
    F:Select({ Lockpicks = false })
    assert(F.Lock.HoldDuration == 0)
    F:Select({ Lockpicks = true })
    assert(F.Lock.HoldDuration == 0.15)
    F:SetToggle("InfiniteItemsToggle", false)
    assert(F.Lock.HoldDuration == 0)
    F:SetToggle("InstantPrompts", false)
    assert(F.Lock.HoldDuration == 0.8 and Ordinary.HoldDuration == 0)
    F:SetToggle("InstantPrompts", true)
    F:SetToggle("InfiniteItemsToggle", true)
    F:Unload()
    assert(F.Lock.HoldDuration == 0.8 and Ordinary.HoldDuration == 0 and F.Globals.InfiniteItemsUnloaded)
    assert(F.Controller.Destroyed and F.Heartbeat:Count() == 0)
end)

print(string.format("%d/%d DOORS Infinite Items checks passed", Passed, Passed + Failed))
assert(Failed == 0, string.format("%d DOORS Infinite Items regression(s)", Failed))
