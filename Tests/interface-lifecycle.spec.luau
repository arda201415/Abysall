-- source: Loader.luau
-- source: Components/Interface.luau
-- source: Components/SettingsTab.luau
-- source: Components/LinoriaCursor.luau

local Base = getfenv()
local Passed = 0
local function test(Name, Run)
    local Ok, Err = pcall(Run)
    assert(Ok, Name .. ": " .. tostring(Err))
    Passed += 1
end

local function block(Path, First, After)
    local Text = source(Path)
    local Start = assert(Text:find(First, 1, true), "Missing production block: " .. First)
    local Finish = assert(Text:find(After, Start + #First, true), "Missing block boundary: " .. After)
    return Text:sub(Start, Finish - 1)
end

local CleanupSource = block("Loader.luau", "local function CleanupSession", "\nif Abysall then")
local RunModuleSource = block("Loader.luau", "function Session.RunModule", "\nlocal function Bootstrap")
local InterruptedSource = block("Loader.luau", "local Ok, Err = xpcall(Bootstrap", "\nif Ok then")

local function run(Text, Environment)
    local Chunk = assert(loadstring(Text))
    setfenv(Chunk, Environment)
    return Chunk()
end

local function fixture(Style, Globals, Pause)
    Globals = Globals or {}
    local State = {
        Globals = Globals, Libraries = {}, Connections = {}, Cursors = {}, Instances = {},
        Buttons = {}, Settings = {}, Pause = Pause, ESPUnloads = 0, LoadingDestroys = 0,
    }
    local Session = {
        UILibrary = Style, Environment = {}, SavePath = "regression", Telemetry = true,
        ReportProgress = function() end,
        LoadingScreen = { Destroy = function() State.LoadingDestroys += 1 end },
        ESPLibrary = { Unload = function() State.ESPUnloads += 1 end },
    }
    State.Session = Session
    Globals.Abysall = Session
    local Environment = setmetatable({
        Session = Session, getgenv = function() return Globals end,
        warn = function() end,
    }, { __index = function(_, Key)
        if Key == "Abysall" then return Globals.Abysall end
        return Base[Key]
    end })
    State.Environment = Environment
    Environment.loadstring = function(Text, Name)
        local Chunk, Err = loadstring(Text, Name)
        if Chunk then setfenv(Chunk, Environment) end
        return Chunk, Err
    end
    local function signal()
        return { Connect = function(_, Callback)
            local Connection = { Connected = true, Callback = Callback }
            function Connection:Disconnect() self.Connected = false end
            table.insert(State.Connections, Connection)
            return Connection
        end }
    end
    Globals.FixtureInput = Globals.FixtureInput
        or { MouseIconEnabled = true, MouseBehavior = "locked", MouseEnabled = true }
    local Input = Globals.FixtureInput
    State.Input = Input
    Environment.game = { GetService = function(_, Name)
        if Name == "UserInputService" then return Input end
        return {}
    end }
    Environment.Instance = { new = function(Class)
        local Object = { ClassName = Class, Destroyed = false, Parent = {} }
        function Object:Destroy()
            self.Destroyed, self.Parent = true, nil
            for _, Child in ipairs(State.Instances) do
                if Child.Parent == self then Child:Destroy() end
            end
        end
        table.insert(State.Instances, Object)
        return Object
    end }
    local function vector(...) return { ... } end
    Environment.Enum = {
        ZIndexBehavior = { Sibling = "sibling" }, MouseBehavior = { Default = "default" },
    }
    Environment.UDim2 = { fromOffset = vector }
    Environment.Vector2 = { new = vector }

    -- These are the upstream lifecycle semantics, intentionally without a fake
    -- idempotence guard: Linoria replaces OnUnload with a persistent callback;
    -- Obsidian drains callbacks and unconditionally clears getgenv().Library.
    Environment.CreateLibrary = function(Drawing)
        local Library = { Signals = {}, UnloadSignals = {}, UnloadCalls = 0, CallbackCalls = 0,
            Toggles = {}, Options = {}, KeybindFrame = { Visible = false }, Scheme = {},
            ScreenGui = Environment.Instance.new("ScreenGui"),
            Notify = function() end, SafeCallback = function(_, Callback, ...) return Callback(...) end,
        }
        table.insert(State.Libraries, Library)
        table.insert(Library.Signals, signal():Connect(function() end))
        if Style == "Linoria" then
            Globals.Toggles, Globals.Options = Library.Toggles, Library.Options
            Library.Toggles, Library.Options = nil, nil
            function Library:OnUnload(Callback) Library.OnUnload = Callback end
            function Library:Unload(...)
                Library.UnloadCalls += 1
                for Index = #Library.Signals, 1, -1 do
                    table.remove(Library.Signals, Index):Disconnect()
                end
                if Library.OnUnload then Library.OnUnload() end
                Library.ScreenGui:Destroy()
                return "unloaded", nil, select("#", ...)
            end
            if Drawing then
                local Shape = Drawing.new("Triangle")
                Shape.Filled, Shape.Visible = true, true
                Shape.PointA = { X = 2, Y = 3 }
                Library.Shape = Shape
            end
        else
            function Library:OnUnload(Callback) table.insert(Library.UnloadSignals, Callback) end
            function Library:Unload(...)
                Library.UnloadCalls += 1
                for Index = #Library.Signals, 1, -1 do
                    table.remove(Library.Signals, Index):Disconnect()
                end
                for _ = 1, #Library.UnloadSignals do
                    Library:SafeCallback(table.remove(Library.UnloadSignals, 1))
                end
                Library.ScreenGui:Destroy()
                Globals.Library = nil
                return "unloaded", nil, select("#", ...)
            end
        end
        if State.Pause == "library" then coroutine.yield("library") end
        if Style == "Obsidian" then Globals.Library = Library end
        return Library, nil, "library-extra"
    end

    local CursorSource = source("Components/LinoriaCursor.luau")
    -- Use the real cursor implementation, including its pcall-based unload
    -- wrapper, while observing exactly which resource instance is destroyed.
    Environment.RecordCursor = function(Cursor)
        table.insert(State.Cursors, Cursor)
        return Cursor
    end
    local Sources = {
        Library = "return CreateLibrary(Drawing)",
        LinoriaCursor = "local CreateCursor = (function()\n" .. CursorSource
            .. "\nend)(); return function() return RecordCursor(CreateCursor()) end",
        SaveManager = "return MakeManager('save')",
        ThemeManager = "return MakeManager('theme')",
        InfoTab = "return function(...) return ... end",
        SettingsTab = source("Components/SettingsTab.luau"),
        Addons = "return function(...) return ... end",
        SupportedGamesTab = "return function(...) return ... end",
    }
    State.Sources = Sources
    Environment.MakeManager = function(Name)
        local Library = Session.Interface.Library
        if Library and Library.Shape then Library.Shape.Visible = true end
        if State.Pause == Name then coroutine.yield(Name) end
        local Manager = {}
        for _, Method in ipairs({
            "SetLibrary", "IgnoreThemeSettings", "SetIgnoreIndexes", "SetFolder", "BuildConfigSection",
            "ApplyToTab", "LoadAutoloadConfig",
        }) do
            Manager[Method] = function() end
        end
        return Manager
    end
    Session.FetchModules = function()
        if State.Pause == "fetch" then coroutine.yield("fetch") end
        return Sources
    end
    run(RunModuleSource, Environment)
    State.Cleanup = run(CleanupSource .. "\nreturn CleanupSession", Environment)
    function State:Load()
        return Session.RunModule(source("Components/Interface.luau"), "Interface")
    end
    function State:Start()
        self.Thread = coroutine.create(function() self.Result = table.pack(pcall(function() return self:Load() end)) end)
        local Ok, Value = coroutine.resume(self.Thread)
        assert(Ok, Value)
        return Value
    end
    function State:Resume()
        local Ok, Value = coroutine.resume(self.Thread)
        assert(Ok, Value)
        assert(coroutine.status(self.Thread) == "dead", "fixture unexpectedly yielded again")
        return self.Result
    end
    function State:SettingsTab()
        local Group = {}
        function Group:AddToggle(Name, Data) State.Settings[Name] = Data; return self end
        function Group:AddDropdown(Name, Data) State.Settings[Name] = Data; return self end
        function Group:AddDivider() end
        function Group:AddLabel() return self end
        function Group:AddKeyPicker(Name) Session.Interface.Library.Options[Name] = {}; return self end
        function Group:AddButton(Name, Callback) State.Buttons[Name] = Callback; return self end
        local Window = { AddTab = function() return { AddLeftGroupbox = function() return Group end } end }
        Session.Interface.ApplySettingsTab(Window)
    end
    return State
end

local function assertDisposed(State)
    for _, Library in ipairs(State.Libraries) do
        assert(Library.UnloadCalls == 1, "library cleanup must run exactly once")
        assert(Library.ScreenGui.Destroyed, "old GUI leaked")
        assert(#Library.Signals == 0, "old library retained signals")
    end
    for _, Connection in ipairs(State.Connections) do assert(not Connection.Connected, "old signal leaked") end
    for _, Cursor in ipairs(State.Cursors) do assert(not Cursor.Active, "old Linoria cursor leaked") end
    for _, Object in ipairs(State.Instances) do assert(Object.Destroyed, "old library/cursor GUI leaked") end
end

local function assertCurrent(State)
    assert(State.Globals.Abysall == State.Session, "new session was replaced or cleared")
    local Library = State.Session.Interface.Library
    assert(not Library.ScreenGui.Destroyed and Library.UnloadCalls == 0, "new GUI was unloaded")
    for _, Connection in ipairs(State.Connections) do assert(Connection.Connected, "new signal was disconnected") end
    for _, Cursor in ipairs(State.Cursors) do assert(Cursor.Active, "new cursor was destroyed") end
    if State.Session.UILibrary == "Linoria" then
        assert(State.Globals.Toggles == Library.Toggles and State.Globals.Options == Library.Options,
            "old initialization replaced the new Linoria globals")
        assert(State.Input.MouseIconEnabled == false and State.Input.MouseBehavior == "default",
            "old cleanup restored the mouse over the active cursor")
    else
        assert(State.Globals.Library == Library, "old cleanup cleared the new Obsidian global")
    end
end

for _, Style in ipairs({ "Linoria", "Obsidian" }) do
    test(Style .. " manual Settings unload then stale addon completion does not run callbacks twice", function()
        local State = fixture(Style)
        local Session, Environment = State.Session, State.Environment
        Environment.Bootstrap = function()
            State:Load()
            local Library = Session.Interface.Library
            Library:OnUnload(function()
                Library.CallbackCalls += 1
                assert(Session.CleanedLibrary == Library, "manual unload was not marked before the callback")
                -- Keep a dynamic global read, as the affected game callbacks do.
                Environment.Abysall.ESPLibrary:Unload()
                State.Globals.Abysall = nil
            end)
            State:SettingsTab()
            return Session.RunModule("coroutine.yield('addon'); return true", "yielding-addon")
        end
        State.Thread = coroutine.create(function() run(CleanupSource .. "\n" .. InterruptedSource, Environment) end)
        local Ok, Value = coroutine.resume(State.Thread)
        assert(Ok and Value == "addon", tostring(Value))
        State.Buttons.Unload()
        assert(State.Globals.Abysall == nil and State.Libraries[1].CallbackCalls == 1)
        local NewState = fixture(Style, State.Globals)
        NewState:Load()
        local Resumed, Error = coroutine.resume(State.Thread)
        assert(Resumed, Error)
        assert(coroutine.status(State.Thread) == "dead")
        State.Cleanup(Session, true)
        Session.Interface.Library:Unload()
        assert(State.Libraries[1].CallbackCalls == 1, "stale bootstrap reran the game callback")
        assertDisposed(State)
        assertCurrent(NewState)
    end)

    for _, NewStyle in ipairs({ "Linoria", "Obsidian" }) do
        test(Style .. " yielded library init is disposed before rejecting stale result; replacement=" .. NewStyle, function()
            local State = fixture(Style, nil, "library")
            assert(State:Start() == "library")
            assert(State.Session.Interface and not State.Session.Interface.Library,
                "the provisional interface should be owned before its library returns")
            State.Cleanup(State.Session, true)
            local NewState = fixture(NewStyle, State.Globals)
            NewState:Load()
            local Result = State:Resume()
            assert(not Result[1] and tostring(Result[2]):find("Loading interrupted", 1, true),
                "superseded library result bypassed the session guard")
            assert(State.Session.Interface.Library == State.Libraries[1], "late result was never registered")
            State.Cleanup(State.Session, true)
            assertDisposed(State)
            assertCurrent(NewState)
        end)
    end

    test(Style .. " ordinary interface success and unload preserve varargs and nil results", function()
        local State = fixture(Style)
        local Interface = State:Load()
        assert(Interface == State.Session.Interface and Interface.Library == State.Libraries[1])
        assertCurrent(State)
        local CallbackCalls = 0
        Interface.Library:OnUnload(function()
            CallbackCalls += 1
            Interface.Library:Unload("recursive")
            State.Cleanup(State.Session, true)
        end)
        local Result = table.pack(Interface.Library:Unload("first", nil, "third"))
        assert(Result.n == 3 and Result[1] == "unloaded" and Result[2] == nil and Result[3] == 3,
            "unload wrapper changed results or arguments")
        Interface:Unload()
        assert(CallbackCalls == 1 and State.Globals.Abysall == nil)
        assertDisposed(State)
        if Style == "Linoria" then
            assert(State.Input.MouseIconEnabled and State.Input.MouseBehavior == "locked",
                "Linoria cursor did not restore the mouse state")
        end
    end)

    test(Style .. " theme initialization supersession cleans only its captured interface", function()
        local State = fixture(Style, nil, "theme")
        assert(State:Start() == "theme")
        State.Cleanup(State.Session, true)
        local NewState = fixture(Style, State.Globals)
        NewState:Load()
        local Result = State:Resume()
        assert(not Result[1] and tostring(Result[2]):find("Loading interrupted", 1, true))
        State.Cleanup(State.Session, true)
        assertDisposed(State)
        assertCurrent(NewState)
    end)
end

test("throwing Linoria unload still disposes cursor/GUI and cannot rerun callbacks", function()
    local State = fixture("Linoria")
    local Interface = State:Load()
    local Calls = 0
    Interface.Library:OnUnload(function()
        Calls += 1
        error("broken game cleanup")
    end)
    local Ok, Err = pcall(function() Interface.Library:Unload() end)
    assert(not Ok and tostring(Err):find("broken game cleanup", 1, true), "unload error was swallowed")
    assert(State.Session.CleanedLibrary == Interface.Library and State.Globals.Abysall == nil)
    local NewState = fixture("Linoria", State.Globals)
    NewState:Load()
    State.Cleanup(State.Session, true)
    Interface.Library:Unload()
    assert(Calls == 1)
    assertDisposed(State)
    assertCurrent(NewState)
end)

test("yielding unload is marked before a replacement loader can reenter it", function()
    local State = fixture("Linoria")
    local Interface = State:Load()
    local Calls = 0
    Interface.Library:OnUnload(function()
        Calls += 1
        coroutine.yield("unload")
    end)
    local Thread = coroutine.create(function() Interface.Library:Unload() end)
    local Ok, Value = coroutine.resume(Thread)
    assert(Ok and Value == "unload")
    State.Cleanup(State.Session, true)
    local NewState = fixture("Linoria", State.Globals)
    NewState:Load()
    local Resumed, Error = coroutine.resume(Thread)
    assert(Resumed, Error)
    State.Cleanup(State.Session, true)
    assert(Calls == 1)
    assertDisposed(State)
    assertCurrent(NewState)
end)

test("module result registration preserves all returns and runs before the stale postcondition", function()
    local State = fixture("Obsidian")
    local Observed
    local Values = table.pack(State.Session.RunModuleWithResult("return ..., nil, 3", "values", function(...)
        Observed = table.pack(...)
    end, "first"))
    assert(Values.n == 3 and Values[1] == "first" and Values[2] == nil and Values[3] == 3)
    assert(Observed.n == Values.n and Observed[1] == Values[1] and Observed[3] == Values[3])
    local Replacement = {}
    State.Environment.Supersede = function() State.Globals.Abysall = Replacement end
    local Ok, Err = pcall(State.Session.RunModuleWithResult,
        "Supersede(); return 7, nil, 9", "late-values", function(...)
            Observed = table.pack(...)
        end)
    assert(not Ok and tostring(Err):find("Loading interrupted", 1, true))
    assert(Observed.n == 3 and Observed[1] == 7 and Observed[3] == 9)
    local Called = false
    assert(not pcall(State.Session.RunModuleWithResult, "error('must never execute')", "stale", function() Called = true end))
    assert(not Called and State.Globals.Abysall == Replacement)
end)

test("interface owns cursor returned after a yielding cursor factory was superseded", function()
    local State = fixture("Linoria")
    State.Sources.LinoriaCursor = [[return function()
        coroutine.yield("cursor")
        return RecordCursor({ Active = true, Drawing = {}, Destroy = function(self) self.Active = false end })
    end]]
    assert(State:Start() == "cursor")
    State.Cleanup(State.Session, true)
    local NewState = fixture("Linoria", State.Globals)
    NewState:Load()
    local Result = State:Resume()
    assert(not Result[1] and tostring(Result[2]):find("Loading interrupted", 1, true))
    assert(#State.Libraries == 0 and #State.Cursors == 1 and not State.Cursors[1].Active)
    assertCurrent(NewState)
end)

test("Settings callbacks keep the session captured when the component was loaded", function()
    local State = fixture("Obsidian")
    State:Load()
    local Calls = {}
    State.Session.SetTelemetry = function(Value) Calls.Telemetry = Value; return true end
    State.Session.SetUIStyle = function(Value) Calls.Style = Value; return true end
    State:SettingsTab()
    local NewState = fixture("Obsidian", State.Globals)
    NewState:Load()
    NewState.Session.SetTelemetry = function() error("new telemetry preference was changed") end
    NewState.Session.SetUIStyle = function() error("new UI style preference was changed") end
    State.Settings.SendAnonymousStats.Callback(false)
    State.Settings.UILibrary.Callback("Linoria")
    assert(Calls.Telemetry == false and Calls.Style == "Linoria")
    assertCurrent(NewState)
end)

print("interface lifecycle: " .. Passed .. " checks passed")
