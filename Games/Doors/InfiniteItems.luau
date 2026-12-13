-- Luau | InfiniteItems.luau | Abysall DOORS | equipped use, drop and recovery.
-- Native fireproximityprompt is supplied by the loader; it may yield or throw.
return function(Context)
    local Controller = { Active = nil, Replaying = nil, Destroyed = false, History = {} }
    local Clock = Context.Clock or os.clock
    local Tasks = Context.Task or task
    local Stepping = false

    local function ownsPrompts()
        if Context.CanRecover then return Context.CanRecover() end
        return Context.IsCurrent()
    end

    local function mark(State, Event)
        if State.TraceEvents[Event] then return end
        State.TraceEvents[Event] = true
        if #State.Trace < 16 then
            table.insert(State.Trace, { Event = Event, Milliseconds = math.max(0, math.floor((Clock() - State.StartedAt) * 1000 + 0.5)) })
        end
    end

    local function itemOwns(Item, Object)
        while Object and Object ~= Item do
            if Object:IsA("Tool") then return false end
            Object = Object.Parent
        end
        return Object == Item
    end

    local function position(Object)
        if Object:IsA("BasePart") then return Object.Position, Object end
        -- Use replicated physical geometry; an empty Model/Tool pivot alone
        -- does not confirm the dropped item's location.
        local Part = Object:IsA("Model") and Object.PrimaryPart or nil
        if not Part or not itemOwns(Object, Part) then
            local Handle = Object:FindFirstChild("Handle")
            Part = Handle and Handle:IsA("BasePart") and Handle or nil
            if not Part then
                for _, Descendant in ipairs(Object:GetDescendants()) do
                    if Descendant:IsA("BasePart") and itemOwns(Object, Descendant) then
                        Part = Descendant
                        break
                    end
                end
            end
        end
        return Part and Part.Position, Part
    end

    local function sameID(Left, Right)
        return Left ~= nil and Right ~= nil and tostring(Left) == tostring(Right)
    end

    local function namedItem(State, Object)
        local function matches(Item)
            return Item.Name == State.Name and (Item:IsA("Tool") or Item:IsA("Model") or Item:IsA("BasePart"))
        end
        local Match = matches(Object) and Object or nil
        for _, Item in ipairs(Object:GetDescendants()) do
            if matches(Item) then
                if not Match then
                    Match = Item
                elseif Match:IsDescendantOf(Item) then
                    if not Match:IsA("Tool") then Match = Item end
                elseif Item:IsDescendantOf(Match) then
                    -- A same-name Model can wrap the actual dropped Tool.
                    -- Keep that Tool's geometry, prompt and identity together.
                    if Item:IsA("Tool") then Match = Item end
                else
                    return nil, "multiple items in drop container"
                end
            end
        end
        return Match, "item name did not match"
    end

    local function pickupPrompt(Item)
        local Prompt
        for _, Candidate in ipairs(Item:GetDescendants()) do
            if Candidate.Name == "ModulePrompt" and Candidate:IsA("ProximityPrompt") and itemOwns(Item, Candidate) then
                if Prompt then return nil, "multiple pickup prompts on the item" end
                Prompt = Candidate
            end
        end
        return Prompt
    end

    local function dropDetails(State, Object, AllowDisabled)
        if Object.Parent ~= State.Drops or State.Existing[Object] then return nil, "drop left its folder" end
        local Item, Reason = namedItem(State, Object)
        if not Item then return nil, Reason end
        local Position, Part = position(Item)
        if not Position then return nil, "waiting for a physical part" end
        if (Position - State.Root.Position).Magnitude > 30 then return nil, "drop is out of reach" end
        local Prompt, PromptReason = pickupPrompt(Item)
        if PromptReason then return nil, PromptReason end
        if not Prompt and Item ~= Object then
            local Ancestor = Item.Parent
            while Ancestor and not Prompt do
                -- A wrapper can own a direct prompt. An unrelated sibling item's
                -- descendant prompt must never be borrowed for this item.
                if Ancestor:IsA("Tool") then break end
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
        for _, Start in ipairs({ Item, Prompt }) do
            local Node = Start
            while Node and Node ~= State.Drops do
                inspectID(Node)
                if Node == Object then break end
                Node = Node.Parent
            end
        end
        inspectID(Part)
        inspectID(Item:FindFirstChild("Handle"))
        local SameInstance = Item == State.Tool
        if ConflictingID then
            return nil, "drop ID conflicts with the requested item"
        end
        if State.Drops ~= State.RequestDrops and not SameInstance and not ExactID then
            return nil, "Drops folder changed; drop identity was not confirmed"
        end
        if not AllowDisabled and not Prompt.Enabled then return nil, "pickup prompt is disabled" end
        return { Item = Item, Prompt = Prompt, Rank = SameInstance and 3 or (ExactID and 2 or 1) }
    end

    local function stillOwned(State)
        local Backpack = Context.Player:FindFirstChildOfClass("Backpack")
        return State.Tool:IsDescendantOf(State.Character) or (Backpack and State.Tool:IsDescendantOf(Backpack))
    end

    local function watchDrops(State, Folder)
        if State.Connection then State.Connection:Disconnect(); State.Connection = nil end
        State.Drops = Folder
        if not Folder then return end
        State.Connection = Folder.ChildAdded:Connect(function(Object)
            if Controller.Active ~= State or State.Drops ~= Folder
                or Context.Workspace:FindFirstChild("Drops") ~= Folder then return end
            if not State.Existing[Object] then State.Candidates[Object] = true end
            Controller:Step()
        end)
    end

    local function reconcileDrops(State)
        local Folder = Context.Workspace:FindFirstChild("Drops")
        if Folder ~= State.Drops then
            State.FolderChanges += 1
            watchDrops(State, Folder)
        end
        -- Signals are an early notification. Polling also discovers replicated
        -- roots whose event was missed, and releases departed candidate references.
        for Object in pairs(State.Candidates) do
            if not Folder or Object.Parent ~= Folder then State.Candidates[Object] = nil end
        end
        if Folder then
            for _, Object in ipairs(Folder:GetChildren()) do
                if not State.Existing[Object] then State.Candidates[Object] = true end
            end
        end
    end

    local function matchingDrop(State)
        reconcileDrops(State)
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

    local function selectDrop(State, Candidate, Details)
        if State.Pickup and ownsPrompts() then
            pcall(function() State.Pickup.Enabled = State.PickupEnabled end)
        end
        State.Drop, State.DropItem, State.Pickup = Candidate, Details.Item, Details.Prompt
        State.SelectedDrops = State.Drops
        State.PickupEnabled = Details.Prompt.Enabled
        Details.Prompt.Enabled = false
    end

    local function matchesSelection(State)
        local Candidate, Details, Count = matchingDrop(State)
        if Count == 1 and Candidate == State.Drop and Details.Item == State.DropItem
            and Details.Prompt == State.Pickup then
            State.SelectedDrops = State.Drops
            return true
        end
        -- Before native pickup starts, a replaced folder can supply a fresh
        -- representation with strong identity. Same-folder substitutions fail.
        if Count == 1 and State.Drops ~= State.SelectedDrops and Details.Rank >= 2 then
            selectDrop(State, Candidate, Details)
            return true
        end
        return false
    end

    local function current(State)
        local Humanoid = State.Character:FindFirstChildOfClass("Humanoid")
        local Owned = Context.IsCurrent()
        if Controller.Closing and Context.CanRecover then Owned = Context.CanRecover() end
        return not Controller.Destroyed and Owned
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
                    return Tool
                end
            end
        end
        return nil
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
        if Prompt and ownsPrompts() then
            pcall(function()
                Prompt.HoldDuration = Duration
                if Context.RestorePrompt then Context.RestorePrompt(Prompt) end
            end)
        end
    end

    local finish
    local function stopDropWorker(State)
        local Worker = State.DropWorker
        State.DropToken = nil
        if not Worker then return true end
        if Worker == coroutine.running() then
            if State.StoppingDrop ~= Worker then
                State.StoppingDrop = Worker
                Tasks.defer(function()
                    if State.DropWorker ~= Worker or State.StoppingDrop ~= Worker then return end
                    pcall(Tasks.cancel, Worker)
                    State.DropWorker, State.StoppingDrop = nil, nil
                    if Controller.Active == State then
                        if State.FinishRequested then finish(State, State.FinishMessage)
                        else Controller:Step() end
                    end
                end)
            end
            return false
        end
        pcall(Tasks.cancel, Worker)
        State.DropWorker, State.StoppingDrop = nil, nil
        return true
    end

    local function clearWorker(State, Worker)
        local Prompt = State.WorkerPrompt
        State.Worker, State.WorkerToken, State.StoppingWorker = nil, nil, nil
        if Worker and Prompt and ownsPrompts() then
            -- End a cancelled native hold while disabled so releasing it cannot
            -- start another interaction against the recovered item.
            pcall(function()
                local Enabled = Prompt.Enabled
                Prompt.Enabled = false
                Prompt:InputHoldEnd()
                Prompt.Enabled = Enabled
            end)
        end
        restoreWorkerPrompt(State)
    end

    local function stopWorker(State)
        State.PendingNativeHold = nil
        local Worker = State.Worker
        if Worker and Worker == coroutine.running() then
            -- A synchronous Triggered/drop callback can cancel its own use
            -- worker. Keep ownership until a separate task can actually stop it;
            -- clearing the slot here would let pickup run while native use lives.
            State.WorkerToken = nil
            if State.StoppingWorker ~= Worker then
                State.StoppingWorker = Worker
                Tasks.defer(function()
                    if State.Worker ~= Worker or State.StoppingWorker ~= Worker then return end
                    pcall(Tasks.cancel, Worker)
                    clearWorker(State, Worker)
                    if Controller.Active == State then
                        if State.FinishRequested then finish(State, State.FinishMessage)
                        else Controller:Step() end
                    end
                end)
            end
            return false
        end
        if Worker then pcall(Tasks.cancel, Worker) end
        clearWorker(State, Worker)
        return true
    end

    finish = function(State, Message)
        if Controller.Active ~= State then return end
        State.Cancelled = true
        State.PendingNativeHold = nil
        State.FinishRequested, State.FinishMessage = true, Message
        if not stopWorker(State) then return end
        if not stopDropWorker(State) then return end
        Controller.Active, Controller.Replaying = nil, nil
        if State.Connection then State.Connection:Disconnect() end
        if State.UseConnection then State.UseConnection:Disconnect() end
        if State.Pickup and ownsPrompts() then
            pcall(function() State.Pickup.Enabled = State.PickupEnabled end)
        end
        local Returned = recovered(State)
        if not Message and State.UseRequested and not Returned then
            Message = "Infinite Items: item was not retained after use; preservation was not confirmed."
        end
        local DurabilityConfirmed = type(State.Durability) ~= "number"
        if Returned and type(State.Durability) == "number" then
            local Remaining = Returned:GetAttribute("Durability")
            DurabilityConfirmed = type(Remaining) == "number" and Remaining == State.Durability
            local DurabilityMessage
            if type(Remaining) ~= "number" then
                DurabilityMessage = "returned item durability was not confirmed; preservation was not confirmed."
            elseif not DurabilityConfirmed then
                DurabilityMessage = "item durability changed during use; preservation was not confirmed."
            end
            if DurabilityMessage then
                Message = Message and (Message .. " " .. DurabilityMessage) or ("Infinite Items: " .. DurabilityMessage)
            end
        end
        local UnlockObserved = resolved(State)
        if UnlockObserved then mark(State, "unlock-observed") end
        mark(State, "finished")
        local Complete = State.UseRequested == true and State.UseTriggered == true and State.UseCompleted == true
            and State.UseSucceeded == true and (not Context.RequireServiceTrigger or State.ServiceTriggered == true)
            and State.DropRequested == true and State.DropCallAttempted == true and State.Drop ~= nil
            and State.PickupCallAttempted == true and State.PickupCompleted == true and not State.RecoveryFailed
        if not Message and State.UseRequested and not Complete then
            Message = "Infinite Items: use, drop and pickup were not fully confirmed; preservation was not confirmed."
        end
        local Preserved = Complete and UnlockObserved and Returned ~= nil and DurabilityConfirmed and Message == nil
        local Location = "missing"
        if State.Tool.Parent == State.Character then Location = "equipped"
        elseif stillOwned(State) then Location = "inventory"
        elseif State.Tool:IsDescendantOf(Context.Workspace) then Location = "world" end
        local Result = {
            Item = State.Name, UseTriggered = State.UseTriggered == true,
            UseCompleted = State.UseCompleted == true,
            ServiceTriggered = State.ServiceTriggered == true,
            DropRequested = State.DropRequested == true, DropObserved = State.Drop ~= nil,
            DropCallAttempted = State.DropCallAttempted == true, DropStage = State.DropStage,
            PickupCallAttempted = State.PickupCallAttempted == true, PickupCompleted = State.PickupCompleted == true,
            DropsFolderChanges = State.FolderChanges,
            UnlockObserved = UnlockObserved, ItemRecovered = Returned ~= nil, Message = Message,
            PreservationObserved = Preserved,
            Outcome = Preserved and "preserved" or (UnlockObserved and not Returned and "unlock-without-recovery" or "unconfirmed"),
            Prompt = State.PromptName, HoldSeconds = State.HoldSeconds, ToolLocation = Location,
            DropError = State.DropError, NativeReturned = State.UseCompleted == true, Trace = State.Trace,
        }
        Controller.LastResult = Result
        table.insert(Controller.History, Result)
        if #Controller.History > 8 then table.remove(Controller.History, 1) end
        if Context.ReportResult then pcall(Context.ReportResult, Result) end
        if Context.Changed and not Controller.Closing and ownsPrompts() then pcall(Context.Changed) end
        if Message and current(State) then Context.Notify(Message) end
        if Controller.Closing then
            Controller.Destroyed = true
            Controller.Connection:Disconnect()
        end
    end

    local function dispatch(State, Prompt, Completed)
        -- Native prompt functions can yield indefinitely. Keep the heartbeat and
        -- cancellation path live, and cancel the worker before any later pickup.
        local Token = {}
        State.WorkerToken = Token
        State.WorkerPrompt, State.WorkerHold = Prompt, Prompt.HoldDuration
        State.Worker = Tasks.defer(function()
            if Controller.Active ~= State or State.WorkerToken ~= Token then return end
            if not current(State) then Controller:Cancel(false); return end
            if Clock() >= State.Deadline then Controller:Step(); return end
            if Prompt == State.Prompt then
                if State.Cancelling or not Context.Enabled() then Controller:Cancel(true); return end
                -- Game callbacks can require the equipped Tool. Start use before
                -- dropping, never replay it after recovery.
                if State.Tool.Parent ~= State.Character or not Prompt:IsDescendantOf(Context.Workspace)
                    or not Prompt.Enabled then
                    finish(State, "Infinite Items: equipped item or lock changed before use; interaction cancelled.")
                    return
                end
                if State.Tool:GetAttribute("CannotDrop") == true then
                    finish(State, "Infinite Items: item cannot be dropped; interaction cancelled before use.")
                    return
                end
                if not Context.Workspace:FindFirstChild("Drops") then
                    finish(State, "Infinite Items: drop folder unavailable; interaction cancelled before use.")
                    return
                end
                State.UseRequested = true
                mark(State, "use-sent")
            else
                if recovered(State) then
                    finish(State, State.Warning)
                    return
                end
                local Matches = matchesSelection(State)
                if not Matches or Prompt ~= State.Pickup or not Prompt:IsDescendantOf(State.Drop) then
                    State.Worker, State.WorkerToken = nil, nil
                    restoreWorkerPrompt(State)
                    if Matches or not State.Drops or State.Drops ~= State.SelectedDrops then
                        -- This worker never entered the native call. Allow the
                        -- current folder/prompt to become ready before the same deadline.
                        State.PickupSent = false
                    else
                        State.RecoveryFailed = true
                    end
                    Controller:Step()
                    return
                end
            end
            Controller.Replaying = Prompt
            if Prompt == State.Prompt then State.PendingNativeHold = Prompt end
            if Prompt ~= State.Prompt then
                State.PickupCallAttempted = true
                mark(State, "pickup-sent")
            end
            local Result = table.pack(pcall(Context.FirePrompt, Prompt))
            if Controller.Active ~= State or State.WorkerToken ~= Token then return end
            State.Worker, State.WorkerToken, Controller.Replaying = nil, nil, nil
            restoreWorkerPrompt(State)
            Completed(Result[1] and Result[2] ~= false)
            Controller:Step()
        end)
    end

    local function pickup(State)
        if State.PickupSent or State.Worker or State.DropWorker or not State.Pickup
            or not current(State) then return end
        if not matchesSelection(State) then
            if State.Drops and State.Drops == State.SelectedDrops then State.RecoveryFailed = true end
            return
        end
        State.PickupSent = true
        State.Pickup.Enabled = State.PickupEnabled
        -- There is exactly one use attempt, before the drop. Recovery cannot
        -- queue another use against the returned one-use item.
        dispatch(State, State.Pickup, function(Ok)
            State.PickupCompleted = true
            if not Ok then State.RecoveryFailed = true end
        end)
    end

    function Controller:Cancel(Recover)
        local State = self.Active
        if not State then return end
        State.PendingNativeHold = nil
        stopDropWorker(State)
        if Recover and State.Cancelling and current(State) then return end
        if Recover and State.Phase == "recovering" and current(State) then
            State.Cancelling = true
            pickup(State)
            return -- Keep an already pending recovery alive when settings change twice.
        end
        State.Cancelled = true
        stopWorker(State)
        self.Replaying = nil
        if ownsPrompts() then pcall(function() State.Prompt:InputHoldEnd() end) end
        if Recover and State.DropRequested and current(State) then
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

    function Controller:IsReplaying(Prompt, HoldBegan)
        local State = self.Active
        if self.Replaying == Prompt then
            if HoldBegan and State and State.PendingNativeHold == Prompt then
                State.PendingNativeHold = nil
                mark(State, "native-hold-began")
            end
            return true
        end
        -- Some executors return before the engine delivers HoldBegan. Let that
        -- one expected notification through instead of cancelling our own hold.
        if HoldBegan and State and State.PendingNativeHold == Prompt and not State.Cancelled
            and current(State) and Clock() < State.Deadline then
            State.PendingNativeHold = nil
            mark(State, "native-hold-began")
            return true
        end
        return false
    end

    local function sendDrop(State)
        if Controller.Active ~= State or State.Cancelled or State.Phase ~= "starting"
            or not State.UseTriggered or not State.UseRequested then return end
        if not current(State) or not Context.Enabled() then Controller:Cancel(true); return end
        -- Some game versions consume the tool synchronously in their own
        -- Triggered callback. A missing tool here cannot be preserved by a drop.
        if State.Tool.Parent ~= State.Character then
            finish(State, "Infinite Items: game removed or unequipped the item before drop; preservation was not confirmed.")
            return
        end
        if State.Tool:GetAttribute("CannotDrop") == true then
            finish(State, "Infinite Items: game marked the item as undroppable during use; preservation was not confirmed.")
            return
        end
        local Folder = Context.Workspace:FindFirstChild("Drops")
        if not Folder then
            finish(State, "Infinite Items: drop folder unavailable after equipped use; preservation was not confirmed.")
            return
        end
        State.Phase, State.Deadline = "dropping", Clock() + 3
        State.RequestDrops = Folder
        for _, Existing in ipairs(Folder:GetChildren()) do State.Existing[Existing] = true end
        State.DropRequested = true
        local Ok, Err = pcall(function()
            -- The Main gate blocks repeat input while busy. Leave Enabled alone
            -- so other game Triggered callbacks can finish the original use.
            State.DropStage = "observer"
            watchDrops(State, Folder)
            State.DropStage, State.DropCallAttempted = "remote", true
            mark(State, "drop-sent")
            State.Remote:FireServer(State.Tool)
            State.DropStage = "returned"
            mark(State, "drop-returned")
        end)
        if not Ok then
            local ErrorText = tostring(Err)
            State.DropError = #ErrorText > 160 and ("..." .. ErrorText:sub(-157)) or ErrorText
            State.Warning = "Infinite Items: drop failed after use; item preservation was not confirmed."
            -- Retain the listener/deadline if the request may already have been
            -- sent before a local wrapper failed. No second use or drop is sent.
            Controller:Cancel(true)
        end
        Controller:Step()
    end

    local function queueDrop(State)
        if State.DropWorker or State.DropRequested or State.Cancelled or not State.UseTriggered then return end
        if Context.RequireServiceTrigger and not State.ServiceTriggered then return end
        -- Native per-prompt and service callbacks must be able to capture the
        -- equipped Tool before dropping it. Defer one scheduling turn, without
        -- an arbitrary sleep or another unlock, and revalidate before sending.
        local Token = {}
        State.DropToken = Token
        mark(State, "drop-queued")
        State.DropWorker = Tasks.defer(function()
            if Controller.Active ~= State or State.DropToken ~= Token then return end
            if Clock() >= State.Deadline then Controller:Step(); return end
            sendDrop(State)
            if State.DropToken ~= Token then return end
            State.DropWorker, State.DropToken = nil, nil
            Controller:Step()
        end)
    end

    local function requestDrop(State)
        if Controller.Active ~= State or State.Cancelled or State.Phase ~= "starting"
            or State.UseTriggered or not State.UseRequested then return end
        if not current(State) or not Context.Enabled() then Controller:Cancel(true); return end
        State.UseTriggered = true
        mark(State, "triggered")
        if State.UseConnection then State.UseConnection:Disconnect(); State.UseConnection = nil end
        queueDrop(State)
    end

    function Controller:ObserveTriggered(Prompt, Player)
        local State = self.Active
        if not State or Prompt ~= State.Prompt or Player ~= Context.Player
            or not State.UseRequested or State.Cancelled or State.Phase ~= "starting"
            or not current(State) then return end
        State.ServiceTriggered = true
        mark(State, "service-triggered")
        -- Either event can arrive first. The global event cannot replace the
        -- exact prompt's own local-player Triggered acknowledgement.
        queueDrop(State)
    end

    function Controller:Begin(Tool, Prompt)
        if self.Destroyed or self.Closing or not Context.IsCurrent() or not Context.Enabled() then return false end
        if self.Active then return true end
        local Character = Context.Player.Character
        local Root = Character and Character:FindFirstChild("HumanoidRootPart")
        local Drops = Context.Workspace:FindFirstChild("Drops")
        local Remote = Context.GetDropRemote()
        if not Character or not Root or not Root:IsA("BasePart") or not Tool or not Tool:IsA("Tool")
            or Tool.Parent ~= Character or not Prompt or not Prompt:IsA("ProximityPrompt")
            or not Prompt.Parent or not Prompt.Enabled or not Drops or not Remote then
            Context.Notify("Infinite Items: drop/use preparation unavailable; interaction was not sent.")
            return false
        end
        if Tool:GetAttribute("CannotDrop") == true then
            Context.Notify("Infinite Items: item cannot be dropped; interaction was not sent.")
            return false
        end
        self.LastResult = nil
        local State = {
            Character = Character, Root = Root, Tool = Tool, Prompt = Prompt, Drops = Drops, Remote = Remote,
            Name = Tool.Name, ID = Tool:GetAttribute("ID"),
            Durability = Tool:GetAttribute("Durability"),
            Phase = "starting", Deadline = Clock() + math.max(3, Prompt.HoldDuration + 1),
            Inventory = {}, Existing = {}, Candidates = {}, Locks = {},
            FolderChanges = 0,
            StartedAt = Clock(), Trace = {}, TraceEvents = {},
            PromptName = Prompt.Name, HoldSeconds = Prompt.HoldDuration,
        }
        mark(State, "prepared")
        for _, Existing in ipairs(Drops:GetChildren()) do State.Existing[Existing] = true end
        -- Only the requested tool may count as returned; existing identical tools do not.
        local Backpack = Context.Player:FindFirstChildOfClass("Backpack")
        for _, Container in ipairs({ Character, Backpack }) do
            for _, Existing in ipairs(Container:GetChildren()) do
                if Existing ~= Tool then State.Inventory[Existing] = true end
            end
        end
        local Ancestor = Prompt.Parent
        for _ = 1, 4 do
            if not Ancestor or Ancestor == Context.Workspace then break end
            table.insert(State.Locks, { Object = Ancestor, Locked = Ancestor:GetAttribute("Locked"), Opened = Ancestor:GetAttribute("Opened") })
            Ancestor = Ancestor.Parent
        end
        self.Active = State
        -- Initialization calls into game/UI code before its listener is owned.
        -- A callback may finish this state or replace the current session.
        local function initializing()
            if self.Active ~= State or State.Cancelled then return false end
            local Current = current(State)
            local Enabled = Current and not self.Closing and Context.Enabled()
            if self.Active ~= State or State.Cancelled then return false end
            if not Enabled then self:Cancel(Current); return false end
            return true
        end
        if Context.Changed then pcall(Context.Changed) end
        if not initializing() then return true end
        local Ok = pcall(function()
            Prompt:InputHoldEnd()
            if not initializing() then return end
            -- Observe this exact prompt, not a global timer or another player's
            -- interaction. The original game callback sees the tool equipped.
            local Connection = Prompt.Triggered:Connect(function(Player)
                if Player == Context.Player then requestDrop(State) end
            end)
            if not initializing() then Connection:Disconnect(); return end
            State.UseConnection = Connection
            dispatch(State, Prompt, function(Fired)
                State.UseCompleted, State.UseSucceeded = true, Fired
                mark(State, "use-returned")
                if not Fired then
                    State.Warning = "Infinite Items: unlock input failed; preservation was not confirmed."
                    if State.DropRequested then self:Cancel(true) else finish(State, State.Warning) end
                end
            end)
        end)
        if not Ok then
            finish(State, "Infinite Items: could not prepare the unlock input; no drop was requested.")
            return false
        end
        if self.Active == State then self:Step() end
        return true
    end

    function Controller:Step()
        if Stepping then return end
        local State = self.Active
        if not State then return end
        if State.FinishRequested then finish(State, State.FinishMessage); return end
        if not current(State) then self:Cancel(false); return end
        if not Context.Enabled() and not State.Cancelling then self:Cancel(true); return end
        Stepping = true
        local Ok, Err = pcall(function()
            if State.DropRequested and State.Phase ~= "dropping" then reconcileDrops(State) end
            if State.Phase == "starting" then
                if not State.DropWorker and not State.UseTriggered and resolved(State) and State.UseCompleted then
                    finish(State)
                elseif Clock() >= State.Deadline then
                    local Message = State.UseTriggered and Context.RequireServiceTrigger and not State.ServiceTriggered
                        and "Infinite Items: prompt service did not confirm the interaction; no drop was requested."
                        or "Infinite Items: unlock prompt did not trigger while equipped; no drop was requested."
                    finish(State, Message)
                end
                return
            end
            if State.Phase == "dropping" then
                local Candidate, Details, Count, Reasons, Observed = matchingDrop(State)
                -- ChildAdded can precede the model's parts, pickup prompt and tool removal.
                -- Revisit candidates on Heartbeat instead of assuming a fixed replication delay.
                local StillOwned = stillOwned(State)
                if Count == 1 and not StillOwned then
                    mark(State, "drop-observed")
                    selectDrop(State, Candidate, Details)
                    if State.Cancelling then
                        State.Phase, State.Deadline = "recovering", Clock() + 3
                        pickup(State)
                        return
                    end
                    State.Phase, State.Deadline = "confirming", Clock() + 3
                elseif Clock() >= State.Deadline then
                    local Reason
                    if StillOwned then
                        Reason = "item is still in inventory; drop was not observed"
                    elseif Count > 1 then
                        Reason = "multiple matching new drops"
                    elseif Observed == 0 then
                        Reason = State.FolderChanges > 0 and "Drops folder changed; no new drop replicated" or "no new drop replicated"
                    else
                        local List = {}
                        for Text in pairs(Reasons) do table.insert(List, Text) end
                        table.sort(List)
                        Reason = table.concat(List, "; ")
                    end
                    if State.DropError then Reason ..= "; local " .. State.DropStage .. " failure" end
                    local Outcome = resolved(State) and not recovered(State)
                        and "; lock opened but item was not recovered. Preservation failed."
                        or "; no further use was sent."
                    finish(State, "Infinite Items: drop not confirmed (" .. Reason .. ")" .. Outcome)
                    return
                end
            end
            if self.Active ~= State then return end
            if State.Phase == "confirming" then
                if recovered(State) then
                    pcall(function() State.Prompt:InputHoldEnd() end)
                    finish(State, "Infinite Items: item returned before unlock confirmation; no further use was sent.")
                    return
                end
                if resolved(State) and State.UseCompleted then
                    mark(State, "unlock-observed")
                    State.Phase, State.Deadline = "recovering", Clock() + 3
                elseif Clock() >= State.Deadline then
                    stopWorker(State)
                    self.Replaying = nil
                    pcall(function() State.Prompt:InputHoldEnd() end)
                    State.Warning = "Infinite Items: unlock was not observed after equipped use; recovering the item without another use."
                    State.Phase, State.Deadline = "recovering", Clock() + 3
                end
            end
            if self.Active ~= State then return end
            if State.Phase == "recovering" then
                pickup(State)
                if self.Active ~= State then return end
                local Returned = recovered(State)
                if Returned then
                    -- Tool parenting and attributes can replicate separately.
                    -- Verification shares the existing recovery deadline.
                    local DurabilityPending = type(State.Durability) == "number"
                        and type(Returned:GetAttribute("Durability")) ~= "number"
                    local PickupPending = State.PickupCallAttempted and State.Worker ~= nil
                    if Clock() >= State.Deadline or (not DurabilityPending and not PickupPending) then
                        finish(State, State.Warning)
                    end
                elseif State.RecoveryFailed or Clock() >= State.Deadline then
                    local Message = State.FolderChanges > 0
                        and "Infinite Items: pickup was not confirmed after the Drops folder changed. Check the item's identity; the lock was not retried."
                        or "Infinite Items: pickup was not confirmed. Check the dropped item; the lock was not retried."
                    finish(State, Message)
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
        if not Context.IsCurrent() then
            if not Controller.Closing or not Context.CanRecover or not Context.CanRecover() then
                Controller:Destroy(true)
                return
            end
        end
        Controller:Step()
    end)
    function Controller:Destroy(Immediate)
        if self.Destroyed then return end
        -- Finish an accepted drop as recovery-only, with its existing deadline.
        -- Supersession/invalid character stops it immediately instead.
        self.Closing = true
        self:Cancel(not Immediate)
        if not self.Active then
            self.Destroyed = true
            self.Connection:Disconnect()
        end
    end
    return Controller
end
