-- Luau | InfiniteItems.luau | Abysall DOORS | ordered drop/use/recovery lifecycle.
-- Native fireproximityprompt is supplied by the loader; it may yield or throw.
return function(Context)
    local Controller = { Active = nil, Replaying = nil, Destroyed = false }
    local Clock = Context.Clock or os.clock
    local Tasks = Context.Task or task
    local Stepping = false

    local function position(Object)
        if Object:IsA("BasePart") then return Object.Position end
        -- Use replicated physical geometry; an empty Model/Tool pivot alone
        -- does not confirm the dropped item's location.
        local Part = Object:IsA("Model") and Object.PrimaryPart or nil
        if not Part then
            local Handle = Object:FindFirstChild("Handle")
            Part = Handle and Handle:IsA("BasePart") and Handle or Object:FindFirstChildWhichIsA("BasePart", true)
        end
        return Part and Part.Position
    end

    local function sameID(Left, Right)
        return Left ~= nil and Right ~= nil and tostring(Left) == tostring(Right)
    end

    local function namedItem(State, Object)
        local function matches(Item)
            return Item.Name == State.Name and (Item:IsA("Tool") or Item:IsA("Model") or Item:IsA("BasePart"))
        end
        if matches(Object) then return Object end
        local Match
        for _, Item in ipairs(Object:GetDescendants()) do
            if matches(Item) then
                if not Match or Match:IsDescendantOf(Item) then
                    Match = Item
                elseif not Item:IsDescendantOf(Match) then
                    return nil, "multiple items in drop container"
                end
            end
        end
        return Match, "item name did not match"
    end

    local function dropDetails(State, Object, AllowDisabled)
        if Object.Parent ~= State.Drops or State.Existing[Object] then return nil, "drop left its folder" end
        local Item, Reason = namedItem(State, Object)
        if not Item then return nil, Reason end
        local Position = position(Item)
        if not Position then return nil, "waiting for a physical part" end
        if (Position - State.Root.Position).Magnitude > 30 then return nil, "drop is out of reach" end
        local Prompt = Item:FindFirstChild("ModulePrompt", true)
        if not Prompt and Item ~= Object then
            local Ancestor = Item.Parent
            while Ancestor and not Prompt do
                -- A wrapper can own a direct prompt. An unrelated sibling item's
                -- descendant prompt must never be borrowed for this item.
                Prompt = Ancestor:FindFirstChild("ModulePrompt")
                if Ancestor == Object then break end
                Ancestor = Ancestor.Parent
            end
        end
        if not Prompt or not Prompt:IsA("ProximityPrompt") then return nil, "waiting for the pickup prompt" end

        -- The world representation need not copy the inventory Tool's ID onto
        -- its outer Model/Folder. Read the named item and pickup/handle chain.
        local ExactID, ConflictingID = false, false
        local Checked = {}
        local function inspectID(Node)
            if not Node or Checked[Node] then return end
            Checked[Node] = true
            local ID = Node:GetAttribute("ID")
            if State.ID ~= nil and ID ~= nil then
                if sameID(State.ID, ID) then ExactID = true else ConflictingID = true end
            end
        end
        inspectID(Item)
        local Node = Prompt
        while Node and Node ~= State.Drops do
            inspectID(Node)
            if Node == Object then break end
            Node = Node.Parent
        end
        local Handle = Item:FindFirstChild("Handle") or Item:FindFirstChildWhichIsA("BasePart", true)
        inspectID(Handle)
        inspectID(Object)
        local SameInstance = Item == State.Tool or State.Tool:IsDescendantOf(Item)
        if not SameInstance and ConflictingID then
            return nil, "drop ID conflicts with the requested item"
        end
        if not AllowDisabled and not Prompt.Enabled then return nil, "pickup prompt is disabled" end
        return { Item = Item, Prompt = Prompt, Rank = SameInstance and 3 or (ExactID and 2 or 1) }
    end

    local function stillOwned(State)
        local Backpack = Context.Player:FindFirstChildOfClass("Backpack")
        return State.Tool:IsDescendantOf(State.Character) or (Backpack and State.Tool:IsDescendantOf(Backpack))
    end

    local function matchingDrop(State)
        local Candidate, Details, Count, Rank = nil, nil, 0, 0
        local Reasons, Observed = {}, 0
        for Object in pairs(State.Candidates) do
            Observed += 1
            -- The controller disables its selected pickup until the lock resolves.
            local Match, Reason = dropDetails(State, Object, Object == State.Drop)
            if Match and Match.Rank > Rank then
                Candidate, Details, Count, Rank = Object, Match, 1, Match.Rank
            elseif Match and Match.Rank == Rank then
                Count += 1
            elseif Reason then
                Reasons[Reason] = true
            end
        end
        return Candidate, Details, Count, Reasons, Observed
    end

    local function current(State)
        local Humanoid = State.Character:FindFirstChildOfClass("Humanoid")
        return not Controller.Destroyed and Context.IsCurrent()
            and Context.Player.Character == State.Character and State.Character.Parent ~= nil
            and State.Root.Parent == State.Character
            and (not Humanoid or Humanoid.Health > 0)
    end

    local function recovered(State)
        local Backpack = Context.Player:FindFirstChildOfClass("Backpack")
        for _, Container in ipairs({ State.Character, Backpack }) do
            for _, Tool in ipairs(Container:GetChildren()) do
                if Tool:IsA("Tool") and Tool.Name == State.Name
                    and not State.Inventory[Tool]
                    and (Tool == State.Tool or State.ID == nil or Tool:GetAttribute("ID") == nil
                        or sameID(Tool:GetAttribute("ID"), State.ID)) then
                    return true
                end
            end
        end
        return false
    end

    local function resolved(State)
        if not State.Prompt:IsDescendantOf(Context.Workspace) then return true end
        for _, Snapshot in ipairs(State.Locks) do
            local Object = Snapshot.Object
            if Snapshot.Locked == true and Object:GetAttribute("Locked") == false then return true end
            if Snapshot.Opened ~= true and Object:GetAttribute("Opened") == true then return true end
        end
        return false
    end

    local function restoreWorkerPrompt(State)
        local Prompt, Duration = State.WorkerPrompt, State.WorkerHold
        State.WorkerPrompt, State.WorkerHold = nil, nil
        if Prompt then
            pcall(function()
                Prompt.HoldDuration = Duration
                if Context.RestorePrompt then Context.RestorePrompt(Prompt) end
            end)
        end
    end

    local function stopWorker(State)
        local Worker = State.Worker
        State.Worker = nil
        if Worker and Worker ~= coroutine.running() then pcall(Tasks.cancel, Worker) end
        restoreWorkerPrompt(State)
    end

    local function finish(State, Message)
        if Controller.Active ~= State then return end
        Controller.Active, Controller.Replaying = nil, nil
        stopWorker(State)
        if State.Connection then State.Connection:Disconnect() end
        if State.RestoreEnabled then
            pcall(function() State.Prompt.Enabled = State.Enabled end)
        end
        if State.Pickup then
            pcall(function() State.Pickup.Enabled = State.PickupEnabled end)
        end
        if Context.Changed then pcall(Context.Changed) end
        if Message and current(State) then Context.Notify(Message) end
    end

    local function dispatch(State, Prompt, Completed)
        -- Native prompt functions can yield indefinitely. Keep the heartbeat and
        -- cancellation path live, and cancel the worker before any later pickup.
        State.WorkerPrompt, State.WorkerHold = Prompt, Prompt.HoldDuration
        State.Worker = Tasks.defer(function()
            if Controller.Active ~= State or not current(State) then return end
            if Clock() >= State.Deadline then Controller:Step(); return end
            if Prompt == State.Prompt then
                if State.Cancelling or not Context.Enabled() then Controller:Cancel(true); return end
                -- Replication or a manual pickup may change ownership between
                -- scheduling this worker and actually entering the native call.
                if recovered(State) then
                    finish(State, "Infinite Items: item returned before lock dispatch; interaction cancelled.")
                    return
                end
                local Candidate, Details, Count = matchingDrop(State)
                if stillOwned(State) then
                    finish(State, "Infinite Items: item returned before lock dispatch; interaction cancelled.")
                    return
                end
                if Details and (Count ~= 1 or Candidate ~= State.Drop) then
                    finish(State, "Infinite Items: matching drops changed before lock dispatch; interaction cancelled.")
                    return
                end
                if not Details or Details.Item ~= State.DropItem or Details.Prompt ~= State.Pickup
                    or not State.Prompt:IsDescendantOf(Context.Workspace) then
                    State.Worker = nil
                    restoreWorkerPrompt(State)
                    State.Phase, State.Deadline = "recovering", Clock() + 3
                    State.Warning = "Infinite Items: drop or lock disappeared before dispatch; recovery only."
                    Controller:Step()
                    return
                end
            elseif not Prompt.Parent or not State.Drop or State.Drop.Parent ~= State.Drops
                or not Prompt:IsDescendantOf(State.Drop) then
                State.Worker = nil
                restoreWorkerPrompt(State)
                State.RecoveryFailed = true
                Controller:Step()
                return
            end
            Controller.Replaying = Prompt
            local Ok = pcall(Context.FirePrompt, Prompt)
            if Controller.Active ~= State then return end
            State.Worker, Controller.Replaying = nil, nil
            restoreWorkerPrompt(State)
            Completed(Ok)
            Controller:Step()
        end)
    end

    local function pickup(State)
        if State.PickupSent or not State.Pickup or not State.Pickup.Parent or not current(State) then return end
        State.PickupSent = true
        State.Pickup.Enabled = State.PickupEnabled
        -- Never replay the lock after this call: a one-use tool is back in inventory.
        dispatch(State, State.Pickup, function(Ok)
            if not Ok then State.RecoveryFailed = true end
        end)
    end

    function Controller:Cancel(Recover)
        local State = self.Active
        if not State then return end
        if Recover and State.Cancelling and current(State) then return end
        if Recover and State.Phase == "recovering" and current(State) then
            State.Cancelling = true
            return -- Keep an already pending recovery alive when settings change twice.
        end
        stopWorker(State)
        self.Replaying = nil
        pcall(function() State.Prompt:InputHoldEnd() end)
        if Recover and current(State) then
            State.Cancelling = true
            if State.Pickup then
                State.Phase, State.Deadline = "recovering", Clock() + 3
                pickup(State)
            end
            -- A drop may already be accepted but not yet replicated. Keep its
            -- listener/deadline; when it appears, recover it without using the lock.
        else
            finish(State)
        end
    end

    function Controller:IsBusy()
        return self.Active ~= nil
    end

    function Controller:IsReplaying(Prompt)
        return self.Replaying == Prompt
    end

    function Controller:Begin(Tool, Prompt)
        if self.Destroyed or not Context.IsCurrent() or not Context.Enabled() then return false end
        if self.Active then return true end
        local Character = Context.Player.Character
        local Root = Character and Character:FindFirstChild("HumanoidRootPart")
        local Drops = Context.Workspace:FindFirstChild("Drops")
        local Remote = Context.GetDropRemote()
        if not Character or not Root or not Root:IsA("BasePart") or Tool.Parent ~= Character
            or not Prompt.Parent or not Prompt.Enabled or not Drops or not Remote then
            Context.Notify("Infinite Items: drop/use preparation unavailable; interaction was not sent.")
            return false
        end
        local State = {
            Character = Character, Root = Root, Tool = Tool, Prompt = Prompt, Drops = Drops,
            Name = Tool.Name, ID = Tool:GetAttribute("ID"), Enabled = Prompt.Enabled, RestoreEnabled = true,
            Phase = "dropping", Deadline = Clock() + 3, Inventory = {}, Existing = {}, Candidates = {}, Locks = {},
        }
        -- Only the requested tool may count as returned; existing identical tools do not.
        local Backpack = Context.Player:FindFirstChildOfClass("Backpack")
        for _, Container in ipairs({ Character, Backpack }) do
            for _, Existing in ipairs(Container:GetChildren()) do
                if Existing ~= Tool then State.Inventory[Existing] = true end
            end
        end
        for _, Existing in ipairs(Drops:GetChildren()) do State.Existing[Existing] = true end
        local Ancestor = Prompt.Parent
        for _ = 1, 4 do
            if not Ancestor or Ancestor == Context.Workspace then break end
            table.insert(State.Locks, { Object = Ancestor, Locked = Ancestor:GetAttribute("Locked"), Opened = Ancestor:GetAttribute("Opened") })
            Ancestor = Ancestor.Parent
        end
        self.Active = State
        if Context.Changed then pcall(Context.Changed) end
        local Ok = pcall(function()
            Prompt:InputHoldEnd()
            Prompt.Enabled = false
            -- Subscribe BEFORE requesting the drop. A fast server must not beat the listener.
            State.Connection = Drops.ChildAdded:Connect(function(Object)
                -- Name, ID, Handle and ModulePrompt can replicate after the root.
                -- Keep new roots even when their first visible name is a wrapper.
                if not State.Existing[Object] then
                    State.Candidates[Object] = true
                    self:Step()
                end
            end)
            Remote:FireServer(Tool)
        end)
        if not Ok then
            finish(State, "Infinite Items: drop failed; the lock was not replayed.")
            return false
        end
        self:Step()
        return true
    end

    function Controller:Step()
        if Stepping then return end
        local State = self.Active
        if not State then return end
        if not current(State) then self:Cancel(false); return end
        if not Context.Enabled() and not State.Cancelling then self:Cancel(true); return end
        Stepping = true
        local Ok, Err = pcall(function()
            if State.Phase == "dropping" then
                local Candidate, Details, Count, Reasons, Observed = matchingDrop(State)
                -- ChildAdded can precede the model's parts, pickup prompt and tool removal.
                -- Revisit candidates on Heartbeat instead of assuming a fixed replication delay.
                local StillOwned = stillOwned(State)
                if Count == 1 and not StillOwned then
                    local Pickup = Details.Prompt
                    State.Drop, State.DropItem, State.Pickup = Candidate, Details.Item, Pickup
                    State.PickupEnabled = Pickup.Enabled
                    Pickup.Enabled = false
                    if State.Cancelling or not State.Prompt:IsDescendantOf(Context.Workspace) then
                        State.Phase, State.Deadline = "recovering", Clock() + 3
                        pickup(State)
                        return
                    end
                    State.Phase, State.Deadline = "using", Clock() + 3
                    State.Prompt.Enabled = State.Enabled
                    State.RestoreEnabled = false
                    dispatch(State, State.Prompt, function(Fired)
                        if not Fired then
                            State.Warning = "Infinite Items: lock interaction failed; recovering the dropped item."
                            State.Phase, State.Deadline = "recovering", Clock() + 3
                        end
                    end)
                elseif Clock() >= State.Deadline then
                    local Reason
                    if StillOwned then
                        Reason = "item is still in inventory; drop was not accepted"
                    elseif Count > 1 then
                        Reason = "multiple matching new drops"
                    elseif Observed == 0 then
                        Reason = "no new drop replicated"
                    else
                        local List = {}
                        for Text in pairs(Reasons) do table.insert(List, Text) end
                        table.sort(List)
                        Reason = table.concat(List, "; ")
                    end
                    finish(State, "Infinite Items: drop not confirmed (" .. Reason .. "); lock interaction cancelled.")
                    return
                end
            end
            if self.Active ~= State then return end
            if State.Phase == "using" then
                if recovered(State) then
                    pcall(function() State.Prompt:InputHoldEnd() end)
                    finish(State, "Infinite Items: item was picked up before lock confirmation; sequence stopped.")
                    return
                end
                if resolved(State) then
                    stopWorker(State)
                    self.Replaying = nil
                    State.Phase, State.Deadline = "recovering", Clock() + 3
                elseif Clock() >= State.Deadline then
                    stopWorker(State)
                    self.Replaying = nil
                    pcall(function() State.Prompt:InputHoldEnd() end)
                    State.Warning = "Infinite Items: server did not confirm the lock; recovering the item without retrying."
                    State.Phase, State.Deadline = "recovering", Clock() + 3
                end
            end
            if self.Active ~= State then return end
            if State.Phase == "recovering" then
                pickup(State)
                if self.Active ~= State then return end
                if recovered(State) then
                    finish(State, State.Warning)
                elseif State.RecoveryFailed or Clock() >= State.Deadline then
                    finish(State, "Infinite Items: pickup was not confirmed. Check the dropped item; the lock was not retried.")
                end
            end
        end)
        Stepping = false
        if not Ok then
            self:Cancel(true)
            if not self.Destroyed and Context.IsCurrent() then
                Context.Notify("Infinite Items stopped: " .. tostring(Err):sub(1, 100))
            end
        end
    end

    Controller.Connection = Context.RunService.Heartbeat:Connect(function()
        if not Context.IsCurrent() then Controller:Destroy(); return end
        Controller:Step()
    end)
    function Controller:Destroy()
        if self.Destroyed then return end
        self.Destroyed = true
        self:Cancel(false)
        self.Connection:Disconnect()
    end
    return Controller
end
