-- Luau | Games/Doors/RunTracker.luau | Roblox client | Local run and performance display
local function duration(Seconds)
    local Total = math.floor(Seconds)
    return string.format("%02d:%02d:%02d", Total // 3600, Total // 60 % 60, Total % 60)
end

local function elapsed(Run, Now)
    return Run.Seconds + (Run.Since and Now - Run.Since or 0)
end

local function pause(Run, Now)
    Run.Seconds, Run.Since = elapsed(Run, Now), nil
end

return function(Context)
    local Library, Tab, Player = Context.Library, Context.Tab, Context.Player
    local Toggles, Options = Library.Toggles, Library.Options
    local Clock = Context.Clock or os.clock
    local Run, Performance, HUD, Bar, FrameConnection
    local RoomConnections = {}
    local Closed = false
    local Controller = {}

    local function roomName(Index)
        if Context.Floor == "Rooms" then return string.format("A-%03d", Index) end
        if Context.Floor == "Mines" then Index += 100 end
        if Context.Floor == "Backdoor" then Index -= 50 end
        return tostring(Index)
    end

    local Timer = Tab:AddLeftGroupbox("Run tracker")
    Timer:AddToggle("RunTracking", {
        Text = "Track run", Default = false,
        Tooltip = "Start here. Turning this off freezes the results. Enabling it starts a new run.",
    })
    local Summary = Timer:AddLabel("Enable Track run to start timing.", true)
    Timer:AddSlider("RunGoal", {
        Text = "Goal (new rooms)", Min = 1, Max = 1000, Default = 10, Rounding = 0,
    })
    Timer:AddToggle("RunGoalAlert", { Text = "Notify at goal", Default = true })
    Timer:AddDropdown("RunSplitAlerts", {
        Text = "Alert every N rooms", Values = { "Off", "1", "5", "10", "25", "50", "100" }, Default = 1,
    })
    local Splits = Tab:AddLeftGroupbox("Recent splits")
    local History = Splits:AddLabel("No splits yet.", true)
    local Display = Tab:AddRightGroupbox("Display")
    Display:AddToggle("RunHUD", { Text = "Show HUD while tracking", Default = true })
    Display:AddDropdown("RunHUDPosition", {
        Text = "HUD position", Values = { "Top left", "Top right", "Bottom left", "Bottom right" }, Default = 1,
    })
    local Monitor = Tab:AddRightGroupbox("Performance")
    Monitor:AddToggle("RunPerformance", { Text = "Monitor FPS and memory", Default = false })
    Monitor:AddSlider("RunMemoryLimit", {
        Text = "Memory alert (GB, 0 = off)", Min = 0, Max = 32, Default = 0, Rounding = 0,
        Tooltip = "Total memory reported by Roblox, sampled every five seconds.",
    })
    local Metrics = Monitor:AddLabel("Monitor off.", true)
    local Resources = Tab:AddRightGroupbox("Room resources")
    local Snapshot = Resources:AddLabel("Capture the hub's current room resource counts.", true)

    local function disconnectRooms()
        for _, Connection in ipairs(RoomConnections) do Connection:Disconnect() end
        table.clear(RoomConnections)
    end

    function Controller:Disconnect()
        if Closed then return end
        Closed = true
        disconnectRooms()
        if FrameConnection then FrameConnection:Disconnect(); FrameConnection = nil end
        if HUD then HUD:Destroy(); HUD, Bar = nil, nil end
        Run, Performance = nil, nil
    end

    local function active()
        if not Closed and not Context.IsCurrent() then Controller:Disconnect() end
        return not Closed
    end

    Resources:AddButton("Capture snapshot", function()
        if not active() then return end
        local Counts = Context.RoomResources:GetStats()
        Snapshot:SetText(string.format("%d scopes, %d connections\n%d tasks, %d instances",
            Counts.Scopes, Counts.Connections, Counts.Tasks, Counts.Instances))
    end)

    local function drawHUD(Lines, Fraction)
        if #Lines == 0 or not Toggles.RunHUD.Value then
            if HUD then HUD.Visible = false end
            return
        end
        if not HUD then
            HUD = Instance.new("TextLabel")
            HUD.Name = "RunHUD"
            HUD.Font = Enum.Font.Code
            HUD.TextSize = 15
            HUD.BackgroundTransparency = 0.15
            HUD.BorderSizePixel = 0
            Instance.new("UICorner", HUD).CornerRadius = UDim.new(0, 5)
            Bar = Instance.new("Frame", HUD)
            Bar.BorderSizePixel = 0
            Bar.Position = UDim2.new(0, 0, 1, -3)
            HUD.Parent = Context.Container
        end
        local Position = Options.RunHUDPosition.Value or "Top left"
        local X = Position:find("right") and 1 or 0
        local Y = Position:find("Bottom") and 1 or 0
        HUD.AnchorPoint = Vector2.new(X, Y)
        HUD.Position = UDim2.new(X, X == 0 and 12 or -12, Y, Y == 0 and 12 or -12)
        HUD.Size = UDim2.fromOffset(276, 16 + #Lines * 18)
        HUD.Text = table.concat(Lines, "\n")
        HUD.BackgroundColor3 = Library.Scheme.BackgroundColor
        HUD.TextColor3 = Library.Scheme.FontColor
        Bar.BackgroundColor3 = Library.Scheme.AccentColor
        Bar.Size = UDim2.new(Fraction, 0, 0, 3)
        HUD.Visible = true
    end

    local function render(Now)
        if Closed then return end
        local Lines, Fraction = {}, 0
        if Run then
            local Goal = Run.FinalGoal or Options.RunGoal.Value
            local Total = elapsed(Run, Now)
            local Status = if not Run.Tracking then "Stopped" elseif not Run.High then "Waiting for room"
                elseif not Run.Since then "Paused" else "Room " .. roomName(Run.Current)
            local Header = Status .. "  |  " .. duration(Total)
            local Average = Run.Count > 0 and Run.LastSplit / Run.Count or nil
            local Target = "ETA --"
            if Run.Count >= Goal then Target = "Goal reached"
            elseif Average and Average > 0 then
                local Remaining = math.ceil(Average * Goal - Total)
                Target = Remaining > 0 and "ETA " .. duration(Remaining) or "Behind pace"
            end
            local Progress = string.format("+%d / %d  |  %s", Run.Count, Goal, Target)
            local Pace = Average and string.format("Average %.1fs per room", Average) or "Average --"
            Summary:SetText(Header .. "\n" .. Progress .. "\n" .. Pace .. "\nSplit time " .. duration(Total - Run.LastSplit))
            if Run.Tracking then
                table.insert(Lines, Header)
                table.insert(Lines, Progress)
                Fraction = math.min(1, Run.Count / Goal)
            end
        end
        if Performance then
            local P = Performance
            local Memory = P.Memory and string.format("%.0f MB", P.Memory) or "Memory N/A"
            local Line = (P.FPS or "--") .. " FPS  |  " .. Memory
            local Detail = P.Peak and string.format("Peak %.0f MB", P.Peak) or ""
            if P.Memory then Detail ..= string.format("  |  %+.0f MB", P.Memory - P.Baseline) end
            Metrics:SetText(Line .. "\n" .. Detail)
            table.insert(Lines, Line)
        end
        drawHUD(Lines, Fraction)
    end

    -- A single change may span several rooms. Keep it as one measured split.
    local function observe(Now)
        local Room = tonumber(Player:GetAttribute("CurrentRoom"))
        if Room and (Room < 0 or Room % 1 ~= 0) then Room = nil end
        local Alive = Player:GetAttribute("Alive")
        if Alive ~= true then
            pause(Run, Now)
            Run.Spectated = if Alive == false then Room else nil
            return
        end
        -- Resume an existing clock on revive even if the last spectator room
        -- is still visible. A new run needs a personal room as its baseline.
        if not Room or Room == Run.Spectated then
            if Run.High then Run.Since = Run.Since or Now end
            return
        end
        Run.Spectated = nil
        Run.Since = Run.Since or Now
        Run.Current = Room
        Run.High = Run.High or Room
        if Room <= Run.High then return end

        local Previous, Advance = Run.Count, Room - Run.High
        local Total = elapsed(Run, Now)
        local Split = Total - Run.LastSplit
        if Advance == 1 and Split > 0 then Run.Best = math.min(Run.Best or Split, Split) end
        table.insert(Run.History, 1, string.format("%s > %s   %.1fs", roomName(Run.High), roomName(Room), Split))
        if #Run.History > 5 then table.remove(Run.History) end
        Run.Count, Run.High, Run.LastSplit = Previous + Advance, Room, Total
        local Best = Run.Best and string.format("Best single room %.1fs", Run.Best) or "Best single room --"
        History:SetText(Best .. "\n" .. table.concat(Run.History, "\n"))
        local Goal, Every = Options.RunGoal.Value, tonumber(Options.RunSplitAlerts.Value)
        if Toggles.RunGoalAlert.Value and Previous < Goal and Run.Count >= Goal then
            Library:Notify(string.format("Goal reached! +%d rooms in %s", Run.Count, duration(Total)), 4)
        elseif Every and Every > 0 and Previous // Every < Run.Count // Every then
            Library:Notify(string.format("Room %s | +%d in %s", roomName(Room), Run.Count, duration(Total)), 4)
        end
    end

    local function startRun(Now)
        disconnectRooms()
        local Current = { Tracking = true, Seconds = 0, Count = 0, LastSplit = 0, History = {} }
        Run = Current
        History:SetText("No splits yet.")
        local function changed()
            if Run ~= Current or not Current.Tracking or not active() then return end
            local At = Clock()
            observe(At)
            render(At)
        end
        for _, Attribute in ipairs({ "CurrentRoom", "Alive" }) do
            table.insert(RoomConnections, Player:GetAttributeChangedSignal(Attribute):Connect(changed))
        end
        observe(Now)
    end

    local function sampleMemory(Now)
        local P = Performance
        P.NextSample = Now + 5
        local Ok, Reading = pcall(Context.ReadMemory)
        if not Ok or type(Reading) ~= "number" or not (Reading > 0 and Reading < math.huge) then
            P.Memory = nil
            return
        end
        P.Memory, P.Baseline, P.Peak = Reading, P.Baseline or Reading, math.max(P.Peak or 0, Reading)
        local Limit = Options.RunMemoryLimit.Value * 1024
        -- Reloading a profile can send the slider's current value again.
        if Limit == 0 or Reading <= Limit - 256 then
            P.WarnedLimit = nil
        elseif Reading >= Limit and P.WarnedLimit ~= Limit then
            P.WarnedLimit = Limit
            Library:Notify(string.format("Roblox memory reached %.0f MB (limit %d MB)", Reading, Limit), 5)
        end
    end

    local NextRefresh = 0
    local function onFrame()
        if Performance then Performance.Frames += 1 end
        local Now = Clock()
        if Now < NextRefresh or not active() then return end
        NextRefresh = Now + 1
        local P = Performance
        if P then
            local Window = Now - P.WindowStart
            if Window >= 1 then
                P.FPS = math.floor(P.Frames / Window + 0.5)
                P.Frames, P.WindowStart = 0, Now
            end
            if Now >= P.NextSample then sampleMemory(Now) end
        end
        render(Now)
    end

    local function sync()
        if not active() then return end
        local Now = Clock()
        if Toggles.RunTracking.Value then
            if not Run or not Run.Tracking then startRun(Now) end
        elseif Run and Run.Tracking then
            Run.Tracking, Run.FinalGoal = false, Options.RunGoal.Value
            pause(Run, Now)
            disconnectRooms()
        end
        if Toggles.RunPerformance.Value then
            if not Performance then
                Performance = { WindowStart = Now, Frames = 0 }
                sampleMemory(Now)
            end
        elseif Performance then
            Performance = nil
            Metrics:SetText("Monitor off.")
        end
        if (Run and Run.Tracking) or Performance then
            if not FrameConnection then
                NextRefresh = Now + 1
                FrameConnection = Context.Frame:Connect(onFrame)
            end
        elseif FrameConnection then
            FrameConnection:Disconnect()
            FrameConnection = nil
        end
        render(Now)
    end

    Timer:AddButton("Restart at current room", function()
        if not active() then return end
        if not Toggles.RunTracking.Value then Toggles.RunTracking:SetValue(true); return end
        local Now = Clock()
        startRun(Now)
        render(Now)
    end)
    for _, Control in ipairs({ Toggles.RunTracking, Toggles.RunPerformance, Toggles.RunHUD,
        Options.RunHUDPosition, Options.RunGoal }) do
        Control:OnChanged(sync)
    end
    sync()
    return Controller
end
