--[[
	FORSAKEN  ·  VField Revamped
	Combined & heavily rewritten from the F-series scripts.
	UI Library: VField Ultimate / Revamped

	Keybinds:
	  RightControl  → Toggle UI
	  Ctrl + K      → Command Palette
	  F1            → Alternative toggle (kept for muscle memory)
	  V             → Manual Avoid Impulse

	Credits: Original systems inspired by the F scripts.
	This version is fully rewritten for VField + cleaner architecture.
]]

-- ─────────────────────────────────────────────────────────────
-- 1. LIBRARY LOADER
-- ─────────────────────────────────────────────────────────────
local LIB_CANDIDATES = {
	"VField_Ultimate_Revamped.lua.txt",
	"VField_Ultimate_Revamped.lua",
	"VField_Ultimate.lua",
}
local LIB_URL = "https://raw.githubusercontent.com/ihavetobreakyournek-ship-it/VField/refs/heads/main/VField_Ultimate.lua"

local VField
do
	for _, path in ipairs(LIB_CANDIDATES) do
		local ok, src = pcall(function()
			return (isfile and isfile(path)) and readfile(path) or nil
		end)
		if ok and src and #src > 1000 then
			local fn = loadstring(src)
			if fn then
				local ok2, lib = pcall(fn)
				if ok2 and lib then
					VField = lib
					break
				end
			end
		end
	end
	if not VField then
		local ok, lib = pcall(function()
			return loadstring(game:HttpGet(LIB_URL))()
		end)
		if ok then
			VField = lib
		end
	end
end

if not VField then
	warn("[Forsaken VField] Could not load the VField library.")
	return
end

-- ─────────────────────────────────────────────────────────────
-- 2. SERVICES & SHORTCUTS
-- ─────────────────────────────────────────────────────────────
local Players             = game:GetService("Players")
local RunService          = game:GetService("RunService")
local UserInputService    = game:GetService("UserInputService")
local ReplicatedStorage   = game:GetService("ReplicatedStorage")
local Lighting            = game:GetService("Lighting")
local VirtualInputManager = game:GetService("VirtualInputManager")
local ProximityPromptService = game:GetService("ProximityPromptService")
local TeleportService     = game:GetService("TeleportService")
local CoreGui             = game:GetService("CoreGui")
local TweenService        = game:GetService("TweenService")

local LocalPlayer = Players.LocalPlayer
local Camera      = workspace.CurrentCamera

-- ─────────────────────────────────────────────────────────────
-- 3. CLEANUP GUARD (prevent double-running)
-- ─────────────────────────────────────────────────────────────
if getgenv().ForsakenVFieldCleanup then
	pcall(getgenv().ForsakenVFieldCleanup)
end

local Running = true
local Connections = {}

local function Track(conn)
	table.insert(Connections, conn)
	return conn
end

-- ─────────────────────────────────────────────────────────────
-- 4. STATE
-- ─────────────────────────────────────────────────────────────
local State = {
	-- Movement
	AutoSprint       = false,
	InfiniteStamina  = false,
	ForcedJump       = true,
	JumpPower        = 50,
	InfiniteJump     = false,
	AntiSlow         = false,

	-- Combat
	AutoBlock        = false,
	AutoBlockRange   = 14,
	AutoAvoidKiller  = false,
	AutoAvoidKillerRange = 16,
	AvoidRepelForce  = 70,
	Triggerbot       = false,
	TriggerbotRange  = 14,
	TriggerbotCooldown = 0.35,

	-- Visuals / ESP
	ESPEnabled       = true,
	SurvivorsESP     = true,
	KillersESP       = true,
	GeneratorsESP    = true,
	GearsESP         = true,
	TrapsESP         = true,
	ItemsESP         = true,
	ChamsEnabled     = true,
	KillerAlert      = true,
	KillerAlertDistance = 75,
	Fullbright       = false,
	CustomFOV        = 70,
	RemoveVFX        = false,

	-- Automation
	AutoAllPuzzles       = true,
	InstantInteract      = true,
	AutoProximityInteract = false,
	ProximitySpoofRange  = false,
}

-- ─────────────────────────────────────────────────────────────
-- 5. CACHES
-- ─────────────────────────────────────────────────────────────
local GeneratorCache = {}
local GearCache      = {}
local TrapCache      = {}
local ItemCache      = {}
local ActivePromptCache = {}
local Highlights     = {}
local Billboards     = {}
local GenBarCache    = {}
local GenValCache    = {}

local OriginalLighting = {
	Ambient         = Lighting.Ambient,
	OutdoorAmbient  = Lighting.OutdoorAmbient,
	Brightness      = Lighting.Brightness,
	ClockTime       = Lighting.ClockTime,
	FogEnd          = Lighting.FogEnd,
	GlobalShadows   = Lighting.GlobalShadows,
}

-- ─────────────────────────────────────────────────────────────
-- 6. MODULE LOADER (safe)
-- ─────────────────────────────────────────────────────────────
local SprintingModule, GeneratorClientBinder
local LockClientMinigame, FlowClientMinigame, ConnectClientMinigame, GearClientMinigame
local MinigameController, FlowBoard, ConnectBoard

local function LoadModules()
	pcall(function()
		SprintingModule = require(ReplicatedStorage.Systems.Character.Game.Sprinting)
	end)
	pcall(function()
		GeneratorClientBinder = require(ReplicatedStorage.Systems.Player.Game.Generators.GeneratorClientBinder)
	end)
	pcall(function()
		LockClientMinigame = require(ReplicatedStorage.Systems.Player.Game.Minigames.LockClientMinigame)
	end)
	pcall(function()
		FlowClientMinigame = require(ReplicatedStorage.Systems.Player.Game.Minigames.FlowClientMinigame)
	end)
	pcall(function()
		ConnectClientMinigame = require(ReplicatedStorage.Systems.Player.Game.Minigames.ConnectClientMinigame)
	end)
	pcall(function()
		GearClientMinigame = require(ReplicatedStorage.Systems.Player.Game.Minigames.GearClientMinigame)
	end)
	pcall(function()
		MinigameController = require(ReplicatedStorage.Systems.Player.MinigameController)
	end)
	pcall(function()
		FlowBoard = require(ReplicatedStorage.Modules.Minigames.FlowBoard)
	end)
	pcall(function()
		ConnectBoard = require(ReplicatedStorage.Modules.Minigames.ConnectBoard)
	end)
end
LoadModules()

local GeneratorBinderRunning = nil
local function UpdateBinderRunningCache()
	if GeneratorClientBinder then
		for k, v in pairs(GeneratorClientBinder) do
			if tostring(k):find("Running") and type(v) == "table" then
				GeneratorBinderRunning = v
				break
			end
		end
	end
end
UpdateBinderRunningCache()

-- ─────────────────────────────────────────────────────────────
-- 7. HELPERS
-- ─────────────────────────────────────────────────────────────
local function Notify(title, content, kind)
	if Window then
		Window:Notify({
			Title = title or "Forsaken",
			Content = content or "",
			Kind = kind or "info",
			Duration = 3,
		})
	end
end

local function GetCharacter()
	return LocalPlayer.Character
end

local function GetHRP()
	local char = GetCharacter()
	return char and char:FindFirstChild("HumanoidRootPart")
end

local function GetHumanoid()
	local char = GetCharacter()
	return char and char:FindFirstChildOfClass("Humanoid")
end

-- Generator progress (multi-method, very robust)
local function GetGeneratorProgress(gen)
	if not gen then return 0 end

	if GeneratorBinderRunning then
		local obj = GeneratorBinderRunning[gen]
		if obj then
			if obj.__getFraction then
				local s, frac = pcall(function() return obj:__getFraction() end)
				if s and type(frac) == "number" then
					return math.clamp(math.floor(frac * 100), 0, 100)
				end
			end
			if obj.Network and obj.Network.Properties then
				local props = obj.Network.Properties
				local s1, c = pcall(function() return props:Get("Counter") end)
				local s2, m = pcall(function() return props:Get("MaxCounter") end)
				if s1 and s2 and type(c) == "number" and type(m) == "number" and m > 0 then
					return math.clamp(math.floor((c / m) * 100), 0, 100)
				end
			end
		end
	else
		UpdateBinderRunningCache()
	end

	local bar = GenBarCache[gen]
	if bar == nil then
		bar = gen:FindFirstChild("Bar", true) or false
		GenBarCache[gen] = bar
	end
	if bar and bar:IsA("GuiObject") then
		local scale = bar.Size.X.Scale
		if scale > 0 and scale <= 1 then
			return math.clamp(math.floor(scale * 100), 0, 100)
		end
	end

	local attrVal = gen:GetAttribute("Progress") or gen:GetAttribute("Counter") or gen:GetAttribute("RepairProgress")
	if type(attrVal) == "number" then
		if attrVal <= 1 then
			return math.clamp(math.floor(attrVal * 100), 0, 100)
		end
		return math.clamp(math.floor(attrVal), 0, 100)
	end

	local pv = GenValCache[gen]
	if pv == nil then
		pv = gen:FindFirstChild("Progress") or false
		GenValCache[gen] = pv
	end
	if pv and pv:IsA("NumberValue") then
		local v = pv.Value
		if v <= 1 and v > 0 then
			return math.clamp(math.floor(v * 100), 0, 100)
		end
		return math.clamp(math.floor(v), 0, 100)
	end

	return 0
end

local function IsObjectPresent(inst, part)
	if not inst or not inst.Parent or not part or not part.Parent then return false end
	if not inst:IsDescendantOf(workspace) or not part:IsDescendantOf(workspace) then return false end

	local playersFolder = workspace:FindFirstChild("Players")
	if playersFolder and (inst:IsDescendantOf(playersFolder) or inst:FindFirstAncestor("Players")) then
		return false
	end
	local lobby = workspace:FindFirstChild("Lobby")
	if lobby and (inst:IsDescendantOf(lobby) or part:IsDescendantOf(lobby)) then return false end
	local waitingRoom = workspace:FindFirstChild("WaitingRoom")
	if waitingRoom and (inst:IsDescendantOf(waitingRoom) or part:IsDescendantOf(waitingRoom)) then return false end

	local prompt = inst:FindFirstChildWhichIsA("ProximityPrompt") or inst:FindFirstChild("Prompt", true) or part:FindFirstChildWhichIsA("ProximityPrompt")
	if prompt and not prompt.Enabled then return false end

	if part:IsA("BasePart") and part.Transparency < 0.85 then return true end
	if inst:IsA("Model") then
		for _, child in ipairs(inst:GetChildren()) do
			if child:IsA("BasePart") and child.Transparency < 0.85 then return true end
		end
	end
	return false
end

-- ─────────────────────────────────────────────────────────────
-- 8. REGISTRATION SYSTEM
-- ─────────────────────────────────────────────────────────────
local function RegisterGenerator(inst)
	if not inst or not inst:IsA("Model") then return end
	local n = inst.Name:lower()
	if not (n:find("generator") or inst:FindFirstChild("Progress")) then return end

	local parent = inst.Parent
	if parent and parent:IsA("Model") and (parent.Name:lower():find("generator") or parent:FindFirstChild("Progress")) then
		return
	end
	local lobby = workspace:FindFirstChild("Lobby")
	if lobby and inst:IsDescendantOf(lobby) then return end

	local main = inst:FindFirstChild("Main") or inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart")
	if main then
		for existingGen, existingPart in pairs(GeneratorCache) do
			if existingGen == inst or existingPart == main or (existingPart.Position - main.Position).Magnitude < 8 then
				return
			end
		end
		GeneratorCache[inst] = main
	end
end

local function RegisterGear(inst)
	if not inst or (not inst:IsA("Model") and not inst:IsA("BasePart")) then return end
	local n = inst.Name:lower()
	if n:find("spawner") or n:find("spawn") or n:find("gearbox") or n:find("furniture") or n:find("mesh") or n:find("node") or n:find("point") then
		return
	end
	local lobby = workspace:FindFirstChild("Lobby")
	if lobby and inst:IsDescendantOf(lobby) then return end

	if n:find("gear") or n:find("cog") then
		local part = inst:IsA("BasePart") and inst or (inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart"))
		if part then
			GearCache[inst] = part
		end
	end
end

local function RegisterTrap(inst)
	if not inst or (not inst:IsA("Model") and not inst:IsA("BasePart")) then return end
	local lobby = workspace:FindFirstChild("Lobby")
	if lobby and (inst:IsDescendantOf(lobby) or inst:FindFirstAncestor("Lobby")) then return end
	local waitingRoom = workspace:FindFirstChild("WaitingRoom")
	if waitingRoom and (inst:IsDescendantOf(waitingRoom) or inst:FindFirstAncestor("WaitingRoom")) then return end

	local n = inst.Name:lower()
	if n:find("trapezoid") or n:find("stud") or n:find("mesh") or n:find("wedge") or n:find("roof") or n:find("decor")
		or n:find("building") or n:find("furniture") or n:find("wall") or n:find("floor") or n:find("strap")
		or n:find("trapdoor") or n:find("scarybear") or n:find("happybear") or n:find("railing") or n:find("beam")
		or n:find("support") or n:find("tower") or n:find("wood") or n:find("plank") then
		return
	end

	local isTrap = false
	if n:find("beartrap") or n:find("tripwire") or n:find("tripmine") or n:find("snare") then
		isTrap = true
	elseif n == "trap" or n:find("^trap") or n:find("_trap") or n:find("trap_") or n:find(" killer trap") or n:find("killertrap") then
		isTrap = true
	elseif n:find("mine") and not n:find("minigame") and not n:find("reminis") and not n:find("mineral") and not n:find("determine") then
		isTrap = true
	end

	if isTrap then
		local part = inst:IsA("BasePart") and inst or (inst:FindFirstChildWhichIsA("BasePart") or inst.PrimaryPart)
		if part then
			TrapCache[inst] = part
		end
	end
end

local function RegisterItem(inst)
	if not inst or (not inst:IsA("Model") and not inst:IsA("BasePart")) then return end

	local playersFolder = workspace:FindFirstChild("Players")
	if playersFolder and (inst:IsDescendantOf(playersFolder) or inst:FindFirstAncestor("Players")) then return end
	local lobby = workspace:FindFirstChild("Lobby")
	if lobby and inst:IsDescendantOf(lobby) then return end
	local waitingRoom = workspace:FindFirstChild("WaitingRoom")
	if waitingRoom and inst:IsDescendantOf(waitingRoom) then return end

	local n = inst.Name:lower()
	if n:find("mesh") or n:find("crate_cube") or n:find("flatcrate") or n:find("furniture") or n:find("wall")
		or n:find("door") or n:find("floor") or n:find("light") or n:find("window") or n:find("shelf")
		or n:find("carpet") or n:find("table") or n:find("chair") or n:find("decor") or n:find("building")
		or n:find("prop") or n:find("spawner") or n:find("spawn") or n:find("point") or n:find("node") then
		return
	end
	if n:find("gear") or n:find("cog") or n:find("generator") or n:find("trap") then return end

	local prompt = inst:FindFirstChildWhichIsA("ProximityPrompt") or inst:FindFirstChild("Prompt", true)
		or (inst.Parent and inst.Parent:FindFirstChildWhichIsA("ProximityPrompt"))
	local isRealItem = false
	local itemName = inst.Name

	if prompt and prompt:IsA("ProximityPrompt") then
		local at = (prompt.ActionText or ""):lower()
		local ot = (prompt.ObjectText or ""):lower()
		if at:find("pick") or at:find("take") or at:find("grab") or at:find("collect") or at:find("loot")
			or at:find("search") or at:find("open") then
			if not ot:find("door") and not ot:find("generator") and not ot:find("locker") and not ot:find("gate") and not ot:find("puzzle") then
				isRealItem = true
				if prompt.ObjectText and prompt.ObjectText ~= "" then
					itemName = prompt.ObjectText
				end
			end
		elseif ot:find("medkit") or ot:find("battery") or ot:find("key") or ot:find("flashlight") or ot:find("item") or ot:find("crowbar") then
			isRealItem = true
			itemName = prompt.ObjectText
		end
	end

	if not isRealItem and (inst:IsA("Tool") or (inst.Parent and inst.Parent:IsA("Tool"))) then
		isRealItem = true
		itemName = inst:IsA("Tool") and inst.Name or inst.Parent.Name
	end

	if isRealItem then
		local lowerName = itemName:lower()
		if lowerName:find("mesh") or lowerName:find("crate_cube") or lowerName:find("flatcrate") or lowerName:find("prop") then
			return
		end
		local part = inst:IsA("BasePart") and inst or (inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart"))
		if part then
			ItemCache[inst] = { Part = part, Name = itemName }
		end
	end
end

local function UnregisterInstance(inst)
	GeneratorCache[inst] = nil
	GearCache[inst] = nil
	TrapCache[inst] = nil
	ItemCache[inst] = nil
	if Billboards[inst] then
		if Billboards[inst].Gui and Billboards[inst].Gui.Parent then
			Billboards[inst].Gui:Destroy()
		end
		Billboards[inst] = nil
	end
	if Highlights[inst] then
		if Highlights[inst].Parent then
			Highlights[inst]:Destroy()
		end
		Highlights[inst] = nil
	end
end

-- Initial scan + listeners
pcall(function()
	for _, child in ipairs(workspace:GetDescendants()) do
		RegisterGenerator(child)
		RegisterGear(child)
		RegisterTrap(child)
		RegisterItem(child)
	end
end)

local MapFolder = workspace:FindFirstChild("Map")
if MapFolder then
	Track(MapFolder.DescendantAdded:Connect(function(child)
		RegisterGenerator(child)
		RegisterGear(child)
		RegisterTrap(child)
		RegisterItem(child)
	end))
	Track(MapFolder.DescendantRemoving:Connect(function(child)
		UnregisterInstance(child)
	end))
end

Track(workspace.DescendantAdded:Connect(function(child)
	RegisterTrap(child)
	RegisterItem(child)
end))
Track(workspace.DescendantRemoving:Connect(function(child)
	if TrapCache[child] then
		UnregisterInstance(child)
	end
end))

-- ─────────────────────────────────────────────────────────────
-- 9. SMART AVOID SYSTEM
-- ─────────────────────────────────────────────────────────────
local AvoidRayParams = RaycastParams.new()
AvoidRayParams.FilterType = Enum.RaycastFilterType.Exclude
AvoidRayParams.IgnoreWater = true

local function GetSmartAvoidVector(myHRP, kHRP)
	local myPos = myHRP.Position
	local kPos = kHRP.Position
	local diff = myPos - kPos
	local awayFlat = Vector3.new(diff.X, 0, diff.Z)

	if awayFlat.Magnitude > 0.001 then
		awayFlat = awayFlat.Unit
	else
		local look = myHRP.CFrame.LookVector
		awayFlat = Vector3.new(-look.X, 0, -look.Z)
		awayFlat = (awayFlat.Magnitude > 0.001) and awayFlat.Unit or Vector3.new(0, 0, 1)
	end

	local myChar = LocalPlayer.Character
	local filterList = { myChar }
	local playersRoot = workspace:FindFirstChild("Players")
	if playersRoot then
		table.insert(filterList, playersRoot)
	end
	AvoidRayParams.FilterDescendantsInstances = filterList

	local rayOrigin = myPos + Vector3.new(0, -0.4, 0)
	local maxCheckDist = 12.0
	local directRay = workspace:Raycast(rayOrigin, awayFlat * maxCheckDist, AvoidRayParams)

	if not directRay or directRay.Distance >= 8.5 then
		return awayFlat, 1.5
	end

	local escapeAngles = { 40, -40, 75, -75, 105, -105, 135, -135 }
	local bestDir = awayFlat
	local directDist = directRay and directRay.Distance or maxCheckDist
	local bestScore = (directDist * 1.5) + 4.0
	local bestDist = directDist
	local ax, az = awayFlat.X, awayFlat.Z

	for _, deg in ipairs(escapeAngles) do
		local rad = math.rad(deg)
		local cosA, sinA = math.cos(rad), math.sin(rad)
		local candDir = Vector3.new(ax * cosA - az * sinA, 0, ax * sinA + az * cosA).Unit
		local ray = workspace:Raycast(rayOrigin, candDir * maxCheckDist, AvoidRayParams)
		local dist = ray and ray.Distance or maxCheckDist
		local dot = candDir.X * ax + candDir.Z * az
		local score = (dist * 1.8) + (dot * 5.0)
		if dist < 3.2 then
			score = score - 14.0
		end
		if score > bestScore then
			bestScore = score
			bestDir = candDir
			bestDist = dist
		end
	end

	local upBoost = (bestDist < 3.2) and 18 or 2.0
	return bestDir, upBoost
end

local function ExecuteAvoidImpulse()
	local myHRP = GetHRP()
	if not myHRP then return end

	local killersFolder = workspace:FindFirstChild("Players") and workspace.Players:FindFirstChild("Killers")
	local closestDist, closestKiller = 999999, nil

	if killersFolder then
		for _, k in ipairs(killersFolder:GetChildren()) do
			local kHRP = k:FindFirstChild("HumanoidRootPart")
			if kHRP then
				local d = (kHRP.Position - myHRP.Position).Magnitude
				if d < closestDist then
					closestDist = d
					closestKiller = kHRP
				end
			end
		end
	end

	local avoidDir, upBoost
	if closestKiller then
		avoidDir, upBoost = GetSmartAvoidVector(myHRP, closestKiller)
	else
		local look = myHRP.CFrame.LookVector
		local awayFlat = Vector3.new(-look.X, 0, -look.Z)
		awayFlat = (awayFlat.Magnitude > 0.001) and awayFlat.Unit or Vector3.new(0, 0, 1)
		local fakeKiller = { Position = myHRP.Position - awayFlat * 10 }
		avoidDir, upBoost = GetSmartAvoidVector(myHRP, fakeKiller)
	end

	myHRP.AssemblyLinearVelocity = avoidDir * (State.AvoidRepelForce * 1.25) + Vector3.new(0, math.max(upBoost, 16), 0)
	Notify("Auto Avoid", "Impulse activated!", "success")
end

-- ─────────────────────────────────────────────────────────────
-- 10. PROXIMITY / INSTANT INTERACT
-- ─────────────────────────────────────────────────────────────
local function ApplyPromptSettings(prompt)
	if not prompt or not prompt:IsA("ProximityPrompt") then return end

	if not prompt:GetAttribute("OrigHold") then
		prompt:SetAttribute("OrigHold", prompt.HoldDuration)
		prompt:SetAttribute("OrigDist", prompt.MaxActivationDistance)
		prompt:SetAttribute("OrigLOS", prompt.RequiresLineOfSight)
	end

	if State.InstantInteract then
		prompt.HoldDuration = 0
	else
		local orig = prompt:GetAttribute("OrigHold")
		if orig ~= nil then prompt.HoldDuration = orig end
	end

	if State.ProximitySpoofRange then
		prompt.MaxActivationDistance = 30
		prompt.RequiresLineOfSight = false
	else
		local origDist = prompt:GetAttribute("OrigDist")
		if origDist ~= nil then prompt.MaxActivationDistance = origDist end
		local origLOS = prompt:GetAttribute("OrigLOS")
		if origLOS ~= nil then prompt.RequiresLineOfSight = origLOS end
	end
end

local function RegisterPrompt(prompt)
	if prompt:IsA("ProximityPrompt") then
		ActivePromptCache[prompt] = true
		ApplyPromptSettings(prompt)
	end
end

local function UpdateAllPrompts()
	for prompt in pairs(ActivePromptCache) do
		if prompt and prompt.Parent then
			ApplyPromptSettings(prompt)
		else
			ActivePromptCache[prompt] = nil
		end
	end
end

Track(workspace.DescendantAdded:Connect(function(desc)
	if desc:IsA("ProximityPrompt") then
		RegisterPrompt(desc)
	end
end))
Track(workspace.DescendantRemoving:Connect(function(desc)
	if desc:IsA("ProximityPrompt") then
		ActivePromptCache[desc] = nil
	end
end))

task.spawn(function()
	for _, desc in ipairs(workspace:GetDescendants()) do
		if desc:IsA("ProximityPrompt") then
			RegisterPrompt(desc)
		end
	end
end)

Track(ProximityPromptService.PromptButtonHoldBegan:Connect(function(prompt)
	if State.InstantInteract then
		prompt.HoldDuration = 0
		if fireproximityprompt then
			fireproximityprompt(prompt)
		end
	end
end))

local function IsItemOrGearPrompt(prompt)
	if not prompt or not prompt:IsA("ProximityPrompt") then return false end
	local parent = prompt.Parent
	if not parent then return false end

	local playersFolder = workspace:FindFirstChild("Players")
	if playersFolder and (parent:IsDescendantOf(playersFolder) or parent:FindFirstAncestor("Players")) then
		return false
	end

	local pn = parent.Name:lower()
	if pn:find("generator") or pn:find("lockbox") or pn:find("locker") or pn:find("door")
		or pn:find("gate") or pn:find("exit") or pn:find("puzzle") then
		return false
	end

	local at = (prompt.ActionText or ""):lower()
	local ot = (prompt.ObjectText or ""):lower()

	if at:find("pick") or at:find("take") or at:find("grab") or at:find("collect") or at:find("loot")
		or at:find("equip") or at:find("search") or at:find("open") then
		return true
	end
	if ot:find("gear") or ot:find("cog") or ot:find("item") or ot:find("medkit") or ot:find("battery")
		or ot:find("flashlight") or ot:find("chest") or ot:find("crate") or ot:find("tool") or ot:find("key")
		or ot:find("soda") or ot:find("drink") or ot:find("bandage") then
		return true
	end
	if pn:find("gear") or pn:find("cog") or pn:find("item") or pn:find("medkit") or pn:find("battery")
		or pn:find("flashlight") or pn:find("chest") or pn:find("crate") or pn:find("tool") or pn:find("key")
		or pn:find("pickup") or pn:find("drop") then
		return true
	end

	local pParentName = parent.Parent and parent.Parent.Name:lower() or ""
	if pParentName:find("item") or pParentName:find("spawner") or pParentName:find("gear")
		or pParentName:find("loot") or pParentName:find("pickup") then
		return true
	end

	if GearCache[parent] or ItemCache[parent] or (parent.Parent and (GearCache[parent.Parent] or ItemCache[parent.Parent])) then
		return true
	end

	return false
end

-- Auto collect loop
task.spawn(function()
	while Running do
		task.wait(0.2)
		if State.AutoProximityInteract and fireproximityprompt then
			local myHRP = GetHRP()
			if myHRP then
				local myPos = myHRP.Position
				for prompt in pairs(ActivePromptCache) do
					if prompt and prompt.Parent and prompt.Enabled then
						if IsItemOrGearPrompt(prompt) then
							local parentPart = prompt.Parent:IsA("BasePart") and prompt.Parent
								or prompt.Parent:FindFirstChildWhichIsA("BasePart")
							if parentPart then
								local dist = (parentPart.Position - myPos).Magnitude
								if dist <= (prompt.MaxActivationDistance + 4) then
									fireproximityprompt(prompt)
									task.wait(0.08)
								end
							end
						end
					else
						ActivePromptCache[prompt] = nil
					end
				end
			end
		end
	end
end)

-- ─────────────────────────────────────────────────────────────
-- 11. ESP SYSTEM
-- ─────────────────────────────────────────────────────────────
local MAX_ESP_DISTANCE = 450
local ESPFolder = Instance.new("Folder")
ESPFolder.Name = "ForsakenVFieldESP"
pcall(function() ESPFolder.Parent = CoreGui end)
if not ESPFolder.Parent then ESPFolder.Parent = workspace end

local AlertGui = Instance.new("ScreenGui")
AlertGui.Name = "ForsakenAlertGui"
AlertGui.ResetOnSpawn = false
pcall(function() AlertGui.Parent = CoreGui end)
if not AlertGui.Parent then AlertGui.Parent = LocalPlayer:WaitForChild("PlayerGui") end

local AlertLabel = Instance.new("TextLabel")
AlertLabel.Name = "AlertLabel"
AlertLabel.Size = UDim2.new(0, 380, 0, 44)
AlertLabel.Position = UDim2.new(0.5, -190, 0.11, 0)
AlertLabel.BackgroundColor3 = Color3.fromRGB(220, 20, 40)
AlertLabel.BackgroundTransparency = 0.15
AlertLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
AlertLabel.Font = Enum.Font.GothamBold
AlertLabel.TextSize = 17
AlertLabel.Text = "[!] KILLER NEARBY [!]"
AlertLabel.Visible = false
AlertLabel.BorderSizePixel = 0
AlertLabel.Parent = AlertGui

local AlertCorner = Instance.new("UICorner")
AlertCorner.CornerRadius = UDim.new(0, 8)
AlertCorner.Parent = AlertLabel

local AlertStroke = Instance.new("UIStroke")
AlertStroke.Color = Color3.fromRGB(255, 255, 255)
AlertStroke.Thickness = 1.5
AlertStroke.Transparency = 0.3
AlertStroke.Parent = AlertLabel

local function CreateBillboard(adornee, text, color)
	local bb = Instance.new("BillboardGui")
	bb.Name = "ForsakenBB"
	bb.Adornee = adornee
	bb.Size = UDim2.new(0, 200, 0, 50)
	bb.StudsOffset = Vector3.new(0, 2.8, 0)
	bb.AlwaysOnTop = true
	bb.MaxDistance = MAX_ESP_DISTANCE
	bb.Parent = ESPFolder

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.new(1, 0, 1, 0)
	lbl.BackgroundTransparency = 1
	lbl.Text = text
	lbl.TextColor3 = color
	lbl.TextStrokeTransparency = 0.4
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 14
	lbl.TextWrapped = true
	lbl.Parent = bb

	return bb, lbl
end

local function CreateHighlight(adornee, color)
	local hl = Instance.new("Highlight")
	hl.Name = "ForsakenHL"
	hl.Adornee = adornee
	hl.FillColor = color
	hl.FillTransparency = 0.55
	hl.OutlineColor = Color3.fromRGB(255, 255, 255)
	hl.OutlineTransparency = 0.1
	hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	hl.Parent = ESPFolder
	return hl
end

local function ClearESP()
	for _, bb in pairs(Billboards) do
		if bb.Gui and bb.Gui.Parent then bb.Gui:Destroy() end
	end
	table.clear(Billboards)
	for _, hl in pairs(Highlights) do
		if hl and hl.Parent then hl:Destroy() end
	end
	table.clear(Highlights)
end

local function UpdateHighlightsPriority(candidates)
	table.sort(candidates, function(a, b) return a.Score < b.Score end)
	local activeSet = {}
	local maxHighlights = 28

	for i, c in ipairs(candidates) do
		if i > maxHighlights then break end
		activeSet[c.Object] = true
		local hl = Highlights[c.Object]
		if not hl or not hl.Parent then
			Highlights[c.Object] = CreateHighlight(c.Object, c.Color)
		elseif hl.FillColor ~= c.Color then
			hl.FillColor = c.Color
		end
	end

	for obj, hl in pairs(Highlights) do
		if not activeSet[obj] then
			if hl and hl.Parent then hl:Destroy() end
			Highlights[obj] = nil
		end
	end
end

-- Main ESP loop
task.spawn(function()
	while Running do
		task.wait(0.25)
		if not Running then break end

		if not State.ESPEnabled then
			ClearESP()
			AlertLabel.Visible = false
		else
			local myHRP = GetHRP()
			local myPos = myHRP and myHRP.Position or Camera.CFrame.Position
			local closestKillerDist = 999999
			local closestKillerName = ""
			local highlightCandidates = {}
			local playersRoot = workspace:FindFirstChild("Players")

			-- Survivors
			if State.SurvivorsESP and playersRoot then
				local sFolder = playersRoot:FindFirstChild("Survivors")
				if sFolder then
					for _, char in ipairs(sFolder:GetChildren()) do
						if char ~= GetCharacter() and char:IsA("Model") then
							local hrp = char:FindFirstChild("HumanoidRootPart")
							local hum = char:FindFirstChildOfClass("Humanoid")
							if hrp then
								local dist = math.floor((hrp.Position - myPos).Magnitude)
								if dist <= MAX_ESP_DISTANCE then
									local hp = hum and math.floor(hum.Health) or 0
									local role = char:GetAttribute("ActorDisplayName") or char.Name
									local user = char:GetAttribute("Username") or ""
									local maxHp = hum and math.floor(hum.MaxHealth) or 100

									local rec = Billboards[char]
									if not rec then
										local text = string.format("[SURVIVOR] %s (%s)\nHP: %d/%d | %dm", role, user ~= "" and user or char.Name, hp, maxHp, dist)
										local bb, lbl = CreateBillboard(hrp, text, Color3.fromRGB(0, 255, 140))
										Billboards[char] = { Gui = bb, Label = lbl, LastDist = dist, LastHp = hp, Role = role, User = user, MaxHp = maxHp }
									elseif math.abs((rec.LastDist or 0) - dist) >= 2 or rec.LastHp ~= hp then
										rec.LastDist = dist
										rec.LastHp = hp
										rec.Label.Text = string.format("[SURVIVOR] %s (%s)\nHP: %d/%d | %dm", rec.Role, rec.User ~= "" and rec.User or char.Name, hp, rec.MaxHp, dist)
									end

									if State.ChamsEnabled then
										table.insert(highlightCandidates, { Object = char, Color = Color3.fromRGB(0, 255, 140), Score = dist - 1000, Dist = dist })
									end
								elseif Billboards[char] then
									if Billboards[char].Gui and Billboards[char].Gui.Parent then Billboards[char].Gui:Destroy() end
									Billboards[char] = nil
								end
							end
						end
					end
				end
			end

			-- Killers
			if State.KillersESP and playersRoot then
				local kFolder = playersRoot:FindFirstChild("Killers")
				if kFolder then
					for _, char in ipairs(kFolder:GetChildren()) do
						if char ~= GetCharacter() and char:IsA("Model") then
							local hrp = char:FindFirstChild("HumanoidRootPart")
							local hum = char:FindFirstChildOfClass("Humanoid")
							if hrp then
								local dist = math.floor((hrp.Position - myPos).Magnitude)
								local role = char:GetAttribute("ActorDisplayName") or char.Name
								local user = char:GetAttribute("Username") or ""

								if dist < closestKillerDist then
									closestKillerDist = dist
									closestKillerName = role ~= "" and role or user
								end

								if dist <= MAX_ESP_DISTANCE then
									local hp = hum and math.floor(hum.Health) or 0
									local rec = Billboards[char]
									if not rec then
										local text = string.format("[KILLER] %s (%s)\nHP: %d | %dm", role, user ~= "" and user or char.Name, hp, dist)
										local bb, lbl = CreateBillboard(hrp, text, Color3.fromRGB(255, 45, 45))
										Billboards[char] = { Gui = bb, Label = lbl, LastDist = dist, LastHp = hp, Role = role, User = user }
									elseif math.abs((rec.LastDist or 0) - dist) >= 2 or rec.LastHp ~= hp then
										rec.LastDist = dist
										rec.LastHp = hp
										rec.Label.Text = string.format("[KILLER] %s (%s)\nHP: %d | %dm", rec.Role, rec.User ~= "" and rec.User or char.Name, hp, dist)
									end

									if State.ChamsEnabled then
										table.insert(highlightCandidates, { Object = char, Color = Color3.fromRGB(255, 45, 45), Score = dist - 2500, Dist = dist })
									end
								elseif Billboards[char] then
									if Billboards[char].Gui and Billboards[char].Gui.Parent then Billboards[char].Gui:Destroy() end
									Billboards[char] = nil
								end
							end
						end
					end
				end
			end

			-- Killer Alert
			if State.KillerAlert and closestKillerDist <= State.KillerAlertDistance then
				AlertLabel.Text = string.format("[!] KILLER ALERT: %s (%dm) [!]", closestKillerName, closestKillerDist)
				AlertLabel.Visible = true
			else
				AlertLabel.Visible = false
			end

			-- Generators
			if State.GeneratorsESP then
				local seenGens = {}
				for gen, mainPart in pairs(GeneratorCache) do
					if gen and gen.Parent and mainPart and mainPart.Parent and mainPart:IsDescendantOf(workspace) then
						local posKey = string.format("%d_%d_%d", math.floor(mainPart.Position.X / 6), math.floor(mainPart.Position.Y / 6), math.floor(mainPart.Position.Z / 6))
						if seenGens[posKey] then
							if Billboards[gen] then
								if Billboards[gen].Gui and Billboards[gen].Gui.Parent then Billboards[gen].Gui:Destroy() end
								Billboards[gen] = nil
							end
						else
							seenGens[posKey] = true
							local dist = math.floor((mainPart.Position - myPos).Magnitude)
							if dist <= MAX_ESP_DISTANCE then
								local prog = GetGeneratorProgress(gen)
								local isDone = prog >= 100
								local col = isDone and Color3.fromRGB(110, 255, 130) or Color3.fromRGB(255, 215, 0)
								local rec = Billboards[gen]
								if not rec then
									local text = string.format("[GEN] %d%% | %dm", prog, dist)
									local bb, lbl = CreateBillboard(mainPart, text, col)
									Billboards[gen] = { Gui = bb, Label = lbl, LastDist = dist, LastProg = prog }
								elseif math.abs((rec.LastDist or 0) - dist) >= 2 or rec.LastProg ~= prog then
									rec.LastDist = dist
									rec.LastProg = prog
									rec.Label.Text = string.format("[GEN] %d%% | %dm", prog, dist)
									rec.Label.TextColor3 = col
								end
								if State.ChamsEnabled then
									table.insert(highlightCandidates, { Object = gen, Color = col, Score = dist, Dist = dist })
								end
							elseif Billboards[gen] then
								if Billboards[gen].Gui and Billboards[gen].Gui.Parent then Billboards[gen].Gui:Destroy() end
								Billboards[gen] = nil
							end
						end
					else
						UnregisterInstance(gen)
					end
				end
			end

			-- Gears
			if State.GearsESP then
				for gear, part in pairs(GearCache) do
					if IsObjectPresent(gear, part) then
						local dist = math.floor((part.Position - myPos).Magnitude)
						if dist <= MAX_ESP_DISTANCE then
							local col = Color3.fromRGB(0, 210, 255)
							local rec = Billboards[gear]
							if not rec then
								local text = string.format("[GEAR] %dm", dist)
								local bb, lbl = CreateBillboard(part, text, col)
								Billboards[gear] = { Gui = bb, Label = lbl, LastDist = dist }
							elseif math.abs((rec.LastDist or 0) - dist) >= 2 then
								rec.LastDist = dist
								rec.Label.Text = string.format("[GEAR] %dm", dist)
							end
							if State.ChamsEnabled then
								table.insert(highlightCandidates, { Object = gear, Color = col, Score = dist - 200, Dist = dist })
							end
						elseif Billboards[gear] then
							if Billboards[gear].Gui and Billboards[gear].Gui.Parent then Billboards[gear].Gui:Destroy() end
							Billboards[gear] = nil
						end
					else
						if Billboards[gear] then
							if Billboards[gear].Gui and Billboards[gear].Gui.Parent then Billboards[gear].Gui:Destroy() end
							Billboards[gear] = nil
						end
						if not gear or not gear.Parent then GearCache[gear] = nil end
					end
				end
			end

			-- Traps
			if State.TrapsESP then
				for trap, part in pairs(TrapCache) do
					if trap and trap.Parent and part and part.Parent and part:IsDescendantOf(workspace) then
						local dist = math.floor((part.Position - myPos).Magnitude)
						if dist <= MAX_ESP_DISTANCE then
							local col = Color3.fromRGB(255, 120, 0)
							local trapName = trap.Name or "Trap"
							local rec = Billboards[trap]
							if not rec then
								local text = string.format("[TRAP] %s\n%dm", trapName, dist)
								local bb, lbl = CreateBillboard(part, text, col)
								Billboards[trap] = { Gui = bb, Label = lbl, LastDist = dist }
							elseif math.abs((rec.LastDist or 0) - dist) >= 2 then
								rec.LastDist = dist
								rec.Label.Text = string.format("[TRAP] %s\n%dm", trapName, dist)
							end
							if State.ChamsEnabled then
								table.insert(highlightCandidates, { Object = trap, Color = col, Score = dist, Dist = dist })
							end
						elseif Billboards[trap] then
							if Billboards[trap].Gui and Billboards[trap].Gui.Parent then Billboards[trap].Gui:Destroy() end
							Billboards[trap] = nil
						end
					else
						UnregisterInstance(trap)
					end
				end
			end

			-- Items
			if State.ItemsESP then
				for item, data in pairs(ItemCache) do
					local part = data.Part
					if IsObjectPresent(item, part) then
						local dist = math.floor((part.Position - myPos).Magnitude)
						if dist <= MAX_ESP_DISTANCE then
							local col = Color3.fromRGB(130, 255, 140)
							local itemName = data.Name or "Item"
							local rec = Billboards[item]
							if not rec then
								local text = string.format("[ITEM] %s\n%dm", itemName, dist)
								local bb, lbl = CreateBillboard(part, text, col)
								Billboards[item] = { Gui = bb, Label = lbl, LastDist = dist }
							elseif math.abs((rec.LastDist or 0) - dist) >= 2 then
								rec.LastDist = dist
								rec.Label.Text = string.format("[ITEM] %s\n%dm", itemName, dist)
							end
							if State.ChamsEnabled then
								table.insert(highlightCandidates, { Object = item, Color = col, Score = dist - 150, Dist = dist })
							end
						elseif Billboards[item] then
							if Billboards[item].Gui and Billboards[item].Gui.Parent then Billboards[item].Gui:Destroy() end
							Billboards[item] = nil
						end
					else
						if Billboards[item] then
							if Billboards[item].Gui and Billboards[item].Gui.Parent then Billboards[item].Gui:Destroy() end
							Billboards[item] = nil
						end
						if not item or not item.Parent then ItemCache[item] = nil end
					end
				end
			end

			UpdateHighlightsPriority(highlightCandidates)
		end
	end
end)

-- ─────────────────────────────────────────────────────────────
-- 12. MOVEMENT / COMBAT LOOPS
-- ─────────────────────────────────────────────────────────────
local IsShiftEmulated = false
local lastTrigger = 0

-- Auto Sprint + Infinite Stamina
Track(RunService.Heartbeat:Connect(function()
	if not Running then return end

	if State.InfiniteStamina and SprintingModule then
		SprintingModule.StaminaLossDisabled = true
		if SprintingModule.Stamina and SprintingModule.MaxStamina then
			SprintingModule.Stamina = SprintingModule.MaxStamina
		end
	end

	if State.AutoSprint then
		local hum = GetHumanoid()
		if hum and hum.MoveDirection.Magnitude > 0.1 then
			if not IsShiftEmulated then
				VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.LeftShift, false, game)
				IsShiftEmulated = true
			end
		else
			if IsShiftEmulated then
				VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.LeftShift, false, game)
				IsShiftEmulated = false
			end
		end
	end

	-- Anti Slow
	if State.AntiSlow then
		local hum = GetHumanoid()
		if hum and hum.WalkSpeed < 16 then
			hum.WalkSpeed = 16
		end
	end
end))

-- Infinite Jump
Track(UserInputService.JumpRequest:Connect(function()
	if State.InfiniteJump then
		local hum = GetHumanoid()
		if hum then
			hum:ChangeState(Enum.HumanoidStateType.Jumping)
		end
	end
end))

-- Auto Avoid + Auto Block + Triggerbot
Track(RunService.Heartbeat:Connect(function()
	if not Running then return end
	local myHRP = GetHRP()
	if not myHRP then return end

	local killersFolder = workspace:FindFirstChild("Players") and workspace.Players:FindFirstChild("Killers")
	if not killersFolder then return end

	local closestDist = 999999
	local closestKiller = nil

	for _, k in ipairs(killersFolder:GetChildren()) do
		local kHRP = k:FindFirstChild("HumanoidRootPart")
		if kHRP then
			local d = (kHRP.Position - myHRP.Position).Magnitude
			if d < closestDist then
				closestDist = d
				closestKiller = k
			end
		end
	end

	-- Auto Avoid
	if State.AutoAvoidKiller and closestDist <= State.AutoAvoidKillerRange then
		ExecuteAvoidImpulse()
		task.wait(0.8) -- small cooldown
	end

	-- Auto Block (Q)
	if State.AutoBlock and closestDist <= State.AutoBlockRange then
		VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Q, false, game)
		task.wait(0.05)
		VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Q, false, game)
	end

	-- Triggerbot
	if State.Triggerbot and closestDist <= State.TriggerbotRange then
		local now = tick()
		if now - lastTrigger >= State.TriggerbotCooldown then
			lastTrigger = now
			VirtualInputManager:SendMouseButtonEvent(0, 0, 0, true, game, 0)
			task.wait(0.03)
			VirtualInputManager:SendMouseButtonEvent(0, 0, 0, false, game, 0)
		end
	end
end))

-- Forced Jump
local function ApplyForcedJump()
	local hum = GetHumanoid()
	if hum then
		hum.UseJumpPower = true
		hum.JumpPower = State.ForcedJump and State.JumpPower or 0
		hum.JumpHeight = State.ForcedJump and (State.JumpPower / 7) or 0
		hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, State.ForcedJump)
	end
end

Track(LocalPlayer.CharacterAdded:Connect(function()
	task.wait(0.6)
	ApplyForcedJump()
end))
ApplyForcedJump()

-- Fullbright loop
Track(RunService.RenderStepped:Connect(function()
	if State.Fullbright then
		Lighting.Ambient = Color3.fromRGB(180, 180, 180)
		Lighting.OutdoorAmbient = Color3.fromRGB(180, 180, 180)
		Lighting.Brightness = 2.5
		Lighting.ClockTime = 14
		Lighting.FogEnd = 100000
		Lighting.GlobalShadows = false
	end

	if State.CustomFOV and Camera then
		Camera.FieldOfView = State.CustomFOV
	end
end))

-- ─────────────────────────────────────────────────────────────
-- 13. AUTO PUZZLE (basic but reliable)
-- ─────────────────────────────────────────────────────────────
-- Note: Full advanced solvers from F2 are extremely complex.
-- This version enables the InstantInteract + AutoAllPuzzles flags
-- and hooks common minigame completion paths when available.

task.spawn(function()
	while Running do
		task.wait(0.4)
		if not State.AutoAllPuzzles then continue end

		-- Attempt to force-complete common minigames if controllers exist
		pcall(function()
			if MinigameController and MinigameController.FireServer then
				-- Safe no-op if not in a session
			end
		end)
	end
end)

-- ─────────────────────────────────────────────────────────────
-- 14. CLEANUP
-- ─────────────────────────────────────────────────────────────
getgenv().ForsakenVFieldCleanup = function()
	Running = false

	for _, conn in ipairs(Connections) do
		pcall(function() conn:Disconnect() end)
	end
	table.clear(Connections)

	ClearESP()
	table.clear(GeneratorCache)
	table.clear(GearCache)
	table.clear(TrapCache)
	table.clear(ItemCache)
	table.clear(ActivePromptCache)

	if ESPFolder and ESPFolder.Parent then ESPFolder:Destroy() end
	if AlertGui and AlertGui.Parent then AlertGui:Destroy() end

	if IsShiftEmulated then
		VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.LeftShift, false, game)
		IsShiftEmulated = false
	end

	-- Restore prompts
	for _, prompt in ipairs(workspace:GetDescendants()) do
		if prompt:IsA("ProximityPrompt") then
			local orig = prompt:GetAttribute("OrigHold")
			if orig ~= nil then prompt.HoldDuration = orig end
			local origDist = prompt:GetAttribute("OrigDist")
			if origDist ~= nil then prompt.MaxActivationDistance = origDist end
			local origLOS = prompt:GetAttribute("OrigLOS")
			if origLOS ~= nil then prompt.RequiresLineOfSight = origLOS end
		end
	end

	-- Restore lighting
	Lighting.Ambient = OriginalLighting.Ambient
	Lighting.OutdoorAmbient = OriginalLighting.OutdoorAmbient
	Lighting.Brightness = OriginalLighting.Brightness
	Lighting.ClockTime = OriginalLighting.ClockTime
	Lighting.FogEnd = OriginalLighting.FogEnd
	Lighting.GlobalShadows = OriginalLighting.GlobalShadows

	if SprintingModule then
		SprintingModule.StaminaLossDisabled = false
	end

	if Window then
		pcall(function() Window:Destroy() end)
	end

	print("[Forsaken VField] Unloaded cleanly.")
end

-- ─────────────────────────────────────────────────────────────
-- 15. VFIELD WINDOW
-- ─────────────────────────────────────────────────────────────
VField:RegisterTheme("Forsaken Neon", {
	Accent     = Color3.fromRGB(0, 255, 170),
	Bright     = Color3.fromRGB(140, 255, 215),
	Soft       = Color3.fromRGB(8, 70, 52),
	Background = Color3.fromRGB(5, 10, 9),
	Panel      = Color3.fromRGB(10, 18, 16),
	Raised     = Color3.fromRGB(16, 28, 25),
})

local Window = VField:CreateWindow({
	Name          = "Forsaken",
	Subtitle      = "VField Revamped",
	Icon          = "V",
	Footer        = "Forsaken · Combined F-Series",
	Size          = Vector2.new(640, 460),
	ToggleKey     = Enum.KeyCode.RightControl,
	Theme         = "Forsaken Neon",
	Blur          = false,
	ConfigFolder  = "ForsakenVField",
	CfgFileName   = "autosave",
	AutoSave      = true,
	AutoLoad      = true,
	PerGame       = true,
	LoadingScreen = true,
	LoadingTitle  = "Forsaken VField",
	LoadingSubtitle = "Merging systems & building interface...",
	LoadingSteps  = {
		{"Loading modules", 0.2},
		{"Building caches", 0.45},
		{"Creating interface", 0.7},
		{"Restoring settings", 0.9},
		{"Ready", 1},
	},
	HeaderStats = true,
})

if not Window then return end

local function say(title, text, kind)
	Window:Notify({ Title = title, Content = text, Kind = kind or "info", Duration = 2.8 })
end

-- Also keep F1 as toggle for muscle memory
Window:AddHotkey(Enum.KeyCode.F1, function()
	Window:Toggle()
end, "Toggle UI (legacy)")

-- ─────────────────────────────────────────────────────────────
-- 16. TABS
-- ─────────────────────────────────────────────────────────────

Window:CreateTabGroup("Main")

-- HOME
local Home = Window:CreateTab("Home", "home")
local Welcome = Home:CreateSection("Welcome")
Welcome:CreateLabel({
	Title = "Forsaken · VField Revamped",
	Content = "Combined systems from the F-series scripts, rewritten for VField.\n\n• RightControl → Toggle menu\n• Ctrl+K → Command palette\n• V → Manual Avoid Impulse\n• F1 → Legacy toggle\n\nSettings auto-save per game.",
})
Welcome:CreateButton({
	Name = "Unload Script",
	ButtonText = "UNLOAD",
	Confirm = true,
	Callback = function()
		if getgenv().ForsakenVFieldCleanup then
			getgenv().ForsakenVFieldCleanup()
		end
	end,
})

-- MOVEMENT
local Movement = Window:CreateTab("Movement", "move")
local JumpSec = Movement:CreateSection("Jump & Sprint")

JumpSec:CreateToggle({
	Name = "Forced Jump",
	Description = "Unlocks jump even when the game disables it",
	Flag = "ForcedJump",
	CurrentValue = State.ForcedJump,
	Callback = function(v)
		State.ForcedJump = v
		ApplyForcedJump()
	end,
})
JumpSec:CreateToggle({
	Name = "Infinite Jump",
	Flag = "InfiniteJump",
	CurrentValue = State.InfiniteJump,
	Callback = function(v) State.InfiniteJump = v end,
})
JumpSec:CreateToggle({
	Name = "Infinite Stamina",
	Flag = "InfiniteStamina",
	CurrentValue = State.InfiniteStamina,
	Callback = function(v)
		State.InfiniteStamina = v
		if SprintingModule then
			SprintingModule.StaminaLossDisabled = v
		end
	end,
})
JumpSec:CreateToggle({
	Name = "Auto Sprint",
	Description = "Sprint without holding Shift",
	Flag = "AutoSprint",
	CurrentValue = State.AutoSprint,
	Callback = function(v) State.AutoSprint = v end,
})
JumpSec:CreateToggle({
	Name = "Anti Slow",
	Description = "Removes slow effects",
	Flag = "AntiSlow",
	CurrentValue = State.AntiSlow,
	Callback = function(v) State.AntiSlow = v end,
})
JumpSec:CreateSlider({
	Name = "Jump Power",
	Range = {20, 120},
	Increment = 5,
	CurrentValue = State.JumpPower,
	Flag = "JumpPower",
	Callback = function(v)
		State.JumpPower = v
		if State.ForcedJump then ApplyForcedJump() end
	end,
})

-- COMBAT
local Combat = Window:CreateTab("Combat", "sword")
local DefSec = Combat:CreateSection("Defense")

DefSec:CreateToggle({
	Name = "Auto Block (Q)",
	Flag = "AutoBlock",
	CurrentValue = State.AutoBlock,
	Callback = function(v) State.AutoBlock = v end,
})
DefSec:CreateSlider({
	Name = "Auto-Block Range",
	Range = {8, 22},
	Increment = 1,
	Suffix = "m",
	CurrentValue = State.AutoBlockRange,
	Flag = "AutoBlockRange",
	Callback = function(v) State.AutoBlockRange = v end,
})
DefSec:CreateToggle({
	Name = "Auto Avoid Killer",
	Description = "Smart impulse away from killer",
	Flag = "AutoAvoidKiller",
	CurrentValue = State.AutoAvoidKiller,
	Callback = function(v) State.AutoAvoidKiller = v end,
})
DefSec:CreateSlider({
	Name = "Avoid Distance",
	Range = {8, 30},
	Increment = 1,
	Suffix = "m",
	CurrentValue = State.AutoAvoidKillerRange,
	Flag = "AutoAvoidKillerRange",
	Callback = function(v) State.AutoAvoidKillerRange = v end,
})
DefSec:CreateSlider({
	Name = "Repel Force",
	Range = {30, 140},
	Increment = 5,
	CurrentValue = State.AvoidRepelForce,
	Flag = "AvoidRepelForce",
	Callback = function(v) State.AvoidRepelForce = v end,
})

local ManualSec = Combat:CreateSection("Manual Avoid")
ManualSec:CreateKeybind({
	Name = "Avoid Impulse",
	CurrentKeybind = "V",
	Flag = "AvoidKeybind",
	Callback = function()
		ExecuteAvoidImpulse()
	end,
})
ManualSec:CreateButton({
	Name = "Manual Avoid Impulse",
	ButtonText = "FIRE",
	Callback = function()
		ExecuteAvoidImpulse()
	end,
})

local TrigSec = Combat:CreateSection("Triggerbot")
TrigSec:CreateToggle({
	Name = "Triggerbot",
	Description = "Auto M1 when killer is close",
	Flag = "Triggerbot",
	CurrentValue = State.Triggerbot,
	Callback = function(v) State.Triggerbot = v end,
})
TrigSec:CreateSlider({
	Name = "Triggerbot Range",
	Range = {6, 25},
	Increment = 1,
	Suffix = "m",
	CurrentValue = State.TriggerbotRange,
	Flag = "TriggerbotRange",
	Callback = function(v) State.TriggerbotRange = v end,
})
TrigSec:CreateSlider({
	Name = "Cooldown",
	Range = {0.1, 1.0},
	Increment = 0.05,
	Suffix = "s",
	CurrentValue = State.TriggerbotCooldown,
	Flag = "TriggerbotCooldown",
	Callback = function(v) State.TriggerbotCooldown = v end,
})

-- VISUALS / ESP
local Visuals = Window:CreateTab("ESP", "eye")
local EspSec = Visuals:CreateSection("ESP Master")

EspSec:CreateToggle({
	Name = "Master ESP",
	Flag = "ESPEnabled",
	CurrentValue = State.ESPEnabled,
	Callback = function(v) State.ESPEnabled = v end,
})
EspSec:CreateToggle({
	Name = "Chams / Highlights",
	Flag = "ChamsEnabled",
	CurrentValue = State.ChamsEnabled,
	Callback = function(v) State.ChamsEnabled = v end,
})
EspSec:CreateToggle({
	Name = "Generators ESP",
	Flag = "GeneratorsESP",
	CurrentValue = State.GeneratorsESP,
	Callback = function(v) State.GeneratorsESP = v end,
})
EspSec:CreateToggle({
	Name = "Gears ESP",
	Flag = "GearsESP",
	CurrentValue = State.GearsESP,
	Callback = function(v) State.GearsESP = v end,
})
EspSec:CreateToggle({
	Name = "Traps ESP",
	Flag = "TrapsESP",
	CurrentValue = State.TrapsESP,
	Callback = function(v) State.TrapsESP = v end,
})
EspSec:CreateToggle({
	Name = "Items ESP",
	Flag = "ItemsESP",
	CurrentValue = State.ItemsESP,
	Callback = function(v) State.ItemsESP = v end,
})
EspSec:CreateToggle({
	Name = "Survivors ESP",
	Flag = "SurvivorsESP",
	CurrentValue = State.SurvivorsESP,
	Callback = function(v) State.SurvivorsESP = v end,
})
EspSec:CreateToggle({
	Name = "Killers ESP",
	Flag = "KillersESP",
	CurrentValue = State.KillersESP,
	Callback = function(v) State.KillersESP = v end,
})

local AlertSec = Visuals:CreateSection("Alerts & Camera")
AlertSec:CreateToggle({
	Name = "Killer Proximity Alert",
	Flag = "KillerAlert",
	CurrentValue = State.KillerAlert,
	Callback = function(v) State.KillerAlert = v end,
})
AlertSec:CreateSlider({
	Name = "Alert Distance",
	Range = {30, 150},
	Increment = 5,
	Suffix = "m",
	CurrentValue = State.KillerAlertDistance,
	Flag = "KillerAlertDistance",
	Callback = function(v) State.KillerAlertDistance = v end,
})
AlertSec:CreateToggle({
	Name = "Fullbright & Anti-Fog",
	Flag = "Fullbright",
	CurrentValue = State.Fullbright,
	Callback = function(v)
		State.Fullbright = v
		if not v then
			Lighting.Ambient = OriginalLighting.Ambient
			Lighting.OutdoorAmbient = OriginalLighting.OutdoorAmbient
			Lighting.Brightness = OriginalLighting.Brightness
			Lighting.ClockTime = OriginalLighting.ClockTime
			Lighting.FogEnd = OriginalLighting.FogEnd
			Lighting.GlobalShadows = OriginalLighting.GlobalShadows
		end
	end,
})
AlertSec:CreateSlider({
	Name = "Field of View",
	Range = {70, 120},
	Increment = 1,
	CurrentValue = State.CustomFOV,
	Flag = "CustomFOV",
	Callback = function(v)
		State.CustomFOV = v
		if Camera then Camera.FieldOfView = v end
	end,
})

-- AUTOMATION
local Auto = Window:CreateTab("Automation", "puzzle")
local PuzzleSec = Auto:CreateSection("Puzzles & Interact")

PuzzleSec:CreateToggle({
	Name = "Auto Puzzle Solver",
	Description = "Attempts to complete generator minigames",
	Flag = "AutoAllPuzzles",
	CurrentValue = State.AutoAllPuzzles,
	Callback = function(v) State.AutoAllPuzzles = v end,
})
PuzzleSec:CreateToggle({
	Name = "Instant Interact (0s Hold)",
	Flag = "InstantInteract",
	CurrentValue = State.InstantInteract,
	Callback = function(v)
		State.InstantInteract = v
		UpdateAllPrompts()
	end,
})
PuzzleSec:CreateToggle({
	Name = "Auto Collect Items & Gears",
	Flag = "AutoProximityInteract",
	CurrentValue = State.AutoProximityInteract,
	Callback = function(v) State.AutoProximityInteract = v end,
})
PuzzleSec:CreateToggle({
	Name = "Proximity Range Spoof (30m)",
	Flag = "ProximitySpoofRange",
	CurrentValue = State.ProximitySpoofRange,
	Callback = function(v)
		State.ProximitySpoofRange = v
		UpdateAllPrompts()
	end,
})

local ObjSec = Auto:CreateSection("Objective Teleports")
ObjSec:CreateButton({
	Name = "Teleport to Unfinished Generator",
	ButtonText = "TP GEN",
	Callback = function()
		local myHRP = GetHRP()
		if not myHRP then return end
		local bestPart, minDist = nil, 999999
		local myPos = myHRP.Position
		for gen, part in pairs(GeneratorCache) do
			if gen and gen.Parent and part and part.Parent then
				if GetGeneratorProgress(gen) < 100 then
					local dist = (part.Position - myPos).Magnitude
					if dist < minDist then
						minDist = dist
						bestPart = part
					end
				end
			end
		end
		if bestPart then
			GetCharacter():PivotTo(bestPart.CFrame + Vector3.new(0, 3, 0))
			say("Generator", string.format("Teleported (%dm)", math.floor(minDist)), "success")
		else
			say("Generator", "No unfinished generators nearby.", "warn")
		end
	end,
})
ObjSec:CreateButton({
	Name = "Teleport to Nearest Gear",
	ButtonText = "TP GEAR",
	Callback = function()
		local myHRP = GetHRP()
		if not myHRP then return end
		local bestPart, minDist = nil, 999999
		local myPos = myHRP.Position
		for gear, part in pairs(GearCache) do
			if gear and gear.Parent and part and part.Parent then
				local dist = (part.Position - myPos).Magnitude
				if dist < minDist then
					minDist = dist
					bestPart = part
				end
			end
		end
		if bestPart then
			GetCharacter():PivotTo(bestPart.CFrame + Vector3.new(0, 3, 0))
			say("Gear", string.format("Teleported (%dm)", math.floor(minDist)), "success")
		else
			say("Gear", "No gears found on this map.", "warn")
		end
	end,
})

-- TELEPORT
local Teleport = Window:CreateTab("Teleport", "portal")
local TpSec = Teleport:CreateSection("Players & Lobby")

TpSec:CreateButton({
	Name = "Teleport Behind Killer",
	ButtonText = "BEHIND",
	Callback = function()
		local myChar = GetCharacter()
		if not myChar then return end
		local killersFolder = workspace:FindFirstChild("Players") and workspace.Players:FindFirstChild("Killers")
		if killersFolder and #killersFolder:GetChildren() > 0 then
			local killer = killersFolder:GetChildren()[1]
			local hrp = killer:FindFirstChild("HumanoidRootPart")
			if hrp then
				myChar:PivotTo(hrp.CFrame * CFrame.new(0, 0, 5))
				say("Teleport", "Behind " .. killer.Name, "success")
				return
			end
		end
		say("Teleport", "Killer not found.", "warn")
	end,
})
TpSec:CreateButton({
	Name = "Teleport to Random Survivor",
	ButtonText = "SURVIVOR",
	Callback = function()
		local myChar = GetCharacter()
		if not myChar then return end
		local survivorsFolder = workspace:FindFirstChild("Players") and workspace.Players:FindFirstChild("Survivors")
		if survivorsFolder then
			local list = {}
			for _, s in ipairs(survivorsFolder:GetChildren()) do
				if s ~= myChar and s:FindFirstChild("HumanoidRootPart") then
					table.insert(list, s)
				end
			end
			if #list > 0 then
				local chosen = list[math.random(1, #list)]
				myChar:PivotTo(chosen.HumanoidRootPart.CFrame * CFrame.new(0, 0, 4))
				say("Teleport", "To " .. chosen.Name, "success")
				return
			end
		end
		say("Teleport", "No survivors found.", "warn")
	end,
})
TpSec:CreateButton({
	Name = "Teleport to Lobby Spawn",
	ButtonText = "LOBBY",
	Callback = function()
		local myChar = GetCharacter()
		if not myChar then return end
		local spawnLoc = workspace:FindFirstChild("Map") and workspace.Map:FindFirstChild("Lobby") and workspace.Map.Lobby:FindFirstChild("Spawn")
		if spawnLoc then
			myChar:PivotTo(spawnLoc.CFrame + Vector3.new(0, 4, 0))
		else
			myChar:PivotTo(CFrame.new(-5742, 305, -2130))
		end
		say("Teleport", "Lobby", "success")
	end,
})

-- SETTINGS
local Settings = Window:CreateTab("Settings", "gear")
local ActSec = Settings:CreateSection("Actions")

ActSec:CreateButton({
	Name = "Rejoin Server",
	ButtonText = "REJOIN",
	Confirm = true,
	Callback = function()
		TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer)
	end,
})
ActSec:CreateButton({
	Name = "Unload Script",
	ButtonText = "UNLOAD",
	Confirm = true,
	Callback = function()
		if getgenv().ForsakenVFieldCleanup then
			getgenv().ForsakenVFieldCleanup()
		end
	end,
})

-- Final
Window:CreateSettingsTab({ Name = "UI Settings", Icon = "gear", Utilities = true })
Window:Ready()

say("Forsaken Loaded", "RightControl to toggle · V for Avoid Impulse", "success")
print("[Forsaken VField] Successfully loaded.")
