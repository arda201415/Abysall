local LoadStart = tick()
local Session = Abysall
if not Abysall or not Abysall.Interface then
    warn("[Abysall] Doors direkt calistirildi: once ana Loader (README loadstring) calistir.")
    return
end
Abysall.SavePath = "Doors/Game"

local Library = Abysall.Interface.Library
local SaveManager = Abysall.Interface.SaveManager
local ThemeManager = Abysall.Interface.ThemeManager

local Toggles = Library.Toggles
local Unloaded = false
-- Toggle okumalarini nil-guvenli yapar; anahtar yoksa false doner (kutuphane sifirlanirsa cokmeyi onler)
local function ToggleOn(Name)
	if Unloaded then return false end
	local T = Toggles and Toggles[Name]
	if T == nil then return false end
	return T.Value == true
end
local function BindChange(Control, Fn)
	if Control == nil then return end
	-- Linoria calls OnChanged immediately when registering. The menu is built
	-- before character/UI references exist, so only handle subsequent changes.
	local Registering = true
	Control:OnChanged(function(...)
		if Registering or Unloaded then return end
		return Fn(...)
	end)
	Registering = false
end
local function OnChange(Name, Fn)
	BindChange(Toggles and Toggles[Name], Fn)
end
local Options = Library.Options

local function CloneReference(Object)
	if Abysall and Abysall.Environment.cloneref then
		return Abysall.Environment.cloneref(Object)
	end
	return Object
end

local Services = setmetatable({}, {
	__index = function(Self, Name)
		return CloneReference(game:GetService(Name))
	end
})

local Globals = {}
local Connections = {}
local ESPConnections = {}
local Groupboxes = {}
local FakePrompts = {}
local Functions = {}
local RoomResources
local PartProperties = {}

local Objects = {
	Prompts = {},
	Objectives = {},
	Doors = {},
	HidingSpots = {},
	Entities = {},
	SeekObstructions = {},
	Items = {},
	Chests = {},
	Currency = {},
	Ladders = {},
	Obstructions = {},
	EventTriggers = {},
	JumpscareModules = {},
	SeekHighlights = {},
	EyestalkHighlights = {},
	SeekNodes = {},
	SeekDuckBoards = {},
	SeekBridges = {},
	PathLights = {},
	LiveEntities = {},
}

Globals.IncompatibleMessage = "Your executor doesn't support this feature."

Functions.CheckCompatability = function(Array)
	if not Abysall or not Abysall.Environment then
		return false
	end
	for _, Name in Array do
		if not Abysall.Environment[Name] then
			return false
		end
	end
	return true
end

local Entities = {
	["RushMoving"] = {
		Alias = "Rush",
		NotifyMessage = { Title = "Entity 'Rush' has spawned.", Body = "Find a hiding spot." }
	},
	["AmbushMoving"] = {
		Alias = "Ambush",
		NotifyMessage = { Title = "Entity 'Ambush' has spawned.", Body = "Find a hiding spot." }
	},
	["Eyes"] = {
		Alias = "Eyes",
		NotifyMessage = { Title = "Entity 'Eyes' has spawned.", Body = "Avoid looking at it." }
	},
	["Lookman"] = {
		Alias = "Eyes",
		NotifyMessage = { Title = "Entity 'Eyes' has spawned.", Body = "Avoid looking at it." }
	},
	["BackdoorRush"] = {
		Alias = "Blitz",
		NotifyMessage = { Title = "Entity 'Blitz' has spawned.", Body = "Find a hiding spot." }
	},
	["BackdoorLookman"] = {
		Alias = "Lookman",
		NotifyMessage = { Title = "Entity 'Lookman' has spawned.", Body = "Avoid looking at its eyes." }
	},
	["Groundskeeper"] = {
		Alias = "Groundskeeper",
		NotifyMessage = { Title = "Entity 'Groundskeeper' has spawned.", Body = "Avoid stepping on the grass." }
	},
	["A60"] = {
		Alias = "A-60",
		NotifyMessage = { Title = "Entity 'A-60' has spawned.", Body = "Find a hiding spot." }
	},
	["A120"] = {
		Alias = "A-120",
		NotifyMessage = { Title = "Entity 'A-120' has spawned.", Body = "Find a hiding spot." }
	},
	["GloombatSwarm"] = {
		Alias = "Gloombat Swarm",
		NotifyMessage = { Title = "Entity 'Gloombat Swarm' has spawned.", Body = "Keep all light sources turned off." }
	},
	["GlitchRush"] = {
		Alias = "RNIUSHCG==",
		NotifyMessage = { Title = "Entity 'RNIUSHCG==' has spawned.", Body = "Find a hiding spot." }
	},
	["GlitchAmbush"] = {
		Alias = "AR0xMBUSH",
		NotifyMessage = { Title = "Entity 'AR0xMBUSH' has spawned.", Body = "Find a hiding spot." }
	},
	["MonumentEntity"] = {
		Alias = "Monument",
		NotifyMessage = { Title = "Entity 'Monument' has spawned.", Body = "It can't move while you are looking at it." }
	},
	["JeffTheKiller"] = {
		Alias = "Jeff the Killer",
		NotifyMessage = { Title = "Entity 'Jeff the Killer' has spawned.", Body = "Avoid touching him." }
	},
	["CustomEntity"] = {
		Alias = "Custom Entity",
		NotifyMessage = { Title = "Entity 'Custom Entity' has spawned.", Body = "Find a hiding spot." }
	},
	["FrozenAmbush"] = {
		Alias = "Frozen Ambush",
		NotifyMessage = { Title = "Entity 'Frozen Ambush' has spawned.", Body = "Find a hiding spot." }
	},
	["SallyMoving"] = {
		Alias = "Sally",
		NotifyMessage = { Title = "Entity 'Sally' has spawned.", Body = "Drop an item for her." }
	},
	["Caws"] = {
		Alias = "Caws",
		NotifyMessage = { Title = "Entity 'Caws' has spawned.", Body = "It marks Iron Keys and Lotus Petals." }
	},
	["Caw"] = {
		Alias = "Caws",
		NotifyMessage = { Title = "Entity 'Caws' has spawned.", Body = "It marks Iron Keys and Lotus Petals." }
	},
	["Grampy"] = {
		Alias = "Grampy",
		NotifyMessage = { Title = "Entity 'Grampy' has spawned.", Body = "Give him 8 Lotus Petals for a Lotus." }
	},
	-- The Archives (28.08.2026) entities
	["Honcho"] = {
		Alias = "Honcho",
		NotifyMessage = { Title = "Entity 'Honcho' has spawned.", Body = "Run! Match the packages on the doors." }
	},
	["Bash"] = {
		Alias = "Bash",
		NotifyMessage = { Title = "Entity 'Bash' has spawned.", Body = "Find a hiding spot." }
	},
	["BashMoving"] = {
		Alias = "Bash",
		NotifyMessage = { Title = "Entity 'Bash' has spawned.", Body = "Find a hiding spot." }
	},
	["Ransom"] = {
		Alias = "Ransom",
		NotifyMessage = { Title = "Entity 'Ransom' has spawned.", Body = "Stop moving completely." }
	},
	["Scribbles"] = {
		Alias = "Scribbles",
		NotifyMessage = { Title = "Entity 'Scribbles' has spawned.", Body = "Watch the doors ahead." }
	},
	["ScribblesMoving"] = {
		Alias = "Scribbles",
		NotifyMessage = { Title = "Entity 'Scribbles' has spawned.", Body = "Watch the doors ahead." }
	},
	["Drone"] = {
		Alias = "Drone",
		NotifyMessage = { Title = "Entity 'Drone' has spawned.", Body = "Avoid its line of sight." }
	},
	["DroneMoving"] = {
		Alias = "Drone",
		NotifyMessage = { Title = "Entity 'Drone' has spawned.", Body = "Avoid its line of sight." }
	},
	["Alma"] = {
		Alias = "Alma",
		NotifyMessage = { Title = "Entity 'Alma' has spawned.", Body = "Keep your distance." }
	},
	["Fih"] = {
		Alias = "Fih",
		NotifyMessage = { Title = "Entity 'Fih' has spawned.", Body = "Find a hiding spot." }
	},
	["Teller"] = {
		Alias = "Teller",
		NotifyMessage = { Title = "Entity 'Teller' has spawned.", Body = "Find a hiding spot." }
	},
	["Portrait"] = {
		Alias = "Portrait",
		NotifyMessage = { Title = "Entity 'Portrait' has spawned.", Body = "Do not look at it." }
	},
	["Forget-Me-Not"] = {
		Alias = "Forget-Me-Not",
		NotifyMessage = { Title = "Entity 'Forget-Me-Not' has spawned.", Body = "Take notes." }
	},
	["ForgetMeNot"] = {
		Alias = "Forget-Me-Not",
		NotifyMessage = { Title = "Entity 'Forget-Me-Not' has spawned.", Body = "Take notes." }
	},
	-- HandleObject'ta islenip bu tabloda olmayan entity'ler.
	-- Eksik olunca EntityHandler ve dropdown'lar nil donup ESP'yi kapatiyordu.
	["Snare"] = {
		Alias = "Snare",
		NotifyMessage = { Title = "Entity 'Snare' has spawned.", Body = "Don't get caught." }
	},
	["GiggleCeiling"] = {
		Alias = "Giggle",
		NotifyMessage = { Title = "Entity 'Giggle' has spawned.", Body = "Don't look up." }
	},
	["GloomPile"] = {
		Alias = "Gloombat Eggs",
		NotifyMessage = { Title = "Entity 'Gloombat Eggs' has spawned.", Body = "Walk around the eggs." }
	},
	["DoorFake"] = {
		Alias = "Dupe",
		NotifyMessage = { Title = "Entity 'Dupe' has spawned.", Body = "Don't open the fake door." }
	},
	["FakeDoor"] = {
		Alias = "Dupe",
		NotifyMessage = { Title = "Entity 'Dupe' has spawned.", Body = "Don't open the fake door." }
	},
	["SideroomSpace"] = {
		Alias = "Sideroom",
		NotifyMessage = { Title = "Entity 'Sideroom' has spawned.", Body = "The floor is not solid." }
	},
	["BananaPeel"] = {
		Alias = "Banana Peel",
		NotifyMessage = { Title = "Entity 'Banana Peel' has spawned.", Body = "Watch your step." }
	},
	["LiveEntityBramble"] = {
		Alias = "Bramble",
		NotifyMessage = { Title = "Entity 'Bramble' has spawned.", Body = "Run." }
	},
	["GrumbleRig"] = {
		Alias = "Grumble",
		NotifyMessage = { Title = "Entity 'Grumble' has spawned.", Body = "Hide." }
	},
	["Figure"] = {
		Alias = "Figure",
		NotifyMessage = { Title = "Entity 'Figure' has spawned.", Body = "Survive the minigame." }
	},
	["FigureRagdoll"] = {
		Alias = "Figure",
		NotifyMessage = { Title = "Entity 'Figure' has spawned.", Body = "Survive the minigame." }
	},
	-- The Stairwell (secret Mines subfloor) entities
	["Creak"] = {
		Alias = "Creak",
		NotifyMessage = { Title = "Entity 'Creak' has spawned.", Body = "Find a hiding spot." }
	},
	["Creek"] = {
		Alias = "Creak",
		NotifyMessage = { Title = "Entity 'Creak' has spawned.", Body = "Find a hiding spot." }
	},
	["Noise"] = {
		Alias = "Noise",
		NotifyMessage = { Title = "Entity 'Noise' has spawned.", Body = "Stay quiet." }
	},
	["NoiseModel"] = {
		Alias = "Noise",
		NotifyMessage = { Title = "Entity 'Noise' has spawned.", Body = "Stay quiet." }
	},
	["TV_Stand"] = {
		Alias = "TV Stand",
		NotifyMessage = { Title = "Entity 'TV Stand' has spawned.", Body = "Hide from it." }
	},
	["Stem"] = {
		Alias = "Stem",
		NotifyMessage = { Title = "Entity 'Stem' has spawned.", Body = "Find a hiding spot." }
	},
	["Meld"] = {
		Alias = "Meld",
		NotifyMessage = { Title = "Entity 'Meld' has spawned.", Body = "Find a hiding spot." }
	},
	["Cobbler"] = {
		Alias = "Cobbler",
		NotifyMessage = { Title = "Entity 'Cobbler' has spawned.", Body = "Find a hiding spot." }
	}
}

local EntityIcons = {
	["RushMoving"]      = "rbxassetid://10716032262",
	["AmbushMoving"]    = "rbxassetid://10110576663",
	["A60"]             = "rbxassetid://12571092295",
	["A120"]            = "rbxassetid://12711591665",
	["BackdoorRush"]    = "rbxassetid://16602023490",
	["Eyes"]            = "rbxassetid://10183704772",
	["Lookman"]         = "rbxassetid://10183704772",
	["BackdoorLookman"] = "rbxassetid://16764872677",
	["GloombatSwarm"]   = "rbxassetid://79221203116470",
	["Halt"]            = "rbxassetid://11331795398",
	["JeffTheKiller"]   = "rbxassetid://94479432156278",
	["GlitchRush"]      = "rbxassetid://73859273102919",
	["GlitchAmbush"]    = "rbxassetid://88369678433359",
	["SallyMoving"]     = "rbxassetid://10840888070",
	["MonumentEntity"]  = "rbxassetid://88933556873017",
	["Groundskeeper"]   = "rbxassetid://114991380115557"
}

local ItemNames = {
	["Lighter"]           = "Lighter",
	["Flashlight"]        = "Flashlight",
	["Lockpick"]          = "Lockpicks",
	["Vitamins"]          = "Vitamins",
	["Bandage"]           = "Bandage",
	["StarVial"]          = "Starlight Vial",
	["StarBottle"]        = "Starlight Bottle",
	["StarJug"]           = "Starlight Barrel",
	["Shakelight"]        = "Gummy Flashlight",
	["Straplight"]        = "Straplight",
	["Bulklight"]         = "Spotlight",
	["Battery"]           = "Battery",
	["Candle"]            = "Candle",
	["Crucifix"]          = "Crucifix",
	["CrucifixWall"]      = "Crucifix",
	["Glowsticks"]        = "Glowstick",
	["SkeletonKey"]       = "Skeleton Key",
	["Candy"]             = "Candy",
	["ShieldMini"]        = "Mini Shield Potion",
	["ShieldBig"]         = "Big Shield Potion",
	["BandagePack"]       = "Bandage Pack",
	["BatteryPack"]       = "Battery Pack",
	["RiftCandle"]        = "Moonlight Candle",
	["LaserPointer"]      = "Laser Pointer",
	["HolyGrenade"]       = "Holy Hand Grenade",
	["Shears"]            = "Shears",
	["Smoothie"]          = "Smoothie",
	["Cheese"]            = "Cheese",
	["Bread"]             = "Bread",
	["AlarmClock"]        = "Alarm Clock",
	["RiftSmoothie"]      = "Moonlight Smoothie",
	["GweenSoda"]         = "Gween Soda",
	["GlitchCube"]        = "Glitch Fragment",
	["Scanner"]           = "Tablet",
	["Bomb"]              = "Bomb",
	["Knockbomb"]         = "Knockbomb",
	["Nanner"]            = "Nanner",
	["BigBomb"]           = "Big Bomb",
	["SnakeBox"]          = "Hiding Box",
	["GoldGun"]           = "Golden Gun",
	["StopSign"]          = "Stop Sign",
	["TipJar"]            = "Tip Jar",
	["HoneyPot"]          = "Honey Pot",
	["Lantern"]           = "Lantern",
	["IronKey"]           = "Iron Key",
	["LotusPetal"]        = "Lotus Petal",
	["Compass"]           = "Compass",
	["LotusPetalPickup"]  = "Lotus Petal",
	["LanternLitItem"]    = "Lantern",
	["KeyIron"]           = "Iron Key",
	["IronKeyForCrypt"]   = "Iron Key",
	["LotusHolder"]       = "Lotus Petal",
	["Multitool"]         = "Multitool",
	["RiftJar"]           = "Rift Jar",
	["AloeVera"]          = "Aloe Vera",
	["Donut"]             = "Donut",
	["Lotus"]             = "Lotus",
	["BoxingGloves"]      = "Boxing Gloves",
	["FihFlakes"]         = "FihFlakes",
	["Fihflakes"]         = "FihFlakes",
	["Leftovers"]         = "Leftovers",
	["Pizza"]             = "Pizza",
	-- The Archives items
	["Briefcase"]         = "Briefcase",
	["PaperPlane"]        = "Paper Plane",
	["LunchBox"]          = "Lunch Box",
	["Lunch Box"]         = "Lunch Box",
	["PaperCup"]          = "Paper Cup",
	["Paper Cup"]         = "Paper Cup",
	["WaitingTicket"]     = "Waiting Ticket",
	["Waiting Ticket"]    = "Waiting Ticket",
	-- Stairwell / Gween items
	["StairwellScrapper"]  = "Stairwell Scrapper",
	["StairwellBlastDoor"] = "Stairwell Blast Door",
	["GweenSodaPack"]      = "Gween Soda Pack",
	["BottleCrate"]        = "Bottle Crate",
	["BrokenMonitor"]      = "Broken Monitor",
	["JerryCan"]           = "Jerry Can",
	["ObjectScanner"]      = "Object Scanner",
	["PeachCobbler"]       = "Peach Cobbler",
	["DinkyLamp"]          = "Dinky Lamp",
	["SalvageScrap"]       = "Salvage Scrap",
	["CoinRoll"]           = "Coin Roll",
	["KeyJewelry"]         = "Key Jewelry",
}

local CutsceneNames = {
    "Figure",
    "FigureEnd",
    "FigureHotelEnd",
    "FigureHotelFire",
    "SeekIntroFools",
    "SeekIntroHotel",
    "SeekIntroMines",
    "SeekIntroMines2",
    "SerewSeekDrain",
    "SewerSeekLower",
    "GrumbleNestEnd",
    "EyestalkIntro",
}

local Character
local Humanoid
local RootPart

local Collision
local CollisionClone
local CollisionPart
local CollisionPartClone

local Camera
local LocalPlayer = Services.Players.LocalPlayer

local RemotesFolder   = Services.ReplicatedStorage:FindFirstChild("RemotesFolder")
local LiveModifiers   = Services.ReplicatedStorage:FindFirstChild("LiveModifiers")
local FloorReplicated = Services.ReplicatedStorage:FindFirstChild("FloorReplicated")
local CurrentRooms    = Services.Workspace:FindFirstChild("CurrentRooms")
local Drops           = Services.Workspace:FindFirstChild("Drops")
local GameData        = Services.ReplicatedStorage:WaitForChild("GameData")
local Floor           = GameData:WaitForChild("Floor").Value
local LatestRoom      = GameData:WaitForChild("LatestRoom")
local FinishedLoadingRoom = GameData:FindFirstChild("FinishedLoadingRoom")
if FinishedLoadingRoom then
	FinishedLoadingRoom:Destroy()
end

-- Shared by manual holds, Instant Prompts and every scripted prompt path.
Functions.IsInfiniteItemPrompt = function(Prompt)
	if not Prompt or not Prompt.Parent or not Prompt:IsA("ProximityPrompt") then return false end
	if Prompt.Name == "ModulePrompt" then return false end
	if Prompt:GetAttribute("FakePrompt") then return false end
	local Parent = Prompt.Parent
	return Prompt.Name == "UnlockPrompt" or Prompt.Name == "SkullPrompt"
		or Prompt.Name == "LockPrompt" or Prompt.Name == "ThingToEnable" or Prompt.Name == "FusesPrompt"
		or Parent:GetAttribute("Locked") == true
		or Parent.Name == "CuttableVines" or Parent.Name == "Chest_Vine" or Parent.Name == "Cellar"
		or Parent.Name == "SkullLock" or Parent.Name == "Lock1" or Parent.Name == "Lock2"
		or (Parent.Parent and Parent.Parent.Name == "Locker_Small_Locked" and Prompt.Name == "ActivateEventPrompt")
end
Functions.ApplyPromptHold = function(Prompt)
	if not Prompt.Parent or Prompt.Name == "RiftPrompt" or Prompt.Name == "StarRiftPrompt" then return end
	local Original = Prompt:GetAttribute("HoldDuration_Old")
	if type(Original) ~= "number" then return end
	local Duration = ToggleOn("InstantPrompts") and 0 or Original
	if Functions.IsInfiniteItemPrompt(Prompt) then
		if Functions.InfiniteItems and Functions.InfiniteItems:IsBusy() then
			Duration = math.max(Duration, 0.15)
		elseif ToggleOn("InfiniteItemsToggle") and Options.InfiniteItemsList then
			for _, Selected in pairs(Options.InfiniteItemsList.Value) do
				if Selected then
					-- A zero hold can finish before PromptButtonHoldBegan can cancel it.
					Duration = math.max(Duration, 0.15)
					break
				end
			end
		end
	end
	Prompt.HoldDuration = Duration
end
Functions.RefreshInfinitePromptHolds = function()
	for _, Prompt in ipairs(Objects.Prompts) do Functions.ApplyPromptHold(Prompt) end
end
Functions.RestoreInfinitePromptHolds = function()
	for _, Prompt in ipairs(Objects.Prompts) do
		local Duration = Prompt:GetAttribute("HoldDuration_Old")
		if type(Duration) == "number" then pcall(function() Prompt.HoldDuration = Duration end) end
	end
end

local function GetHiddenContainer()
	if Abysall and Abysall.Environment and Functions.CheckCompatability({"gethui"}) then
		local Ok, Hui = pcall(function() return Abysall.Environment.gethui() end)
		if Ok and Hui then return Hui end
	end
	return Services.CoreGui
end

local NotificationLibrary = {
	LiveNotifications = 0,
	Notifications = 1
}

local Container = Instance.new("ScreenGui")
Container.Name = Abysall.ESPLibrary:GenerateRandomString()
Container.Parent = GetHiddenContainer()
Container.DisplayOrder = 32767
Container.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

if not Library.Scheme then
	Library.Scheme = setmetatable({}, {
		__index = function(Self, Name)
			return Library[Name]
		end
	})
end

Functions.WaitNotificationSource = function(Source)
	while not Unloaded and Source:IsDescendantOf(Services.Workspace)
		and (not RoomResources or RoomResources:IsAlive(Source)) do
		task.wait(0.1)
	end
end

function NotificationLibrary:Notify(TitleText, Desc, Delay)
	task.spawn(function()
		local Notification = Instance.new("Frame")
		local Line = Instance.new("Frame")
		local Warning = Instance.new("ImageLabel")
		local UICorner = Instance.new("UICorner")
		local UICorner2 = Instance.new("UICorner")
		local Title = Instance.new("TextLabel")
		local Description = Instance.new("TextLabel")

		Notification.Name = "Notification"
		Notification.Parent = Container
		Notification.BackgroundColor3 = Library.Scheme.BackgroundColor
		Notification.BackgroundTransparency = 0.4
		Notification.BorderSizePixel = 0
		Notification.Position = UDim2.new(1, 5, 0, 60 + (60 * NotificationLibrary.LiveNotifications))
		Notification.Size = UDim2.new(0, 420, 0, 50)
		Notification:SetAttribute("ID", NotificationLibrary.Notifications)
		Notification:SetAttribute("CurrentPosition", Notification.Position)

		Line.Name = "Line"
		Line.Parent = Notification
		Line.BackgroundColor3 = Library.Scheme.AccentColor
		Line.BorderSizePixel = 0
		Line.Position = UDim2.new(0, 0, 1, -3)
		Line.Size = UDim2.new(0, 0, 0, 3)

		Warning.Name = "Warning"
		Warning.Parent = Notification
		Warning.BackgroundTransparency = 1
		Warning.Position = UDim2.new(0, 10, 0, 5)
		Warning.Size = UDim2.new(0, 40, 0, 40)
		Warning.Image = "rbxassetid://3944668821"
		Warning.ImageColor3 = Library.Scheme.AccentColor
		Warning.ScaleType = Enum.ScaleType.Fit

		UICorner.CornerRadius = UDim.new(0, 20)
		UICorner.Parent = Warning

		UICorner2.CornerRadius = UDim.new(0, 4)
		UICorner2.Parent = Notification

		Title.Name = "Title"
		Title.Parent = Notification
		Title.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		Title.BackgroundTransparency = 1
		Title.Position = UDim2.new(0, 60, 0.155, 0)
		Title.Size = UDim2.new(0, 205, 0, 15)
		Title.Text = TitleText or "..."
		Title.TextColor3 = Library.Scheme.FontColor
		Title.TextSize = 10
		Title.TextStrokeTransparency = 0.75
		Title.TextXAlignment = Enum.TextXAlignment.Left

		Description.Name = "Description"
		Description.Parent = Notification
		Description.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		Description.BackgroundTransparency = 1
		Description.Position = UDim2.new(0, 60, 0.483, 0)
		Description.Size = UDim2.new(0, 205, 0, 18)
		Description.Text = Desc or "..."
		Description.TextColor3 = Library.Scheme.FontColor
		Description.TextTransparency = 0.1
		Description.TextSize = 10
		Description.TextStrokeTransparency = 0.75
		Description.TextXAlignment = Enum.TextXAlignment.Left

		NotificationLibrary.LiveNotifications += 1
		NotificationLibrary.Notifications += 1

		Services.TweenService:Create(
			Notification,
			TweenInfo.new(1, Enum.EasingStyle.Exponential),
			{ Position = UDim2.new(1, -370, 0, Notification.Position.Y.Offset) }
		):Play()

		task.wait(0.25)
		if typeof(Delay) == "Instance" then
			Functions.WaitNotificationSource(Delay)
		else
			Services.TweenService:Create(
				Line,
				TweenInfo.new(Delay - 0.25, Enum.EasingStyle.Linear),
				{ Size = UDim2.new(0, 400, 0, 3) }
			):Play()
			task.wait(Delay - 0.25)
		end

		if Unloaded then Notification:Destroy(); return end
		Notification:SetAttribute("Destroying", true)

		Services.TweenService:Create(
			Notification,
			TweenInfo.new(0.75, Enum.EasingStyle.Exponential, Enum.EasingDirection.In),
			{ Position = UDim2.new(1, 5, 0, Notification.Position.Y.Offset) }
		):Play()

		NotificationLibrary.LiveNotifications -= 1

		local NotifId = Notification:GetAttribute("ID")
		local NotifY = Notification:GetAttribute("CurrentPosition").Y.Offset

		for _, Object in Container:GetChildren() do
			if Object.Name == "Notification"
				and Object:GetAttribute("ID")
				and Object:GetAttribute("ID") > NotifId
				and Object:GetAttribute("Destroying") ~= true
				and Object.Position.Y.Offset ~= 60
			then
				local NewY = Object:GetAttribute("CurrentPosition").Y.Offset - 60
				Object:SetAttribute("CurrentPosition", UDim2.new(1, -450, 0, NewY))
				Services.TweenService:Create(
					Object,
					TweenInfo.new(1, Enum.EasingStyle.Exponential, Enum.EasingDirection.InOut),
					{ Position = UDim2.new(1, -370, 0, NewY) }
				):Play()
			end
		end

		task.wait(0.75)
		Notification:Destroy()
	end)
end

Globals.DoorsNotify = function(NotifyOptions)
	local function PlaySound(Parent, SoundId, Volume)
		local Sound = Instance.new("Sound")
		Sound.SoundId = SoundId
		Sound.Volume = Volume or 1
		Sound.Parent = Parent
		task.spawn(function()
			task.wait(0.1)
			if Unloaded then Sound:Destroy(); return end
			Sound:Play()
			local Started = tick()
			while not Unloaded and Sound.Playing and tick() - Started < 15 do task.wait(0.1) end
			Sound:Destroy()
		end)
	end

	local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")
	local UIContainer = PlayerGui:FindFirstChild("GlobalUI") or PlayerGui:FindFirstChild("MainUI")
	if not UIContainer then return end

	local AchievementsHolder = UIContainer:FindFirstChild("AchievementsHolder")
	if not AchievementsHolder then return end

	local Achievement = AchievementsHolder.Achievement:Clone()
	Achievement.Size = UDim2.new(0, 0, 0, 0)
	Achievement.Frame.Position = UDim2.new(1.1, 0, 0, 0)
	Achievement.Name = "LiveAchievement"
	Achievement.Visible = true

	Achievement.Frame.TextLabel.Text = NotifyOptions.Style or "NOTIFICATION"
	Achievement.Frame.Details.Title.Text = NotifyOptions.Title or "Sem Título"
	Achievement.Frame.Details.Desc.Text = NotifyOptions.Description or "Sem Descrição"
	Achievement.Frame.Details.Reason.Text = NotifyOptions.Reason or ""
	Achievement.Frame.ImageLabel.Image = (NotifyOptions.Image ~= "" and NotifyOptions.Image) or "rbxassetid://6023426923"

	local Color = NotifyOptions.Color or Color3.new(1, 1, 1)
	Achievement.Frame.TextLabel.TextColor3 = Color
	Achievement.Frame.UIStroke.Color = Color
	Achievement.Frame.Glow.ImageColor3 = Color
	Achievement.Parent = AchievementsHolder

	PlaySound(AchievementsHolder, "rbxassetid://10469938989", 1)

	task.spawn(function()
		Achievement:TweenSize(UDim2.new(1, 0, 0.2, 0), "In", "Quad", 0.8, true)
		task.wait(0.8)
		Achievement.Frame:TweenPosition(UDim2.new(0, 0, 0, 0), "Out", "Quad", 0.5, true)
		Services.TweenService:Create(
			Achievement.Frame.Glow,
			TweenInfo.new(1, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ ImageTransparency = 1 }
		):Play()

		if typeof(NotifyOptions.Time) == "Instance" then
			Functions.WaitNotificationSource(NotifyOptions.Time)
		else
			task.wait(NotifyOptions.Time or 5)
		end

		if Unloaded then Achievement:Destroy(); return end
		Achievement.Frame:TweenPosition(UDim2.new(1.1, 0, 0, 0), "In", "Quad", 0.5, true)
		task.wait(0.5)
		Achievement:TweenSize(UDim2.new(1, 0, -0.1, 0), "InOut", "Quad", 0.5, true)
		task.wait(0.5)
		Achievement:Destroy()
	end)
end

-- STX'i arkaplanda indir, yuklemeyi bloklamasin (inen kadar Abysall stili kullanilir)
task.spawn(function()
	local Ok, Mod = pcall(function()
		return loadstring(game:HttpGet("https://raw.githubusercontent.com/arda201415/Abysall/refs/heads/main/Components/STX.luau"))()
	end)
	if Ok and Mod then Globals.STX = Mod end
end)
Functions.Notify = function(Settings)
	if Unloaded then return end
	local HiddenContainer = GetHiddenContainer()

	if not Settings.Body then
		Settings.Body = "..."
	end

	if not Options.NotifyStyle or Options.NotifyStyle.Value == "Abysall" then
		local Sound = Instance.new("Sound", HiddenContainer)
		Sound.SoundId = "rbxassetid://8784885431"
		Sound.Volume = (Toggles.NotifyPlaySound and ToggleOn("NotifyPlaySound") and Options.NotifySoundVolume.Value) or (Toggles.NotifyPlaySound and 0 or 3)
		Sound.PlayOnRemove = true
		Sound:Destroy()
		NotificationLibrary:Notify(Settings.Title, Settings.Body, Settings.Time or 5)
	elseif Options.NotifyStyle.Value == "Doors" then
		local IsEntity = false
		local EntityName = ""
		for Index, Object in pairs(Entities) do
			if Object.NotifyMessage.Title == Settings.Title or Object.NotifyMessage.Body == Settings.Body then
				IsEntity = true
				EntityName = Index
			end
		end
		Globals.DoorsNotify({
			Title = "Abysall Hub",
			Description = Settings.Title,
			Reason = Settings.Body,
			Style = IsEntity and "WARNING" or "NOTIFICATION",
			Color = IsEntity and Color3.fromRGB(255, 0, 0) or Color3.fromRGB(255, 222, 189),
			Image = Settings.Image,
			Time = Settings.Time
		})
	elseif Options.NotifyStyle.Value == "STX" and Globals.STX then
		local Sound = Instance.new("Sound", HiddenContainer)
		Sound.SoundId = "rbxassetid://4590657391"
		Sound.Volume = (Toggles.NotifyPlaySound and ToggleOn("NotifyPlaySound") and Options.NotifySoundVolume.Value) or (Toggles.NotifyPlaySound and 0 or 3)
		Sound.PlayOnRemove = true
		Sound:Destroy()

		if Settings.Image then
			Globals.STX:Notify(
				{Title = "Abysall Hub", Description = Settings.Title .. "\n" .. Settings.Body},
				{OutlineColor = Library.Scheme.AccentColor,Time = Settings.Time or 5, Type = "image"},
				{Image = Settings.Image, ImageColor = Color3.fromRGB(255, 255, 255)}
			)
		else
			Globals.STX:Notify(
				{Title = "Abysall Hub", Description = Settings.Title .. "\n" .. Settings.Body},
				{OutlineColor = Library.Scheme.AccentColor,Time = Settings.Time or 5, Type = "default"}
			)
		end
	else
		local Sound = Instance.new("Sound", HiddenContainer)
		Sound.SoundId = "rbxassetid://4590662766"
		Sound.Volume = (Toggles.NotifyPlaySound and ToggleOn("NotifyPlaySound") and Options.NotifySoundVolume.Value) or (Toggles.NotifyPlaySound and 0 or 3)
		Sound.PlayOnRemove = true
		Sound:Destroy()
		Library:OldNotify({ Title = Settings.Title, Description = Settings.Body, Time = Settings.Time })
	end
end

Functions.Caption = function(Text, PlaySound)
	if typeof(PlaySound) ~= "boolean" then
		PlaySound = true
	end
	local CaptionValue = Instance.new("NumberValue")
	local Caption = Globals.MainUI:WaitForChild("MainFrame"):WaitForChild("Caption"):Clone()
	local CaptionSound = Globals.MainUI:WaitForChild("Initiator"):WaitForChild("Main_Game"):WaitForChild("Reminder"):WaitForChild("Caption")
	local CaptionSoundClone = CaptionSound:Clone()
	CaptionSoundClone.Parent = CaptionSound.Parent
	CaptionSoundClone.Volume = 0.1

	Caption.Destroying:Connect(function()
		CaptionValue:Destroy()
	end)

	for _, Child in Globals.MainUI:GetChildren() do
		if Child.Name == "LiveCaption" then
			Child:Destroy()
		end
	end

	Caption.Parent = Globals.MainUI
	Caption.Visible = true
	Caption.Name = "LiveCaption"
	Caption.Text = Text

	if PlaySound then
		CaptionSoundClone:Play()
	end

	Services.Debris:AddItem(CaptionSoundClone, 5)

	local HolderTween = Services.TweenService:Create(CaptionValue, TweenInfo.new(3), { Value = 100 })
	HolderTween:Play()
	HolderTween.Completed:Connect(function()
		CaptionValue:Destroy()
		Services.TweenService:Create(Caption, TweenInfo.new(4, Enum.EasingStyle.Linear), { TextTransparency = 1 }):Play()
		Services.TweenService:Create(Caption, TweenInfo.new(4, Enum.EasingStyle.Linear), { TextStrokeTransparency = 1 }):Play()
	end)
end

Functions.GetHasteTime = function()
	local TimeRemaining = FloorReplicated.DigitalTimer.Value
	local Minutes = math.floor(TimeRemaining / 60)
	local Seconds = TimeRemaining - (Minutes * 60)
	local MinutesText = Minutes < 10 and ("0" .. tostring(Minutes)) or tostring(Minutes)
	local SecondsText = Seconds < 10 and ("0" .. tostring(Seconds)) or tostring(Seconds)
	return MinutesText .. ":" .. SecondsText
end

-- Drone Stampede (The Archives): clocks strike 5:00 / 9:00, 1 real second = 1 game minute
Globals.DroneStampedeState = {
	LastWarnTick = 0,
	WarnedFor = nil,
	LastStampedeTick = 0,
	RunStartTick = tick(),
	RecentDroneSpawns = {},
	CachedClockLabels = {},
	CachedTimeValues = {},
	CachedArchivesClocks = {},
	ClockDebugNotified = false,
	LastScan = 0,
	LastLightingCheck = 0,
	LastLightingTime = nil,
	LastLightingTick = 0,
	LightingTrusted = false,
	LastCaptionSecond = -1,
}

Functions.ParseArchivesClockText = function(Text)
	if typeof(Text) ~= "string" then return nil end
	local H, M = Text:match("(%d+)%s*:%s*(%d+)")
	if not H then return nil end
	H = tonumber(H)
	M = tonumber(M)
	if not H or not M then return nil end
	if M < 0 or M > 59 then return nil end
	if H < 0 or H > 23 then return nil end
	return H, M
end

Functions.GetStampedeRemainingFromHM = function(H, M)
	-- 12h normalize: 9:00 -> 540, 5:00 -> 300. 1 game minute = 1 real second.
	local Total12 = (H % 12) * 60 + M
	local TargetA = 5 * 60 -- 5:00
	local TargetB = 9 * 60 -- 9:00
	local NextTarget, TargetHour
	if Total12 < TargetA then
		NextTarget = TargetA
		TargetHour = 5
	elseif Total12 < TargetB then
		NextTarget = TargetB
		TargetHour = 9
	else
		NextTarget = TargetA + 720
		TargetHour = 5
	end
	local Remaining = NextTarget - Total12 -- game minutes = real seconds
	return Remaining, TargetHour
end

Functions.FormatStampedeTime = function(SecondsLeft)
	SecondsLeft = math.max(0, math.floor(SecondsLeft + 0.5))
	local Minutes = math.floor(SecondsLeft / 60)
	local Seconds = SecondsLeft - (Minutes * 60)
	local MinutesText = Minutes < 10 and ("0" .. tostring(Minutes)) or tostring(Minutes)
	local SecondsText = Seconds < 10 and ("0" .. tostring(Seconds)) or tostring(Seconds)
	return MinutesText .. ":" .. SecondsText
end

Functions.ReadArchivesClockInstance = function(ClockObj)
	-- Workspace.CurrentRooms.<room>.Assets.ArchivesClock
	-- Deneme sirasi: attribute -> cocuk Value -> icindeki yazi (TextLabel)
	if not ClockObj then return nil end
	local H, M
	-- 1) Attribute'lar
	pcall(function()
		local function AttrNum(...)
			for _, N in {...} do
				local V = ClockObj:GetAttribute(N)
				if typeof(V) == "number" then return V end
			end
			return nil
		end
		local function AttrStr(...)
			for _, N in {...} do
				local V = ClockObj:GetAttribute(N)
				if typeof(V) == "string" then return V end
			end
			return nil
		end
		local AH = AttrNum("Hour", "Hours", "H", "hour", "hours")
		local AM = AttrNum("Minute", "Minutes", "M", "minute", "minutes")
		if AH and AM and AH >= 0 and AH <= 23 and AM >= 0 and AM <= 59 then
			H, M = math.floor(AH), math.floor(AM)
			return
		end
		local AT = AttrStr("Time", "ClockTime", "TimeString", "HM", "time", "clockTime")
		if AT then
			local PH, PM = Functions.ParseArchivesClockText(AT)
			if PH then H, M = PH, PM return end
		end
		local AN = AttrNum("Time", "ClockTime", "Minutes", "TotalMinutes", "time")
		if AN then
			if AN > 24 and AN <= 1440 then
				H, M = math.floor(AN / 60) % 24, math.floor(AN % 60)
				return
			elseif AN >= 0 and AN <= 24 and AN % 1 ~= 0 then
				H, M = math.floor(AN), math.floor((AN - math.floor(AN)) * 60)
				return
			end
		end
	end)
	if H then return H, M end
	-- 2) Dogrudan cocuk Value'lar
	pcall(function()
		for _, N in {"Hour", "Hours", "H", "Minute", "Minutes", "M", "Time", "ClockTime"} do
			local Child = ClockObj:FindFirstChild(N)
			if Child then
				if Child:IsA("StringValue") then
					local PH, PM = Functions.ParseArchivesClockText(Child.Value)
					if PH then H, M = PH, PM return end
				elseif Child:IsA("IntValue") or Child:IsA("NumberValue") then
					local V = Child.Value
					if N == "Hour" or N == "Hours" or N == "H" then
						if V >= 0 and V <= 23 then H = math.floor(V) end
					elseif N == "Minute" or N == "Minutes" or N == "M" then
						if V >= 0 and V <= 59 then M = math.floor(V) end
					elseif V > 24 and V <= 1440 then
						H, M = math.floor(V / 60) % 24, math.floor(V % 60)
						return
					else
						local PH, PM = Functions.ParseArchivesClockText(tostring(V))
						if PH then H, M = PH, PM return end
					end
					if H and M then return end
				end
			end
		end
	end)
	if H and M then return H, M end
	-- 3) Altindaki yazi gostergeleri (dijital saat ekrani)
	pcall(function()
		for _, Desc in ClockObj:GetDescendants() do
			if Desc:IsA("TextLabel") or Desc:IsA("TextButton") then
				local Ok, Txt = pcall(function() return Desc.Text end)
				if Ok and typeof(Txt) == "string" and Txt:find("%d+%s*:%s*%d+") then
					local PH, PM = Functions.ParseArchivesClockText(Txt)
					if PH then H, M = PH, PM return end
				end
			end
		end
	end)
	if H and M then return H, M end
	return nil
end

Functions.ScanStampedeClockSources = function()
	local State = Globals.DroneStampedeState
	if tick() - State.LastScan < 5 then return end
	State.LastScan = tick()
	table.clear(State.CachedClockLabels)
	table.clear(State.CachedTimeValues)
	table.clear(State.CachedArchivesClocks)
	-- 0) Dogrudan kaynak: CurrentRooms.<oda>.Assets.ArchivesClock (oda basina tek kontrol, ucuz)
	pcall(function()
		if CurrentRooms then
			for _, Room in CurrentRooms:GetChildren() do
				local Assets = Room:FindFirstChild("Assets")
				local Clock = Assets and Assets:FindFirstChild("ArchivesClock")
				if Clock then table.insert(State.CachedArchivesClocks, Clock) end
			end
		end
	end)
	-- birincil kaynak bulunuyorsa agir genel taramayi atla (60sn'de bir tazele, kasmayi onler)
	if #State.CachedArchivesClocks > 0 then
		State._GenericScanAt = State._GenericScanAt or 0
		if tick() - State._GenericScanAt < 60 then return end
		State._GenericScanAt = tick()
	end

	-- 1) Time-like values in ReplicatedStorage / GameData / FloorReplicated
	local function ConsiderValue(Obj)
		if not (Obj:IsA("IntValue") or Obj:IsA("NumberValue") or Obj:IsA("StringValue")) then return end
		local N = Obj.Name:lower()
		if N == "digitaltimer" then return end
		if N:find("clock") or N:find("time") or N:find("hour") or N:find("minute") or N:find("shift") or N:find("stampede") or N:find("drone") or N == "day" then
			table.insert(State.CachedTimeValues, Obj)
		end
	end
	pcall(function()
		for _, Obj in Services.ReplicatedStorage:GetDescendants() do
			ConsiderValue(Obj)
		end
	end)

	-- 2) Wall clock / speaker TextLabels showing HH:MM in rooms + PlayerGui
	local function ConsiderLabel(Obj)
		if not (Obj:IsA("TextLabel") or Obj:IsA("TextButton")) then return end
		local Ok, Txt = pcall(function() return Obj.Text end)
		if not Ok or typeof(Txt) ~= "string" then return end
		if Txt:match("%d+%s*:%s*%d+") then
			local H, M = Functions.ParseArchivesClockText(Txt)
			if H then
				table.insert(State.CachedClockLabels, Obj)
			end
		end
	end
	pcall(function()
		if CurrentRooms then
			for _, Obj in CurrentRooms:GetDescendants() do
				ConsiderLabel(Obj)
			end
		end
	end)
	pcall(function()
		for _, Obj in LocalPlayer.PlayerGui:GetDescendants() do
			ConsiderLabel(Obj)
		end
	end)
end

Functions.GetArchivesClockHM = function()
	local State = Globals.DroneStampedeState

	-- A) Lighting.ClockTime (only if it moves ~1 game minute per real second)
	pcall(function()
		local CT = Services.Lighting.ClockTime
		local Now = tick()
		if typeof(CT) == "number" then
			if State.LastLightingTime ~= nil then
				local Dt = Now - State.LastLightingTick
				if Dt > 0.5 and Dt < 10 then
					local Dh = (CT - State.LastLightingTime) % 24
					if Dh > 12 then Dh = Dh - 24 end
					local Rate = math.abs(Dh) / Dt -- hour per real second, expect ~1/60 = 0.0167
					if Rate > 0.005 and Rate < 0.05 then
						State.LightingTrusted = true
					elseif Rate > 0.0001 then
						-- moving at wrong rate (e.g. day/night visuals), do not trust
						if Dt > 5 then State.LightingTrusted = false end
					end
				end
			end
			State.LastLightingTime = CT
			State.LastLightingTick = Now
			if State.LightingTrusted then
				local H = math.floor(CT)
				local M = math.floor((CT - H) * 60)
				if H >= 0 and H <= 23 and M >= 0 and M <= 59 then
					State._LightingHM_H = H
					State._LightingHM_M = M
				end
			end
		end
	end)
	if State.LightingTrusted and State._LightingHM_H ~= nil then
		return State._LightingHM_H, State._LightingHM_M, "Lighting"
	end

	-- A2) ArchivesClock (birincil kaynak): tum saatleri oku, stampede'e en yakin olani kullan
	local BestH, BestM, BestRem
	for _, Clock in State.CachedArchivesClocks do
		local Ok, CH, CM = pcall(Functions.ReadArchivesClockInstance, Clock)
		if Ok and CH and CM then
			local Rem = Functions.GetStampedeRemainingFromHM(CH, CM)
			if not BestRem or Rem < BestRem then
				BestH, BestM, BestRem = CH, CM, Rem
			end
		end
	end
	if BestH then
		return BestH, BestM, "ArchivesClock"
	end

	-- B) Cached time values
	for _, Obj in State.CachedTimeValues do
		local Ok, Result = pcall(function()
			if Obj:IsA("StringValue") then
				return Functions.ParseArchivesClockText(Obj.Value)
			elseif Obj:IsA("IntValue") or Obj:IsA("NumberValue") then
				local V = Obj.Value
				if typeof(V) ~= "number" then return nil end
				if V >= 0 and V <= 24 and V % 1 ~= 0 then
					-- float hours, e.g. 9.5 = 09:30
					local H = math.floor(V)
					local M = math.floor((V - H) * 60)
					return H, M
				elseif V >= 0 and V <= 24 then
					-- ambiguous 0-24 int, likely hour only; skip (no minutes)
					return nil
				elseif V > 24 and V <= 1440 then
					local H = math.floor(V / 60) % 24
					local M = math.floor(V % 60)
					return H, M
				end
				return nil
			end
			return nil
		end)
		if Ok and Result then
			local H, M = Result, nil
			-- pcall returns first return only; re-parse for M
			if typeof(H) == "number" then
				local H2, M2
				if Obj:IsA("StringValue") then
					H2, M2 = Functions.ParseArchivesClockText(Obj.Value)
				elseif Obj:IsA("NumberValue") or Obj:IsA("IntValue") then
					local V = Obj.Value
					if V > 24 and V <= 1440 then
						H2 = math.floor(V / 60) % 24
						M2 = math.floor(V % 60)
					elseif V >= 0 and V <= 24 and V % 1 ~= 0 then
						H2 = math.floor(V)
						M2 = math.floor((V - H2) * 60)
					end
				end
				if H2 then return H2, M2, "Value:" .. Obj:GetFullName() end
			end
		end
	end

	-- C) Cached clock labels (wall clocks / UI)
	for _, Label in State.CachedClockLabels do
		local Ok, Txt = pcall(function() return Label.Text end)
		if Ok and typeof(Txt) == "string" then
			local H, M = Functions.ParseArchivesClockText(Txt)
			if H then return H, M, "Label:" .. Label:GetFullName() end
		end
	end

	return nil
end

Functions.GetDroneStampedeCountdown = function()
	Functions.ScanStampedeClockSources()
	local H, M, Source = Functions.GetArchivesClockHM()
	if H then
		local Remaining, TargetHour = Functions.GetStampedeRemainingFromHM(H, M)
		return Remaining, TargetHour, string.format("%02d:%02d", H, M), Source
	end
	-- Teshis: ArchivesClock var ama okunamadiysa yapisini F9 konsola dok (bir kez)
	local St = Globals.DroneStampedeState
	if not St.ClockDebugNotified and St.CachedArchivesClocks and #St.CachedArchivesClocks > 0 then
		St.ClockDebugNotified = true
		pcall(function()
			local Clock = St.CachedArchivesClocks[1]
			local Attrs = {}
				pcall(function()
					for K, V in Clock:GetAttributes() do
						if #Attrs < 15 then table.insert(Attrs, K .. "=" .. tostring(V)) end
					end
				end)
			local Kids = {}
				pcall(function()
					for _, C in Clock:GetChildren() do
						if #Kids < 20 then table.insert(Kids, C.ClassName .. ":" .. C.Name) end
					end
				end)
			warn("[Abysall] ArchivesClock okunamadi, fallback sayaç kullaniliyor. Attrs: " .. table.concat(Attrs, ", ") .. " | Children: " .. table.concat(Kids, ", "))
		end)
	end
	-- Fallback: assume run started at 9:00, 12h cycle (720 min), targets at +480 (5:00) and +720 (9:00)
	local Elapsed = tick() - Globals.DroneStampedeState.RunStartTick -- 1 sec = 1 game min
	local CyclePos = Elapsed % 720
	local Remaining, TargetHour
	if CyclePos < 480 then
		Remaining = 480 - CyclePos
		TargetHour = 5
	else
		Remaining = 720 - CyclePos
		TargetHour = 9
	end
	return Remaining, TargetHour, nil, "FallbackTimer"
end

Library.OldNotify = Library.Notify
Library.Notify = function(Data, Body, Time)
	Functions.Notify({ Title = Body, Time = Time or 5 })
end

if not LocalPlayer.Character or not CurrentRooms:FindFirstChildOfClass("Model") then
	Functions.Notify({ Title = "Waiting for the game to load..." })
	while not LocalPlayer.Character or not CurrentRooms:FindFirstChildOfClass("Model") do
		task.wait()
	end
	-- sabit 4sn yerine MainUI gelene kadar bekle (gelince aninda devam, en fazla 4sn)
	local UIWaitStart = tick()
	while not LocalPlayer.PlayerGui:FindFirstChild("MainUI") and tick() - UIWaitStart < 4 do
		task.wait()
	end
end

if not RemotesFolder then
	if Services.ReplicatedStorage:FindFirstChild("EntityInfo") then
		RemotesFolder = Services.ReplicatedStorage:FindFirstChild("EntityInfo")
	elseif Services.ReplicatedStorage:FindFirstChild("Bricks") then
		RemotesFolder = Services.ReplicatedStorage:FindFirstChild("Bricks")
	end
end

if Floor == "Hotel" and RemotesFolder.Name == "Bricks" then
	Floor = "OldHotel"
end

if not LiveModifiers then
	LiveModifiers = Instance.new("Folder")
end

if not FloorReplicated then
	FloorReplicated = Instance.new("Folder")
end

local FakeEvents = {
	Screech = Instance.new("RemoteEvent"),
	Shade   = Instance.new("RemoteEvent"),
	A90     = Instance.new("RemoteEvent"),
	Surge   = Instance.new("RemoteEvent"),
}

FakeEvents.Screech.Name  = "Screech"
FakeEvents.Shade.Name    = "ShadeResult"
FakeEvents.A90.Name      = "A90"
FakeEvents.Surge.Name    = "SurgeRemote"

FakeEvents.Screech_Real = RemotesFolder:WaitForChild("Screech")
FakeEvents.Shade_Real   = RemotesFolder:WaitForChild("ShadeResult")
FakeEvents.A90_Real     = RemotesFolder:FindFirstChild("A90")
FakeEvents.Surge_Real   = RemotesFolder:FindFirstChild("SurgeRemote")

if RemotesFolder:FindFirstChild("FootstepRemoteThatWeNeed") then
    local RealRemote = RemotesFolder:FindFirstChild("FootstepRemoteThatWeNeed")
    RealRemote:Destroy()

    local FakeRemote = Instance.new("RemoteEvent", RemotesFolder)
    FakeRemote.Name = "FootstepRemoteThatWeNeed"
end

Globals.FogInstances = {}
Globals.FogConnections = {}
Globals.OldFog = Services.Lighting.FogEnd

Functions.ForgetFog = function(Object)
	local Connection = Globals.FogConnections[Object]
	if not Connection then return end
	Globals.FogConnections[Object] = nil
	Connection:Disconnect()
	local Pos = table.find(Connections, Connection)
	if Pos then table.remove(Connections, Pos) end
	local Index = table.find(Globals.FogInstances, Object)
	if Index then table.remove(Globals.FogInstances, Index) end
	pcall(function() Object.Density = Object:GetAttribute("Density_Old") end)
end
Functions.WatchFog = function(Object)
	if Unloaded or not Object:IsA("Atmosphere") or Globals.FogConnections[Object] then return end
	Object:SetAttribute("Density_Old", Object.Density)
	if ToggleOn("RemoveCameraFog") then Object.Density = 0 end
	local Connection = Object:GetPropertyChangedSignal("Density"):Connect(function()
		if Object.Density ~= 0 then Object:SetAttribute("Density_Old", Object.Density) end
		if ToggleOn("RemoveCameraFog") then Object.Density = 0 end
	end)
	Globals.FogConnections[Object] = Connection
	table.insert(Connections, Connection)
	table.insert(Globals.FogInstances, Object)
end
for _, Object in Services.Lighting:GetChildren() do Functions.WatchFog(Object) end
Connections.FogRemoved = Services.Lighting.DescendantRemoving:Connect(Functions.ForgetFog)

Globals.SeekNodesFolder = Instance.new("Folder", Services.Workspace)
Globals.SeekNodesFolder.Name = Abysall.ESPLibrary:GenerateRandomString()

Globals.RoomsNodesFolder = Instance.new("Folder", Services.Workspace)
Globals.RoomsNodesFolder.Name = Abysall.ESPLibrary:GenerateRandomString()

Functions.SendChat = function(Message)
	local Folder = Services.ReplicatedStorage:FindFirstChild("DefaultChatSystemEvents") or Instance.new("Folder")
	local Event = Folder:FindFirstChild("SayMessageRequest") or Instance.new("RemoteEvent")
	Event:FireServer(Message, "All")
	local Channel = (Services.TextChatService:FindFirstChild("TextChannels") and Services.TextChatService.TextChannels:FindFirstChild("RBXGeneral")) or Instance.new("TextChannel")
	Channel:SendAsync(Message)
end

Functions.IsCrouching = function()
	if Floor == "Fools" or Floor == "OldHotel" then
		return Character ~= nil and Character:GetAttribute("Crouching") == true
	end
	return CollisionPart ~= nil and CollisionPart.CollisionGroup == "PlayerCrouching"
end

Functions.GetInjuriesSpeed = function()
	return 0.075 * (Humanoid.MaxHealth - Humanoid.Health)
end

Functions.GetCurrentSpeed = function()
	local Speed = 15
	Speed += Character:GetAttribute("SpeedBoost") or 0
	Speed += Character:GetAttribute("SpeedBoostBehind") or 0
	Speed += Character:GetAttribute("SpeedBoostExtra") or 0
	Speed += (Floor == "Party" and 10 or 0)
	Speed += (LiveModifiers:FindFirstChild("PlayerFast") and 3 or 0)
	Speed += (LiveModifiers:FindFirstChild("PlayerFaster") and 6 or 0)
	Speed += (LiveModifiers:FindFirstChild("PlayerFastest") and 20 or 0)
	Speed -= (LiveModifiers:FindFirstChild("PlayerSlow") and 3 or 0)
	Speed -= (LiveModifiers:FindFirstChild("PlayerSlowHealth") and Functions.GetInjuriesSpeed() or 0)
	if Functions.IsCrouching() then
		if LiveModifiers:FindFirstChild("PlayerCrouchSlow") then
			Speed -= 8
		elseif LiveModifiers:FindFirstChild("PlayerSlow") then
			Speed -= 8
		else
			Speed -= 5
		end
	end
	return Speed
end

-- Server'in dogruladigi Collision parcalarini hedefe snap'lemek yerine
-- hiz limitli yumuşak takip: CFrame teleportlarinda tek karede imkansiz
-- delta gorunmez, "client teleporting" tetiklenmesi zorlasir.
Functions.SmoothMove = function(Part, TargetPos, Delta)
	if not Part or not TargetPos then return end
	if not (Toggles.AntiTeleport and ToggleOn("AntiTeleport")) then
		Part.Position = TargetPos
		return
	end
	local MaxStep = (Options.AntiTeleportSpeed and Options.AntiTeleportSpeed.Value or 40) * math.clamp(Delta or 0.016, 0, 0.1)
	local Offset = TargetPos - Part.Position
	local Dist = Offset.Magnitude
	if Dist <= MaxStep or Dist == 0 then
		Part.Position = TargetPos
	elseif Dist > MaxStep * 15 then
		-- Cok buyuk fark gizlenemez, geride kalip rubber-band yememek icin snap'le
		Part.Position = TargetPos
	else
		Part.Position = Part.Position + (Offset / Dist) * MaxStep
	end
end

Functions.GetMousePosition = function()
	if Library.IsMobile then
		return Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
	end
	local MouseLocation = Services.UserInputService:GetMouseLocation()
	return Vector2.new(MouseLocation.X, MouseLocation.Y)
end

Functions.FormatOxygen = function(Oxygen)
	return "Oxygen: " .. (math.floor(Oxygen * 10) / 10) .. "%"
end

Functions.IsHidePersistent = function()
	return Floor == "Mines"
		or Floor == "Ripple"
		or Floor == "Party"
		or LiveModifiers:FindFirstChild("HideLevel2") ~= nil
end

Functions.GetPlayerFromMouse = function(TargetPart, MaxDistance)
	local Closest
	local ClosestDistance = math.huge

	for _, Player in Services.Players:GetPlayers() do
		local Char = Player.Character
		if Char then
			local Target = Char:FindFirstChild(TargetPart)
			if Target then
				local Result = Camera:WorldToViewportPoint(Target.Position)
				local ScreenPos = Vector2.new(Result.X, Result.Y)
				local Distance = (Functions.GetMousePosition() - ScreenPos).Magnitude
				if Player.Name ~= LocalPlayer.Name and Distance < ClosestDistance and Distance < MaxDistance then
					Closest = Target
					ClosestDistance = Distance
				end
			end
		end
	end
	return Closest
end

local EntityDistances = {
	["RushMoving"]    = 85,
	["AmbushMoving"]  = 150,
	["A60"]           = 125,
	["A120"]          = 85,
	["GlitchRush"]    = 90,
	["GlitchAmbush"]  = 175,
	["BackdoorRush"]  = 85,
	["CustomEntity"]  = 85,
}

Functions.GetNearestEntity = function(CheckDisabled, List, UseRaycasting)
	local Nearest = { Distance = math.huge, Object = nil }

	for _, Entity in Services.Workspace:GetChildren() do
		if Entity and EntityDistances[Entity.Name] and Entity.PrimaryPart then
			local EntityData = Entities[Entity.Name]
			if not (List and List[EntityData.Alias]) then
				local Distance = LocalPlayer:DistanceFromCharacter(Entity.PrimaryPart.Position)
				if Distance < EntityDistances[Entity.Name] and Distance < Nearest.Distance then
					if not CheckDisabled or Entity:GetAttribute("Inactive") ~= true then
						Nearest.Distance = Distance
						Nearest.Object = Entity
					end
				end
			end
		end
	end
	return Nearest.Object
end

Functions.GetNearestFigure = function()
	local Nearest = { Distance = math.huge, Object = nil }
	local FigureNames = { FigureRig = true, FigureRagdoll = true, Figure = true }

	for _, Object in Objects.Entities do
		if Object:IsA("Model") and Object.PrimaryPart and FigureNames[Object.Name] then
			local Distance = LocalPlayer:DistanceFromCharacter(Object.PrimaryPart.Position)
			if Distance < Nearest.Distance and Distance < 25 then
				Nearest.Distance = Distance
				Nearest.Object = Object
			end
		end
	end
	return Nearest.Object
end

Functions.GetNearestHidingSpot = function()
	local Nearest = { Distance = math.huge, Object = nil }
	local LastHideSpot = Character:FindFirstChild("LastHideSpot")

	for _, Object in Objects.HidingSpots do
		if Object.PrimaryPart and Object:FindFirstChild("HidePrompt") then
			local Distance = LocalPlayer:DistanceFromCharacter(Object.PrimaryPart.Position)
			if Distance < Object.HidePrompt.MaxActivationDistance and Distance < Nearest.Distance then
				local Persistent = Functions.IsHidePersistent()
				if not Persistent or (LastHideSpot and LastHideSpot.Value ~= Object) or not LastHideSpot then
					Nearest.Distance = Distance
					Nearest.Object = Object
				end
			end
		end
	end
	return Nearest.Object
end

Functions.GetNearestTurnNode = function()
	local Nearest = { Distance = math.huge, Object = nil }

	for _, Node in Objects.SeekNodes do
		local Distance = LocalPlayer:DistanceFromCharacter(Node.Position)
		if Distance < Options.AutoSteerMinecartTurnDistance.Value and Distance < Nearest.Distance then
			Nearest.Distance = Distance
			Nearest.Object = Node
		end
	end
	return Nearest.Object
end

Functions.GetNearestDuckBoard = function()
	local Nearest = { Distance = math.huge, Object = nil }

	for _, Board in Objects.SeekDuckBoards do
		if Board.PrimaryPart then
			local Distance = LocalPlayer:DistanceFromCharacter(Board.PrimaryPart.Position)
			if Distance < Options.AutoSteerMinecartDuckDistance.Value and Distance < Nearest.Distance then
				Nearest.Distance = Distance
				Nearest.Object = Board
			end
		end
	end
	return Nearest.Object
end

Functions.GetCurrentAnchor = function()
	local AnchorCode = Globals.MainUI.AnchorHintFrame.AnchorCode.Text
	for _, Anchor in Objects.Objectives do
		if Anchor.Name == "MinesAnchor" and Anchor:FindFirstChild("Sign") then
			if Anchor.Sign.TextLabel.Text == AnchorCode then
				return Anchor
			end
		end
	end
end

Functions.GetMinecart = function()
	return Camera:FindFirstChild("MinecartRig") ~= nil
end

Functions.HasItem = function(Name, OnlyCharacter)
	if not OnlyCharacter and LocalPlayer.Backpack:FindFirstChild(Name) then
		return LocalPlayer.Backpack:FindFirstChild(Name)
	elseif Character:FindFirstChild(Name) then
		return Character:FindFirstChild(Name)
	end
end

Functions.GetFlyVelocity = function()
	if Humanoid.MoveDirection == Vector3.zero then
		return Humanoid.MoveDirection
	end
	local LookFlat = Vector3.new(Camera.CFrame.LookVector.X, 0, Camera.CFrame.LookVector.Z)
	local FlatFrame = CFrame.new(Camera.CFrame.Position, Camera.CFrame.Position + LookFlat)
	local Velocity = (Camera.CFrame * CFrame.new(FlatFrame:VectorToObjectSpace(Humanoid.MoveDirection))).Position - Camera.CFrame.Position
	if Velocity == Vector3.zero then
		return Velocity
	end
	return Velocity.Unit
end

Globals.PromptContainer = Instance.new("Folder")
Globals.PromptContainer.Name = "PromptContainer"
Globals.PromptContainer.Parent = GetHiddenContainer()

local ESPBlacklist = setmetatable({}, { __mode = "k" })
local RoomESPOptions = {}

-- MotorReplication yoksa/yendien adlandirilmissa patlamasin diye guvenli ates
Functions.FireMotor = function(...)
	local Args = { ... }
	local MR = RemotesFolder:FindFirstChild("MotorReplication")
	if MR then pcall(function() MR:FireServer(table.unpack(Args)) end) end
end

Functions.AddESP = function(ESPOptions, RoomBased)
	local Object = ESPOptions.Object

	-- Olu obje (odasi silinmis kapi/esya vs.): hayalet ESP olusmasin
	if Unloaded or not Object or not Object:IsDescendantOf(Services.Workspace) then
		return
	end

	if ESPBlacklist[Object] then
		return
	end

	if RoomBased then
		-- One room-change listener serves all room ESP; toggles no longer leave
		-- one Destroying closure and player listener behind for every re-add.
		RoomESPOptions[Object] = ESPOptions
		Functions.RefreshRoomESP(Object, ESPOptions)
	else
		Session.ESPLibrary:AddESP(ESPOptions)
	end
end

Functions.RemoveESP = function(Object)
	RoomESPOptions[Object] = nil
	local Conn = ESPConnections[Object]
	if Conn then
		Conn:Disconnect()
		ESPConnections[Object] = nil
		local Pos = table.find(Connections, Conn)
		if Pos then table.remove(Connections, Pos) end
	end
	Session.ESPLibrary:RemoveESP(Object)
end

Functions.BlacklistESP = function(Object)
	if not Unloaded and Object:IsDescendantOf(Services.Workspace) then ESPBlacklist[Object] = true end
end

Functions.RefreshRoomESP = function(Object, ESPOptions)
	if Unloaded or not Object:IsDescendantOf(Services.Workspace) then return end
	local Number = tonumber(LocalPlayer:GetAttribute("CurrentRoom"))
	local ObjectRoom = tonumber(Object:GetAttribute("ParentRoom"))
	local ESP = Session.ESPLibrary
	if Number and (ObjectRoom == Number or (table.find(Objects.Doors, Object) and ObjectRoom == Number + 1)) then
		ESP:AddESP(ESPOptions)
	else
		ESP:RemoveESP(Object)
	end
end

Functions.ForgetObjectESP = function(Object)
	-- Surviving streamed-out prompts must recover their original settings before
	-- their last tracked reference is removed, including false and zero values.
	if Object:IsA("ProximityPrompt") then Functions.RestoreRoomPrompt(Object) end
	Functions.RemoveESP(Object)
	local ESP = Session.ESPLibrary
	if ESP.ForgetESP then ESP:ForgetESP(Object) end
end

Functions.RestoreRoomPrompt = function(Prompt)
	for _, Property in ipairs({ "HoldDuration", "RequiresLineOfSight", "MaxActivationDistance" }) do
		local Original = Prompt:GetAttribute(Property .. "_Old")
		if Original ~= nil then pcall(function() Prompt[Property] = Original end) end
	end
end

Functions.UpdateESPColor = function(Object, Color)
	local Pending = RoomESPOptions[Object]
	if Pending then Pending.Color = Color end
	Session.ESPLibrary:UpdateObjectColor(Object, Color)
end

Functions.GetDoorNumber = function(Object)
	local DoorNumber = tonumber(Object.Parent.Name) or tonumber(Object.Parent.Parent.Name)
	if DoorNumber then
		DoorNumber = DoorNumber + 1
	end
	if Floor == "Mines" then
		DoorNumber = DoorNumber + 100
	end
	if Floor == "Backdoor" then
		DoorNumber = DoorNumber - 50
	end

	return tostring(DoorNumber)
end

Functions.GetLibraryCode = function()
	local Paper = Character:FindFirstChild("LibraryHintPaper")
		or Character:FindFirstChild("LibraryHintPaperHard")
		or LocalPlayer.Backpack:FindFirstChild("LibraryHintPaper")
		or LocalPlayer.Backpack:FindFirstChild("LibraryHintPaperHard")

	if Paper and Paper:FindFirstChild("UI") then
		local Code = {}
		local CodeLength = Floor == "Fools" and 10 or 5
		for I = 1, CodeLength do Code[I] = "_" end

		local HintChildren = LocalPlayer.PlayerGui.PermUI.Hints:GetChildren()
		local UIChildren = Paper.UI:GetChildren()

		for _, Hint in HintChildren do
			for _, UIChild in UIChildren do
				if Hint:IsA("ImageLabel") and UIChild:IsA("ImageLabel")
					and Hint.ImageRectOffset == UIChild.ImageRectOffset
					and Code[tonumber(UIChild.Name)]
				then
					Code[tonumber(UIChild.Name)] = Hint.TextLabel.Text
				end
			end
		end
		return table.concat(Code)
	end
	return Floor == "Fools" and "__________" or "_____"
end

Globals.UsedRandomCodes = {}
Functions.GetRandomCode = function()
    local CodeTemplate = Functions.GetLibraryCode()
    if not CodeTemplate then
        return nil
    end

    local NewCode
    local Tries = 0
    repeat
        NewCode = CodeTemplate:gsub("_", function()
            return tostring(math.random(0, 9))
        end)
        Tries = Tries + 1
    until not Globals.UsedRandomCodes[NewCode] or Tries >= 10

    Globals.UsedRandomCodes[NewCode] = true
    return NewCode
end

local Window = Library:CreateWindow({
	Title = "Abysall Hub",
	Footer = "dsc.gg/abysallhub",
	NotifySide = "Right",
	ShowCustomCursor = false,
	AutoShow = true,
	Center = true,
	TabPadding = 3,
	MenuFadeTime = 0,
	CornerRadius = 2,
})

Abysall.Interface.ApplyInfoTab(Window)

local Tabs = {
	General  = Window:AddTab("General", "house"),
	Exploits = Window:AddTab("Exploits", "shield"),
	Visuals  = Window:AddTab("Visuals", "eye"),
	Floors   = Window:AddTab("Floors", "earth"),
}

Groupboxes.General_Character = Tabs.General:AddLeftGroupbox("Character")
Groupboxes.General_Character:AddSlider("SpeedBoostSlider", {
	Text = "Speed Boost", Min = 0, Max = 100, Default = 0, Rounding = 0, Compact = true
})
Groupboxes.General_Character:AddToggle("SpeedBoostToggle", {
	Text = "Enable Speed Boost", Default = false, Tooltip = "Increases your walkspeed by the specified amount."
})
Groupboxes.General_Character:AddToggle("FlyToggle", {
	Text = "Fly", Default = false, Tooltip = "Allows you to freely fly around the map."
})
Toggles.FlyToggle:AddKeyPicker("FlyKeybind", {
	-- F oyunun kendi etkilesim tusu (item/nesne toplama). Fly F'e baglanirsa
	-- oyuncu item almaya basinca Fly acilip karakter uçuyor ve prompt'a
	-- basilamiyor. H (Hover) kullan.
	Text = "Fly", Default = "H", Mode = "Toggle", SyncToggleState = true
})
Groupboxes.General_Character:AddSlider("FlySpeed", {
	Text = "Fly Speed", Min = 0, Max = 115, Default = 20, Rounding = 0, Compact = true
})
Groupboxes.General_Character:AddDivider()
Groupboxes.General_Character:AddToggle("NoclipToggle", {
	Text = "Noclip", Default = false, Tooltip = "Allows your character to pass through solid objects."
})
Groupboxes.General_Character:AddToggle("NoclipBypassToggle", {
	Text = "Noclip Wall Bypass", Default = false,
	Tooltip = "Doors'un duvar kontrolunu atlar. Duvara girmeden once karakteri gokten (Bypass Height) atlayip duvarin arkasina indirir; boylece server karakteri duvar icinde gormez ve geri ulasmaz.",
})
Groupboxes.General_Character:AddSlider("NoclipBypassHeight", {
	Text = "Bypass Height", Min = 100, Max = 3000, Default = 1000, Rounding = 50, Compact = true
})
Groupboxes.General_Character:AddSlider("NoclipBypassReach", {
	Text = "Wall Reach", Min = 1, Max = 10, Default = 3, Rounding = 0, Compact = true
})
Groupboxes.General_Character:AddToggle("RemoveClosetDelay", {
	Text = "Remove Closet Delay", Default = false,
	Tooltip = "Removes the short window where you can't exit out of a closet after the animation finishes."
})
Groupboxes.General_Character:AddToggle("RemoveAcceleration", {
	Text = "Remove Acceleration", Default = false, Tooltip = "Prevents your character from sliding while moving."
})

local CustomPhysics

BindChange(Options.SpeedBoostSlider, function(Value)
	if RemotesFolder:FindFirstChild("Crouch") then
		RemotesFolder.Crouch:FireServer(Value and true or Functions.IsCrouching(), true)
	end
end)

Toggles.NoclipToggle:AddKeyPicker("NoclipKeybind", {
	Text = "Noclip", Default = "N", Mode = "Toggle", SyncToggleState = true
})
OnChange("RemoveAcceleration", function(Value)
	for Index, Old in PartProperties do
		Index.CustomPhysicalProperties = Value and CustomPhysics or Old
	end
end)

Groupboxes.General_Character:AddDivider()
Groupboxes.General_Character:AddToggle("EnableCharacterJump", {
	Text = "Enable Jumping", Default = false, Tooltip = "Allows your character to jump."
})
Groupboxes.General_Character:AddToggle("EnableCharacterSlide", {
	Text = "Enable Sliding", Default = false, Tooltip = "Allows your character to slide."
})
Groupboxes.General_Character:AddToggle("InfiniteJumps", {
	Text = "Infinite Jumps", Default = false, Tooltip = "Allows you to jump while in the air."
})

local OldJump = false
local OldSlide = false

OnChange("SpeedBoostToggle", function(Value)
	if Humanoid then
		Humanoid.WalkSpeed = Functions.GetCurrentSpeed() + (Value and Options.SpeedBoostSlider.Value or 0)
	end
end)
OnChange("EnableCharacterJump", function(Value)
	if Character then
		Character:SetAttribute("CanJump", Value and true or OldJump)
	end
end)
OnChange("EnableCharacterSlide", function(Value)
	if Character then
		Character:SetAttribute("CanSlide", Value and true or OldSlide)
	end
end)

Groupboxes.General_Self = Tabs.General:AddLeftGroupbox("Self")
Groupboxes.General_Self:AddToggle("DoorReachToggle", {
	Text = "Door Reach", Default = false, Tooltip = "Allows you to open doors from further away."
})
Groupboxes.General_Self:AddToggle("DisableIdleKick", {
	Text = "Disable Idle Kick", Default = false, Tooltip = "Prevents the kick from being idle for 20 minutes."
})
OnChange("DisableIdleKick", function(Value)
	if Functions.CheckCompatability({"getconnections"}) then
		for _, Conn in Abysall.Environment.getconnections(LocalPlayer.Idled) do
			if Value then Conn:Disable() else Conn:Enable() end
		end
	end
end)
Connections.Idled = LocalPlayer.Idled:Connect(function()
	if ToggleOn("DisableIdleKick") then
		Services.VirtualUser:CaptureController()
		Services.VirtualUser:ClickButton2(Vector2.new())
	end
end)

Groupboxes.General_Self:AddDivider()
Groupboxes.General_Self:AddSlider("PromptReachSlider", {
	Text = "Prompt Reach Multiplier", Min = 1, Max = 2, Default = 1, Rounding = 1, Compact = true
})
Groupboxes.General_Self:AddToggle("InstantPrompts", {
	Text = "Instant Prompts", Default = false, Tooltip = "Allows you to trigger all prompts instantly."
})
Groupboxes.General_Self:AddToggle("PromptClip", {
	Text = "Prompt Clip", Default = false, Tooltip = "Allows you to interact with prompts through walls."
})

Options.PromptReachSlider:OnChanged(function(Value)
	for _, Prompt in Objects.Prompts do
		Prompt.MaxActivationDistance = Prompt:GetAttribute("MaxActivationDistance_Old") * Value
	end
end)
OnChange("InstantPrompts", function(Value)
	Functions.RefreshInfinitePromptHolds()
end)
OnChange("PromptClip", function(Value)
	for _, Prompt in Objects.Prompts do
		Prompt.RequiresLineOfSight = Value and false or Prompt:GetAttribute("RequiresLineOfSight_Old")
	end
end)

Groupboxes.Self_Automation = Tabs.General:AddRightGroupbox("Automation")
Groupboxes.Self_Automation:AddToggle("AutoBreakerBox", {
	Text = "Auto Breaker Box", Default = false, Tooltip = "Automatically solves the breaker box."
})
Groupboxes.Self_Automation:AddDivider()
Groupboxes.Self_Automation:AddToggle("AutoPlay", {
	Text = "Auto Play", Default = false,
	Tooltip = "Kapi ilerletir, kilitler icin anahtar alir, 50. kapida kitaplari toplar ve kodu girer, 100. kapida breaker'i cozer.",
})
Groupboxes.Self_Automation:AddToggle("AutoSolveAnchors", {
	Text = "Auto Solve Anchors", Default = false,
	Tooltip = "Automatically enters the correct code into anchors when you are near them."
})
OnChange("AutoBreakerBox", function(Value)
	if Value and CurrentRooms:FindFirstChild("ElevatorBreaker", true) then
		if not Globals.BreakerBoxInteracted then
			if not Globals.BreakerBoxNotified then
				Functions.Notify({ Title = "Interact with the breaker box.", Body = "It will be automatically solved." })
				Globals.BreakerBoxInteracted = true
			end
		else
			RemotesFolder.EBF:FireServer()
		end
	end
end)

Groupboxes.Self_Automation:AddToggle("AutoHeartbeatMinigame", { Text = "Auto Heartbeat Minigame", Default = false, Tooltip = "Prevents the 'Figure' minigame from ever failing.", Disabled = not Functions.CheckCompatability({"hookmetamethod", "newcclosure", "getnamecallmethod"}), DisabledTooltip = Globals.IncompatibleMessage })
Groupboxes.Self_Automation:AddToggle("RansomFreeze", { Text = "Freeze on Ransom", Default = false, Tooltip = "Stops your movement when 'Ransom' appears in The Archives (it attacks movement, demands 500 gold). Restores speed after." })
Groupboxes.Self_Automation:AddDivider()
Groupboxes.Self_Automation:AddToggle("AutoUnlockPadlockToggle", {
	Text = "Auto Unlock Padlock", Default = false, Tooltip = "Automatically enters the code into the library padlock."
})
Groupboxes.Self_Automation:AddSlider("AutoUnlockPadlockSlider", {
	Text = "Unlock Distance", Min = 1, Max = 50, Default = 10, Rounding = 0, Compact = true
})
Groupboxes.Self_Automation:AddToggle("AutoLibraryGuessCode", {
	Text = "Guess Library Code", Default = false,
	Tooltip = "Attempts to guess the library code, but collecting some books is also necessary."
})
Groupboxes.Self_Automation:AddDivider()
Groupboxes.Self_Automation:AddToggle("AutoInteractToggle", {
	Text = "Auto Interact", Default = false, Tooltip = "Automatically triggers nearby prompts."
})
Toggles.AutoInteractToggle:AddKeyPicker("AutoInteractKeybind", {
	Text = "Auto Interact", Default = "R",
	Mode = Library.IsMobile and "Toggle" or "Hold", SyncToggleState = true
})
Groupboxes.Self_Automation:AddDropdown("AutoInteractIgnoreList", {
	Text = "Ignore List",
	Values = { "Glitch Fragments", "Jeff Items", "Dropped Items", "Currency", "Minecarts", "Locks", "Office Chairs", "Large Printers", "Vending Machines", "Seats", "Trash Cans" },
	Default = { "Glitch Fragments", "Jeff Items", "Dropped Items", "Office Chairs", "Large Printers", "Vending Machines", "Seats", "Trash Cans" },
	Multi = true, AllowNull = true
})
Groupboxes.Self_Automation:AddDivider()
Groupboxes.Self_Automation:AddToggle("AutoClosetToggle", {
	Text = "Auto Closet", Default = false,
	Tooltip = "Automatically hides in a nearby closet when an entity is near."
})
Toggles.AutoClosetToggle:AddKeyPicker("AutoClosetKeybind", {
	Text = "Auto Closet", Default = "Q", Mode = "Toggle", SyncToggleState = true
})
Groupboxes.Self_Automation:AddDropdown("AutoClosetEntityList", {
	Text = "Ignore List",
	Values = { "Rush", "Ambush", "Blitz", "A-60", "A-120", "AR0xMBUSH", "RNIUSHCG==" },
	Multi = true, AllowNull = true
})
Groupboxes.Self_Automation:AddToggle("SpectateEntityToggle", {
	Text = "Spectate Entity",
	Default = false,
	Tooltip = "Spectates the entity while auto hiding."
})
Groupboxes.Self_Automation:AddDropdown("SpecateEntityMode", {
	Values = {"Player to Entity", "Entity to Player"},
	Default = 1,
	AllowNull = true
})

Groupboxes.Self_Misc = Tabs.General:AddRightGroupbox("Miscellaneous")
Groupboxes.Self_Misc:AddButton({
	Text = "Play Again", Tooltip = "Makes you join a new run, click again to cancel.", DoubleClick = true,
	Func = function() RemotesFolder.PlayAgain:FireServer() end
})
Groupboxes.Self_Misc:AddButton({
	Text = "Return to Lobby", Tooltip = "Makes you teleport back to the lobby.", DoubleClick = true,
	Func = function() RemotesFolder.Lobby:FireServer() end
})
Groupboxes.Self_Misc:AddButton({
	Text = "Revive",
	Tooltip = "Makes you revive, if you have a revive and haven't already revived in this run.",
	DoubleClick = true,
	Func = function() RemotesFolder.Revive:FireServer() end
})
Groupboxes.Self_Misc:AddButton({
	Text = "Reset Character",
	Tooltip = "Kills your character on the server. (takes around 20 seconds if replicatesignal isn't supported)",
	DoubleClick = true,
	Func = function()
		Globals.SelfKilled = true
		if Functions.CheckCompatability({"replicatesignal"}) then
			Abysall.Environment.replicatesignal(LocalPlayer.Kill)
		else
			if RemotesFolder:FindFirstChild("Underwater") then
				RemotesFolder.Underwater:FireServer(true)
			else
				Humanoid.Health = 0
			end
		end
	end
})

Groupboxes.Exploits_Bypass = Tabs.Exploits:AddLeftGroupbox("Bypass")
Groupboxes.Exploits_Bypass:AddToggle("BypassGiggle",         { Text = "Bypass Giggle",           Default = false, Tooltip = "Prevents 'Giggle' from attacking you." })
Groupboxes.Exploits_Bypass:AddToggle("BypassDupe",           { Text = "Bypass Dupe",             Default = false, Tooltip = "Prevents you from open 'Dupe' fake doors." })
Groupboxes.Exploits_Bypass:AddToggle("BypassEyes",           { Text = "Bypass Eyes",             Default = false, Tooltip = "Prevents 'Eyes' from hurting you." })
Groupboxes.Exploits_Bypass:AddToggle("BypassLookman",        { Text = "Bypass Lookman",          Default = false, Tooltip = "Prevents 'Lookman' from hurting you." })
Groupboxes.Exploits_Bypass:AddToggle("BypassGloombatEggs",   { Text = "Bypass Gloombat Eggs",    Default = false, Tooltip = "Prevents taking damage from stepping on 'Gloombat' eggs." })
Groupboxes.Exploits_Bypass:AddToggle("BypassSeekObstructions", { Text = "Bypass Seek Obstructions", Default = false, Tooltip = "Prevents obstacles in the 'Seek' chase from harming you." })
Groupboxes.Exploits_Bypass:AddToggle("BypassVacuum",         { Text = "Bypass Vacuum",           Default = false, Tooltip = "Prevents you from falling into 'Vacuum' fake doors." })
Groupboxes.Exploits_Bypass:AddToggle("BypassKillbricks",     { Text = "Bypass Killbricks",       Default = false, Tooltip = "Prevents 'Lava' from hurting you." })
Groupboxes.Exploits_Bypass:AddToggle("BypassSeekingWall",    { Text = "Bypass Seeking Wall",     Default = false, Tooltip = "Prevents 'ScaryWall' from hurting you." })
Groupboxes.Exploits_Bypass:AddToggle("BypassSnare",          { Text = "Bypass Snare",            Default = false, Tooltip = "Prevents 'Snare' from trapping you." })
Groupboxes.Exploits_Bypass:AddToggle("BypassBanana",         { Text = "Bypass Banana",           Default = false, Tooltip = "Prevents 'Banana Peel' from slipping you up (sometimes doesn't work)." })
Groupboxes.Exploits_Bypass:AddToggle("BypassJeff",          { Text = "Bypass Jeff",             Default = false, Tooltip = "Prevents 'Jeff the Killer' from stabbing you (sometimes doesn't work)." })
Groupboxes.Exploits_Bypass:AddToggle("BypassCreak",         { Text = "Bypass Creak",            Default = false, Tooltip = "Disables touch on Creak's parts and reuses the Eyes view spoof while Creak is active. Camera is not moved." })
Groupboxes.Exploits_Bypass:AddToggle("BypassDrone",         { Text = "Bypass Drone",            Default = false, Tooltip = "Deletes the 'WalkedInto' remote inside 'Drones' models so touching them doesn't knock you down (stays deleted until rejoin)." })

local ProtectionSource = Abysall.FetchModules({
	RoomProtection = "https://raw.githubusercontent.com/arda201415/Abysall/refs/heads/main/Games/Doors/RoomProtection.luau",
}, "Preparing room protection", 0.9, 0.9).RoomProtection
local RoomProtection = Abysall.RunModule(ProtectionSource, "Doors/RoomProtection")({
	Workspace = Services.Workspace, Rooms = CurrentRooms, Player = LocalPlayer,
	LatestRoom = LatestRoom, IsOn = ToggleOn,
})
Abysall.RoomProtection = RoomProtection
Connections.RoomProtection = RoomProtection

local ResourceSource = Session.FetchModules({
	RoomResources = "https://raw.githubusercontent.com/arda201415/Abysall/refs/heads/main/Games/Doors/RoomResources.luau",
}, "Preparing room cleanup", 0.9, 0.9).RoomResources
RoomResources = Session.RunModule(ResourceSource, "Doors/RoomResources")({
	Workspace = Services.Workspace, Rooms = CurrentRooms, Player = LocalPlayer,
	RunService = Services.RunService, Objects = Objects, Connections = Connections,
	ForgetESP = Functions.ForgetObjectESP,
	IsCurrent = function() return not Unloaded and getgenv().Abysall == Session end,
})
Session.RoomResources = RoomResources
RoomResources:AddMap(ESPBlacklist)
RoomResources:AddMap(RoomESPOptions)
RoomResources:AddMap(Session.ESPLibrary.Objects)
RoomResources:AddMap(PartProperties)
Connections.RoomESPChanged = LocalPlayer:GetAttributeChangedSignal("CurrentRoom"):Connect(function()
	for Object, ESPOptions in pairs(RoomESPOptions) do
		Functions.RefreshRoomESP(Object, ESPOptions)
	end
	RoomResources:Sweep()
end)

local CreakModels = setmetatable({}, { __mode = "k" })
local CreakTouchState = setmetatable({}, { __mode = "k" })

local function IsCreakModel(Object)
	if typeof(Object) ~= "Instance" or not Object:IsA("Model") then return false end
	local Name = string.lower(Object.Name or "")
	return Name == "creak" or Name == "creek"
end

local function SetCreakTouch(Model, Disabled)
	if typeof(Model) ~= "Instance" then return end
	for _, Part in ipairs(Model:GetDescendants()) do
		if Part:IsA("BasePart") then
			if CreakTouchState[Part] == nil then
				CreakTouchState[Part] = Part.CanTouch
			end
			if Disabled then
				Part.CanTouch = false
			else
				Part.CanTouch = CreakTouchState[Part]
			end
		end
	end
end

local function TrackCreakModel(Object)
	if not IsCreakModel(Object) then return end
	CreakModels[Object] = true
	if ToggleOn("BypassCreak") then
		SetCreakTouch(Object, true)
	end
end

local function RestoreCreakModels()
	local Dead = {}
	for Model in pairs(CreakModels) do
		SetCreakTouch(Model, false)
		Dead[#Dead + 1] = Model
	end
	for _, Model in ipairs(Dead) do
		CreakModels[Model] = nil
	end
end

local function DisconnectStoredConnection(Key)
	local Connection = Connections[Key]
	if Connection then
		pcall(function() Connection:Disconnect() end)
		Connections[Key] = nil
	end
end

local function FindCreakModels()
	local Found = {}
	local function Add(Object)
		if IsCreakModel(Object) then
			Found[#Found + 1] = Object
		end
	end

	for _, Name in ipairs({ "Creak", "Creek" }) do
		Add(Services.Workspace:FindFirstChild(Name))
	end

	local LiveFolder = Services.Workspace:FindFirstChild("LiveEntities")
	if LiveFolder then
		for _, Name in ipairs({ "Creak", "Creek" }) do
			Add(LiveFolder:FindFirstChild(Name, true))
		end
	end
	return Found
end

local function FireCreakLookSpoof()
	if Floor == "Fools" or Floor == "OldHotel" then
		Functions.FireMotor(0, (Globals.SpoofOffset == 200 and 65 or -65), 0, false)
	else
		Functions.FireMotor(-650)
	end
end

local function IsCreakActive()
	for Model in pairs(CreakModels) do
		if Model.Parent then return true end
	end
	return Services.Workspace:FindFirstChild("Creak") ~= nil
		or Services.Workspace:FindFirstChild("Creek") ~= nil
end

local function ShouldSpoofCreakLook()
	return ToggleOn("BypassCreak") and IsCreakActive()
end

local function SetCreakConnections(Enabled)
	DisconnectStoredConnection("CreakBypassLoop")
	DisconnectStoredConnection("CreakWatcher")
	if not Enabled then return end

	local CreakAcc = 0
	Connections.CreakBypassLoop = Services.RunService.Heartbeat:Connect(function(Delta)
		if not ToggleOn("BypassCreak") then return end
		CreakAcc += Delta
		if CreakAcc < 0.25 then return end
		CreakAcc = 0
		local Dead = {}
		for Model in pairs(CreakModels) do
			if Model.Parent then
				SetCreakTouch(Model, true)
			else
				Dead[#Dead + 1] = Model
			end
		end
		for _, Model in ipairs(Dead) do
			CreakModels[Model] = nil
		end
	end)
	Connections.CreakWatcher = Services.Workspace.DescendantAdded:Connect(function(Descendant)
		if ToggleOn("BypassCreak") then
			TrackCreakModel(Descendant)
		end
	end)
end

OnChange("BypassGiggle", function() RoomProtection:Refresh() end)
OnChange("BypassDupe", function() RoomProtection:Refresh() end)
OnChange("BypassEyes", function(Value)
	if Value and Globals.IsEyes then
		if Floor == "Fools" or Floor == "OldHotel" then
			Functions.FireMotor(0, (Globals.SpoofOffset == 200 and 65 or -65), 0, false)
		else
			Functions.FireMotor(-650)
		end
	end
end)
OnChange("BypassLookman", function(Value)
	if Value and Globals.IsLookman then
		if Floor == "Fools" or Floor == "OldHotel" then
			Functions.FireMotor(0, (Globals.SpoofOffset == 200 and 65 or -65), 0, false)
		else
			Functions.FireMotor(-650)
		end
	end
end)
OnChange("BypassGloombatEggs", function() RoomProtection:Refresh() end)
OnChange("BypassSeekObstructions", function(Value)
	RoomProtection:Refresh()
	for _, Object in Objects.SeekBridges do
		Object.CanCollide = Value
		Object.Transparency = Value and 0 or 1
	end
end)
OnChange("BypassVacuum", function() RoomProtection:Refresh() end)
OnChange("BypassKillbricks", function() RoomProtection:Refresh() end)
OnChange("BypassSeekingWall", function() RoomProtection:Refresh() end)
OnChange("BypassSnare", function() RoomProtection:Refresh() end)
OnChange("BypassBanana", function() RoomProtection:Refresh() end)
OnChange("BypassJeff", function(Value)
	RoomProtection:Refresh()
	if not Value then return end
	for _, Object in Objects.Entities do
		if Object.Name == "JeffTheKiller" then
			local Humanoid = Object:FindFirstChildOfClass("Humanoid")
			if Humanoid then Humanoid.Health = 0 end
		end
	end
end)
OnChange("BypassCreak", function(Value)
	if Value then
		local Found = false
		for _, Object in ipairs(Objects.Entities) do
			if IsCreakModel(Object) then
				TrackCreakModel(Object)
				Found = true
			end
		end
		for _, Model in ipairs(FindCreakModels()) do
			TrackCreakModel(Model)
			Found = true
		end
		SetCreakConnections(true)
		if ShouldSpoofCreakLook() then
			FireCreakLookSpoof()
		end
		if not Found then
			Functions.Notify({ Title = "Creak bulunamadi; ciktiginda uygulanacak." })
		end
	else
		SetCreakConnections(false)
		RestoreCreakModels()
	end
end)
Functions.RemoveDroneWalkedInto = function(Model)
	pcall(function()
		if not Model or Model.Name ~= "Drones" then return end
		for _, Desc in Model:GetDescendants() do
			if Desc.Name == "WalkedInto" and (Desc:IsA("RemoteEvent") or Desc:IsA("RemoteFunction")) then
				Desc:Destroy()
			end
		end
	end)
end
OnChange("BypassDrone", function(Value)
	if not Value then return end
	pcall(function()
		for _, Obj in Services.Workspace:GetDescendants() do
			if Obj.Name == "Drones" and (Obj:IsA("Model") or Obj:IsA("Folder")) then
				Functions.RemoveDroneWalkedInto(Obj)
			end
		end
	end)
end)

-- Archives: saat / entity bastirma / cozumler
local function BringDroppedItems(Silent)
	local Drops = Services.Workspace:FindFirstChild("Drops")
	local HRP = Character and Character:FindFirstChild("HumanoidRootPart")
	if not Drops or not HRP then
		if not Silent then
			Functions.Notify({ Title = "Drops/Character yok." })
		end
		return false
	end
	for _, Item in ipairs(Drops:GetChildren()) do
		if Item:IsA("Model") then
			Item:PivotTo(HRP.CFrame)
		elseif Item:IsA("BasePart") then
			Item.CFrame = HRP.CFrame
		end
	end
	return true
end

Groupboxes.Archives_Misc = Tabs.Exploits:AddLeftGroupbox("Archives")
Groupboxes.Archives_Misc:AddToggle("BypassDronesStampede", { Text = "Stop Time / Anti Stampede", Default = false, Tooltip = "Saat remote'unu spam'leyerek stampede'i durdurur." })
Groupboxes.Archives_Misc:AddToggle("AntiRansom", { Text = "Anti Ransom", Default = false, Tooltip = "Ransom spawn olmaz." })
Groupboxes.Archives_Misc:AddToggle("AntiClosetTrash", { Text = "Anti Closet Trash", Default = false, Tooltip = "Binder/Shoe/Shelf cisimleri spawn olmaz." })
Groupboxes.Archives_Misc:AddToggle("BypassAlma", { Text = "Bypass Alma", Default = false, Tooltip = "Alma spawn olmaz." })
Groupboxes.Archives_Misc:AddToggle("AntiScribbles", { Text = "Bypass Scribbles", Default = false, Tooltip = "Scribbles'in uyari objesini siler." })
Groupboxes.Archives_Misc:AddToggle("BypassWater", { Text = "Bypass Electric Water", Default = false, Tooltip = "Elektrikli suyun hasarini onler." })
Groupboxes.Archives_Misc:AddToggle("ForgetMeNotSolver", { Text = "Forget Me Not Skipper", Default = false, Tooltip = "Forget Me Not odalarini otomatik gecer." })
Groupboxes.Archives_Misc:AddToggle("TpNextDoorToggle", { Text = "Auto Tp Next Door", Default = false, Tooltip = "Sirasiyla acik olmayan kapiya isinlanir." })
Groupboxes.Archives_Misc:AddButton({
	Text = "Tp Next Door",
	Tooltip = "Sonraki acik olmayan kapiya isinlanir.",
	Func = function()
		local Door = Functions.GetNextClosedDoor()
		if Door and Character then
			Character:PivotTo(Door:GetPivot())
		end
	end
})
Groupboxes.Archives_Misc:AddButton({
	Text = "Bring Dropped Items",
	Tooltip = "Yerdeki butun esyalari yanina toplar.",
	DoubleClick = false,
	Func = function()
		BringDroppedItems(false)
	end,
})
Groupboxes.Archives_Misc:AddToggle("AutoBringDroppedItems", {
	Text = "Auto Bring Dropped Items", Default = false,
	Tooltip = "Dusen esyalari otomatik yanina toplar.",
})
Groupboxes.Archives_Misc:AddSlider("AutoBringDroppedInterval", {
	Text = "Bring Araligi (sn)", Min = 0, Max = 10, Default = 1, Rounding = 1, Compact = true,
})

local BringAcc = 0
table.insert(Connections, Services.RunService.Heartbeat:Connect(function(Delta)
	if not ToggleOn("AutoBringDroppedItems") then
		BringAcc = 0
		return
	end
	local Interval = (Options.AutoBringDroppedInterval and Options.AutoBringDroppedInterval.Value) or 1
	BringAcc = BringAcc + Delta
	if Interval > 0 and BringAcc < Interval then return end
	BringAcc = 0
	BringDroppedItems(true)
end))

local DroneWalkedIntoParents, DroneMovedConn = {}, nil
local WaterParts, WaterConn = {}, nil
local ForgetRunning, ForgetProcessing, ForgetNotified = false, {}, {}
RoomResources:AddMap(DroneWalkedIntoParents)
RoomResources:AddMap(WaterParts)
RoomResources:AddMap(ForgetProcessing)
RoomResources:AddMap(ForgetNotified)
local TpNextDoorThread = nil

-- Mevcut ArchivesClock okuyucumuzu kullan (Functions.ScanStampedeClockSources)
local function ResolveClockRemote()
	local State = Globals.DroneStampedeState
	if not State then return nil end
	if not State.CachedArchivesClocks or #State.CachedArchivesClocks == 0 then
		pcall(function() Functions.ScanStampedeClockSources() end)
	end
	for _, Clock in ipairs(State.CachedArchivesClocks or {}) do
		if Clock and Clock:IsDescendantOf(game) then
			local Remote = Clock:FindFirstChild("LookedAtRemote", true)
			if Remote and Remote:IsA("RemoteEvent") then return Remote end
		end
	end
	return nil
end

OnChange("BypassDronesStampede", function(Value)
	if not Value then return end
	task.spawn(function()
		while ToggleOn("BypassDronesStampede") do
			local Remote = ResolveClockRemote()
			if Remote then pcall(function() Remote:FireServer() end) end
			task.wait(1)
		end
	end)
end)

OnChange("AntiRansom", function(Value)
	if not Value then return end
	local Conn = Services.Workspace.ChildAdded:Connect(function(Child)
		if ToggleOn("AntiRansom") and Child.Name == "Ransom" then
			pcall(function() Child:Destroy() end)
		end
	end)
	table.insert(Connections, Conn)
end)

OnChange("AntiClosetTrash", function(Value)
	if not Value then return end
	local Conn = Services.Workspace.ChildAdded:Connect(function(Child)
		if not ToggleOn("AntiClosetTrash") then return end
		local N = Child.Name
		if N:sub(1, 6) == "Binder" or N:sub(1, 4) == "Shoe" or N:sub(1, 5) == "Shelf" then
			pcall(function() Child:Destroy() end)
		end
	end)
	table.insert(Connections, Conn)
end)

OnChange("BypassAlma", function(Value)
	if Value then
		for _, Child in ipairs(Services.Workspace:GetChildren()) do
			if Child.Name == "Alma" then pcall(function() Child:Destroy() end) end
		end
		local Conn = Services.Workspace.ChildAdded:Connect(function(Child)
			if ToggleOn("BypassAlma") and Child.Name == "Alma" then
				pcall(function() Child:Destroy() end)
			end
		end)
		table.insert(Connections, Conn)
	end
end)

OnChange("AntiScribbles", function(Value)
	if not Value then return end
	local Conn = Services.Workspace.ChildAdded:Connect(function(Child)
		if ToggleOn("AntiScribbles") and Child.Name == "Scribbles" then
			local Warn = Child:FindFirstChild("IfYoureExploitingDeleteThis")
			if Warn then pcall(function() Warn:Destroy() end) end
		end
	end)
	table.insert(Connections, Conn)
end)

OnChange("BypassWater", function(Value)
	if Value then
		Functions.Notify({ Title = "PositionSpoof bunu bozar." })
		local function ProcessRoom(Room)
			if not tonumber(Room.Name) then return end
			task.wait(3)
			if not ToggleOn("BypassWater") or not RoomResources:IsAlive(Room) then return end
			local Water = Room:FindFirstChild("Water")
			if not Water or WaterParts[Water] then return end
			local Part = Instance.new("Part")
			Part.Name = "AbysallWaterBypass"
			Part.Anchored = true
			Part.CanCollide = true
			Part.CanTouch = false
			Part.CanQuery = false
			Part.Transparency = 0.25
			Part.Color = Color3.fromRGB(0, 150, 255)
			Part.Material = Enum.Material.ForceField
			if Water:IsA("BasePart") then
				Part.Size = Water.Size + Vector3.new(0, 0.5, 0)
				Part.CFrame = Water.CFrame * CFrame.new(0, 0.25, 0)
			elseif Water:IsA("Model") then
				local CF, Size = Water:GetBoundingBox()
				Part.Size = Size + Vector3.new(0, 0.5, 0)
				Part.CFrame = CF * CFrame.new(0, 0.25, 0)
			else
				Part.Size = Vector3.new(10, 1.5, 10)
				Part.CFrame = Water:GetPivot() * CFrame.new(0, 0.25, 0)
			end
			if Part.Size.Y > 3 then
				Part:Destroy()
				Functions.Notify({ Title = "Water Bypass kaldirildi: softlock." })
				return
			end
			Part.Parent = Room
			RoomResources:TrackInstance(Water, Part)
			WaterParts[Water] = Part
		end
		local Latest = tonumber(LatestRoom.Value) or 0
		for N = math.max(0, Latest - 4), Latest do
			local Room = CurrentRooms and CurrentRooms:FindFirstChild(tostring(N))
			if Room then RoomResources:Spawn(Room, ProcessRoom, Room) end
		end
		WaterConn = CurrentRooms.ChildAdded:Connect(function(Room)
			RoomResources:Spawn(Room, ProcessRoom, Room)
		end)
		Connections.WaterBypassConn = WaterConn
	else
		if WaterConn then pcall(function() WaterConn:Disconnect() end) WaterConn = nil end
		Connections.WaterBypassConn = nil
		for Water, Platform in pairs(WaterParts) do
			RoomResources:ReleaseInstance(Water, Platform)
		end
		table.clear(WaterParts)
	end
end)

Functions.GetNextClosedDoor = function()
	if not Character then return nil end
	local Start = tonumber(LatestRoom.Value) or 0
	local Best, BestNum = nil, math.huge
	for _, Obj in ipairs(Services.Workspace:GetDescendants()) do
		if Obj.Name == "Door" and Obj:IsA("Model") then
			local Open = Obj:GetAttribute("Open")
			if Open == false or Open == nil then
				local N = tonumber(Obj.Parent and Obj.Parent.Name)
				if N and N >= Start and N < BestNum then
					BestNum = N
					Best = Obj
				end
			end
		end
	end
	return Best
end

OnChange("TpNextDoorToggle", function(Value)
	if not Value then return end
	task.spawn(function()
		while ToggleOn("TpNextDoorToggle") do
			local Door = Functions.GetNextClosedDoor()
			if Door and Character then pcall(function() Character:PivotTo(Door:GetPivot()) end) end
			task.wait(0.15)
		end
	end)
end)

OnChange("ForgetMeNotSolver", function(Value)
	ForgetRunning = false
	table.clear(ForgetProcessing)
	table.clear(ForgetNotified)
	if not Value then return end
	ForgetRunning = true

	local function GetCharacter()
		return LocalPlayer.Character or LocalPlayer.CharacterAdded:Wait()
	end

	local function GetNextRoom(Number)
		while ForgetRunning do
			for N = Number + 1, Number + 5 do
				local Room = CurrentRooms and CurrentRooms:FindFirstChild(tostring(N))
				if Room then return Room end
			end
			task.wait(0.1)
		end
		return nil
	end

	local function FireLookAts(Room)
		for I = 1, 6 do
			local Obj = Room:FindFirstChild(tostring(I))
			local LookAt = Obj and Obj:FindFirstChild("LookAt")
			if LookAt then pcall(function() LookAt:FireServer() end) end
		end
	end

	local function Run(Room)
		if not ForgetRunning or ForgetProcessing[Room] then return end
		ForgetProcessing[Room] = true
		task.wait(2)
		if not ForgetRunning or not RoomResources:IsAlive(Room) or not Room:FindFirstChild("ForgetMeNotVineDoors", true) then
			ForgetProcessing[Room] = nil
			return
		end
		FireLookAts(Room)
		local NextRoom = GetNextRoom(tonumber(Room.Name) or 0)
		local Door = NextRoom and NextRoom:FindFirstChild("Door")
		if not NextRoom or not Door or Door:GetAttribute("Opened") == true then
			ForgetProcessing[Room] = nil
			return
		end
		if not Room:FindFirstChild(LocalPlayer.Name, true) then
			if not ForgetNotified[Room] then
				ForgetNotified[Room] = true
				Functions.Notify({ Title = "Once ilk ForgetMeNot kapisina gir." })
			end
			repeat task.wait() until Room:FindFirstChild(LocalPlayer.Name, true) or not ForgetRunning or not Room.Parent
		end
		if not ForgetRunning or Door:GetAttribute("Opened") == true then
			ForgetProcessing[Room] = nil
			return
		end
		local Hidden = Door:WaitForChild("Hidden", 10)
		if not Hidden then ForgetProcessing[Room] = nil return end
		task.wait(3)
		while ForgetRunning and NextRoom.Parent and Door:GetAttribute("Opened") ~= true do
			local Ch = GetCharacter()
			if Ch then
				if Hidden:IsA("BasePart") then
					Ch:PivotTo(Hidden.CFrame)
				elseif Hidden:IsA("Model") then
					Ch:PivotTo(Hidden:GetPivot())
				end
			end
			pcall(function() Door.ClientOpen:Fire() end)
			pcall(function() Door.ClientOpen:FireServer() end)
			task.wait()
		end
		if ForgetRunning and Door:GetAttribute("Opened") == true then
			local Ch = GetCharacter()
			if Ch then
				Ch:PivotTo(CFrame.new(0, -120, 0))
				Functions.Notify({ Title = "Takildiysan void'e atildin." })
			end
			ForgetNotified[Room] = nil
		end
		ForgetProcessing[Room] = nil
	end

	local function CheckRooms()
		local Latest = tonumber(LatestRoom.Value) or 0
		for N = math.max(0, Latest - 4), Latest do
			if not ForgetRunning then return end
			local Room = CurrentRooms and CurrentRooms:FindFirstChild(tostring(N))
			if Room and not ForgetProcessing[Room] then RoomResources:Spawn(Room, Run, Room) end
		end
	end

	local Conn = CurrentRooms.ChildAdded:Connect(function(Room)
		if not tonumber(Room.Name) then return end
		RoomResources:Spawn(Room, function()
			task.wait(2)
			if ForgetRunning and RoomResources:IsAlive(Room) then Run(Room) end
		end)
	end)
	table.insert(Connections, Conn)

	task.spawn(function()
		while ForgetRunning do
			CheckRooms()
			task.wait(2)
		end
	end)
	CheckRooms()
end)

Groupboxes.Exploits_BypassRight = Tabs.Exploits:AddRightGroupbox("Bypass")
Groupboxes.Exploits_BypassRight:AddToggle("DisableAnticheat", {
	Text = "Anticheat Bypass", Default = false,
	Tooltip = "Completely disables the anticheat, after interacting with a ladder."
})
Groupboxes.Exploits_BypassRight:AddToggle("VelocityManipulationToggle", {
	Text = "Velocity Manipulation", Default = false,
	Tooltip = "Moves your character forward slowly, mitigating the game's anti-noclip."
})
OnChange("DisableAnticheat", function(Value)
	if Globals.AnticheatDisabled == true and not Value then
		RemotesFolder.ClimbLadder:FireServer()
		Globals.AnticheatDisabled = false
	end
end)
Toggles.VelocityManipulationToggle:AddKeyPicker("VelocityManipulationKeybind", {
	Text = "Velocity Manipulation", Default = "V",
	Mode = "Toggle", SyncToggleState = true
})
Groupboxes.Exploits_BypassRight:AddDropdown("VelocityManipulationMode", {
	Values = {"Velocity", "Pivot"}, Text = "Manipulation Method",
	Default = 1,
})
Groupboxes.Exploits_BypassRight:AddSlider("VelocityManipulationSpeed", {
	Text = "Manipulation Speed", Min = 1, Max = 20, Default = 7, Rounding = 1, Compact = true,
})

Functions.StopVelocityManipulation = function()
	local Body = Globals.ManipulateBody
	if Body then
		Body.Velocity = Vector3.zero
		Body.Parent = nil
	end
end
Functions.StepVelocityManipulation = function(Delta)
	if not ToggleOn("VelocityManipulationToggle") or ToggleOn("FlyToggle")
		or not Character or Character ~= LocalPlayer.Character
		or not RootPart or RootPart.Parent ~= Character or RootPart.Anchored
		or not Humanoid or Humanoid.Parent ~= Character or Humanoid.Health <= 0
		or Character:GetAttribute("Hiding") or Character:GetAttribute("AnimatingClient") then
		Functions.StopVelocityManipulation()
		return
	end
	local Look = RootPart.CFrame.LookVector
	local Forward = Vector3.new(Look.X, 0, Look.Z)
	if Forward.Magnitude < 0.001 then Functions.StopVelocityManipulation(); return end
	Forward = Forward.Unit
	local Speed = math.clamp(tonumber(Options.VelocityManipulationSpeed.Value) or 7, 1, 20)
	local Method = Options.VelocityManipulationMode.Value
	if Method ~= "Velocity" and Method ~= "Pivot" then
		Functions.StopVelocityManipulation()
		return
	end
	local Body = Globals.ManipulateBody
	if not Body then
		Body = Instance.new("BodyVelocity")
		Body.Name = "AbysallVelocityManipulation"
		-- This mode disables collisions, so both methods must also hold altitude.
		Body.MaxForce = Vector3.new(9e9, 9e9, 9e9)
		Body.P = 50000
		Globals.ManipulateBody = Body
	end
	Body.Velocity = Method == "Velocity" and Forward * Speed or Vector3.zero
	Body.Parent = RootPart
	if Method == "Pivot" then
		local Step = Forward * Speed * math.clamp(tonumber(Delta) or 0, 0, 0.1)
		Character:PivotTo(Character:GetPivot() + Step)
	end
end
OnChange("VelocityManipulationToggle", function(Value)
	if not Value then Functions.StopVelocityManipulation() end
end)
-- Movement must not depend on the unrelated UI/effect work in MainHandler.
Connections.VelocityManipulation = Services.RunService.Heartbeat:Connect(Functions.StepVelocityManipulation)
Groupboxes.Exploits_BypassRight:AddToggle("AntiTeleport", {
	Text = "Anti-Teleport Spoof", Default = false,
	Tooltip = "Server'in dogruladigi Collision parcalarini snap'lemek yerine hiz limitli takip ettirir. Noclip / teleport flag'ini zorlastirir."
})
Groupboxes.Exploits_BypassRight:AddSlider("AntiTeleportSpeed", {
	Text = "Spoof Max Speed", Min = 10, Max = 200, Default = 40, Rounding = 0, Compact = true,
})

Groupboxes.Exploits_BypassRight:AddDivider()
Groupboxes.Exploits_BypassRight:AddToggle("InfiniteItemsToggle", {
	Text = "Infinite Items", Default = false,
	Tooltip = "Attempts to retain selected tools during lock use. Starts use while equipped and keeps a short guard with Instant Prompts.",
	Disabled = not Functions.CheckCompatability({"fireproximityprompt"}),
	DisabledTooltip = Globals.IncompatibleMessage
})
Groupboxes.Exploits_BypassRight:AddDropdown("InfiniteItemsList", {
	Text = "Item List",
	Values = { "Lockpicks", "Skeleton Key", "Shears", "Multitool", "Key Jewelry" },
	Multi = true, AllowNull = true,
	Disabled = not Functions.CheckCompatability({"fireproximityprompt"}),
	DisabledTooltip = Globals.IncompatibleMessage
})
OnChange("InfiniteItemsToggle", function(Value)
	if not Value and Functions.InfiniteItems then Functions.InfiniteItems:Cancel(true) end
	Functions.RefreshInfinitePromptHolds()
end)
BindChange(Options.InfiniteItemsList, function()
	if Functions.InfiniteItems then Functions.InfiniteItems:Cancel(true) end
	Functions.RefreshInfinitePromptHolds()
end)

Groupboxes.Exploits_BypassRight:AddDivider()
Groupboxes.Exploits_BypassRight:AddToggle("PositionSpoof", {
	Text = "Position Spoof", Default = false,
	Tooltip = "Makes your character appear underground on the server, protecting you from rush-like entities."
})
Groupboxes.Exploits_BypassRight:AddToggle("CrouchSpoof", {
	Text = "Crouch Spoof", Default = false, Tooltip = "Makes the game think you are always crouching."
})
local PositionSpoofState
Functions.RestorePositionSpoof = function()
	local State = PositionSpoofState
	if not State then return end
	PositionSpoofState = nil
	if State.Applied then
		if State.Root.Parent == State.Character then
			pcall(function() State.Root.CFrame = State.Root.CFrame * CFrame.new(0, 2.346, 0) end)
		end
		if State.Humanoid.Parent == State.Character then
			pcall(function() State.Humanoid.HipHeight = State.HipHeight end)
		end
	end
	if State.Joint and not State.JointUnsupported then
		pcall(function() State.Joint.C1 = State.OriginalC1 end)
	end
end
Functions.ApplyPositionSpoof = function(Value)
	if Value ~= true then Functions.RestorePositionSpoof(); return true end
	local Previous = PositionSpoofState
	if Previous and (Previous.Character ~= LocalPlayer.Character or Previous.Root ~= RootPart
		or Previous.Humanoid ~= Humanoid or Previous.Root.Parent ~= Previous.Character
		or Previous.Humanoid.Parent ~= Previous.Character) then
		Functions.RestorePositionSpoof()
	end
	if Floor == "Fools" or Floor == "OldHotel" then return false end
	if not RootPart or not RootPart.Parent or not Humanoid or not Humanoid.Parent then return false end
	if not Character or Character ~= LocalPlayer.Character then return false end
	if RootPart.Parent ~= Character or Humanoid.Parent ~= Character then return false end
	if not PositionSpoofState then
		PositionSpoofState = { Root = RootPart, Humanoid = Humanoid, Character = Character, Applied = false }
	end
	local State = PositionSpoofState
	if not State.Applied then
		State.HipHeight = Humanoid.HipHeight
		RootPart.CFrame = RootPart.CFrame * CFrame.new(0, -2.346, 0)
		State.Applied = true
		local Crouch = RemotesFolder:FindFirstChild("Crouch")
		if Crouch then Crouch:FireServer(true, true) end
	end
	if PositionSpoofState ~= State then return false end
	Humanoid.HipHeight = 0.05
	Functions.ApplyPositionSpoofJoint()
	return true
end
Functions.ApplyPositionSpoofJoint = function()
	if Floor == "Fools" or Floor == "OldHotel" or not Character then return end
	local Torso = Character:FindFirstChild("LowerTorso")
	local Joint = Torso and Torso:FindFirstChild("Root")
	if not Joint or not Joint:IsA("JointInstance") then return end
	local State = PositionSpoofState
	if not State then return end
	if State.Joint ~= Joint then
		if State.Joint and not State.JointUnsupported then
			pcall(function() State.Joint.C1 = State.OriginalC1 end)
		end
		State.Joint, State.OriginalC1, State.JointUnsupported = Joint, Joint.C1, false
	end
	if State.JointUnsupported then return end
	local Desired = State.OriginalC1 * CFrame.new(0, -2.346, 0)
	if Joint.C1 == Desired then return end
	local Ok, Err = pcall(function() Joint.C1 = Desired end)
	if not Ok then
		State.JointUnsupported = true
		warn("[Abysall] Position Spoof joint update failed: " .. tostring(Err))
	end
end
OnChange("PositionSpoof", Functions.ApplyPositionSpoof)
Toggles.PositionSpoof:AddKeyPicker("PositionSpoof", {
	Text = "Position Spoof", Default = "B", Mode = "Toggle", SyncToggleState = true
})
Connections.PositionSpoofGuard = Services.RunService.Heartbeat:Connect(function()
	Functions.ApplyPositionSpoof(ToggleOn("PositionSpoof"))
end)
OnChange("CrouchSpoof", function(Value)
	if RemotesFolder:FindFirstChild("Crouch") then
		RemotesFolder.Crouch:FireServer(Value and true or Functions.IsCrouching(), true)
	end
end)

Groupboxes.Exploits_Remove = Tabs.Exploits:AddRightGroupbox("Remove")
Groupboxes.Exploits_Remove:AddToggle("RemoveScreech", { Text = "Remove Screech",  Default = false, Tooltip = "Prevents 'Screech' from spawning." })
Groupboxes.Exploits_Remove:AddToggle("RemoveHalt",    { Text = "Remove Halt",     Default = false, Tooltip = "Prevents 'Halt' from spawning." })
Groupboxes.Exploits_Remove:AddToggle("RemoveA90",     { Text = "Remove A-90",     Default = false, Tooltip = "Prevents 'A-90' from spawning." })
Groupboxes.Exploits_Remove:AddToggle("RemoveDread",   { Text = "Remove Dread",    Default = false, Tooltip = "Prevents 'Dread' from spawning." })
Groupboxes.Exploits_Remove:AddToggle("RemoveSurge", { Text = "Remove Surge", Default = false, Tooltip = "Prevents 'Surge' from spawning."})
Groupboxes.Exploits_Remove:AddDivider()
Groupboxes.Exploits_Remove:AddToggle("NoScreechDamage", { Text = "No Screech Damage", Default = false, Tooltip = "Prevents 'Screech' from hurting you." })
Groupboxes.Exploits_Remove:AddToggle("NoHaltDamage",    { Text = "No Halt Damage",    Default = false, Tooltip = "Prevents 'Halt' from hurting you." })
Groupboxes.Exploits_Remove:AddToggle("NoA90Damage",     { Text = "No A-90 Damage",    Default = false, Tooltip = "Prevents 'A-90' from hurting you." })
Groupboxes.Exploits_Remove:AddToggle("NoSurgeDamage",   { Text = "No Surge Damage",   Default = false, Tooltip = "Prevents 'Surge' from hurting you." })

OnChange("NoScreechDamage", function(Value)
	if Value then
		FakeEvents.Screech.Parent = RemotesFolder
		FakeEvents.Screech_Real.Parent = nil
	else
		FakeEvents.Screech_Real.Parent = RemotesFolder
		FakeEvents.Screech.Parent = nil
	end
end)
OnChange("NoHaltDamage", function(Value)
	if Value then
		FakeEvents.Shade.Parent = RemotesFolder
		FakeEvents.Shade_Real.Parent = nil
	else
		FakeEvents.Shade_Real.Parent = RemotesFolder
		FakeEvents.Shade.Parent = nil
	end
end)
OnChange("NoA90Damage", function(Value)
	if RemotesFolder:FindFirstChild("A90") then
		if Value then
			FakeEvents.A90.Parent = RemotesFolder
			FakeEvents.A90_Real.Parent = nil
		else
			FakeEvents.A90_Real.Parent = RemotesFolder
			FakeEvents.A90.Parent = nil
		end
	end
end)
OnChange("NoSurgeDamage", function(Value)
	if RemotesFolder:FindFirstChild("SurgeRemote") then
		if Value then
			FakeEvents.Surge.Parent = RemotesFolder
			FakeEvents.Surge_Real.Parent = nil
		else
			FakeEvents.Surge_Real.Parent = RemotesFolder
			FakeEvents.Surge.Parent = nil
		end
	end
end)

local Modules = {}

OnChange("RemoveScreech", function(Value)
	Modules.Screech.Name = Value and "Screech_Disabled" or "Screech"
	if Modules.GlitchScreech then
		Modules.GlitchScreech.Name = Value and "GlitchScreech_Disabled" or "GlitchScreech"
	end
end)
OnChange("RemoveHalt", function(Value)
	Modules.Shade.Name = Value and "Shade_Disabled" or "Shade"
end)
OnChange("RemoveA90", function(Value)
	if Modules.A90 then
		Modules.A90.Name = Value and "A90_Disabled" or "A90"
	end
end)
OnChange("RemoveDread", function(Value)
	if Modules.Dread then
		Modules.Dread.Name = Value and "Dread_Disabled" or "Dread"
	end
end)
OnChange("RemoveSurge", function(Value)
	if Globals.SurgeFrame then
		Globals.SurgeFrame.Name = (Value and "SurgeVignette_Disabled" or "SurgeVignette")
	end
end)

Groupboxes.Exploits_Audio = Tabs.Exploits:AddLeftGroupbox("Audio")
Globals.JamMuffle = Services.SoundService:WaitForChild("Main"):FindFirstChild("Jamming") or Instance.new("EqualizerSoundEffect")

Groupboxes.Exploits_Audio:AddToggle("RemoveFootstepSounds",    { Text = "Remove Footstep Sounds",    Default = false, Tooltip = "Removes the sounds when walking." })
Groupboxes.Exploits_Audio:AddToggle("RemoveJamminMusic",       { Text = "Remove Jammin Music",       Default = false, Tooltip = "Removes the music and muffle effect from the 'Jammin' modifier." })
Groupboxes.Exploits_Audio:AddToggle("RemoveInteractingSounds", { Text = "Remove Interacting Sounds", Default = false, Tooltip = "Removes the sounds when interacting with proximity prompts." })

OnChange("RemoveJamminMusic", function(Value)
	local function Apply()
		if not Globals.MainUI then return false end
		local Initiator = Globals.MainUI:FindFirstChild("Initiator")
		local MainGame = Initiator and Initiator:FindFirstChild("Main_Game")
		local Health = MainGame and MainGame:FindFirstChild("Health")
		local Jam = Health and Health:FindFirstChild("Jam")
		if not Jam then return false end
		Jam.Volume = Value and 0 or 0.45
		Globals.JamMuffle.Enabled = LiveModifiers:FindFirstChild("Jammin") and not Value or false
		return true
	end
	if not Apply() and Value then
		task.delay(3, function()
			if Toggles.RemoveJamminMusic and ToggleOn("RemoveJamminMusic") then Apply() end
		end)
	end
end)
OnChange("RemoveInteractingSounds", function(Value)
	local function Apply()
		if not Globals.MainUI then return false end
		local Initiator = Globals.MainUI:FindFirstChild("Initiator")
		local MainGame = Initiator and Initiator:FindFirstChild("Main_Game")
		local PS = MainGame and MainGame:FindFirstChild("PromptService")
		if not PS then return false end
		local Triggered = PS:FindFirstChild("Triggered")
		local Holding = PS:FindFirstChild("Holding")
		local Notification = PS:FindFirstChild("Notification")
		if Triggered then Triggered.Volume = Value and 0 or 0.04 end
		if Holding then Holding.Volume = Value and 0 or 0.1 end
		if Notification then Notification.Volume = Value and 0 or 0.03 end
		local Reminder = MainGame:FindFirstChild("Reminder")
		local Caption = Reminder and Reminder:FindFirstChild("Caption")
		if Caption then Caption.Volume = Value and 0 or 0.1 end
		return true
	end
	if not Apply() and Value then
		task.delay(3, function()
			if Toggles.RemoveInteractingSounds and ToggleOn("RemoveInteractingSounds") then Apply() end
		end)
	end
end)

Groupboxes.Visuals_LeftTab = Tabs.Visuals:AddLeftTabbox("Camera / Effects")
Groupboxes.Visuals_Camera = Groupboxes.Visuals_LeftTab:AddTab("Camera")
Groupboxes.Visuals_Camera:AddToggle("AmbientToggle", { Text = "Ambient", Default = false, Tooltip = "Changes the lighting color to the specified value." })
Groupboxes.Visuals_Camera:AddSlider("FieldOfView", { Text = "Field of View", Min = 1, Max = 120, Default = 70, Rounding = 0 })
Groupboxes.Visuals_Camera:AddDivider()
Groupboxes.Visuals_Camera:AddToggle("RemoveCameraShake", {
	Text = "Remove Camera Shake", Default = false, Tooltip = "Prevents the camera from shaking.",
	Disabled = not Functions.CheckCompatability({"require"}), DisabledTooltip = Globals.IncompatibleMessage
})
Groupboxes.Visuals_Camera:AddToggle("RemoveCameraBobbing", {
	Text = "Remove Camera Bobbing", Default = false, Tooltip = "Prevents the camera from bobbing when moving.",
	Disabled = not Functions.CheckCompatability({"require"}), DisabledTooltip = Globals.IncompatibleMessage
})
Groupboxes.Visuals_Camera:AddToggle("RemoveCutscenes", { Text = "Remove Cutscenes", Default = false, Tooltip = "Removes all non-necessary cutscenes." })
Groupboxes.Visuals_Camera:AddToggle("RemoveCameraFog", { Text = "Remove Fog", Default = false, Tooltip = "Removes all fog effects from the camera." })
Groupboxes.Visuals_Camera:AddDivider()
Groupboxes.Visuals_Camera:AddToggle("ThirdPersonToggle", { Text = "Third Person", Default = false, Tooltip = "Zooms out your camera, allowing you to see your character from behind." })
Toggles.ThirdPersonToggle:AddKeyPicker("ThirdPersonKeybind", { Text = "Third Person", Default = "T", Mode = "Toggle", SyncToggleState = true })
Groupboxes.Visuals_Camera:AddSlider("ThirdPersonOffsetX", { Text = "X Offset", Min = -10, Max = 10, Default = 1.5, Rounding = 1, Compact = true })
Groupboxes.Visuals_Camera:AddSlider("ThirdPersonOffsetY", { Text = "Y Offset", Min = -10, Max = 10, Default = 1,   Rounding = 1, Compact = true })
Groupboxes.Visuals_Camera:AddSlider("ThirdPersonOffsetZ", { Text = "Z Offset", Min = -10, Max = 10, Default = 5,   Rounding = 1, Compact = true })
Groupboxes.Visuals_Camera:AddToggle("ThirdPersonWallCheck", { Text = "Wall Check", Default = false, Tooltip = "Prevents third person from going through walls." })
Groupboxes.Visuals_Camera:AddDivider()
Groupboxes.Visuals_Camera:AddToggle("ViewmodelOffsetToggle", {
	Text = "Viewmodel Offset", Default = false, Tooltip = "Changes the offset of your viewmodel while holding an item.",
	Disabled = not Functions.CheckCompatability({"require"}), DisabledTooltip = Globals.IncompatibleMessage
})
Groupboxes.Visuals_Camera:AddSlider("ViewmodelOffsetX", { Text = "X Offset", Min = -10, Max = 10, Default = 0, Rounding = 1, Compact = true, Disabled = not Functions.CheckCompatability({"require"}), DisabledTooltip = Globals.IncompatibleMessage })
Groupboxes.Visuals_Camera:AddSlider("ViewmodelOffsetY", { Text = "Y Offset", Min = -10, Max = 10, Default = 0, Rounding = 1, Compact = true, Disabled = not Functions.CheckCompatability({"require"}), DisabledTooltip = Globals.IncompatibleMessage })
Groupboxes.Visuals_Camera:AddSlider("ViewmodelOffsetZ", { Text = "Z Offset", Min = -10, Max = 10, Default = 0, Rounding = 1, Compact = true, Disabled = not Functions.CheckCompatability({"require"}), DisabledTooltip = Globals.IncompatibleMessage })

Toggles.AmbientToggle:AddColorPicker("AmbientColor", { Text = "Ambient", Default = Color3.fromRGB(255, 255, 255), Transparency = 0 })
OnChange("AmbientToggle", function(Value)
	-- Config yuklenirken oda henuz yoksa FindFirstChild nil doner
	local Room = CurrentRooms and CurrentRooms:FindFirstChild(tostring(LocalPlayer:GetAttribute("CurrentRoom")))
	local OldAmbient = Room and Room:GetAttribute("Ambient") or Services.Lighting.Ambient
	Services.TweenService:Create(Services.Lighting, TweenInfo.new(0.2, Enum.EasingStyle.Exponential), {
		Ambient = Value and Options.AmbientColor.Value or OldAmbient
	}):Play()
end)

local Main_Game
local ClientModules

OnChange("RemoveCameraBobbing", function(Value)
	if Main_Game then Main_Game.spring.Speed = Value and 9e9 or 8 end
end)
OnChange("RemoveCameraFog", function(Value)
	Services.Lighting.FogEnd = Value and 10000000 or Globals.OldFog
	for _, Object in Globals.FogInstances do
		Object.Density = Value and 0 or Object:GetAttribute("Density_Old")
	end
end)
OnChange("RemoveCutscenes", function(Value)
    local function Apply()
        if not Globals.MainUI then return false end
        local Initiator = Globals.MainUI:FindFirstChild("Initiator")
        local MainGame = Initiator and Initiator:FindFirstChild("Main_Game")
        local RemoteListener = MainGame and MainGame:FindFirstChild("RemoteListener")
        local Cutscenes = RemoteListener and RemoteListener:FindFirstChild("Cutscenes")
        if not Cutscenes then return false end
        for _, Object in pairs(Cutscenes:GetChildren()) do
            if table.find(CutsceneNames, Object.Name) and Object:IsA("ModuleScript") or table.find(CutsceneNames, Object:GetAttribute("OriginalName")) and Object:IsA("ModuleScript") then
                Object.Name = (Value and Object.Name .. "_Disabled" or Object:GetAttribute("OriginalName"))
            end
        end
        for _, Object in pairs(FloorReplicated:GetChildren()) do
            if table.find(CutsceneNames, Object.Name) and Object:IsA("ModuleScript") or table.find(CutsceneNames, Object:GetAttribute("OriginalName")) and Object:IsA("ModuleScript") then
                Object.Name = (Value and Object.Name .. "_Disabled" or Object:GetAttribute("OriginalName"))
            end
        end
        return true
    end
    if not Apply() and Value then
        task.delay(3, function()
            if Toggles.RemoveCutscenes and ToggleOn("RemoveCutscenes") then Apply() end
        end)
    end
end)

Groupboxes.Visuals_Effects = Groupboxes.Visuals_LeftTab:AddTab("Effects")
Groupboxes.Visuals_Effects:AddToggle("TransparentHidingSpotsToggle", { Text = "Transparent Hiding Spots", Default = false, Tooltip = "Makes a hiding spot transparent when you enter it." })
Groupboxes.Visuals_Effects:AddSlider("TransparentHidingSpotsSlider", { Text = "Transparency", Min = 0, Max = 1, Default = 0.5, Rounding = 2, Compact = true })

local function ApplyHidingTransparency(Value, SliderValue)
	for _, Object in Objects.HidingSpots do
		local IsHiding = false
		for _, Child in Object:GetDescendants() do
			if Child.Name == "HiddenPlayer" and Child.Value == Character then
				IsHiding = true
				break
			end
		end
		for _, Part in Object:GetDescendants() do
			if Part:IsA("BasePart") and Part:GetAttribute("Transparency_Old") then
				Services.TweenService:Create(Part, TweenInfo.new(0.25, Enum.EasingStyle.Linear), {
					Transparency = (Value and IsHiding) and SliderValue or Part:GetAttribute("Transparency_Old")
				}):Play()
			end
		end
	end
end

OnChange("TransparentHidingSpotsToggle", function(Value)
	ApplyHidingTransparency(Value, Options.TransparentHidingSpotsSlider.Value)
end)
Options.TransparentHidingSpotsSlider:OnChanged(function(Value)
	ApplyHidingTransparency(ToggleOn("TransparentHidingSpotsToggle"), Value)
end)

Groupboxes.Visuals_Effects:AddDivider()
Groupboxes.Visuals_Effects:AddToggle("DisableGlitchJumpscare",   { Text = "Disable Glitch Jumpscare",   Default = false, Tooltip = "Disables the jumpscare from 'Glitch'" })
Groupboxes.Visuals_Effects:AddToggle("DisableTimothyJumpscare",  { Text = "Disable Timothy Jumpscare",  Default = false, Tooltip = "Disables the jumpscare from 'Timothy'" })
Groupboxes.Visuals_Effects:AddToggle("DisableVoidJumpscare",     { Text = "Disable Void Jumpscare",     Default = false, Tooltip = "Disables the jumpscare from 'Void'" })
Groupboxes.Visuals_Effects:AddDivider()
Groupboxes.Visuals_Effects:AddToggle("DisableHideVignette",      { Text = "Disable Hide Vignette",      Default = false, Tooltip = "Disables the hiding screen effect." })
Groupboxes.Visuals_Effects:AddToggle("DisableFiredampEffect",    { Text = "Disable Firedamp Effect",    Default = false, Tooltip = "Disables the firedamp screen effect." })
Groupboxes.Visuals_Effects:AddToggle("DisableEntityJumpscares",  { Text = "Disable Entity Jumpscares",  Default = false, Tooltip = "Disables jumpscares from entities like Rush and Ambush." })

OnChange("DisableGlitchJumpscare", function(Value)
	Modules.Glitch.Name = Value and "Glitch_Disabled" or "Glitch"
end)
OnChange("DisableTimothyJumpscare", function(Value)
	Modules.SpiderJumpscare.Name = Value and "SpiderJumpscare_Disabled" or "SpiderJumpscare"
end)
OnChange("DisableVoidJumpscare", function(Value)
	if Modules.Void then Modules.Void.Name = Value and "Void_Disabled" or "Void" end
end)
OnChange("DisableHideVignette", function(Value)
	local Vignette = Globals.MainUI:FindFirstChild("HideVignette") or Globals.MainUI.MainFrame:FindFirstChild("HideVignette")
	if Vignette then Vignette.Image = Value and "Disabled" or "rbxassetid://6100076320" end
end)
OnChange("DisableFiredampEffect", function(Value)
	for _, Object in CurrentRooms:GetChildren() do
		if Value then
			Object:SetAttribute("Firedamp", false)
			for _, FiredampObj in Camera:GetChildren() do
				if FiredampObj.Name == "LiveFiredamp" then FiredampObj:Destroy() end
			end
		else
			Object:SetAttribute("Firedamp", Object:GetAttribute("Firedamp_Old"))
		end
	end
	local Old = LocalPlayer:GetAttribute("CurrentRoom")
	LocalPlayer:SetAttribute("CurrentRoom", 0)
	task.wait()
	LocalPlayer:SetAttribute("CurrentRoom", Old)
end)
OnChange("DisableEntityJumpscares", function(Value)
	local Jumpscares = Globals.MainUI.Initiator.Main_Game.RemoteListener:FindFirstChild("Jumpscares")
		or Globals.MainUI.Initiator.Main_Game.RemoteListener:FindFirstChild("Jumpscares_Disabled")
	if Jumpscares then
		Jumpscares.Name = Value and "Jumpscares_Disabled" or "Jumpscares"
		for _, Object in Objects.JumpscareModules do
			Object.Name = Value and (Object:GetAttribute("OriginalName") .. "_Disabled") or Object:GetAttribute("OriginalName")
		end
	end
end)

Groupboxes.Visuals_RightTab     = Tabs.Visuals:AddRightTabbox("Entities / Settings")
Groupboxes.Visuals_Entities     = Groupboxes.Visuals_RightTab:AddTab("Entities")
Groupboxes.Visuals_EntitySettings = Groupboxes.Visuals_RightTab:AddTab("Settings")

Groupboxes.Visuals_Entities:AddDropdown("EntityList", {
	Text = "Entity List",
	Values = { "Rush","Ambush","Eyes","Halt","Blitz","Lookman","Gloombat Swarm","A-60","A-120","Sally","Jeff the Killer","Groundskeeper","Monument","Caws","Grampy","Honcho","Bash","Ransom","Scribbles","Drone","Alma","Fih","Teller","Portrait","Forget-Me-Not","Creak","Noise","Stem","Meld","Cobbler","AR0xMBUSH","RNIUSHCG==" },
	Multi = true, AllowNull = true
})
Groupboxes.Visuals_Entities:AddToggle("NotifyEntities",    { Text = "Notify Entities",    Default = false, Tooltip = "Sends a notification when an entity spawns." })
Groupboxes.Visuals_Entities:AddDivider()

local ItemsToNotify = {}
for Index, Name in pairs(ItemNames) do
	if not table.find(ItemsToNotify, Name) then
		table.insert(ItemsToNotify, Name)
	end
end

Groupboxes.Visuals_Entities:AddDropdown("NotifyItemList", {
	Text = "Item List",
	Values = ItemsToNotify,
	Multi = true, AllowNull = true
})
Groupboxes.Visuals_Entities:AddToggle("NotifyItemsToggle",    { Text = "Notify Items",    Default = false, Tooltip = "Sends a notification when an item spawns." })
Groupboxes.Visuals_Entities:AddToggle("NotifyItemsShowDistance",    { Text = "Show Distance",    Default = false, Tooltip = "Shows how far away the item is in the notification." })
Groupboxes.Visuals_Entities:AddDivider()
Groupboxes.Visuals_Entities:AddToggle("NotifyLibraryCode", { Text = "Notify Library Code", Default = false, Tooltip = "Automatically solves the code for the library padlock." })
Groupboxes.Visuals_Entities:AddToggle("NotifyOxygen",      { Text = "Notify Oxygen Level", Default = false, Tooltip = "Shows how much oxygen you have remaining." })
Groupboxes.Visuals_Entities:AddToggle("NotifyHasteTime",   { Text = "Notify Haste Time",   Default = false, Tooltip = "Shows how much time you have remaining before 'Haste' spawns." })
Groupboxes.Visuals_Entities:AddToggle("NotifyStampedeTime",   { Text = "Notify Stampede Time",   Default = false, Tooltip = "Shows countdown to next 'Drone Stampede' in The Archives (clocks strike 5:00 / 9:00), like Haste timer." })
Groupboxes.Visuals_Entities:AddToggle("NotifyDroneStampede",   { Text = "Notify Drone Stampede",   Default = false, Tooltip = "Warns you before a 'Drone Stampede' in The Archives. Hug side walls / hide." })
Groupboxes.Visuals_Entities:AddSlider("DroneStampedeWarning", { Text = "Stampede Warning", Min = 5, Max = 30, Default = 10, Rounding = 0, Compact = true })
Groupboxes.Visuals_Entities:AddToggle("NotifyDroneAtDoor", { Text = "Notify Drone at Door", Default = false, Tooltip = "Warns when stationary 'Drones' are waiting right behind the next door." })
Groupboxes.Visuals_Entities:AddSlider("DroneDoorDistance", { Text = "Door Check Distance", Min = 5, Max = 40, Default = 15, Rounding = 0, Compact = true })

Globals.LibraryCodeFound = false
OnChange("NotifyLibraryCode", function(Value)
	if Value then
		local Code = Functions.GetLibraryCode()
		if Code and not Code:find("_") and not Globals.LibraryCodeFound and CurrentRooms:FindFirstChild("50") then
			local Lock = Services.Workspace:FindFirstChild("Padlock", true)
			Functions.Notify({ Title = "Padlock code found!", Body = "The code is: '" .. Code .. "'", Time = ToggleOn("NotifyKeepNotifications") and Lock or 15 })
			Globals.LibraryCodeFound = true
		end
	end
end)

Groupboxes.Visuals_EntitySettings:AddToggle("EntityChatToggle", { Text = "Notify Chat", Default = false, Tooltip = "Sends a message in the chat when an entity spawns." })
Groupboxes.Visuals_EntitySettings:AddInput("EntityChatMessage", { Text = "Message", Default = "spawned!", Numeric = false, Placeholder = "Message" })
Groupboxes.Visuals_EntitySettings:AddDivider()
Groupboxes.Visuals_EntitySettings:AddDropdown("NotifyStyle", { Text = "Notify Style", Values = { "Abysall", "Doors", "STX", "Library" }, Default = 1 })
Groupboxes.Visuals_EntitySettings:AddSlider("NotifySoundVolume", { Text = "Sound Volume", Min = 0, Max = 10, Default = 3, Rounding = 1 })
Groupboxes.Visuals_EntitySettings:AddToggle("NotifyPlaySound", { Text = "Play Sound", Default = true, Tooltip = "Makes notifications play an alert sound." })
Groupboxes.Visuals_EntitySettings:AddToggle("NotifyKeepNotifications", { Text = "Keep Notifications", Default = false, Tooltip = "Certain notifications will stay on screen until they are no longer needed." })
Groupboxes.Visuals_EntitySettings:AddButton({ Text = "Test Notification", DoubleClick = false, Tooltip = "Sends a test notifcation, so you can see how your settings look.", Func = function()
	Functions.Notify({Title = "This is a test."})
end})

Groupboxes.Visuals_ESP          = Tabs.Visuals:AddRightTabbox("ESP/Settings")
Groupboxes.Visuals_ESP_Toggles  = Groupboxes.Visuals_ESP:AddTab("ESP")
Groupboxes.Visuals_ESP_Settings = Groupboxes.Visuals_ESP:AddTab("Settings")

local function MakeESPToggle(ToggleKey, ColorKey, Text, Tooltip, ObjectsTable, LabelFunc, RoomBased)
	Groupboxes.Visuals_ESP_Toggles:AddToggle(ToggleKey, { Text = Text, Default = false, Tooltip = Tooltip })
	Toggles[ToggleKey]:AddColorPicker(ColorKey, { Text = Text, Default = Options[ColorKey] and Options[ColorKey].Value or Color3.new(1,1,1), Transparency = 0 })
	Toggles[ToggleKey]:OnChanged(function(Value)
		for _, Object in ObjectsTable do
			if Value then
				local Label, UseRoom = LabelFunc(Object)
				if Label then
					Functions.AddESP({ Object = Object, Text = Label, Color = Options[ColorKey].Value }, UseRoom ~= nil and UseRoom or RoomBased)
				end
			else
				Functions.RemoveESP(Object)
			end
		end
	end)
	Options[ColorKey]:OnChanged(function(Value)
		for _, Object in ObjectsTable do
			Functions.UpdateESPColor(Object, Value)
		end
	end)
end

Groupboxes.Visuals_ESP_Toggles:AddToggle("ObjectiveESPToggle", { Text = "Objectives", Default = false, Tooltip = "Highlights all objects required to progress." })
Toggles.ObjectiveESPToggle:AddColorPicker("ObjectiveESPColor", { Text = "Objectives", Default = Color3.fromRGB(0, 255, 0), Transparency = 0 })

local ObjectiveLabels = {
	["KeyObtain"]              = "Door Key",
	["ElectricalKeyObtain"]    = "Electrical Key",
	["MinesGenerator"]         = "Generator",
	["FuseObtain"]             = "Generator Fuse",
	["LiveHintBook"]           = "Hint Book",
	["LiveBreakerPolePickup"]  = "Fuse Breaker",
	["LibraryHintPaper"]       = "Hint Paper",
	["PickupItem"]             = "Hint Paper",
	["CringlePresent"]         = "Present",
	["LeverForGate"]           = "Gate Lever",
	["MinesGateButton"]        = "Gate Button",
	["GardenGateButton"]       = "Gate Button",
	["RiftSpawn"]              = "Rift",
}

OnChange("ObjectiveESPToggle", function(Value)
	for _, Object in Objects.Objectives do
		if Value then
			local Label = ObjectiveLabels[Object.Name]
			if Object.Name == "TimerLever" then
				Label = "Time Lever [+" .. Object:GetAttribute("AddTime") .. "s]"
			elseif Object.Name == "MinesAnchor" then
				Label = "Anchor [" .. Object:WaitForChild("Sign").TextLabel.Text .. "]"
			elseif Object.Name == "WaterPump" then
				Functions.AddESP({ Object = Object, Text = "Water Pump", Color = Options.ObjectiveESPColor.Value }, true)
				if Object:FindFirstChild("Wheel") then
					Functions.AddESP({ Object = Object.Wheel, Text = "Water Pump", Color = Options.ObjectiveESPColor.Value }, true)
				end
			elseif Object.Name == "VineGuillotine" then
				Functions.AddESP({ Object = Object.Lever, Text = "Vine Lever", Color = Options.ObjectiveESPColor.Value }, true)
			end
			if Label then
				Functions.AddESP({ Object = Object, Text = Label, Color = Options.ObjectiveESPColor.Value }, true)
			end
		else
			Functions.RemoveESP(Object)
			if Object.Name == "WaterPump" and Object:FindFirstChild("Wheel") then
				Functions.RemoveESP(Object.Wheel)
			elseif Object.Name == "VineGuillotine" and Object:FindFirstChild("Lever") then
				Functions.RemoveESP(Object.Lever)
			end
		end
	end
end)
Options.ObjectiveESPColor:OnChanged(function(Value)
	for _, Object in Objects.Objectives do
		Functions.UpdateESPColor(Object, Value)
	end
end)

Groupboxes.Visuals_ESP_Toggles:AddToggle("DoorESPToggle",       { Text = "Doors",        Default = false, Tooltip = "Highlights the next door." })
Groupboxes.Visuals_ESP_Toggles:AddToggle("HidingSpotESPToggle", { Text = "Hiding Spots", Default = false, Tooltip = "Highlights places where you can hide from entities" })
Groupboxes.Visuals_ESP_Toggles:AddToggle("PlayerESPToggle",     { Text = "Players",      Default = false, Tooltip = "Highlights other players." })
Groupboxes.Visuals_ESP_Toggles:AddToggle("ChestESPToggle",      { Text = "Chests",       Default = false, Tooltip = "Highlights objects that can contain loot." })
Groupboxes.Visuals_ESP_Toggles:AddToggle("ItemESPToggle",       { Text = "Items",        Default = false, Tooltip = "Highlights all collectable items/consumables." })
Groupboxes.Visuals_ESP_Toggles:AddToggle("CurrencyESPToggle",   { Text = "Currency",     Default = false, Tooltip = "Highlights all currency that spawns." })
Groupboxes.Visuals_ESP_Toggles:AddToggle("LadderESPToggle",     { Text = "Ladders",      Default = false, Tooltip = "Highlights ladders that can be used to disable the anticheat." })
Groupboxes.Visuals_ESP_Toggles:AddDivider()
Groupboxes.Visuals_ESP_Toggles:AddDropdown("EntityESPOptions",     { 
	Text = "Entity List",
	Values = { "Rush","Ambush","Eyes","Dupe","Figure","Blitz","Lookman","Snare","Giggle","Gloombat Eggs","Grumble","A-60","A-120","Sally","Jeff the Killer","Groundskeeper","Mandrake Hole","Monument","Bramble","Caws","Grampy","Honcho","Bash","Ransom","Scribbles","Drone","Alma","Fih","Teller","Portrait","Forget-Me-Not","Creak","Noise","TV Stand","Stem","Meld","Cobbler","AR0xMBUSH","RNIUSHCG==","Sideroom","Banana Peel" },
	Multi = true,
	AllowNull = true
})
Groupboxes.Visuals_ESP_Toggles:AddToggle("EntityESPToggle",     { Text = "Entities",      Default = false, Tooltip = "Highlights all entities that spawn." })
Groupboxes.Visuals_ESP_Toggles:AddToggle("LiveEntitiesESPToggle", { Text = "Live Entities Folder", Default = false, Tooltip = "Highlights everything inside the LiveEntities folder." })
Groupboxes.Visuals_ESP_Toggles:AddToggle("MirrorShadowESPToggle", { Text = "Mirror Shadow", Default = false, Tooltip = "Highlights your MirrorShadow model." })
Groupboxes.Visuals_ESP_Toggles:AddToggle("HonchoBoxESPToggle", { Text = "Honcho Boxes",  Default = false, Tooltip = "Highlights 'ArchivesStorageBox' crates whose ID matches an 'ArchivesPackageDeposit' (Honcho mail room)." })

Toggles.DoorESPToggle:AddColorPicker("DoorESPColor",           { Text = "Doors",        Default = Color3.fromRGB(0, 200, 255),  Transparency = 0 })
Toggles.HidingSpotESPToggle:AddColorPicker("HidingSpotESPColor", { Text = "Hiding Spots", Default = Color3.fromRGB(255, 170, 0),  Transparency = 0 })
Toggles.PlayerESPToggle:AddColorPicker("PlayerESPColor",       { Text = "Players",      Default = Color3.fromRGB(255, 255, 255), Transparency = 0 })
Toggles.ChestESPToggle:AddColorPicker("ChestESPColor",         { Text = "Chests",       Default = Color3.fromRGB(255, 255, 0),   Transparency = 0 })
Toggles.ItemESPToggle:AddColorPicker("ItemESPColor",           { Text = "Items",        Default = Color3.fromRGB(170, 0, 255),   Transparency = 0 })
Toggles.CurrencyESPToggle:AddColorPicker("CurrencyESPColor",   { Text = "Currency",     Default = Color3.fromRGB(255, 255, 0),   Transparency = 0 })
Toggles.LadderESPToggle:AddColorPicker("LadderESPColor",       { Text = "Ladders",      Default = Color3.fromRGB(255, 255, 255), Transparency = 0 })
Toggles.EntityESPToggle:AddColorPicker("EntityESPColor",       { Text = "Entities",     Default = Color3.fromRGB(255, 0, 0),     Transparency = 0 })
Toggles.LiveEntitiesESPToggle:AddColorPicker("LiveEntitiesESPColor", { Text = "Live Entities", Default = Color3.fromRGB(255, 0, 0), Transparency = 0 })
Toggles.HonchoBoxESPToggle:AddColorPicker("HonchoBoxESPColor", { Text = "Honcho Boxes", Default = Color3.fromRGB(0, 255, 0),     Transparency = 0 })

local HidingSpotLabels = {
	Wardrobe = "Closet", ["Backdoor_Wardrobe"] = "Closet", Toolshed = "Closet",
	RetroWardrobe = "Closet", ["Wardrobe-FOOLS26"] = "Closet",
	Locker_Large = "Locker", Rooms_Locker = "Locker", Rooms_Locker_Fridge = "Locker",
	Bed = "Bed", Double_Bed = "Double Bed", CircularVent = "Vent", Dumpster = "Dumpster"
}
local ChestLabels = {
	ChestBox = true, ChestBoxLocked = true, Toolbox = true, Toolbox_Locked = true,
	Chest_Vine = "Vine Chest", Toolshed_Small = "Toolshed", Locker_Small_Locked = "Locked Item Locker", MouseHole = "Mouse"
}
local EntityESPLabels = {
	JeffTheKiller = "Jeff the Killer", GiggleCeiling = "Giggle",
	Snare = "Snare", GrumbleRig = "Grumble",
	Drakobloxxer = "Drakobloxxer", Hole = "Mandrake Hole", Groundskeeper = "Groundskeeper",
	LiveEntityBramble = "Bramble", Figure = "Figure", FigureRig = "Figure", FigureRagdoll = "Figure",
	FakeDoor = "Dupe", DoorFake = "Dupe"
}

local NodeEntities = {
	Rush = true, Ambush = true, Eyes = true, Blitz = true, Lookman = true, ["A-60"] = true, ["A-120"] = true, Sally = true, ["Jeff The Killer"] = true, Monument = true, Honcho = true, Bash = true, Ransom = true, Scribbles = true, Drone = true, Alma = true, Fih = true, ["AR0xMBUSH"] = true, ["RNIUSHCG=="] = true
}

Functions.EntityLabel = function(Object)
	local Label = EntityESPLabels[Object.Name]
	if not Label and Entities[Object.Name] then Label = Entities[Object.Name].Alias end
	if Label == "Dupe" and not RoomProtection:IsDupeDoor(Object) then return nil end
	return Label
end

Functions.RefreshDupeESP = function(Object)
	if not Object.Parent then return end
	if not table.find(Objects.Entities, Object) then table.insert(Objects.Entities, Object) end
	RoomProtection:Observe(Object)
	if RoomProtection:IsDupeDoor(Object) and ToggleOn("EntityESPToggle") and Options.EntityESPOptions.Value.Dupe then
		Functions.AddESP({ Object = Object, Text = "Dupe", Color = Options.EntityESPColor.Value }, true)
	else
		Functions.RemoveESP(Object)
	end
end

local DupeDoorWatchers = setmetatable({}, { __mode = "k" })
RoomResources:AddMap(DupeDoorWatchers)
Functions.TrackDupeDoor = function(Object)
	if not DupeDoorWatchers[Object] then
		local function Refresh(Child)
			if RoomProtection.Active and Child.Name == "Hidden" then Functions.RefreshDupeESP(Object) end
		end
		RoomResources:Connect(Object, Object.ChildAdded, Refresh)
		RoomResources:Connect(Object, Object.ChildRemoved, Refresh)
		DupeDoorWatchers[Object] = true
	end
	Functions.RefreshDupeESP(Object)
end

local LiveEntitiesSeen = setmetatable({}, { __mode = "k" })
RoomResources:AddMap(LiveEntitiesSeen)
local LiveEntitiesFolder, LiveEntitiesConn = nil, nil

local function LiveEntityLabel(Object)
	if EntityESPLabels[Object.Name] or Entities[Object.Name] then return Functions.EntityLabel(Object) end
	return Object.Name
end

local function TrackedLiveEntityModelAncestor(Object)
	if not LiveEntitiesFolder then return false end
	local Parent = Object.Parent
	while Parent and Parent ~= LiveEntitiesFolder do
		if Parent:IsA("Model") and LiveEntitiesSeen[Parent] then return true end
		Parent = Parent.Parent
	end
	return false
end

local function HookLiveEntity(Object)
	TrackCreakModel(Object)
	if not ToggleOn("LiveEntitiesESPToggle") then return end
	if LiveEntitiesSeen[Object] then return end
	if not (Object:IsA("Model") or Object:IsA("BasePart")) then return end
	if TrackedLiveEntityModelAncestor(Object) then return end
	local Label = LiveEntityLabel(Object)
	if not Label then return end

	local Added = pcall(function()
		Functions.AddESP({ Object = Object, Text = Label, Color = Options.LiveEntitiesESPColor.Value }, false)
	end)
	if not Added then return end
	LiveEntitiesSeen[Object] = true
	table.insert(Objects.LiveEntities, Object)
	pcall(function()
		RoomResources:Once(Object, Object.Destroying, function()
			LiveEntitiesSeen[Object] = nil
			Functions.RemoveESP(Object)
		end)
	end)
end

local function UnhookLiveEntitiesFolder()
	if LiveEntitiesConn then
		pcall(function() LiveEntitiesConn:Disconnect() end)
		local Position = table.find(Connections, LiveEntitiesConn)
		if Position then table.remove(Connections, Position) end
		LiveEntitiesConn = nil
	end
	LiveEntitiesFolder = nil
end

local function FindLiveEntitiesFolder()
	local Folder = Services.Workspace:FindFirstChild("LiveEntities")
	if Folder then return Folder end
	if CurrentRooms then
		return CurrentRooms:FindFirstChild("LiveEntities", true)
	end
	return nil
end

local function WatchLiveEntitiesFolder()
	if LiveEntitiesFolder and RoomResources:IsAlive(LiveEntitiesFolder)
		and LiveEntitiesConn and LiveEntitiesConn.Connected then return true end
	UnhookLiveEntitiesFolder()
	local Folder = FindLiveEntitiesFolder()
	if typeof(Folder) ~= "Instance" or not RoomResources:IsAlive(Folder) then return false end
	LiveEntitiesFolder = Folder
	local Descendants = {}
	pcall(function() Descendants = Folder:GetDescendants() end)
	for _, Descendant in ipairs(Descendants) do
		HookLiveEntity(Descendant)
	end
	LiveEntitiesConn = RoomResources:Connect(Folder, Folder.DescendantAdded, HookLiveEntity)
	return true
end

local function ClearLiveEntitiesESP()
	for _, Object in ipairs(Objects.LiveEntities) do
		pcall(function() Functions.RemoveESP(Object) end)
		LiveEntitiesSeen[Object] = nil
	end
	Objects.LiveEntities = {}
end

OnChange("LiveEntitiesESPToggle", function(Value)
	if Value then
		if not WatchLiveEntitiesFolder() then
			Functions.Notify({ Title = "LiveEntities bulunamadi." })
		end
	else
		ClearLiveEntitiesESP()
		UnhookLiveEntitiesFolder()
	end
end)
Options.LiveEntitiesESPColor:OnChanged(function(Value)
	for _, Object in ipairs(Objects.LiveEntities) do
		Functions.UpdateESPColor(Object, Value)
	end
end)

OnChange("DoorESPToggle", function(Value)
	for _, Object in Objects.Doors do
		if Value then Functions.AddESP({ Object = Object, Text = "Door " .. Functions.GetDoorNumber(Object), Color = Options.DoorESPColor.Value }, true)
		else Functions.RemoveESP(Object) end
	end
end)
Options.DoorESPColor:OnChanged(function(Value)
	for _, Object in Objects.Doors do Functions.UpdateESPColor(Object, Value) end
end)

OnChange("HidingSpotESPToggle", function(Value)
	for _, Object in Objects.HidingSpots do
		local Label = HidingSpotLabels[Object.Name] or (Object.Name:find("HidingSpot") and "Hiding Spot" or nil)
		if Value and Label then Functions.AddESP({ Object = Object, Text = Label, Color = Options.HidingSpotESPColor.Value }, true)
		elseif not Value then Functions.RemoveESP(Object) end
	end
end)
Options.HidingSpotESPColor:OnChanged(function(Value)
	for _, Object in Objects.HidingSpots do Functions.UpdateESPColor(Object, Value) end
end)

OnChange("PlayerESPToggle", function(Value)
	task.wait()
	for _, Player in Services.Players:GetPlayers() do
		if Player.Character and Player ~= LocalPlayer then
			if Value and Player:GetAttribute("Alive") == true then
				Functions.AddESP({ Object = Player.Character, Text = Player.Name, Color = Options.PlayerESPColor.Value })
			else
				Functions.RemoveESP(Player.Character)
			end
		end
	end
end)
Options.PlayerESPColor:OnChanged(function(Value)
	for _, Player in Services.Players:GetPlayers() do
		if Player.Character and Player ~= LocalPlayer then
			Functions.UpdateESPColor(Player.Character, Value)
		end
	end
end)

OnChange("ChestESPToggle", function(Value)
	for _, Object in Objects.Chests do
		if Value then
			local Label
			if Object.Name == "ChestBox" or Object.Name == "ChestBoxLocked" then
				Label = Object:GetAttribute("Locked") and "Locked Chest" or "Chest"
			elseif Object.Name == "Toolbox" or Object.Name == "Toolbox_Locked" then
				Label = Object:GetAttribute("Locked") and "Locked Toolbox" or "Toolbox"
			elseif ChestLabels[Object.Name] and ChestLabels[Object.Name] ~= true then
				Label = ChestLabels[Object.Name]
			end
			if Label then Functions.AddESP({ Object = Object, Text = Label, Color = Options.ChestESPColor.Value }, true) end
		else
			Functions.RemoveESP(Object)
		end
	end
end)

Options.ChestESPColor:OnChanged(function(Value)
	for _, Object in Objects.Chests do Functions.UpdateESPColor(Object, Value) end
end)

OnChange("ItemESPToggle", function(Value)
	for _, Object in Objects.Items do
		if Value then
			local Label = ItemNames[Object.Name] or (Object.Name == "Green_Herb" and "Green Herb")
			if Label then
				Functions.AddESP({ Object = Object, Text = Label, Color = Options.ItemESPColor.Value }, Object:GetAttribute("ParentRoom") ~= nil)
			end
		else
			Functions.RemoveESP(Object)
		end
	end
end)
Options.ItemESPColor:OnChanged(function(Value)
	for _, Object in Objects.Items do Functions.UpdateESPColor(Object, Value) end
end)

OnChange("CurrencyESPToggle", function(Value)
	for _, Object in Objects.Currency do
		if Value then
			local Label
			if Object.Name == "GoldPile" and Object:GetAttribute("GoldValue") then
				Label = "Gold Pile [" .. Object:GetAttribute("GoldValue") .. "]"
			elseif Object.Name == "StardustPickup" then
				Label = "Stardust Pile"
			end
			if Label then Functions.AddESP({ Object = Object, Text = Label, Color = Options.CurrencyESPColor.Value }, true) end
		else
			Functions.RemoveESP(Object)
		end
	end
end)
Options.CurrencyESPColor:OnChanged(function(Value)
	for _, Object in Objects.Currency do Functions.UpdateESPColor(Object, Value) end
end)

OnChange("EntityESPToggle", function(Value)
	for _, Object in Objects.Entities do
		if Value then
			local Label = Functions.EntityLabel(Object)
			if Label and Options.EntityESPOptions.Value[Label] then
				Functions.AddESP({ Object = Object, Text = Label, Color = Options.EntityESPColor.Value }, NodeEntities[Label] ~= true)
			else
				Functions.RemoveESP(Object)
			end
		else
			Functions.RemoveESP(Object)
		end
	end
end)

Options.EntityESPOptions:OnChanged(function(Value)
	for _, Object in Objects.Entities do
		if ToggleOn("EntityESPToggle") then
			local Label = Functions.EntityLabel(Object)
			if Label and Options.EntityESPOptions.Value[Label] then
				Functions.AddESP({ Object = Object, Text = Label, Color = Options.EntityESPColor.Value }, NodeEntities[Label] ~= true)
			else
				Functions.RemoveESP(Object)
			end
		else
			Functions.RemoveESP(Object)
		end
	end
end)

Options.EntityESPColor:OnChanged(function(Value)
	for _, Object in Objects.Entities do Functions.UpdateESPColor(Object, Value) end
end)

local function MirrorShadowName()
	return "MirrorShadow_" .. LocalPlayer.Name
end

local function HookMirrorShadow(Model)
	if not Model:IsA("Model") or Model.Name ~= MirrorShadowName() then return end
	if Toggles.MirrorShadowESPToggle and ToggleOn("MirrorShadowESPToggle") then
		Functions.AddESP({ Object = Model, Text = "Mirror Shadow", Color = Options.EntityESPColor.Value }, false)
		RoomResources:Once(Model, Model.Destroying, function()
			if Abysall then Functions.RemoveESP(Model) end
		end)
	end
end

OnChange("MirrorShadowESPToggle", function(Value)
	if Value then
		for _, D in ipairs(Services.Workspace:GetDescendants()) do
			if D:IsA("Model") then HookMirrorShadow(D) end
		end
	else
		for _, D in ipairs(Services.Workspace:GetDescendants()) do
			if D:IsA("Model") and D.Name == MirrorShadowName() then
				Functions.RemoveESP(D)
			end
		end
	end
end)
table.insert(Connections, Services.Workspace.DescendantAdded:Connect(function(Obj)
	if Obj:IsA("Model") then HookMirrorShadow(Obj) end
end))

OnChange("HonchoBoxESPToggle", function(Value)
	if not Globals.HonchoBoxes then return end
	if Value then
		Functions.SweepHonchoBoxes()
		Functions.RefreshHonchoBoxESP()
	else
		for _, Entry in Globals.HonchoBoxes do
			if Entry.Model then Functions.RemoveESP(Entry.Model) end
		end
	end
end)
Options.HonchoBoxESPColor:OnChanged(function(Value)
	if not Globals.HonchoBoxes then return end
	for _, Entry in Globals.HonchoBoxes do
		if Entry.Model then Functions.UpdateESPColor(Entry.Model, Value) end
	end
end)

OnChange("LadderESPToggle", function(Value)
	for _, Object in Objects.Ladders do
		if Value then Functions.AddESP({ Object = Object, Text = "Ladder", Color = Options.LadderESPColor.Value }, true)
		else Functions.RemoveESP(Object) end
	end
end)
Options.LadderESPColor:OnChanged(function(Value)
	for _, Object in Objects.Ladders do Functions.UpdateESPColor(Object, Value) end
end)

Groupboxes.Visuals_ESP_Settings:AddToggle("ESPRainbow",     { Text = "Rainbow Effect", Default = false, Tooltip = "Makes the esp objects change colour like a rainbow." })
Groupboxes.Visuals_ESP_Settings:AddToggle("ESPShowDistance",{ Text = "Show Distance",  Default = true,  Tooltip = "Shows how far away your character is from the object." })
Groupboxes.Visuals_ESP_Settings:AddDivider()
Groupboxes.Visuals_ESP_Settings:AddSlider("ESPFillTransparency",        { Text = "Fill Transparency",         Min = 0, Max = 1, Default = 0.75, Rounding = 2, Compact = true })
Groupboxes.Visuals_ESP_Settings:AddSlider("ESPOutlineTransparency",     { Text = "Outline Transparency",      Min = 0, Max = 1, Default = 0,    Rounding = 2, Compact = true })
Groupboxes.Visuals_ESP_Settings:AddSlider("ESPTextTransparency",        { Text = "Text Transparency",         Min = 0, Max = 1, Default = 0,    Rounding = 2, Compact = true })
Groupboxes.Visuals_ESP_Settings:AddSlider("ESPTextOutlineTransparency", { Text = "Text Outline Transparency", Min = 0, Max = 1, Default = 0,    Rounding = 2, Compact = true })
Groupboxes.Visuals_ESP_Settings:AddSlider("ESPFadeTime",                { Text = "Fade Time",                 Min = 0, Max = 1, Default = 0.25, Rounding = 2, Compact = true })
Groupboxes.Visuals_ESP_Settings:AddSlider("ESPRenderLimit",             { Text = "Render Limit",              Min = 30, Max = 240, Default = 240, Rounding = 0, Compact = true })
Groupboxes.Visuals_ESP_Settings:AddSlider("ESPTextSize",                { Text = "Text Size",                 Min = 12, Max = 24, Default = 20, Rounding = 0, Compact = true })
Groupboxes.Visuals_ESP_Settings:AddDropdown("ESPTextFont", {
	Text = "Text Font",
	Values = { "Legacy","Arial","ArialBold","SourceSans","SourceSansBold","SourceSansLight","SourceSansItalic","Bodoni","Garamond","Cartoon","Code","Highway","SciFi","Arcade","Fantasy","Antique","SourceSansSemibold","Gotham","GothamMedium","GothamBold","GothamBlack","AmaticSC","Bangers","Creepster","DenkOne","Fondamento","FredokaOne","GrenzeGotisch","IndieFlower","JosefinSans","Jura","Kalam","LuckiestGuy","Merriweather","Michroma","Nunito","Oswald","PatrickHand","PermanentMarker","Roboto","RobotoCondensed","RobotoMono","Sarpanch","SpecialElite","TitilliumWeb","Ubuntu","BuilderSans","BuilderSansMedium","BuilderSansBold","BuilderSansExtraBold","Arimo","ArimoBold" },
	Default = 12
})
Groupboxes.Visuals_ESP_Settings:AddDivider()
Groupboxes.Visuals_ESP_Settings:AddDropdown("ESPTracersOrigin",  { Text = "Tracer Origin", Values = { "Bottom","Center","Top","Mouse" }, Default = 1 })
Groupboxes.Visuals_ESP_Settings:AddSlider("ESPTracerThickness",  { Text = "Tracer Thickness", Min = 0.5, Max = 2, Default = 0.75, Rounding = 2, Compact = true })
Groupboxes.Visuals_ESP_Settings:AddToggle("ESPTracersToggle",    { Text = "Enable Tracers", Default = false, Tooltip = "Draws a line to highlighted objects." })
Groupboxes.Visuals_ESP_Settings:AddDivider()
Groupboxes.Visuals_ESP_Settings:AddSlider("ESPArrowsRadius",     { Text = "Arrow Radius", Min = 100, Max = 500, Default = 250, Rounding = 0, Compact = true })
Groupboxes.Visuals_ESP_Settings:AddToggle("ESPArrowsToggle",     { Text = "Enable Arrows", Default = false, Tooltip = "Shows arrow that point to off-screen objects." })

Abysall.ESPLibrary:SetRainbow(false)
Abysall.ESPLibrary:SetShowDistance(true)
Abysall.ESPLibrary:SetFillTransparency(0.75)
Abysall.ESPLibrary:SetOutlineTransparency(0)
Abysall.ESPLibrary:SetTextTransparency(0)
Abysall.ESPLibrary:SetTextOutlineTransparency(0)
Abysall.ESPLibrary:SetRenderLimit(240)
Abysall.ESPLibrary:SetFadeTime(0.25)
Abysall.ESPLibrary:SetTextSize(20)
Abysall.ESPLibrary:SetFont(Enum.Font.Highway)
Abysall.ESPLibrary:SetTracers(false)
Abysall.ESPLibrary:SetTracerSize(0.75)
Abysall.ESPLibrary:SetTracerOrigin("Bottom")
Abysall.ESPLibrary:SetArrows(false)
Abysall.ESPLibrary:SetArrowRadius(250)
Abysall.ESPLibrary:SetDistanceSizeRatio(0.8)

OnChange("ESPRainbow", function(V)        Abysall.ESPLibrary:SetRainbow(V) end)
OnChange("ESPShowDistance", function(V)   Abysall.ESPLibrary:SetShowDistance(V) end)
Options.ESPFillTransparency:OnChanged(function(V)        Abysall.ESPLibrary:SetFillTransparency(V) end)
Options.ESPOutlineTransparency:OnChanged(function(V)     Abysall.ESPLibrary:SetOutlineTransparency(V) end)
Options.ESPTextTransparency:OnChanged(function(V)        Abysall.ESPLibrary:SetTextTransparency(V) end)
Options.ESPTextOutlineTransparency:OnChanged(function(V) Abysall.ESPLibrary:SetTextOutlineTransparency(V) end)
Options.ESPFadeTime:OnChanged(function(V)        Abysall.ESPLibrary:SetFadeTime(V) end)
Options.ESPRenderLimit:OnChanged(function(V)     Abysall.ESPLibrary:SetRenderLimit(V) end)
Options.ESPTextSize:OnChanged(function(V)        Abysall.ESPLibrary:SetTextSize(V) end)
Options.ESPTextFont:OnChanged(function(V)        Abysall.ESPLibrary:SetFont(Enum.Font[V]) end)
OnChange("ESPTracersToggle", function(V)   Abysall.ESPLibrary:SetTracers(V) end)
Options.ESPTracersOrigin:OnChanged(function(V)   Abysall.ESPLibrary:SetTracerOrigin(V) end)
Options.ESPTracerThickness:OnChanged(function(V) Abysall.ESPLibrary:SetTracerSize(V) end)
OnChange("ESPArrowsToggle", function(V)    Abysall.ESPLibrary:SetArrows(V) end)
Options.ESPArrowsRadius:OnChanged(function(V)    Abysall.ESPLibrary:SetArrowRadius(V) end)

if Tabs.Floors.UpdateWarningBox then
	Tabs.Floors:UpdateWarningBox({
		Visible = true,
		Title = "Compatability Warning",
		Text = "Features highlighted in red do not work in the current floor.",
	})
else
	Tabs.Floors:AddLeftGroupbox("Compatibility Warning"):AddLabel(
		"Features highlighted in red do not work in the current floor.", true)
end

Groupboxes.Floors_Automation = Tabs.Floors:AddRightGroupbox("Automation")
Groupboxes.Floors_Automation:AddToggle("AutoSteerMinecart", {
	Text = "Auto Steer Minecart", Default = false, Tooltip = "Automatically completes the minecart chase.",
	Disabled = not Functions.CheckCompatability({"require"}), DisabledTooltip = Globals.IncompatibleMessage
})
Groupboxes.Floors_Automation:AddSlider("AutoSteerMinecartTurnDistance", {
	Text = "Turn Distance", Min = 20, Max = 40, Default = 30, Rounding = 0,
	Disabled = not Functions.CheckCompatability({"require"}), DisabledTooltip = Globals.IncompatibleMessage
})
Groupboxes.Floors_Automation:AddSlider("AutoSteerMinecartDuckDistance", {
	Text = "Crouch Distance", Min = 20, Max = 40, Default = 30, Rounding = 0,
	Disabled = not Functions.CheckCompatability({"require"}), DisabledTooltip = Globals.IncompatibleMessage
})
Groupboxes.Floors_Automation:AddDivider()
Groupboxes.Floors_Automation:AddToggle("RoomsAutoWalk",             { Text = "Auto Rooms",       Default = false, Tooltip = "Automatically moves and hides from entities in The Rooms." })
Groupboxes.Floors_Automation:AddSlider("RoomsAutoWalkPathfindTimeout", { Text = "Pathfind Timeout", Min = 0.5, Max = 3, Default = 1, Rounding = 1 })
Groupboxes.Floors_Automation:AddToggle("RoomsAutoWalkIgnoreA60",    { Text = "Ignore A-60",      Default = false, Tooltip = "Continues to walk if entity 'A-60' is present, enables position spoof automatically." })
Groupboxes.Floors_Automation:AddToggle("RoomsAutoWalkShowPathToggle", { Text = "Show Path",       Default = false, Tooltip = "Shows the current path of rooms auto-walk." })
Groupboxes.Floors_Automation:AddToggle("RoomsAutoWalkSpoofFootsteps", {
    Text = "Spoof Footsteps", Default = false, Tooltip = "Makes it appear as if your character is walking normally.",
    Disabled = not Functions.CheckCompatability({"hookmetamethod", "newcclosure", "getnamecallmethod"}), DisabledTooltip = Globals.IncompatibleMessage
})

OnChange("RoomsAutoWalk", function()
	for _, Object in Globals.RoomsNodesFolder:GetChildren() do
		if Object.Name == "PathNode" then Functions.DestroyRoomsNode(Object) end
	end
end)
Toggles.RoomsAutoWalkShowPathToggle:AddColorPicker("RoomsAutoWalkShowPathColor", { Text = "Path", Default = Color3.fromRGB(0, 255, 0), Transparency = 0 })
OnChange("RoomsAutoWalkShowPathToggle", function(Value)
	for _, Object in Globals.RoomsNodesFolder:GetChildren() do
		if Object.Name == "PathNode" then Object.Transparency = Value and 0.5 or 1 end
	end
end)
Options.RoomsAutoWalkShowPathColor:OnChanged(function(Value)
	for _, Object in Globals.RoomsNodesFolder:GetChildren() do
		if Object.Name == "PathNode" then Object.Color = Value end
	end
end)

Functions.RoomsAutoWalk = {}
Functions.RoomsAutoWalk.GetNearestHidingSpot = function()
	local Nearest = { Distance = math.huge, Object = nil }
	for _, Object in Objects.HidingSpots do
		if Object.PrimaryPart and Object:FindFirstChild("HidePrompt") then
			local Distance = LocalPlayer:DistanceFromCharacter(Object.PrimaryPart.Position)
			if Distance < Nearest.Distance and Object.PrimaryPart.Position.Y > -10 then
				local HiddenPlayer = Object:FindFirstChild("HiddenPlayer", true)
				if HiddenPlayer and not HiddenPlayer.Value then
					Nearest.Distance = Distance
					Nearest.Object = Object
				end
			end
		end
	end
	return Nearest.Object
end

local RoomsEntityList = { "RushMoving","AmbushMoving","BackdoorRush","A60","A120","CustomEntity","GlitchRush","GlitchAmbush" }
Functions.RoomsAutoWalk.GetPathfindTarget = function()
	local Room = CurrentRooms:FindFirstChild(tostring(LatestRoom.Value))
	if not Room then return nil end
	for _, Object in Services.Workspace:GetChildren() do
		if table.find(RoomsEntityList, Object.Name) and Object.PrimaryPart then
			local Y = Object.PrimaryPart.Position.Y
			if Y > -10 and Y < 150 then
				if Object.Name == "A60" and not ToggleOn("RoomsAutoWalkIgnoreA60") or Object.Name ~= "A60" then
					return Functions.RoomsAutoWalk.GetNearestHidingSpot() or Room:FindFirstChild("RoomExit")
				end
			end
		end
	end
	return Room:FindFirstChild("RoomExit")
end

local RoomNodeOwners = {}
RoomResources:AddMap(RoomNodeOwners)
local function DestroyRoomsNode(Node)
	local Owner = RoomNodeOwners[Node]
	RoomNodeOwners[Node] = nil
	if Owner then RoomResources:ReleaseInstance(Owner, Node) else Node:Destroy() end
end
Functions.DestroyRoomsNode = DestroyRoomsNode

Connections.RoomsAutoWalkHandler = Services.RunService.Heartbeat:Connect(function()
	if Floor ~= "Rooms" or not ToggleOn("RoomsAutoWalk") or Globals.RoomsAutoWalkActive or not CollisionPart or LatestRoom.Value >= 1000 then return end
	local TargetPart = Functions.RoomsAutoWalk.GetPathfindTarget()
	if not TargetPart or not RoomResources:IsAlive(TargetPart) then return end
	Globals.RoomsAutoWalkActive = true
	Globals.RoomsAutoWalkOwner = TargetPart
	RoomResources:Spawn(TargetPart, function()
	local Path, StepConnection
	local Ok, Err = pcall(function()

	Path = Services.PathfindingService:CreatePath({
		AgentCanJump = true, AgentCanClimb = false, WaypointSpacing = 4,
		AgentRadius = 1.5, AgentHeight = 1.5, Costs = { StuckPart = 8 }
	})
	RoomResources:TrackInstance(TargetPart, Path)

	if ToggleOn("RoomsAutoWalkIgnoreA60") and not ToggleOn("PositionSpoof") then
		pcall(function() Toggles.PositionSpoof:SetValue(true) end)
	end

	local TargetPosition
	if TargetPart.Name == "RoomExit" then
		TargetPosition = TargetPart.Position
	elseif TargetPart:FindFirstChild("HidePrompt") then
		for _, Part in TargetPart:GetDescendants() do
			if Part:IsA("BasePart") then Part.CanCollide = false end
		end
		TargetPosition = TargetPart.PrimaryPart.Position
	end

	if CollisionPart.Anchored and not TargetPart:FindFirstChild("HidePrompt") then
		Character:SetAttribute("Hiding", true)
		RemotesFolder.CamLock:FireServer()
		Character:SetAttribute("Hiding", false)
	end

	local CurrentRoom = CurrentRooms:FindFirstChild(tostring(LatestRoom.Value))
	if not CurrentRoom then return end
	if CurrentRoom:FindFirstChild("Door") then
		CurrentRoom.Door.Door.CanCollide = false
	end

	if not TargetPosition or LocalPlayer:DistanceFromCharacter(TargetPosition) >= 750 then
		Globals.RoomsAutoWalkActive = false
		return
	end

	Path:ComputeAsync(CollisionPart.Position, TargetPosition)
	local Waypoints = Path:GetWaypoints()
	RoomResources:ReleaseInstance(TargetPart, Path)
	Path = nil
	if not RoomResources:IsAlive(TargetPart) then return end

	if #Waypoints == 0 then
		local RoomExit = CurrentRoom:FindFirstChild("RoomExit")
		if RoomExit then Humanoid:MoveTo(RoomExit.Position) end
		Globals.RoomsAutoWalkActive = false
		return
	end

	for _, Node in Globals.RoomsNodesFolder:GetChildren() do
		if Node.Name == "PathNode" then DestroyRoomsNode(Node) end
	end

	for _, Waypoint in Waypoints do
		local Block = Instance.new("Part", Globals.RoomsNodesFolder)
		RoomResources:TrackInstance(TargetPart, Block)
		RoomNodeOwners[Block] = TargetPart
		Block.Transparency = ToggleOn("RoomsAutoWalkShowPathToggle") and 0.5 or 1
		Block.Size = Vector3.one
		Block.Position = Waypoint.Position
		Block.Shape = Enum.PartType.Ball
		Block.CanCollide = false
		Block.Anchored = true
		Block.Name = "PathNode"
		Block.Color = Options.RoomsAutoWalkShowPathColor.Value
		Block.Material = Enum.Material.Neon
	end

	local Stuck = false
	for _, Waypoint in Waypoints do
		if Stuck or not ToggleOn("RoomsAutoWalk") or not RoomResources:IsAlive(TargetPart) then break end

		local Finished = false
		local Start = tick()

		StepConnection = RoomResources:Connect(TargetPart, Services.RunService.RenderStepped, function()
			if Stuck or not ToggleOn("RoomsAutoWalk") then Finished = true return end

			local NewTarget = Functions.RoomsAutoWalk.GetPathfindTarget()
			if NewTarget and NewTarget:FindFirstChild("HidePrompt") and not TargetPart:FindFirstChild("HidePrompt") then
				Finished = true return
			end
			if TargetPart:FindFirstChild("HidePrompt") then
				local HidePrompt = TargetPart:FindFirstChild("HidePrompt")
				if LocalPlayer:DistanceFromCharacter(TargetPosition) < HidePrompt.MaxActivationDistance
					and Character:GetAttribute("Hiding") ~= true
				then
					Functions.ForceFirePrompt(HidePrompt)
				end
			end
			local FlatPos = Vector3.new(Waypoint.Position.X, RootPart.Position.Y, Waypoint.Position.Z)
			if LocalPlayer:DistanceFromCharacter(FlatPos) < 5 then Finished = true end
			Humanoid:MoveTo(Waypoint.Position)
		end)

		while not Finished do
			if Unloaded or not RoomResources:IsAlive(TargetPart) then break end
			if tick() - Start > Options.RoomsAutoWalkPathfindTimeout.Value then
				local StuckBlock = Instance.new("Part", Globals.RoomsNodesFolder)
				RoomResources:TrackInstance(TargetPart, StuckBlock)
				RoomNodeOwners[StuckBlock] = TargetPart
				StuckBlock.Transparency = 1
				StuckBlock.Size = Vector3.one
				StuckBlock.CFrame = Collision.CFrame
				StuckBlock.Shape = Enum.PartType.Ball
				StuckBlock.CanCollide = false
				StuckBlock.Anchored = true
				StuckBlock.Name = "StuckPart"
				local Modifier = Instance.new("PathfindingModifier", StuckBlock)
				Modifier.Label = "StuckPart"
				Stuck = true
				break
			end
			task.wait()
		end
		StepConnection:Disconnect()
		StepConnection = nil
		Humanoid:MoveTo(RootPart.Position)
	end

	end)
	if Path then RoomResources:ReleaseInstance(TargetPart, Path) end
	if StepConnection then StepConnection:Disconnect() end
	if Globals.RoomsAutoWalkOwner == TargetPart then
		Globals.RoomsAutoWalkActive, Globals.RoomsAutoWalkOwner = false, nil
	end
	if not Ok then warn("[Abysall] Rooms path: " .. tostring(Err):sub(1, 160)) end
	end)
end)

Connections.RoomsHandler = CurrentRooms.ChildAdded:Connect(function(Room)
	RoomResources:Spawn(Room, function()
	for _, Object in Globals.RoomsNodesFolder:GetChildren() do
		if Object.Name == "StuckPart" then DestroyRoomsNode(Object) end
	end

	if Room:GetAttribute("RawName") and string.find(Room:GetAttribute("RawName"), "Eyestalk") then
        local PreviousNode = nil
		local PathFound = false

		local function CreateEyestalkNode(WaypointPos)
			local NewNode = Instance.new("Part")
			RoomResources:TrackInstance(Room, NewNode)
			NewNode.Size = Vector3.one
			NewNode.Transparency = 1
			NewNode.Parent = Globals.SeekNodesFolder
			NewNode.Anchored = true
			NewNode.Position = WaypointPos
			NewNode.CanCollide = false
			NewNode.Name = "SeekLightNode"

			local PrevNode = PreviousNode or NewNode
			PreviousNode = NewNode

			local NewBeam = Instance.new("Beam")
			RoomResources:TrackInstance(Room, NewBeam)
			NewBeam.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Options.ShowEyestalkPathColor.Value), ColorSequenceKeypoint.new(1, Options.ShowEyestalkPathColor.Value) })
			NewBeam.FaceCamera = true
			NewBeam.Width0 = 0.2
			NewBeam.Width1 = 0.2
			NewBeam.Brightness = 10
			NewBeam.LightInfluence = 0
			NewBeam.LightEmission = 0
			NewBeam.Enabled = true

			local Vis = ToggleOn("ShowEyestalkPathToggle") and 0 or 1
			NewBeam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, Vis), NumberSequenceKeypoint.new(1, Vis) })
			NewBeam.Parent = Globals.SeekNodesFolder

			local A0 = Instance.new("Attachment", NewNode)
			local A1 = Instance.new("Attachment", PrevNode)
			RoomResources:TrackInstance(Room, A1)
			NewBeam.Attachment0 = A0
			NewBeam.Attachment1 = A1

			table.insert(Objects.EyestalkHighlights, NewBeam)
		end

		local Entrance = Room:WaitForChild("RoomEntrance", 10)
		local Exit = Room:WaitForChild("RoomExit", 10)
		if not Entrance or not Exit or not RoomResources:IsAlive(Room) then return end

		while RoomResources:IsAlive(Room) and not PathFound do
			if ToggleOn("ShowEyestalkPathToggle") then
				local EyePath = game:GetService("PathfindingService"):CreatePath({
					AgentCanJump = false, AgentCanClimb = false, WaypointSpacing = 2, AgentRadius = 1, AgentHeight = 1
				})
				RoomResources:TrackInstance(Room, EyePath)
				local Ok = pcall(function() EyePath:ComputeAsync(RootPart.Position, Exit.Position) end)
				if not RoomResources:IsAlive(Room) then RoomResources:ReleaseInstance(Room, EyePath); return end
				if Ok and EyePath.Status == Enum.PathStatus.Success then
					PathFound = true
					local Waypoints = EyePath:GetWaypoints()
					RoomResources:ReleaseInstance(Room, EyePath)
					for _, Waypoint in Waypoints do
						if not RoomResources:IsAlive(Room) then return end
						CreateEyestalkNode(Waypoint.Position)
						task.wait()
					end
                    break
				end
				RoomResources:ReleaseInstance(Room, EyePath)
			end
			task.wait(0.25)
		end
	end
	end)
end)

Groupboxes.Floors_Completion = Tabs.Floors:AddRightGroupbox("Completion")
Groupboxes.Floors_Completion:AddButton({
    Text = "Auto Complete Dam Seek",
    Tooltip = "Automatically teleports to and interacts with each water pump.",
    Func = function()
        if LatestRoom.Value < 100 or Floor ~= "Mines" then
            Functions.Notify({Title = "You must be in Room 200 to do this."})
            return
        end

		local IsCutscene = false
		local CutsceneConnection = RemotesFolder.Cutscene.OnClientEvent:Connect(function()
			IsCutscene = true
			task.wait(7)
			IsCutscene = false
		end)

        local function GetNextPump()
            local Highest = {
                Height = -69420,
                Object = nil
            }
            for _, Object in pairs(Objects.Objectives) do
                if Object.Name == "WaterPump" and Object:GetAttribute("Abysall_Completed") ~= true then
                    if Object.PrimaryPart and Object.PrimaryPart.Position.Y > Highest.Height then
                        Highest.Object = Object
                        Highest.Height = Object.PrimaryPart.Position.Y
                    end
                end
            end
            return Highest.Object
        end

        local function HandlePump(Pump)

            while task.wait(0.1) do
				if IsCutscene then
					continue
				end

                Character:PivotTo(Pump:GetPivot())

                local Prompt = Pump:FindFirstChild("ValvePrompt", true)
                if Prompt then
                    Functions.ForceFirePrompt(Prompt)
                end

                if Pump:GetAttribute("Abysall_Completed") then
                    break
                end
            end
        end

        Functions.Notify({Title = "Attempting to complete the valves.", Body = "Please wait."})
        while task.wait(0.1) do
            local Pump = GetNextPump()
            if Pump then
                HandlePump(Pump)
            else
                break
            end
        end
        Functions.Notify({Title = "Successfully completed the valves."})
    end
})

Groupboxes.Floors_Completion:AddButton({
    Text = "Auto Complete Cringle",
    Tooltip = "Instantly completes the quest.",
    Func = function()
        local TouchPart = CurrentRooms:FindFirstChild("RippleExitDoor", true)
        if TouchPart then
            Character:PivotTo(TouchPart:GetPivot())
        end
    end
})

Groupboxes.Floors_Visuals = Tabs.Floors:AddLeftGroupbox("Visuals")
Groupboxes.Floors_Visuals:AddToggle("ShowSeekPathToggle", {
	Text = "Show Seek Path", Default = false, Tooltip = "Shows you the correct path in seek chases.",
	Risky = Floor ~= "Mines"
})
Toggles.ShowSeekPathToggle:AddColorPicker("ShowSeekPathColor", { Text = "Seek Path", Default = Color3.fromRGB(0, 255, 0), Transparency = 0 })

local function UpdateBeamVisibility(BeamTable, ColorKey, Visible)
	local Vis = Visible and 0 or 1
	local Seq = NumberSequence.new({ NumberSequenceKeypoint.new(0, Vis), NumberSequenceKeypoint.new(1, Vis) })
	for _, Beam in BeamTable do Beam.Transparency = Seq end
end
local function UpdateBeamColor(BeamTable, Value)
	local Seq = ColorSequence.new({ ColorSequenceKeypoint.new(0, Value), ColorSequenceKeypoint.new(1, Value) })
	for _, Beam in BeamTable do Beam.Color = Seq end
end

OnChange("ShowSeekPathToggle", function(V)  UpdateBeamVisibility(Objects.SeekHighlights, "ShowSeekPathColor", V) end)
Options.ShowSeekPathColor:OnChanged(function(V)   UpdateBeamColor(Objects.SeekHighlights, V) end)

Groupboxes.Floors_Visuals:AddToggle("ShowEyestalkPathToggle", {
	Text = "Show Eyestalk Path", Default = false, Tooltip = "Shows you the correct path in the eyestalk chase.",
	Risky = Floor ~= "Garden"
})
Toggles.ShowEyestalkPathToggle:AddColorPicker("ShowEyestalkPathColor", { Text = "Eyestalk Path", Default = Color3.fromRGB(0, 255, 0), Transparency = 0 })
OnChange("ShowEyestalkPathToggle", function(V) UpdateBeamVisibility(Objects.EyestalkHighlights, "ShowEyestalkPathColor", V) end)
Options.ShowEyestalkPathColor:OnChanged(function(V)  UpdateBeamColor(Objects.EyestalkHighlights, V) end)

Groupboxes.Floors_Bypass = Tabs.Floors:AddLeftGroupbox("Bypass")
Groupboxes.Floors_Bypass:AddToggle("RemoveSeekTrigger", {
	Text = "Delete Seek Trigger", Default = false, Tooltip = "Diables the 'Seek' chase trigger.",
	Risky = not (Floor == "Fools" or Floor == "OldHotel"),
	Disabled = not Functions.CheckCompatability({"firetouchinterest"}), DisabledTooltip = Globals.IncompatibleMessage
})
Groupboxes.Floors_Bypass:AddToggle("RemoveFigure", {
	Text = "Delete Figure", Default = false, Tooltip = "Completely removes the entity 'Figure' (doesn't always work).",
	Risky = not (Floor == "Fools" or Floor == "OldHotel" or Floor == "Mines"),
	Disabled = not Functions.CheckCompatability({"isnetworkowner"}), DisabledTooltip = Globals.IncompatibleMessage
})
Groupboxes.Floors_Bypass:AddToggle("AutoRevive", {
	Text = "Infinite Revives", Default = false, Tooltip = "Automatically revives after dying, with unlimited respawns.",
	Risky = not (Floor == "Fools" or Floor == "OldHotel")
})
Groupboxes.Floors_Bypass:AddToggle("FigureGodmode", {
	Text = "Figure Godmode", Default = false, Tooltip = "Prevents 'Figure' from hurting you.",
	Risky = not (Floor == "Fools" or Floor == "OldHotel")
})
Groupboxes.Floors_Bypass:AddDivider()
Groupboxes.Floors_Bypass:AddToggle("RemoveBasementGate",  { Text = "Remove Basement Gate",   Default = false, Tooltip = "Removes the gate from basement rooms.",            Risky = not (Floor == "Fools" or Floor == "OldHotel") })
Groupboxes.Floors_Bypass:AddToggle("RemovePaintingsDoor", { Text = "Remove Paintings Door",  Default = false, Tooltip = "Removes the fireplace doors from painting rooms.", Risky = not (Floor == "Fools" or Floor == "OldHotel") })
Groupboxes.Floors_Bypass:AddToggle("RemoveSkeletonDoor",  { Text = "Remove Skeleton Door",   Default = false, Tooltip = "Removes the skeleton door from the infirmary.",    Risky = Floor ~= "Fools" })

local ObstructionNames = { ThingToOpen = "RemoveBasementGate", MovingDoor = "RemovePaintingsDoor", Wax_Door = "RemoveSkeletonDoor" }
for ObjName, ToggleName in ObstructionNames do
	Toggles[ToggleName]:OnChanged(function(Value)
		for _, Object in Objects.Obstructions do
			if Object.Name == ObjName then
				Object:PivotTo(Value and CFrame.new(-10000, -10000, -10000) or Object:GetAttribute("OriginalPosition"))
			end
		end
	end)
end

Groupboxes.Floors_Farming = Tabs.Floors:AddLeftGroupbox("Farming")
Groupboxes.Floors_Farming:AddToggle("KnobFarm", {
    Text = "Knob Farm",
    Default = false,
    Tooltip = "Automatically gains knobs for you, dies and revives repeatedly.",
})

Groupboxes.Floors_Farming:AddButton({
    Text = "Start Knob Farm",
    Tooltip = "Starts farming knobs, click this when you have enough gold.",
    Func = function()
		if LatestRoom.Value ~= 0 then
			Functions.Notify({Title = "You must be in Room 0 to use this."})
			return
		end

		if LocalPlayer.PlayerGui:FindFirstChild("TopbarUI") then 
			local GoldCount = LocalPlayer.PlayerGui.TopbarUI.Topbar.StatsTopbarHandler.StatModules.Gold.GoldVal
			if GoldCount.Value <= 0 then
				Functions.Notify({Title = "You must have gold to do this."})
				return
			end
		end

        Globals.KnobFarmStarted = true
    end
})

Groupboxes.Floors_Farming:AddDivider()
Groupboxes.Floors_Farming:AddToggle("AutoGlitchFragment", {
	Text = "Auto Glitch Fragment", Default = false,
	Tooltip = "6 kez void'e gider, her seferinde 5 saniye bekler.",
})
OnChange("AutoGlitchFragment", function(Value)
	if not Value then
		Globals.AutoGlitchFragmentRunning = false
		return
	end
	if Globals.AutoGlitchFragmentRunning then return end
	Globals.AutoGlitchFragmentRunning = true
	task.spawn(function()
		local Completed = 0
		Functions.Notify({ Title = "Glitch Fragment baslatildi (6 tur)." })
		while Completed < 6 and ToggleOn("AutoGlitchFragment") do
			local Model = LocalPlayer.Character or Character
			if Model then
				pcall(function() Model:PivotTo(CFrame.new(0, -120, 0)) end)
				Completed += 1
				local Waited = 0
				while Waited < 5 and ToggleOn("AutoGlitchFragment") do
					Waited += task.wait()
				end
			else
				task.wait(1)
			end
		end
		Globals.AutoGlitchFragmentRunning = false
		pcall(function() Toggles.AutoGlitchFragment:SetValue(false) end)
		if Completed >= 6 then
			Functions.Notify({ Title = "Glitch Fragment bitti (6/6)." })
		else
			Functions.Notify({ Title = "Glitch Fragment durduruldu (" .. Completed .. "/6)." })
		end
	end)
end)
Groupboxes.Floors_Farming:AddDivider()
Groupboxes.Floors_Farming:AddButton({
	Text = "Start Death Farm",
	DoubleClick = true,
	Tooltip = "Automatically farms deaths, joining new runs.",
	Func = function()
		loadstring(game:HttpGet("https://raw.githubusercontent.com/arda201415/Abysall/refs/heads/main/Scripts/DeathFarm.luau"))()
	end,

	Disabled = not Functions.CheckCompatability({"fireproximityprompt", "firesignal"}),
	DisabledTooltip = Globals.ImcompatibleMessage
})
Groupboxes.Floors_Farming:AddButton({
	Text = "Copy Death Farm Loadstring",
	DoubleClick = false,
	Tooltip = "Copies the death farm loadstring to your clipboard.",
	Func = function()
		local Clipboard = setclipboard or toclipboard
		if type(Clipboard) ~= "function" then
			Library:Notify("This executor has no clipboard function.")
			return
		end
		Clipboard([==[
			loadstring(game:HttpGet("https://raw.githubusercontent.com/arda201415/Abysall/refs/heads/main/Scripts/DeathFarm.luau"))()
		]==])
		Library:Notify("Loadstring has been copied to your clipboard.")
	end,

	Disabled = not Functions.CheckCompatability({"fireproximityprompt", "firesignal"}),
	DisabledTooltip = Globals.ImcompatibleMessage
})

OnChange("KnobFarm", function(Value)
    if Value then
        Functions.Notify({Title = "Please collect some gold to earn knobs.", Body = "Click 'Start Knob Farm' when you're ready."})
	else
		Globals.KnobFarmStarted = false
    end
end)

Globals.KnobFarmActive = false
Globals.KnobFarmStarted = false
Connections.KnobFarm = Services.RunService.Heartbeat:Connect(function()
	if ToggleOn("KnobFarm") and Globals.KnobFarmStarted then
		if not Globals.KnobFarmActive then
			Globals.KnobFarmActive = true
			if Functions.CheckCompatability({"replicatesignal"}) then
				Abysall.Environment.replicatesignal(LocalPlayer.Kill)
			else
				RemotesFolder.Underwater:FireServer(true)
			end
			while task.wait() do
				if LocalPlayer:GetAttribute("Alive") then
					break
				end
			end
			RemotesFolder.Statistics:FireServer()
			task.wait(0.25)
			Globals.KnobFarmActive = false
		end
	end
end)

local DoorsHookStates = {}
local DoorsHookOwner = {}

local function DetachDoorsHooks()
	for _, State in pairs(DoorsHookStates) do
		if State.Owner == DoorsHookOwner then State.Handler, State.Owner = nil, nil end
	end
end

local function InstallDoorsHook(Name, Handler)
	local Shared = getgenv().AbysallDoorsHooks
	if type(Shared) ~= "table" then
		Shared = {}
		getgenv().AbysallDoorsHooks = Shared
	end
	local State = Shared[Name]
	if not (type(State) == "table" and State.Version == 1 and State.Installed) then
		local Environment = Abysall.Environment
		local GetMethod = Environment.getnamecallmethod
		local Original
		local GetRaw = Environment.getrawmetatable or getrawmetatable
		if type(GetRaw) == "function" then
			local Ok, Meta = pcall(GetRaw, game)
			if Ok and type(Meta) == "table" then Original = rawget(Meta, Name) end
		end
		local Clone = Environment.clonefunction or clonefunction
		if type(Original) == "function" then
			local Function = Original
			Original = nil
			if type(Clone) == "function" then
				local Ok, Copy = pcall(Clone, Function)
				if Ok and type(Copy) == "function" then Original = Copy end
			end
		end
		-- A raw function can be mutated in place by hookmetamethod. Only a clone
		-- is a safe fallback if the executor does not return the original.
		if Name == "__index" and type(Original) ~= "function" and type(Original) ~= "table" then
			-- Preserve support for normal hookmetamethod implementations without
			-- getrawmetatable/clonefunction; probe only a disposable table first.
			local Probe = setmetatable({}, { __index = Environment.newcclosure(function() return nil end) })
			local Ok, Returned = pcall(Environment.hookmetamethod, Probe, "__index", Environment.newcclosure(function() return nil end))
			if not Ok or type(Returned) ~= "function" then
				Library:Notify("MoveDirection hook skipped: cannot capture the original __index.")
				return
			end
		end
		State = { Version = 1, Original = Original }
		local Wrapper
		if Name == "__namecall" then
			Wrapper = Environment.newcclosure(function(Self, ...)
				local Method = GetMethod()
				local Active = State.Handler
				local Args
				if Active then
					Args = table.pack(...)
					local Ok, Blocked = pcall(Active, Self, Method, Args)
					if Ok and Blocked then return end
				end
				if type(State.Original) == "function" then
					if Args then return State.Original(Self, table.unpack(Args, 1, Args.n)) end
					return State.Original(Self, ...)
				end
				local Direct = Self[Method]
				if type(Direct) == "function" then
					if Args then return Direct(Self, table.unpack(Args, 1, Args.n)) end
					return Direct(Self, ...)
				end
				return nil
			end)
		else
			Wrapper = Environment.newcclosure(function(Self, Property)
				local Real
				if type(State.Original) == "function" then Real = State.Original(Self, Property)
				else Real = State.Original[Property] end
				local Active = State.Handler
				if Active then
					local Ok, Value = pcall(Active, Self, Property, Real)
					if Ok then return Value end
				end
				return Real
			end)
		end
		local Ok, Returned = pcall(Environment.hookmetamethod, game, Name, Wrapper)
		if not Ok then
			Library:Notify("Hook failed (" .. Name .. "): " .. tostring(Returned))
			return
		end
		if type(Returned) == "function" or (Name == "__index" and type(Returned) == "table") then State.Original = Returned end
		State.Installed = true
		Shared[Name] = State
	end
	DoorsHookStates[Name] = State
	State.Owner, State.Handler = DoorsHookOwner, Handler
end

if Functions.CheckCompatability({"hookmetamethod", "newcclosure", "getnamecallmethod"}) then
	InstallDoorsHook("__namecall", function(Self, Method, Args)
			if Self.Name == "Crouch" and Method == "FireServer" then
				if ToggleOn("CrouchSpoof") or ToggleOn("PositionSpoof") then
					Args[1] = true
				end
				Args[2] = true
				Args.n = math.max(Args.n, 2)
			end

			if Self.Name == "ClutchHeartbeat" and Method == "FireServer" and ToggleOn("AutoHeartbeatMinigame") or Self.Name == "HideMonster" and Method == "FireServer" and ToggleOn("AutoHeartbeatMinigame") then
				return true
			end

			if Self.Name == "MotorReplication" and Method == "FireServer" then
				local DoBypass = (ToggleOn("BypassEyes") and Globals.IsEyes) or (ToggleOn("BypassLookman") and Globals.IsLookman) or ShouldSpoofCreakLook()
				if DoBypass then
					if Floor == "Fools" or Floor == "OldHotel" then
						Args[1] = 0 Args[2] = (Globals.SpoofOffset == 200 and 65 or -65) Args[3] = 0 Args[4] = false
						Args.n = math.max(Args.n, 4)
					else
						Args[1] = -650
						Args.n = math.max(Args.n, 1)
					end
				end
			end
	end)

    InstallDoorsHook("__index", function(Self, Property, Real)
        if Property == "MoveDirection" and Self == Humanoid and Globals.RoomsAutoWalkActive and ToggleOn("RoomsAutoWalkSpoofFootsteps") and Floor == "Rooms" and not Character:GetAttribute("Hiding") then
            return RootPart.CFrame.LookVector
        end
        
        return Real
    end)
end

if Services.ReplicatedStorage:FindFirstChild("ModulesClient") then
	ClientModules = Services.ReplicatedStorage.ModulesClient
else
	ClientModules = Services.ReplicatedStorage.ClientModules
end

Modules = {
	Glitch         = ClientModules.EntityModules.Glitch,
	Shade          = ClientModules.EntityModules.Shade,
	Void           = ClientModules.EntityModules:FindFirstChild("Void"),
	SpiderJumpscare = nil,
	A90            = nil,
	Screech        = nil,
	Dread          = nil,
	GlitchScreech  = nil,
}

local CharacterOldConnectionKeys = {
	"MainHandler", "JumpHandler", "SlideHandler", "LibraryCodeHandler1", "LibraryCodeHandler2",
	"OxygenConnection", "AnimationHandler", "AutoHideConnection", "AutoReviveHandler",
	"SHMFixer", "AnticheatDisabler", "AnticheatEnableDetector1", "AnticheatEnableDetector2",
	"AutoSteerMinecartDuckHandler", "AutoSolveAnchorsConnection", "InfiniteJumpsConnection1", "InfiniteJumpsConnection2",
	"FootstepHandler"
}

Globals.IsTyping = false
Connections.TextBoxConnection1 = Services.UserInputService.TextBoxFocused:Connect(function()
	Globals.IsTyping = true
end)
Connections.TextBoxConnection2 = Services.UserInputService.TextBoxFocusReleased:Connect(function()
	Globals.IsTyping = false
end)

Functions.HandleCharacter = function(NewCharacter)
	Functions.StopVelocityManipulation()
	if Globals.ManipulateBody then Globals.ManipulateBody:Destroy(); Globals.ManipulateBody = nil end
	for _, Key in CharacterOldConnectionKeys do
		if Connections[Key] then
			Connections[Key]:Disconnect()
			Connections[Key] = nil
		end
	end

	while not LocalPlayer.PlayerGui:FindFirstChild("MainUI") do
		task.wait()
	end

	Character = NewCharacter
	Humanoid = NewCharacter:WaitForChild("Humanoid", 9e9)
	RootPart = NewCharacter:WaitForChild("HumanoidRootPart", 9e9)
	Camera   = Services.Workspace.CurrentCamera

	Globals.OldCamera = Camera
	Globals.MainUI = LocalPlayer.PlayerGui.MainUI

	Collision = NewCharacter:WaitForChild("Collision")
	CollisionPart  = NewCharacter:FindFirstChild("CollisionPart") or NewCharacter:FindFirstChild("Collision")
	CollisionClone = Collision:Clone()
	CollisionClone.Parent = NewCharacter
	CollisionClone.Name = "CollisionClone"
	CollisionClone.Massless = true

	CollisionPartClone = CollisionPart:Clone()
	CollisionPartClone.Parent = NewCharacter
	CollisionPartClone.Name = "CollisionPartClone"
	CollisionPartClone.CanCollide = false
	CollisionPartClone.Massless = true

	if CollisionPartClone:FindFirstChild("CollisionCrouch") then
		CollisionPartClone.CollisionCrouch:Destroy()
	end

	Character:SetAttribute("SpeedBoost", 0)
	Character:SetAttribute("SpeedBoostBehind", 0)
	Character:SetAttribute("SpeedBoostExtra", 0)

	OldJump  = NewCharacter:GetAttribute("CanJump")
	OldSlide = NewCharacter:GetAttribute("CanSlide")

	if ToggleOn("EnableCharacterJump")  then Character:SetAttribute("CanJump",  true) end
	if ToggleOn("EnableCharacterSlide") then Character:SetAttribute("CanSlide", true) end

	if Functions.CheckCompatability({"require"}) then
		Main_Game = Abysall.Environment.require(Globals.MainUI.Initiator.Main_Game)
	end

	if Main_Game and ToggleOn("RemoveCameraBobbing") then
		Main_Game.spring.Speed = 9e9
	end

	if Main_Game and Functions.CheckCompatability({"require"}) then
		local Controls = require(LocalPlayer.PlayerScripts.PlayerModule):GetControls()
		local OriginalGetMoveVector = Controls.GetMoveVector
		Globals.OriginalGetMoveVector = OriginalGetMoveVector
		Controls.GetMoveVector = function(...)
			if ToggleOn("AutoSteerMinecart") and Floor == "Mines" then
				local Node = Globals.NearestTurnNode
				if Node and Functions.GetMinecart() then
					local Turn = Node:GetAttribute("Turn")
					return Turn == "Left" and Vector3.new(-1, 0, 0) or Turn == "Right" and Vector3.new(1, 0, 0) or Vector3.zero
				end
			end
			return OriginalGetMoveVector(...)
		end
	end

	Globals.AutoMinecartDucked = false
	Globals.LastDuck = tick()
	Connections.AutoSteerMinecartDuckHandler = Services.RunService.Heartbeat:Connect(function()
		if not ToggleOn("AutoSteerMinecart") or not Functions.GetMinecart() or tick() - Globals.LastDuck < 0.1 then return end
		Globals.NearestTurnNode = Functions.GetNearestTurnNode()

		if not Globals.AutoMinecartDucked and Functions.GetNearestDuckBoard() then
			Main_Game.crouch(true)
			Globals.AutoMinecartDucked = true
		elseif not Functions.GetNearestDuckBoard() and Globals.AutoMinecartDucked then
			Main_Game.crouch(false)
			Globals.AutoMinecartDucked = false
		end
		if Main_Game then
			Main_Game.fovtarget = Options.FieldOfView.Value
		else
			Camera.FieldOfView = Options.FieldOfView.Value
		end
		Globals.LastDuck = tick()
	end)

	Globals.AnticheatDisabled = false

	local UIModules = Globals.MainUI.Initiator.Main_Game.RemoteListener.Modules
	Modules.A90             = UIModules:FindFirstChild("A90")
	Modules.Screech         = UIModules.Screech
	Modules.Dread           = UIModules:FindFirstChild("Dread")
	Modules.SpiderJumpscare = UIModules.SpiderJumpscare

	if ToggleOn("RemoveScreech")    then Modules.Screech.Name = "Screech_Disabled" end
	if ToggleOn("RemoveA90") and Modules.A90   then Modules.A90.Name = "A90_Disabled" end
	if ToggleOn("RemoveDread") and Modules.Dread then Modules.Dread.Name = "Dread_Disabled" end
	if ToggleOn("DisableTimothyJumpscare") then Modules.SpiderJumpscare.Name = "SpiderJumpscare_Disabled" end

	if ToggleOn("DisableHideVignette") then
		local Vignette = Globals.MainUI:FindFirstChild("HideVignette") or Globals.MainUI.MainFrame:FindFirstChild("HideVignette")
		if Vignette then Vignette.Image = "Disabled" end
	end
	if ToggleOn("RemoveInteractingSounds") then
		local PS = Globals.MainUI.Initiator.Main_Game.PromptService
		PS.Triggered.Volume = 0
		PS.Holding.Volume   = 0
		PS.Notification.Volume = 0
		Globals.MainUI.Initiator.Main_Game.Reminder.Caption.Volume = 0
	end
	if ToggleOn("DisableEntityJumpscares") then
		local JS = Globals.MainUI.Initiator.Main_Game.RemoteListener:FindFirstChild("Jumpscares")
		if JS then JS.Name = "Jumpscares_Disabled" end
	end
    local Cutscenes = Globals.MainUI.Initiator.Main_Game.RemoteListener.Cutscenes
    for _, Object in pairs(Cutscenes:GetChildren()) do
        if table.find(CutsceneNames, Object.Name) and Object:IsA("ModuleScript") then
            Object:SetAttribute("OriginalName", Object.Name)
            if ToggleOn("RemoveCutscenes") then
                Object.Name = Object.Name .. "_Disabled"
            end
        end
    end
    for _, Object in pairs(FloorReplicated:GetChildren()) do
        if table.find(CutsceneNames, Object.Name) and Object:IsA("ModuleScript") then
            Object:SetAttribute("OriginalName", Object.Name)
            if ToggleOn("RemoveCutscenes") then
                Object.Name = Object.Name .. "_Disabled"
            end
        end
    end

	CustomPhysics = PhysicalProperties.new(
		100,
		RootPart.CustomPhysicalProperties.Friction,
		RootPart.CustomPhysicalProperties.Elasticity,
		RootPart.CustomPhysicalProperties.FrictionWeight,
		RootPart.CustomPhysicalProperties.ElasticityWeight
	)
	for _, Part in NewCharacter:GetDescendants() do
		if Part:IsA("BasePart") then
			PartProperties[Part] = Part.CustomPhysicalProperties
			if ToggleOn("RemoveAcceleration") then
				Part.CustomPhysicalProperties = CustomPhysics
			end
		end
	end

	Connections.LibraryCodeHandler1 = LocalPlayer.PlayerGui.PermUI.Hints.ChildAdded:Connect(function()
		if ToggleOn("NotifyLibraryCode") then
			local Code = Functions.GetLibraryCode()
			if Code and not Code:find("_") and not Globals.LibraryCodeFound then
				local Lock = Services.Workspace:FindFirstChild("Padlock", true)
				Functions.Notify({ Title = "Padlock code found!", Body = "The code is: '" .. Code .. "'", Time = ToggleOn("NotifyKeepNotifications") and Lock or 15 })
				Globals.LibraryCodeFound = true
			end
		end
	end)

	Connections.LibraryCodeHandler2 = Character.ChildAdded:Connect(function(Child)
		if (Child.Name == "LibraryHintPaper" or Child.Name == "LibraryHintPaperHard") and ToggleOn("NotifyLibraryCode") then
			local Code = Functions.GetLibraryCode()
			if Code and not Code:find("_") and not Globals.LibraryCodeFound then
				local Lock = Services.Workspace:FindFirstChild("Padlock", true)
				Functions.Notify({ Title = "Padlock code found!", Body = "The code is: '" .. Code .. "'", Time = ToggleOn("NotifyKeepNotifications") and Lock or 15 })
				Globals.LibraryCodeFound = true
			end
		end
	end)

	Connections.FootstepHandler = Character.ChildAdded:Connect(function(Object)
		if Object:IsA("Sound") and Object.Name == "Sound" and ToggleOn("RemoveFootstepSounds") then
			Object.Volume = 0
		end
	end)

	Globals.OldOxygen = Character:GetAttribute("Oxygen")
	Connections.OxygenConnection = Character:GetAttributeChangedSignal("Oxygen"):Connect(function()
		local NewOxy = Character:GetAttribute("Oxygen")
		if NewOxy < Globals.OldOxygen and ToggleOn("NotifyOxygen") then
			Functions.Caption(Functions.FormatOxygen(NewOxy), true)
		end
		Globals.OldOxygen = NewOxy
	end)

	Connections.AutoReviveHandler = LocalPlayer:GetAttributeChangedSignal("Alive"):Connect(function()
		if LocalPlayer:GetAttribute("Alive") == false and ToggleOn("AutoRevive") then
			if Floor == "Fools" or Floor == "OldHotel" then
				while LocalPlayer:GetAttribute("Alive") ~= true do
					RemotesFolder.Revive:FireServer()
					task.wait(0.5)
				end
			end
		end
	end)

	Connections.SHMFixer = RootPart:GetPropertyChangedSignal("Anchored"):Connect(function()
		task.wait()
		if Floor == "Fools" and RootPart.Anchored and Character:GetAttribute("Hiding") ~= true then
			RootPart.Anchored = false
		end
	end)

	Connections.AnticheatDisabler = Character:GetAttributeChangedSignal("Climbing"):Connect(function()
		if Character:GetAttribute("Climbing") == true and ToggleOn("DisableAnticheat") and not Globals.AnticheatDisabled then
			task.wait(0.25)
			Character:SetAttribute("Climbing", false)
			Functions.Notify({ Title = "Successfully disabled the anticheat.", Body = "It will be re-enabled after a cutscene or halt room." })
			Globals.AnticheatDisabled = true
		end
	end)

	Connections.AnticheatEnableDetector1 = RemotesFolder:WaitForChild("Cutscene").OnClientEvent:Connect(function(CutsceneName)
		if Globals.AnticheatDisabled and not CutsceneName:find("SewerSeek") then
			Globals.AnticheatDisabled = false
			Functions.Notify({ Title = "The anticheat has been re-enabled.", Body = "Interact with a ladder to disable it again." })
		end
	end)

	Connections.AnticheatEnableDetector2 = RemotesFolder:WaitForChild("UseEnemyModule").OnClientEvent:Connect(function(ModuleName)
		if ModuleName == "Void" or ModuleName == "Glitch" then
			if Globals.AnticheatDisabled then
				Globals.AnticheatDisabled = false
				Functions.Notify({ Title = "The anticheat has been re-enabled.", Body = "Interact with a ladder to disable it again." })
			end
			LocalPlayer:SetAttribute("CurrentRoom", LatestRoom.Value)
		end
	end)

	Connections.AnimationHandler = Character.ChildAdded:Connect(function()
		local ToolNames = { "Lockpick","Shears","SkeletonKey","Key","GeneratorFuse","KeyElectrical","KeyBackdoor","KeyIron", "Multitool" }
		local Tool
		for _, Name in ToolNames do
			Tool = Character:FindFirstChild(Name)
			if Tool then break end
		end
		if not Tool then return end

		local UseAnim = Tool:FindFirstChild("use", true) or Tool:FindFirstChild("promptanim", true)
		if UseAnim then
			UseAnim = Humanoid:LoadAnimation(UseAnim)
			UseAnim.Priority = Enum.AnimationPriority.Action4
			Globals.UseAnimation = UseAnim
		end
		local UseAnimBreak = Tool:FindFirstChild("usefinish", true) or Tool:FindFirstChild("promptanimend", true) or Tool:FindFirstChild("lockpickuse", true)
		if UseAnimBreak then
			UseAnimBreak = Humanoid:LoadAnimation(UseAnimBreak)
			UseAnimBreak.Priority = Enum.AnimationPriority.Action4
			Globals.UseAnimationBreak = UseAnimBreak
		end
	end)

	Connections.JumpHandler = Character:GetAttributeChangedSignal("CanJump"):Connect(function()
		local Val = Character:GetAttribute("CanJump")
		if ToggleOn("EnableCharacterJump") and Val ~= true or not ToggleOn("EnableCharacterJump") then
			OldJump = Val
		end
		if ToggleOn("EnableCharacterJump") then Character:SetAttribute("CanJump", true) end
	end)

	Connections.SlideHandler = Character:GetAttributeChangedSignal("CanSlide"):Connect(function()
		local Val = Character:GetAttribute("CanSlide")
		if ToggleOn("EnableCharacterSlide") and Val ~= true or not ToggleOn("EnableCharacterSlide") then
			OldSlide = Val
		end
		if ToggleOn("EnableCharacterSlide") then Character:SetAttribute("CanSlide", true) end
	end)

	Connections.InfiniteJumpsConnection1 = Services.UserInputService.InputBegan:Connect(function(Input)
		if Input.KeyCode == Enum.KeyCode.Space and ToggleOn("InfiniteJumps") and not Globals.IsTyping then
			Humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
		end
	end)

	local JumpButton = Globals.MainUI.MainFrame.MobileButtons:FindFirstChild("JumpButton")
	if JumpButton then
		Connections.InfiniteJumpsConnection2 = JumpButton.MouseButton1Down:Connect(function()
			if ToggleOn("InfiniteJumps") then
				Humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
			end
		end)
	end

	Globals.SpoofOffset = 0
	Globals.LastAutoHide = tick()
	Connections.AutoHideConnection = Services.RunService.Heartbeat:Connect(function()
		if not ToggleOn("AutoClosetToggle") or tick() - Globals.LastAutoHide <= 0.1 then
			Globals.AutoClosetActive = false
			return
		end
		local Entity = Functions.GetNearestEntity(true, Options.AutoClosetEntityList.Value)
		if Entity then
			local Closet = Functions.GetNearestHidingSpot()
			if Character:GetAttribute("Hiding") ~= true and Closet then
				Globals.AutoClosetActive = true
				Functions.ForceFirePrompt(Closet.HidePrompt)
			end
			if Character:GetAttribute("Hiding") then
				if ToggleOn("SpectateEntityToggle") and Entity.PrimaryPart then
					Globals.SpectateEntity = Entity
				end
			end
		elseif Character:GetAttribute("Hiding") == true then
			Globals.SpectateEntity = nil
			Globals.AutoClosetActive = false
			RemotesFolder.CamLock:FireServer()
		else
			Globals.SpectateEntity = nil
		end
		Globals.LastAutoHide = tick()
	end)

	Globals.LastAutoAnchor = tick()
	Connections.AutoSolveAnchorsConnection = Services.RunService.Heartbeat:Connect(function()
		if not ToggleOn("AutoSolveAnchors") then return end
		if not Globals.MainUI:FindFirstChild("AnchorHintFrame") then return end
		if tick() - Globals.LastAutoAnchor <= 0.1 then return end
		local Anchor = Functions.GetCurrentAnchor()
		if Anchor and LocalPlayer:DistanceFromCharacter(Anchor.PrimaryPart.Position) < Anchor.ActivateEventPrompt.MaxActivationDistance and not Anchor:GetAttribute("Activated") then
			Anchor:WaitForChild("AnchorRemote"):InvokeServer(Globals.MainUI.AnchorHintFrame.Code.Text)
		end
		Globals.LastAutoAnchor = tick()
	end)

	Globals.FlyBody = Instance.new("BodyVelocity")
	Globals.FlyBody.MaxForce = Vector3.new(9e9, 9e9, 9e9)

	Globals.SelfKilled = false
	Globals.ThirdPersonParts = {}
	for _, Object in Character:GetDescendants() do
		if Object:IsA("Accessory") and Object:FindFirstChild("Handle") then
			table.insert(Globals.ThirdPersonParts, Object.Handle)
		end
	end
	table.insert(Globals.ThirdPersonParts, Character:WaitForChild("Head"))

	Globals.LastAnimationCheck = tick()
	Globals.LastCrouchFire = tick()
	local RayParams = RaycastParams.new()
	RayParams.FilterType = Enum.RaycastFilterType.Exclude

	local MainFrame = Globals.MainUI:FindFirstChild("MainFrame")
	if MainFrame and MainFrame:FindFirstChild("SurgeVignette") then
		Globals.SurgeFrame = MainFrame.SurgeVignette
		if ToggleOn("RemoveSurge") then
			Globals.SurgeFrame.Name = "SurgeVignette_Disabled"
		end
	end

	-- ============================================================================
-- NOCLIP WALL BYPASS
--
-- Doors'un server tarafi bir anti-cheat'i var: karakter duvarin ICINE girdigi
-- anda (~0.5 sn icinde) son guvenli konuma ışınlıyor. Normal noclip
-- (CanCollide = false) bu yuzden duvardan gecerken geri firlatiliyor.
--
-- Toplulugun (Deivid) kullandigi cozum: karakter duvara GIRMEDEN once
-- 1) 1000 stud yukarı ışınlanıyor  -> server karakteri "duvar disinda" goruyor,
-- 2) yukseklikte duvarin arkasina geciliyor,
-- 3) normal yere iniyor.
-- Boylece server hicbir zaman karakteri duvar icinde gormuyor.
--
-- Burada topluluk yonteminden farkli olarak:
--  - duvar kamerenin baktigi yonde ve karakterden daha Once tespit ediliyor
--    (Varsayilan yontem 0.5 studdu, yani karakter duvara girmis oluyordu),
--  - gecis yolu kameranin yatay bakis yonune gore hesaplaniyor,
--  - karakter duvara dogru basiyor mu kontrol ediliyor (bosuna ışınlama olmaz),
--  - hiz/aci/state temizligi yapiliyor (anti-cheat'e yakalanmamak icin).
-- ============================================================================
local NoclipBypassParams = RaycastParams.new()
NoclipBypassParams.FilterType = Enum.RaycastFilterType.Exclude
NoclipBypassParams.IgnoreWater = true
NoclipBypassParams.RespectCanCollide = true

local NoclipBypassOverlap = OverlapParams.new()
NoclipBypassOverlap.FilterType = Enum.RaycastFilterType.Exclude
NoclipBypassOverlap.MaxParts = 4

Globals.NoclipBypassBusy = false
Globals.NoclipBypassCooldown = 0
Globals.NoclipBypassCount = 0

Functions.GetNoclipBypassFilter = function()
	local Filter = {}
	if Character then table.insert(Filter, Character) end
	if CollisionClone    then table.insert(Filter, CollisionClone) end
	if CollisionPartClone then table.insert(Filter, CollisionPartClone) end
	if Globals.ManipulateBody then table.insert(Filter, Globals.ManipulateBody) end
	if Globals.FlyBody       then table.insert(Filter, Globals.FlyBody) end
	return Filter
end

Functions.IsInsideWall = function(Filter)
	local Root = Character and Character:FindFirstChild("HumanoidRootPart")
	if not Root then return false end
	-- Maliyet icin 10 Hz ile sinirla
	if tick() - (Globals.NoclipBypassOverlapTick or 0) < 0.1 then return false end
	Globals.NoclipBypassOverlapTick = tick()
	NoclipBypassOverlap.FilterDescendantsInstances = Filter
	local Ok, Parts = pcall(function()
		return Services.Workspace:GetPartBoundsInBox(
			Root.Position + Vector3.new(0, 1, 0),
			Vector3.new(1.4, 1.4, 1.4),
			NoclipBypassOverlap
		)
	end)
	if not Ok or not Parts then return false end
	for _, Part in ipairs(Parts) do
		if Part:IsA("BasePart") and Part.CanCollide then return true end
	end
	return false
end

Functions.CrossWallBypass = function()
	local Root = Character and Character:FindFirstChild("HumanoidRootPart")
	if not Root or not Camera or not Root:IsDescendantOf(Services.Workspace) then return false end
	if tick() < Globals.NoclipBypassCooldown then return false end

	-- 1) duvara dogru bakiyon mu? (yatay bakis yonu)
	local Look = Camera.CFrame.LookVector
	Look = Vector3.new(Look.X, 0, Look.Z)
	if Look.Magnitude < 0.05 then return false end
	Look = Look.Unit

	-- 2) karakter duvara dogru basiyor mu? (bosuna ışınlama olmasin)
	local MoveWorld = nil
	local Move = Services.UserInputService:GetMoveVector()
	if Move and Move.Magnitude > 0.15 then
		MoveWorld = Camera.CFrame:VectorToWorldSpace(Vector3.new(Move.X, 0, -Move.Y))
	else
		local MoveDirection = Humanoid and Humanoid.MoveDirection
		if MoveDirection and MoveDirection.Magnitude > 0.15 then
			MoveWorld = Vector3.new(MoveDirection.X, 0, MoveDirection.Z)
		end
	end
	if not MoveWorld or MoveWorld.Magnitude < 0.05 then return false end
	MoveWorld = MoveWorld.Unit
	if MoveWorld:Dot(Look) < 0.3 then return false end

	-- 3) duvar tespiti: onunde collidable bir parca var mi?
	local Filter = Functions.GetNoclipBypassFilter()
	NoclipBypassParams.FilterDescendantsInstances = Filter

	local Reach = Options.NoclipBypassReach and Options.NoclipBypassReach.Value or 3
	local Origin = Root.Position + Vector3.new(0, 1.2, 0)
	local Result = Services.Workspace:Raycast(Origin, Look * Reach, NoclipBypassParams)

	local Forward = 0
	if Result and Result.Instance and Result.Instance.CanCollide then
		Forward = math.max(Result.Distance + 1.5, 2)
	elseif Functions.IsInsideWall(Filter) then
		-- karakter zaten duvara girmis: kameraya gore duvarin arkasina gec
		Forward = 3
	else
		return false
	end

	-- 4) gecis
	local Height = Options.NoclipBypassHeight and Options.NoclipBypassHeight.Value or 1000
	local StartCF = Root.CFrame
	local Rotation = StartCF - StartCF.Position
	local Target = Root.Position + Look * Forward

	Globals.NoclipBypassCooldown = tick() + 0.45
	Globals.NoclipBypassCount = Globals.NoclipBypassCount + 1
	Globals.NoclipBypassPrePos = Root.Position

	local OldAnchored = Root.Anchored
	Root.Anchored = true
	pcall(function() Root.AssemblyLinearVelocity = Vector3.zero end)
	pcall(function() Root.AssemblyAngularVelocity = Vector3.zero end)

	-- Yukari: server'in guvenli konum kaydini (duvar disinda) guncellemesi icin
	pcall(function() Character:PivotTo(CFrame.new(StartCF.Position + Vector3.new(0, Height, 0)) * Rotation) end)
	task.wait()

	-- Yukseklikte duvarin diger tarafi
	local High = Target + Vector3.new(0, Height, 0)
	pcall(function() Character:PivotTo(CFrame.new(High) * Rotation) end)
	task.wait()

	-- Normal yukseklige in
	pcall(function() Character:PivotTo(CFrame.new(Target) * Rotation) end)
	task.wait(0.1)

	pcall(function() Root.AssemblyLinearVelocity = Vector3.zero end)
	pcall(function() Root.AssemblyAngularVelocity = Vector3.zero end)
	pcall(function() Root.Anchored = OldAnchored end)
	if Humanoid then
		pcall(function() Humanoid:ChangeState(Enum.HumanoidStateType.Running) end)
	end
	Globals.NoclipBypassPostPos = Root.Position
	return true
end

Connections.NoclipBypass = Services.RunService.RenderStepped:Connect(function()
	if not ToggleOn("NoclipToggle") or not ToggleOn("NoclipBypassToggle") then
		Globals.NoclipBypassPostPos = nil
		Globals.NoclipBypassPrePos  = nil
		return
	end
	if ToggleOn("FlyToggle") or ToggleOn("VelocityManipulationToggle") then return end

	local Root = Character and Character:FindFirstChild("HumanoidRootPart")
	if not Root then return end

	-- Anti-cheat reset tespiti: gecis yapildiktan sonra karakter tekrar
	-- basladigi konuma donulduyse server gecisi yakalamis demektir.
	if not Globals.NoclipBypassBusy and Globals.NoclipBypassPostPos and Globals.NoclipBypassPrePos then
		local Now = Root.Position
		if (Now - Globals.NoclipBypassPostPos).Magnitude > 20
			and (Now - Globals.NoclipBypassPrePos).Magnitude < 8
		then
			Globals.NoclipBypassPostPos = nil
			Globals.NoclipBypassResets = (Globals.NoclipBypassResets or 0) + 1
			if Globals.NoclipBypassResets >= 3 then
				Globals.NoclipBypassResets = 0
				Globals.NoclipBypassBlockedUntil = tick() + 10
				if not Globals.NoclipBypassWarned then
					Globals.NoclipBypassWarned = true
					Functions.Notify({
						Title = "Noclip Bypass",
						Body = "Anti-cheat gecisi yakaladi. 'Bypass Height' degerini degistirip tekrar dene."
					})
				end
			end
		end
	end

	if Globals.NoclipBypassBusy then return end
	if tick() < (Globals.NoclipBypassBlockedUntil or 0) then return end

	Globals.NoclipBypassBusy = true
	task.spawn(function()
		pcall(Functions.CrossWallBypass)
		Globals.NoclipBypassBusy = false
	end)
end)

Connections.MainHandler = Services.RunService.RenderStepped:Connect(function(Delta)
		if Services.Workspace:FindFirstChild("Camera") then
			Camera = Services.Workspace:FindFirstChild("Camera")
		end

		if ToggleOn("SpeedBoostToggle") then
			Humanoid.WalkSpeed = Functions.GetCurrentSpeed() + Options.SpeedBoostSlider.Value
		end

		if Globals.Lagging or (Options.SpeedBoostSlider.Value <= 6 and Options.FlySpeed.Value <= 21) then
			CollisionPartClone.Massless = true
		end

		Globals.IsEyes    = Services.Workspace:FindFirstChild("Eyes") ~= nil or Services.Workspace:FindFirstChild("Lookman") ~= nil
		Globals.IsLookman = Services.Workspace:FindFirstChild("BackdoorLookman") ~= nil
		Globals.IsCreak = IsCreakActive()

		if ToggleOn("AmbientToggle") then
			Services.TweenService:Create(Services.Lighting, TweenInfo.new(0.2, Enum.EasingStyle.Exponential), { Ambient = Options.AmbientColor.Value }):Play()
		end

		if Main_Game then
			if ToggleOn("RemoveCameraShake")     then Main_Game.csgo = CFrame.new() end
			if ToggleOn("ViewmodelOffsetToggle") then
				Main_Game.tooloffset = Vector3.new(Options.ViewmodelOffsetX.Value, Options.ViewmodelOffsetY.Value, Options.ViewmodelOffsetZ.Value)
			else
				Main_Game.tooloffset = Vector3.zero
			end
		end

		if Globals.SelfKilled and Globals.MainUI:FindFirstChild("Statistics") then
			Globals.MainUI.Statistics.Death.Text = "Died to Abysall Hub"
		end

		local MainFrame = Globals.MainUI:FindFirstChild("MainFrame")
		if MainFrame then
			local Effects = MainFrame.Healthbar:FindFirstChild("Effects")
			if Effects and Effects:FindFirstChild("Crouching") then
				Effects.Crouching.Visible = Functions.IsCrouching()
			end
		end

		if (ToggleOn("CrouchSpoof") or ToggleOn("PositionSpoof")) and RemotesFolder:FindFirstChild("Crouch") then
			RemotesFolder.Crouch:FireServer(true, true)
		end

		if Floor ~= "Fools" and Floor ~= "OldHotel" and not Camera:FindFirstChild("MinecartRig") then
			RootPart.CanCollide = false
		end

		for _, Part in Character:GetChildren() do
			if Part:IsA("BasePart") then Part.CanCollide = false end
		end

		if LocalPlayer:GetAttribute("Alive") == true then
			Services.SoundService:WaitForChild("Main").Volume = 1
		end

		if Floor == "OldHotel" or Floor == "Fools" then
			local SpoofOffset = ToggleOn("PositionSpoof") and Functions.GetNearestEntity() and 200 or ToggleOn("FigureGodmode") and Functions.GetNearestFigure() and 200 or 0
		Globals.SpoofOffset = SpoofOffset
			local Target = RootPart.Position + Vector3.new(0, SpoofOffset, 0)
			Functions.SmoothMove(Collision, Target, Delta)
			Functions.SmoothMove(CollisionPart, Target, Delta)
		Collision.CanCollide = false
			if Floor == "Fools" then
				Collision.CollisionCrouch.CanCollide = false
				CollisionClone.CollisionCrouch.CanCollide = false
			end
			RootPart.CanCollide = not (ToggleOn("NoclipToggle") or ToggleOn("VelocityManipulationToggle"))
		else
			Collision.CanCollide = false
			if Collision:FindFirstChild("CollisionCrouch") then Collision.CollisionCrouch.CanCollide = false end

			if CollisionClone:FindFirstChild("CollisionCrouch") then
				local IsCrouch = Functions.IsCrouching()
				CollisionClone.CanCollide = not (ToggleOn("NoclipToggle") or ToggleOn("VelocityManipulationToggle") or IsCrouch)
				CollisionClone.CollisionCrouch.CanCollide = not (ToggleOn("NoclipToggle") or ToggleOn("VelocityManipulationToggle") or not IsCrouch)
			else
				RootPart.CanCollide = not (ToggleOn("NoclipToggle") or ToggleOn("VelocityManipulationToggle"))
			end

		local SpoofY = ToggleOn("PositionSpoof") and 2.328 or 0.18
		Functions.SmoothMove(Collision, RootPart.Position + Vector3.new(0, SpoofY, 0), Delta)
		Functions.SmoothMove(CollisionPart, RootPart.Position + Vector3.new(0, SpoofY, 0), Delta)

		if Collision:FindFirstChild("CollisionCrouch") and CollisionClone:FindFirstChild("CollisionCrouch") then
			local CrouchY = ToggleOn("PositionSpoof") and 1.328 or -0.982
			Functions.SmoothMove(Collision.CollisionCrouch, RootPart.Position + Vector3.new(0, CrouchY, 0), Delta)
			CollisionClone.CollisionCrouch.CollisionGroup = Collision.CollisionCrouch.CollisionGroup
		end
			if CollisionClone:FindFirstChild("CollisionCrouch") then
				CollisionClone.CollisionCrouch.Position = RootPart.Position + Vector3.new(0, ToggleOn("PositionSpoof") and 0.75 or -0.982, 0)
			end
		end

		CollisionClone.CollisionGroup = Collision.CollisionGroup
		CollisionClone.Position = RootPart.Position + Vector3.new(0, ToggleOn("PositionSpoof") and 1.75 or 0.18, 0)

		if ToggleOn("FlyToggle") then
			Globals.FlyBody.Parent = RootPart
			Globals.FlyBody.Velocity = Functions.GetFlyVelocity() * Options.FlySpeed.Value
		else
			Globals.FlyBody.Parent = nil
		end

		local DoEyesBypass = (ToggleOn("BypassEyes") and Globals.IsEyes) or (ToggleOn("BypassLookman") and Globals.IsLookman)
		if DoEyesBypass or ShouldSpoofCreakLook() then
			if Floor == "Fools" or Floor == "OldHotel" then
				Functions.FireMotor(0, (Globals.SpoofOffset == 200 and 65 or -65), 0, false)
			else
				Functions.FireMotor(-650)
			end
		end

		if RemotesFolder:FindFirstChild("Crouch") and tick() - Globals.LastCrouchFire > 0.1 then
			local IsCrouch = Functions.IsCrouching()
			if ToggleOn("CrouchSpoof") or ToggleOn("PositionSpoof") then IsCrouch = true end
			RemotesFolder.Crouch:FireServer(IsCrouch, true)
			Globals.LastCrouchFire = tick()
		end

		if tick() - Globals.LastAnimationCheck > 0.1 then
			local Sliding = false
			for _, Anim in Humanoid:GetPlayingAnimationTracks() do
				if Anim.Name == "Slide" then Sliding = true break end
			end
			Globals.Sliding = Sliding
			Globals.LastAnimationCheck = tick()
		end

		Character:SetAttribute("Sliding", Globals.Sliding)
		if Character:GetAttribute("Crouching") ~= Functions.IsCrouching() then
			Character:SetAttribute("Crouching", Functions.IsCrouching())
		end

		RayParams.FilterDescendantsInstances = { Character }
		local TPOffset = CFrame.new(Options.ThirdPersonOffsetX.Value, Options.ThirdPersonOffsetY.Value, Options.ThirdPersonOffsetZ.Value)
		local Direction = (Camera.CFrame * TPOffset).Position - Camera.CFrame.Position
		local WallResult = Services.Workspace:Spherecast(Camera.CFrame.Position, 0.2, Direction, RayParams)

		if ToggleOn("ThirdPersonToggle") then
			if ToggleOn("ThirdPersonWallCheck") and WallResult and WallResult.Instance.CanCollide then
				local NewPos = Camera.CFrame.Position + Direction.Unit * WallResult.Distance
				Camera.CFrame = CFrame.new(NewPos, NewPos + Camera.CFrame.LookVector)
			else
				Camera.CFrame = Camera.CFrame * TPOffset
			end
		end

		for _, Part in Globals.ThirdPersonParts do
			Part.Transparency = ToggleOn("ThirdPersonToggle") and 0 or 1
			Part.LocalTransparencyModifier = ToggleOn("ThirdPersonToggle") and 0 or 1
		end

		if Globals.SpectateEntity and ToggleOn("AutoClosetToggle") and ToggleOn("SpectateEntityToggle") then
			local Entity = Globals.SpectateEntity

			local CamPosition
			if Options.SpecateEntityMode.Value == "Player to Entity" then
				CamPosition = CFrame.lookAt(Character.Head.Position, Entity.PrimaryPart.Position)
			else
				CamPosition = CFrame.lookAt(Entity.PrimaryPart.Position, Character.Head.Position)
			end

			Camera.CFrame = CamPosition
		end

		if Main_Game then
			task.wait()
			Main_Game.fovtarget = Options.FieldOfView.Value
		else
			Camera.FieldOfView = Options.FieldOfView.Value
		end

		if ToggleOn("RemoveClosetDelay")
			and Humanoid.MoveDirection ~= Vector3.zero
			and (CollisionPart.Anchored or RootPart.Anchored)
			and Character:GetAttribute("AnimatingClient") ~= true
			and Character:GetAttribute("Hiding") == true
		then
			RemotesFolder.CamLock:FireServer()
		end

		local ClosestPlayer = { Distance = math.huge, Object = nil }
		for _, Player in Services.Players:GetPlayers() do
			if Player.Character and Player ~= LocalPlayer then
				local Root = Player.Character:FindFirstChild("HumanoidRootPart")
				if Root then
					local D = (Camera.CFrame.Position - Root.Position).Magnitude
					if D < ClosestPlayer.Distance then
						ClosestPlayer.Distance = D
						ClosestPlayer.Object = Player
					end
				end
			end
		end
		if ClosestPlayer.Object and LocalPlayer:GetAttribute("Alive") ~= true then
			LocalPlayer:SetAttribute("CurrentRoom", ClosestPlayer.Object:GetAttribute("CurrentRoom"))
		end
	end)

	task.wait(1)
	Functions.ApplyPositionSpoof(ToggleOn("PositionSpoof"))

	local Jam = Globals.MainUI.Initiator.Main_Game.Health:FindFirstChild("Jam")
	if Jam and ToggleOn("RemoveJamminMusic") then
		Jam.Volume = 0
		Globals.JamMuffle.Enabled = false
	end
end

Functions.HandleHidingTransparency = function(Model)
	local Parts = {}
	for _, Part in Model:GetDescendants() do
		if Part:IsA("BasePart") then
			Part:SetAttribute("Transparency_Old", Part.Transparency)
			table.insert(Parts, Part)
		end
		if Part.Name == "HiddenPlayer" then
			RoomResources:Connect(Model, Part:GetPropertyChangedSignal("Value"), function()
				for _, P in Parts do
					if P:GetAttribute("Transparency_Old") then
						Services.TweenService:Create(P, TweenInfo.new(0.25, Enum.EasingStyle.Linear), {
							Transparency = (Part.Value == Character and ToggleOn("TransparentHidingSpotsToggle"))
								and Options.TransparentHidingSpotsSlider.Value
								or P:GetAttribute("Transparency_Old")
						}):Play()
					end
				end
			end)
		end
	end
end

Functions.HandleObject = function(Object)
	if not RoomResources:IsAlive(Object) then return end
	RoomProtection:Observe(Object)
	-- Oda atamasi: eskiden her oda icin task.wait() vardi, 50+ odada obje
	-- basina 50 frame -> kuyruk saatlerce birikiyordu. Tek geciste bak.
	if not Object:GetAttribute("ParentRoom") then
		local Parent = Object.Parent
		while Parent and Parent ~= Services.Workspace do
			local N = tonumber(Parent.Name)
			if N and Parent.Parent == CurrentRooms then
				Object:SetAttribute("ParentRoom", N)
				break
			end
			Parent = Parent.Parent
		end
	end
	if not Object:GetAttribute("ParentRoom") and CurrentRooms then
		local Found = nil
		for _, Room in CurrentRooms:GetChildren() do
			if Object:IsDescendantOf(Room) then
				Found = tonumber(Room.Name)
				break
			end
		end
		if Found then Object:SetAttribute("ParentRoom", Found) end
	end

	if Object.Parent == CurrentRooms then
		local FiredampVal = Object:GetAttribute("Firedamp")
		Object:SetAttribute("Firedamp_Old", FiredampVal ~= nil and FiredampVal or false)
		if ToggleOn("DisableFiredampEffect") then
			Object:SetAttribute("Firedamp", false)
		end
	end

	local Name = Object.Name

	if Name == "KeyObtain" then
		RoomResources:Spawn(Object, function()
			task.wait(0.5)
			if Object.Parent then
				if ToggleOn("ObjectiveESPToggle") then Functions.AddESP({ Object = Object, Text = "Door Key", Color = Options.ObjectiveESPColor.Value }, true) end
				table.insert(Objects.Objectives, Object)
			end
		end)
	elseif Name == "ElectricalKeyObtain" then
		RoomResources:Spawn(Object, function()
			task.wait(0.5)
			if Object.Parent then
				if ToggleOn("ObjectiveESPToggle") then Functions.AddESP({ Object = Object, Text = "Electrical Key", Color = Options.ObjectiveESPColor.Value }, true) end
				table.insert(Objects.Objectives, Object)
			end
		end)
	elseif Name == "TimerLever" then
		RoomResources:Spawn(Object, function()
			task.wait(0.5)
			if Object.Parent then
				Object:SetAttribute("AddTime", Object.TakeTimer.TextLabel.Text == "01:00" and 60 or 30)
				if ToggleOn("ObjectiveESPToggle") then Functions.AddESP({ Object = Object, Text = "Time Lever [+" .. Object:GetAttribute("AddTime") .. "s]", Color = Options.ObjectiveESPColor.Value }, true) end
				local Main = Object:WaitForChild("Main", 10)
				local Snd = Main and Main:WaitForChild("SoundToPlay", 10)
				if Snd then
					RoomResources:Once(Object, Snd.Played, function()
						Functions.RemoveESP(Object)
						Functions.BlacklistESP(Object)
					end)
				end
				table.insert(Objects.Objectives, Object)
			end
		end)
	elseif Name == "LiveHintBook" then
		if ToggleOn("ObjectiveESPToggle") then Functions.AddESP({ Object = Object, Text = "Hint Book", Color = Options.ObjectiveESPColor.Value }, true) end
		table.insert(Objects.Objectives, Object)
	elseif Name == "LiveBreakerPolePickup" then
		if ToggleOn("ObjectiveESPToggle") then Functions.AddESP({ Object = Object, Text = "Fuse Breaker", Color = Options.ObjectiveESPColor.Value }, true) end
		for _, Child in Object:GetChildren() do
			if Child.Name == "ActivateEventPrompt" and (Child.MaxActivationDistance == 5 or Child:GetAttribute("MaxActivationDistance_Old") == 5) then
				Child:Destroy()
			end
		end
		table.insert(Objects.Objectives, Object)
	elseif Name == "LibraryHintPaper" or Name == "PickupItem" then
		if ToggleOn("ObjectiveESPToggle") then Functions.AddESP({ Object = Object, Text = "Hint Paper", Color = Options.ObjectiveESPColor.Value }, true) end
		table.insert(Objects.Objectives, Object)
	elseif Name == "MinesAnchor" then
		local Sign = Object:WaitForChild("Sign", 10)
		local CodeText = Sign and Sign:FindFirstChild("TextLabel", true) and Sign.TextLabel.Text or "?"
		if ToggleOn("ObjectiveESPToggle") then Functions.AddESP({ Object = Object, Text = "Anchor [" .. tostring(CodeText) .. "]", Color = Options.ObjectiveESPColor.Value }, true) end
		RoomResources:Once(Object, Object:GetAttributeChangedSignal("Activated"), function()
			Functions.RemoveESP(Object)
			Functions.BlacklistESP(Object)
		end)
		table.insert(Objects.Objectives, Object)
	elseif Name == "WaterPump" then
		if ToggleOn("ObjectiveESPToggle") then
			Functions.AddESP({ Object = Object, Text = "Water Pump", Color = Options.ObjectiveESPColor.Value }, true)
			local Wheel = Object:WaitForChild("Wheel", 5)
			if Wheel then
				Functions.AddESP({ Object = Wheel, Text = "Water Pump", Color = Options.ObjectiveESPColor.Value }, true)
			end
		end
		local Wheel2 = Object:WaitForChild("Wheel", 10)
		local WheelSnd = Wheel2 and Wheel2:FindFirstChild("Sound", true)
		if WheelSnd then
			RoomResources:Once(Object, WheelSnd.Played, function()
				Object:SetAttribute("Abysall_Completed", true)
				Functions.RemoveESP(Object)
				if Object:FindFirstChild("Wheel") then
					Functions.RemoveESP(Object.Wheel)
					Functions.BlacklistESP(Object.Wheel)
				end
			end)
		end
		table.insert(Objects.Objectives, Object)
	elseif Name == "RiftSpawn" then
		if ToggleOn("ObjectiveESPToggle") then Functions.AddESP({ Object = Object, Text = "Rift", Color = Options.ObjectiveESPColor.Value }, true) end
		table.insert(Objects.Objectives, Object)
	elseif Name == "CringlePresent" then
		if ToggleOn("ObjectiveESPToggle") then Functions.AddESP({ Object = Object, Text = "Present", Color = Options.ObjectiveESPColor.Value }, true) end
		local ToolProp = Object:WaitForChild("ToolProp", 10)
		local CringleHL = ToolProp and ToolProp:FindFirstChild("Highlight", true)
		if CringleHL then pcall(function() CringleHL:Destroy() end) end
		table.insert(Objects.Objectives, Object)
	elseif Name == "LeverForGate" then
		if ToggleOn("ObjectiveESPToggle") then Functions.AddESP({ Object = Object, Text = "Gate Lever", Color = Options.ObjectiveESPColor.Value }, true) end
		local LMain = Object:WaitForChild("Main", 10)
		local LSnd = LMain and LMain:WaitForChild("SoundToPlay", 10)
		if LSnd then
			RoomResources:Once(Object, LSnd.Played, function()
				Functions.RemoveESP(Object)
				Functions.BlacklistESP(Object)
			end)
		end
		table.insert(Objects.Objectives, Object)
	elseif Name == "VineGuillotine" then
		if ToggleOn("ObjectiveESPToggle") and Object:FindFirstChild("Lever") then Functions.AddESP({ Object = Object.Lever, Text = "Vine Lever", Color = Options.ObjectiveESPColor.Value }, true) end
		local Lever = Object:WaitForChild("Lever", 10)
		local AEP = Lever and Lever:WaitForChild("ActivateEventPrompt", 10)
		if AEP then
			RoomResources:Once(Object, AEP:GetAttributeChangedSignal("Interactions"), function()
				Functions.RemoveESP(Object)
				Functions.BlacklistESP(Object)
			end)
		end
		table.insert(Objects.Objectives, Object)
	elseif Name == "MandrakeLive" then
		local Hole = Object:FindFirstChild("Hole")
		if ToggleOn("ObjectiveESPToggle") and Options.EntityESPOptions.Value["Mandrake Hole"] and Hole then Functions.AddESP({ Object = Hole, Text = "Mandrake Hole", Color = Options.EntityESPColor.Value }, true) end
		if Hole then table.insert(Objects.Entities, Hole) end
	elseif Name == "MinesGenerator" then
		RoomResources:Spawn(Object, function()
			task.wait(0.75)
			if Object.Parent then
				if ToggleOn("ObjectiveESPToggle") then Functions.AddESP({ Object = Object, Text = "Generator", Color = Options.ObjectiveESPColor.Value }, true) end
				local Lever = Object:WaitForChild("Lever", 10)
				local LeverSnd = Lever and Lever:FindFirstChild("Sound", true)
				if LeverSnd then
					RoomResources:Once(Object, LeverSnd.Played, function()
						Functions.RemoveESP(Object)
						Functions.BlacklistESP(Object)
					end)
				end
				table.insert(Objects.Objectives, Object)
			end
		end)
	elseif Name == "FuseObtain" then
		if ToggleOn("ObjectiveESPToggle") then Functions.AddESP({ Object = Object, Text = "Generator Fuse", Color = Options.ObjectiveESPColor.Value }, true) end
		local Hitbox = Object:WaitForChild("Hitbox", 10)
		local FuseModel = Hitbox and Hitbox:FindFirstChild("FuseModel", true)
		if FuseModel then
			RoomResources:Once(Object, FuseModel:GetPropertyChangedSignal("LocalTransparencyModifier"), function()
				Functions.RemoveESP(Object)
				Functions.BlacklistESP(Object)
			end)
		end
		table.insert(Objects.Objectives, Object)
	elseif Name == "MinesGateButton" then
		if ToggleOn("ObjectiveESPToggle") then Functions.AddESP({ Object = Object, Text = "Gate Button", Color = Options.ObjectiveESPColor.Value }, true) end
		local Gate = Object.Parent and Object.Parent:FindFirstChild("MinesGate")
		local Open = Gate and Gate:FindFirstChild("Main", true) and Gate.Main:FindFirstChild("SoundOpen", true)
		if Open then
			RoomResources:Once(Object, Open.Played, function()
				Functions.RemoveESP(Object)
				Functions.BlacklistESP(Object)
			end)
		end
		table.insert(Objects.Objectives, Object)
	elseif Name == "GardenGateButton" then
		if ToggleOn("ObjectiveESPToggle") then Functions.AddESP({ Object = Object, Text = "Gate Button", Color = Options.ObjectiveESPColor.Value }, true) end
		local Gate = Object.Parent and Object.Parent:FindFirstChild("GardenGate")
		local Col = Gate and Gate:FindFirstChild("Collision", true)
		local GateSound = Col and Col:FindFirstChild("Sound", true)
		if GateSound then
			RoomResources:Once(Object, GateSound.Played, function()
				Functions.RemoveESP(Object)
				Functions.BlacklistESP(Object)
			end)
		end
		table.insert(Objects.Objectives, Object)
	elseif Name == "StairwellFireAlarm" then
		local Target = Object:FindFirstChild("Switch", true) or Object
		if ToggleOn("ObjectiveESPToggle") then Functions.AddESP({ Object = Target, Text = "Fire Alarm", Color = Options.ObjectiveESPColor.Value }, true) end
		table.insert(Objects.Objectives, Target)
	elseif Name == "Ladder" then
		if ToggleOn("LadderESPToggle") then Functions.AddESP({ Object = Object, Text = "Ladder", Color = Options.LadderESPColor.Value }, true) end
		table.insert(Objects.Ladders, Object)
	elseif Name == "TV_Stand" then
		if ToggleOn("EntityESPToggle") and Options.EntityESPOptions.Value["TV Stand"] then Functions.AddESP({ Object = Object, Text = "TV Stand", Color = Options.EntityESPColor.Value }, true) end
		table.insert(Objects.Entities, Object)
	elseif Name == "Door" and Object.Parent and tonumber(Object.Parent.Name) then
		local DoorParts = {}
		for _, Child in Object:GetChildren() do
			if Child.Name == "Door" and Child:IsA("BasePart") then
				table.insert(DoorParts, Child)
			end
		end

		if #DoorParts == 2 then
			local HighlightModel = Instance.new("Model", Object)
			RoomResources:TrackInstance(Object, HighlightModel)
			HighlightModel.Name = "HighlightModel"
			Instance.new("Humanoid", HighlightModel).Name = "HighlightHumanoid"
			HighlightModel:SetAttribute("ParentRoom", tonumber(Object.Parent.Name))

			for _, DoorPart in DoorParts do
				local HP = Instance.new("Part", HighlightModel)
				HP.Transparency = 0.999
				HP.Size = DoorPart.Size
				HP.CanCollide = false
				HP.Anchored = true
				HP.CFrame = DoorPart.CFrame
				HP.Name = "HighlightPart"
				HP.Material = Enum.Material.Plastic
				HP:SetAttribute("ParentRoom", tonumber(Object.Parent.Name))
				local W = Instance.new("WeldConstraint", HP)
				W.Part0 = HP W.Part1 = DoorPart W.Enabled = true
			end
			table.insert(Objects.Doors, HighlightModel)
			if ToggleOn("DoorESPToggle") then Functions.AddESP({ Object = HighlightModel, Text = "Door " .. Functions.GetDoorNumber(Object), Color = Options.DoorESPColor.Value }, true) end
		else
			local Root = Object:WaitForChild("Door", 10)
			if Root then
				local HP = Instance.new("Part", Object)
				RoomResources:TrackInstance(Object, HP)
				HP.Transparency = 0.999
				HP.Size = Root.Size
				HP.CanCollide = false
				HP.Anchored = true
				HP.CFrame = Root.CFrame
				HP.Name = "HighlightPart"
				HP.Material = Enum.Material.Plastic
				HP:SetAttribute("ParentRoom", tonumber(Object.Parent.Name))
				local W = Instance.new("WeldConstraint", HP)
				W.Part0 = HP W.Part1 = Root W.Enabled = true
				local HighlightHumanoid = Instance.new("Humanoid", Object)
				HighlightHumanoid.Name = "HighlightHumanoid"
				RoomResources:TrackInstance(Object, HighlightHumanoid)
				table.insert(Objects.Doors, HP)
				if ToggleOn("DoorESPToggle") then Functions.AddESP({ Object = HP, Text = "Door " .. Functions.GetDoorNumber(Object), Color = Options.DoorESPColor.Value }, true) end
			else
				warn("[Abysall] kapi 'Door' parcasi gelmedi: " .. tostring(Object:GetFullName()))
			end
		end

		local LastDoorFire = tick()
		local DoorConn = RoomResources:Connect(Object, Services.RunService.Heartbeat, function()
			if Object:FindFirstChild("Door") and Object:FindFirstChild("ClientOpen") then
				if LocalPlayer:DistanceFromCharacter(Object.Door.Position) < 75
					and tick() - LastDoorFire > 0.1
					and (ToggleOn("DoorReachToggle") or Functions.GetMinecart())
				then
					Object.ClientOpen:FireServer()
					LastDoorFire = tick()
				end
			end
		end)
		Object:WaitForChild("Door", 10)
		local DoorInst = Object:FindFirstChild("Door")
		if DoorInst then
			local OpenSound = DoorInst:WaitForChild("Open", 10)
			if OpenSound then
				RoomResources:Once(Object, OpenSound.Played, function()
					DoorConn:Disconnect()
				end)
			end
		end

	elseif Name == "PathLights" then
		local PreviousNode
		local Highlighted = setmetatable({}, { __mode = "k" })
		local function CreateSeekNode(Light)
			if not RoomResources:IsAlive(Object) or not Light:IsA("BasePart")
				or Light.Name ~= "SeekGuidingLight" or Highlighted[Light] then return end
			Highlighted[Light] = true

			local NewNode = Instance.new("Part")
			RoomResources:TrackInstance(Object, NewNode)
			NewNode.Size = Vector3.one
			NewNode.Transparency = 1
			NewNode.Parent = Globals.SeekNodesFolder
			NewNode.Anchored = true
			NewNode.CFrame = Light.CFrame
			NewNode.CanCollide = false
			NewNode.Name = "SeekLightNode"

			local PrevNode2 = (PreviousNode and PreviousNode.Parent) and PreviousNode or NewNode
			PreviousNode = NewNode

			local Beam = Instance.new("Beam")
			RoomResources:TrackInstance(Object, Beam)
			Beam.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Options.ShowSeekPathColor.Value), ColorSequenceKeypoint.new(1, Options.ShowSeekPathColor.Value) })
			Beam.FaceCamera = true
			Beam.Width0 = 0.2
			Beam.Width1 = 0.2
			Beam.Brightness = 10
			Beam.LightInfluence = 0
			Beam.LightEmission = 0
			Beam.Enabled = true
			local Vis = ToggleOn("ShowSeekPathToggle") and 0 or 1
			Beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, Vis), NumberSequenceKeypoint.new(1, Vis) })
			Beam.Parent = Globals.SeekNodesFolder
			local A0 = Instance.new("Attachment", NewNode)
			local A1 = Instance.new("Attachment", PrevNode2)
			RoomResources:TrackInstance(Object, A1)
			Beam.Attachment0 = A0
			Beam.Attachment1 = A1
			table.insert(Objects.SeekHighlights, Beam)
		end

		-- The source folder drives updates; no polling coroutine survives each room.
		RoomResources:Connect(Object, Object.ChildAdded, CreateSeekNode)
		for _, Light in ipairs(Object:GetChildren()) do CreateSeekNode(Light) end
		table.insert(Objects.PathLights, Object)
	elseif Name == "SeekMovingNewClone" then
		RoomResources:Once(Object, Object.Destroying, function()
			for _, Folder in ipairs(table.clone(Objects.PathLights)) do
				RoomResources:ClearInstances(Folder)
			end
			Globals.SeekNodesFolder:ClearAllChildren()
		end)
	elseif Name == "Bridge" then
		for _, Child in Object:GetChildren() do
			if Child.Name == "PlayerBarrier" and Child.Size.Y == 2.75 and (Child.Rotation.X == 0 or Child.Rotation.X == 180) then
				local NewBridge = Child:Clone()
				NewBridge.CFrame = NewBridge.CFrame * CFrame.new(0, 0, -5)
				NewBridge.Name = Abysall.ESPLibrary:GenerateRandomString()
				NewBridge.Size = Vector3.new(NewBridge.Size.X, NewBridge.Size.Y, 11)
				NewBridge.Parent = Object
				RoomResources:TrackInstance(Object, NewBridge)
				NewBridge.CanCollide = ToggleOn("BypassSeekObstructions")
				NewBridge.Color = Color3.fromRGB(0, 255, 255)
				NewBridge.Transparency = ToggleOn("BypassSeekObstructions") and 0 or 1
				NewBridge.Material = Enum.Material.ForceField
				table.insert(Objects.SeekBridges, NewBridge)
			end
			task.wait()
		end
    elseif Name == "MinecartRig" then
        Globals.Minecart = Object
	elseif Name == "RunnerNodes" then
		local function IsBehind(Part1, Part2)
			local P1 = (Part1.CFrame + Part1.CFrame.LookVector).Position
			local P2 = (Part1.CFrame + Part1.CFrame.LookVector * -1).Position
			return (P1 - Part2.Position).Magnitude > (P2 - Part2.Position).Magnitude
		end
		local function GetDirection(Part1, Part2)
			local RightDist = Part1.CFrame.RightVector:Dot(Part1.Position - Part2.Position)
			if RightDist > 0.5    then return IsBehind(Part1, Part2) and "Right" or "Left" end
			if RightDist < -0.5   then return IsBehind(Part1, Part2) and "Left" or "Right" end
			return "Straight"
		end
		local function GetClosestNode(Node)
			local Best, BestDist = nil, math.huge
			local NodeID2 = tonumber(Node.Name:split("MinecartNode")[2])
			for _, OtherNode in Object:GetChildren() do
				local OtherID = tonumber(OtherNode.Name:split("MinecartNode")[2])
				if OtherNode ~= Node and OtherID and NodeID2 and OtherID > NodeID2 then
					local D = (Node.Position - OtherNode.Position).Magnitude
					if D < BestDist and OtherNode:GetAttribute("DistanceBlacklist") ~= true then
						BestDist = D Best = OtherNode
					end
				end
			end
			return Best
		end

		for _, Node in Object:GetChildren() do
			local NodeID = tonumber(Node.Name:split("MinecartNode")[2])
			if Node:GetAttribute("DeathType") then Node:SetAttribute("DistanceBlacklist", true) end
			for I = 1, 20 do
				local NextNode = NodeID and Object:FindFirstChild("MinecartNode" .. NodeID + I)
				if NextNode and NextNode:GetAttribute("DeathType") ~= nil then
					Node:SetAttribute("DistanceBlacklist", true)
				end
			end
			local PrevNode3 = NodeID and Object:FindFirstChild("MinecartNode" .. NodeID - 1)
			if PrevNode3 and PrevNode3:GetAttribute("ForceConnect") then
				Node:SetAttribute("DistanceBlacklist", nil)
			end
			task.wait()
		end

		for _, Node in Object:GetChildren() do
			if Node:GetAttribute("ForceConnect") then
				local NextNode = GetClosestNode(Node)
				if NextNode then
					Node:SetAttribute("Turn", GetDirection(Node, NextNode))
					table.insert(Objects.SeekNodes, Node)
				end
			end
			task.wait()
		end

	elseif Name == "EyestalkEndCutscene" then
		Object.Name = "_EyestalkEndCutscene"
	elseif Name == "DuckBoard" then
		table.insert(Objects.SeekDuckBoards, Object)
	elseif HidingSpotLabels[Name] or Name:find("HidingSpot") then
		local HidingLabel = HidingSpotLabels[Name] or "Hiding Spot"
		if ToggleOn("HidingSpotESPToggle") then Functions.AddESP({ Object = Object, Text = HidingLabel, Color = Options.HidingSpotESPColor.Value }, true) end
		Functions.HandleHidingTransparency(Object)
		table.insert(Objects.HidingSpots, Object)
	elseif Name == "Lava" then
		table.insert(Objects.Obstructions, Object)
	elseif Name == "ScaryWall" then
		table.insert(Objects.Obstructions, Object)
	elseif Name == "ChestBox" or Name == "ChestBoxLocked" then
		if ToggleOn("ChestESPToggle") then Functions.AddESP({ Object = Object, Text = Object:GetAttribute("Locked") and "Locked Chest" or "Chest", Color = Options.ChestESPColor.Value }, true) end
		table.insert(Objects.Chests, Object)
	elseif Name == "Toolbox" or Name == "Toolbox_Locked" then
		if ToggleOn("ChestESPToggle") then Functions.AddESP({ Object = Object, Text = Object:GetAttribute("Locked") and "Locked Toolbox" or "Toolbox", Color = Options.ChestESPColor.Value }, true) end
		table.insert(Objects.Chests, Object)
	elseif Name == "Chest_Vine" then
		if ToggleOn("ChestESPToggle") then Functions.AddESP({ Object = Object, Text = "Vine Chest", Color = Options.ChestESPColor.Value }, true) end
		table.insert(Objects.Chests, Object)
	elseif Name == "Toolshed_Small" then
		if ToggleOn("ChestESPToggle") then Functions.AddESP({ Object = Object, Text = "Toolshed", Color = Options.ChestESPColor.Value }, true) end
		table.insert(Objects.Chests, Object)
	elseif Name == "Locker_Small_Locked" then
		if ToggleOn("ChestESPToggle") then Functions.AddESP({ Object = Object, Text = "Locked Item Locker", Color = Options.ChestESPColor.Value }, true) end
		table.insert(Objects.Chests, Object)
	elseif Name == "MouseHole" then
		if ToggleOn("ChestESPToggle") then Functions.AddESP({ Object = Object, Text = "Mouse", Color = Options.ChestESPColor.Value }, true) end
		table.insert(Objects.Chests, Object)
	elseif ItemNames[Name] and (Object:FindFirstChild("ModulePrompt", true) or Name == "FihFlakes" or Name == "Fihflakes" or Name == "Leftovers" or Name == "Pizza" or Name == "Briefcase" or Name == "PaperPlane" or Name == "LunchBox" or Name == "Lunch Box" or Name == "PaperCup" or Name == "Paper Cup" or Name == "WaitingTicket" or Name == "Waiting Ticket" or Name == "HoneyPot" or Name == "StairwellScrapper" or Name == "StairwellBlastDoor" or Name == "GweenSodaPack" or Name == "BottleCrate" or Name == "BrokenMonitor" or Name == "JerryCan" or Name == "ObjectScanner" or Name == "PeachCobbler" or Name == "DinkyLamp" or Name == "SalvageScrap" or Name == "CoinRoll" or Name == "KeyJewelry") then
		if ToggleOn("ItemESPToggle") then Functions.AddESP({ Object = Object, Text = ItemNames[Name], Color = Options.ItemESPColor.Value }, Object:GetAttribute("ParentRoom") ~= nil) end
		if Name == "LotusHolder" or Name == "LotusPetalPickup" then
			RoomResources:Connect(Object, Object.Handle:GetPropertyChangedSignal("LocalTransparencyModifier"), function()
				Abysall.ESPLibrary:RemoveESP(Object)
				Functions.BlacklistESP(Object)
			end)
		end

		if ToggleOn("NotifyItemsToggle") and Options.NotifyItemList.Value[ItemNames[Name]] and Object.Parent and Object.Parent.Name ~= "Drops" then
			local PP = Object.PrimaryPart
			local Dist = (PP and Camera) and math.round(LocalPlayer:DistanceFromCharacter(PP.Position)) or "?"
			if ToggleOn("NotifyItemsShowDistance") then
				Functions.Notify({ Title = "Item '" .. ItemNames[Name] .. "' has spawned.", Body = "It is '" .. tostring(Dist) .. "' studs away from you." })
			else
				Functions.Notify({ Title = "Item '" .. ItemNames[Name] .. "' has spawned."})
			end
		end

		table.insert(Objects.Items, Object)
	elseif Name == "Green_Herb" then
		if ToggleOn("ItemESPToggle") then Functions.AddESP({ Object = Object, Text = "Green Herb", Color = Options.ItemESPColor.Value }, true) end
		table.insert(Objects.Items, Object)
	elseif Name == "GoldPile" and Object:GetAttribute("GoldValue") then
		if ToggleOn("CurrencyESPToggle") then Functions.AddESP({ Object = Object, Text = "Gold Pile [" .. Object:GetAttribute("GoldValue") .. "]", Color = Options.CurrencyESPColor.Value }, true) end
		table.insert(Objects.Currency, Object)
	elseif Name == "StardustPickup" then
		if ToggleOn("CurrencyESPToggle") then Functions.AddESP({ Object = Object, Text = "Stardust Pile", Color = Options.CurrencyESPColor.Value }, true) end
		table.insert(Objects.Currency, Object)
	elseif Name == "GiggleCeiling" then
		if ToggleOn("EntityESPToggle") and Options.EntityESPOptions.Value["Giggle"] then Functions.AddESP({ Object = Object, Text = "Giggle", Color = Options.EntityESPColor.Value }, true) end
		table.insert(Objects.Entities, Object)
	elseif Name == "GloomPile" then
		if ToggleOn("EntityESPToggle") and Options.EntityESPOptions.Value["Gloombat Eggs"] then
			Functions.AddESP({ Object = Object, Text = "Gloombat Eggs", Color = Options.EntityESPColor.Value })
		end
		table.insert(Objects.Entities, Object)
	elseif Name == "TriggerEventCollision" and Functions.CheckCompatability({"firetouchinterest"}) then
		if (Floor == "Fools" or Floor == "OldHotel") and ToggleOn("RemoveSeekTrigger") then
			RoomResources:Spawn(Object, function()
				while RoomResources:IsAlive(Object) and ToggleOn("RemoveSeekTrigger") do
					for _, Part in Object:GetChildren() do
						if Part:IsA("BasePart") then
							Abysall.Environment.firetouchinterest(RootPart, Part, 0)
							task.wait()
							Abysall.Environment.firetouchinterest(RootPart, Part, 1)
						end
					end
					task.wait()
				end
			end)
		end
		table.insert(Objects.EventTriggers, Object)
	elseif Name == "DoorFake" or Name == "FakeDoor" then
		if Object.Parent then
			Functions.TrackDupeDoor(Object)
		end
	elseif Name == "SideroomSpace" then
		table.insert(Objects.Entities, Object)
	elseif Name == "Snare" then
		if ToggleOn("EntityESPToggle") and Options.EntityESPOptions.Value["Snare"] then Functions.AddESP({ Object = Object, Text = "Snare", Color = Options.EntityESPColor.Value }, true) end
		table.insert(Objects.Entities, Object)

		if Object:FindFirstChild("Snare") then
			local Snare = Object:WaitForChild("Snare", 5)
			if Snare then
				local Roots = Snare:WaitForChild("Roots", 5)
				if Roots then Roots.Transparency = 1 end
				local SnareBase = Snare:WaitForChild("SnareBase", 5)
				if SnareBase then SnareBase.Transparency = 1 end
			end
		end
		if Object:FindFirstChild("Void") then
			Object.Void.Transparency = 0
			Object.Void.Color = Color3.fromRGB(76, 67, 55)
		end
	elseif Name == "Seek_Arm" or Name == "ChandelierObstruction" then
		for _, Part in Object:GetDescendants() do
			if Part:IsA("BasePart") then
				table.insert(Objects.SeekObstructions, Part)
			end
		end
	elseif Name == "SeekFloodline" then
		table.insert(Objects.SeekObstructions, Object)
	elseif Object:GetAttribute("RawName") and Object:GetAttribute("RawName"):find("Halt") or Object:GetAttribute("Shade") == true then
		if ToggleOn("NotifyEntities") and Options.EntityList.Value["Halt"] then
			Functions.Notify({ Title = "Entity 'Halt' will spawn in the next room.", Image = EntityIcons["Halt"] })
			if ToggleOn("EntityChatToggle") then Functions.SendChat("Halt next room!") end
		end
		local HaltLogConn
		HaltLogConn = Services.LogService.MessageOut:Connect(function(Message)
			if Message == "client teleporting" then
				if Globals.AnticheatDisabled then
					Globals.AnticheatDisabled = false
					Functions.Notify({ Title = "The anticheat has been re-enabled.", Body = "Interact with a ladder to disable it again." })
				end
				HaltLogConn:Disconnect()
			end
		end)
		RoomResources:TrackConnection(Object, HaltLogConn)
	elseif Name == "BananaPeel" or Name == "NannerPeel" then
		table.insert(Objects.Entities, Object)
	elseif Name == "JeffTheKiller" then
		if ToggleOn("BypassJeff") then
			local Humanoid = Object:WaitForChild("Humanoid", 5)
			if Humanoid then Humanoid.Health = 0 end
		end
		table.insert(Objects.Entities, Object)
	elseif Name == "GrumbleRig" then
		if ToggleOn("EntityESPToggle") and Options.EntityESPOptions.Value["Grumble"] then Functions.AddESP({ Object = Object, Text = "Grumble", Color = Options.EntityESPColor.Value }, true) end
		table.insert(Objects.Entities, Object)
	elseif Name == "LiveEntityBramble" then
		if ToggleOn("EntityESPToggle") and Options.EntityESPOptions.Value["Bramble"] then Functions.AddESP({ Object = Object, Text = "Bramble", Color = Options.EntityESPColor.Value }, true) end
		table.insert(Objects.Entities, Object)
	elseif Name == "Groundskeeper" then
		if ToggleOn("EntityESPToggle") and Options.EntityESPOptions.Value["Groundskeeper"] then Functions.AddESP({ Object = Object, Text = "Groundskeeper", Color = Options.EntityESPColor.Value }, true) end
		if ToggleOn("NotifyEntities") and Options.EntityList.Value["Groundskeeper"] then
			local ED = Entities["Groundskeeper"]
			Functions.Notify({ Title = ED.NotifyMessage.Title, Body = ED.NotifyMessage.Body, Image = EntityIcons["Groundskeeper"] })
		end
		table.insert(Objects.Entities, Object)
	elseif Name == "Figure" or Name == "FigureRig" or Name == "FigureRagdoll" then
		for _, Part in Object:GetDescendants() do
			if Part:IsA("BasePart") then
				Part.CanTouch = false
			end
		end
		if ToggleOn("EntityESPToggle") and Options.EntityESPOptions.Value["Figure"] then Functions.AddESP({ Object = Object, Text = "Figure", Color = Options.EntityESPColor.Value }, true) end
		table.insert(Objects.Entities, Object)
		if ToggleOn("RemoveFigure") and Functions.CheckCompatability({"isnetworkowner"}) then
			if Floor == "Mines" then
				for _, Part in Object:GetDescendants() do
					if Part:IsA("BasePart") then
						RoomResources:Spawn(Object, function()
							if Abysall.Environment.isnetworkowner(Part) then
								Part.Position = Vector3.new(-49999, -49999, -49999)
							end
						end)
					end
				end
			elseif Floor == "OldHotel" or Floor == "Fools" then
				CurrentRooms.ChildAdded:Wait()
				for _, Part in Object:GetDescendants() do
					if Part:IsA("BasePart") then
						Part.CanCollide = false
						RoomResources:Spawn(Object, function()
							while RoomResources:IsAlive(Object) and ToggleOn("RemoveFigure") and Abysall.Environment.isnetworkowner(Part) do
								Part.Position = Vector3.new(math.random(-29999,29999), math.random(-29999,29999), math.random(-29999,29999))
								task.wait()
							end
						end)
					end
				end
			end
		end
	elseif (Name == "ThingToOpen" or Name == "MovingDoor") and (Floor == "Fools" or Floor == "OldHotel")
		or Name == "Wax_Door" and Floor == "Fools"
	then
		Object:SetAttribute("OriginalPosition", Object:GetPivot())
		local ToggleMap = { ThingToOpen = "RemoveBasementGate", MovingDoor = "RemovePaintingsDoor", Wax_Door = "RemoveSkeletonDoor" }
		if ToggleMap[Name] and Toggles[ToggleMap[Name]].Value then
			Object:PivotTo(CFrame.new(-10000, -10000, -10000))
		end
		table.insert(Objects.Obstructions, Object)
	elseif Name == "ElevatorBreaker" then
		if ToggleOn("AutoBreakerBox") and not Globals.BreakerBoxNotified then
			Functions.Notify({ Title = "Interact with the breaker box.", Body = "It will be automatically solved." })
			Globals.BreakerBoxNotified = true
		end
		local Surface = Object:WaitForChild("SurfaceGui", 10)
		local CodeLabel = Surface and Surface:FindFirstChild("Frame", true) and Surface.Frame:FindFirstChild("Code", true)
		if CodeLabel then
			Connections.BreakerConnection = RoomResources:Connect(Object, CodeLabel:GetPropertyChangedSignal("Text"), function()
				if ToggleOn("AutoBreakerBox") then
					if not Globals.BreakerBoxStartNotified and (Floor == "Fools" or Floor == "OldHotel") then
						Functions.Notify({ Title = "Attempting to solve the breaker box.", Body = "Please wait." })
						Globals.BreakerBoxStartNotified = true
					end
					RemotesFolder.EBF:FireServer()
				end
				Globals.BreakerBoxInteracted = true
			end)
		end
	elseif Name == "ElevatorCar" then
		local ElevConn = Object.DescendantAdded:Connect(function(Desc)
			if ToggleOn("AutoBreakerBox") and Desc.Name == "TouchInterest" and not Globals.BreakerBoxFinishedNotified then
				Functions.Notify({ Title = "Successfully solved the breaker box.", Body = "Try going to the elevator!" })
				Globals.BreakerBoxFinishedNotified = true
			end
		end)
		RoomResources:TrackConnection(Object, ElevConn)
	elseif Object.ClassName == "ProximityPrompt" and not Object:GetAttribute("FakePrompt") then
		-- Rift oyunun kendi akisini bozmamak icin hic degistirilmez.
		if Object.Name == "RiftPrompt" or Object.Name == "StarRiftPrompt" then return end
		if Object:HasTag("DisableWhenEnabledOnClient") then Object:RemoveTag("DisableWhenEnabledOnClient") end

		Object:SetAttribute("HoldDuration_Old", Object.HoldDuration)
		Object:SetAttribute("RequiresLineOfSight_Old", Object.RequiresLineOfSight)
		Object:SetAttribute("MaxActivationDistance_Old", Object.MaxActivationDistance)

		Functions.ApplyPromptHold(Object)
		if ToggleOn("PromptClip")        then Object.RequiresLineOfSight = false end
		Object.MaxActivationDistance = Object:GetAttribute("MaxActivationDistance_Old") * Options.PromptReachSlider.Value

		-- ONCEDEN: kilit prompt'lari klonlanip (FakePrompt) gercek prompt
		-- CoreGui'ye tasiniyordu. Bu, executor'in kendi prompt kancasini
		-- (PlayerScripts/PromptService/PromptGate) bozuyordu:
		-- "The current thread cannot access 'Instance' (lacking capability Plugin)"
		-- -> prompt'a basilmiyor, oyuncu etkilesime giremiyordu.
		-- Artik prompt'a HIC dokunulmuyor; sadece ozellikleri (mesafe/hold/LOS)
		-- duzenleniyor ve nesne yerinde kaliyor.
		table.insert(Objects.Prompts, Object)
	elseif Name == "Padlock" then
		local PadlockConnection = RoomResources:Connect(Object, Services.RunService.Heartbeat, function()
			if Object.PrimaryPart then
				local Distance = LocalPlayer:DistanceFromCharacter(Object.PrimaryPart.Position)
				if ToggleOn("AutoUnlockPadlockToggle") then
					local Code = Functions.GetLibraryCode()
					if Code and tonumber(Code) and Distance < Options.AutoUnlockPadlockSlider.Value then
						RemotesFolder.PL:FireServer(Code)
					end
				end
				if ToggleOn("AutoLibraryGuessCode") and LatestRoom.Value == 50 then
					local Code = Functions.GetRandomCode()
					if Code then RemotesFolder.PL:FireServer(Code) end
				end
			end
		end)
		Connections.PadlockConnection = PadlockConnection
	end
end

Connections.PromptAnimationFixer1 = Services.ProximityPromptService.PromptButtonHoldBegan:Connect(function(Object)
	-- Take over before animation/item checks can yield or the original hold completes.
	if Functions.TryInfinitePrompt and Functions.TryInfinitePrompt(Object, true) then return end
	-- ONCEDEN sadece FakePrompt isleniyordu; klon sistemi kaldirildigi icin
	-- artik gercek prompt'lar isleniyor.
	if Object:GetAttribute("FakePrompt") then return end
	local ToolNames = { "Lockpick","Shears","SkeletonKey","Key","GeneratorFuse","KeyElectrical","KeyBackdoor","KeyIron", "Multitool" }
	local AnimateToolNames = { "Lockpick","Shears","SkeletonKey","Key","KeyElectrical","KeyBackdoor","KeyIron", "Multitool" }
	local Tool
	for _, N in ToolNames do Tool = Character:FindFirstChild(N) if Tool then break end end

	local Prompt = Object
	local ParentName = Prompt.Parent and Prompt.Parent.Name or ""
	local LockPromptNames = { UnlockPrompt=true, SkullPrompt=true, LockPrompt=true, ThingToEnable=true, FusesPrompt=true }
	local IsLockPrompt = LockPromptNames[Object.Name]
		or (Prompt.Parent and Prompt.Parent:GetAttribute("Locked") == true)
		or (Prompt.Parent and Prompt.Parent.Parent and Prompt.Parent.Parent.Name == "Locker_Small_Locked" and Object.Name == "ActivateEventPrompt")
	if IsLockPrompt then
		if Options.AutoInteractIgnoreList.Value["Locks"] then return end
		local KeyItems = { "Key","GeneratorFuse","KeyBackdoor","KeyElectrical","KeyIron","Lockpick","SkeletonKey","Shears","Multitool" }
		local OffhandKeyItems = { "Key","GeneratorFuse","KeyElectrical","KeyIron" }
		local HasKey = false
		for _, K in KeyItems do if Functions.HasItem(K, true) then HasKey = true break end end
		for _, K in OffhandKeyItems do if Functions.HasItem(K) then HasKey = true break end end
		if not HasKey then return end
	end

	if ParentName == "CuttableVines" and not Functions.HasItem("Shears", true) and not Functions.HasItem("Multitool", true) or ParentName == "Chest_Vine" and not Functions.HasItem("Shears", true) and not Functions.HasItem("Multitool", true) or ParentName == "Cellar" and not Functions.HasItem("Shears", true) and not Functions.HasItem("Multitool", true) then return end
	if ParentName == "SkullLock" and not Functions.HasItem("SkeletonKey", true) then return end
	if ParentName == "Lock1" and not Functions.HasItem("Lockpick", true) and not Functions.HasItem("Multitool", true) or ParentName == "Lock2" and not Functions.HasItem("Lockpick", true) and not Functions.HasItem("Multitool", true) then return end
	if Functions.HasItem("Shears", true) and IsLockPrompt and ParentName ~= "CuttableVines" and ParentName ~= "Chest_Vine" and ParentName ~= "Cellar" then return end
	
	local IsToolUsePrompt = IsLockPrompt
		or ParentName == "CuttableVines" or ParentName == "Chest_Vine" or ParentName == "Cellar"
		or ParentName == "SkullLock" or ParentName == "Lock1" or ParentName == "Lock2"

	if Tool and table.find(AnimateToolNames, Tool.Name) and Globals.UseAnimation and Globals.UseAnimationBreak then
		Globals.UseAnimationBreak:Stop()
		Globals.UseAnimation:Stop()
		Globals.UseAnimationBreak:Play()
		if Tool.Name == "Shears" then
			local Handle = Tool:WaitForChild("Handle", 5)
			local Snd = Handle and Handle:WaitForChild("sound_prompt", 5)
			if Snd then pcall(function() Snd:Play() end) end
		end
	end
end)

Globals.ObjectQueue = {}
Globals.ProcessedObjects = setmetatable({}, { __mode = "k" })
Globals.HandlingObjects = {}
Globals.QueuedSet = RoomResources:AddMap(setmetatable({}, { __mode = "k" }))
RoomResources:AddMap(Globals.ProcessedObjects)
RoomResources:AddMap(Globals.HandlingObjects)
-- FIFO kuyrukta # kullanilmaz: bas ilerledikce olusan deliklerde # tanimsizdir.
Globals.QueueHead = 1
Globals.QueueTail = 1
local AllowedInstances = {
	Lava=true, GoldPile=true, KeyObtain=true, Drakobloxxer=true, FuseObtain=true,
	MinesGenerator=true, JeffTheKiller=true, Snare=true, FakeDoor=true, DoorFake=true, SideroomSpace=true,
	ChestBox=true, ChestBoxLocked=true, Chest_Vine=true, Locker_Small_Locked=true, Toolbox=true,
	Toolbox_Locked=true, Wardrobe=true, ["Wardrobe-FOOLS26"]=true, Toolshed=true, Toolshed_Small=true,
	Bed=true, MinesAnchor=true, Double_Bed=true, RetroWardrobe=true, Backdoor_Wardrobe=true,
	Rooms_Locker=true, Rooms_Locker_Fridge=true, Locker_Large=true, FigureRig=true, FigureRagdoll=true,
	TimerLever=true, Lever=true, Seek_Arm=true, ChandelierObstruction=true, ScaryWall=true, Ladder=true,
	CircularVent=true, Dumpster=true, SquareGrate=true, TriggerEventCollision=true, GrumbleRig=true,
	GiggleCeiling=true, MinesGateButton=true, ElectricalKeyObtain=true, LibraryHintPaper=true,
	WaterPump=true, CringlePresent=true, Wheel=true, PickupItem=true, LiveHintBook=true,
	LiveBreakerPolePickup=true, LeverForGate=true, GloomPile=true, SeekFloodline=true, Door=true,
	Green_Herb=true, Bridge=true, MouseHole=true, BananaPeel=true, NannerPeel=true, PowerupPad=true,
	IndustrialGate=true, CollisionFloor=true, ElevatorCar=true, Wax_Door=true, ThingToOpen=true,
	MovingDoor=true, StardustPickup=true, Hole=true, Groundskeeper=true, MandrakeLive=true,
	GardenGateButton=true, LotusPetalPickup=true, VineGuillotine=true, LiveEntityBramble=true,
	RiftSpawn=true, ElevatorBreaker=true, RunnerNodes=true, PathLights=true, DuckBoard=true,
	Padlock=true, EyestalkEndCutscene=true, MinecartRig=true, SeekMovingNewClone=true,
	StairwellFireAlarm=true, TV_Stand=true,
}

Functions.QueueObject = function(Object)
	if Unloaded or not RoomResources:IsAlive(Object) or Globals.ProcessedObjects[Object] then return end
	if not AllowedInstances[Object.Name] and Object.ClassName ~= "ProximityPrompt" and Object.Parent ~= CurrentRooms and not ItemNames[Object.Name] then
		return
	end
	-- Ayni objeyi iki kez kuyruga koyma (Instance'a property set edilemez)
	if Globals.QueuedSet[Object] then return end
	Globals.QueuedSet[Object] = true
	Globals.QueueCount = (Globals.QueueCount or 0) + 1
	Globals.ObjectQueue[Globals.QueueTail] = Object
	Globals.QueueTail = Globals.QueueTail + 1
	Globals.QueueAdded = (Globals.QueueAdded or 0) + 1
end

Globals.QueueDone = true
Globals.QueueHead = 1
Globals.QueueTail = 1
Globals.QueueCount = 0
Globals.QueueInFlight = 0
Globals.QueueAdded = 0
Globals.QueueFinished = 0
Globals.HandleErrors = 0
Globals.Stuck = setmetatable({}, { __mode = "k" })
-- HandleObject ayri thread'lerde calisir. Kuyrukta acik Head/Tail kullanilir;
-- bas ilerledikce olusan deliklerde table.insert/# guvenilmez olurdu.
Connections.QueueConnection = Services.RunService.RenderStepped:Connect(function()
	if Unloaded then return end
	-- Room-owned handlers are cancelled when their source leaves. A single
	-- cleaner audits pending work instead of allocating a 20s timer per object.
	local Budget = 40
	while Globals.QueueCount > 0 and Budget > 0 do
		Budget -= 1
		local Object = Globals.ObjectQueue[Globals.QueueHead]
		if Object == nil then break end
		Globals.ObjectQueue[Globals.QueueHead] = nil
		Globals.QueueHead += 1
		Globals.QueueCount -= 1
		if RoomResources:IsAlive(Object) and not Globals.ProcessedObjects[Object] then
			Globals.ProcessedObjects[Object] = true
			Globals.HandlingObjects[Object] = tick()
			Globals.QueueInFlight += 1
			RoomResources:Spawn(Object, function()
				local Ok, Err = pcall(Functions.HandleObject, Object)
				if not Ok then
					Globals.HandleErrors += 1
					Globals.HandleErrorLast = tostring(Err):sub(1, 200)
				end
				Globals.HandlingObjects[Object] = nil
				Globals.QueueInFlight = math.max(0, Globals.QueueInFlight - 1)
				Globals.QueueFinished += 1
				if Globals.QueuedSet then Globals.QueuedSet[Object] = nil end
				Globals.Stuck[Object] = nil
			end)
		else
			Globals.QueuedSet[Object] = nil
		end
	end
	--Bosluk birikmesin: acik aralikla sıkıştır (# delikli tabloda belirsiz)
	if Globals.QueueHead > 2000 then
		local Compacted = {}
		for I = Globals.QueueHead, Globals.QueueTail - 1 do
			Compacted[#Compacted + 1] = Globals.ObjectQueue[I]
		end
		Globals.ObjectQueue = Compacted
		Globals.QueueHead = 1
		Globals.QueueTail = Globals.QueueCount + 1
	end
end)

Connections.RoomQueueHandler = CurrentRooms.ChildAdded:Connect(function(Room)
	-- Reparenting an archived room within Workspace emits no Workspace addition.
	-- Its old lifetime has been released; initialize the returned sources again.
	Functions.QueueObject(Room)
	for _, Object in ipairs(Room:GetDescendants()) do Functions.QueueObject(Object) end
	if ToggleOn("LiveEntitiesESPToggle") then WatchLiveEntitiesFolder() end
end)

do
	local InitialDescendants = Services.Workspace:GetDescendants()
	for I, Object in InitialDescendants do
		Functions.QueueObject(Object)
		if I % 500 == 0 then task.wait() end
	end
end

-- Onceki (unload edilemeden kapanmis) oturumdan kalan sahte prompt'lari onar.
-- Esleşme tablosu bos oldugu icin o prompt'lara basmak hicbir sey yapmiyordu.
-- Gercek prompt'lar onceki oturumun gethui() klasorunde sakliydi; bu yuzden
-- CoreGui agacinin tamami taranir (sadece bu oturumun konteyneri degil).
do
	local Claimed = {}
	for _, Real in pairs(FakePrompts) do
		Claimed[Real] = true
	end
	local Pool = {}
	local function CollectFrom(Container)
		if not Container then return end
		pcall(function()
			for _, P in ipairs(Container:GetDescendants()) do
				if P:IsA("ProximityPrompt") and not Claimed[P] then
					table.insert(Pool, P)
				end
			end
		end)
	end
	CollectFrom(Globals.PromptContainer)
	CollectFrom(Services.CoreGui)
	pcall(function()
		local Hui = Abysall.Environment and Abysall.Environment.gethui and Abysall.Environment.gethui()
		if Hui and Hui ~= Services.CoreGui then CollectFrom(Hui) end
	end)

	local Fixed = 0
	for _, Obj in ipairs(Services.Workspace:GetDescendants()) do
		if Obj:IsA("ProximityPrompt") and Obj:GetAttribute("FakePrompt") and not FakePrompts[Obj] then
			for I = #Pool, 1, -1 do
				local Real = Pool[I]
				if Real.Name == Obj.Name and Real ~= Obj then
					table.remove(Pool, I)
					pcall(function() Real.Parent = Obj.Parent end)
					pcall(function() Obj:Destroy() end)
					Fixed = Fixed + 1
					break
				end
			end
		end
	end
	if Fixed > 0 then
		warn("[Abysall] onceki oturumdan kalan " .. tostring(Fixed) .. " sahte prompt geri alindi")
	end
end

Connections.InstanceHandler = Services.Workspace.DescendantAdded:Connect(function(Object)
	Functions.QueueObject(Object)
end)

for _, Player in Services.Players:GetPlayers() do
	if Player ~= LocalPlayer then
		if Player.Character and ToggleOn("PlayerESPToggle") then
			Functions.AddESP({ Object = Player.Character, Text = Player.Name, Color = Options.PlayerESPColor.Value })
		end
		local CharConn = Player.CharacterAdded:Connect(function(NewCharacter)
			if ToggleOn("PlayerESPToggle") then
				Functions.AddESP({ Object = NewCharacter, Text = Player.Name, Color = Options.PlayerESPColor.Value })
			end
		end)
		local DeadConn = Player:GetAttributeChangedSignal("Alive"):Connect(function()
			if Player:GetAttribute("Alive") ~= true and Player.Character then
				Functions.RemoveESP(Player.Character)
			end
		end)
		table.insert(Connections, CharConn)
		table.insert(Connections, DeadConn)
		Player.Destroying:Once(function()
			CharConn:Disconnect()
			DeadConn:Disconnect()
		end)
	end
end

Connections.PlayerHandler = Services.Players.PlayerAdded:Connect(function(Player)
	if Player == LocalPlayer then return end
	if Player.Character and ToggleOn("PlayerESPToggle") then
		Functions.AddESP({ Object = Player.Character, Text = Player.Name, Color = Options.PlayerESPColor.Value })
	end
	local CharConn = Player.CharacterAdded:Connect(function(NewCharacter)
		if ToggleOn("PlayerESPToggle") then
			Functions.AddESP({ Object = NewCharacter, Text = Player.Name, Color = Options.PlayerESPColor.Value })
		end
	end)
	local DeadConn = Player:GetAttributeChangedSignal("Alive"):Connect(function()
		if Player:GetAttribute("Alive") ~= true and Player.Character then
			Functions.RemoveESP(Player.Character)
		end
	end)
	table.insert(Connections, CharConn)
	table.insert(Connections, DeadConn)
	Player.Destroying:Once(function()
		CharConn:Disconnect()
		DeadConn:Disconnect()
	end)
end)

local PromptsToFire = {}

-- // Auto Play //
-- Tek anahtar: kapi ilerletir, kilitler icin anahtar toplar, 50'de kitaplari
-- toplar ve kodu girer, 100'de plug + breaker cozer. Figure yaklasirsa geri
-- cekilir ama yurume hizi degismez.
Globals.AutoPlayRunning = false
Globals.AutoPlayState = ""

local AUTOPLAY_FIGURE_DISTANCE = 60
local AUTOPLAY_FIGURE_CLEARANCE = 4
local AUTOPLAY_WALKSPEED = 16
local AutoPlaySavedWalkSpeed = setmetatable({}, { __mode = "k" })

local function AutoPlayChar()
	local Model = LocalPlayer.Character
	if Model and Model.Parent then return Model end
	return nil
end

local function AutoPlayLog(...)
	local Parts = {}
	for I = 1, select("#", ...) do
		Parts[I] = tostring(select(I, ...))
	end
	pcall(function()
		warn("[Abysall-AutoPlay] " .. table.concat(Parts, " "))
	end)
end

-- Toggles tablosu kutuphane tarafindan yeniden kurulabiliyor; eski referansi
-- tutmak yerine her seferinde tazeliyoruz, yoksa dongu sessizce birakilir.
local AutoPlayToggleRef = nil

local function AutoPlayGetToggle()
	if AutoPlayToggleRef == nil then
		if Toggles then AutoPlayToggleRef = Toggles["AutoPlay"] end
		return AutoPlayToggleRef
	end
	if AutoPlayToggleRef.Value ~= nil then return AutoPlayToggleRef end
	if Toggles then AutoPlayToggleRef = Toggles["AutoPlay"] end
	return AutoPlayToggleRef
end

local function AutoPlayOn()
	if Globals.AutoPlayThread and Globals.AutoPlayThread ~= coroutine.running() then return false end
	if Unloaded or getgenv().Abysall ~= Session then
		Globals.AutoPlayRunning = false
		return false
	end
	local Toggle = AutoPlayGetToggle()
	if Toggle == nil then
		AutoPlayLog("toggle bulunamadi (Toggles tablosu degismis olabilir)")
		Globals.AutoPlayRunning = false
		return false
	end
	return Toggle.Value == true
end

local function AutoPlayWait(Seconds)
	local Waited = 0
	while Waited < Seconds do
		if not AutoPlayOn() then return false end
		Waited += task.wait(0.1) or 0.1
	end
	return true
end

local function AutoPlayNotify(Title, Body)
	Functions.Notify({ Title = "Auto Play: " .. Title, Body = Body or "", Time = 4 })
end

local function AutoPlayRoom(Number)
	if not CurrentRooms then return nil end
	return CurrentRooms:FindFirstChild(tostring(Number))
end

-- her adimda taze parca coz (olu karakter / eski referans sessiz olumu engeller)
local function AutoPlayParts()
	local Model = AutoPlayChar()
	if not Model then return nil, nil end
	local Hum = Model:FindFirstChildOfClass("Humanoid")
	local HRP = Model:FindFirstChild("HumanoidRootPart")
	if not Hum or Hum.Health <= 0 or not HRP then return nil, nil end
	return Hum, HRP
end

-- Doors oyun ici hareketi Collision parcalari ile yonetir ve WalkSpeed'i 0
-- birakabiliyor. WalkSpeed 0 iken Humanoid:MoveTo hic hareket uretmez.
local function AutoPlayEnsureWalkSpeed()
	local Model = AutoPlayChar()
	local Hum = Model and Model:FindFirstChildOfClass("Humanoid")
	if not Hum then return end
	if Hum.WalkSpeed < 1 then
		if AutoPlaySavedWalkSpeed[Hum] == nil then AutoPlaySavedWalkSpeed[Hum] = Hum.WalkSpeed end
		pcall(function() Hum.WalkSpeed = AUTOPLAY_WALKSPEED end)
		AutoPlayLog("WalkSpeed 0 idi, " .. AUTOPLAY_WALKSPEED .. " yapildi")
	end
end

local function AutoPlayRestoreWalkSpeed()
	for Hum, Speed in pairs(AutoPlaySavedWalkSpeed) do
		pcall(function() Hum.WalkSpeed = Speed end)
		AutoPlaySavedWalkSpeed[Hum] = nil
	end
end

local function AutoPlayPivot(Target)
	if typeof(Target) ~= "Instance" then return false end
	local Model = AutoPlayChar()
	if not Model then return false end
	if Target:IsA("Model") then
		return pcall(function() Model:PivotTo(Target:GetPivot()) end)
	end
	if Target:IsA("BasePart") then
		return pcall(function() Model:PivotTo(Target.CFrame) end)
	end
	return false
end

-- Auto Rooms ile ayni yontem: PathfindingService ile yol hesapla, Humanoid:MoveTo ile yuru
local AutoPlayAvoidFigure
local function AutoPlayWalkTo(Position, Timeout)
	local Hum, HRP = AutoPlayParts()
	if not Hum or not HRP then
		AutoPlayLog("yuru baslamadi: Humanoid/HRP yok")
		return false
	end
	if not AutoPlayOn() then return false end
	if typeof(Position) ~= "Vector3" then
		AutoPlayLog("gecersiz hedef: " .. typeof(Position))
		return false
	end

	local StartPos = HRP.Position
	local Distance = (Position - StartPos).Magnitude
	AutoPlayLog("hedef: " .. tostring(Position) .. " mesafe=" .. math.floor(Distance)
		.. " walkspeed=" .. tostring(Hum.WalkSpeed))
	AutoPlayEnsureWalkSpeed()

	local Waypoints, Path = {}, nil
	local Computed = pcall(function()
		Path = Services.PathfindingService:CreatePath({
			AgentCanJump = true,
			AgentCanClimb = false,
			WaypointSpacing = 4,
			AgentRadius = 2,
			AgentHeight = 3,
		})
		Path:ComputeAsync(StartPos, Position)
		Waypoints = Path:GetWaypoints()
	end)
	if Path then Path:Destroy() end
	if not Computed or #Waypoints == 0 then
		AutoPlayLog("path yok, dogrudan MoveTo")
		Waypoints = { { Position = Position } }
	end
	AutoPlayLog("waypoint=" .. #Waypoints)

	local StartTick = tick()
	for _, Waypoint in ipairs(Waypoints) do
		local Arrived = false
		while not Arrived do
			if not AutoPlayOn() then return false end
			local LiveHum, LiveHRP = AutoPlayParts()
			if not LiveHum or not LiveHRP then return false end
			Hum, HRP = LiveHum, LiveHRP
			if tick() - StartTick > (Timeout or 12) then
				AutoPlayLog("zaman asimi, kalan=" .. math.floor((Waypoint.Position - HRP.Position).Magnitude))
				return false
			end
			if AutoPlayAvoidFigure() then
				task.wait(0.1)
				continue
			end
			local MoveOk = pcall(function() Hum:MoveTo(Waypoint.Position) end)
			if not MoveOk then return false end
			local Flat = Vector3.new(Waypoint.Position.X, HRP.Position.Y, Waypoint.Position.Z)
			if (Flat - HRP.Position).Magnitude < 4 then
				Arrived = true
				break
			end
			task.wait(0.1)
		end
	end
	return true
end

local function AutoPlayWalkToInstance(Target, Timeout)
	if typeof(Target) ~= "Instance" then
		AutoPlayLog("hedef gecersiz: " .. typeof(Target))
		return false
	end
	local Position = nil
	if Target:IsA("Model") then
		local Ok, Pivot = pcall(function() return Target:GetPivot() end)
		if Ok and Pivot then
			Position = Pivot.Position
		else
			AutoPlayLog("model pivot alinamadi: " .. Target.Name)
		end
	elseif Target:IsA("BasePart") then
		Position = Target.Position
	end
	if not Position then
		AutoPlayLog("konum cozulemedi: " .. Target.Name .. " (" .. Target.ClassName .. ")")
		return false
	end
	return AutoPlayWalkTo(Position, Timeout)
end

local function AutoPlayNearestFigure()
	local Best, BestDist = nil, math.huge
	for _, Object in ipairs(Objects.Entities) do
		if Object.Parent and (Object.Name == "Figure" or Object.Name == "FigureRig" or Object.Name == "FigureRagdoll") then
			local Part = Object.PrimaryPart or Object:FindFirstChild("HumanoidRootPart")
			if Part then
				local Distance = LocalPlayer:DistanceFromCharacter(Part.Position)
				if Distance < BestDist then Best, BestDist = Part, Distance end
			end
		end
	end
	return Best, BestDist
end

-- Figure mesafesi korunur, hiz degistirilmez (sadece geri cekilme)
AutoPlayAvoidFigure = function()
	local Hum, MyPart = AutoPlayParts()
	if not Hum or not MyPart then return false end
	local Part, Distance = AutoPlayNearestFigure()
	if not Part then return false end
	if Distance > AUTOPLAY_FIGURE_DISTANCE then return false end
	local Away = MyPart.Position - Part.Position
	if Away.Magnitude < 0.01 then
		Away = Vector3.new(0, 0, 1)
	end
	-- sadece konum degistir, yon ve hiz aynen kalir
	local Target = Part.Position + Away.Unit * (AUTOPLAY_FIGURE_DISTANCE + AUTOPLAY_FIGURE_CLEARANCE)
	pcall(function()
		Hum:MoveTo(Target)
	end)
	return true
end

local function AutoPlayFirePromptIn(Room, Predicate, Limit)
	local Fired = 0
	if typeof(Room) ~= "Instance" then return 0 end
	for _, Descendant in ipairs(Room:GetDescendants()) do
		if not AutoPlayOn() then break end
		if Descendant:IsA("ProximityPrompt") and (not Predicate or Predicate(Descendant)) then
			if AutoPlayAvoidFigure() then
				AutoPlayWait(0.2)
			end
			pcall(function()
				Functions.FirePrompt(Descendant)
			end)
			Fired += 1
			if not AutoPlayWait(0.15) then break end
			if Limit and Fired >= Limit then break end
		end
	end
	return Fired
end

-- 50: kitaplari topla, kodu hesapla, gir
local function AutoPlayLibrary(Room)
	if not AutoPlayWait(0.5) then return false end
	AutoPlayNotify("50", "Kitaplar toplaniyor")
	AutoPlayFirePromptIn(Room, function(Prompt)
		local Parent = Prompt.Parent
		if not Parent then return false end
		return Parent.Name == "LibraryHintPaper" or Parent.Name == "LibraryHintPaperHard"
			or Parent.Name == "LibraryBook" or string.find(string.lower(Parent.Name), "book", 1, true) ~= nil
	end)
	if not AutoPlayWait(0.5) then return false end

	local Code = nil
	pcall(function() Code = Functions.GetLibraryCode() end)
	if type(Code) ~= "string" or not string.find(Code, "%d") then
		-- kod net degilse tahmin etmeyi dene
		pcall(function() Code = Functions.GetRandomCode() end)
	end
	if type(Code) == "string" and string.find(Code, "%d") then
		local PL = RemotesFolder and RemotesFolder:FindFirstChild("PL")
		if PL then
			pcall(function() PL:FireServer(Code) end)
			AutoPlayNotify("50", "Kod girildi: " .. Code)
			return AutoPlayWait(1)
		end
	end
	AutoPlayNotify("50", "Kod bulunamadi, atlandi")
	return false
end

-- 100: plug + breaker
local function AutoPlayBreaker(Room)
	if not AutoPlayWait(0.5) then return false end
	AutoPlayNotify("100", "Plug ve breaker")
	AutoPlayFirePromptIn(Room, nil)
	if not AutoPlayWait(0.5) then return false end

	local Breaker = nil
	if typeof(Room) == "Instance" then
		Breaker = Room:FindFirstChild("ElevatorBreaker", true)
	end
	if not Breaker then
		Breaker = CurrentRooms and CurrentRooms:FindFirstChild("ElevatorBreaker", true)
	end
	if Breaker then
		AutoPlayWalkToInstance(Breaker.PrimaryPart or Breaker, 15)
		if not AutoPlayWait(0.4) then return false end
		local Surface = Breaker:FindFirstChild("SurfaceGui", true)
		local CodeLabel = Surface and Surface:FindFirstChild("Frame", true) and Surface.Frame:FindFirstChild("Code", true)
		if CodeLabel then
			pcall(function() RemotesFolder.EBF:FireServer() end)
			AutoPlayNotify("100", "Breaker tetiklendi")
		end
	else
		pcall(function() RemotesFolder.EBF:FireServer() end)
	end

	-- cozulmesini bekle
	local Waited = 0
	while AutoPlayOn() and Waited < 20 do
		Waited += 1
		AutoPlayWait(0.5)
		if Globals.BreakerBoxFinishedNotified then break end
		if Breaker == nil or not Breaker.Parent then break end
	end
	return AutoPlayWait(1)
end

-- modul Character degiskenine bagimli degil: taze karakterle kapiyi bulur
local function AutoPlayFindDoor()
	if not AutoPlayChar() then return nil end
	local Start = 0
	pcall(function()
		if LatestRoom then Start = tonumber(LatestRoom.Value) or 0 end
	end)
	local Best, BestNum = nil, math.huge
	local Descendants = {}
	pcall(function() Descendants = Services.Workspace:GetDescendants() end)
	for _, Obj in ipairs(Descendants) do
		if Obj.Name == "Door" and Obj:IsA("Model") then
			local Open = Obj:GetAttribute("Open")
			if Open == false or Open == nil then
				local N = tonumber(Obj.Parent and Obj.Parent.Name)
				if N and N >= Start and N < BestNum then
					BestNum = N
					Best = Obj
				end
			end
		end
	end
	if not Best then
		AutoPlayLog("kapit bulunamadi (oda " .. Start .. ")")
	end
	return Best
end

local function AutoPlayNextRoom()
	if not AutoPlayWait(0.15) then return false end
	local Door = AutoPlayFindDoor()
	if not Door then return false end
	AutoPlayLog("kapi bulundu: oda " .. tostring(Door.Parent and Door.Parent.Name))
	if AutoPlayAvoidFigure() then
		AutoPlayWait(0.2)
	end

	-- Kapiyi acmak icin once yuruyerek yaklasmaya calis
	local DoorPart = Door:FindFirstChild("Door") or Door
	local Entered = AutoPlayWalkToInstance(DoorPart, 10)
	if not Entered then
		-- panel bulunamadiysa modelin PrimaryPart'ini dene
		local Primary = Door:FindFirstChildOfClass("BasePart") or Door.PrimaryPart
		Entered = AutoPlayWalkToInstance(Primary, 10)
		if not Entered then
			AutoPlayLog("kapiya varilamadi")
			AutoPlayRestoreWalkSpeed()
			return false
		end
	end
	if not AutoPlayWait(0.3) then return false end
	pcall(function() Door.ClientOpen:FireServer() end)
	pcall(function() Door.ClientOpen:Fire() end)
	AutoPlayLog("kapi acildi")
	return true
end

Functions.StopAutoPlay = function()
	Globals.AutoPlayRunning = false
	local Thread = Globals.AutoPlayThread
	Globals.AutoPlayThread = nil
	if Thread and Thread ~= coroutine.running() and coroutine.status(Thread) ~= "dead" then
		pcall(task.cancel, Thread)
	end
	if Thread then
		local Hum, Root = AutoPlayParts()
		if Hum and Root then pcall(function() Hum:MoveTo(Root.Position) end) end
	end
	Globals.AutoPlayState = ""
	AutoPlayRestoreWalkSpeed()
end

local function AutoPlayRun()
	if Globals.AutoPlayRunning then return end
	Globals.AutoPlayRunning = true
	AutoPlayLog("baslatildi, toggle=" .. tostring(AutoPlayGetToggle()))
	AutoPlayLog("karakter=" .. tostring(AutoPlayChar()))
	AutoPlayNotify("baslatildi")

	local Thread = coroutine.create(function()
		local LastRoom = -1
		while AutoPlayOn() and Globals.AutoPlayRunning do
			local StepOk, StepErr = pcall(function()
				local Number = 0
				pcall(function()
					if LatestRoom then Number = tonumber(LatestRoom.Value) or 0 end
				end)
				local Room = AutoPlayRoom(Number)
				if Room then
					-- kilitler icin anahtarlari topla (Auto Interact mantigi)
					AutoPlayFirePromptIn(Room, function(Prompt)
						local Names = { UnlockPrompt = true, SkullPrompt = true, LockPrompt = true, ThingToEnable = true, FusesPrompt = true }
						return Names[Prompt.Name] == true
					end, 3)
					if not AutoPlayOn() then return end

					if Number ~= LastRoom then
						LastRoom = Number
						Globals.AutoPlayState = "oda " .. Number
						AutoPlayNotify("oda " .. Number)
						if Number == 49 or Number == 50 then
							AutoPlayLibrary(AutoPlayRoom(50) or Room)
						elseif Number == 99 or Number == 100 then
							AutoPlayBreaker(AutoPlayRoom(100) or Room)
						end
					end
				end
				if not AutoPlayNextRoom() then
					if not AutoPlayWait(0.5) then return end
				end
			end)
			if not StepOk then
				AutoPlayNotify("hata", tostring(StepErr):sub(1, 120))
				if not AutoPlayWait(1) then break end
			end
		end
		if Globals.AutoPlayThread ~= coroutine.running() then return end
		Globals.AutoPlayRunning = false
		Globals.AutoPlayState = ""
		Globals.AutoPlayThread = nil
		AutoPlayRestoreWalkSpeed()
		AutoPlayNotify("durdu")
	end)
	Globals.AutoPlayThread = Thread
	task.spawn(Thread)
end

OnChange("AutoPlay", function(Value)
	if Value then
		AutoPlayRun()
	else
		Functions.StopAutoPlay()
	end
end)
local PromptCooldown = setmetatable({}, { __mode = "k" })
RoomResources:AddMap(PromptCooldown)

Functions.FirePrompt      = Abysall.Environment.fireproximityprompt
Functions.ForceFirePrompt = Abysall.Environment.fireproximityprompt

if not Functions.FirePrompt then
	Functions.FirePrompt = function(Prompt)
		if not Prompt:IsA("ProximityPrompt") or PromptCooldown[Prompt] or table.find(PromptsToFire, Prompt) or not Camera then return end
		table.insert(PromptsToFire, Prompt)
	end
	Functions.ForceFirePrompt = Functions.FirePrompt

	task.spawn(function()
		while not Unloaded and task.wait() do
			local Prompt = table.remove(PromptsToFire, 1)
			if not Prompt then continue end
			if not RoomResources:IsAlive(Prompt) then continue end
			PromptCooldown[Prompt] = true

			local OldDist   = Prompt.MaxActivationDistance
			local OldEnable = Prompt.Enabled
			local OldHold   = Prompt.HoldDuration
			local OldLOS    = Prompt.RequiresLineOfSight

			Prompt.MaxActivationDistance = 99999
			Prompt.Enabled = true
			Prompt.HoldDuration = 0
			Prompt.RequiresLineOfSight = false

			-- ONCEDEN: prompt, kamera konumundaki gecici bir Part'a tasiniyordu.
			-- Bu, executor'in prompt kancasini (PromptGate) bozuyordu.
			-- Artik prompt yerinde kalir; sadece ozellikleri gecici olarak degistirilir.
			local Shown, Fired = false, false

			local ShownConn = Services.ProximityPromptService.PromptShown:Connect(function(P)
				if P == Prompt then Shown = true end
			end)
			local FiredConn = Prompt.Triggered:Connect(function() Fired = true end)

			local T1 = 0
			while not Shown and T1 < 5 do T1 += 1 task.wait() end

			local T2 = 0
			while not Fired and T2 < 5 do
				Prompt:InputHoldBegin()
				Prompt:InputHoldEnd()
				T2 += 1 task.wait()
			end

			Prompt.MaxActivationDistance = OldDist
			Prompt.Enabled = OldEnable
			Prompt.HoldDuration = OldHold
			Prompt.RequiresLineOfSight = OldLOS
			task.wait()
			PromptCooldown[Prompt] = nil
			ShownConn:Disconnect()
			FiredConn:Disconnect()
		end
	end)
end

-- Keep raw dispatch private to the sequence; automation must pass the same gate
-- as manual holds, including executors which force HoldDuration to zero internally.
Functions.RawFirePrompt = Functions.FirePrompt
Functions.FirePrompt = function(Prompt, ...)
	if Globals.InfiniteItemsUnloaded then return end
	if Functions.TryInfinitePrompt and Functions.TryInfinitePrompt(Prompt) then return end
	return Functions.RawFirePrompt(Prompt, ...)
end
Functions.ForceFirePrompt = Functions.FirePrompt

local AutoInteractBlacklist = {
	HidePrompt=true, RiftPrompt=true, StarRiftPrompt=true, ClimbPrompt=true,
	DonatePrompt=true, DialoguePrompt=true, RevivePrompt=true, EnterPrompt=true, AnimatePrompt=true,
	ToolEventPrompt=true, Prompt=true, PropPrompt=true
}

local TriggerDebounce = false

Functions.TriggerPrompt = function(Prompt)
	if not Prompt or not Prompt.Parent then return end
	if AutoInteractBlacklist[Prompt.Name] then return end
	if TriggerDebounce then return end

	local ParentItem = Functions.HasItem(Prompt.Parent.Name)
	if ParentItem and ParentItem:GetAttribute("Durability") and ParentItem:GetAttribute("DurabilityMax")
		and ParentItem:GetAttribute("Durability") >= ParentItem:GetAttribute("DurabilityMax")
	then return end

	local LockPromptNames = { UnlockPrompt=true, SkullPrompt=true, LockPrompt=true, ThingToEnable=true, FusesPrompt=true }
	local IsLockPrompt = LockPromptNames[Prompt.Name]
		or (Prompt.Parent and Prompt.Parent:GetAttribute("Locked") == true)
		or (Prompt.Parent and Prompt.Parent.Parent and Prompt.Parent.Parent.Name == "Locker_Small_Locked" and Prompt.Name == "ActivateEventPrompt")

	if IsLockPrompt then
		if Options.AutoInteractIgnoreList.Value["Locks"] then return end
		local KeyItems = { "Key","GeneratorFuse","KeyBackdoor","KeyElectrical","KeyIron","Lockpick","SkeletonKey","Shears","Multitool" }
		local OffhandKeyItems = { "Key","GeneratorFuse","KeyElectrical","KeyIron" }
		local HasKey = false
		for _, K in KeyItems do if Functions.HasItem(K, true) then HasKey = true break end end
		for _, K in OffhandKeyItems do if Functions.HasItem(K) then HasKey = true break end end
		if not HasKey then return end
	end

	if Prompt.Parent.Name == "CuttableVines" and not Functions.HasItem("Shears", true) and not Functions.HasItem("Multitool", true) or Prompt.Parent.Name == "Chest_Vine" and not Functions.HasItem("Shears", true) and not Functions.HasItem("Multitool", true) or Prompt.Parent.Name == "Cellar" and not Functions.HasItem("Shears", true) and not Functions.HasItem("Multitool", true) then return end
	if Prompt.Parent.Name == "SkullLock" and not Functions.HasItem("SkeletonKey", true) then return end
	if Prompt.Parent.Name == "Lock1" and not Functions.HasItem("Lockpick", true) and not Functions.HasItem("Multitool", true) or Prompt.Parent.Name == "Lock2" and not Functions.HasItem("Lockpick", true) and not Functions.HasItem("Multitool", true) then return end
	if Functions.HasItem("Shears", true) and IsLockPrompt and Prompt.Parent.Name ~= "CuttableVines" and Prompt.Parent.Name ~= "Chest_Vine" and Prompt.Parent.Name ~= "Cellar" then return end

	if Prompt.Parent.Name == "GlitchCube" and Options.AutoInteractIgnoreList.Value["Glitch Fragments"] then return end

	if (Prompt.Parent.Name == "KeyObtain" and (Functions.HasItem("Key") or Functions.HasItem("KeyBackdoor")))
		or (Prompt.Parent.Name == "ElectricalKeyObtain" and Functions.HasItem("KeyElectrical"))
	then return end

	local CurrentDrops = Services.Workspace:FindFirstChild("Drops")
	if CurrentDrops and Prompt:IsDescendantOf(CurrentDrops) and Options.AutoInteractIgnoreList.Value["Dropped Items"] then return end
	if Prompt.Parent.Name == "TrackLever" then return end
	if Prompt.Name == "ActivateEventPrompt" and (Prompt.ActionText == "Close"
		or Prompt.Parent.Name == "ElevatorBreaker"
		or (Prompt.Parent.Parent and Prompt.Parent.Parent.Name == "IndustrialGate"))
	then return end
	if Prompt.Name == "ActivateEventPrompt" and (Prompt.Parent.Name == "Padlock" or Prompt.Parent.Name == "MinesAnchor") then return end
	if Prompt.Parent.Name == "LeverForGate" and Prompt:GetAttribute("Interactions") then return end
	if Prompt.Parent.Parent and (Prompt.Parent.Parent.Name == "DoorFake" or Prompt.Parent.Parent.Name == "FakeDoor") then return end
	if Prompt.Parent:GetAttribute("JeffShop") and Options.AutoInteractIgnoreList.Value["Jeff Items"] then return end
	if Prompt:GetAttribute("AutoInteractIgnore") then return end
	if Prompt.Name == "PushPrompt" and Options.AutoInteractIgnoreList.Value["Minecarts"] then return end
	if (Prompt.Parent.Name == "GoldPile" or Prompt.Parent.Name == "StardustPickup") and Options.AutoInteractIgnoreList.Value["Currency"] then return end
	if (Prompt.Name == "ArchivesOfficeChair" or Prompt.Parent.Name == "ArchivesOfficeChair") and Options.AutoInteractIgnoreList.Value["Office Chairs"] then return end
	if (Prompt.Name == "ArchivesLargePrinter" or Prompt.Parent.Name == "ArchivesLargePrinter") and Options.AutoInteractIgnoreList.Value["Large Printers"] then return end
	if (Prompt.Name == "Vendor_ShakelightVendingMachine" or Prompt.Parent.Name == "Vendor_ShakelightVendingMachine") and Options.AutoInteractIgnoreList.Value["Vending Machines"] then return end
	if (Prompt.Name == "SeatPrompt" or Prompt.Parent.Name == "SeatPrompt") and Options.AutoInteractIgnoreList.Value["Seats"] then return end
	if (Prompt.Name == "TrashcanPrompt" or Prompt.Parent.Name == "TrashcanPrompt") and Options.AutoInteractIgnoreList.Value["Trash Cans"] then return end

	if Prompt.Parent.Name == "Bandage" then
		local BPack = Functions.HasItem("BandagePack")
		if Humanoid.Health >= Humanoid.MaxHealth and not BPack then return end
		if BPack and BPack:GetAttribute("Durability") >= BPack:GetAttribute("DurabilityMax") then return end
	end

	if Prompt.Parent.Name == "Battery" then
		local Tool = Character:FindFirstChildOfClass("Tool")
		local BPack = Functions.HasItem("BatteryPack")
		if not Tool and not BPack then return end
		if Tool and Tool:GetAttribute("LightSource") then
			if Tool:GetAttribute("Durability") and Tool:GetAttribute("DurabilityMax")
				and Tool:GetAttribute("Durability") > Tool:GetAttribute("DurabilityMax")
			then return end
		elseif not BPack then
			return
		end
		if BPack and BPack:GetAttribute("Durability") >= BPack:GetAttribute("DurabilityMax") then return end
	end

	if Prompt.Name == "HerbPrompt" then
		local Effects = Globals.MainUI.MainFrame.Healthbar:FindFirstChild("Effects")
		if Effects and Effects.HerbGreenEffect.Visible then return end
	end

	if (Prompt.Parent.Name == "LibraryHintPaper" or Prompt.Parent.Name == "PickupItem") and (Functions.HasItem("LibraryHintPaper") or Functions.HasItem("LibraryHintPaperHard")) then return end
	if Prompt.Parent.Name == "AlarmClock" and Functions.HasItem("AlarmClock") then return end
	if Prompt.Parent.Name == "KeyObtainFake" or Prompt.Parent.Name == "TithingPlate" then return end

	Functions.FirePrompt(Prompt)
	TriggerDebounce = true
	if Floor == "OldHotel" then task.wait() end
	TriggerDebounce = false
end

Globals.LastAutoInteractFire = tick()
Connections.AutoInteract = Services.RunService.Heartbeat:Connect(function()
	local Active = ToggleOn("AutoInteractToggle") or Options.AutoInteractKeybind:GetState()
    if not Active then return end
    if tick() - Globals.LastAutoInteractFire < 1/60 then return end

	for _, Prompt in Objects.Prompts do
        if Prompt:GetAttribute("ParentRoom") and tonumber(Prompt:GetAttribute("ParentRoom")) ~= tonumber(LocalPlayer:GetAttribute("CurrentRoom")) then continue end

		if Prompt.Parent and (Prompt.Parent:IsA("BasePart") or Prompt.Parent:IsA("Model")) then
			local Distance
			if Prompt.Parent:IsA("BasePart") then
				Distance = LocalPlayer:DistanceFromCharacter(Prompt.Parent.Position)
			else
				Distance = LocalPlayer:DistanceFromCharacter(Prompt.Parent:GetPivot().Position)
			end
			if Distance <= Prompt.MaxActivationDistance and Prompt.Enabled or Distance <= Prompt.MaxActivationDistance and Prompt.Name == "LongPushPrompt" or Distance <= Prompt.MaxActivationDistance and Prompt.Name == "BigPropPrompt" then
				task.spawn(Functions.TriggerPrompt, Prompt)
			end
		end
	end
    Globals.LastAutoInteractFire = tick()
end)

Functions.TryInfinitePrompt = function(Prompt, Manual)
	local Controller = Functions.InfiniteItems
	if Globals.InfiniteItemsUnloaded then return false end
	if Controller and Manual and Controller:IsReplaying(Prompt, true) then return false end
	if Controller and Controller:IsBusy() then
		local CurrentDrops = Services.Workspace:FindFirstChild("Drops")
		if Prompt and Prompt.Name == "ModulePrompt" and CurrentDrops and Prompt:IsDescendantOf(CurrentDrops) then
			return true -- Auto Interact must not pick the tool back up before the lock resolves.
		end
		if Functions.IsInfiniteItemPrompt(Prompt) then
			pcall(function() Prompt:InputHoldEnd() end)
			return true -- Recovery still owns the lock after the toggle is turned off.
		end
		return false
	end
	if not ToggleOn("InfiniteItemsToggle") or not Functions.IsInfiniteItemPrompt(Prompt) then return false end
	local EquippedCharacter = LocalPlayer.Character
	local Equipped = EquippedCharacter and EquippedCharacter:FindFirstChildOfClass("Tool")
	local ItemData = Equipped and ItemNames[Equipped.Name]
	if not ItemData or not Options.InfiniteItemsList.Value[ItemData] then return false end
	pcall(function() Prompt:InputHoldEnd() end)
	if Controller then
		Controller:Begin(Equipped, Prompt)
	else
		Library:Notify("Infinite Items is still loading; lock interaction cancelled.")
	end
	-- A failed preparation must not fall through to ordinary one-use consumption.
	return true
end

-- Install the gate before this download can yield with an already visible menu.
Functions.InfiniteItems = Abysall.RunModule(Abysall.FetchModules({
	InfiniteItems = "https://raw.githubusercontent.com/arda201415/Abysall/refs/heads/main/Games/Doors/InfiniteItems.luau",
}, "Preparing item interactions", 0.9, 0.9).InfiniteItems, "Doors/InfiniteItems")({
	Workspace = Services.Workspace, RunService = Services.RunService, Player = LocalPlayer,
	FirePrompt = Functions.RawFirePrompt,
	RequireServiceTrigger = true,
	RestorePrompt = function(Prompt)
		if Globals.InfiniteItemsUnloaded then
			local Duration = Prompt:GetAttribute("HoldDuration_Old")
			if type(Duration) == "number" then Prompt.HoldDuration = Duration end
		else
			Functions.ApplyPromptHold(Prompt)
		end
	end,
	Changed = function()
		if not Globals.InfiniteItemsUnloaded then Functions.RefreshInfinitePromptHolds() end
	end,
	Enabled = function()
		return ToggleOn("InfiniteItemsToggle") and Functions.CheckCompatability({"fireproximityprompt"})
	end,
	IsCurrent = (function(Session) return function() return getgenv().Abysall == Session end end)(Abysall),
	CanRecover = (function(Session) return function()
		local Active = getgenv().Abysall
		return Active == Session or Active == nil
	end end)(Abysall),
	GetDropRemote = function() return RemotesFolder and RemotesFolder:FindFirstChild("DropItem") end,
	ReportResult = function(Result)
		if not Result.Message or Globals.InfiniteItemsUnloaded then return end
		local Events = {}
		for _, Entry in ipairs(Result.Trace) do Events[#Events + 1] = Entry.Event .. "=" .. Entry.Milliseconds .. "ms" end
		warn("[Abysall:InfiniteItems] " .. Result.Item .. " " .. Result.Outcome
			.. " floor=" .. tostring(Floor) .. " tool=" .. Result.ToolLocation .. " drop=" .. tostring(Result.DropStage)
			.. " | " .. table.concat(Events, ", "))
	end,
	Notify = function(Message)
		if not Globals.InfiniteItemsUnloaded then Library:Notify(Message) end
	end,
})
Session.InfiniteItems = Functions.InfiniteItems

Connections.InfiniteItemsHandler = Services.ProximityPromptService.PromptTriggered:Connect(function(Object, TriggeringPlayer)
	if Functions.InfiniteItems then Functions.InfiniteItems:ObserveTriggered(Object, TriggeringPlayer) end
	-- ONCEDEN sadece FakePrompt (klon) nesneleri islenirdi.
	-- Klon/parent degistirme kaldirildigi icin artik GERCEK prompt'lar isleniyor.
	if Object:GetAttribute("FakePrompt") then return end
	if Object.Name == "ModulePrompt" then return end
	if Functions.InfiniteItems and Functions.InfiniteItems:IsBusy() then return end
	-- Respawn/lobby: Character can be nil, which used to error on the lookup below.
	if not Character or not Character.Parent then return end

	local ToolNames = { "Lockpick","Shears","SkeletonKey","Key","GeneratorFuse","KeyElectrical","KeyBackdoor","KeyIron", "Multitool" }
	local AnimateToolNames = { "Lockpick","Shears","SkeletonKey","Key","KeyElectrical","KeyBackdoor","KeyIron", "Multitool" }
	local Tool
	for _, N in ToolNames do Tool = Character:FindFirstChild(N) if Tool then break end end

	local Prompt = Object
	local ParentName = Prompt.Parent and Prompt.Parent.Name or ""
	local LockPromptNames = { UnlockPrompt=true, SkullPrompt=true, LockPrompt=true, ThingToEnable=true, FusesPrompt=true }
	local IsLockPrompt = LockPromptNames[Object.Name]
		or (Prompt.Parent and Prompt.Parent:GetAttribute("Locked") == true)
		or (Prompt.Parent and Prompt.Parent.Parent and Prompt.Parent.Parent.Name == "Locker_Small_Locked" and Object.Name == "ActivateEventPrompt")
	if IsLockPrompt then
		if Options.AutoInteractIgnoreList.Value["Locks"] then return end
		local KeyItems = { "Key","GeneratorFuse","KeyBackdoor","KeyElectrical","KeyIron","Lockpick","SkeletonKey","Shears","Multitool" }
		local OffhandKeyItems = { "Key","GeneratorFuse","KeyElectrical","KeyIron" }
		local HasKey = false
		for _, K in KeyItems do if Functions.HasItem(K, true) then HasKey = true break end end
		for _, K in OffhandKeyItems do if Functions.HasItem(K) then HasKey = true break end end
		if not HasKey then return end
	end

	if ParentName == "CuttableVines" and not Functions.HasItem("Shears", true) and not Functions.HasItem("Multitool", true) or ParentName == "Chest_Vine" and not Functions.HasItem("Shears", true) and not Functions.HasItem("Multitool", true) or ParentName == "Cellar" and not Functions.HasItem("Shears", true) and not Functions.HasItem("Multitool", true) then return end
	if ParentName == "SkullLock" and not Functions.HasItem("SkeletonKey", true) then return end
	if ParentName == "Lock1" and not Functions.HasItem("Lockpick", true) and not Functions.HasItem("Multitool", true) or ParentName == "Lock2" and not Functions.HasItem("Lockpick", true) and not Functions.HasItem("Multitool", true) then return end
	if Functions.HasItem("Shears", true) and IsLockPrompt and ParentName ~= "CuttableVines" and ParentName ~= "Chest_Vine" and ParentName ~= "Cellar" then return end

	if Tool and table.find(AnimateToolNames, Tool.Name) and Globals.UseAnimation and Globals.UseAnimationBreak then
		Globals.UseAnimation:Stop()
		Globals.UseAnimationBreak:Stop()
		Globals.UseAnimationBreak:Play()
		if Tool.Name == "Shears" then
			local H = Tool:WaitForChild("Handle", 5)
			local S = H and H:WaitForChild("sound_prompt", 5)
			if S then pcall(function() S:Play() end) end
		end
	end

	local IsToolUsePrompt = IsLockPrompt
		or ParentName == "CuttableVines" or ParentName == "Chest_Vine" or ParentName == "Cellar"
		or ParentName == "SkullLock" or ParentName == "Lock1" or ParentName == "Lock2"

end)

Connections.FloorReplicatedHandler = FloorReplicated.DescendantAdded:Connect(function(Object)
	if Object.Name == "GlitchScreech" then
		Modules.GlitchScreech = Object
		if ToggleOn("RemoveScreech") then Object.Name = "GlitchScreech_Disabled" end
	end
	if Object.Name:find("Jumpscare") and Object:IsA("ModuleScript")
		and not Object.Name:find("Eyestalk") and not Object.Name:find("Groundskeeper") and not Object.Name:find("Monument")
	then
		Object:SetAttribute("OriginalName", Object.Name)
		if ToggleOn("DisableEntityJumpscares") then Object.Name = Object.Name .. "_Disabled" end
		table.insert(Objects.JumpscareModules, Object)
	end
end)

if FloorReplicated:FindFirstChild("DigitalTimer") then
	Connections.HasteTimerConnection = FloorReplicated.DigitalTimer:GetPropertyChangedSignal("Value"):Connect(function()
		if ToggleOn("NotifyHasteTime") then Functions.Caption(Functions.GetHasteTime(), true) end
	end)
end

-- Drone Stampede sayaç + 10sn erken uyarı (NotifyHasteTime gibi, Haste'den bağımsız)
Functions.IsArchivesFloor = function()
	local Ok, Name = pcall(function() return tostring(Floor) end)
	if not Ok then return false end
	return Name:lower():find("archiv") ~= nil
end

Functions.WarnDroneStampede = function(Remaining, TargetHour, ClockText)
	local State = Globals.DroneStampedeState
	local WarningTime = 10
	pcall(function()
		if Options.DroneStampedeWarning then WarningTime = Options.DroneStampedeWarning.Value end
	end)
	local CycleKey = tostring(TargetHour) .. "_" .. tostring(math.floor((tick() - State.RunStartTick) / 720))
	if State.WarnedFor == CycleKey then return end
	if tick() - State.LastWarnTick < 20 then return end
	State.WarnedFor = CycleKey
	State.LastWarnTick = tick()
	local TargetText = (TargetHour == 5 and "5:00") or "9:00"
	local Body = "Stampede in ~" .. math.max(1, math.floor(Remaining + 0.5)) .. "s (" .. TargetText .. "). Ortadan cekil, kenarlara gec / hide!"
	if ClockText then
		Body = "Clock " .. ClockText .. " -> " .. TargetText .. " in ~" .. math.max(1, math.floor(Remaining + 0.5)) .. "s. Ortadan cekil / hide!"
	end
	Functions.Notify({ Title = "Drone Stampede incoming!", Body = Body, Time = 6 })
	if Toggles.EntityChatToggle and ToggleOn("EntityChatToggle") then
		pcall(function() Functions.SendChat("Drone Stampede in " .. math.max(1, math.floor(Remaining + 0.5)) .. "s! (" .. TargetText .. ")") end)
	end
end

Functions.NotifyStampedeNow = function(Source)
	local State = Globals.DroneStampedeState
	if tick() - State.LastStampedeTick < 15 then return end
	State.LastStampedeTick = tick()
	State.WarnedFor = nil
	-- Fallback sayaci kalibre et: 12h dongude 9:00 = pos 0, 5:00 = pos 480
	if Source == "5:00" then
		State.RunStartTick = tick() - 480
	elseif Source == "9:00" then
		State.RunStartTick = tick()
	end
	Functions.Notify({ Title = "DRONE STAMPEDE!", Body = "Stampede NOW" .. (Source and (" (" .. tostring(Source) .. ")") or "") .. "! Ortadan cekil, kenarlara gec / hide!", Time = 6 })
	if Toggles.EntityChatToggle and ToggleOn("EntityChatToggle") then
		pcall(function() Functions.SendChat("DRONE STAMPEDE NOW!") end)
	end
end

Connections.DroneStampedeLoop = Services.RunService.Heartbeat:Connect(function()
	pcall(function()
		local StampedeTimeOn = Toggles.NotifyStampedeTime and ToggleOn("NotifyStampedeTime")
		local StampedeWarnOn = Toggles.NotifyDroneStampede and ToggleOn("NotifyDroneStampede")
		if not StampedeTimeOn and not StampedeWarnOn then return end
		if not Functions.IsArchivesFloor() then return end
		-- 0.25sn throttle (Caption spamını engelle)
		local State = Globals.DroneStampedeState
		if tick() - (State._LastPoll or 0) < 0.25 then return end
		State._LastPoll = tick()

		local Remaining, TargetHour, ClockText, Source = Functions.GetDroneStampedeCountdown()
		if not Remaining then return end

		local WarningTime = 10
		pcall(function()
			if Options.DroneStampedeWarning then WarningTime = Options.DroneStampedeWarning.Value end
		end)

		-- Sayaç (NotifyHasteTime gibi caption)
		if StampedeTimeOn then
			local Second = math.floor(Remaining)
			if Second ~= State.LastCaptionSecond then
				State.LastCaptionSecond = Second
				local TargetText = (TargetHour == 5 and "5:00") or "9:00"
				local Prefix = "Stampede"
				if ClockText then Prefix = "Clock " .. ClockText end
				Functions.Caption(Prefix .. " -> " .. TargetText .. " in " .. Functions.FormatStampedeTime(Remaining), Remaining <= WarningTime)
			end
		end

		-- 10sn kala uyarı
		if StampedeWarnOn and Remaining <= WarningTime and Remaining > 0 then
			Functions.WarnDroneStampede(Remaining, TargetHour, ClockText)
		end

		-- Stampede anı (saat tam 5:00 / 9:00)
		if Remaining <= 1.5 and Remaining >= 0 then
			Functions.NotifyStampedeNow(TargetHour == 5 and "5:00" or "9:00")
		end
	end)
end)

-- Chime sesi = stampede çok yakında (hoparlörden chime -> horde). Son uyarı olarak yakala.
Connections.DroneStampedeChime = Services.Workspace.DescendantAdded:Connect(function(Obj)
	pcall(function()
		if not Functions.IsArchivesFloor() then return end
		if not ((Toggles.NotifyDroneStampede and ToggleOn("NotifyDroneStampede")) or (Toggles.NotifyStampedeTime and ToggleOn("NotifyStampedeTime"))) then return end
		if Obj:IsA("Sound") then
			local N = (Obj.Name or ""):lower()
			local ParentName = ""
			pcall(function() ParentName = (Obj.Parent and Obj.Parent.Name or ""):lower() end)
			local Full = N .. " " .. ParentName
			if Full:find("chime") or Full:find("bell") or Full:find("speaker") or Full:find("clock") or Full:find("stampede") or Full:find("rushhour") or Full:find("rush_hour") then
				RoomResources:Once(Obj, Obj.Played, function()
					Functions.NotifyStampedeNow("chime")
				end)
				-- Zaten çalıyorsa direkt uyar
				pcall(function()
					if Obj.Playing then Functions.NotifyStampedeNow("chime") end
				end)
			end
		end
	end)
end)

-- Toplu Drone spawn = stampede başladı (yedek tespit: 4sn içinde 3+ Drone/DroneMoving)
do
	Connections.DroneStampedeSpawn = Services.Workspace.ChildAdded:Connect(function(Entity)
		pcall(function()
			if Entity.Name ~= "Drone" and Entity.Name ~= "DroneMoving" then return end
			local State = Globals.DroneStampedeState
			table.insert(State.RecentDroneSpawns, tick())
			-- eski kayıtları temizle
			local Fresh = {}
			for _, T in State.RecentDroneSpawns do
				if tick() - T < 4 then table.insert(Fresh, T) end
			end
			State.RecentDroneSpawns = Fresh
			if #Fresh >= 3 then
				State.RecentDroneSpawns = {}
				if Functions.IsArchivesFloor() and ((Toggles.NotifyDroneStampede and ToggleOn("NotifyDroneStampede")) or (Toggles.NotifyStampedeTime and ToggleOn("NotifyStampedeTime"))) then
					Functions.NotifyStampedeNow("horde")
				end
			end
		end)
	end)
end

-- Bypass Drone: "Drones" modeli icindeki "WalkedInto" remote'unu sil (dokununca dusurmesin)
Connections.DroneBypassHandler = Services.Workspace.DescendantAdded:Connect(function(Obj)
	pcall(function()
		if not (Toggles.BypassDrone and ToggleOn("BypassDrone")) then return end
		if Obj.Name == "WalkedInto" and (Obj:IsA("RemoteEvent") or Obj:IsA("RemoteFunction")) then
			if Obj:FindFirstAncestor("Drones") then Obj:Destroy() end
		elseif Obj.Name == "Drones" and (Obj:IsA("Model") or Obj:IsA("Folder")) then
			local Model = Obj
			task.defer(function() Functions.RemoveDroneWalkedInto(Model) end)
		end
	end)
end)

-- Ransom gorununce hareketsiz kal (hareket edeni yakalar, 500 gold ister, ~90sn surer)
Globals.RansomFrozen = false
Functions.SetRansomFrozen = function(Frozen)
	pcall(function()
		if Frozen == Globals.RansomFrozen then return end
		if not Humanoid then return end
		Globals.RansomFrozen = Frozen
		if Frozen then
			Humanoid.WalkSpeed = 0
		else
			local Boost = 0
			pcall(function()
				if Toggles.SpeedBoostToggle and ToggleOn("SpeedBoostToggle") and Options.SpeedBoostSlider then
					Boost = Options.SpeedBoostSlider.Value
				end
			end)
			Humanoid.WalkSpeed = Functions.GetCurrentSpeed() + Boost
		end
	end)
end
OnChange("RansomFreeze", function(Value)
	if not Value then Functions.SetRansomFrozen(false) end
end)
Functions.TriggerRansomFreeze = function(Source)
	if not (Toggles.RansomFreeze and ToggleOn("RansomFreeze")) then return end
	if not Functions.IsArchivesFloor() then return end
	if Globals.RansomFrozen then return end
	Functions.Notify({ Title = "RANSOM! Kıpırdama!", Body = "Hic hareket etme, 500 gold hazirla. (" .. tostring(Source) .. ")", Time = 6 })
	Functions.Caption("RANSOM - DUR, KIPIRDAMA", true)
	if Toggles.EntityChatToggle and ToggleOn("EntityChatToggle") then
		pcall(function() Functions.SendChat("Ransom! Don't move!") end)
	end
	Functions.SetRansomFrozen(true)
	task.delay(90, function() Functions.SetRansomFrozen(false) end)
end
Connections.RansomWatcher = Services.Workspace.ChildAdded:Connect(function(Obj)
	pcall(function()
		if Obj.Name ~= "Ransom" then return end
		Functions.TriggerRansomFreeze("entity")
		Obj.Destroying:Once(function() Functions.SetRansomFrozen(false) end)
	end)
end)
Connections.RansomUIWatcher = LocalPlayer.PlayerGui.DescendantAdded:Connect(function(Obj)
	pcall(function()
		local N = string.lower(Obj.Name or "")
		if not N:find("ransom") then return end
		if not (Obj:IsA("ScreenGui") or Obj:IsA("Frame") or Obj:IsA("ImageLabel") or Obj:IsA("TextLabel")) then return end
		Functions.TriggerRansomFreeze("ui")
		Obj.Destroying:Once(function() Functions.SetRansomFrozen(false) end)
	end)
end)

-- Sıradaki kapının arkasında bekleyen sabit drone uyarısı
Connections.DroneDoorWatcher = Services.RunService.Heartbeat:Connect(function()
	pcall(function()
		if not (Toggles.NotifyDroneAtDoor and ToggleOn("NotifyDroneAtDoor")) then return end
		if not Functions.IsArchivesFloor() then return end
		if not RootPart then return end
		local State = Globals.DroneStampedeState
		if tick() - (State._LastDoorCheck or 0) < 1.5 then return end
		State._LastDoorCheck = tick()
		local Dist = 15
		pcall(function() if Options.DroneDoorDistance then Dist = Options.DroneDoorDistance.Value end end)
		-- en yakin RoomExit
		local BestExit, BestD = nil, 80
		for _, Room in CurrentRooms:GetChildren() do
			local Exit = Room:FindFirstChild("RoomExit")
			if Exit and Exit:IsA("BasePart") then
				local D = (Exit.Position - RootPart.Position).Magnitude
				if D < BestD then BestD, BestExit = D, Exit end
			end
		end
		if not BestExit then State._DoorWarnedFor = nil return end
		if State._DoorWarnedFor == BestExit then return end
		-- "Drones" konumlarini 5sn'de bir tazele (her kontrolde tum odalari gezmek kasma yapar)
		if tick() - (State._LastDroneCache or 0) > 5 then
			State._LastDroneCache = tick()
			local List = {}
			for _, Room in CurrentRooms:GetChildren() do
				for _, Desc in Room:GetDescendants() do
					if Desc.Name == "Drones" and (Desc:IsA("Model") or Desc:IsA("Folder") or Desc:IsA("BasePart")) then
						local Pos = nil
						if Desc:IsA("Model") then
							local Ok, Pv = pcall(function() return Desc:GetPivot() end)
							if Ok and Pv then Pos = Pv.Position end
						elseif Desc:IsA("BasePart") then
							Pos = Desc.Position
						else
							local First = Desc:FindFirstChildWhichIsA("BasePart", true)
							if First then Pos = First.Position end
						end
						if Pos then table.insert(List, Pos) end
					end
				end
			end
			State._DronesCache = List
		end
		local Count = 0
		local Cache = State._DronesCache or {}
		for _, Pos in Cache do
			if (Pos - BestExit.Position).Magnitude <= Dist then
				Count += 1
			end
		end
		if Count > 0 then
			State._DoorWarnedFor = BestExit
			Functions.Notify({ Title = "Drone kapida!", Body = "Siradaki kapinin arkasinda " .. tostring(Count) .. " drone grubu var. Camdan kontrol et!", Time = 5 })
			if Toggles.EntityChatToggle and ToggleOn("EntityChatToggle") then
				pcall(function() Functions.SendChat("Drone behind next door!") end)
			end
		end
	end)
end)

-- Honcho mail odasi: BoxID'si bir deposit ile uyusan kutulari ESP'le
Globals.HonchoBoxes = {}
Functions.ReadMailBoxID = function(Model, Names)
	if not Model then return nil end
	local Found = nil
	pcall(function()
		for _, N in Names do
			local V = Model:GetAttribute(N)
			if V ~= nil then Found = tostring(V) break end
		end
		if not Found then
			for AttrName, AttrValue in Model:GetAttributes() do
				for _, N in Names do
					if string.lower(AttrName) == string.lower(N) then Found = tostring(AttrValue) break end
				end
				if Found then break end
			end
		end
		if not Found then
			for _, N in Names do
				local Child = Model:FindFirstChild(N)
				if Child and (Child:IsA("StringValue") or Child:IsA("IntValue") or Child:IsA("NumberValue")) then
					Found = tostring(Child.Value)
					break
				end
			end
		end
		if not Found then
			for _, Child in Model:GetChildren() do
				for _, N in Names do
					if string.lower(Child.Name) == string.lower(N)
						and (Child:IsA("StringValue") or Child:IsA("IntValue") or Child:IsA("NumberValue"))
					then
						Found = tostring(Child.Value)
						break
					end
				end
				if Found then break end
			end
		end
	end)
	return Found
end
Functions.SweepHonchoBoxes = function()
	pcall(function()
		for _, Obj in Services.Workspace:GetDescendants() do
			if Obj.Name == "ArchivesStorageBox" or Obj.Name == "ArchivesPackageDeposit" then
				local Known = false
				for _, Entry in Globals.HonchoBoxes do
					if Entry.Model == Obj then Known = true break end
				end
				if not Known then table.insert(Globals.HonchoBoxes, { Model = Obj, Label = nil }) end
			end
		end
	end)
	Globals._LastHonchoSweep = tick()
end
Functions.RefreshHonchoBoxESP = function()
	if not (Toggles.HonchoBoxESPToggle and ToggleOn("HonchoBoxESPToggle")) then return end
	pcall(function()
		-- agir tam tarama sadece cache bossa ve en son 15sn'den eskiyse (yeni eklenenleri DescendantAdded yakalar)
		if #Globals.HonchoBoxes == 0 and tick() - (Globals._LastHonchoSweep or 0) > 15 then
			Functions.SweepHonchoBoxes()
		end
		-- olu/silinenleri temizle
		for I = #Globals.HonchoBoxes, 1, -1 do
			local Entry = Globals.HonchoBoxes[I]
			if not Entry.Model or not Entry.Model:IsDescendantOf(Services.Workspace) then
				if Entry.Model then Functions.RemoveESP(Entry.Model) end
				table.remove(Globals.HonchoBoxes, I)
			end
		end
		-- deposit ID'lerini topla
		local DepositIDs = {}
		for _, Entry in Globals.HonchoBoxes do
			if Entry.Model and Entry.Model.Name == "ArchivesPackageDeposit" then
				local ID = Functions.ReadMailBoxID(Entry.Model, {"BoxID"})
				if ID then DepositIDs[ID] = true end
				local WantLabel = ID and ("Deposit [" .. ID .. "]") or nil
				if WantLabel ~= Entry.Label then
					Entry.Label = WantLabel
					if WantLabel then
						Functions.AddESP({ Object = Entry.Model, Text = WantLabel, Color = Options.HonchoBoxESPColor.Value }, false)
					else
						Functions.RemoveESP(Entry.Model)
					end
				end
			end
		end
		-- ID'si bir deposit ile uyusan kutulari isaretle
		for _, Entry in Globals.HonchoBoxes do
			if Entry.Model and Entry.Model.Name == "ArchivesStorageBox" then
				local ID = Functions.ReadMailBoxID(Entry.Model, {"Tool_BoxID"})
				local WantLabel = (ID and DepositIDs[ID]) and ("Box [" .. ID .. "] -> Deposit") or nil
				if WantLabel ~= Entry.Label then
					Entry.Label = WantLabel
					if WantLabel then
						Functions.AddESP({ Object = Entry.Model, Text = WantLabel, Color = Options.HonchoBoxESPColor.Value }, false)
					else
						Functions.RemoveESP(Entry.Model)
					end
				end
			end
		end
	end)
end
Connections.HonchoBoxWatcher = Services.Workspace.DescendantAdded:Connect(function(Obj)
	pcall(function()
		if Obj.Name ~= "ArchivesStorageBox" and Obj.Name ~= "ArchivesPackageDeposit" then return end
		local Known = false
		for _, Entry in Globals.HonchoBoxes do
			if Entry.Model == Obj then Known = true break end
		end
		if not Known then table.insert(Globals.HonchoBoxes, { Model = Obj, Label = nil }) end
		RoomResources:Once(Obj, Obj.Destroying, function()
			Functions.RemoveESP(Obj)
			for I = #Globals.HonchoBoxes, 1, -1 do
				if Globals.HonchoBoxes[I].Model == Obj then table.remove(Globals.HonchoBoxes, I) end
			end
		end)
		Functions.RefreshHonchoBoxESP()
	end)
end)
Connections.HonchoBoxLoop = Services.RunService.Heartbeat:Connect(function()
	pcall(function()
		if not (Toggles.HonchoBoxESPToggle and ToggleOn("HonchoBoxESPToggle")) then return end
		local Now = tick()
		if Now - (Globals._LastHonchoRefresh or 0) < 2 then return end
		Globals._LastHonchoRefresh = Now
		Functions.RefreshHonchoBoxESP()
	end)
end)

Connections.FogHandler = Services.Lighting:GetPropertyChangedSignal("FogEnd"):Connect(function()
	if Services.Lighting.FogEnd ~= 10000000 then
		Globals.OldFog = Services.Lighting.FogEnd
	end
	if ToggleOn("RemoveCameraFog") then
		Services.Lighting.FogEnd = 10000000
	end
end)

Connections.FogHandler2 = Services.Lighting.DescendantAdded:Connect(Functions.WatchFog)

local RusherAliases = { Rush=true, Ambush=true, Eyes=true, Lookman=true, Blitz=true, ["A-60"]=true, ["A-120"]=true, AR0xMBUSH=true, ["RNIUSHCG=="]=true, ["Custom Entity"]=true, CustomEntity=true }

local function ProcessEntitySpawn(Entity)
	if not RoomResources:IsAlive(Entity) then return end
	if Entity.Name == "DoorFake" or Entity.Name == "FakeDoor" then
		Functions.TrackDupeDoor(Entity)
		return
	end
	local EntityData = Entities[Entity.Name]
	if not EntityData then
		-- Bilinmeyen workspace modeli: sessiz gecme, F9'a dus (throttle'li).
		-- Boylece yeni/degisen entity isimleri hemen belli olur.
		if Entity:IsA("Model") and Entity.Name ~= "CurrentRooms" then
			Globals._UnknownWarned = Globals._UnknownWarned or {}
			local Last = Globals._UnknownWarned[Entity.Name] or 0
			if tick() - Last > 30 then
				Globals._UnknownWarned[Entity.Name] = tick()
				warn("[Abysall] bilinmeyen entity (algilanmadi): " .. tostring(Entity.Name))
			end
		end
		return
	end

	TrackCreakModel(Entity)

	local PPStart = tick()
	while RoomResources:IsAlive(Entity) and not Entity.PrimaryPart and tick() - PPStart < 10 do
		local Prefer = Entity:FindFirstChild("HumanoidRootPart") or Entity:FindFirstChild("RushNew")
		if Prefer and Prefer:IsA("BasePart") then
			Entity.PrimaryPart = Prefer
		else
			for _, Child in Entity:GetChildren() do
				if Child:IsA("BasePart") then Entity.PrimaryPart = Child break end
			end
		end
		task.wait()
	end
	if not RoomResources:IsAlive(Entity) then return end
	if not Entity.PrimaryPart then
		warn("[Abysall] entity PrimaryPart yok: " .. tostring(Entity.Name))
		return
	end
	task.wait(0.1)

	if not RoomResources:IsAlive(Entity) or not Entity.PrimaryPart or LocalPlayer:DistanceFromCharacter(Entity.PrimaryPart.Position) >= 10000 then return end

	local Alias = EntityData.Alias
    local RealAlias = Alias
	if Options.EntityList.Value[Alias] and ToggleOn("NotifyEntities") then
		local NotifyTitle = EntityData.NotifyMessage.Title
		local NotifyBody  = EntityData.NotifyMessage.Body
		local NotifyImage = EntityIcons[Entity.Name]

		if Entity.Name == "RushMoving" and Entity.PrimaryPart.Name ~= "RushNew" then
			NotifyTitle = NotifyTitle:gsub("Rush", Entity.PrimaryPart.Name)
			local Attachment = Entity.PrimaryPart:WaitForChild("Attachment", 5)
			local Emitter = Attachment and Attachment:FindFirstChildOfClass("ParticleEmitter")
			if Emitter then NotifyImage = Emitter.Texture end
			Alias = Entity.PrimaryPart.Name
		end

		Functions.Notify({ Title = NotifyTitle, Body = NotifyBody, Image = NotifyImage, Time = ToggleOn("NotifyKeepNotifications") and Entity or nil })

		if ToggleOn("EntityChatToggle") then
			Functions.SendChat(Alias .. " " .. Options.EntityChatMessage.Value)
		end
	end

	if Entity.Name ~= "GloombatSwarm" then
		if ToggleOn("EntityESPToggle") and Options.EntityESPOptions.Value[RealAlias] then
			if Entity.Name == "MonumentEntity" then
				Functions.AddESP({ Object = Entity.Top, Text = Alias, Color = Options.EntityESPColor.Value })
			else
				Functions.AddESP({ Object = Entity, Text = Alias, Color = Options.EntityESPColor.Value })
			end
		end
		table.insert(Objects.Entities, Entity)
	end

	if RusherAliases[EntityData.Alias] then
		local HighlightHumanoid = Instance.new("Humanoid", Entity)
		HighlightHumanoid.Name = "HighlightHumanoid"
		RoomResources:TrackInstance(Entity, HighlightHumanoid)
		local Root = Entity.PrimaryPart
		if Root then Root.Transparency = 0.999 Root.Material = Enum.Material.Plastic end
	end

	if Entity.Name == "Lookman" then
		CurrentRooms.ChildAdded:Wait()
		task.wait(10)
		Entity:Destroy()
	end
end

local function QueueEntitySpawn(Entity)
	RoomResources:Spawn(Entity, ProcessEntitySpawn, Entity)
end
Connections.EntityHandler = Services.Workspace.ChildAdded:Connect(QueueEntitySpawn)

-- Bazi entity'ler Workspace altinda degil, workspace.Camera altinda spawn oluyor
-- (orn. NoiseModel). Onlar icin Camera'yi da izlemek gerekiyor.
local CameraContainer = Services.Workspace:FindFirstChild("Camera")
if CameraContainer then
	Connections.CameraEntityHandler = RoomResources:Connect(CameraContainer, CameraContainer.ChildAdded, QueueEntitySpawn)
	for _, Child in ipairs(CameraContainer:GetChildren()) do
		QueueEntitySpawn(Child)
	end
end
Connections.CameraWatcher = Services.Workspace.ChildAdded:Connect(function(Child)
	if Child.Name == "Camera" then
		if Connections.CameraEntityHandler then Connections.CameraEntityHandler:Disconnect() end
		Connections.CameraEntityHandler = RoomResources:Connect(Child, Child.ChildAdded, QueueEntitySpawn)
	end
end)

Connections.LiveEntitiesFolderWatcher = Services.Workspace.DescendantAdded:Connect(function(Object)
	if Object.Name == "LiveEntities" and ToggleOn("LiveEntitiesESPToggle") then
		WatchLiveEntitiesFolder()
	end
end)

local LastClean = tick()
Connections.Cleaner = Services.RunService.Heartbeat:Connect(function()
	if Unloaded then return end
	if tick() - LastClean <= 0.5 then return end
	LastClean = tick()

	RoomResources:Sweep()
	if LiveEntitiesFolder and not RoomResources:IsAlive(LiveEntitiesFolder) then
		UnhookLiveEntitiesFolder()
	end
	if Globals.RoomsAutoWalkOwner and not RoomResources:IsAlive(Globals.RoomsAutoWalkOwner) then
		Globals.RoomsAutoWalkActive, Globals.RoomsAutoWalkOwner = false, nil
	end
	local function Prune(Array, Alive)
		local Write, Length = 1, #Array
		for Read = 1, Length do
			local Value = Array[Read]
			if Alive(Value) then Array[Write], Write = Value, Write + 1 end
		end
		for I = Write, Length do Array[I] = nil end
	end
	Prune(PromptsToFire, function(Prompt) return RoomResources:IsAlive(Prompt) end)
	Prune(Globals.HonchoBoxes, function(Entry)
		if Entry.Model and RoomResources:IsAlive(Entry.Model) then return true end
		if Entry.Model then Functions.ForgetObjectESP(Entry.Model) end
		return false
	end)
	local State = Globals.DroneStampedeState
	for _, Name in ipairs({ "CachedClockLabels", "CachedTimeValues", "CachedArchivesClocks" }) do
		Prune(State[Name], function(Object)
			return Object:IsDescendantOf(game) and (not Object:IsDescendantOf(Services.Workspace) or RoomResources:IsAlive(Object))
		end)
	end
	if State._DoorWarnedFor and not RoomResources:IsAlive(State._DoorWarnedFor) then State._DoorWarnedFor = nil end
	if Globals.Minecart and not RoomResources:IsAlive(Globals.Minecart) then Globals.Minecart = nil end
	for Name, Last in pairs(Globals._UnknownWarned or {}) do
		if tick() - Last > 60 then Globals._UnknownWarned[Name] = nil end
	end
	-- Compact only the existing queue/caches, never scan or delete game rooms.
	local Queue = {}
	for I = Globals.QueueHead, Globals.QueueTail - 1 do
		local Object = Globals.ObjectQueue[I]
		if Object and RoomResources:IsAlive(Object) then
			Queue[#Queue + 1] = Object
		elseif Object then
			Globals.QueuedSet[Object] = nil
		end
	end
	Globals.ObjectQueue, Globals.QueueHead = Queue, 1
	Globals.QueueCount, Globals.QueueTail = #Queue, #Queue + 1
	local InFlight, Stuck = 0, 0
	for Object, Started in pairs(Globals.HandlingObjects) do
		if RoomResources:IsAlive(Object) then
			InFlight += 1
			if tick() - Started > 20 then
				Stuck += 1
				Globals.StuckLast = Object.Name .. " (" .. Object.ClassName .. ")"
			end
		else
			Globals.HandlingObjects[Object], Globals.QueuedSet[Object] = nil, nil
		end
	end
	Globals.QueueInFlight, Globals.StuckCount = InFlight, Stuck
end)

local LastPromptFix = tick()
Connections.PromptFixer = Services.RunService.Heartbeat:Connect(function()
	if tick() - LastPromptFix <= 0.5 then return end
	LastPromptFix = tick()
	for _, Prompt in Objects.Prompts do
		if Prompt:HasTag("DisableWhenEnabledOnClient") then
			Prompt:RemoveTag("DisableWhenEnabledOnClient")
		end
	end
end)

if LocalPlayer.Character then
	task.spawn(function() Functions.HandleCharacter(LocalPlayer.Character) end)
end

Connections.CharacterAdded = LocalPlayer.CharacterAdded:Connect(function(NewCharacter)
	if Connections.MainHandler then
		Connections.MainHandler:Disconnect()
		Connections.MainHandler = nil
	end
	task.wait(0.5)
	Functions.HandleCharacter(NewCharacter)
end)

Library:OnUnload(function()
	Unloaded = true
	Globals.AutoPlayRunning = false
	local AutoPlaySpeedRestored = Humanoid and AutoPlaySavedWalkSpeed[Humanoid] ~= nil
	if Functions.StopAutoPlay then Functions.StopAutoPlay() end
	AutoPlayRestoreWalkSpeed()
	Globals.RoomsAutoWalkActive = false
	ForgetRunning = false
	if RoomResources then RoomResources:Destroy() end
	for Object in pairs(RoomESPOptions) do Functions.RemoveESP(Object) end
	table.clear(Globals.ObjectQueue)
	table.clear(Globals.HandlingObjects)
	table.clear(Globals.ProcessedObjects)
	table.clear(PromptsToFire)
	Globals.InfiniteItemsUnloaded = true
	if Functions.InfiniteItems then Functions.InfiniteItems:Destroy() end
	Functions.RestoreInfinitePromptHolds()
	-- Never replace a later addon hook. Only detach this session's behavior;
	-- permanent forwarders retain their originals and are reused on reload.
	DetachDoorsHooks()
	Functions.StopVelocityManipulation()
	pcall(function() Functions.ApplyPositionSpoof(false) end)
	for Key, Connection in Connections do
		if type(Key) == "string" then
			pcall(function() Connection:Disconnect() end)
		else
			pcall(function() Key:Disconnect() end)
			pcall(function() Connection:Disconnect() end)
		end
	end

	-- PROMPT'LAR GERI AL: en kritik adim, en basta olmali. Onceki oturumdan
	-- kalan sahte (Fake) prompt'lar duyada kalirsa E tusu hicbir sey yapmaz
	-- (gercek prompt CoreGui'de sakli, eslesme tablosu bostu). Asagidaki
	-- temizlik adimlarindan biri patlarsa buraya hiccbir zaman ulasmazdi.
	pcall(function()
		for _, Prompt in ipairs(Objects.Prompts) do
			if FakePrompts[Prompt] then
				local Real = FakePrompts[Prompt]
				pcall(function() Real.Parent = Prompt.Parent end)
				pcall(function() Prompt:Destroy() end)
			end
			if Prompt.Parent then
				pcall(function()
					Functions.RestoreRoomPrompt(Prompt)
				end)
			end
		end
	end)

	-- Kalan temizlik: tek bir hata geri kalanini bosmasin
	pcall(function()
	for Model in pairs(CreakModels) do
		SetCreakTouch(Model, false)
		CreakModels[Model] = nil
	end

	for _, Object in Objects.SeekBridges do Object:Destroy() end

	RestoreCreakModels()

	for _, Fog in Globals.FogInstances do
		Fog.Density = Fog:GetAttribute("Density_Old")
	end
	Services.Lighting.FogEnd = Globals.OldFog

	if Globals.MainUI then
		local Vignette = Globals.MainUI:FindFirstChild("HideVignette") or Globals.MainUI.MainFrame:FindFirstChild("HideVignette")
		if Vignette then Vignette.Image = "rbxassetid://6100076320" end
	end

	local ModuleRestores = {
		Screech = "Screech", Glitch = "Glitch", Shade = "Shade",
		SpiderJumpscare = "SpiderJumpscare", A90 = "A90", Dread = "Dread", Void = "Void"
	}
	for Key, OriginalName in ModuleRestores do
		if Modules[Key] then Modules[Key].Name = OriginalName end
	end

	if FakeEvents.Screech then pcall(function() FakeEvents.Screech:Destroy() end) end
	if FakeEvents.Screech_Real then pcall(function() FakeEvents.Screech_Real.Parent = RemotesFolder end) end
	if FakeEvents.Shade then pcall(function() FakeEvents.Shade:Destroy() end) end
	if FakeEvents.Shade_Real then pcall(function() FakeEvents.Shade_Real.Parent = RemotesFolder end) end

	if FakeEvents.A90_Real then
		FakeEvents.A90:Destroy()
		FakeEvents.A90_Real.Parent = RemotesFolder
	end
	if FakeEvents.Surge_Real then
		FakeEvents.Surge:Destroy()
		FakeEvents.Surge_Real.Parent = RemotesFolder
	end

	Globals.SeekNodesFolder:Destroy()
	Globals.RoomsNodesFolder:Destroy()
	if Globals.ManipulateBody then Globals.ManipulateBody:Destroy(); Globals.ManipulateBody = nil end

	local OldAmbient = nil
	pcall(function()
		local Room = CurrentRooms and CurrentRooms:FindFirstChild(tostring(LocalPlayer:GetAttribute("CurrentRoom")))
		if Room then OldAmbient = Room:GetAttribute("Ambient") end
	end)
	if OldAmbient ~= nil then
		Services.TweenService:Create(Services.Lighting, TweenInfo.new(0.2, Enum.EasingStyle.Exponential), { Ambient = OldAmbient }):Play()
	end

	for _, Prompt in Objects.Prompts do
		if FakePrompts[Prompt] then
			pcall(function() FakePrompts[Prompt].Parent = Prompt.Parent end)
			pcall(function() Prompt:Destroy() end)
		end
	end

	if Character then
		Character:SetAttribute("CanJump",  OldJump)
		Character:SetAttribute("CanSlide", OldSlide)
	end

	-- ESPLibrary:Unload disposes its own tracked objects; walking the entire
	-- world here used to create thousands of unnecessary cleanup coroutines.

	if Humanoid then
		if not AutoPlaySpeedRestored then Humanoid.WalkSpeed = Functions.GetCurrentSpeed() end
		Humanoid.JumpPower  = 5
	end

	if Collision and CollisionPart and CollisionPartClone and RootPart then
		local BaseY = 0.18
		Collision.Position          = RootPart.Position + Vector3.new(0, BaseY, 0)
		CollisionPart.Position      = RootPart.Position + Vector3.new(0, BaseY, 0)
		CollisionPartClone.Position = RootPart.Position + Vector3.new(0, BaseY, 0)
	end

	if Collision and RootPart and Collision:FindFirstChild("CollisionCrouch") then
		Collision.CollisionCrouch.Position = RootPart.Position + Vector3.new(0, -0.982, 0)
	end

	if CollisionClone then CollisionClone:Destroy() end
	if CollisionPartClone then CollisionPartClone:Destroy() end
	Session.ESPLibrary:Unload()

	if Main_Game then
		Main_Game.fovtarget   = 70
		Main_Game.spring.Speed = 8
		Main_Game.tooloffset   = Vector3.zero
	end

	if Globals.OriginalGetMoveVector then 
		local Controls = require(LocalPlayer.PlayerScripts.PlayerModule):GetControls()
		Controls.GetMoveVector = Globals.OriginalGetMoveVector
	end

	if Globals.FlyBody then
		Globals.FlyBody.Velocity = Vector3.zero
		Globals.FlyBody.Parent = nil
	end
	pcall(function()
		for _, P in pairs(WaterParts) do
			if P then P:Destroy() end
		end
	end)
	ForgetRunning = false

	if type(Abysall.AddonDisablers) == "table" then
		for _, D in ipairs(Abysall.AddonDisablers) do
			pcall(function() if D.Fn then D.Fn() end end)
		end
		Abysall.AddonDisablers = nil
	end
	pcall(function() getgenv().abysall = nil end)
	pcall(function() getgenv().mspaint = nil end)
	end) -- kalan temizlik bitti

	pcall(function() if Session.ESPLibrary then Session.ESPLibrary:Unload() end end)
	if Container then Container:Destroy() end
	for _, Array in pairs(Objects) do table.clear(Array) end
	for _, Map in ipairs({ Connections, ESPConnections, RoomESPOptions, ESPBlacklist, RoomNodeOwners,
		PartProperties, FakePrompts, DroneWalkedIntoParents, WaterParts, ForgetProcessing, ForgetNotified,
		DupeDoorWatchers, LiveEntitiesSeen, PromptCooldown, Globals.QueuedSet, Globals.Stuck,
		Globals.HonchoBoxes, Globals.FogInstances, Globals.FogConnections, Globals.DroneStampedeState.CachedClockLabels,
		Globals.DroneStampedeState.CachedTimeValues, Globals.DroneStampedeState.CachedArchivesClocks }) do
		table.clear(Map)
	end
	if getgenv().Abysall == Session then getgenv().Abysall = nil end
end)

while not Unloaded and not Globals.MainUI do task.wait() end
if Unloaded or getgenv().Abysall ~= Session then return end
-- Mount after unload registration and before profile loading. A missing optional
-- display must not prevent the rest of the menu from opening.
do
	local Ok, Tracker = pcall(function()
		local Source = Session.FetchModules({
			RunTracker = "https://raw.githubusercontent.com/arda201415/Abysall/refs/heads/main/Games/Doors/RunTracker.luau",
		}, "Preparing run tracker", 0.9, 0.9).RunTracker
		local CreateTracker = Session.RunModule(Source, "Doors/RunTracker")
		return CreateTracker({
			Library = Library, Tab = Window:AddTab("Run", "timer"), Container = Container,
			Player = LocalPlayer, Floor = Floor, RoomResources = RoomResources,
			Frame = Services.RunService.RenderStepped,
			ReadMemory = function() return Services.Stats:GetTotalMemoryUsageMb() end,
			IsCurrent = function() return not Unloaded and Abysall == Session end,
		})
	end)
	if Unloaded or Abysall ~= Session then
		if Ok then Tracker:Disconnect() end
		return
	end
	if Ok then Connections.RunTracker = Tracker
	else warn("[Abysall] Run tracker unavailable: " .. tostring(Tracker)) end
end
Abysall.Interface.ApplySettingsTab(Window)
Abysall.Interface.ApplyAddons(Window, "doors/doors")
Functions.Notify({ Title = "Successfully loaded in " .. math.floor((tick() - LoadStart) * 1000) / 1000 .. " seconds." , Body = "Press '" .. tostring(Options.MenuKeybind.Value) .. "' to toggle the UI."})

-- Algilama/ESP sagligi: kuyruk birikiyorsa veya islenen obje hata veriyorsa F9'a yaz
	task.spawn(function()
		local LastReported = 0
		while not Unloaded and task.wait(3) do
			local Pending = Globals.QueueCount or 0
			local InFlight = Globals.QueueInFlight or 0
			local Added = Globals.QueueAdded or 0
			local Finished = Globals.QueueFinished or 0
			local Errs = Globals.HandleErrors or 0
			local Stuck = Globals.StuckCount or 0
			if (Pending > 40 or Errs > LastReported or Stuck > 0) and tick() - LastReported > 5 then
				LastReported = tick()
				local Samples = {}
				local Last = Globals.QueueHead + Pending - 1
				for I = Globals.QueueHead, math.min(Globals.QueueHead + 9, Last) do
					local Entry = Globals.ObjectQueue[I]
					if Entry ~= nil then
						local Ok, Label = pcall(function()
							return Entry.ClassName .. ":" .. Entry.Name
						end)
						if Ok and #Samples < 5 then
							table.insert(Samples, Label)
						end
					end
				end
				warn("[Abysall] kuyruk bekleyen=" .. Pending .. " isleniyor=" .. InFlight
					.. " eklenen=" .. Added .. " biten=" .. Finished .. " takilan=" .. Stuck
					.. " islenen_hata=" .. Errs .. " takilan_son=" .. tostring(Globals.StuckLast)
					.. " son_hata=" .. tostring(Globals.HandleErrorLast)
					.. " ornek=" .. table.concat(Samples, ","))
			end
		end
	end)
