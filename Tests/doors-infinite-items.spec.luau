-- source: Games/Doors/InfiniteItems.luau
-- source: Games/Doors/Main.luau

-- Offline only: execute the production controller and Main's actual prompt gates.
-- The modeled server separates acceptance, Triggered, consumption and completion.
-- Its timing and ownership rules are scenarios, not a proven native-handler
-- contract; passing these fixtures does not establish live item preservation.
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
local MainObjects = assert(loadstring(section(Main, "local Objects = {", "\nGlobals.IncompatibleMessage")
    .. "\nreturn Objects", "Doors/objects"))
local ToggleSetup = section(Main, "local Unloaded = false", "\nlocal function BindChange")
local RemoveESP = section(Main, "Functions.RemoveESP = function(Object)", "\nFunctions.BlacklistESP =")
local RestoreRoomPrompt = section(Main, "Functions.RestoreRoomPrompt = function(Prompt)", "\nFunctions.UpdateESPColor =")
local ItemNames = assert(loadstring(section(Main, "local ItemNames = {", "\n}") .. "\n}\nreturn ItemNames"))()
local Holds = section(Main, "Functions.IsInfiniteItemPrompt = function(Prompt)", "\nlocal function GetHiddenContainer")
local Dispatch = section(Main, "Functions.RawFirePrompt = Functions.FirePrompt", "\nlocal AutoInteractBlacklist")
local Gate = section(Main, "Functions.TryInfinitePrompt = function(", "\n-- Install the gate before this download")
local Initialization = section(Main, "Functions.InfiniteItems = Abysall.RunModule", "\nConnections.InfiniteItemsHandler =")
local Trigger = section(Main, "local AutoInteractBlacklist =", "\nGlobals.LastAutoInteractFire")
local Manual = callback(Main, "Connections.PromptAnimationFixer1 =")
local Triggered = callback(Main, "Connections.InfiniteItemsHandler =")
local Changes = callback(Main, 'OnChange("InfiniteItemsToggle", function(Value)') .. "\n"
    .. callback(Main, "BindChange(Options.InfiniteItemsList, function()")
local Unload = callback(Main, "Library:OnUnload(function()")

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
        if self.Suppressed then return end
        for _, Connection in ipairs(table.clone(self.Listeners)) do
            if Connection.Connected then
                if self.Inline then Connection.Fn(...)
                elseif self.Deferred then Scheduler.Task.defer(Connection.Fn, ...)
                else Scheduler:Spawn(Connection.Fn, ...) end
            end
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
    if Class == "ProximityPrompt" then Properties.Triggered = signal(Scheduler) end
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
        if self.OnHoldEnd then self.OnHoldEnd(self) end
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

local function fixture(BeforeMain)
    local F = { Scheduler = scheduler(), Events = {}, Notifications = {}, Diagnostics = {}, Consumed = 0,
        LockStarts = 0, LockCalls = 0, PickupStarts = 0, PickupCalls = 0, OtherCalls = 0,
        DropCalls = 0, Current = true, RecoverOnPickup = true, AnimationCalls = 0,
        LockReturns = 0, LockRejects = 0, TriggerEmits = 0, ServerChecks = 0, ServerAcks = 0,
        GameCallbacks = 0, GameUseCaptures = 0, DropRejects = 0,
        ServerDelay = 0.2, ServerAck = true, EmitTriggered = true, ProtocolErrors = {} }
    local S = F.Scheduler
    local function node(Class, Name, Parent) return instance(S, Class, Name, Parent) end
    F.World = node("Workspace", "Workspace")
    F.Drops = node("Folder", "Drops", F.World)
    F.DropFolders = { F.Drops }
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
    function F:ReplaceDrops()
        local Previous = self.World:FindFirstChild("Drops")
        if Previous then Previous.Parent = nil end
        self.Drops = node("Folder", "Drops", self.World)
        table.insert(self.DropFolders, self.Drops)
        return self.Drops
    end
    function F:AssertDropListeners(Current)
        for _, Folder in ipairs(self.DropFolders) do
            assert(Folder.ChildAdded:Count() == (Folder == Current and 1 or 0),
                "Drop observer retained an old listener or missed its current folder")
        end
    end
    function F:Record(Kind, Prompt)
        local Event = { Kind = Kind, Prompt = Prompt, At = S.Now, Parent = self.Tool.Parent }
        table.insert(self.Events, Event)
        return Event
    end
    function F:Require(Condition, Message)
        if not Condition then table.insert(self.ProtocolErrors, Message) end
        assert(Condition, Message)
    end
    function F:OwnsOriginal()
        return self.Tool:IsDescendantOf(self.Character) or self.Tool:IsDescendantOf(self.Backpack)
    end
    function F:Consume()
        if self.Consumed > 0 or (not self.AuthoritativeConsumption and not self:OwnsOriginal()) then return end
        self.AuthorityConsumedWhileOwned = self:OwnsOriginal()
        self.Consumed += 1
        if self.AuthoritativeConsumption then
            self.Tool:Destroy()
            if self.DestroyConsumedDrop and self.DropModel then self.DropModel:Destroy() end
        else self.Tool.Parent = nil end
        self:Record("consume", self.Lock)
    end
    function F:Confirm(Kind)
        self.ServerAcks += 1
        self:Record("ack", self.Lock)
        -- The game owns the resolved prompt state; cleanup must not re-enable it.
        self.Lock.Enabled = false
        if Kind == "Opened" then self.LockHost:SetAttribute("Opened", true)
        elseif Kind == "destroyed prompt" then self.Lock:Destroy()
        else self.LockHost:SetAttribute("Locked", false) end
    end
    function F:ScheduleValidation()
        if not self.ServerAck then return end
        local function Validate()
            self.ServerChecks += 1
            -- The default scenario consumes only local inventory. The
            -- authority scenario consumes even after local detachment.
            self:Consume()
            self:Confirm(self.Confirmation)
        end
        if self.ServerDelay == 0 then Validate() else S:After(self.ServerDelay, Validate) end
    end
    function F:RegisterGameUse(Route)
        local function Capture(Player)
            if Player ~= self.Player then return end
            local Character = self.Player.Character
            local Tool = Character and Character:FindFirstChildOfClass("Tool")
            self.GameCallbacks += 1
            self:Record("game-capture", self.Lock).Tool = Tool
            if Tool ~= self.Tool or not self.Lock.Enabled then return end
            self.GameUseCaptures += 1
            self:Record("game-use", self.Lock)
            self:ScheduleValidation()
        end
        if Route == "per-prompt" then return self.Lock.Triggered:Connect(Capture) end
        assert(Route == "global")
        return self.Triggered:Connect(function(Prompt, Player)
            if Prompt == self.Lock then Capture(Player) end
        end)
    end
    function F:EmitTrigger(Player, Prompt)
        local Target = Prompt or self.Lock
        self.TriggerEmits += 1
        self:Record("trigger", Target)
        Target.Triggered:Fire(Player)
        self.Triggered:Fire(Target, Player)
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
        assert(self.Consumed == 0, "The fixture cannot fabricate an item after authoritative consumption")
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
            F:Record("native-start", Prompt)
            if F.Controller.Active then
                F:Require(F.Controller.Active.UseRequested == true, "UseRequested must precede the native call")
                local UseConnection = F.Controller.Active.UseConnection
                F:Require(UseConnection and UseConnection.Connected,
                    "Per-prompt Triggered listener must precede native use")
            end
            if F.OnLockStart then F.OnLockStart(F) end
            if F.LockDelay then S.Task.wait(F.LockDelay) end
            if F.LockThrows then error("native lock failed") end
            -- This simulated native handler rejects an absent original Tool.
            -- Rejection emits no Triggered event or server acknowledgement.
            if F.Tool.Parent ~= F.Character or F.Player.Character ~= F.Character then
                F.LockRejects += 1
                F.LockReturns += 1
                return false
            end
            F.LockCalls += 1
            F:Record("lock", Prompt)
            if F.ConsumeBeforeTrigger then F:Consume() end
            -- Some modeled game handlers read the equipped Tool only when
            -- their Triggered callback runs, after the prompt helper fires it.
            if not F.GameUseFromCallback then F:ScheduleValidation() end
            if F.EmitTriggered then F:EmitTrigger(F.TriggerPlayer or F.Player) end
            if F.OnLock then F.OnLock(F) end
            if F.AfterTriggerDelay then S.Task.wait(F.AfterTriggerDelay) end
            if F.LockThrowsAfter then error("native lock failed after Triggered") end
            F.LockReturns += 1
            F:Record("native-return", Prompt)
            return F.LockResult
        elseif Prompt.Name == "ModulePrompt" then
            F.PickupStarts += 1
            F:Record("pickup-start", Prompt)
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
        F:Require(F.Tool.Parent == F.Character, "Drop was requested after the original Tool left Character")
        F:Require(F.TriggerEmits > 0, "Drop preceded the native Triggered event")
        local CurrentDrops = F.World:FindFirstChild("Drops")
        F:Require(CurrentDrops ~= nil and CurrentDrops.ChildAdded:Count() == 1,
            "Drop listener was installed after FireServer")
        F:AssertDropListeners(CurrentDrops)
        if F.RejectBeforeGameUse and F.GameUseCaptures == 0 then
            F.DropRejects += 1
            F:Record("drop-refused", F.Lock)
            return
        end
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
    })
    F.Functions = {
        InfiniteItems = F.Controller, FirePrompt = F.Raw,
        StopVelocityManipulation = function() end, ApplyPositionSpoof = function() end,
    }
    F.Functions.HasItem = function(Name, Equipped)
        return F.Character:FindFirstChild(Name) or (not Equipped and F.Backpack:FindFirstChild(Name))
    end
    local Hooks, SelectionChanged, UnloadCallback = {}, nil, nil
    local Animation = { Stop = function() F.AnimationCalls += 1 end, Play = function() F.AnimationCalls += 1 end }
    F.Globals = {
        UseAnimation = Animation, UseAnimationBreak = Animation,
        ObjectQueue = {}, HandlingObjects = {}, HonchoBoxes = {},
        ProcessedObjects = setmetatable({}, { __mode = "k" }),
        QueuedSet = setmetatable({}, { __mode = "k" }), Stuck = setmetatable({}, { __mode = "k" }),
        DroneStampedeState = { CachedClockLabels = {}, CachedTimeValues = {}, CachedArchivesClocks = {} },
        FogInstances = {}, FogConnections = {}, OldFog = 100,
        SeekNodesFolder = node("Folder", "SeekNodes", F.World),
        RoomsNodesFolder = node("Folder", "RoomsNodes", F.World),
    }
    F.Objects = MainObjects()
    table.insert(F.Objects.Prompts, F.Lock)
    F.Session = { ESPLibrary = { Unload = function() end } }
    F.GameGlobals = { Abysall = F.Session }
    local Env = setmetatable({
        Functions = F.Functions, Toggles = F.Toggles, Options = F.Options, Globals = F.Globals,
        Character = F.Character, LocalPlayer = F.Player, Drops = F.Drops, ItemNames = ItemNames, Objects = F.Objects,
        Connections = {}, FakePrompts = {}, task = S.Task, Floor = "Hotel",
        warn = function(Message) table.insert(F.Diagnostics, Message) end,
        Abysall = F.Session, getgenv = function() return F.GameGlobals end,
        Services = {
            Workspace = F.World,
            ProximityPromptService = { PromptButtonHoldBegan = F.HoldBegan, PromptTriggered = F.Triggered },
            Lighting = { FogEnd = 100 },
        },
        DetachDoorsHooks = function() end,
        SetCreakTouch = function() end, RestoreCreakModels = function() end,
        AutoPlaySavedWalkSpeed = {},
        AutoPlayRestoreWalkSpeed = function() end, -- AutoPlay has no saved speeds in this fixture.
        OnChange = function(Name, Fn) Hooks[Name] = Fn end,
        BindChange = function(_, Fn) SelectionChanged = Fn end,
        Library = {
            OnUnload = function(_, Fn) UnloadCallback = Fn end,
            Notify = function(_, Message) table.insert(F.Notifications, Message) end,
        },
    }, { __index = Base })
    -- Full Main unload also disposes room state when only prompt work is active.
    for _, Name in ipairs({ "ESPConnections", "RoomESPOptions", "RoomNodeOwners", "PartProperties",
        "DroneWalkedIntoParents", "WaterParts", "ForgetProcessing", "ForgetNotified", "PromptsToFire",
        "Modules", "FakeEvents" }) do Env[Name] = {} end
    for _, Name in ipairs({ "ESPBlacklist", "DupeDoorWatchers", "LiveEntitiesSeen", "PromptCooldown",
        "CreakModels" }) do Env[Name] = setmetatable({}, { __mode = "k" }) end
    Env.RoomResources = { Active = true, Destroy = function(Self) Self.Active = false end }
    F.Session.RoomResources = Env.RoomResources
    F.Environment = Env
    local Text = "local Session = Abysall\n" .. ToggleSetup .. "\n" .. RemoveESP .. "\n" .. RestoreRoomPrompt .. "\n" .. Holds .. "\n"
        .. Dispatch .. "\n" .. Gate .. "\n" .. Trigger .. "\n" .. Manual .. "\n"
        .. Triggered .. "\n" .. Changes .. "\n" .. Unload .. "\nreturn ToggleOn"
    if BeforeMain then BeforeMain(F) end
    Env.ToggleOn = setfenv(assert(loadstring(Text, "Doors/prompt-gates")), Env)()
    function F:Begin() return self.Controller:Begin(self.Tool, self.Lock) end
    function F:Settle() for _ = 1, 3 do S:Advance(0) end end
    function F:Start() assert(self:Begin()); self:Settle() end
    function F:Advance(Delta) S:Advance(Delta); self:Settle() end
    function F:SetToggle(Name, Value)
        self.Toggles[Name].Value = Value
        if Hooks[Name] then Hooks[Name](Value) else self.Functions.RefreshInfinitePromptHolds() end
    end
    function F:Select(Value) self.Options.InfiniteItemsList.Value = Value; SelectionChanged() end
    function F:Unload()
        local Owner = self.GameGlobals.Abysall
        UnloadCallback()
        assert(not Env.RoomResources.Active, "Main unload left room resources active")
        assert(self.GameGlobals.Abysall == (if Owner == self.Session then nil else Owner),
            "Main unload cleared the wrong session owner")
        for _, Array in pairs(self.Objects) do assert(next(Array) == nil, "Main unload retained an object array") end
    end
    function F:AssertIdle()
        assert(not self.Controller:IsBusy(), "Controller kept its busy state")
        assert(self.Controller.Replaying == nil, "Replay guard leaked after the sequence")
        self:AssertDropListeners(nil)
        assert(self.Lock.Triggered:Count() == 0, "Native-use listener leaked")
        local Resolved = self.LockHost:GetAttribute("Locked") == false or self.LockHost:GetAttribute("Opened") == true
            or not self.Lock:IsDescendantOf(self.World)
        if not Resolved then assert(self.Lock.Enabled, "Unresolved lock prompt enabled state was not restored") end
        assert(#self.ProtocolErrors == 0, table.concat(self.ProtocolErrors, "; "))
    end
    function F:AssertResult(TriggeredUse, Unlock, Retained, Preserved)
        local Result = assert(self.Controller.LastResult, "Controller did not expose its observed outcome")
        assert(Result.Item == "Lockpick", "Result lost the original item name")
        assert(Result.UseTriggered == TriggeredUse, "Result misreported native Triggered")
        assert(Result.UnlockObserved == Unlock, "Result misreported observed server unlock")
        assert(Result.ItemRecovered == Retained, "Result misreported inventory restoration")
        assert(Result.PreservationObserved == Preserved, "Result misreported complete item preservation")
        return Result
    end
    function F:AssertPreserved()
        assert(self.Consumed == 0, "One-use item was consumed")
        local Tool = self.Returned or self.Tool
        assert(Tool.Parent == self.Character or Tool.Parent == self.Backpack, "Requested item was not restored")
    end
    function F:AssertSingleDispatch()
        assert(self.LockStarts <= 1 and self.DropCalls <= 1 and self.PickupStarts <= 1,
            "A native use, drop or pickup was retried")
        local SawPickup = false
        for _, Event in ipairs(self.Events) do
            if Event.Kind == "pickup-start" then SawPickup = true end
            assert(not (SawPickup and Event.Kind == "native-start"), "Native unlock was replayed after pickup")
        end
    end
    function F:AssertPickupGated(Prompt)
        for _, Route in ipairs({ "FirePrompt", "ForceFirePrompt", "TriggerPrompt" }) do
            self.Functions[Route](Prompt)
        end
        self.HoldBegan:Fire(Prompt)
        self:Settle()
        assert(self.PickupStarts == 0, "Main dispatched pickup while the current Drops folder was controller-owned")
    end
    function F:AssertSuccess()
        self:AssertIdle()
        self:AssertPreserved()
        self:AssertSingleDispatch()
        assert(self.ServerAcks > 0 and (self.LockHost:GetAttribute("Locked") == false
            or self.LockHost:GetAttribute("Opened") == true or not self.Lock:IsDescendantOf(self.World)),
            "Success requires observed server unlock")
        assert(self.LockStarts == 1 and self.LockCalls == 1 and self.LockReturns == 1,
            "Success requires exactly one completed native unlock")
        assert(self.DropCalls == 1 and self.PickupStarts == 1 and self.PickupCalls == 1,
            "Success requires exactly one drop and pickup")
        assert(#self.Notifications == 0, "Warning was incorrectly counted as success")
        local Result = self:AssertResult(true, true, true, true)
        assert(Result.Message == nil and not self.Lock.Enabled, "Resolved lock or successful result was restored incorrectly")
    end
    function F:AssertWarning(Fragment)
        for _, Message in ipairs(self.Notifications) do
            if Message:lower():find(Fragment:lower(), 1, true) then return end
        end
        error("Missing warning containing " .. Fragment .. ": " .. table.concat(self.Notifications, " | "))
    end
    function F:AssertReported(Reason)
        assert(#self.Notifications > 0, "No failure report for " .. Reason)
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

-- Matching tests acknowledge explicitly so replication delays cannot be mistaken
-- for server acceptance or trigger a fixture consumption unrelated to matching.
local function pendingFixture()
    local F = fixture()
    F.ServerAck = false
    return F
end
local function complete(F, Kind)
    F:Confirm(Kind)
    F:Settle()
    F:AssertSuccess()
    F:Advance(10)
    F:AssertSingleDispatch()
end

local function mainFixture(BeforeMain)
    local F = fixture(BeforeMain)
    -- Replace the idle controller with one initialized through Main's complete
    -- production context. Only native calls, downloads and time remain offline.
    F.Controller:Destroy(true)
    assert(F.Heartbeat:Count() == 0)
    local S, Env = F.Scheduler, F.Environment
    local Runtime = setmetatable({ task = S.Task,
        os = setmetatable({ clock = function() return S.Now end }, { __index = Base.os }),
    }, { __index = Base })
    local NativeFactory = setfenv(assert(loadstring(Module, "Doors/InfiniteItems/Main-context")), Runtime)()
    local Downloads, Loads = 0, 0
    -- Keep the owner already captured by Main's unload callback.
    F.Session.FetchModules = function(Modules)
        assert(type(Modules.InfiniteItems) == "string")
        Downloads += 1
        return { InfiniteItems = Module }
    end
    F.Session.RunModule = function(Text, Name)
        assert(Text == Module and Name == "Doors/InfiniteItems")
        Loads += 1
        return function(Context)
            F.MainContext = Context
            return NativeFactory(Context)
        end
    end
    Env.Services.Workspace, Env.Services.RunService = F.World, { Heartbeat = F.Heartbeat }
    Env.RemotesFolder = { FindFirstChild = function(_, Name)
        assert(Name == "DropItem")
        return F.Remote
    end }
    F.Compatible = true
    F.Functions.CheckCompatability = function(Functions)
        assert(Functions[1] == "fireproximityprompt")
        return F.Compatible
    end
    local Refresh = F.Functions.RefreshInfinitePromptHolds
    F.RefreshCalls = 0
    F.Functions.RefreshInfinitePromptHolds = function()
        F.RefreshCalls += 1
        Refresh()
    end
    setfenv(assert(loadstring("local Session = Abysall\n" .. Initialization, "Doors/controller-initialization")), Env)()
    F.Controller = F.Functions.InfiniteItems
    assert(Downloads == 1 and Loads == 1 and F.MainContext and F.Heartbeat:Count() == 1)
    return F
end

check("native model rejects unlock when the original Tool is absent", function()
    local F = fixture()
    F.Tool.Parent = nil
    assert(F.Raw(F.Lock) == false)
    F:Advance(1)
    assert(F.LockRejects == 1 and F.LockCalls == 0 and F.TriggerEmits == 0 and F.ServerAcks == 0)
    assert(F.LockHost:GetAttribute("Locked") == true and F.DropCalls == 0)
end)

check("native model rejects a same-name replacement in Character", function()
    local F = fixture()
    F.Tool.Parent = F.Backpack
    F:Node("Tool", F.Tool.Name, F.Character):SetAttribute("ID", F.Tool:GetAttribute("ID"))
    assert(F.Raw(F.Lock) == false)
    F:Advance(1)
    assert(F.TriggerEmits == 0 and F.ServerAcks == 0 and F.Consumed == 0)
end)

check("native model consumes an owned Tool only at delayed server validation", function()
    local F = fixture()
    F.Raw(F.Lock)
    assert(F.LockCalls == 1 and F.TriggerEmits == 1 and F.Consumed == 0 and F.ServerAcks == 0)
    F:Advance(0.19)
    assert(F.Consumed == 0 and F.LockHost:GetAttribute("Locked") == true)
    F:Advance(0.01)
    assert(F.Consumed == 1 and F.Tool.Parent == nil and F.ServerAcks == 1)
end)

for _, Delay in ipairs({ 0.01, 0.2, 1.2 }) do
    check("equipped use, deferred same-turn drop and server-confirmed preservation at delay " .. Delay, function()
        local F = fixture()
        F.ServerDelay = Delay
        F:Start()
        assert(F.LockCalls == 1 and F.DropCalls == 1 and F.PickupCalls == 0 and F.Consumed == 0)
        local Times = {}
        for _, Event in ipairs(F.Events) do
            Times[Event.Kind] = Event.At
            if Event.Kind == "native-start" then assert(Event.Parent == F.Character) end
        end
        assert(Times.lock == 0 and Times.trigger == 0 and Times.drop == Times.trigger,
            "Deferred drop introduced a fixed wait after Triggered")
        F:Advance(Delay / 2)
        assert(F.PickupCalls == 0 and F.LockHost:GetAttribute("Locked") == true)
        F:Advance(Delay / 2)
        F:AssertSuccess()
        F:Advance(20)
        F:AssertSingleDispatch()
        assert(F.Scheduler:Pending() == 0)
    end)
end

-- These are game-handler scheduling scenarios, not a claim about the unknown
-- live handler. Native helper acceptance alone does not capture the game Tool.
for _, Delivery in ipairs({ "inline", "queued" }) do
    for _, Route in ipairs({ "per-prompt", "global" }) do
        for _, Order in ipairs({ "before", "after" }) do
            check("game-use scenario: " .. Delivery .. " " .. Route .. " callback registered " .. Order
                .. " controller captures equipped Tool before drop", function()
                local GameConnection
                local F = mainFixture(if Order == "before" then function(Before)
                    GameConnection = Before:RegisterGameUse(Route)
                end else nil)
                F.GameUseFromCallback, F.ServerDelay = true, 0.01
                F.Lock.Triggered.Inline, F.Triggered.Inline = Delivery == "inline", Delivery == "inline"
                F.Lock.Triggered.Deferred, F.Triggered.Deferred = Delivery == "queued", Delivery == "queued"
                assert(F:Begin())
                if Order == "after" then GameConnection = F:RegisterGameUse(Route) end
                F:Settle()
                GameConnection:Disconnect()
                assert(F.GameCallbacks == 1 and F.GameUseCaptures == 1,
                    "Drop overtook the modeled game callback's equipped-Tool capture")
                local Captured, Used = false, false
                for _, Event in ipairs(F.Events) do
                    if Event.Kind == "game-capture" then
                        assert(Event.Tool == F.Tool and Event.Parent == F.Character)
                        Captured = true
                    elseif Event.Kind == "game-use" then
                        assert(Captured)
                        Used = true
                    elseif Event.Kind == "drop" then
                        assert(Used and Event.At == 0, "Drop ran before game use or added a fixed wait")
                    end
                end
                assert(F.DropCalls == 1 and F.PickupStarts == 0 and F.ServerChecks == 0)
                F:Advance(0.01)
                F:AssertSuccess()
                F:Advance(10)
                assert(F.GameUseCaptures == 1 and F.ServerChecks == 1 and F.Scheduler:Pending() == 0)
                F:AssertSingleDispatch()
            end)
        end
    end
end

for _, Delivery in ipairs({
    { Label = "inline prompt / queued service", PromptInline = true, ServiceQueued = true },
    { Label = "queued prompt / inline service", PromptQueued = true, ServiceInline = true },
}) do
    for _, Order in ipairs({ "before", "after" }) do
        check("game-use scenario: " .. Delivery.Label .. " callback registered " .. Order
            .. " controller captures equipped Tool before drop", function()
            local GameConnection
            local F = mainFixture(if Order == "before" then function(Before)
                GameConnection = Before:RegisterGameUse("global")
            end else nil)
            F.GameUseFromCallback, F.ServerDelay = true, 0.01
            F.Lock.Triggered.Inline, F.Lock.Triggered.Deferred = Delivery.PromptInline, Delivery.PromptQueued
            F.Triggered.Inline, F.Triggered.Deferred = Delivery.ServiceInline, Delivery.ServiceQueued
            assert(F:Begin())
            if Order == "after" then GameConnection = F:RegisterGameUse("global") end
            F:Settle()
            GameConnection:Disconnect()
            assert(F.GameCallbacks == 1 and F.GameUseCaptures == 1,
                "Deferred drop overtook the separately queued service callback after inline per-prompt dispatch")
            assert(F.DropCalls == 1 and F.PickupStarts == 0)
            F:Advance(0.01)
            F:AssertSuccess()
            F:Advance(10)
            assert(F.Scheduler:Pending() == 0)
            F:AssertSingleDispatch()
        end)
    end
end

for _, Case in ipairs({
    { Delivery = "inline", Route = "per-prompt" },
    { Delivery = "queued", Route = "global" },
}) do
    check("game-use scenario: drop server rejects premature " .. Case.Delivery .. " " .. Case.Route
        .. " use and consumes original at 0.2", function()
        local F = mainFixture()
        F.GameUseFromCallback, F.RejectBeforeGameUse = true, true
        F.Lock.Triggered.Inline, F.Triggered.Inline = Case.Delivery == "inline", Case.Delivery == "inline"
        F.Lock.Triggered.Deferred, F.Triggered.Deferred = Case.Delivery == "queued", Case.Delivery == "queued"
        assert(F:Begin())
        local GameConnection = F:RegisterGameUse(Case.Route)
        F:Settle()
        GameConnection:Disconnect()
        -- An inline premature request is silently refused, leaving the original
        -- equipped for a later game callback to issue use and consume it at .2.
        -- The deferred request must instead reach this server after capture.
        assert(F.GameUseCaptures == 1 and F.DropCalls == 1)
        F:Advance(0.19)
        assert(F.Consumed == 0 and F.ServerChecks == 0 and F.PickupStarts == 0)
        F:Advance(0.01)
        assert(F.DropRejects == 0 and F.Consumed == 0,
            "Premature drop was refused, then modeled game use consumed the original at 0.2")
        F:AssertSuccess()
        F:Advance(10)
        assert(F.ServerChecks == 1 and F.DropRejects == 0 and F.Scheduler:Pending() == 0)
        F:AssertSingleDispatch()
    end)
end

check("simultaneously delivered duplicate Triggered callbacks queue exactly one drop", function()
    for _, Delivery in ipairs({ "inline", "queued" }) do
        local F = mainFixture()
        F.ServerAck, F.EmitTriggered = false, false
        F.Lock.Triggered.Inline, F.Lock.Triggered.Deferred = Delivery == "inline", Delivery == "queued"
        F:Start()
        for _ = 1, 3 do F:EmitTrigger(F.Player) end
        local function AssertOneQueuedDrop()
            assert(F.Controller.Active.UseTriggered and F.DropCalls == 0,
                "Triggered sent the remote inside its signal dispatch")
            assert(F.Scheduler:Pending() == 1, "Duplicate Triggered queued multiple drop jobs")
        end
        if Delivery == "queued" then
            -- This marker was queued before any callback got a turn, so their
            -- deferred drop must remain behind all callbacks and this marker.
            F.Scheduler.Task.defer(AssertOneQueuedDrop)
        else AssertOneQueuedDrop() end
        F:Settle()
        assert(F.DropCalls == 1 and F.LockStarts == 1)
        complete(F)
        assert(F.Scheduler:Pending() == 0)
    end
end)

check("Main requires the exact local per-prompt and service triggers in either event order", function()
    for _, First in ipairs({ "per-prompt", "service" }) do
        local F = mainFixture()
        F.ServerAck, F.EmitTriggered = false, false
        F:Start()
        local Other = F:Node("ProximityPrompt", "UnlockPrompt", F.LockHost)
        local OtherPlayer = F:Node("Player", "OtherPlayer")
        local function PromptTrigger()
            F.Triggered.Suppressed = true
            F:EmitTrigger(F.Player)
            F.Triggered.Suppressed = false
        end
        local function ServiceTrigger() F.Triggered:Fire(F.Lock, F.Player) end
        -- The unrelated notifications below must not substitute for the second
        -- exact signal, even after the first exact signal has been accepted.
        if First == "per-prompt" then PromptTrigger() else ServiceTrigger() end
        F:Settle()
        F.Lock.Triggered:Fire(OtherPlayer)
        F.Lock.Triggered:Fire(nil)
        Other.Triggered:Fire(F.Player)
        F.Triggered:Fire(Other, F.Player)
        F.Triggered:Fire(F.Lock, OtherPlayer)
        F.Triggered:Fire(F.Lock, nil)
        F:Settle()
        assert(F.DropCalls == 0 and F.PickupStarts == 0 and F:OwnsOriginal(),
            "Wrong prompt/player or a single acknowledgement authorized Main's drop")
        if First == "per-prompt" then ServiceTrigger() else PromptTrigger() end
        F:Settle()
        assert(F.DropCalls == 1 and F.LockStarts == 1)
        complete(F)
    end
end)

check("Main bounds a missing per-prompt or service checkpoint without sending a drop", function()
    for _, Missing in ipairs({ "per-prompt", "service" }) do
        local F = mainFixture()
        F.ServerAck, F.EmitTriggered = false, false
        assert(F:Begin())
        F:EmitTrigger(F.Player) -- Both events precede UseRequested and must be ignored.
        F:Settle()
        assert(F.DropCalls == 0, "A pre-request event was retained as use authorization")
        if Missing == "per-prompt" then F.Triggered:Fire(F.Lock, F.Player)
        else
            F.Triggered.Suppressed = true
            F:EmitTrigger(F.Player)
            F.Triggered.Suppressed = false
        end
        F:Settle()
        F:Advance(2.99)
        assert(F.Controller:IsBusy() and F.DropCalls == 0 and F.PickupStarts == 0)
        F:Advance(0.02)
        F:AssertIdle()
        F:AssertPreserved()
        F:AssertResult(Missing == "service", false, true, false)
        F:AssertWarning(Missing == "service" and "prompt service did not confirm" or "unlock prompt did not trigger")
        F:EmitTrigger(F.Player)
        F:Advance(20)
        assert(F.DropCalls == 0 and F.PickupStarts == 0 and F.LockStarts == 1 and F.Scheduler:Pending() == 0)
    end
end)

check("cancel, toggle, selection, unload and supersession discard an unsent deferred drop", function()
    for _, Stop in ipairs({ "cancel", "toggle", "selection", "unload", "supersession" }) do
        local F = mainFixture()
        F.ServerAck, F.EmitTriggered, F.Lock.Triggered.Inline = false, false, true
        F:Start()
        local State = F.Controller.Active
        F:EmitTrigger(F.Player)
        assert(State.UseTriggered and not State.UseConnection and F.DropCalls == 0,
            "The cancellation boundary already sent its drop: " .. Stop)
        if Stop == "cancel" then F.Controller:Cancel(true)
        elseif Stop == "toggle" then F:SetToggle("InfiniteItemsToggle", false)
        elseif Stop == "selection" then F:Select({})
        elseif Stop == "unload" then F:Unload()
        else F.GameGlobals.Abysall = {} end
        F:Settle()
        F:Advance(10)
        F:AssertIdle()
        F:AssertPreserved()
        assert(F.DropCalls == 0 and F.PickupStarts == 0 and F.LockStarts == 1 and F.Scheduler:Pending() == 0,
            "Unsent drop survived " .. Stop .. " or entered recovery")
        assert(State.PendingNativeHold == nil, "Cancelled interaction retained a native-hold lease")
        if Stop == "unload" or Stop == "supersession" then
            assert(F.Controller.Destroyed and F.Heartbeat:Count() == 0)
        end
    end
end)

check("queued drop revalidates original Tool, current session and character before sending", function()
    for _, Invalid in ipairs({ "replaced Tool", "session", "character", "root", "humanoid" }) do
        local F = pendingFixture()
        F.EmitTriggered, F.Lock.Triggered.Inline = false, true
        F:Start()
        F:EmitTrigger(F.Player)
        assert(F.Controller.Active.UseTriggered and F.DropCalls == 0)
        if Invalid == "replaced Tool" then
            F.Tool.Parent = F.Backpack
            F:Node("Tool", F.Tool.Name, F.Character):SetAttribute("ID", F.Tool:GetAttribute("ID"))
        elseif Invalid == "session" then F.Current = false
        elseif Invalid == "character" then F.Player.Character = F:Node("Model", "NewCharacter", F.World)
        elseif Invalid == "root" then F.Root.Parent = nil
        else F:Node("Humanoid", "Humanoid", F.Character).Health = 0 end
        F:Settle()
        F:Advance(10)
        F:AssertIdle()
        assert(F.DropCalls == 0 and F.PickupStarts == 0 and F.LockStarts == 1 and F.Scheduler:Pending() == 0,
            "Queued drop entered a changed " .. Invalid .. " context")
    end
end)

check("CannotDrop and live Drops snapshot are revalidated at the deferred drop boundary", function()
    for _, Changed in ipairs({ "CannotDrop", "missing folder", "replacement folder" }) do
        local F = pendingFixture()
        F.EmitTriggered, F.Lock.Triggered.Inline = false, true
        F:Start()
        F:EmitTrigger(F.Player)
        assert(F.DropCalls == 0 and F.Controller.Active.UseTriggered)
        local Existing, ExistingPickup
        if Changed == "CannotDrop" then F.Tool:SetAttribute("CannotDrop", true)
        elseif Changed == "missing folder" then F.Drops.Parent = nil
        else
            F:ReplaceDrops()
            Existing, ExistingPickup = F:MakeDrop()
        end
        F:Settle()
        if Changed == "replacement folder" then
            assert(F.DropCalls == 1 and F.Controller.Active.Drop == F.DropModel,
                "Drop worker used a stale folder or a root present before its request")
            F:AssertDropListeners(F.Drops)
            complete(F)
            assert(Existing.Parent == F.Drops and ExistingPickup.Enabled)
        else
            F:Advance(10)
            F:AssertIdle()
            F:AssertPreserved()
            F:AssertWarning(Changed == "CannotDrop" and "undroppable during use" or "folder unavailable")
            assert(F.DropCalls == 0 and F.PickupStarts == 0 and F.Scheduler:Pending() == 0)
        end
    end
end)

check("deferred drop worker is separate from native use and finishes before pickup", function()
    local F = pendingFixture()
    F.Lock.Triggered.Inline, F.Drops.ChildAdded.Inline = true, true
    local UseWorker, DropWorker, DropReturned
    F.OnLockStart = function() UseWorker = coroutine.running() end
    F.OnDrop = function()
        DropWorker = coroutine.running()
        assert(DropWorker ~= UseWorker, "Drop still ran inside the native Triggered dispatch")
        F.Tool.Parent = nil
        F.DropModel, F.Pickup = F:MakeDrop()
        F:Confirm()
        F.Controller:Step()
        assert(F.PickupStarts == 0)
        F.Scheduler.Task.wait(0.4)
        DropReturned = true
    end
    F.OnPickup = function()
        assert(DropReturned and coroutine.status(DropWorker) == "dead",
            "Pickup entered while the drop remote wrapper was still running")
        F:Recover()
    end
    F:Start()
    assert(F.LockReturns == 1 and F.DropCalls == 1 and F.PickupStarts == 0 and F.Controller:IsBusy())
    F:Advance(0.39)
    assert(F.PickupStarts == 0 and not DropReturned)
    F:Advance(0.01)
    F:AssertSuccess()
    F:Advance(10)
    assert(F.Scheduler:Pending() == 0)
    F:AssertSingleDispatch()
end)

for _, Stop in ipairs({ "toggle", "unload" }) do
    check(Stop .. " during blocked drop recovery closes the drop worker before one bounded pickup", function()
        local F = mainFixture()
        F.ServerAck, F.PickupDelay = false, 0.4
        local DropWorker, DropReturned
        F.OnDrop = function()
            DropWorker = coroutine.running()
            F.Tool.Parent = nil
            F.DropModel, F.Pickup = F:MakeDrop()
            F:Confirm()
            F.Controller:Step()
            assert(F.Controller.Active.Phase == "recovering" and F.PickupStarts == 0)
            F.Scheduler.Task.wait(60)
            DropReturned = true
        end
        F.OnPickup = function()
            assert(F.Scheduler.Cancelled[DropWorker] and coroutine.status(DropWorker) == "dead",
                "Pickup completed before the suspended drop wrapper was closed")
            F:Recover()
        end
        F:Start()
        local State, Deadline = F.Controller.Active, F.Controller.Active.Deadline
        assert(State.Phase == "recovering" and State.UseCompleted and F.LockReturns == 1
            and State.DropWorker == DropWorker and F.PickupStarts == 0 and F.Tool.Parent == nil,
            "Fixture missed completed native use with an accepted, suspended drop")
        F:Advance(0.25)
        if Stop == "toggle" then F:SetToggle("InfiniteItemsToggle", false) else F:Unload() end
        assert(F.Scheduler.Cancelled[DropWorker] and coroutine.status(DropWorker) == "dead"
            and State.DropWorker == nil and F.PickupStarts == 0,
            "Recovery cancellation retained the drop worker that blocks pickup")
        assert(F.Controller.Active == State and State.Deadline == Deadline and F.Controller.LastResult == nil,
            "Cancellation extended recovery or finished while the Tool was still dropped")
        F:Settle()
        local PickupWorker = State.Worker
        assert(F.PickupStarts == 1 and F.PickupCalls == 0 and PickupWorker and F.Controller.Active == State)
        F.Controller:Cancel(true)
        assert(State.Worker == PickupWorker and not F.Scheduler.Cancelled[PickupWorker]
            and State.Deadline == Deadline, "Repeated cancellation replaced an already-started native pickup")
        F:Advance(0.39)
        assert(F.Controller.Active == State and F.PickupStarts == 1 and F.PickupCalls == 0
            and F.Tool.Parent == nil and F.Controller.LastResult == nil)
        F:Advance(0.01)
        F:AssertSuccess()
        assert(State.Deadline == Deadline and not DropReturned, "Recovery changed its deadline or resumed the old drop")
        if Stop == "unload" then assert(F.Controller.Destroyed and F.Heartbeat:Count() == 0) end
        F:Advance(100)
        assert(not DropReturned and F.Scheduler:Pending() == 0)
        F:AssertSingleDispatch()
    end)
end

check("Main allows the native HoldBegan delivered after the raw executor already returned", function()
    local F = mainFixture()
    F.ServerAck, F.EmitTriggered = false, false
    local HoldsAfterBegin, NativeHolds = nil, 0
    F.OnLockStart = function()
        F.Scheduler:After(0.05, function()
            NativeHolds += 1
            assert(F.LockReturns == 1, "Delayed native hold did not follow raw executor return")
            F.Lock.Holding = true
            F.HoldBegan:Fire(F.Lock)
            assert(F.Lock.Holding and F.Lock.HoldsEnded == HoldsAfterBegin,
                "Main ended the controller's delayed native hold before it could trigger")
        end)
    end
    assert(F:Begin())
    HoldsAfterBegin = F.Lock.HoldsEnded
    F:Settle()
    assert(F.LockReturns == 1 and not F.Controller:IsReplaying(F.Lock) and F.DropCalls == 0)
    F:Advance(0.05)
    assert(NativeHolds == 1 and F.Lock.Holding and F.DropCalls == 0 and F.PickupStarts == 0)
    F:EmitTrigger(F.Player)
    F:Settle()
    assert(F.DropCalls == 1 and F.LockStarts == 1 and F.PickupStarts == 0)
    complete(F)
end)

check("native hold lease is prompt-specific, consumed once and cleared by cancellation", function()
    local F = mainFixture()
    F.ServerAck, F.EmitTriggered = false, false
    F:Start()
    local State, Holds = F.Controller.Active, F.Lock.HoldsEnded
    local Other = F:Node("ProximityPrompt", "UnlockPrompt", F.LockHost)
    assert(not F.Controller:IsReplaying(F.Lock), "Ordinary replay query claimed an already-returned executor")
    F.HoldBegan:Fire(Other)
    assert(Other.HoldsEnded == 1 and F.Lock.HoldsEnded == Holds, "Another prompt consumed the native hold lease")
    F.Lock.Holding = true
    F.HoldBegan:Fire(F.Lock)
    assert(F.Lock.Holding and F.Lock.HoldsEnded == Holds, "First delayed native hold was intercepted")
    F.HoldBegan:Fire(F.Lock)
    assert(not F.Lock.Holding and F.Lock.HoldsEnded == Holds + 1,
        "A repeated manual hold bypassed the busy controller after the lease was consumed")
    F.Controller:Cancel(true)
    F:Settle()
    F:AssertIdle()
    F:AssertPreserved()
    assert(State.PendingNativeHold == nil and not F.Controller:IsReplaying(F.Lock, true))
    F:EmitTrigger(F.Player)
    F:Advance(10)
    assert(F.DropCalls == 0 and F.PickupStarts == 0 and F.LockStarts == 1 and F.Scheduler:Pending() == 0)
end)

check("confirmation timeout clears native hold lease before a blocked pickup", function()
    local F = mainFixture()
    F.ServerAck, F.AfterTriggerDelay, F.PickupDelay = false, 60, 60
    local UseWorker
    F.OnLockStart = function() UseWorker = coroutine.running() end
    F:Start()
    F:Advance(3.1)
    local State = F.Controller.Active
    assert(State.Phase == "recovering" and F.Scheduler.Cancelled[UseWorker]
        and coroutine.status(UseWorker) == "dead" and F.LockReturns == 0
        and F.PickupStarts == 1 and F.PickupCalls == 0,
        "Fixture missed native-use timeout followed by a still-running pickup")
    local PickupWorker, Deadline = State.Worker, State.Deadline
    local PendingHold, HoldsEnded = State.PendingNativeHold, F.Lock.HoldsEnded
    local Gate, GateResult = F.Functions.TryInfinitePrompt, nil
    F.Functions.TryInfinitePrompt = function(Prompt, Manual)
        local Result = Gate(Prompt, Manual)
        if Prompt == F.Lock and Manual then GateResult = Result end
        return Result
    end
    F.Lock.Holding = true
    F.HoldBegan:Fire(F.Lock)
    F.Functions.TryInfinitePrompt = Gate
    assert(GateResult == true and F.Lock.HoldsEnded == HoldsEnded + 1 and not F.Lock.Holding,
        "Timed-out native use left a lease that let another lock hold bypass Main's busy gate")
    assert(PendingHold == nil and State.PendingNativeHold == nil,
        "Native hold lease survived cancellation of its timed-out worker")
    assert(State.Worker == PickupWorker and not F.Scheduler.Cancelled[PickupWorker]
        and State.Deadline == Deadline and F.LockStarts == 1 and F.DropCalls == 1,
        "Blocking the lock hold disturbed pickup or replayed the original use")
    F:Advance(3.01)
    F:AssertIdle()
    F:AssertWarning("pickup was not confirmed")
    F:AssertResult(true, false, false, false)
    F:Advance(100)
    assert(F.LockStarts == 1 and F.LockReturns == 0 and F.PickupStarts == 1
        and F.PickupCalls == 0 and F.Scheduler:Pending() == 0)
    F:AssertSingleDispatch()
end)

for _, Stage in ipairs({ "observer", "remote" }) do
    check("diagnostics distinguish a throwing " .. Stage .. " from a silently refused drop", function()
        local F = mainFixture()
        F.ServerAck = false
        local ErrorText = "fixture " .. Stage .. " failure"
        local LongError = string.rep("callback context / ", 12) .. ErrorText
        if Stage == "observer" then F.Drops.ChildAdded.Connect = function() error(LongError) end
        else F.OnDrop = function() error(LongError) end end
        F:Start()
        assert(F.Controller:IsBusy() and F.PickupStarts == 0)
        F:Advance(2.99)
        assert(F.Controller:IsBusy(), "Local drop failure changed the bounded pending-drop deadline")
        F:Advance(0.02)
        F:AssertIdle()
        F:AssertPreserved()
        local Result = F:AssertResult(true, false, true, false)
        assert(Result.DropStage == Stage and Result.DropCallAttempted == (Stage == "remote"),
            "Diagnostic result confused observer setup with an attempted remote call")
        assert(type(Result.DropError) == "string" and #Result.DropError <= 160 and Result.DropError:find(ErrorText, 1, true),
            "Diagnostic result lost the local exception")
        assert(Result.NativeReturned and Result.NativeReturned == Result.UseCompleted)
        F:AssertDropReason("item is still in inventory; drop was not observed")
        F:AssertDropReason("local " .. Stage .. " failure")
        assert(F.DropCalls == (Stage == "remote" and 1 or 0) and F.PickupStarts == 0)
        assert(#F.Diagnostics == 1 and F.Diagnostics[1]:find("[Abysall:InfiniteItems] Lockpick", 1, true)
            and F.Diagnostics[1]:find("drop=" .. Stage, 1, true) and F.Diagnostics[1]:find("finished=", 1, true),
            "Main did not emit the bounded result trace for F9 diagnostics")
        F:Advance(20)
        assert(F.Scheduler:Pending() == 0)
        F:AssertSingleDispatch()
    end)
end

check("Main exposes its controller and retains only the last eight scalar diagnostic results", function()
    local F = mainFixture()
    assert(F.Session.InfiniteItems == F.Controller and F.GameGlobals.Abysall.InfiniteItems == F.Controller,
        "Main's session alias did not expose its actual controller")
    local Results = {}
    local function DataOnly(Value, Seen)
        local Kind = type(Value)
        if Kind ~= "table" then
            assert(Kind == "nil" or Kind == "string" or Kind == "number" or Kind == "boolean",
                "Diagnostics retained executable or instance data: " .. Kind)
            return
        end
        assert(type(Value.IsA) ~= "function" and getmetatable(Value) == nil,
            "Diagnostics retained a mock Instance or its metatable")
        assert(not Seen[Value], "Diagnostics retained a cycle")
        Seen[Value] = true
        for Key, Child in pairs(Value) do
            assert(type(Key) == "string" or type(Key) == "number", "Diagnostics retained an object key")
            DataOnly(Child, Seen)
        end
        Seen[Value] = nil
    end
    for Index = 1, 12 do
        F.LockHost:SetAttribute("Locked", true)
        F.Lock.Enabled = true
        F.Tool.Parent = F.Character
        F.DropModel, F.Pickup, F.Returned = nil, nil, nil
        F:Start()
        F:Advance(0.2)
        F:AssertIdle()
        F:AssertPreserved()
        local Result = F:AssertResult(true, true, true, true)
        Results[Index] = Result
        assert(Result.NativeReturned == Result.UseCompleted and Result.NativeReturned
            and Result.DropCallAttempted and Result.DropStage == "returned" and Result.DropError == nil)
        assert(type(Result.Trace) == "table" and #Result.Trace > 0 and #Result.Trace <= 16)
        local Elapsed = 0
        for _, Entry in ipairs(Result.Trace) do
            assert(type(Entry.Event) == "string" and type(Entry.Milliseconds) == "number"
                and Entry.Milliseconds >= Elapsed, "Trace lost its event or monotonic elapsed milliseconds")
            Elapsed = Entry.Milliseconds
        end
        assert(Result.Trace[1].Milliseconds == 0 and Elapsed == 200,
            "Trace used cumulative clock time instead of this sequence's elapsed time")
        assert(#F.Controller.History == math.min(Index, 8) and F.Controller.History[#F.Controller.History] == Result)
        DataOnly(Result, {})
    end
    assert(F.Controller.History[1] == Results[5] and F.Controller.History[8] == Results[12],
        "History retained the wrong eight completed interactions")
    DataOnly(F.Controller.History, {})
    assert(F.DropCalls == 12 and F.LockStarts == 12 and F.PickupStarts == 12 and #F.Diagnostics == 0
        and #F.Notifications == 0 and F.Scheduler:Pending() == 0)
    F:Unload()
end)

check("lifecycle captures original identity and exposes starting, dropping, confirming and recovering", function()
    local F = pendingFixture()
    F.OnDrop = function()
        assert(F.Controller.Active.Phase == "dropping")
        F.Scheduler:After(0.4, function()
            F.Tool.Parent = nil
            F.DropModel, F.Pickup = F:MakeDrop()
        end)
    end
    F.RecoverOnPickup = false
    assert(F:Begin())
    local State = F.Controller.Active
    assert(State.Phase == "starting" and State.Name == "Lockpick" and State.ID == "requested-item")
    assert(not State.UseRequested and not State.UseCompleted and F.DropCalls == 0)
    assert(State.UseConnection and F.Lock.Triggered:Count() == 1)
    F:Settle()
    assert(State.Phase == "dropping" and State.UseRequested and State.UseCompleted)
    F:Advance(0.4)
    assert(State.Phase == "confirming" and F.PickupCalls == 0)
    F:Confirm()
    F:Settle()
    assert(State.Phase == "recovering" and F.PickupCalls == 1)
    F:Recover()
    F:Settle()
    F:AssertSuccess()
end)

check("manual hold is cancelled before native use and a delayed replicated drop", function()
    local F = fixture()
    F.ServerDelay = 1
    F.Lock.Holding = true
    F.Scheduler:After(0.15, function() if F.Lock.Holding then F.Raw(F.Lock) end end)
    F.OnDrop = function()
        F.Scheduler:After(0.8, function()
            F.Tool.Parent = nil
            F.DropModel, F.Pickup = F:MakeDrop()
        end)
    end
    F.HoldBegan:Fire(F.Lock)
    F:Settle()
    assert(not F.Lock.Holding and F.Lock.HoldsEnded > 0 and F.LockCalls == 1 and F.DropCalls == 1)
    F:Advance(0.8)
    assert(F.PickupCalls == 0 and F.Consumed == 0)
    F:Advance(0.2)
    F:AssertSuccess()
end)

for _, Missing in ipairs({ "nil return", "true return" }) do
    check("native without Triggered times out without drop: " .. Missing, function()
        local F = pendingFixture()
        F.EmitTriggered = false
        if Missing == "true return" then F.LockResult = true
        end
        F:Start()
        assert(F.LockStarts == 1 and F.LockReturns == 1 and F.DropCalls == 0 and F.Controller:IsBusy())
        F:Advance(2.9)
        assert(F.DropCalls == 0 and F.PickupCalls == 0)
        F:Advance(0.2)
        F:AssertIdle()
        F:AssertPreserved()
        F:AssertReported("missing native Triggered")
        F:AssertResult(false, false, true, false)
        F:EmitTrigger(F.Player)
        F:Advance(20)
        assert(F.DropCalls == 0 and F.LockStarts == 1 and F.PickupCalls == 0)
    end)
end

check("false native return without Triggered reports input failure without drop", function()
    local F = pendingFixture()
    F.EmitTriggered, F.LockResult = false, false
    F:Start()
    F:AssertIdle()
    F:AssertPreserved()
    F:AssertWarning("input failed")
    F:AssertResult(false, false, true, false)
    F:Advance(100)
    assert(F.DropCalls == 0 and F.PickupStarts == 0 and F.LockStarts == 1)
end)

for _, Who in ipairs({ "other player", "nil player" }) do
    check("per-prompt Triggered ignores " .. Who .. " before accepting local player", function()
        local F = pendingFixture()
        F.EmitTriggered = false
        F:Start()
        local Player = Who == "other player" and F:Node("Player", "OtherPlayer") or nil
        F:EmitTrigger(Player)
        F:Settle()
        assert(F.DropCalls == 0 and F:OwnsOriginal(), "Non-local Triggered initiated a drop")
        F:EmitTrigger(F.Player)
        F:Settle()
        assert(F.DropCalls == 1 and F.Tool.Parent == nil)
        F:EmitTrigger(F.Player)
        F:Settle()
        assert(F.DropCalls == 1, "Repeated Triggered dispatched another drop")
        complete(F)
    end)
end

check("a different prompt and the global service event cannot authorize a drop", function()
    local F = pendingFixture()
    F.EmitTriggered = false
    local Other = F:Node("ProximityPrompt", "UnlockPrompt", F.LockHost)
    F:Start()
    F:EmitTrigger(F.Player, Other)
    F.Triggered:Fire(F.Lock, F.Player)
    F:Settle()
    assert(F.DropCalls == 0)
    F:EmitTrigger(F.Player)
    F:Settle()
    complete(F)
end)

for _, Changed in ipairs({ "unequipped", "replacement Tool", "removed prompt" }) do
    check("deferred native use revalidates the original equipped item: " .. Changed, function()
        local F = pendingFixture()
        assert(F:Begin())
        if Changed == "unequipped" or Changed == "replacement Tool" then
            F.Tool.Parent = F.Backpack
            if Changed == "replacement Tool" then
                F:Node("Tool", "Lockpick", F.Character):SetAttribute("ID", "requested-item")
            end
        else F.Lock:Destroy() end
        F:Settle()
        F:Advance(10)
        assert(F.LockStarts == 0 and F.DropCalls == 0 and F.PickupCalls == 0,
            "Deferred native worker entered with changed original identity or prompt")
        F:AssertIdle()
    end)
end

for _, Confirmation in ipairs({ "Locked", "Opened", "destroyed prompt" }) do
    check("pickup requires observed server confirmation: " .. Confirmation, function()
        local F = pendingFixture()
        F:Start()
        assert(F.LockCalls == 1 and F.PickupCalls == 0 and not F.Pickup.Enabled)
        F:Advance(0.5)
        assert(F.PickupCalls == 0, "Elapsed time was treated as server confirmation")
        complete(F, Confirmation)
    end)
end

for _, Result in ipairs({ "nil", "true", "false" }) do
    check("accepted Triggered with " .. Result .. " return but no server ack is recovery with warning", function()
        local F = pendingFixture()
        if Result == "true" then F.LockResult = true
        elseif Result == "false" then
            F.LockResult, F.AfterTriggerDelay = false, 0 -- Accept the deferred drop before the input fails.
        end
        F:Start()
        if Result ~= "false" then
            F:Advance(2.9)
            assert(F.PickupCalls == 0 and F.Controller:IsBusy())
            F:Advance(0.2)
            F:AssertWarning("unlock was not observed")
        else
            F:AssertWarning("input failed")
        end
        F:AssertIdle()
        F:AssertPreserved()
        F:AssertResult(true, false, true, false)
        assert(F.LockHost:GetAttribute("Locked") == true and F.ServerAcks == 0 and F.PickupCalls == 1)
        assert(not pcall(function() F:AssertSuccess() end), "Retention warning was marked as success")
        F:Advance(20)
        F:AssertSingleDispatch()
    end)
end

check("native failure after Triggered but before deferred drop sends no remote and starts no recovery", function()
    for _, Failure in ipairs({ "false return", "throw" }) do
        local F = pendingFixture()
        if Failure == "false return" then F.LockResult = false else F.LockThrowsAfter = true end
        F:Start()
        F:AssertIdle()
        F:AssertPreserved()
        F:AssertWarning("input failed")
        F:AssertResult(true, false, true, false)
        assert(F.DropCalls == 0 and F.PickupStarts == 0 and F.LockStarts == 1,
            "Failed native input sent its still-queued drop: " .. Failure)
        F:Advance(100)
        assert(F.Scheduler:Pending() == 0)
        F:AssertSingleDispatch()
    end
end)

check("server confirmation waits for a yielding native call to return before pickup", function()
    local F = fixture()
    F.AfterTriggerDelay = 0.8
    F:Start()
    F:Advance(0.2)
    assert(F.ServerAcks == 1 and F.LockReturns == 0 and F.PickupCalls == 0 and F.Controller:IsBusy())
    F:Advance(0.6)
    F:AssertSuccess()
end)

for _, Stage in ipairs({ "before Triggered", "after Triggered" }) do
    check("native hang " .. Stage .. " is cancelled before recovery and cannot complete later", function()
        local F = fixture()
        if Stage == "before Triggered" then F.LockDelay, F.ServerAck = 60, false
        else F.AfterTriggerDelay = 60 end
        F.OnPickup = function()
            assert(F.Scheduler.CancelCount > 0, "Pickup ran before cancellation of the suspended use worker")
            F:Recover()
        end
        F:Start()
        F:Advance(0.3)
        assert(F.PickupCalls == 0 and F.LockReturns == 0)
        F:Advance(2.8)
        F:AssertIdle()
        F:AssertPreserved()
        F:AssertReported("blocked native use")
        assert(F.Scheduler.CancelCount > 0)
        if Stage == "before Triggered" then
            assert(F.DropCalls == 0 and F.PickupCalls == 0)
            F:AssertResult(false, false, true, false)
        else
            assert(F.DropCalls == 1 and F.PickupCalls == 1 and F.ServerAcks == 1)
            assert(F:AssertResult(true, true, true, false).Message ~= nil,
                "Observed unlock hid an incomplete native worker")
        end
        F:Advance(100)
        assert(F.LockReturns == 0 and F.Scheduler:Pending() == 0)
        F:AssertSingleDispatch()
    end)
end

for _, Mode in ipairs({ "explicit immediate consumption", "zero-delay authoritative validation" }) do
    check("preservation failure is reported for " .. Mode .. " before Triggered", function()
        local F = fixture()
        if Mode == "explicit immediate consumption" then F.ConsumeBeforeTrigger = true
        else F.ServerDelay = 0 end
        F:Start()
        F:Advance(7)
        assert(F.Consumed == 1 and F.Tool.Parent == nil and F.DropCalls == 0 and F.PickupCalls == 0,
            "Controller dropped, recreated or replayed an authoritatively consumed Tool")
        F:AssertIdle()
        F:AssertWarning("preserv")
        F:AssertResult(true, Mode == "zero-delay authoritative validation", false, false)
        assert(not pcall(function() F:AssertSuccess() end), "Consumed item was marked as preserved")
        F:Advance(100)
        F:AssertSingleDispatch()
    end)
end

check("server consumption without any Triggered event cannot be marked as preserved", function()
    local F = fixture()
    F.EmitTriggered = false
    F:Start()
    F:Advance(0.2)
    assert(F.Consumed == 1 and F.ServerAcks == 1 and F.DropCalls == 0 and F.PickupStarts == 0)
    F:AssertIdle()
    F:AssertWarning("preserv")
    F:AssertResult(false, true, false, false)
    F:Advance(100)
    F:AssertSingleDispatch()
end)

check("a Triggered event before the native request cannot initiate the drop", function()
    local F = pendingFixture()
    assert(F:Begin())
    F:EmitTrigger(F.Player)
    assert(F.DropCalls == 0 and not F.Controller.Active.UseRequested)
    F:Settle()
    assert(F.LockStarts == 1 and F.DropCalls == 1)
    complete(F)
end)

check("a long native hold has time to trigger before the starting deadline", function()
    local F = fixture()
    F:SetToggle("InstantPrompts", false)
    F.Lock:SetAttribute("HoldDuration_Old", 4)
    F.Functions.RefreshInfinitePromptHolds()
    F.LockDelay = 4
    F:Start()
    F:Advance(3.1)
    assert(F.Controller:IsBusy() and F.LockStarts == 1 and F.DropCalls == 0)
    F:Advance(0.9)
    assert(F.LockCalls == 1 and F.DropCalls == 1 and F.PickupCalls == 0)
    F:Advance(0.2)
    F:AssertSuccess()
end)

for _, Timing in ipairs({ "before Triggered", "after Triggered before match" }) do
    check("destroyed unlock prompt " .. Timing .. " waits for the yielding use worker", function()
        local F = pendingFixture()
        F.AfterTriggerDelay = 0.8
        F.OnLock = function() F.Lock:Destroy() end
        if Timing == "before Triggered" then
            F.OnLockStart = function() F.Lock:Destroy() end
        else
            F.OnDrop = function()
                F.Scheduler:After(0.3, function()
                    F.Tool.Parent = nil
                    F.DropModel, F.Pickup = F:MakeDrop()
                end)
            end
        end
        F:Start()
        F:Advance(0.3)
        assert(F.LockReturns == 0 and F.PickupStarts == 0 and F.Controller:IsBusy(),
            "Prompt disappearance allowed pickup before native completion")
        F:Advance(0.5)
        assert(F.LockReturns == 1 and F.PickupStarts == 1 and F.Consumed == 0)
        F:AssertIdle()
        F:AssertPreserved()
        F:AssertResult(true, true, true, true)
        F:Advance(100)
        F:AssertSingleDispatch()
    end)
end

for _, Clone in ipairs({ false, true }) do
    for _, Remaining in ipairs({ 3, 2 }) do
        check("numeric durability " .. Remaining .. " on returned " .. (Clone and "clone" or "original"), function()
            local F = fixture()
            F.Tool:SetAttribute("Durability", 3)
            F.OnPickup = function()
                F:Recover(Clone):SetAttribute("Durability", Remaining)
            end
            F:Start()
            F:Advance(0.2)
            F:AssertIdle()
            F:AssertPreserved()
            if Remaining == 3 then
                F:AssertSuccess()
            else
                F:AssertWarning("durability changed")
                assert(F:AssertResult(true, true, true, false).Message ~= nil)
                assert(not pcall(function() F:AssertSuccess() end), "Durability loss was marked as preservation")
            end
            F:Advance(100)
            F:AssertSingleDispatch()
        end)
    end
end

check("cancelling a native hold cannot turn a release Triggered event into a late drop", function()
    local F = pendingFixture()
    F.LockDelay = 60
    F:Start()
    F.Lock.OnHoldEnd = function() F:EmitTrigger(F.Player) end
    F.Controller:Cancel(true)
    F:Settle()
    F:AssertIdle()
    F:AssertPreserved()
    assert(F.TriggerEmits > 0 and F.DropCalls == 0 and F.PickupStarts == 0)
    F:Advance(100)
    assert(F.LockCalls == 0 and F.Scheduler:Pending() == 0)
end)

for _, Failure in ipairs({ "before Triggered", "after Triggered", "drop remote", "drop remote after replication", "pickup" }) do
    check("throwing " .. Failure .. " reports failure with no retry", function()
        local F = pendingFixture()
        if Failure == "before Triggered" then F.LockThrows = true
        elseif Failure == "after Triggered" then F.LockThrowsAfter, F.AfterTriggerDelay = true, 0
        elseif Failure == "drop remote" then F.OnDrop = function() error("drop failed") end
        elseif Failure == "drop remote after replication" then
            F.OnDrop = function()
                F.Tool.Parent = nil
                F.DropModel, F.Pickup = F:MakeDrop()
                error("remote failed after acceptance")
            end
        else F.PickupThrows = true end
        F:Start()
        if Failure == "pickup" then F:Confirm(); F:Settle() end
        F:Advance(7)
        F:AssertIdle()
        F:AssertReported(Failure)
        F:AssertSingleDispatch()
        if Failure == "before Triggered" then assert(F.DropCalls == 0 and F.PickupStarts == 0)
        elseif Failure == "drop remote" then assert(F.DropCalls == 1 and F.PickupStarts == 0)
        else assert(F.DropCalls == 1 and F.PickupStarts == 1) end
        if Failure ~= "pickup" then F:AssertPreserved() end
        F:Advance(100)
        F:AssertSingleDispatch()
    end)
end

check("synchronous ChildAdded excludes old drops and immediately matches the new root", function()
    local F = pendingFixture()
    local Existing, ExistingPickup = F:MakeDrop()
    F:Start()
    assert(F.Controller.Active.Drop == F.DropModel and F.LockCalls == 1 and F.PickupCalls == 0)
    local DropAt
    for _, Event in ipairs(F.Events) do if Event.Kind == "drop" then DropAt = Event.At end end
    assert(DropAt == 0, "Same-turn deferred drop was delayed")
    complete(F)
    assert(F.Events[#F.Events].Prompt ~= ExistingPickup and Existing.Parent == F.Drops)
end)

check("parts, pickup prompt and original departure independently gate drop confirmation", function()
    local F = pendingFixture()
    F.OnDrop = function() F.DropModel = F:MakeDrop({ NoPart = true, NoPrompt = true }) end
    F:Start()
    F:Advance(0.6)
    local Part = F:Node("Part", "Handle", F.DropModel)
    Part.Position = vector(4)
    F:Advance(0.6)
    assert(F.Controller.Active.Drop == nil and F.PickupCalls == 0)
    F.Pickup = F:Node("ProximityPrompt", "ModulePrompt", Part)
    F:Advance(0.6)
    assert(F.Controller.Active.Drop == nil and F.LockCalls == 1, "Original still owned but drop was confirmed")
    F.Tool.Parent = nil
    F:Settle()
    assert(F.Controller.Active.Drop == F.DropModel and F.PickupCalls == 0)
    complete(F)
end)

for _, Shape in ipairs({
    { Label = "Tool with inherited PrimaryPart", Class = "Tool" },
    { Label = "Tool with Handle and no PrimaryPart", Class = "Tool", NoPrimary = true },
    { Label = "Tool with another BasePart", Class = "Tool", NoPrimary = true, PartName = "Grip" },
    { Label = "BasePart", Class = "Part" },
    { Label = "Model without PrimaryPart", Class = "Model", NoPrimary = true },
    { Label = "Folder wrapping a Tool", Class = "Tool", Wrapper = "Folder" },
    { Label = "Model wrapping a Tool", Class = "Tool", Wrapper = "Model" },
    { Label = "Folder wrapping a Model", Class = "Model", Wrapper = "Folder" },
    { Label = "Folder wrapping a BasePart", Class = "Part", Wrapper = "Folder" },
}) do
    check("matching and recovery support " .. Shape.Label, function()
        local F = pendingFixture()
        local Item
        F.OnDrop = function()
            F.Tool.Parent = nil
            local Part
            F.DropModel, F.Pickup, Part, Item = F:MakeDrop(Shape)
        end
        F:Start()
        if Shape.Class == "Tool" then
            assert(Item:IsA("Tool") and Item:IsA("BackpackItem") and Item:IsA("Model") and Item:IsA("PVInstance"))
            assert((Item.PrimaryPart == nil) == (Shape.NoPrimary == true), "Incorrect Tool inheritance fixture")
        end
        assert(F.Controller.Active.Drop == F.DropModel and F.PickupCalls == 0 and not F.Pickup.Enabled)
        complete(F)
        assert(F.Events[#F.Events].Prompt == F.Pickup)
    end)
end

check("new drop renamed after ChildAdded is reconsidered on Heartbeat", function()
    local F = pendingFixture()
    F.OnDrop = function()
        F.Tool.Parent = nil
        F.DropModel, F.Pickup = F:MakeDrop({ Name = "PendingReplication" })
    end
    F:Start()
    F:Advance(0.4)
    assert(F.Controller.Active.Drop == nil)
    F.DropModel.Name = F.Tool.Name
    F:Settle()
    assert(F.Controller.Active.Drop == F.DropModel)
    complete(F)
end)

check("new wrapper gains its named Tool, prompt and Handle ID after ChildAdded", function()
    local F = pendingFixture()
    F.OnDrop = function() F.DropModel = F:Node("Folder", "PendingDrop", F.Drops) end
    F:Start()
    F:Advance(0.4)
    local Item = F:Node("Tool", F.Tool.Name, F.DropModel)
    local Part = F:Node("Part", "Handle", Item)
    Part.Position = vector(4)
    F.Pickup = F:Node("ProximityPrompt", "ModulePrompt", Part)
    F:Advance(0.4)
    assert(F.Controller.Active.Drop == nil, "Wrapper bypassed original ownership")
    Part:SetAttribute("ID", F.Tool:GetAttribute("ID"))
    F.Tool.Parent = nil
    F:Settle()
    assert(F.Controller.Active.Drop == F.DropModel)
    complete(F)
end)

check("conflicting Handle ID may replicate into an exact ID before the deadline", function()
    local F = pendingFixture()
    local Part
    F.OnDrop = function()
        F.DropModel, F.Pickup, Part = F:MakeDrop({ ID = false })
        Part:SetAttribute("ID", "pending-item")
        F.Tool.Parent = nil
    end
    F:Start()
    F:Advance(0.4)
    assert(F.Controller.Active.Drop == nil)
    Part:SetAttribute("ID", F.Tool:GetAttribute("ID"))
    F:Settle()
    assert(F.Controller.Active.Drop == F.DropModel)
    complete(F)
end)

for _, Location in ipairs({ "root", "named Tool", "pickup", "handle" }) do
    check("normalized exact ID on " .. Location .. " outranks a missing-ID drop", function()
        local F = pendingFixture()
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
        F:Start()
        assert(F.Controller.Active.Drop == F.DropModel)
        complete(F)
        assert(F.Events[#F.Events].Prompt == F.Pickup and Other.Parent == F.Drops)
    end)
end

check("numeric dropped ID matches the original string ID", function()
    local F = pendingFixture()
    F.Tool:SetAttribute("ID", "742")
    F.OnDrop = function()
        F.DropModel, F.Pickup = F:MakeDrop({ ID = 742 })
        F.Tool.Parent = nil
    end
    F:Start()
    assert(F.Controller.Active.Drop == F.DropModel)
    complete(F)
end)

check("unique missing-ID drop waits for original departure from Character and Backpack", function()
    local F = pendingFixture()
    F.OnDrop = function() F.DropModel, F.Pickup = F:MakeDrop({ ID = false }) end
    F:Start()
    F:Advance(0.4)
    assert(F.Controller.Active.Drop == nil)
    F.Tool.Parent = F.Backpack
    F:Advance(0.4)
    assert(F.Controller.Active.Drop == nil, "Backpack ownership falsely confirmed a missing-ID drop")
    F.Tool.Parent = nil
    F:Settle()
    assert(F.Controller.Active.Drop == F.DropModel)
    complete(F)
end)

for _, ID in ipairs({ false, "requested-item" }) do
    check("matching new roots remain ambiguous until one remains, ID=" .. tostring(ID), function()
        local F = pendingFixture()
        local Other
        F.OnDrop = function()
            F.DropModel, F.Pickup = F:MakeDrop({ ID = ID })
            Other = F:MakeDrop({ ID = ID })
            F.Tool.Parent = nil
        end
        F:Start()
        F:Advance(0.4)
        assert(F.Controller.Active.Drop == nil and F.PickupCalls == 0)
        Other:Destroy()
        F:Settle()
        assert(F.Controller.Active.Drop == F.DropModel)
        complete(F)
    end)
    check("old same-name root never confirms the new drop, ID=" .. tostring(ID), function()
        local F = pendingFixture()
        local Existing, ExistingPickup = F:MakeDrop({ ID = ID })
        F.OnDrop = function() F.Tool.Parent = nil end
        F:Start()
        F:Advance(2.75)
        assert(F.Controller:IsBusy() and F.PickupCalls == 0)
        F:Advance(0.25)
        assert(F.LockStarts == 1 and F.PickupCalls == 0 and Existing.Parent == F.Drops and ExistingPickup.Enabled)
        F:AssertDropReason("no new drop replicated")
        F:AssertIdle()
    end)
end

check("wrong name, conflicting ID, distant and disabled new drops cannot be recovered", function()
    local F = pendingFixture()
    F.OnDrop = function()
        F:MakeDrop({ Name = "SkeletonKey" })
        F:MakeDrop({ ID = "someone-else" })
        F:MakeDrop({ Distance = 30.01 })
        F:MakeDrop({ Enabled = false })
        F.Tool.Parent = nil
    end
    F:Start()
    F:Advance(3.1)
    assert(F.LockCalls == 1 and F.PickupCalls == 0)
    F:AssertReported("invalid matching candidates")
    F:AssertIdle()
end)

for _, Location in ipairs({ "root", "pickup", "handle" }) do
    check("explicit conflicting ID on " .. Location .. " rejects an otherwise matching drop", function()
        local F = pendingFixture()
        F.OnDrop = function()
            local Part
            F.DropModel, F.Pickup, Part = F:MakeDrop()
            local Owners = { root = F.DropModel, pickup = F.Pickup, handle = Part }
            Owners[Location]:SetAttribute("ID", "someone-else")
            F.Tool.Parent = nil
        end
        F:Start()
        F:Advance(3)
        assert(F.PickupCalls == 0)
        F:AssertDropReason("drop ID conflicts with the requested item")
        F:AssertIdle()
    end)
end

for _, Location in ipairs({ "Handle", "inner Folder", "outer wrapper" }) do
    check("deeply nested Tool recovers with its pickup on " .. Location, function()
        local F = pendingFixture()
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
        F:Start()
        assert(F.Controller.Active.Drop == F.DropModel and not F.Pickup.Enabled)
        complete(F)
    end)
end

for _, Invalid in ipairs({ "same-name Folder", "partial Tool name" }) do
    check("a wrapper cannot match " .. Invalid, function()
        local F = pendingFixture()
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
        F:Start()
        F:Advance(3)
        assert(F.PickupCalls == 0)
        F:AssertReported(Invalid)
        F:AssertIdle()
    end)
end

for _, ID in ipairs({ false, "requested-item" }) do
    check("sibling same-name Tools within a new wrapper stay ambiguous, ID=" .. tostring(ID), function()
        local F = pendingFixture()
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
        F:Start()
        F:Advance(0.5)
        assert(F.Controller.Active.Drop == nil and F.Pickup.Enabled and OtherPickup.Enabled)
        F:Advance(2.5)
        assert(F.PickupCalls == 0 and F.DropModel.Parent == F.Drops)
        F:AssertReported("ambiguous sibling items")
        F:AssertIdle()
    end)
end

check("a named Tool cannot borrow a different-name sibling's pickup", function()
    local F = pendingFixture()
    local OtherPickup
    F.OnDrop = function()
        F.DropModel = F:MakeDrop({ Class = "Tool", Wrapper = "Folder", NoPrompt = true })
        local Other = F:Node("Tool", "SkeletonKey", F.DropModel)
        local Part = F:Node("Part", "Handle", Other)
        Part.Position = vector(4)
        OtherPickup = F:Node("ProximityPrompt", "ModulePrompt", Part)
        F.Tool.Parent = nil
    end
    F:Start()
    F:Advance(0.5)
    assert(F.Controller.Active.Drop == nil and OtherPickup.Enabled)
    F:Advance(2.5)
    assert(F.PickupCalls == 0 and OtherPickup.Enabled and F.DropModel.Parent == F.Drops)
    F:AssertDropReason("waiting for the pickup prompt")
    F:AssertIdle()
end)

check("a disabled pickup is reconsidered when replication enables it", function()
    local F = pendingFixture()
    F.OnDrop = function()
        F.Tool.Parent = nil
        F.DropModel, F.Pickup = F:MakeDrop({ Enabled = false })
    end
    F:Start()
    F:Advance(0.6)
    assert(F.Controller.Active.Drop == nil)
    F.Pickup.Enabled = true
    F:Settle()
    assert(F.Controller.Active.Drop == F.DropModel)
    complete(F, "Opened")
end)

check("the exact original Tool can be reparented into Drops and recovered", function()
    local F = pendingFixture()
    local Part = F:Node("Part", "Handle", F.Tool)
    Part.Position = vector(4)
    local Pickup = F:Node("ProximityPrompt", "ModulePrompt", Part)
    F.OnDrop = function()
        F.DropModel, F.Pickup = F.Tool, Pickup
        F.Tool.Parent = F.Drops
    end
    F:Start()
    assert(F.Tool.Parent == F.Drops and F.Controller.Active.Drop == F.Tool)
    complete(F)
    assert(F.Returned == F.Tool and F.Tool.Parent == F.Backpack)
end)

check("Heartbeat discovers a missed ChildAdded root and waits for late parts, prompt and ID", function()
    local F = pendingFixture()
    F.Drops.ChildAdded.Suppressed = true
    F.OnDrop = function()
        F.Tool.Parent = nil
        F.DropModel = F:MakeDrop({ ID = "replication-pending", NoPart = true, NoPrompt = true })
    end
    F:Start()
    F:Advance(0.4)
    assert(F.Controller.Active.Drop == nil and F.PickupStarts == 0)
    local Part = F:Node("Part", "Handle", F.DropModel)
    Part.Position = vector(4)
    F:Advance(0.4)
    assert(F.Controller.Active.Drop == nil, "Incomplete root bypassed its missing pickup prompt")
    F.Pickup = F:Node("ProximityPrompt", "ModulePrompt", Part)
    F:Advance(0.4)
    assert(F.Controller.Active.Drop == nil, "Late prompt bypassed a conflicting ID")
    F.DropModel:SetAttribute("ID", F.Tool:GetAttribute("ID"))
    F:Settle()
    assert(F.Controller.Active.Drop == F.DropModel, "Polling never discovered the undelivered root event")
    complete(F)
end)

check("Drops replacement during native hold snapshots the live folder at Triggered", function()
    local F = pendingFixture()
    local Known, KnownPickup = F:MakeDrop({ ID = false })
    local OriginalFolder = F.Drops
    F.LockDelay = 0.8
    F.OnDrop = function()
        F.Tool.Parent = nil
        -- This root was known at Begin, but was absent from the live folder's
        -- request-time snapshot. Moving it now must not make it a fresh drop.
        Known.Parent = F.Drops
        F.DropModel, F.Pickup = F:MakeDrop({ ID = false })
    end
    F:Start()
    assert(F.LockStarts == 1 and F.DropCalls == 0)
    F:Advance(0.2)
    F:ReplaceDrops()
    local Existing, ExistingPickup = F:MakeDrop()
    assert(F.Environment.Drops == OriginalFolder, "Fixture stopped exercising Main's stale cached Drops reference")
    F:Advance(0.6)
    assert(F.DropCalls == 1 and F.Controller.Active.Drop == F.DropModel,
        "Request used the Begin-time folder or adopted an entry present before Triggered")
    F:AssertDropListeners(F.Drops)
    complete(F)
    assert(Known.Parent == F.Drops and KnownPickup.Enabled and Existing.Parent == F.Drops and ExistingPickup.Enabled,
        "A pre-request item was picked up or had its prompt changed")
    assert(F.Controller.LastResult.DropsFolderChanges == 0,
        "Pre-request replacement was counted as a post-request folder change")
end)

for _, Identity in ipairs({ "original Tool without ID", "normalized exact ID" }) do
    check("a pending drop recovers in replacement Drops by " .. Identity, function()
        local F = pendingFixture()
        F.Tool:SetAttribute("ID", if Identity == "normalized exact ID" then 742 else nil)
        F.OnDrop = function() F.Tool.Parent = nil end
        F:Start()
        local OriginalFolder = F.Drops
        F:Advance(0.4)
        F:ReplaceDrops()
        if Identity == "original Tool without ID" then
            local Part = F:Node("Part", "Handle", F.Tool)
            Part.Position = vector(4)
            F.DropModel, F.Pickup = F.Tool, F:Node("ProximityPrompt", "ModulePrompt", Part)
            F.Tool.Parent = F.Drops
        else F.DropModel, F.Pickup = F:MakeDrop({ ID = "742" }) end
        -- No listener existed in this folder when the root appeared.
        F:Settle()
        assert(F.Controller.Active.Drop == F.DropModel and not F.Pickup.Enabled,
            "Strong identity in the current folder did not confirm the pending request")
        assert(F.Environment.Drops == OriginalFolder)
        F:AssertDropListeners(F.Drops)
        F:AssertPickupGated(F.Pickup)
        complete(F)
        local Result = F.Controller.LastResult
        assert(Result.DropRequested and Result.DropObserved and Result.DropsFolderChanges == 1)
        F.Options.AutoInteractIgnoreList.Value["Dropped Items"] = true
        local Ignored, IgnoredPickup = F:MakeDrop({ Name = "SkeletonKey", ID = "unrelated" })
        F.Functions.TriggerPrompt(IgnoredPickup)
        assert(F.PickupStarts == 1 and Ignored.Parent == F.Drops and IgnoredPickup.Enabled,
            "Main's idle Auto Interact ignore used its cached old Drops folder")
    end)
end

for _, Case in ipairs({
    { Label = "name-only root without ID", ID = false, Reason = "identity" },
    { Label = "explicit wrong-ID root", ID = "someone-else", Reason = "ID conflicts" },
}) do
    check("replacement Drops rejects a fresh " .. Case.Label, function()
        local F = pendingFixture()
        F.OnDrop = function() F.Tool.Parent = nil end
        F:Start()
        local State, Deadline = F.Controller.Active, F.Controller.Active.Deadline
        F:Advance(0.5)
        F:ReplaceDrops()
        F.DropModel, F.Pickup = F:MakeDrop({ ID = Case.ID })
        F:Settle()
        assert(State.Phase == "dropping" and State.Deadline == Deadline and State.Drop == nil)
        F:Confirm()
        F:Advance(2.5)
        F:AssertIdle()
        F:AssertDropReason(Case.Reason)
        if Case.ID == false then F:AssertWarning("changed") end
        F:AssertResult(true, true, false, false)
        assert(F.DropCalls == 1 and F.PickupStarts == 0 and F.Pickup.Enabled and F.DropModel.Parent == F.Drops)
        F:Advance(20)
        F:AssertSingleDispatch()
    end)
end

check("pre-request roots moved to replacement Drops stay excluded with exact and missing IDs", function()
    local F = pendingFixture()
    local OldExact, ExactPickup = F:MakeDrop()
    local OldMissing, MissingPickup = F:MakeDrop({ ID = false })
    F.OnDrop = function() F.Tool.Parent = nil end
    F:Start()
    F:ReplaceDrops()
    OldExact.Parent, OldMissing.Parent = F.Drops, F.Drops
    F:Settle()
    F:Confirm()
    F:Advance(3)
    F:AssertIdle()
    F:AssertResult(true, true, false, false)
    assert(F.PickupStarts == 0 and ExactPickup.Enabled and MissingPickup.Enabled,
        "Folder movement made a known old item eligible for pickup")
    assert(OldExact.Parent == F.Drops and OldMissing.Parent == F.Drops and F.Returned == nil)
    F:AssertSingleDispatch()
end)

check("a deferred ChildAdded callback from detached Drops cannot poison current candidates", function()
    local F = pendingFixture()
    local OldRoot, OldPickup
    F.Drops.ChildAdded.Deferred = true
    F.OnDrop = function()
        F.Tool.Parent = nil
        OldRoot, OldPickup = F:MakeDrop({ ID = false })
        F:ReplaceDrops()
        F.Controller:Step() -- Disconnect the old folder before its queued callback gets a turn.
        assert(F.Controller.Active.Candidates[OldRoot] == nil)
    end
    F:Start()
    assert(F.Controller.Active.Candidates[OldRoot] == nil,
        "An already queued callback reinserted a root from its detached folder")
    F:AssertDropListeners(F.Drops)
    F.DropModel, F.Pickup = F:MakeDrop()
    F:Settle()
    assert(F.Controller.Active.Drop == F.DropModel and OldPickup.Enabled)
    complete(F)
    assert(OldRoot.Parent ~= F.Drops and OldPickup.Enabled)
end)

check("a missing Drops folder detaches its listener and can resume a pending request", function()
    local F = pendingFixture()
    F.OnDrop = function() F.Tool.Parent = nil end
    F:Start()
    local State, Deadline = F.Controller.Active, F.Controller.Active.Deadline
    F.Drops.Parent = nil
    F:Advance(0.6)
    F:AssertDropListeners(nil)
    assert(State.Phase == "dropping" and State.Deadline == Deadline and F.DropCalls == 1)
    F:ReplaceDrops()
    F.DropModel, F.Pickup = F:MakeDrop()
    F:Settle()
    assert(F.Controller.Active.Drop == F.DropModel and F.PickupStarts == 0)
    F:AssertDropListeners(F.Drops)
    F:AssertPickupGated(F.Pickup)
    complete(F)
    assert(F.Controller.LastResult.DropsFolderChanges == 2)
end)

check("departed candidates are pruned and folder churn cannot extend the drop deadline", function()
    local F = pendingFixture()
    F.OnDrop = function() F.Tool.Parent = nil end
    F:Start()
    local State, Deadline = F.Controller.Active, F.Controller.Active.Deadline
    for _ = 1, 3 do
        local Departed = F:MakeDrop({ Name = "SkeletonKey" })
        Departed:Destroy()
        F:Advance(0.8)
        assert(State.Candidates[Departed] == nil, "Departed roots accumulated in the candidate set")
        F:ReplaceDrops()
        F:Settle()
        assert(State.Phase == "dropping" and State.Deadline == Deadline,
            "Folder reconciliation restarted the accepted drop deadline")
        F:AssertDropListeners(F.Drops)
    end
    F:Advance(0.59)
    assert(F.Controller:IsBusy() and F.DropCalls == 1)
    F:Advance(0.02)
    F:AssertIdle()
    F:AssertDropReason("changed")
    F:Advance(20)
    F:AssertSingleDispatch()
    assert(F.DropCalls == 1 and F.PickupStarts == 0)
end)

check("a selected exact-ID root moved to new Drops still waits for native completion and unlock", function()
    local F = pendingFixture()
    F.AfterTriggerDelay = 0.8
    F:Start()
    local State, Deadline = F.Controller.Active, F.Controller.Active.Deadline
    assert(State.Drop == F.DropModel and not F.Pickup.Enabled)
    F:ReplaceDrops()
    F.DropModel.Parent = F.Drops
    F:Advance(0.2)
    assert(State.Deadline == Deadline and State.Phase == "confirming" and F.PickupStarts == 0,
        "Folder movement bypassed the unresolved lock")
    F:AssertDropListeners(F.Drops)
    F:Confirm()
    F:Advance(0.4)
    assert(F.LockReturns == 0 and F.PickupStarts == 0 and State.Phase == "confirming",
        "Observed unlock bypassed the pending native use after folder movement")
    F:Advance(0.2)
    F:AssertSuccess()
    F:Advance(20)
    F:AssertSingleDispatch()
end)

check("selected drops refuse missing or conflicting identity after a folder switch", function()
    for _, Mode in ipairs({ "moved missing-ID root", "new wrong-ID clone" }) do
        local F = pendingFixture()
        F.OnDrop = function()
            F.Tool.Parent = nil
            local ID = if Mode == "moved missing-ID root" then false else "requested-item"
            F.DropModel, F.Pickup = F:MakeDrop({ ID = ID })
        end
        F:Start()
        local Selected, SelectedPickup = F.DropModel, F.Pickup
        assert(F.Controller.Active.Drop == Selected and not SelectedPickup.Enabled)
        F:ReplaceDrops()
        local Clone, ClonePickup
        if Mode == "moved missing-ID root" then Selected.Parent = F.Drops
        else Clone, ClonePickup = F:MakeDrop({ ID = "someone-else" }) end
        F:Settle()
        F:Confirm()
        F:Settle()
        F:Advance(7)
        F:AssertIdle()
        F:AssertResult(true, true, false, false)
        assert(F.PickupStarts == 0 and SelectedPickup.Enabled and F.Returned == nil,
            "Selected drop silently changed identity: " .. Mode)
        if Clone then assert(Clone.Parent == F.Drops and ClonePickup.Enabled) end
        F:AssertSingleDispatch()
    end
end)

for _, Timing in ipairs({ "before confirmation", "before deferred pickup" }) do
    check("selected exact-ID replacement recovers once " .. Timing, function()
        local F = pendingFixture()
        F:Start()
        local State, Selected, SelectedPickup = F.Controller.Active, F.DropModel, F.Pickup
        if Timing == "before deferred pickup" then
            F:Confirm()
            F.Controller:Step()
            assert(State.Phase == "recovering" and State.PickupSent and F.PickupStarts == 0)
        end
        local Deadline = State.Deadline
        F:ReplaceDrops()
        Selected:Destroy()
        F.DropModel, F.Pickup = F:MakeDrop()
        if Timing == "before confirmation" then
            F:Settle()
            assert(State.Phase == "confirming" and State.Deadline == Deadline and F.PickupStarts == 0)
            F:Confirm()
        end
        F:Settle()
        F:AssertSuccess()
        assert(State.Deadline == (Timing == "before confirmation" and F.Scheduler.Now + 3 or Deadline),
            "Folder selection restarted the recovery timeout")
        assert(State.Drop == F.DropModel and SelectedPickup.Enabled and F.Pickup.Enabled,
            "Replacement recovery left the old or current pickup disabled")
        F:AssertDropListeners(nil)
        F:Advance(20)
        F:AssertSingleDispatch()
    end)
end

for _, Restored in ipairs({ "same folder", "replacement folder", "never" }) do
    check("queued pickup tolerates a missing Drops folder: " .. Restored, function()
        local F = pendingFixture()
        F:Start()
        F:Confirm()
        F.Controller:Step()
        local State, OriginalFolder, Selected = F.Controller.Active, F.Drops, F.DropModel
        local Deadline = State.Deadline
        assert(State.PickupSent and F.PickupStarts == 0)
        OriginalFolder.Parent = nil
        F:Settle()
        assert(F.Controller.Active == State and not State.PickupSent and State.Deadline == Deadline,
            "Temporary folder removal ended recovery or changed its deadline")
        F:AssertDropListeners(nil)
        F:Advance(1)
        assert(F.PickupStarts == 0 and F.Controller.Active == State)
        if Restored == "same folder" then
            OriginalFolder.Parent = F.World
        elseif Restored == "replacement folder" then
            F:ReplaceDrops()
            Selected.Parent = F.Drops
        end
        if Restored == "never" then
            F:Advance(1.99)
            assert(F.Controller:IsBusy() and State.Deadline == Deadline)
            F:Advance(0.02)
            F:AssertIdle()
            F:AssertResult(true, true, false, false)
            F:AssertWarning("folder changed")
            assert(F.PickupStarts == 0 and F.Pickup.Enabled)
        else
            F:Settle()
            F:AssertSuccess()
            assert(State.Deadline == Deadline and F.PickupCalls == 1)
        end
        F:Advance(20)
        F:AssertDropListeners(nil)
        F:AssertSingleDispatch()
    end)
end

check("a yielding native pickup is never replayed for a replacement folder", function()
    local F = pendingFixture()
    F.PickupDelay = 0.8
    F:Start()
    F:Confirm()
    F:Settle()
    assert(F.PickupStarts == 1 and F.PickupCalls == 0)
    local Selected, SelectedPickup = F.DropModel, F.Pickup
    F:ReplaceDrops()
    local Clone, ClonePickup = F:MakeDrop()
    F:Advance(0.4)
    assert(F.PickupStarts == 1 and F.PickupCalls == 0 and F.Controller:IsBusy())
    F:Advance(0.4)
    F:AssertSuccess()
    assert(SelectedPickup.Enabled and ClonePickup.Enabled and Clone.Parent == F.Drops)
    assert(Selected.Parent == nil, "Fixture did not complete the original pickup")
    F:Advance(20)
    F:AssertSingleDispatch()
end)

check("missing Drops is revalidated before deferred use and again after a native hold", function()
    for _, Timing in ipairs({ "deferred use", "native hold" }) do
        local F = pendingFixture()
        if Timing == "native hold" then F.LockDelay = 0.5 end
        assert(F:Begin())
        if Timing == "native hold" then F:Settle() end
        F.Drops.Parent = nil
        F:Advance(0.5)
        F:AssertIdle()
        F:AssertPreserved()
        F:AssertWarning("folder unavailable")
        F:AssertResult(Timing == "native hold", false, true, false)
        assert(F.LockStarts == (Timing == "native hold" and 1 or 0) and F.DropCalls == 0 and F.PickupStarts == 0)
        F:ReplaceDrops()
        F:EmitTrigger(F.Player)
        F:Advance(20)
        F:AssertSingleDispatch()
        assert(F.DropCalls == 0)
    end
end)

for _, Timing in ipairs({ "Begin", "deferred native use", "Triggered" }) do
    check("CannotDrop prevents extra use or drop at " .. Timing, function()
        local F = pendingFixture()
        if Timing == "Begin" then
            F.Tool:SetAttribute("CannotDrop", true)
            assert(not F:Begin(), "CannotDrop was accepted at Begin")
        else
            if Timing == "Triggered" then
                F.OnLockStart = function() F.Tool:SetAttribute("CannotDrop", true) end
            end
            assert(F:Begin())
            if Timing == "deferred native use" then F.Tool:SetAttribute("CannotDrop", true) end
        end
        F:Settle()
        F:AssertIdle()
        F:AssertPreserved()
        F:AssertWarning(Timing == "Triggered" and "undroppable during use" or "cannot be dropped")
        assert(F.LockStarts == (Timing == "Triggered" and 1 or 0) and F.DropCalls == 0 and F.PickupStarts == 0)
        if Timing ~= "Begin" then F:AssertResult(Timing == "Triggered", false, true, false) end
        F:EmitTrigger(F.Player)
        F:Advance(20)
        F:AssertSingleDispatch()
        assert(F.DropCalls == 0)
    end)
end

check("a silently refused drop reports the opened lock and consumed unrecovered item", function()
    local F = fixture()
    local Existing, ExistingPickup = F:MakeDrop()
    local Other, OtherPickup = F:MakeDrop({ ID = false })
    F.OnDrop = function() end -- Server refuses the request: no detach and no manufactured root.
    F:Start()
    F:Advance(0.2)
    assert(F.Consumed == 1 and F.ServerAcks == 1 and not F.Lock.Enabled and F.Tool.Parent == nil)
    F:Advance(2.8)
    F:AssertIdle()
    F:AssertDropReason("no new drop replicated")
    F:AssertWarning("lock opened")
    F:AssertWarning("not recovered")
    local Result = F:AssertResult(true, true, false, false)
    assert(Result.DropRequested and not Result.DropObserved and Result.DropsFolderChanges == 0
        and Result.Message ~= nil, "Silent refusal lost its observed failure diagnostics")
    assert(F.DropCalls == 1 and F.PickupStarts == 0 and F.Returned == nil)
    assert(Existing.Parent == F.Drops and Other.Parent == F.Drops and ExistingPickup.Enabled and OtherPickup.Enabled,
        "An unrelated world pickup concealed the silently refused drop")
    assert(not pcall(function() F:Recover() end), "Consumed item was fabricated by the fixture")
    F:Advance(20)
    F:AssertSingleDispatch()
end)

for _, Timing in ipairs({ "before local detachment", "after local detachment" }) do
    check("authoritative consumption " .. Timing .. " fails preservation despite an available pickup", function()
        local F = fixture()
        F.AuthoritativeConsumption = true
        F.OnDrop = function()
            F.DropModel, F.Pickup = F:MakeDrop()
            if Timing == "before local detachment" then F:Consume() end
            F.Tool.Parent = nil
        end
        F.OnPickup = function()
            assert(F.Consumed == 1 and F.Tool.Parent == nil, "Pickup preceded modeled authoritative consumption")
            -- A replicated pickup prompt can outlive the item. This authority
            -- refuses to return a consumed Tool; no replacement is manufactured.
        end
        F:Start()
        F:Advance(0.2)
        assert(F.Consumed == 1 and F.ServerAcks == 1 and F.PickupCalls == 1 and F.Tool.Parent == nil)
        assert(F.AuthorityConsumedWhileOwned == (Timing == "before local detachment"),
            "Authority scenario did not cross the intended local ownership boundary")
        F:Advance(3.1)
        F:AssertIdle()
        F:AssertWarning("pickup was not confirmed")
        F:AssertResult(true, true, false, false)
        assert(F.Returned == nil and not pcall(function() F:Recover(true) end),
            "Authority consumption was hidden by a fabricated inventory Tool")
        F:Advance(20)
        F:AssertSingleDispatch()
    end)
end

check("folder observers release every old subscription on Main unload and supersession", function()
    for _, Stop in ipairs({ "unload", "supersession" }) do
        local F = mainFixture()
        F.ServerAck = false
        F.OnDrop = function() F.Tool.Parent = nil end
        F:Start()
        local State, Deadline = F.Controller.Active, F.Controller.Active.Deadline
        F:ReplaceDrops()
        F:Advance(0.4)
        F:AssertDropListeners(F.Drops)
        if Stop == "unload" then
            F:Unload()
            assert(F.Controller.Active == State and State.Deadline == Deadline)
            F:ReplaceDrops()
            F.DropModel, F.Pickup = F:MakeDrop()
        else
            F.Drops.ChildAdded.Deferred = true
            F.DropModel, F.Pickup = F:MakeDrop()
            F.GameGlobals.Abysall = {}
        end
        F:Settle()
        F:AssertIdle()
        assert(F.Controller.Destroyed and F.Heartbeat:Count() == 0)
        if Stop == "unload" then
            F:AssertPreserved()
            assert(F.PickupCalls == 1 and F.Tool.Parent == F.Backpack)
        else
            assert(F.PickupStarts == 0 and F.DropModel.Parent == F.Drops and F.Pickup.Enabled,
                "A stale folder callback recovered into the replacement session")
        end
        F:Advance(20)
        F:AssertDropListeners(nil)
        F:AssertSingleDispatch()
        assert(F.Scheduler:Pending() == 0)
    end
end)

for _, Case in ipairs({
    { Label = "no new drop", Reason = "no new drop replicated" },
    { Label = "original still owned", Owned = true, Drop = {},
        Reason = "item is still in inventory; drop was not observed" },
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
        local F = pendingFixture()
        F.OnDrop = function()
            if Case.Drop then F.DropModel, F.Pickup = F:MakeDrop(Case.Drop) end
            if Case.Ambiguous then F:MakeDrop(Case.Drop) end
            if not Case.Owned then F.Tool.Parent = nil end
        end
        F:Start()
        F:Advance(2.75)
        assert(F.Controller:IsBusy() and F.LockStarts == 1 and #F.Notifications == 0)
        F:Advance(0.25)
        assert(F.PickupCalls == 0)
        F:AssertDropReason(Case.Reason)
        F:AssertIdle()
        F:Advance(20)
        F:AssertSingleDispatch()
        assert(F.PickupCalls == 0)
    end)
end

check("a late pickup prompt cannot restart a timed-out sequence", function()
    local F = pendingFixture()
    F.OnDrop = function()
        F.Tool.Parent = nil
        F.DropModel = F:MakeDrop({ NoPrompt = true })
    end
    F:Start()
    F:Advance(3.1)
    F.Pickup = F:Node("ProximityPrompt", "ModulePrompt", F.DropModel)
    F:Advance(20)
    assert(F.LockStarts == 1 and F.PickupCalls == 0 and F.Pickup.Enabled)
    F:AssertIdle()
end)

check("delayed inventory restoration stays busy without repeating use or pickup", function()
    local F = fixture()
    F.OnPickup = function() F.Scheduler:After(0.8, function() F:Recover(true) end) end
    F:Start()
    F:Advance(0.2)
    assert(F.Controller:IsBusy() and F.PickupCalls == 1)
    F:Advance(0.5)
    assert(F.Controller:IsBusy() and F.LockStarts == 1 and F.PickupStarts == 1)
    F:Advance(0.31)
    assert(F.Returned ~= F.Tool and F.Returned.Parent == F.Backpack)
    F:AssertSuccess()
end)

for _, Clone in ipairs({ false, true }) do
    check("recovery accepts a missing-ID " .. (Clone and "new same-name Tool" or "original Tool"), function()
        local F = fixture()
        local Existing = F:Node("Tool", F.Tool.Name, F.Backpack)
        F.OnPickup = function() F:Recover(Clone, false) end
        F:Start()
        F:Advance(0.2)
        assert(F.Returned ~= Existing and (F.Returned ~= F.Tool) == Clone)
        assert(F.Returned.Parent == F.Backpack and F.Returned:GetAttribute("ID") == nil)
        F:AssertSuccess()
        F:Advance(10)
        F:AssertSingleDispatch()
    end)
end

check("existing identical inventory and a returned wrong ID do not confirm recovery", function()
    local F = fixture()
    local Existing = F:Node("Tool", F.Tool.Name, F.Backpack)
    Existing:SetAttribute("ID", F.Tool:GetAttribute("ID"))
    F.RecoverOnPickup = false
    F:Start()
    F:Advance(0.2)
    assert(F.Controller:IsBusy() and F.PickupCalls == 1)
    local Wrong = F:Node("Tool", F.Tool.Name, F.Backpack)
    Wrong:SetAttribute("ID", "wrong-item")
    F:Advance(0.4)
    assert(F.Controller:IsBusy(), "An unrelated Tool completed recovery")
    F:Recover(true)
    F:Settle()
    F:AssertSuccess()
end)

check("missing inventory confirmation warns at the bounded recovery timeout", function()
    local F = fixture()
    F.RecoverOnPickup = false
    F:Start()
    F:Advance(0.2)
    F:Advance(2.9)
    assert(F.Controller:IsBusy() and F.PickupStarts == 1)
    F:Advance(0.2)
    assert(F.Pickup.Enabled and F.PickupCalls == 1)
    F:AssertIdle()
    F:AssertWarning("pickup was not confirmed")
    assert(not pcall(function() F:AssertSuccess() end))
    F:Advance(20)
    F:AssertSingleDispatch()
end)

check("blocked pickup is cancelled at timeout and cannot return later", function()
    local F = fixture()
    F.PickupDelay = 60
    F:Start()
    F:Advance(0.2)
    assert(F.PickupStarts == 1 and F.PickupCalls == 0)
    F:Advance(3.1)
    F:AssertIdle()
    assert(F.Scheduler.CancelCount > 0)
    F:Advance(100)
    assert(F.PickupCalls == 0 and F.Scheduler:Pending() == 0)
    F:AssertSingleDispatch()
end)

check("old native worker completion cannot clear a newer recovery worker", function()
    local F = pendingFixture()
    F.OnLock = function()
        F.Scheduler.Task.wait(0) -- Let the separately queued drop be accepted first.
        F.Controller:Cancel(true)
        assert(F.Controller.Active.Phase == "recovering")
    end
    F.PickupDelay = 60
    F:Start()
    assert(F.PickupStarts == 1 and F.PickupCalls == 0 and F.Controller.Active.Worker ~= nil,
        "Returning use worker cleared the pending pickup worker")
    F:Advance(3.1)
    F:AssertIdle()
    F:Advance(100)
    assert(F.PickupCalls == 0 and F.Scheduler:Pending() == 0)
    F:AssertSingleDispatch()
end)

check("inline Triggered queues a throwing drop that cancels native use before pickup", function()
    local F = pendingFixture()
    F.Lock.Triggered.Inline, F.Drops.ChildAdded.Inline = true, true
    F.AfterTriggerDelay = 60
    local UseWorker, ReachedNativeWait
    F.OnLockStart = function() UseWorker = coroutine.running() end
    F.OnDrop = function()
        assert(coroutine.running() ~= UseWorker, "Drop ran inline inside native use")
        F.Tool.Parent = nil
        F.DropModel, F.Pickup = F:MakeDrop()
        assert(F.Controller.Active.Drop == F.DropModel and F.PickupStarts == 0,
            "Synchronous ChildAdded did not confirm its drop while use was pending")
        error("drop wrapper failed after synchronous replication")
    end
    F.OnLock = function()
        ReachedNativeWait = true
        assert(F.Controller:IsBusy() and F.Controller.Active.Worker == UseWorker,
            "Nested cancellation cleared the worker before it could be stopped")
        assert(F.PickupStarts == 0, "Pickup started inside the still-running native use")
    end
    F.OnPickup = function()
        assert(ReachedNativeWait and F.Scheduler.Cancelled[UseWorker]
            and coroutine.status(UseWorker) == "dead", "Pickup preceded separate cancellation of native use")
        F:Recover()
    end
    F:Start()
    F:AssertIdle()
    F:AssertPreserved()
    F:AssertWarning("drop failed")
    F:AssertResult(true, false, true, false)
    assert(F.PickupCalls == 1 and F.LockReturns == 0)
    F:Advance(100)
    assert(F.LockReturns == 0 and F.Scheduler:Pending() == 0)
    F:AssertSingleDispatch()
end)

check("inline preservation failure keeps busy until its native caller is separately cancelled", function()
    local F = pendingFixture()
    F.Lock.Triggered.Inline = true
    F.ConsumeBeforeTrigger, F.AfterTriggerDelay = true, 60
    local UseWorker, DeferredFinish
    F.OnLockStart = function() UseWorker = coroutine.running() end
    F.OnLock = function()
        DeferredFinish = true
        assert(F.Controller:IsBusy() and F.Controller.Active.Worker == UseWorker,
            "Synchronous finish released the still-running native worker")
        assert(F.Controller.LastResult == nil and F.PickupStarts == 0)
    end
    F:Start()
    assert(DeferredFinish and F.Scheduler.Cancelled[UseWorker] and coroutine.status(UseWorker) == "dead")
    assert(F.Consumed == 1 and F.LockReturns == 0 and F.DropCalls == 0 and F.PickupStarts == 0)
    F:AssertIdle()
    F:AssertWarning("preserv")
    F:AssertResult(true, false, false, false)
    F:Advance(100)
    assert(F.LockReturns == 0 and F.Scheduler:Pending() == 0)
end)

check("inline native use destroys the resolved prompt then yields without early pickup", function()
    local F = fixture()
    F.Lock.Triggered.Inline, F.Drops.ChildAdded.Inline = true, true
    F.AfterTriggerDelay = 0.8
    F.OnLock = function()
        assert(F.Controller.Active.Drop == nil and F.DropCalls == 0 and F.Tool.Parent == F.Character
            and F.PickupStarts == 0, "Drop overtook the native callback before it yielded")
        F.Lock:Destroy()
    end
    F:Start()
    F:Advance(0.2)
    assert(F.ServerAcks == 1 and F.LockReturns == 0 and F.PickupStarts == 0 and F.Controller:IsBusy())
    F:Advance(0.6)
    F:AssertSuccess()
    F:Advance(100)
    F:AssertSingleDispatch()
end)

for _, Delivery in ipairs({ "inline", "queued" }) do
    check(Delivery .. " game Triggered callback sees normal Enabled state before game resolution", function()
        local F = fixture()
        F.Lock.Triggered.Inline = Delivery == "inline"
        F.Lock.Triggered.Deferred = Delivery == "queued"
        assert(F:Begin())
        local Observed = 0
        -- Register after the controller so this callback shares the original
        -- dispatch with the controller's claim, ahead of its deferred drop.
        local GameConnection = F.Lock.Triggered:Connect(function(Player)
            assert(Player == F.Player and F.Lock.Enabled, "Controller disabled a pending game use callback")
            Observed += 1
        end)
        F:Settle()
        assert(Observed == 1 and F.DropCalls == 1 and F.Lock.Enabled and F.PickupCalls == 0)
        GameConnection:Disconnect()
        F:Advance(0.2)
        assert(not F.Lock.Enabled, "Cleanup re-enabled the game's resolved lock")
        F:AssertSuccess()
        F:Advance(100)
        assert(not F.Lock.Enabled)
        F:AssertSingleDispatch()
    end)
end

-- These races now guard the deferred pickup, never a lock fired while dropped.
local function preparePickup(F)
    F:Start()
    F:Confirm()
    F.Controller:Step()
    assert(F.PickupStarts == 0 and F.Controller.Active.Phase == "recovering")
end

for _, Returned in ipairs({ "original", "missing-ID clone" }) do
    check("inventory returns before deferred pickup: " .. Returned, function()
        local F = pendingFixture()
        preparePickup(F)
        if Returned == "original" then F.Tool.Parent = F.Backpack
        else F.Returned = F:Node("Tool", F.Tool.Name, F.Backpack) end
        F:Settle()
        F:Advance(10)
        assert(F.LockStarts == 1 and F.PickupStarts == 0 and F.Consumed == 0,
            "Deferred pickup ignored already restored inventory")
        F:AssertIdle()
    end)
end

for _, Invalid in ipairs({ "removed root", "removed pickup", "renamed pickup", "removed Handle", "distant drop", "changed ID" }) do
    check("deferred pickup revalidates a " .. Invalid, function()
        local F = pendingFixture()
        preparePickup(F)
        if Invalid == "removed root" then F.DropModel:Destroy()
        elseif Invalid == "removed pickup" then F.Pickup:Destroy()
        elseif Invalid == "renamed pickup" then F.Pickup.Name = "PendingPrompt"
        elseif Invalid == "removed Handle" then
            local Part = F.DropModel.PrimaryPart
            F.DropModel.PrimaryPart = nil
            Part:Destroy()
        elseif Invalid == "distant drop" then F.DropModel.PrimaryPart.Position = vector(30.01)
        else F.DropModel:SetAttribute("ID", "someone-else") end
        F:Settle()
        F:Advance(7)
        assert(F.PickupStarts == 0 and F.LockStarts == 1, "Deferred pickup used a stale drop selection")
        F:AssertIdle()
        F:AssertReported(Invalid)
    end)
end

for _, Competitor in ipairs({ "second missing-ID candidate", "exact-ID competitor" }) do
    check("deferred pickup rejects changed matching after " .. Competitor, function()
        local F = pendingFixture()
        F.OnDrop = function()
            F.DropModel, F.Pickup = F:MakeDrop({ ID = false })
            F.Tool.Parent = nil
        end
        preparePickup(F)
        local ID = Competitor == "exact-ID competitor" and F.Tool:GetAttribute("ID") or false
        local Other, OtherPickup = F:MakeDrop({ ID = ID })
        F:Settle()
        F:Advance(7)
        assert(F.PickupStarts == 0 and Other.Parent == F.Drops and OtherPickup.Enabled,
            "Deferred pickup used or switched to an unconfirmed competing item")
        F:AssertIdle()
        F:AssertReported(Competitor)
    end)
end

check("replacing a wrapper's inner Tool invalidates the deferred pickup", function()
    local F = pendingFixture()
    local Item
    F.OnDrop = function()
        local Part
        F.DropModel, F.Pickup, Part, Item = F:MakeDrop({ Class = "Tool", Wrapper = "Folder", NoPrompt = true })
        F.Pickup = F:Node("ProximityPrompt", "ModulePrompt", F.DropModel)
        F.Tool.Parent = nil
    end
    preparePickup(F)
    local Wrapper, Pickup = F.DropModel, F.Pickup
    Item:Destroy()
    local Replacement = F:Node("Tool", F.Tool.Name, Wrapper)
    Replacement:SetAttribute("ID", F.Tool:GetAttribute("ID"))
    local Part = F:Node("Part", "Handle", Replacement)
    Part.Position = vector(4)
    F:Settle()
    F:Advance(7)
    assert(F.PickupStarts == 0 and Wrapper.Parent == F.Drops and Pickup.Parent == Wrapper,
        "Stable wrapper and prompt concealed a replaced Tool")
    F:AssertIdle()
    F:AssertReported("replaced nested Tool")
end)

for _, Stop in ipairs({ "toggle", "selection", "unload" }) do
    for _, Phase in ipairs({ "starting", "blocked starting", "pending drop", "confirming", "blocked confirming", "recovering" }) do
        check(Stop .. " during " .. Phase .. " preserves recovery without another unlock", function()
            local F = pendingFixture()
            if Phase == "blocked starting" then F.LockDelay = 60
            elseif Phase == "pending drop" then
                F.OnDrop = function()
                    F.Scheduler:After(0.5, function()
                        F.Tool.Parent = nil
                        F.DropModel, F.Pickup = F:MakeDrop()
                    end)
                end
            elseif Phase == "blocked confirming" then F.AfterTriggerDelay = 60
            elseif Phase == "recovering" then F.PickupDelay = 0.6 end
            assert(F:Begin())
            if Phase ~= "starting" then F:Settle() end
            if Phase == "recovering" then F:Confirm(); F:Settle() end
            local Calls = F.LockStarts
            if Stop == "toggle" then F:SetToggle("InfiniteItemsToggle", false)
            elseif Stop == "selection" then F:Select({})
            else F:Unload() end
            F:Settle()
            if Phase == "pending drop" then
                assert(F.Controller:IsBusy() and F.Drops.ChildAdded:Count() == 1,
                    "Cancellation discarded an already pending remote drop")
                F:Advance(0.5)
                assert(F.PickupCalls == 1, "Pending drop was not recovered after cancellation/unload")
            elseif Phase == "recovering" then F:Advance(0.61) end
            F:AssertIdle()
            F:AssertPreserved()
            F:Advance(100)
            assert(F.LockStarts == Calls and F.Scheduler:Pending() == 0)
            F:AssertSingleDispatch()
            if Stop == "unload" then assert(F.Heartbeat:Count() == 0, "Recovery heartbeat survived completed unload") end
        end)
    end
end

for _, Stop in ipairs({ "toggle", "unload" }) do
    check(Stop .. " retains a pending drop deadline when replication never arrives", function()
        local F = pendingFixture()
        F.OnDrop = function() end
        F:Start()
        if Stop == "unload" then F:Unload() else F:SetToggle("InfiniteItemsToggle", false) end
        F:Settle()
        assert(F.Controller:IsBusy() and F.Drops.ChildAdded:Count() == 1)
        F:Advance(3.1)
        F:AssertIdle()
        F:AssertPreserved()
        assert(F.PickupStarts == 0 and F.LockStarts == 1)
        F:Advance(100)
        assert(F.Scheduler:Pending() == 0)
        if Stop == "unload" then assert(F.Heartbeat:Count() == 0) end
    end)
end

check("Main initialization uses the original equipped Tool once before observing its drop", function()
    local F = mainFixture()
    assert(F.MainContext.IsCurrent() and F.MainContext.CanRecover() and F.MainContext.Enabled())
    F.Compatible = false
    assert(not F.MainContext.Enabled(), "Main ignored native prompt compatibility")
    F.Compatible = true
    F.ServerAck = false
    F.OnDrop = function() F.DropModel, F.Pickup = F:MakeDrop() end
    F.Functions.FirePrompt(F.Lock)
    F:Settle()
    assert(F.LockStarts == 1 and F.LockCalls == 1 and F.DropCalls == 1 and F:OwnsOriginal(),
        "Main waited for tool departure before starting native use")
    assert(F.Controller.Active.Phase == "dropping" and F.Controller.Active.Drop == nil)
    F.Tool.Parent = F.Backpack
    F:Settle()
    assert(F.Controller.Active.Drop == nil and F.PickupStarts == 0,
        "Backpack ownership was accepted as a confirmed drop")
    F.Tool.Parent = nil
    F:Settle()
    assert(F.Controller.Active.Phase == "confirming" and F.LockStarts == 1)
    complete(F)
end)

for _, Owner in ipairs({ "original owner", "cleared global" }) do
    check("Main unload recovers a pending drop with " .. Owner .. " and preserves original holds", function()
        local F = mainFixture()
        F.ServerAck = false
        F.RawHoldDuration, F.AfterTriggerDelay, F.PickupDelay = 0, 60, 0.2
        F.OnDrop = function()
            F.Scheduler:After(0.5, function()
                F.Tool.Parent = nil
                F.DropModel, F.Pickup = F:MakeDrop()
                F.Pickup:SetAttribute("HoldDuration_Old", 0.8)
                table.insert(F.Objects.Prompts, F.Pickup)
            end)
        end
        F:Start()
        local State, Deadline = F.Controller.Active, F.Controller.Active.Deadline
        assert(F.Lock.HoldDuration == 0 and F.LockReturns == 0)
        if Owner == "cleared global" then F.GameGlobals.Abysall = nil end
        F:Unload()
        assert(F.Globals.InfiniteItemsUnloaded and F.Controller.Closing and not F.Controller.Destroyed)
        assert(F.GameGlobals.Abysall == nil and F.MainContext.CanRecover() and not F.MainContext.IsCurrent(),
            "Main unload did not release its captured session while retaining recovery")
        assert(not F:Begin(), "Closing controller accepted a new interaction")
        assert(F.Controller.Active == State and State.Deadline == Deadline and F.Heartbeat:Count() == 1,
            "Unload abandoned or extended the accepted drop")
        assert(F.Lock.HoldDuration == 0.8, "Unload restored a stale native hold rewrite")
        local Refreshes, Notices = F.RefreshCalls, #F.Notifications
        F.MainContext.Changed()
        F.MainContext.Notify("late callback after unload")
        assert(F.RefreshCalls == Refreshes and #F.Notifications == Notices,
            "Unloaded Main context refreshed holds or notified")
        F:Advance(0.5)
        assert(F.PickupStarts == 1 and F.PickupCalls == 0 and F.Controller:IsBusy())
        F:Advance(0.21)
        F:AssertIdle()
        F:AssertPreserved()
        F:AssertResult(true, false, true, false)
        assert(F.Controller.Destroyed and F.Heartbeat:Count() == 0 and F.LockReturns == 0)
        assert(F.Lock.HoldDuration == 0.8 and F.Pickup.HoldDuration == 0.8,
            "A delayed worker reapplied Instant Prompts after unload")
        assert(F.RefreshCalls == Refreshes and #F.Notifications == Notices)
        F:Advance(100)
        assert(F.LockReturns == 0 and F.Scheduler:Pending() == 0 and F.Lock.HoldDuration == 0.8)
        F:AssertSingleDispatch()
    end)
end

for _, Phase in ipairs({ "pending drop", "queued pickup" }) do
    check("Main replacement session blocks old recovery during " .. Phase, function()
        local F = mainFixture()
        F.ServerAck, F.RawHoldDuration = false, 0
        if Phase == "pending drop" then
            F.OnDrop = function()
                F.Scheduler:After(0.5, function()
                    F.Tool.Parent = nil
                    F.DropModel, F.Pickup = F:MakeDrop()
                end)
            end
        end
        F:Start()
        if F.Pickup then F.Pickup:SetAttribute("HoldDuration_Old", 0.8) end
        F:Unload()
        if Phase == "queued pickup" then
            assert(F.Controller.Active.Worker and F.PickupStarts == 0,
                "The replacement race did not include a queued recovery worker")
        end
        local Refreshes, Notices = F.RefreshCalls, #F.Notifications
        local Replacement = {}
        F.GameGlobals.Abysall, F.Environment.Abysall = Replacement, Replacement
        assert(not F.MainContext.IsCurrent() and not F.MainContext.CanRecover(),
            "Main context lost its captured session owner")
        F:Settle()
        F:Advance(1)
        F:AssertIdle()
        assert(F.Controller.Destroyed and F.Heartbeat:Count() == 0)
        assert(F.PickupStarts == 0 and F.DropModel.Parent == F.Drops and F.Pickup.Enabled,
            "Old controller dispatched recovery into a replacement session")
        assert(F.Lock.HoldDuration == 0.8 and F.RefreshCalls == Refreshes and #F.Notifications == Notices)
        F:Advance(100)
        assert(F.Scheduler:Pending() == 0 and F.PickupStarts == 0)
        F:AssertSingleDispatch()
    end)
end

local function watchMainCallbacks(F)
    local Calls = { Changed = 0, RestorePrompt = 0, Notify = 0 }
    for Name in pairs(Calls) do
        local Original = F.MainContext[Name]
        F.MainContext[Name] = function(...)
            Calls[Name] += 1
            return Original(...)
        end
    end
    return Calls
end

local function assertSupersededCleanup(F, State, Worker, Calls, Before)
    assert(not F.Controller:IsBusy() and F.Controller.Destroyed and F.Controller.Replaying == nil)
    assert(State.Worker == nil and F.Scheduler.Cancelled[Worker] and coroutine.status(Worker) == "dead",
        "Supersession left the old native coroutine alive")
    assert(F.Heartbeat:Count() == 0 and F.Drops.ChildAdded:Count() == 0 and F.Lock.Triggered:Count() == 0,
        "Supersession retained private old listeners")
    for Name, Count in pairs(Before) do
        assert(Calls[Name] == Count, "Old controller invoked Main context " .. Name .. " after supersession")
    end
    assert(#F.ProtocolErrors == 0, table.concat(F.ProtocolErrors, "; "))
    F:AssertSingleDispatch()
end

check("Main closing native use preserves newer prompt settings during deferred cancellation", function()
    local F = mainFixture()
    local Calls = watchMainCallbacks(F)
    F.ServerAck, F.RawHoldDuration, F.AfterTriggerDelay = false, 0, 60
    F.Lock.Triggered.Inline, F.Drops.ChildAdded.Inline = true, true
    local State, Worker, Before, LockEnds, PickupEnds
    F.OnLock = function()
        F.Scheduler.Task.wait(0) -- Reach unload inside native use after drop acceptance.
        State, Worker = F.Controller.Active, coroutine.running()
        assert(State.Drop == F.DropModel and F.Lock.HoldDuration == 0)
        F:Unload()
        assert(F.Controller.Closing and F.Controller:IsBusy() and State.Worker == Worker,
            "The race did not retain its running use worker until deferred cancellation")
        local Replacement = {}
        F.GameGlobals.Abysall, F.Environment.Abysall = Replacement, Replacement
        F.Lock.HoldDuration, F.Lock.Enabled, F.Lock.Holding = 0.6, false, true
        F.Pickup.Enabled = false
        Before, LockEnds, PickupEnds = table.clone(Calls), F.Lock.HoldsEnded, F.Pickup.HoldsEnded
    end
    F:Start()
    assert(State and Before)
    assertSupersededCleanup(F, State, Worker, Calls, Before)
    assert(F.Lock.HoldDuration == 0.6 and not F.Lock.Enabled and F.Lock.Holding,
        "Old native cleanup overwrote the newer owner's lock settings")
    assert(not F.Pickup.Enabled and F.Lock.HoldsEnded == LockEnds and F.Pickup.HoldsEnded == PickupEnds,
        "Old cleanup restored the pickup or released a newer native hold")
    assert(F.LockReturns == 0 and F.PickupStarts == 0)
    F:Advance(100)
    assertSupersededCleanup(F, State, Worker, Calls, Before)
    assert(F.LockReturns == 0 and F.Scheduler:Pending() == 0 and F.Lock.HoldDuration == 0.6
        and not F.Lock.Enabled and not F.Pickup.Enabled)
end)

check("Main closing pickup preserves newer duration and disabled state after supersession", function()
    local F = mainFixture()
    local Calls = watchMainCallbacks(F)
    F.ServerAck, F.RawHoldDuration, F.PickupDelay = false, 0, 60
    F:Start()
    F.Pickup:SetAttribute("HoldDuration_Old", 0.8)
    table.insert(F.Objects.Prompts, F.Pickup)
    F:Unload()
    F:Settle()
    local State = F.Controller.Active
    local Worker = assert(State.Worker)
    assert(F.Controller.Closing and F.PickupStarts == 1 and F.PickupCalls == 0 and F.Pickup.HoldDuration == 0)
    local Replacement = {}
    F.GameGlobals.Abysall, F.Environment.Abysall = Replacement, Replacement
    F.Lock.HoldDuration, F.Lock.Enabled, F.Lock.Holding = 0.6, false, true
    F.Pickup.HoldDuration, F.Pickup.Enabled, F.Pickup.Holding = 0.7, false, true
    local Before, LockEnds, PickupEnds = table.clone(Calls), F.Lock.HoldsEnded, F.Pickup.HoldsEnded
    F:Settle()
    assertSupersededCleanup(F, State, Worker, Calls, Before)
    assert(F.Lock.HoldDuration == 0.6 and not F.Lock.Enabled and F.Lock.Holding
        and F.Pickup.HoldDuration == 0.7 and not F.Pickup.Enabled and F.Pickup.Holding,
        "Old pickup cleanup overwrote newer prompt settings")
    assert(F.Lock.HoldsEnded == LockEnds and F.Pickup.HoldsEnded == PickupEnds,
        "Old pickup cleanup released a newer owner's hold")
    F:Advance(100)
    assertSupersededCleanup(F, State, Worker, Calls, Before)
    assert(F.PickupCalls == 0 and F.Scheduler:Pending() == 0 and F.Lock.HoldDuration == 0.6
        and F.Pickup.HoldDuration == 0.7 and not F.Pickup.Enabled)
end)

check("Main normal supersession preserves newer lock settings without closing first", function()
    local F = mainFixture()
    local Calls = watchMainCallbacks(F)
    F.ServerAck, F.RawHoldDuration, F.LockDelay = false, 0, 60
    F:Start()
    local State = F.Controller.Active
    local Worker = assert(State.Worker)
    assert(not F.Controller.Closing and F.Lock.HoldDuration == 0 and F.Lock.Triggered:Count() == 1)
    local Replacement = {}
    F.GameGlobals.Abysall, F.Environment.Abysall = Replacement, Replacement
    F.Lock.HoldDuration, F.Lock.Enabled, F.Lock.Holding = 0.6, false, true
    local Before, LockEnds = table.clone(Calls), F.Lock.HoldsEnded
    -- Step's invalid-context path cancels before Heartbeat calls Destroy(true),
    -- exercising finish.Changed while the old controller has not begun Closing.
    F.Controller:Step()
    assert(not F.Controller.Closing and not F.Controller:IsBusy())
    F:Settle()
    assertSupersededCleanup(F, State, Worker, Calls, Before)
    assert(F.Lock.HoldDuration == 0.6 and not F.Lock.Enabled and F.Lock.Holding and F.Lock.HoldsEnded == LockEnds,
        "Normal supersession restored the old native prompt settings")
    F:Advance(100)
    assertSupersededCleanup(F, State, Worker, Calls, Before)
    assert(F.DropCalls == 0 and F.PickupStarts == 0 and F.LockReturns == 0 and F.Scheduler:Pending() == 0
        and F.Lock.HoldDuration == 0.6 and not F.Lock.Enabled)
end)

for _, Phase in ipairs({ "pending drop", "blocked pickup", "missing inventory" }) do
    check("Main closing timeout bounds " .. Phase .. " and disconnects its heartbeat", function()
        local F = mainFixture()
        F.ServerAck, F.RawHoldDuration = false, 0
        if Phase == "pending drop" then F.OnDrop = function() end
        elseif Phase == "blocked pickup" then F.PickupDelay = 60
        else F.RecoverOnPickup = false end
        F:Start()
        if Phase ~= "pending drop" then
            F.Pickup:SetAttribute("HoldDuration_Old", 0.8)
            table.insert(F.Objects.Prompts, F.Pickup)
            F:Confirm()
            F:Settle()
        end
        F:Advance(2.5)
        local State, Deadline = F.Controller.Active, F.Controller.Active.Deadline
        F:Unload()
        F.GameGlobals.Abysall = nil
        F:Settle()
        local Refreshes, Notices = F.RefreshCalls, #F.Notifications
        assert(F.Controller.Closing and F.Controller:IsBusy() and F.Heartbeat:Count() == 1)
        assert(State.Deadline == Deadline and not F:Begin(), "Closing extended its deadline or accepted new use")
        F:Advance(0.49)
        assert(F.Controller:IsBusy(), "Closing recovery ended before its existing deadline")
        F:Advance(0.02)
        F:AssertIdle()
        assert(F.Controller.Destroyed and F.Heartbeat:Count() == 0)
        assert(F.RefreshCalls == Refreshes and #F.Notifications == Notices and F.Lock.HoldDuration == 0.8)
        local Result = F:AssertResult(true, Phase ~= "pending drop", Phase == "pending drop", false)
        assert(Result.Message ~= nil, "Recovery timeout lost its failure outcome")
        if Phase == "pending drop" then
            assert(F.PickupStarts == 0)
            F:AssertPreserved()
        else
            assert(F.PickupStarts == 1 and F.Pickup.HoldDuration == 0.8)
            assert(F.PickupCalls == (Phase == "blocked pickup" and 0 or 1))
        end
        F:Advance(100)
        assert(F.Scheduler:Pending() == 0 and F.Lock.HoldDuration == 0.8)
        F:AssertSingleDispatch()
    end)
end

check("disabled toggle and empty selection keep active locks and dropped pickups gated", function()
    local F = pendingFixture()
    F.RecoverOnPickup = false
    F:Start()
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
    assert(F.LockStarts == 1 and F.PickupStarts == 1, "Disabled feature bypassed active recovery")
    F:Recover()
    F:Settle()
    assert(F.Lock.HoldDuration == 0)
    F:AssertIdle()
end)

check("repeated settings changes preserve an already pending pickup worker", function()
    local F = fixture()
    F.PickupDelay = 0.6
    F:Start()
    F:Advance(0.2)
    assert(F.PickupStarts == 1 and F.PickupCalls == 0)
    local Cancelled = F.Scheduler.CancelCount
    F:SetToggle("InfiniteItemsToggle", false)
    F:Select({})
    F.Controller:Cancel(true)
    assert(F.Scheduler.CancelCount == Cancelled and F.Lock.HoldDuration == 0.15)
    F:Advance(0.61)
    F:AssertSuccess()
end)

for _, Invalid in ipairs({ "session", "character", "root", "humanoid" }) do
    for _, Stage in ipairs({ "before native use", "after Triggered" }) do
        check("stale " .. Invalid .. " " .. Stage .. " prevents work in replacement context", function()
            local F = pendingFixture()
            if Stage == "after Triggered" then F.OnDrop = function() end end
            assert(F:Begin())
            if Stage == "after Triggered" then F:Settle() end
            local Calls = F.LockStarts
            if Invalid == "session" then F.Current = false
            elseif Invalid == "character" then F.Player.Character = F:Node("Model", "NewCharacter", F.World)
            elseif Invalid == "humanoid" then F:Node("Humanoid", "Humanoid", F.Character).Health = 0
            else F.Root.Parent = nil end
            F:Settle()
            F.Tool.Parent = nil
            F.DropModel, F.Pickup = F:MakeDrop()
            F:EmitTrigger(F.Player)
            F:Advance(100)
            assert(F.LockStarts == Calls and F.PickupStarts == 0)
            F:AssertIdle()
            assert(F.Lock.Triggered:Count() == 0 and F.Scheduler:Pending() == 0)
        end)
    end
end

check("replay guard is per prompt and automation cannot pick up during native unlock", function()
    local F = pendingFixture()
    local OtherLock = F:Node("ProximityPrompt", "UnlockPrompt", F.LockHost)
    local Ordinary = F:Node("ProximityPrompt", "ActivateEventPrompt", F:Node("Part", "Lever", F.World))
    local Existing, ExistingPickup = F:MakeDrop({ Name = "SkeletonKey", ID = "unrelated" })
    F.OnLock = function()
        assert(F.Controller:IsReplaying(F.Lock) and not F.Controller:IsReplaying(OtherLock))
        assert(not F.Functions.TryInfinitePrompt(F.Lock, true), "Native lock hold was intercepted recursively")
        assert(F.Functions.TryInfinitePrompt(F.Lock) and F.Functions.TryInfinitePrompt(OtherLock))
        assert(not F.Functions.TryInfinitePrompt(Ordinary))
        F.Functions.FirePrompt(ExistingPickup)
        F.Functions.ForceFirePrompt(ExistingPickup)
        assert(F.DropCalls == 0 and F.PickupCalls == 0 and Existing.Parent == F.Drops,
            "Automation entered pickup during the native callback before deferred drop")
    end
    F:Start()
    F.Functions.TriggerPrompt(F.Pickup)
    assert(F.PickupCalls == 0 and F.LockStarts == 1)
    complete(F)
end)

for _, Route in ipairs({ "FirePrompt", "ForceFirePrompt", "TriggerPrompt" }) do
    check("scripted/auto " .. Route .. " starts equipped native use through the controller", function()
        local F = fixture()
        F.Functions[Route](F.Lock)
        F:Settle()
        assert(F.LockStarts == 1 and F.DropCalls == 1 and F.PickupStarts == 0)
        F:Advance(0.2)
        F:AssertSuccess()
    end)
end

check("scripted Auto Interact ignores nil and detached prompts", function()
    local F = mainFixture()
    assert(F.Functions.TriggerPrompt(nil) == nil)
    F.Lock.Parent = nil
    assert(F.Functions.TriggerPrompt(F.Lock) == nil)
    local Pickup = F:Node("ProximityPrompt", "ModulePrompt")
    assert(F.Functions.TriggerPrompt(Pickup) == nil)
    F:Settle()
    F:AssertIdle()
    assert(F.LockStarts == 0 and F.DropCalls == 0 and F.PickupStarts == 0 and F.OtherCalls == 0
        and #F.Notifications == 0 and F.Scheduler:Pending() == 0)
end)

check("failed preparation never falls through to ordinary one-use consumption", function()
    local F = fixture()
    F.Remote = nil
    F.Functions.FirePrompt(F.Lock)
    F:Settle()
    assert(F.DropCalls == 0 and F.LockStarts == 0 and #F.Notifications > 0)
    F:AssertIdle()
    F:AssertPreserved()
end)

check("visible menu during controller initialization cannot consume a selected item", function()
    local F = fixture()
    local Controller = F.Functions.InfiniteItems
    F.Functions.InfiniteItems = nil
    F.Environment.Character = nil
    F.Functions.FirePrompt(F.Lock)
    F.HoldBegan:Fire(F.Lock)
    assert(F.LockStarts == 0 and F.Consumed == 0 and #F.Notifications > 0)
    local GateOffset = assert(Main:find("Functions.TryInfinitePrompt = function(", 1, true))
    assert(GateOffset < assert(Main:find("Functions.InfiniteItems = Abysall.RunModule", 1, true)))
    F.Functions.InfiniteItems = Controller
    F:Unload()
end)

check("unselected locks and ordinary prompts preserve native behavior and return values", function()
    local F = fixture()
    F:Select({ Lockpicks = false })
    F.Functions.FirePrompt(F.Lock)
    assert(F.DropCalls == 0 and F.LockCalls == 1 and F.Consumed == 0)
    F:Advance(0.2)
    assert(F.Consumed == 1, "Unselected native use no longer follows delayed server consumption")
    local Prompt = F:Node("ProximityPrompt", "ActivateEventPrompt", F:Node("Part", "Lever", F.World))
    local Result = table.pack(F.Functions.ForceFirePrompt(Prompt, "argument", nil, "tail"))
    assert(Result.n == 5 and Result[1] == "raw-result" and Result[2] == nil
        and Result[3] == "argument" and Result[4] == nil and Result[5] == "tail")
    assert(F.OtherCalls == 1 and not F.Controller:IsBusy())
end)

check("manual takeover is first executable line and normal animation remains", function()
    local Body = Manual:sub(assert(Manual:find("function(Object)", 1, true)) + #"function(Object)")
    Body = Body:gsub("%-%-[^\n]*", "")
    assert(Body:match("^%s*if Functions%.TryInfinitePrompt and Functions%.TryInfinitePrompt%(Object, true%) then return end"))
    local F = fixture()
    local Calls = 0
    F.Functions.TryInfinitePrompt = function() Calls += 1; return true end
    F.HoldBegan:Fire(setmetatable({}, { __index = function() error("Read prompt before takeover") end }))
    assert(Calls == 1 and F.AnimationCalls == 0)
    F.Functions.TryInfinitePrompt = function() return false end
    F.HoldBegan:Fire(F.Lock)
    assert(F.AnimationCalls > 0)
end)

check("native zero-hold rewrites restore the selected guard on success and failure", function()
    for _, Throws in ipairs({ false, true }) do
        local F = fixture()
        F.RawHoldDuration, F.LockThrows = 0, Throws
        F:Start()
        assert(F.Lock.HoldDuration == 0.15)
        if not Throws then
            F:Advance(0.2)
            assert(F.Pickup.HoldDuration == 0.8)
            F:AssertSuccess()
        else F:AssertIdle(); F:AssertPreserved() end
    end
end)

check("cancelling a blocked zero-hold worker restores current settings and unload originals", function()
    local F = pendingFixture()
    F.RawHoldDuration, F.LockDelay = 0, 60
    F:Start()
    assert(F.Lock.HoldDuration == 0)
    F:SetToggle("InstantPrompts", false)
    F:SetToggle("InfiniteItemsToggle", false)
    F:Settle()
    assert(F.Lock.HoldDuration == 0.8)
    F:AssertIdle()
    F:Unload()
    F:Advance(100)
    assert(F.Lock.HoldDuration == 0.8 and F.LockCalls == 0 and F.DropCalls == 0 and F.Consumed == 0)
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
                        assert(Prompt:GetAttribute("HoldDuration_Old") == Original)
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
        assert(Rift.HoldDuration == 0.7)
    end
end)

check("selection, toggle refresh and completed unload restore saved prompt holds", function()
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

check("same-name Model resolves the original Tool after an unrelated sibling's pickup", function()
    for _, ID in ipairs({ false, "requested-item" }) do
        local F = mainFixture()
        F.ServerAck = false
        if ID == false then F.Tool:SetAttribute("ID", nil) end
        local Other, OtherPickup
        F.OnDrop = function()
            F.DropModel = F:Node("Model", F.Tool.Name)
            Other = F:Node("Tool", "SkeletonKey", F.DropModel)
            Other:SetAttribute("ID", "other-owner")
            local OtherPart = F:Node("Part", "Handle", Other)
            OtherPart.Position = vector(4)
            OtherPickup = F:Node("ProximityPrompt", "ModulePrompt", OtherPart)
            OtherPickup:SetAttribute("ID", "other-owner")
            local Part = F:Node("Part", "Handle", F.Tool)
            Part.Position = vector(5)
            F.Pickup = F:Node("ProximityPrompt", "ModulePrompt", Part)
            F.Tool.Parent = F.DropModel
            F.DropModel.Parent = F.Drops
        end
        F.OnPickup = function()
            assert(F.Events[#F.Events].Prompt == F.Pickup,
                "Controller picked the unrelated sibling inside the same-name Model")
            assert(Other.Parent == F.DropModel and OtherPickup.Enabled)
            F:Recover()
        end
        F.Functions.FirePrompt(F.Lock)
        F:Settle()
        local State = F.Controller.Active
        assert(State.Drop == F.DropModel and State.DropItem == F.Tool and State.Pickup == F.Pickup,
            "Same-name outer Model concealed the original Tool and its pickup")
        assert(not F.Pickup.Enabled and OtherPickup.Enabled)
        complete(F)
        assert(F.Returned == F.Tool and F.PickupStarts == 1)
        local Result = F.Controller.LastResult
        assert(Result.UseCompleted and Result.ServiceTriggered and Result.DropRequested
            and Result.DropCallAttempted and Result.DropObserved and Result.PickupCallAttempted and Result.PickupCompleted,
            "Preserved result omitted a completed use, drop or native pickup")
    end
end)

check("the original Tool cannot borrow an unrelated Tool's prompt or identity", function()
    for _, Shape in ipairs({ "same-name Model sibling", "same-name Tool sibling", "nested Tool", "nested Tool geometry" }) do
        local F = mainFixture()
        F.ServerAck = false
        local OtherPickup
        F.OnDrop = function()
            if Shape == "same-name Model sibling" or Shape == "same-name Tool sibling" then
                F.DropModel = F:Node("Model", F.Tool.Name)
                F.Tool.Parent = F.DropModel
            else F.DropModel = F.Tool end
            if Shape == "nested Tool geometry" then
                F.Pickup = F:Node("ProximityPrompt", "ModulePrompt", F.Tool)
            else
                local Part = F:Node("Part", "Handle", F.Tool)
                Part.Position = vector(5)
            end
            local Other = F:Node("Tool", Shape == "same-name Tool sibling" and F.Tool.Name or "SkeletonKey", F.DropModel)
            Other:SetAttribute("ID", "other-owner")
            local OtherPart = F:Node("Part", "Handle", Other)
            OtherPart.Position = vector(4)
            OtherPart:SetAttribute("ID", "other-owner")
            OtherPickup = F:Node("ProximityPrompt", "ModulePrompt", OtherPart)
            OtherPickup:SetAttribute("ID", "other-owner")
            F.DropModel.Parent = F.Drops
        end
        F:Start()
        assert(F.Controller.Active.Drop == nil and OtherPickup.Enabled,
            "Original-instance identity authorized another Tool's pickup: " .. Shape)
        F:Confirm()
        F:Advance(3)
        F:AssertIdle()
        local Reason = "waiting for the pickup prompt"
        if Shape == "nested Tool geometry" then Reason = "waiting for a physical part"
        elseif Shape == "same-name Tool sibling" then Reason = "multiple items in drop container" end
        F:AssertDropReason(Reason)
        F:AssertResult(true, true, false, false)
        assert(F.PickupStarts == 0 and OtherPickup.Enabled and F.Tool:IsDescendantOf(F.Drops))
        F:Advance(20)
        F:AssertSingleDispatch()
    end
end)

check("original-instance identity cannot override an explicit pickup-path ID conflict", function()
    for _, Location in ipairs({ "original Tool", "pickup", "Handle", "wrapper" }) do
        local F = mainFixture()
        F.ServerAck = false
        F.OnDrop = function()
            F.DropModel = F:Node("Model", F.Tool.Name)
            local Part = F:Node("Part", "Handle", F.Tool)
            Part.Position = vector(4)
            F.Pickup = F:Node("ProximityPrompt", "ModulePrompt", Part)
            F.Tool.Parent = F.DropModel
            local Owners = { ["original Tool"] = F.Tool, pickup = F.Pickup, Handle = Part, wrapper = F.DropModel }
            Owners[Location]:SetAttribute("ID", "other-owner")
            F.DropModel.Parent = F.Drops
        end
        F:Start()
        assert(F.Controller.Active.Drop == nil and F.Pickup.Enabled,
            "Containing the original Tool bypassed a conflicting " .. Location .. " ID")
        F:Confirm()
        F:Advance(3)
        F:AssertIdle()
        F:AssertDropReason("drop ID conflicts with the requested item")
        F:AssertResult(true, true, false, false)
        assert(F.PickupStarts == 0 and F.Tool:IsDescendantOf(F.Drops))
        F:AssertSingleDispatch()
    end
end)

check("same-name Model wrappers retain ambiguity between sibling named Tools", function()
    for _, ID in ipairs({ false, "requested-item" }) do
        local F = mainFixture()
        F.ServerAck = false
        local OtherPickup
        F.OnDrop = function()
            F.DropModel, F.Pickup = F:MakeDrop({ Class = "Tool", Wrapper = "Model", WrapperName = F.Tool.Name, ID = ID })
            local Other = F:Node("Tool", F.Tool.Name, F.DropModel)
            if ID ~= false then Other:SetAttribute("ID", ID) end
            local Part = F:Node("Part", "Handle", Other)
            Part.Position = vector(4)
            OtherPickup = F:Node("ProximityPrompt", "ModulePrompt", Part)
            F.Tool.Parent = nil
        end
        F:Start()
        assert(F.Controller.Active.Drop == nil and F.Pickup.Enabled and OtherPickup.Enabled,
            "Same-name outer Model hid ambiguous sibling Tools")
        F:Confirm()
        F:Advance(3)
        F:AssertIdle()
        F:AssertDropReason("multiple items in drop container")
        F:AssertResult(true, true, false, false)
        assert(F.PickupStarts == 0 and F.Pickup.Enabled and OtherPickup.Enabled)
        F:AssertSingleDispatch()
    end
end)

check("Main cancellation before the service checkpoint cannot report transient retention as preservation", function()
    local F = mainFixture()
    F.Triggered.Suppressed = true
    F.Functions.FirePrompt(F.Lock)
    F.Scheduler.Task.defer(function()
        assert(F.LockReturns == 1 and F.Controller.Active.UseTriggered and not F.Controller.Active.ServiceTriggered)
        F:Confirm()
        F:SetToggle("InfiniteItemsToggle", false)
    end)
    F:Settle()
    F:AssertIdle()
    local Result = F:AssertResult(true, true, true, false)
    assert(Result.UseCompleted and not Result.ServiceTriggered and not Result.DropRequested
        and not Result.DropCallAttempted and not Result.DropObserved and not Result.PickupCallAttempted)
    assert(Result.Outcome == "unconfirmed" and Result.Message ~= nil,
        "Cancellation marked a retained, still-consumable item as preserved")
    F:AssertWarning("preservation was not confirmed")
    assert(F:OwnsOriginal() and F.DropCalls == 0 and F.PickupStarts == 0)
    F:Advance(0.2)
    assert(F.Consumed == 1 and F.Tool.Parent == nil and F.Controller.LastResult == Result
        and not Result.PreservationObserved and Result.Outcome == "unconfirmed")
    F:Advance(20)
    assert(F.Scheduler:Pending() == 0)
    F:AssertSingleDispatch()
end)

check("cancelling an authorized but unsent drop records an incomplete transaction", function()
    local F = mainFixture()
    F.ServerAck, F.EmitTriggered, F.Lock.Triggered.Inline = false, false, true
    F:Start()
    F:EmitTrigger(F.Player)
    F:Confirm()
    assert(F.Controller.Active.ServiceTriggered and F.Controller.Active.DropWorker and F.DropCalls == 0)
    F.Controller:Cancel(true)
    F:Settle()
    F:AssertIdle()
    local Result = F:AssertResult(true, true, true, false)
    assert(Result.ServiceTriggered and Result.UseCompleted and not Result.DropCallAttempted
        and not Result.DropObserved and not Result.PickupCallAttempted and Result.Outcome == "unconfirmed")
    F:AssertWarning("preservation was not confirmed")
    F:Advance(20)
    assert(F.DropCalls == 0 and F.PickupStarts == 0 and F.Scheduler:Pending() == 0)
    F:AssertSingleDispatch()
end)

check("preservation requires an actual completed native pickup after inventory restoration", function()
    local F = mainFixture()
    F.ServerAck = false
    preparePickup(F)
    local State = F.Controller.Active
    assert(State.PickupSent and F.PickupStarts == 0)
    F:Recover()
    F:Settle()
    F:AssertIdle()
    local Result = F:AssertResult(true, true, true, false)
    assert(Result.DropRequested and Result.DropCallAttempted and Result.DropObserved
        and not Result.PickupCallAttempted and Result.Message ~= nil and Result.Outcome == "unconfirmed",
        "A deferred pickup reservation was counted as an actual native pickup")
    F:AssertWarning("preservation was not confirmed")
    F:Advance(20)
    assert(F.PickupStarts == 0 and F.Scheduler:Pending() == 0)
    F:AssertSingleDispatch()

    for _, Completion in ipairs({ "returns", "hangs" }) do
        local Pending = mainFixture()
        Pending.ServerAck = false
        Pending.OnPickup = function()
            Pending:Recover()
            Pending.Scheduler.Task.wait(Completion == "returns" and 0.2 or 60)
        end
        Pending:Start()
        Pending:Confirm()
        Pending:Settle()
        local Waiting = assert(Pending.Controller.Active, "Inventory restoration completed a still-running native pickup")
        local Deadline = Waiting.Deadline
        assert(Waiting.PickupCallAttempted and not Waiting.PickupCompleted and Pending.PickupCalls == 1)
        Pending:Advance(0.1)
        assert(Pending.Controller.Active == Waiting and Pending.Controller.LastResult == nil and Waiting.Deadline == Deadline)
        if Completion == "returns" then
            Pending:Advance(0.1)
            Pending:AssertSuccess()
        else
            Pending:Advance(2.91)
            Pending:AssertIdle()
            local Result = Pending:AssertResult(true, true, true, false)
            assert(Result.PickupCallAttempted and not Result.PickupCompleted and Result.Message ~= nil)
            Pending:AssertWarning("preservation was not confirmed")
        end
        Pending:Advance(100)
        assert(Pending.Scheduler:Pending() == 0 and Waiting.Deadline == Deadline)
        Pending:AssertSingleDispatch()
    end
end)

for _, Boundary in ipairs({ "Changed", "InputHoldEnd", "Triggered.Connect" }) do
    check("Begin revalidates ownership after reentrant " .. Boundary .. " initialization", function()
        for _, Stop in ipairs({ "cancel", "toggle", "unload", "supersession" }) do
            for _, Entry in ipairs({ "Main", "Controller" }) do
                local F = mainFixture()
                F.ServerAck = false
                local Calls = watchMainCallbacks(F)
                local Cancelled, State, Before, HoldEnds = false, nil, nil, nil
                local function stopInitialization()
                    if Cancelled or not F.Controller.Active then return end
                    Cancelled, State = true, F.Controller.Active
                    if Stop == "cancel" then F.Controller:Cancel(true)
                    elseif Stop == "toggle" then F:SetToggle("InfiniteItemsToggle", false)
                    elseif Stop == "unload" then F:Unload()
                    else
                        F.GameGlobals.Abysall = {}
                        F.Controller:Step()
                    end
                    Before, HoldEnds = table.clone(Calls), F.Lock.HoldsEnded
                end
                if Boundary == "Changed" then
                    local Changed = F.MainContext.Changed
                    F.MainContext.Changed = function()
                        Changed()
                        stopInitialization()
                    end
                elseif Boundary == "InputHoldEnd" then F.Lock.OnHoldEnd = stopInitialization
                else
                    local Connect = F.Lock.Triggered.Connect
                    F.Lock.Triggered.Connect = function(Self, Fn)
                        local Connection = Connect(Self, Fn)
                        stopInitialization()
                        return Connection
                    end
                end
                if Entry == "Main" then F.Functions.FirePrompt(F.Lock) else F:Begin() end
                assert(Cancelled and State and Before, "Fixture missed its reentrant initialization boundary")
                assert(F.Lock.Triggered:Count() == 0 and F.Scheduler:Pending() == 0
                    and not State.UseConnection and not State.Worker and not State.DropWorker,
                    "Cancelled Begin installed a late listener or worker at " .. Boundary .. "/" .. Stop .. "/" .. Entry)
                assert(F.Lock.HoldsEnded == HoldEnds, "Cancelled Begin released another prompt hold")
                for Name, Count in pairs(Before) do
                    assert(Calls[Name] == Count, "Cancelled Begin invoked Main context " .. Name)
                end
                F:Settle()
                F:AssertIdle()
                F:EmitTrigger(F.Player)
                F:Advance(20)
                assert(F.LockStarts == 0 and F.DropCalls == 0 and F.PickupStarts == 0 and F.Scheduler:Pending() == 0)
                if Stop == "toggle" or Stop == "cancel" then
                    -- Exercise repeated Main starts against the same prompt before unload.
                    for _ = 1, 2 do
                        Cancelled = false
                        if Stop == "toggle" then F:SetToggle("InfiniteItemsToggle", true) end
                        F.Functions.FirePrompt(F.Lock)
                        F:Settle()
                        assert(Cancelled and F.Lock.Triggered:Count() == 0 and F.Scheduler:Pending() == 0)
                    end
                    F:Unload()
                end
                assert(F.Controller.Destroyed and F.Heartbeat:Count() == 0 and F.Lock.Triggered:Count() == 0)
                F:EmitTrigger(F.Player)
                F:Advance(20)
                assert(F.LockStarts == 0 and F.DropCalls == 0 and F.PickupStarts == 0 and F.Scheduler:Pending() == 0)
            end
        end
    end)
end

for _, Remaining in ipairs({ 3, 2 }) do
    check("returned clone waits for delayed numeric durability " .. Remaining, function()
        local F = mainFixture()
        F.Tool:SetAttribute("Durability", 3)
        F.OnPickup = function()
            local Returned = F:Recover(true)
            F.Scheduler:After(0.1, function() Returned:SetAttribute("Durability", Remaining) end)
        end
        F.Functions.FirePrompt(F.Lock)
        F:Settle()
        F:Advance(0.2)
        local State = assert(F.Controller.Active, "Missing returned durability prematurely completed preservation")
        local Deadline = State.Deadline
        assert(State.Phase == "recovering" and F.Returned ~= F.Tool and F.Returned.Parent == F.Backpack
            and F.Returned:GetAttribute("Durability") == nil and F.Controller.LastResult == nil)
        F:Advance(0.09)
        assert(F.Controller.Active == State and State.Deadline == Deadline and F.Controller.LastResult == nil)
        F:Advance(0.02)
        F:AssertIdle()
        assert(F.Tool:GetAttribute("Durability") == 3 and F.Returned:GetAttribute("Durability") == Remaining)
        if Remaining == 3 then F:AssertSuccess()
        else
            F:AssertWarning("durability changed")
            assert(F:AssertResult(true, true, true, false).Outcome == "unconfirmed")
        end
        assert(State.Deadline == Deadline)
        F:Advance(20)
        assert(F.Scheduler:Pending() == 0)
        F:AssertSingleDispatch()
    end)
end

check("missing returned durability times out at the existing recovery deadline", function()
    local F = mainFixture()
    F.Tool:SetAttribute("Durability", 3)
    F.OnPickup = function() F:Recover(true) end
    F:Start()
    F:Advance(0.2)
    local State = assert(F.Controller.Active, "Missing durability was accepted as preservation")
    local Deadline = State.Deadline
    F:Advance(2.99)
    assert(F.Controller.Active == State and State.Deadline == Deadline and F.Controller.LastResult == nil)
    F:Advance(0.02)
    F:AssertIdle()
    local Result = F:AssertResult(true, true, true, false)
    assert(Result.Outcome == "unconfirmed" and Result.Message:lower():find("durability", 1, true))
    F:AssertWarning("durability")
    assert(F.Returned:GetAttribute("Durability") == nil and F.Tool:GetAttribute("Durability") == 3)
    F.Returned:SetAttribute("Durability", 3)
    F:Advance(20)
    assert(F.Controller.LastResult == Result and not Result.PreservationObserved and F.Scheduler:Pending() == 0)
    F:AssertSingleDispatch()
end)

check("cancel and unload keep durability verification bounded and immediate abort stays unconfirmed", function()
    for _, Stop in ipairs({ "cancel", "toggle", "unload", "immediate" }) do
        for _, Remaining in ipairs({ false, 3, 2 }) do
            local F = mainFixture()
            F.Tool:SetAttribute("Durability", 3)
            F.OnPickup = function() F:Recover(true) end
            F:Start()
            F:Advance(0.2)
            local State = assert(F.Controller.Active, "Durability verification ended before " .. Stop)
            local Deadline = State.Deadline
            F:Advance(0.5)
            if Stop == "cancel" then F.Controller:Cancel(true)
            elseif Stop == "toggle" then F:SetToggle("InfiniteItemsToggle", false)
            elseif Stop == "unload" then F:Unload()
            else F.Controller:Cancel(false) end
            if Stop == "immediate" then
                F:AssertIdle()
                local Result = F:AssertResult(true, true, true, false)
                assert(Result.Message:lower():find("durability", 1, true), "Immediate abort hid missing durability")
            else
                F.Controller:Cancel(true)
                F:Settle()
                assert(F.Controller.Active == State and State.Deadline == Deadline and F.Controller.LastResult == nil,
                    "Cancellation ended or extended pending durability verification")
                if Remaining ~= false then F.Returned:SetAttribute("Durability", Remaining) end
                F:Advance(0)
                if Remaining == false then
                    F:Advance(Deadline - F.Scheduler.Now - 0.01)
                    assert(F.Controller.Active == State and State.Deadline == Deadline)
                    F:Advance(0.02)
                end
                F:AssertIdle()
                local Result = F:AssertResult(true, true, true, Remaining == 3)
                if Remaining ~= 3 then assert(Result.Message:lower():find("durability", 1, true)) end
                if Stop == "unload" then assert(F.Controller.Destroyed and F.Heartbeat:Count() == 0) end
            end
            assert(State.Deadline == Deadline)
            F:Advance(20)
            assert(F.Scheduler:Pending() == 0)
            F:AssertSingleDispatch()
        end
    end
end)

check("tools without initial numeric durability finish recovery immediately", function()
    local F = mainFixture()
    assert(F.Tool:GetAttribute("Durability") == nil)
    F.OnPickup = function() F:Recover(true) end
    F:Start()
    F:Advance(0.2)
    F:AssertSuccess()
    assert(F.Scheduler.Now == 0.2 and F.Returned:GetAttribute("Durability") == nil)
    F:Advance(20)
    assert(F.Scheduler:Pending() == 0)
    F:AssertSingleDispatch()
end)

print(string.format("%d/%d DOORS Infinite Items checks passed", Passed, Passed + Failed))
assert(Failed == 0, string.format("%d DOORS Infinite Items regression(s)", Failed))
