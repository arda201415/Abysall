-- source: Games/Doors/Main.luau

local Base = getfenv()
local Source = source("Games/Doors/Main.luau"):gsub("\r\n", "\n")
local Start = assert(Source:find("local PositionSpoofState", 1, true))
local Finish = assert(Source:find("\nOnChange(\"CrouchSpoof\"", Start, true))
local Block = Source:sub(Start, Finish - 1)
local Unload = assert(Source:find("Library:OnUnload(function()", Finish, true))
local _, CleanupStart = Source:find("\n\tFunctions.StopVelocityManipulation()", Unload, true)
assert(CleanupStart, "unload movement cleanup was not found")
local DisconnectStart = assert(Source:find("\n\tfor Key, Connection in Connections do", CleanupStart, true))
local _, CleanupEnd = Source:find("\n\tend\n", DisconnectStart, true)
assert(CleanupEnd, "unload connection cleanup was not found")
-- Run the production unload slice that restores this feature and disconnects its listener.
local Cleanup = "Library:OnUnload(function()" .. Source:sub(CleanupStart + 1, CleanupEnd) .. "end)"

local Vector = {}
local function vector(X, Y, Z) return setmetatable({ X = X or 0, Y = Y or 0, Z = Z or 0 }, Vector) end
Vector.__sub = function(A, B) return vector(A.X - B.X, A.Y - B.Y, A.Z - B.Z) end
Vector.__index = function(Self, Key)
    if Key == "Magnitude" then return math.sqrt(Self.X ^ 2 + Self.Y ^ 2 + Self.Z ^ 2) end
end

local Frame = {}
local function frame(X, Y, Z)
    return setmetatable({ X = X or 0, Y = Y or 0, Z = Z or 0, Position = vector(X, Y, Z) }, Frame)
end
Frame.__mul = function(A, B) return frame(A.X + B.X, A.Y + B.Y, A.Z + B.Z) end
Frame.__eq = function(A, B) return A.X == B.X and A.Y == B.Y and A.Z == B.Z end

local function at(Actual, Expected)
    assert((Actual - Expected).Magnitude < 0.000001,
        string.format("expected (%g, %g, %g), got (%g, %g, %g)",
            Expected.X, Expected.Y, Expected.Z, Actual.X, Actual.Y, Actual.Z))
end

local function instance(Class, Parent, Properties)
    Properties = Properties or {}
    Properties.Parent, Properties.Children = Parent, {}
    Properties.Attempts, Properties.Writes = {}, {}
    Properties.FindFirstChild = function(Self, Name) return Self.Children[Name] end
    Properties.IsA = function(_, Name) return Name == Class or (Class == "Motor6D" and Name == "JointInstance") end
    if Properties.CFrame then Properties.Position = Properties.CFrame.Position end
    return setmetatable({}, {
        __index = Properties,
        __newindex = function(_, Key, Value)
            Properties.Attempts[Key] = (Properties.Attempts[Key] or 0) + 1
            if Key == "C1" and Properties.ReadOnly then error("C1 is read-only") end
            Properties.Writes[Key] = (Properties.Writes[Key] or 0) + 1
            Properties[Key] = Value
            if Key == "CFrame" then Properties.Position = Value.Position end
        end,
    })
end

local function rig(Position, Height)
    local R = {}
    R.Character = instance("Model", true)
    R.Root = instance("Part", R.Character, { CFrame = Position })
    R.Humanoid = instance("Humanoid", R.Character, { HipHeight = Height })
    R.Torso = instance("Part", R.Character)
    R.Joint = instance("Motor6D", R.Torso, { C1 = frame(1, 0.75, -3) })
    R.Character.Children.LowerTorso, R.Torso.Children.Root = R.Torso, R.Joint
    return R
end

local function fixture(Options)
    Options = Options or {}
    local F = rig(frame(10, 20, 30), 2.367)
    F.Changes, F.Warnings, F.CrouchCalls = {}, {}, {}
    if Options.MissingJoint then F.Torso.Children.Root = nil end
    F.Joint.ReadOnly = Options.ReadOnly
    local Heartbeat = {}
    function Heartbeat:Connect(Callback)
        assert(not F.Connection, "unexpected duplicate Heartbeat registration")
        F.Connection = { Connected = true, Callback = Callback, Disconnects = 0 }
        function F.Connection:Disconnect()
            self.Connected = false
            self.Disconnects += 1
        end
        return F.Connection
    end
    local Toggle = { Value = false, AddKeyPicker = function() end }
    F.Env = setmetatable({
        Floor = Options.Floor or "Hotel",
        RootPart = F.Root, Humanoid = F.Humanoid, Character = F.Character,
        LocalPlayer = { Character = F.Character },
        Functions = {},
        Connections = {}, Services = { RunService = { Heartbeat = Heartbeat } },
        Library = { OnUnload = function(_, Callback) F.Unload = Callback end },
        RemotesFolder = {
            FindFirstChild = function(_, Name)
                if Name ~= "Crouch" then return nil end
                return { FireServer = function(_, ...) table.insert(F.CrouchCalls, { ... }) end }
            end,
        },
        Vector3 = { new = vector, zero = vector() }, CFrame = { new = frame },
        ToggleOn = function(Name) return Name == "PositionSpoof" and Toggle.Value end,
        OnChange = function(Name, Callback) F.Changes[Name] = Callback end,
        Toggles = { PositionSpoof = Toggle },
        warn = function(Message) table.insert(F.Warnings, Message) end,
    }, { __index = Base })
    setfenv(assert(loadstring(Block .. "\n" .. Cleanup, "Doors/position-spoof")), F.Env)()
    function F:SetToggle(Value)
        Toggle.Value = Value
        return self.Changes.PositionSpoof(Value)
    end
    function F:Beat()
        assert(self.Connection, "production Heartbeat listener was not registered")
        if self.Connection.Connected then self.Connection.Callback(1 / 60) end
    end
    function F:UseRig(R)
        self.Env.Character, self.Env.RootPart, self.Env.Humanoid = R.Character, R.Root, R.Humanoid
        self.Env.LocalPlayer.Character = R.Character
    end
    return F
end

local Checks, Failures = 0, 0
local function check(Name, Callback)
    local Ok, Err = pcall(Callback)
    Checks += 1
    if Ok then
        print("PASS " .. Name)
    else
        Failures += 1
        print("FAIL " .. Name .. ": " .. tostring(Err))
    end
end

check("toggle applies the root offset, HipHeight and original-relative C1", function()
    local F = fixture()
    F:SetToggle(true)
    at(F.Root.Position, vector(10, 17.654, 30))
    at(F.Root.CFrame.Position, F.Root.Position)
    assert(F.Humanoid.HipHeight == 0.05)
    assert(F.Joint.C1 == frame(1, 0.75 - 2.346, -3), "joint C1 was not spoofed")
    assert(F.Joint.Writes.C1 == 1 and F.Root.Writes.CFrame == 1)
    assert(#F.CrouchCalls == 1 and F.CrouchCalls[1][1] == true and F.CrouchCalls[1][2] == true)
end)

check("the registered Heartbeat repairs game-overwritten C1 while enabled", function()
    local F = fixture()
    F:SetToggle(true)
    F.Joint.C1, F.Humanoid.HipHeight = frame(7, 9, 11), 4
    local Writes = F.Joint.Writes.C1
    F:Beat()
    assert(F.Joint.C1 == frame(1, 0.75 - 2.346, -3), "Heartbeat did not repair C1 drift")
    assert(F.Joint.Writes.C1 == Writes + 1 and F.Humanoid.HipHeight == 0.05)
    assert(F.Root.Writes.CFrame == 1 and #F.CrouchCalls == 1)
end)

check("unchanged Heartbeats avoid redundant C1 and root writes", function()
    local F = fixture()
    F:SetToggle(true)
    for _ = 1, 20 do F:Beat() end
    assert(F.Joint.Attempts.C1 == 1, "unchanged C1 was rewritten")
    assert(F.Root.Writes.CFrame == 1 and #F.CrouchCalls == 1)
end)

check("a joint arriving after enable captures its own original C1", function()
    local F = fixture({ MissingJoint = true })
    F:SetToggle(true)
    F:Beat()
    F.Joint.C1 = frame(-2, 5, 8)
    F.Torso.Children.Root = F.Joint
    F:Beat()
    assert(F.Joint.C1 == frame(-2, 5 - 2.346, 8), "late joint was not applied")
    F:SetToggle(false)
    assert(F.Joint.C1 == frame(-2, 5, 8), "late joint original was not restored")
end)

check("a replacement joint captures and restores its distinct original C1", function()
    local F = fixture()
    F:SetToggle(true)
    F.Joint.Parent = nil
    local Replacement = instance("Motor6D", F.Torso, { C1 = frame(4, 6, 8) })
    F.Torso.Children.Root = Replacement
    F:Beat()
    assert(F.Joint.C1 == frame(1, 0.75, -3), "replaced joint original was not restored")
    assert(Replacement.C1 == frame(4, 6 - 2.346, 8), "replacement original was not captured")
    F:Beat()
    assert(Replacement.Writes.C1 == 1)
    F:SetToggle(false)
    assert(Replacement.C1 == frame(4, 6, 8) and Replacement.Writes.C1 == 2)
end)

check("read-only C1 warns once while root and HipHeight fallback stay active", function()
    local F = fixture({ ReadOnly = true })
    F:SetToggle(true)
    F.Humanoid.HipHeight = 7
    for _ = 1, 20 do F:Beat() end
    assert(F.Joint.Attempts.C1 == 1 and not F.Joint.Writes.C1, "read-only joint was retried")
    assert(#F.Warnings == 1 and F.Warnings[1]:find("C1 is read-only", 1, true))
    assert(F.Joint.C1 == frame(1, 0.75, -3) and F.Humanoid.HipHeight == 0.05)
    at(F.Root.Position, vector(10, 17.654, 30))
    F:SetToggle(false)
    at(F.Root.Position, vector(10, 20, 30))
    assert(F.Humanoid.HipHeight == 2.367 and F.Joint.Attempts.C1 == 1 and #F.Warnings == 1)
    F:SetToggle(true)
    assert(F.Joint.Attempts.C1 == 2 and #F.Warnings == 2, "new enable cycle did not reset the failure latch")
    local Replacement = instance("Motor6D", F.Torso, { C1 = frame(3, 6, 9) })
    F.Torso.Children.Root = Replacement
    F:Beat()
    assert(Replacement.C1 == frame(3, 6 - 2.346, 9), "read-only latch blocked the replacement joint")
    assert(F.Joint.Attempts.C1 == 2 and #F.Warnings == 2)
    F:SetToggle(false)
    assert(Replacement.C1 == frame(3, 6, 9))
end)

check("toggle off restores every captured value exactly once", function()
    local F = fixture()
    F:SetToggle(true)
    F:SetToggle(false)
    F:SetToggle(false)
    for _ = 1, 5 do F:Beat() end
    at(F.Root.Position, vector(10, 20, 30))
    assert(F.Humanoid.HipHeight == 2.367 and F.Joint.C1 == frame(1, 0.75, -3))
    assert(F.Root.Writes.CFrame == 2 and F.Joint.Writes.C1 == 2 and F.Humanoid.Writes.HipHeight == 2,
        "disabled callbacks repeated restoration writes")
end)

check("horizontal movement, vertical movement and teleports never add a second offset", function()
    local F = fixture({ Floor = "Rooms" })
    F:SetToggle(true)
    for Index, Position in ipairs({ frame(50, 17.654, 30), frame(50, 47.654, 30), frame(-400, 600, 800) }) do
        F.Root.CFrame = Position
        at(F.Root.Position, Position.Position)
        F:Beat()
        at(F.Root.Position, Position.Position)
        assert(F.Root.Writes.CFrame == Index + 1, "movement accumulated another root offset")
    end
    F:SetToggle(false)
    at(F.Root.Position, vector(-400, 602.346, 800))
    F:Beat()
    assert(F.Root.Writes.CFrame == 5)
end)

check("a different respawned character restores the old rig and captures new originals", function()
    local F = fixture()
    F:SetToggle(true)
    local New = rig(frame(-10, 40, 50), 3)
    New.Joint.C1 = frame(2, 8, 4)
    F:UseRig(New)
    F:Beat()
    at(F.Root.Position, vector(10, 20, 30))
    assert(F.Humanoid.HipHeight == 2.367 and F.Joint.C1 == frame(1, 0.75, -3), "old rig was abandoned")
    at(New.Root.Position, vector(-10, 37.654, 50))
    assert(New.Humanoid.HipHeight == 0.05 and New.Joint.C1 == frame(2, 8 - 2.346, 4))
    F:SetToggle(false)
    at(New.Root.Position, vector(-10, 40, 50))
    assert(New.Humanoid.HipHeight == 3 and New.Joint.C1 == frame(2, 8, 4))
end)

check("disable restores only captured state during character and root gaps", function()
    for _, Gap in ipairs({ "character changed", "root missing", "root detached" }) do
        local F = fixture()
        F:SetToggle(true)
        local New = rig(frame(100, 200, 300), 4)
        if Gap == "character changed" then
            F:UseRig(New)
        elseif Gap == "root missing" then
            F.Env.RootPart = nil
        else
            F.Root.Parent = nil
        end
        local ExpectedPosition = Gap == "root detached" and vector(10, 17.654, 30) or vector(10, 20, 30)
        local ExpectedWrites = Gap == "root detached" and 1 or 2
        F:SetToggle(false)
        F:SetToggle(false)
        F:Beat()
        at(F.Root.Position, ExpectedPosition)
        assert(F.Humanoid.HipHeight == 2.367 and F.Joint.C1 == frame(1, 0.75, -3), Gap)
        assert(F.Root.Writes.CFrame == ExpectedWrites and F.Joint.Writes.C1 == 2, Gap .. " restored twice")
        at(New.Root.Position, vector(100, 200, 300))
        assert(New.Humanoid.HipHeight == 4 and New.Joint.C1 == frame(1, 0.75, -3))
        assert(not New.Root.Writes.CFrame and not New.Humanoid.Writes.HipHeight and not New.Joint.Attempts.C1,
            "cleanup modified the new character")
    end
end)

check("OldHotel and Fools skip root, HipHeight and joint changes", function()
    for _, Floor in ipairs({ "OldHotel", "Fools" }) do
        local F = fixture({ Floor = Floor })
        assert(F:SetToggle(true) == false)
        F:Beat()
        F:SetToggle(false)
        at(F.Root.Position, vector(10, 20, 30))
        assert(F.Humanoid.HipHeight == 2.367 and F.Joint.C1 == frame(1, 0.75, -3))
        assert(not F.Root.Writes.CFrame and not F.Humanoid.Writes.HipHeight and not F.Joint.Attempts.C1)
        assert(#F.CrouchCalls == 0 and #F.Warnings == 0)
    end
end)

check("production unload cleanup restores the rig and disconnects Heartbeat", function()
    for _, ChangedCharacter in ipairs({ false, true }) do
        local F = fixture()
        F:SetToggle(true)
        if ChangedCharacter then F:UseRig(rig(frame(100, 200, 300), 4)) end
        F.Unload()
        at(F.Root.Position, vector(10, 20, 30))
        assert(F.Humanoid.HipHeight == 2.367 and F.Joint.C1 == frame(1, 0.75, -3))
        assert(not F.Connection.Connected and F.Connection.Disconnects == 1)
        F:Beat()
        assert(F.Root.Writes.CFrame == 2 and F.Joint.Writes.C1 == 2, "unloaded Heartbeat reapplied spoof")
    end
end)

assert(Failures == 0, tostring(Failures) .. "/" .. tostring(Checks) .. " DOORS Position Spoof checks failed")
print(tostring(Checks) .. " DOORS Position Spoof checks passed")
