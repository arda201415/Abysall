-- source: Games/Forsaken/Main.luau
-- source: Games/Doors/Main.luau

local Base, Checks = getfenv(), 0
local function check(Name, Fn)
    Fn()
    Checks += 1
    print("PASS " .. Name)
end

local function section(Text, First, Last)
    local Start = assert(Text:find(First, 1, true), "Missing source start: " .. First)
    local Finish = assert(Text:find(Last, Start + #First, true), "Missing source end: " .. Last)
    return Text:sub(Start, Finish - 1)
end

local function callback(Text, First)
    return section(Text, First, "\nend)") .. "\nend)"
end

local Forsaken = source("Games/Forsaken/Main.luau")
local Doors = source("Games/Doors/Main.luau")
assert(loadstring(Forsaken, "Forsaken/full"))
assert(loadstring(Doors, "Doors/full"))
local ToggleSetup = section(Forsaken, "local Unloaded = false", "\nlocal function OnChange")
local SpySetup = section(Forsaken, "local LastRecorded,", '\nOnChange("LogAbilityArgs"')
local DoorsSetup = section(Doors, "local DoorsHookStates =", '\nif Services.ReplicatedStorage:FindFirstChild("ModulesClient")')
local DoorsObjects = assert(loadstring(section(Doors, "local Objects = {", "\nGlobals.IncompatibleMessage")
    .. "\nreturn Objects", "Doors/objects"))
local DoorsRemoveESP = section(Doors, "Functions.RemoveESP = function(Object)", "\nFunctions.BlacklistESP =")
local DoorsRestoreRoomPrompt = section(Doors, "Functions.RestoreRoomPrompt = function(Prompt)", "\nFunctions.UpdateESPColor =")

local function hookContext(ReturnOriginal, CaptureOriginal, MutateInPlace)
    local Calls, Current, Counts, Genvironment, Cells = {}, {}, {}, {}, {}
    local Method = "FireServer"
    local function Dispatch(Self, ...)
        table.insert(Calls, table.pack(Self, ...))
        return "result", nil, 7
    end
    Current.__namecall = Dispatch
    Current.__index = function(Self, Property) return Self[Property] end
    if MutateInPlace then
        for Name, Fn in pairs(Current) do
            local Cell = { Fn = Fn }
            local Entry = function(...) return Cell.Fn(...) end
            Cells[Entry] = Cell
            Current[Name] = Entry
        end
    end
    local Environment = {
        newcclosure = function(Fn) return Fn end,
        getnamecallmethod = function() return Method end,
        hookmetamethod = function(Object, Name, Hook)
            local Meta = getmetatable(Object)
            if Meta then
                local Previous = Meta[Name]
                Meta[Name] = Hook
                if ReturnOriginal ~= false then return Previous end
                return nil
            end
            Counts[Name] = (Counts[Name] or 0) + 1
            local Previous = Current[Name]
            if MutateInPlace then
                local Cell = assert(Cells[Previous])
                Previous = Cell.Fn
                Cell.Fn = Hook
            else
                Current[Name] = Hook
            end
            if ReturnOriginal ~= false then return Previous end
        end,
    }
    if CaptureOriginal ~= false then
        Environment.getrawmetatable = function() return table.clone(Current) end
        Environment.clonefunction = function(Fn) return Cells[Fn] and Cells[Fn].Fn or Fn end
    end
    local Remote = {
        Name = "Test", FireServer = Dispatch, InvokeServer = Dispatch,
        IsA = function(_, Class) return Class == "RemoteEvent" or Class == "RemoteFunction" end,
        GetFullName = function(Self) return "Remotes." .. Self.Name end,
    }
    return {
        Current = Current, Counts = Counts, Globals = Genvironment, Environment = Environment,
        Remote = Remote, Calls = Calls,
        Dispatch = function(Name, ...) Method = Name; return Current.__namecall(Remote, ...) end,
        Chain = function(Name)
            local Previous, CallsMade = Current[Name], 0
            local ThirdParty = function(...) CallsMade += 1; return Previous(...) end
            Environment.hookmetamethod(nil, Name, ThirdParty)
            return {
                Calls = function() return CallsMade end,
                IsCurrent = function() return Current[Name] == ThirdParty end,
                Uninstall = function() Environment.hookmetamethod(nil, Name, Previous) end,
            }
        end,
    }
end

local function hookFixture(Kind, Context)
    local Unload, LogCount = nil, 0
    local Toggles = {
        LogAbilityArgs = { Value = true }, CrouchSpoof = { Value = true },
        AutoHeartbeatMinigame = { Value = true }, RoomsAutoWalkSpoofFootsteps = { Value = true },
    }
    local Human = { MoveDirection = "walk" }
    local Session = { Environment = Context.Environment, ESPLibrary = { Unload = function() end } }
    local Env = setmetatable({
        game = {}, _G = {}, Abysall = Session, getgenv = function() return Context.Globals end,
        getrawmetatable = false, clonefunction = false,
        Library = {
            OnUnload = function(_, Fn) Unload = Fn end,
            Notify = function() LogCount += 1 end,
        },
        Toggles = Toggles, Connections = {}, Services = {}, tick = function() return 10 end,
        typeof = function(Value) return Value == Context.Remote and "Instance" or type(Value) end,
        print = function() end,
        CheckCompat = function() return true end,
        Functions = {
            CheckCompatability = function() return true end,
            StopVelocityManipulation = function() end,
            RestoreInfinitePromptHolds = function() end,
            ApplyPositionSpoof = function() end,
            GetCurrentSpeed = function() return 16 end,
        },
        Globals = { RoomsAutoWalkActive = true }, Humanoid = Human, Floor = "Rooms",
        Character = {
            GetAttribute = function() return false end,
            SetAttribute = function() end,
            FindFirstChild = function() return nil end,
        },
        RootPart = { CFrame = { LookVector = "spoof" } },
        ShouldSpoofCreakLook = function() return false end,
    }, { __index = Base })
    local Setup, Return
    if Kind == "Forsaken" then
        Setup = "local BackstabGeneration, FarmGeneration = 0, 0\n" .. SpySetup
        Return = "\nInstallSpy()\nreturn function() return LastRecorded end"
    else
        -- The extracted unload still owns Main's idle room caches and helpers.
        Context.Globals.Abysall = Session
        Env.Objects = DoorsObjects()
        for _, Name in ipairs({ "ESPConnections", "RoomESPOptions", "RoomNodeOwners", "PartProperties",
            "FakePrompts", "DroneWalkedIntoParents", "WaterParts", "ForgetProcessing", "ForgetNotified",
            "PromptsToFire", "Modules", "FakeEvents" }) do Env[Name] = {} end
        for _, Name in ipairs({ "ESPBlacklist", "DupeDoorWatchers", "LiveEntitiesSeen", "PromptCooldown",
            "CreakModels" }) do Env[Name] = setmetatable({}, { __mode = "k" }) end
        Env.RoomResources = { Active = true, Destroy = function(Self) Self.Active = false end }
        Session.RoomResources = Env.RoomResources
        Env.SetCreakTouch, Env.RestoreCreakModels = function() end, function() end
        Env.AutoPlaySavedWalkSpeed = {}
        Env.AutoPlayRestoreWalkSpeed = function() end -- AutoPlay has no saved speeds in this fixture.
        Env.Services.Lighting = { FogEnd = 100 }
        local Globals = Env.Globals
        Globals.ObjectQueue, Globals.HandlingObjects, Globals.HonchoBoxes = {}, {}, {}
        Globals.ProcessedObjects = setmetatable({}, { __mode = "k" })
        Globals.QueuedSet, Globals.Stuck = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
        Globals.DroneStampedeState = { CachedClockLabels = {}, CachedTimeValues = {}, CachedArchivesClocks = {} }
        Globals.FogInstances, Globals.FogConnections, Globals.OldFog = {}, {}, 100
        Globals.SeekNodesFolder, Globals.RoomsNodesFolder = { Destroy = function() end }, { Destroy = function() end }
        Setup = "local Session = Abysall\n" .. DoorsRemoveESP .. "\n" .. DoorsRestoreRoomPrompt .. "\n" .. DoorsSetup
        Return = "\nreturn function() end"
    end
    local Text = Kind == "Forsaken" and Forsaken or Doors
    local Chunk = assert(loadstring(ToggleSetup .. "\n" .. Setup .. "\n" .. callback(Text, "Library:OnUnload(function()") .. Return, Kind .. "/hooks"))
    local Recorded = setfenv(Chunk, Env)()
    return {
        Unload = function() Unload() end, Human = Human, Toggles = Toggles,
        LogCount = function() return LogCount end, Recorded = Recorded,
    }
end

for _, Kind in ipairs({ "Forsaken", "Doors" }) do
    check(Kind .. ": chained hooks survive unload and addon uninstall restores a safe forwarder", function()
        local Context = hookContext()
        local Before = Context.Chain("__namecall")
        local Fixture = hookFixture(Kind, Context)
        Context.Dispatch("FireServer", "before", nil, "tail", nil)
        local Later = Context.Chain("__namecall")
        local LaterIndex = Kind == "Doors" and Context.Chain("__index")
        Fixture.Unload()
        local Result = table.pack(Context.Dispatch("FireServer", "after", nil, "tail", nil))
        assert(Later.IsCurrent() and Later.Calls() == 1 and Before.Calls() == 2)
        assert(Result.n == 3 and Result[1] == "result" and Result[2] == nil and Result[3] == 7)
        assert(Context.Calls[2].n == 5 and Context.Calls[2][2] == "after" and Context.Calls[2][4] == "tail")
        if LaterIndex then
            assert(Context.Current.__index(Fixture.Human, "MoveDirection") == "walk")
            assert(LaterIndex.IsCurrent() and LaterIndex.Calls() == 1)
            LaterIndex.Uninstall()
            assert(Context.Current.__index(Fixture.Human, "MoveDirection") == "walk")
        end
        Later.Uninstall()
        Context.Dispatch("InvokeServer", "after addon unload")
        assert(#Context.Calls == 3 and Before.Calls() == 3)
        if Kind == "Forsaken" then assert(Fixture.LogCount() == 1) end
    end)

    check(Kind .. ": reload reuses wrappers and stale cleanup cannot detach the current owner", function()
        local Context, Previous, Later, LaterIndex = hookContext(), nil, nil, nil
        for Index = 1, 5 do
            local Fixture = hookFixture(Kind, Context)
            if Index == 1 then
                Later = Context.Chain("__namecall")
                if Kind == "Doors" then LaterIndex = Context.Chain("__index") end
            end
            if Previous then Previous.Unload() end
            Context.Remote.Name = Kind == "Doors" and "Crouch" or ("Test" .. Index)
            Context.Dispatch("FireServer", false)
            if Kind == "Forsaken" then
                assert(Fixture.Recorded() and Fixture.LogCount() == 1)
            else
                local Args = Context.Calls[#Context.Calls]
                assert(Args[2] == true and Args[3] == true)
                assert(Context.Current.__index(Fixture.Human, "MoveDirection") == "spoof")
                assert(Context.Counts.__index == 2 and LaterIndex.IsCurrent())
            end
            assert(Context.Counts.__namecall == 2 and Later.IsCurrent())
            Previous = Fixture
        end
        Previous.Unload()
        Context.Dispatch("FireServer", false)
        assert(Context.Calls[#Context.Calls][2] == false)
        if Kind == "Doors" then assert(Context.Current.__index(Previous.Human, "MoveDirection") == "walk") end
    end)

    check(Kind .. ": missing hook return uses a captured original and keeps earlier hooks", function()
        local Context = hookContext(false)
        local Before = Context.Chain("__namecall")
        local Fixture = hookFixture(Kind, Context)
        Context.Dispatch("FireServer", 1)
        Fixture.Unload()
        Context.Dispatch("FireServer", 2)
        assert(Before.Calls() == 2 and #Context.Calls == 2)
        if Kind == "Doors" then assert(Context.Current.__index(Fixture.Human, "MoveDirection") == "walk") end
    end)

    check(Kind .. ": no returned or captured namecall original falls back to a direct method", function()
        local Context = hookContext(false, false)
        local Fixture = hookFixture(Kind, Context)
        Context.Dispatch("FireServer", 1)
        Fixture.Unload()
        local Result = table.pack(Context.Dispatch("InvokeServer", 2, nil))
        assert(#Context.Calls == 2 and Context.Calls[2].n == 3 and Result.n == 3)
        if Kind == "Doors" then assert(Context.Counts.__index == nil) end
    end)

    check(Kind .. ": a normal hook return preserves active features without raw-metatable access", function()
        local Context = hookContext(true, false)
        local Fixture = hookFixture(Kind, Context)
        Context.Dispatch("FireServer", 1)
        if Kind == "Doors" then assert(Context.Current.__index(Fixture.Human, "MoveDirection") == "spoof") end
        Fixture.Unload()
        Context.Dispatch("FireServer", 2)
        assert(#Context.Calls == 2)
        if Kind == "Doors" then assert(Context.Current.__index(Fixture.Human, "MoveDirection") == "walk") end
    end)

    for _, CanClone in ipairs({ true, false }) do
        check(Kind .. ": in-place hooks returning nil stay safe with clone=" .. tostring(CanClone), function()
            local Context = hookContext(false, true, true)
            if not CanClone then Context.Environment.clonefunction = nil end
            local Fixture = hookFixture(Kind, Context)
            Context.Dispatch("FireServer", 1)
            if Kind == "Doors" and CanClone then
                assert(Context.Current.__index(Fixture.Human, "MoveDirection") == "spoof")
            end
            Fixture.Unload()
            Context.Dispatch("FireServer", 2)
            assert(#Context.Calls == 2)
            if Kind == "Doors" then assert(Context.Current.__index(Fixture.Human, "MoveDirection") == "walk") end
        end)
    end
end

check("Doors: live heartbeat filtering and movement spoof detach on unload", function()
    local Context = hookContext()
    local Fixture = hookFixture("Doors", Context)
    Context.Remote.Name = "ClutchHeartbeat"
    Context.Dispatch("FireServer", 1)
    assert(#Context.Calls == 0)
    assert(Context.Current.__index(Fixture.Human, "MoveDirection") == "spoof")
    Fixture.Unload()
    Context.Dispatch("FireServer", 2)
    assert(#Context.Calls == 1)
    assert(Context.Current.__index(Fixture.Human, "MoveDirection") == "walk")
end)

local KeyCode = {}
for _, Name in ipairs({ "R", "F", "Q", "LeftShift", "Unknown" }) do
    KeyCode[Name] = { Name = Name, EnumType = KeyCode }
end
local function enumType(Value)
    return type(Value) == "table" and Value.EnumType ~= nil and "EnumItem" or type(Value)
end
local KeySetup = section(Forsaken, "local function ToKeyCode", "\nlocal function SimulateKey")
check("Forsaken: saved picker value resolves keys independently of pressed/toggled state", function()
    local Chunk = assert(loadstring(KeySetup .. "\nreturn GetBoundKey", "Forsaken/keys"))
    local Resolve = setfenv(Chunk, setmetatable({ Enum = { KeyCode = KeyCode }, typeof = enumType }, { __index = Base }))()
    local Picker = { Value = "R", GetState = function() error("pressed state is not a binding") end }
    assert(Resolve(Picker) == KeyCode.R)
    for _, Value in ipairs({ "r", "Enum.KeyCode.R", KeyCode.R }) do
        Picker.Value = Value
        assert(Resolve(Picker) == KeyCode.R)
    end
    Picker.Value = "LeftShift"
    assert(Resolve(Picker) == KeyCode.LeftShift)
    assert(Resolve(nil) == nil and Resolve({}) == nil)
    for _, Value in ipairs({ "", "None", "Unbound", "Unknown", "MB1", true, false, KeyCode.Unknown, { Name = "R", EnumType = {} } }) do
        Picker.Value = Value
        assert(Resolve(Picker) == nil, "Unexpected binding: " .. tostring(Value))
    end
end)

local function scheduler()
    local Queue, Now = {}, 0
    local function Resume(Thread, ...)
        local Ok, Err = coroutine.resume(Thread, ...)
        assert(Ok, tostring(Err))
        if coroutine.status(Thread) ~= "dead" then table.insert(Queue, Thread) end
    end
    return {
        task = {
            spawn = function(Fn, ...) local Thread = coroutine.create(Fn); Resume(Thread, ...); return Thread end,
            wait = function() return coroutine.yield() end,
        },
        tick = function() return Now end,
        Step = function(Delta)
            Now += Delta or 0.1
            local Waiting = Queue
            Queue = {}
            for _, Thread in ipairs(Waiting) do Resume(Thread) end
        end,
        Pending = function() return #Queue end,
    }
end

local function rootPart(Name)
    local Writes = {}
    local Properties = { Name = Name, Parent = true, Position = setmetatable({}, { __sub = function() return { Magnitude = 1 } end }), CFrame = { Position = 0 } }
    Properties.CFrame = setmetatable(Properties.CFrame, { __mul = function() return { Position = 1 } end })
    local Root = setmetatable({}, {
        __index = Properties,
        __newindex = function(_, Key, Value)
            if Key == "CFrame" then table.insert(Writes, Value) end
            Properties[Key] = Value
        end,
    })
    return Root, Writes
end

local function movementFixture()
    local Scheduler, Handlers, Unload, Inputs, SpyCalls = scheduler(), {}, nil, {}, 0
    local Root, Writes = rootPart("Self")
    local KillerRoot = rootPart("Killer")
    local Human = { Health = 1000, MaxHealth = 1000 }
    local Character = {
        FindFirstChild = function(_, Name) return Name == "HumanoidRootPart" and Root end,
        FindFirstChildOfClass = function(_, Class) return Class == "Humanoid" and Human end,
        GetDescendants = function() return {} end,
    }
    local Target = { Parent = true, Character = {
        FindFirstChild = function(_, Name) return Name == "HumanoidRootPart" and KillerRoot end,
        FindFirstChildOfClass = function() return Human end,
    } }
    local Player = { Character = Character, FindFirstChildOfClass = function() return nil end }
    local Toggles = {}
    for _, Name in ipairs({ "KillerBackEnabled", "KillerBackGameKey", "FarmBackstab", "FarmMB1", "FarmAbility", "FarmAbility2", "FarmUseSpy" }) do
        Toggles[Name] = { Value = true }
    end
    Toggles.FarmKill = { Value = false }
    local Env = setmetatable({
        Toggles = Toggles, Options = {
            KillerBackDuration = { Value = 0.3 }, KillerBackOffset = { Value = 3 },
            FarmBackstabTime = { Value = 1 }, FarmOffset = { Value = 3 }, FarmDeathWait = { Value = 1 },
            FarmAbilityKey = { Value = "R", GetState = function() return false end },
            FarmAbilityKey2 = { Value = "F", GetState = function() return true end },
        },
        LocalPlayer = Player, Enum = { KeyCode = KeyCode }, typeof = enumType,
        task = Scheduler.task, tick = Scheduler.tick, game = {}, _G = {}, Connections = {},
        CFrame = { new = function() return {} end, lookAt = function() return { Position = 2 } end },
        Services = {
            Players = { GetPlayers = function() return { Player, Target } end },
            UserInputService = { GetMouseLocation = function() return { X = 1, Y = 2 } end },
            VirtualInputManager = {
                SendKeyEvent = function(_, Down, Key) table.insert(Inputs, { Down = Down, Key = Key }) end,
                SendMouseButtonEvent = function(_, _, _, _, Down) table.insert(Inputs, { Down = Down, Key = "MB1" }) end,
            },
        },
        Library = { OnUnload = function(_, Fn) Unload = Fn end, Notify = function() end },
        OnChange = function(Name, Fn) Handlers[Name] = Fn end,
        AuraIsEnemy = function() return true end,
        RefireLast = function() SpyCalls += 1 end,
        DetachSpy = function() end,
        Abysall = { ESPLibrary = { Unload = function() end } }, getgenv = function() return {} end,
    }, { __index = Base })
    local Combat = section(Forsaken, "local BackstabBusy =", "\nGroupboxes.Combat_Killer =")
    local Farm = section(Forsaken, "local function FarmTargetAlive", "\nLibrary:OnUnload(function()")
    local Input = section(Forsaken, "local function ToKeyCode", "\nlocal function IsSelfKiller")
    local Text = ToggleSetup .. "\n" .. Combat .. "\n" .. Input .. "\n" .. Farm .. "\n"
        .. callback(Forsaken, 'OnChange("KillerBackEnabled", function()') .. "\n"
        .. callback(Forsaken, "Library:OnUnload(function()")
        .. "\nreturn { Backstab = DoBackstab, Generation = function() return FarmGeneration end, Attack = Attack }"
    local Fixture = setfenv(assert(loadstring(Text, "Forsaken/movement")), Env)()
    Fixture.Set = function(Name, Value)
        Toggles[Name].Value = Value
        if Handlers[Name] then Handlers[Name](Value) end
    end
    Fixture.Unload = function() Unload() end
    Fixture.Scheduler, Fixture.Writes, Fixture.Inputs = Scheduler, Writes, Inputs
    Fixture.Root, Fixture.Player, Fixture.Target, Fixture.Options = Root, Player, Target, Env.Options
    Fixture.SpyCalls = function() return SpyCalls end
    return Fixture
end

local function drain(Fixture, Count)
    for _ = 1, Count or 20 do Fixture.Scheduler.Step() end
end

for _, Stop in ipairs({ "toggle", "unload" }) do
    check("Forsaken: backstab stops CFrame writes without a delayed return teleport after " .. Stop, function()
        local Fixture = movementFixture()
        Fixture.Backstab()
        assert(#Fixture.Writes == 1)
        if Stop == "toggle" then Fixture.Set("KillerBackEnabled", false) else Fixture.Unload() end
        drain(Fixture)
        assert(#Fixture.Writes == 1 and Fixture.Scheduler.Pending() == 0)
    end)

    check("Forsaken: farm lock cannot resume movement or attacks after " .. Stop, function()
        local Fixture = movementFixture()
        Fixture.Set("FarmKill", true)
        assert(#Fixture.Writes == 1)
        if Stop == "toggle" then Fixture.Set("FarmKill", false) else Fixture.Unload() end
        drain(Fixture)
        assert(#Fixture.Writes == 1 and #Fixture.Inputs == 0 and Fixture.SpyCalls() == 0)
    end)

    check("Forsaken: cancelling an attack releases its input and cannot fire later abilities after " .. Stop, function()
        local Fixture = movementFixture()
        Fixture.Set("FarmBackstab", false)
        Fixture.Set("FarmKill", true)
        assert(#Fixture.Inputs == 1 and Fixture.Inputs[1].Down)
        if Stop == "toggle" then Fixture.Set("FarmKill", false) else Fixture.Unload() end
        drain(Fixture)
        assert(#Fixture.Inputs == 2 and Fixture.Inputs[2].Down == false and Fixture.SpyCalls() == 0)
    end)
end

check("Forsaken: active backstab retains its return-to-saved-position behavior", function()
    local Fixture = movementFixture()
    local Saved = Fixture.Root.CFrame
    Fixture.Backstab()
    drain(Fixture)
    assert(#Fixture.Writes > 1 and Fixture.Writes[#Fixture.Writes] == Saved)
end)

check("Forsaken: rapid backstab off/on cancels the old worker without cancelling the new one", function()
    local Fixture = movementFixture()
    Fixture.Backstab()
    Fixture.Set("KillerBackEnabled", false)
    Fixture.Set("KillerBackEnabled", true)
    Fixture.Backstab()
    assert(#Fixture.Writes == 2)
    Fixture.Scheduler.Step()
    assert(#Fixture.Writes == 3)
    Fixture.Unload()
    drain(Fixture)
    assert(#Fixture.Writes == 3)
end)

check("Forsaken: rapid farm off/on leaves one movement worker", function()
    local Fixture = movementFixture()
    Fixture.Set("FarmKill", true)
    Fixture.Set("FarmKill", false)
    Fixture.Set("FarmKill", true)
    assert(#Fixture.Writes == 2)
    Fixture.Scheduler.Step()
    assert(#Fixture.Writes == 3)
    Fixture.Set("FarmKill", false)
    drain(Fixture)
    assert(#Fixture.Writes == 3 and #Fixture.Inputs == 0)
end)

check("Forsaken: disabling farm backstab cancels only movement and active farm still attacks with saved keys", function()
    local Fixture = movementFixture()
    Fixture.Set("FarmKill", true)
    Fixture.Set("FarmBackstab", false)
    drain(Fixture, 8)
    assert(#Fixture.Writes == 1)
    local Keys = {}
    for _, Input in ipairs(Fixture.Inputs) do if Input.Down then Keys[Input.Key] = true end end
    assert(Keys.MB1 and Keys[KeyCode.R] and Keys[KeyCode.F] and Fixture.SpyCalls() > 0)
    Fixture.Set("FarmKill", false)
    drain(Fixture)
end)

check("Forsaken: unload after a key-down releases the key without another attack", function()
    local Fixture = movementFixture()
    Fixture.Set("FarmBackstab", false)
    Fixture.Set("FarmMB1", false)
    Fixture.Set("FarmKill", true)
    assert(#Fixture.Inputs == 1 and Fixture.Inputs[1].Key == KeyCode.R)
    Fixture.Unload()
    drain(Fixture)
    assert(#Fixture.Inputs == 2 and Fixture.Inputs[2].Key == KeyCode.R and not Fixture.Inputs[2].Down)
    assert(Fixture.SpyCalls() == 0)
end)

check("Forsaken: cancelling an out-of-range attack cannot resume a later burst", function()
    local Fixture = movementFixture()
    Fixture.Options.FarmHitRange = { Value = 0 }
    Fixture.Set("FarmBackstab", false)
    Fixture.Set("FarmKill", true)
    assert(#Fixture.Inputs == 0)
    Fixture.Set("FarmKill", false)
    Fixture.Options.FarmHitRange.Value = 10
    drain(Fixture)
    assert(#Fixture.Inputs == 0 and Fixture.SpyCalls() == 0)
end)

check("Forsaken: replacing the character cancels old movement and return teleports", function()
    local Fixture = movementFixture()
    Fixture.Backstab()
    Fixture.Player.Character = nil
    drain(Fixture)
    assert(#Fixture.Writes == 1)
end)

print(string.format("%d game hook and cancellation checks passed", Checks))
