-- source: Games/Doors/RunTracker.luau
-- source: Games/Doors/Main.luau
-- source: Components/GameRegistry.luau

-- Run the production tab and its registration against a local clock and UI.
local TrackerPath = "Games/Doors/RunTracker.luau"
local Registry = assert(loadstring(source("Components/GameRegistry.luau")))()
local Main = source("Games/Doors/Main.luau"):gsub("\r\n", "\n")
local function section(First, Last)
    local Start = assert(Main:find(First, 1, true), First)
    return Main:sub(Start, assert(Main:find(Last, Start + #First, true), Last) - 1)
end
local Mount = section("while not Unloaded and not Globals.MainUI do", "Abysall.Interface.ApplyAddons(Window")
local Cleanup = section("for Key, Connection in Connections do", "\n\t-- PROMPT")
local Passed = 0
local function check(Name, Test)
    local Ok, Reason = pcall(Test)
    assert(Ok, Name .. " - " .. tostring(Reason))
    Passed += 1
    print("PASS " .. Name)
end
local function contains(Text, Expected)
    assert(Text:find(Expected, 1, true), string.format("Expected %q in %q", Expected, Text))
end

local function signal()
    local Event = { List = {} }
    function Event:Connect(Fn)
        local Entry = { Callback = Fn }
        table.insert(self.List, Entry)
        function Entry:Disconnect()
            local Index = table.find(Event.List, self)
            if Index then table.remove(Event.List, Index) end
        end
        return Entry
    end
    function Event:Fire()
        for _, Entry in ipairs(table.clone(self.List)) do Entry.Callback() end
    end
    return Event
end

local function fixture(Config)
    Config = Config or {}
    local F = {
        Time = 0, Memory = 2048, Samples = 0, Captures = 0, Alerts = {}, Warnings = {},
        Labels = {}, Buttons = {}, Frame = signal(), Alive = signal(), CurrentRoom = signal(),
        Attributes = { Alive = true, CurrentRoom = 10 }, GUI = {}, Connections = {},
    }
    if Config.Dead then F.Attributes.Alive = false end
    if Config.Waiting then F.Attributes.CurrentRoom = nil end
    local Library = { Toggles = {}, Options = {}, Scheme = { BackgroundColor = 1, FontColor = 2, AccentColor = 3 } }
    function Library:Notify(Text) table.insert(F.Alerts, Text) end
    local function control(Group, Key, Default)
        local C = { Value = Default }
        function C:OnChanged(Fn)
            self.Callback = Fn
            if Config.Immediate then Fn(self.Value) end
        end
        function C:SetValue(Value)
            self.Value = Value
            if self.Callback then self.Callback(Value) end
        end
        Group[Key] = C
    end
    function F:set(Name, Value)
        local C = assert(Library.Toggles[Name] or Library.Options[Name], Name)
        C:SetValue(Value)
    end
    function F:attribute(Name, Value)
        self.Attributes[Name] = Value
        self[Name]:Fire()
    end
    function F:advance(Seconds, Frames)
        local Start = self.Time
        for Index = 1, Frames or 1 do
            self.Time = Start + Seconds * Index / (Frames or 1)
            self.Frame:Fire()
        end
    end
    function F:checkListeners(Rooms, Frames)
        assert(#self.Alive.List == Rooms and #self.CurrentRoom.List == Rooms and #self.Frame.List == Frames)
    end
    local Tab = {}
    function Tab:AddLeftGroupbox(Name)
        local Box = {}
        function Box:AddToggle(Key, Info) control(Library.Toggles, Key, Info.Default) end
        function Box:AddDropdown(Key, Info) control(Library.Options, Key, Info.Values[Info.Default]) end
        function Box:AddSlider(Key, Info) control(Library.Options, Key, Info.Default) end
        function Box:AddButton(Text, Fn) F.Buttons[Text] = Fn end
        function Box:AddLabel(Text)
            F.Labels[Name] = Text
            return { SetText = function(_, Value) F.Labels[Name] = Value end }
        end
        return Box
    end
    Tab.AddRightGroupbox = Tab.AddLeftGroupbox
    local function instance(Class, Parent)
        local Object = { Parent = Parent, Visible = true }
        function Object:Destroy() self.Destroyed = true end
        if Class == "TextLabel" then
            assert(not F.HUD, "Created a second HUD")
            F.HUD = Object
        elseif Class == "Frame" then F.Bar = Object end
        return Object
    end
    local Session = { Interface = {} }
    local Env = setmetatable({
        Session = Session, Abysall = Session, Globals = { MainUI = true }, Connections = F.Connections,
        Library = Library, Container = F.GUI, Floor = Config.Floor or "Hotel",
        LocalPlayer = {
            GetAttribute = function(_, Name) return F.Attributes[Name] end,
            GetAttributeChangedSignal = function(_, Name) return F[Name] end,
        },
        Services = {
            RunService = { RenderStepped = F.Frame },
            Stats = { GetTotalMemoryUsageMb = function()
                F.Samples += 1
                if F.Memory == nil then error("Stats unavailable") end
                return F.Memory
            end },
        },
        RoomResources = { GetStats = function()
            F.Captures += 1
            return { Scopes = 7, Connections = 8, Tasks = 9, Instances = 10 }
        end },
        Window = { AddTab = function(_, Title) assert(Title == "Run"); return Tab end },
        os = { clock = function() return F.Time end },
        Instance = { new = instance }, Enum = { Font = { Code = 1 } },
        UDim2 = { new = table.pack, fromOffset = table.pack }, UDim = { new = table.pack },
        Vector2 = { new = table.pack }, warn = function(Text) table.insert(F.Warnings, Text) end,
    }, { __index = getfenv() })
    F.Env = Env
    Env.getgenv = function() return Env end
    function Session.FetchModules(Urls)
        assert(Urls.RunTracker:sub(-#TrackerPath) == TrackerPath)
        if Config.Missing then error("Optional download failed") end
        return { RunTracker = source(TrackerPath) }
    end
    function Session.RunModule(Body, Name)
        assert(Name == "Doors/RunTracker")
        return setfenv(assert(loadstring(Body, Name)), Env)()
    end
    function Session.Interface.ApplySettingsTab()
        F.SettingsLoaded = true
        if Config.AutoStart then F:set("RunTracking", true) end
    end
    setfenv(assert(loadstring(Mount, "Run/mount")), Env)()
    F.Unload = setfenv(assert(loadstring(Cleanup, "Run/cleanup")), Env)
    if not Config.Missing then assert(F.Connections.RunTracker, F.Warnings[1]) end
    return F
end

check("DOORS registers the tracker before loading profiles and tolerates a missing download", function()
    local Entry = Registry:Resolve(2440500124, 0)
    assert(table.find(Entry.Dependencies, TrackerPath))
    local F = fixture({ Missing = true })
    assert(F.SettingsLoaded and not F.Connections.RunTracker and #F.Warnings == 1)
    F:checkListeners(0, 0)
    fixture({ AutoStart = true }):checkListeners(1, 1)
end)

check("both callback registration modes leave default trackers idle", function()
    for _, Immediate in ipairs({ true, false }) do
        local F = fixture({ Immediate = Immediate })
        F:advance(100)
        F:checkListeners(0, 0)
        assert(not F.HUD and F.Samples == 0 and F.Captures == 0)
        F.Buttons["Capture snapshot"]()
        assert(F.Captures == 1 and F.Labels["Room resources"] == "7 scopes, 8 connections\n9 tasks, 10 instances")
    end
end)

check("late and invalid room attributes do not move the baseline", function()
    local F = fixture({ Waiting = true, AutoStart = true })
    for _, Value in ipairs({ "invalid", -1, 2.5, math.huge, 0/0 }) do F:attribute("CurrentRoom", Value) end
    F:advance(60)
    contains(F.HUD.Text, "Waiting for room  |  00:00:00")
    F:attribute("CurrentRoom", "0")
    F:advance(3661)
    contains(F.HUD.Text, "Room 0  |  01:01:01")
    contains(F.HUD.Text, "+0 / 10  |  ETA --")
end)

check("goal pace counts forward progress and includes time spent backtracking", function()
    local F = fixture({ AutoStart = true })
    F:set("RunGoal", 4)
    F:advance(10)
    F:attribute("CurrentRoom", 11)
    contains(F.HUD.Text, "ETA 00:00:30")
    assert(F.Bar.Size[1] == 0.25)
    F:attribute("CurrentRoom", 9)
    F:advance(5)
    F:attribute("CurrentRoom", 11)
    contains(F.HUD.Text, "+1 / 4  |  ETA 00:00:25")
    contains(F.Labels["Run tracker"], "Split time 00:00:05")
    F:advance(7)
    F:attribute("CurrentRoom", 12)
    contains(F.Labels["Run tracker"], "Average 11.0s per room")
    contains(F.Labels["Recent splits"], "11 > 12   12.0s")
    F:advance(30)
    contains(F.HUD.Text, "Behind pace")
    assert(F.Samples == 0 and #F.Alerts == 0)
end)

check("a combined split neither fabricates a best room nor floods alerts", function()
    local F = fixture({ AutoStart = true })
    F:set("RunSplitAlerts", "5")
    F:advance(12)
    F:attribute("CurrentRoom", 17)
    assert(#F.Alerts == 1)
    contains(F.Alerts[1], "Room 17")
    F:advance(3)
    F:attribute("CurrentRoom", 21)
    assert(#F.Alerts == 2 and F.Bar.Size[1] == 1)
    contains(F.Alerts[2], "Goal reached!")
    contains(F.Labels["Recent splits"], "Best single room --\n17 > 21   3.0s\n10 > 17   12.0s")
    F:attribute("CurrentRoom", 15)
    F:attribute("CurrentRoom", 21)
    assert(#F.Alerts == 2)
    F:set("RunGoalAlert", false)
    F:set("RunGoal", 12)
    F:attribute("CurrentRoom", 22)
    assert(#F.Alerts == 2)
end)

check("history stays at five entries over 1000 rooms and keeps the fastest single split", function()
    local F = fixture({ Floor = "Rooms", AutoStart = true })
    F:set("RunGoal", 1000)
    for Index = 1, 1000 do
        F.Time += if Index == 1 then 0.5 else 2
        F:attribute("CurrentRoom", Index + 10)
    end
    local Lines = F.Labels["Recent splits"]:split("\n")
    assert(#Lines == 6 and Lines[1] == "Best single room 0.5s")
    contains(Lines[2], "A-1009 > A-1010")
    assert(#F.Alerts == 1 and F.Bar.Size[1] == 1)
    F:checkListeners(1, 1)
end)

check("HUD uses floor numbering and moves without rebuilding", function()
    for Floor, Expected in pairs({ Rooms = "A-010", Mines = "110", Backdoor = "-40", Hotel = "10" }) do
        local F = fixture({ Floor = Floor, AutoStart = true })
        assert(F.HUD.Parent == F.GUI and F.HUD.Visible)
        contains(F.HUD.Text, "Room " .. Expected .. "  |")
        F:set("RunHUD", false)
        assert(not F.HUD.Visible)
        F:set("RunHUDPosition", "Bottom right")
        F:set("RunHUD", true)
        assert(F.HUD.Visible and F.HUD.AnchorPoint[1] == 1 and F.HUD.AnchorPoint[2] == 1)
    end
end)

check("spectator progress is ignored and death time is excluded from a split", function()
    local F = fixture({ AutoStart = true })
    F:advance(3)
    F:attribute("Alive", false)
    F:attribute("CurrentRoom", 81)
    F:advance(90)
    contains(F.HUD.Text, "Paused  |  00:00:03")
    F:attribute("Alive", true)
    contains(F.HUD.Text, "+0 / 10")
    F:attribute("CurrentRoom", 10)
    F:advance(6)
    F:attribute("CurrentRoom", 11)
    contains(F.Labels["Recent splits"], "10 > 11   9.0s")
    assert(#F.Alerts == 0)
end)

check("tracking started while dead waits for a personal room", function()
    local F = fixture({ Dead = true, AutoStart = true })
    F:attribute("CurrentRoom", 90)
    F:advance(50)
    F:attribute("Alive", true)
    F:attribute("CurrentRoom", 5)
    F:advance(4)
    F:attribute("CurrentRoom", 6)
    contains(F.HUD.Text, "+1 / 10")
    contains(F.Labels["Recent splits"], "5 > 6   4.0s")
end)

check("the personal clock resumes even when the spectator room outlasts the revive", function()
    for _, RoomFirst in ipairs({ true, false }) do
        local F = fixture({ AutoStart = true })
        F:advance(3)
        F:attribute("Alive", false)
        F:attribute("CurrentRoom", 81)
        F:advance(90)
        if RoomFirst then F:attribute("CurrentRoom", 10) end
        F:attribute("Alive", true)
        F:advance(4)
        contains(F.HUD.Text, "00:00:07\n+0 / 10")
        assert(not F.HUD.Text:find("Room 81", 1, true))
        if not RoomFirst then F:attribute("CurrentRoom", 10) end
        F:advance(2)
        F:attribute("CurrentRoom", 11)
        contains(F.Labels["Recent splits"], "10 > 11   9.0s")
    end
end)

check("stop freezes results and restart invalidates old room callbacks", function()
    local F = fixture({ AutoStart = true })
    local Old = F.CurrentRoom.List[1].Callback
    F:advance(9)
    F:attribute("CurrentRoom", 11)
    F:set("RunTracking", false)
    F:checkListeners(0, 0)
    assert(not F.HUD.Visible)
    F:set("RunGoal", 5)
    F:advance(30)
    contains(F.Labels["Run tracker"], "Stopped  |  00:00:09\n+1 / 10")
    F.Buttons["Restart at current room"]()
    F:checkListeners(1, 1)
    F.Attributes.CurrentRoom = 44
    Old()
    contains(F.HUD.Text, "Room 11  |  00:00:00\n+0 / 5")
    F.Buttons["Restart at current room"]()
    contains(F.HUD.Text, "Room 44")
    assert(F.Labels["Recent splits"] == "No splits yet.")
    F:checkListeners(1, 1)
end)

check("FPS and memory can run alone and share one frame listener with the timer", function()
    local F = fixture()
    F:set("RunPerformance", true)
    F:checkListeners(0, 1)
    F:advance(1, 60)
    contains(F.HUD.Text, "60 FPS  |  2048 MB")
    F:set("RunTracking", true)
    F:checkListeners(1, 1)
    F.Memory = 3072
    F:advance(3, 180)
    assert(F.Samples == 1)
    F:advance(1, 60)
    assert(F.Samples == 2)
    contains(F.Labels.Performance, "Peak 3072 MB  |  +1024 MB")
    F:set("RunTracking", false)
    F:checkListeners(0, 1)
    F.Memory = 1500
    F:advance(5)
    contains(F.Labels.Performance, "Peak 3072 MB  |  -548 MB")
    F:set("RunPerformance", false)
    F:checkListeners(0, 0)
    assert(not F.HUD.Visible and #F.Alerts == 0)
end)

check("invalid memory readings recover without erasing the peak or initial baseline", function()
    local F = fixture()
    F.Memory = nil
    F:set("RunPerformance", true)
    contains(F.HUD.Text, "Memory N/A")
    F.Memory = 2000
    F:advance(5)
    for _, Reading in ipairs({ 0, -1, 0/0, math.huge, "bad" }) do
        F.Memory = Reading
        F:advance(5)
        contains(F.Labels.Performance, "Memory N/A\nPeak 2000 MB")
    end
    F.Memory = 1950
    F:advance(5)
    contains(F.Labels.Performance, "Peak 2000 MB  |  -50 MB")
end)

check("a memory alert rearms at 256 MB below the limit and zero disables it", function()
    local F = fixture()
    F:set("RunMemoryLimit", 4)
    F:set("RunPerformance", true)
    for _, Reading in ipairs({ 4096, 5000, 3841, 4097 }) do
        F.Memory = Reading
        F:advance(5)
        assert(#F.Alerts == 1)
    end
    F.Memory = 3840
    F:advance(5)
    F.Memory = 4096
    F:advance(5)
    assert(#F.Alerts == 2)
    F:set("RunMemoryLimit", 0)
    F.Memory = 12000
    F:advance(5)
    assert(#F.Alerts == 2)
end)

check("reapplying the same memory limit does not trigger another warning", function()
    local F = fixture()
    F:set("RunMemoryLimit", 2)
    F:set("RunPerformance", true)
    F:set("RunMemoryLimit", 2)
    F:advance(5)
    assert(#F.Alerts == 1, "Duplicated warning after profile reload")
    F:set("RunMemoryLimit", 1)
    F:advance(5)
    assert(#F.Alerts == 2)
end)

check("rapid toggle cycles, unload and session replacement release all listeners", function()
    for _, Replace in ipairs({ true, false }) do
        local F = fixture({ Immediate = true })
        for _ = 1, 50 do
            F:set("RunTracking", true)
            F:set("RunPerformance", true)
            F:checkListeners(1, 1)
            F:set("RunPerformance", false)
            F:set("RunTracking", false)
            F:checkListeners(0, 0)
        end
        F:set("RunTracking", true)
        F:set("RunPerformance", true)
        if Replace then F.Env.Abysall = {}; F:advance(6) else F.Unload() end
        F.Unload()
        F.Buttons["Capture snapshot"]()
        F.Buttons["Restart at current room"]()
        F:set("RunHUD", true)
        F:checkListeners(0, 0)
        assert(F.HUD.Destroyed and F.Captures == 0 and F.Samples == 51)
    end
end)

print(string.format("%d DOORS Run tracker checks passed", Passed))
