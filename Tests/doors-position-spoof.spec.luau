-- source: Games/Doors/Main.luau

local Base = getfenv()
local Source = source("Games/Doors/Main.luau"):gsub("\r\n", "\n")
local Start = assert(Source:find("local PositionSpoofState", 1, true))
local Finish = assert(Source:find("\nOnChange(\"PositionSpoof\"", Start, true))
local Block = Source:sub(Start, Finish - 1)

local function cframe(Y)
    return setmetatable({ Y = Y }, {
        __mul = function(Left, Right) return cframe(Left.Y + Right.Y) end,
    })
end

local function point(Y)
    return setmetatable({ Y = Y }, {
        __sub = function(Left, Right)
            return { Magnitude = math.abs(Left.Y - Right.Y) }
        end,
    })
end

local function fixture(Floor)
    local Character = { Parent = true }
    local Root = { Parent = Character, CFrame = cframe(0), Position = point(0) }
    local Humanoid = { Parent = Character, HipHeight = 2.367 }
    local CrouchCalls = 0
    local Env = setmetatable({
        Floor = Floor,
        RootPart = Root,
        Humanoid = Humanoid,
        Character = Character,
        LocalPlayer = { Character = Character },
        Functions = {},
        RemotesFolder = {
            FindFirstChild = function(_, Name)
                if Name ~= "Crouch" then return nil end
                return { FireServer = function() CrouchCalls += 1 end }
            end,
        },
        Vector3 = {},
        CFrame = { new = function(_, Y) return cframe(Y or 0) end },
        ToggleOn = function(Name) return Name == "PositionSpoof" end,
        OnChange = function() end,
        Toggles = { PositionSpoof = { AddKeyPicker = function() end } },
    }, { __index = Base })
    setfenv(assert(loadstring(Block, "Doors/position-spoof")), Env)()
    return Env, Root, Humanoid, function() return CrouchCalls end
end

local function check(Name, Callback)
    local Ok, Err = pcall(Callback)
    assert(Ok, Name .. ": " .. tostring(Err))
    print("PASS " .. Name)
end

check("Position Spoof applies and restores on Hotel", function()
    local Env, Root, Humanoid, CrouchCalls = fixture("Hotel")
    assert(Env.Functions.ApplyPositionSpoof(true))
    assert(Root.CFrame.Y == -2.346 and Humanoid.HipHeight == 0.05 and CrouchCalls() == 1)
    Env.Functions.ApplyPositionSpoof(false)
    assert(Root.CFrame.Y == 0 and Humanoid.HipHeight == 2.367)
end)

check("Position Spoof leaves the legacy OldHotel path untouched", function()
    local Env, Root, Humanoid = fixture("OldHotel")
    assert(not Env.Functions.ApplyPositionSpoof(true))
    assert(Root.CFrame.Y == 0 and Humanoid.HipHeight == 2.367)
end)

check("Position Spoof does not add a second offset during movement", function()
    local Env, Root, Humanoid = fixture("Rooms")
    Env.Functions.ApplyPositionSpoof(true)
    Root.CFrame, Root.Position = cframe(0), point(0)
    Env.Functions.ApplyPositionSpoof(true)
    assert(Root.CFrame.Y == 0 and Humanoid.HipHeight == 0.05,
        tostring(Root.CFrame.Y) .. ":" .. tostring(Humanoid.HipHeight))
    Root.CFrame, Root.Position = cframe(5), point(5)
    Env.Functions.ApplyPositionSpoof(true)
    assert(Root.CFrame.Y == 5, "ordinary movement accumulated another spoof offset: " .. tostring(Root.CFrame.Y))
    Env.Functions.ApplyPositionSpoof(false)
    assert(Root.CFrame.Y == 7.346 and Humanoid.HipHeight == 2.367,
        "restore=" .. tostring(Root.CFrame.Y) .. ":" .. tostring(Humanoid.HipHeight))
end)

check("Position Spoof resets state for a respawned root", function()
    local Env, Root, Humanoid = fixture("Hotel")
    Env.Functions.ApplyPositionSpoof(true)
    local NewRoot = { Parent = Env.Character, CFrame = cframe(10), Position = point(10) }
    local NewHumanoid = { Parent = Env.Character, HipHeight = 3 }
    Env.RootPart, Env.Humanoid = NewRoot, NewHumanoid
    Env.Functions.ApplyPositionSpoof(true)
    assert(NewRoot.CFrame.Y == 7.654 and NewHumanoid.HipHeight == 0.05)
end)

print("4 DOORS Position Spoof checks passed")
