local env = getgenv and getgenv() or _G
if env.GlassPath then pcall(env.GlassPath) end

local Players = game:GetService("Players")
local Input = game:GetService("UserInputService")
local Tween = game:GetService("TweenService")
local Run = game:GetService("RunService")
local Http = game:GetService("HttpService")
local Events = game:GetService("ReplicatedStorage"):WaitForChild("Events")
local me = Players.LocalPlayer
local world = workspace:WaitForChild("Game")
local alive, links = true, {}

local on = { path = true, solid = false, rope = true, farm = false, grab = true, fling = true, jail = true, prize = true, afk = true, pads = false, aura = false, blocks = false, rainbow = false, pets = false }
local FILE = "GlassPath.json"
pcall(function()
	for k, v in Http:JSONDecode(readfile(FILE)) do
		if on[k] ~= nil and k ~= "farm" and k ~= "blocks" and k ~= "rainbow" and k ~= "pets" then on[k] = v == true end
	end
end)
local function active(key) return on[key] or on.farm end
local function save() pcall(function() writefile(FILE, Http:JSONEncode(on)) end) end

local folder = Instance.new("Folder")
folder.Name = "Folder"
folder.Parent = workspace

local BAD = Color3.fromRGB(255, 40, 55)
local plates, rows, known = {}, {}, 0

local function plate(prim)
	local p = plates[prim]
	if p then return p end
	p = Instance.new("Part")
	p.Name = "Part"
	p.Anchored, p.CanTouch, p.CanQuery, p.CastShadow = true, false, false, false
	p.CanCollide = false
	p.Transparency = 1
	p.Color = BAD
	p.Material = Enum.Material.Neon
	p.Size = Vector3.new(prim.Size.X + 1.7, 0.3, prim.Size.Z + 1.7)
	p.CFrame = prim.CFrame * CFrame.new(0, prim.Size.Y / 2 + 0.35, 0)
	p.Parent = folder
	plates[prim] = p
	return p
end

local function scan()
	local tiles = workspace:FindFirstChild("Tiles")
	local list, seen = {}, {}
	known = 0
	for _, row in tiles and tiles:GetChildren() or {} do
		local prims, fakes, safe = {}, 0, nil
		for _, t in row:GetChildren() do
			local prim = t:FindFirstChild("Prim")
			if prim then
				prims[#prims + 1] = prim
				if prim.CollisionGroup == "Tiles" then fakes += 1 else safe = prim end
			end
		end
		if #prims == 2 then
			local sure = fakes == 1
			if sure then known += 1 end
			list[#list + 1] = { z = prims[1].Position.Z, x = sure and safe.Position.X or nil }
			for _, prim in prims do
				seen[prim] = true
				local p, fake = plate(prim), prim.CollisionGroup == "Tiles"
				p.Transparency = (sure and on.path and fake) and 0.35 or 1
				p.CanCollide = on.solid and (fake or not sure)
			end
		end
	end
	for prim, p in plates do
		if not seen[prim] then p:Destroy() plates[prim] = nil end
	end
	table.sort(list, function(a, b) return a.z < b.z end)
	rows = list
end

local function body()
	local c = me.Character
	local h, r = c and c:FindFirstChildOfClass("Humanoid"), c and c:FindFirstChild("HumanoidRootPart")
	if h and r and h.Health > 0 then return c, h, r end
end

local function setRope(ignore)
	local rope = world:FindFirstChild("Rope")
	local bar = rope and rope:FindFirstChild("Bar")
	if bar and bar.CanTouch == ignore then bar.CanTouch = not ignore end
end

local lastGrab, lastFree = 0, 0
local function escapeGrab()
	local c = body()
	if not c or c:GetAttribute("GrabbedBy") == nil or me:GetAttribute("ReviveOffer") == true then return end
	local now = os.clock()
	if me:GetAttribute("InfiniteEscapes") == true or (me:GetAttribute("FreeEscapes") or 0) > 0 then
		if now - lastFree > 0.6 then lastFree = now Events.FreeEscape:FireServer() end
	elseif now - lastGrab > 0.21 then
		lastGrab = now
		Events.EscapeClick:FireServer()
	end
end

local shift, real, claw = Vector3.new(0, 9, 0), nil, nil
local function settle()
	if claw and claw.home and claw.root.Parent then
		real = nil
		claw.root.CFrame = claw.home
		return
	end
	local spot = real
	real = nil
	if spot then
		local _, _, root = body()
		if root and root == spot[1] then root.CFrame = spot[2] end
	end
end
local function fake(root, spot)
	root.AssemblyLinearVelocity += Vector3.new(0, 0.05, 0)
	real = { root, root.CFrame }
	root.CFrame = spot
end
local function near(root, range)
	for _, one in Players:GetPlayers() do
		local c = one ~= me and one.Character
		local r = c and c:FindFirstChild("HumanoidRootPart")
		if r and (r.Position - root.Position).Magnitude < range then return true end
	end
	return false
end
local function dodge()
	local c, hum, root = body()
	if real or not c or hum.SeatPart or root.Anchored or c:GetAttribute("GrabbedBy") ~= nil or not near(root, 16) then return end
	fake(root, root.CFrame + shift)
end

local function jailed()
	for _, cell in world.Jail:GetChildren() do
		local prompt = cell:FindFirstChild("EscapePrompt", true)
		if prompt and prompt.Enabled then return true end
	end
	return false
end

local good, owner, lastPos, lastVel, calm, holdTo, holdFrom = nil, nil, nil, Vector3.zero, 0, 0, 0
local MOVERS = { "LinearVelocity", "AngularVelocity", "VectorForce", "BodyVelocity", "BodyAngularVelocity", "BodyForce", "BodyThrust" }
local function flying(c)
	local hold = c:FindFirstChild("FlightHold", true)
	return hold ~= nil and c:FindFirstChildWhichIsA("Tool") ~= nil
end
local function guard()
	local c, hum, root = body()
	if not c then good, lastPos = nil, nil return end
	local now, p, v = os.clock(), root.Position, root.AssemblyLinearVelocity
	if owner ~= c then owner, good, lastPos, lastVel, calm, holdTo, holdFrom = c, nil, nil, v, now + 1, 0, 0 end
	if lastPos and (p - lastPos).Magnitude > 40 then calm = now + 1.2 end
	lastPos = p
	local bones = c:FindFirstChild("RagdollFolder")
	local limp = bones and #bones:GetChildren() > 0
	local fly = flying(c)
	local grabbed, thrown = c:GetAttribute("GrabbedBy") ~= nil, c:GetAttribute("ThrownFlight") == true
	if active("fling") and not grabbed and not hum.SeatPart and good then
		local push = Vector3.new(v.X - lastVel.X, 0, v.Z - lastVel.Z).Magnitude
		if limp or thrown or (not fly and push > 55 and now > calm and near(root, 25)) then
			if now > holdTo then holdFrom = now end
			holdTo = now + 0.35
		end
		if now < holdTo and now - holdFrom < 6 then
			for _, d in root:GetChildren() do
				if table.find(MOVERS, d.ClassName) and not d.Name:find("^Flight") then d:Destroy() end
			end
			root.CFrame = good
			root.AssemblyLinearVelocity, root.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
			if hum.PlatformStand and not fly then hum.PlatformStand = false end
			if limp or thrown then hum:ChangeState(Enum.HumanoidStateType.GettingUp) end
			lastPos, lastVel = good.Position, Vector3.zero
			return
		end
	end
	lastVel = v
	if now > calm and not (limp or grabbed or thrown) and (fly or hum.FloorMaterial ~= Enum.Material.Air) and not jailed() then
		good = CFrame.new(p) * root.CFrame.Rotation
	end
end

local function ghost()
	local _, _, root = body()
	if not root then return end
	for _, one in Players:GetPlayers() do
		local c = one ~= me and one.Character
		local r = c and c:FindFirstChild("HumanoidRootPart")
		if r and (r.Position - root.Position).Magnitude < 25 then
			for _, d in c:GetChildren() do
				if d:IsA("BasePart") and d.CanCollide then d.CanCollide = false end
			end
		end
	end
end

local outAt, tries = 0, 0
local function leaveJail()
	local c, _, root = body()
	local now = os.clock()
	if not c or c:GetAttribute("GrabbedBy") ~= nil or now - outAt < 1.2 then return tries >= 3 end
	if not jailed() then
		if now - outAt > 10 then tries = 0 end
		return false
	end
	if tries >= 3 then return true end
	tries += 1
	outAt = now
	local spot = good and (good.Position - root.Position).Magnitude > 25 and good or CFrame.new(-8, 6.5, -14)
	root.AssemblyLinearVelocity = Vector3.zero
	root.CFrame = spot
	return false
end

local lastPick, lastDoor = 0, 0
local function pickLock()
	local ui = me.PlayerGui:FindFirstChild("LockpickUI")
	local window = ui and ui:FindFirstChild("Window", true)
	if not window then return end
	local now = os.clock()
	if window.Visible then
		local ring, needle, pick = window:FindFirstChild("Ring", true), window:FindFirstChild("Needle", true), window:FindFirstChild("Pick", true)
		if not (ring and needle and pick) or now - lastPick < 0.35 then return end
		local at = math.floor(needle.Rotation % 360 / 5)
		for step = -2, 2 do
			local seg = ring:FindFirstChild("Seg" .. (at + step) % 72)
			if not seg or seg.BackgroundColor3 ~= pick.BackgroundColor3 then return end
		end
		lastPick = now
		firesignal(pick.Activated)
	elseif now - lastDoor > 2 then
		local wait = me:GetAttribute("JailLockCooldown")
		if wait and wait - workspace:GetServerTimeNow() > -1 then return end
		local _, _, root = body()
		if not root then return end
		for _, cell in world.Jail:GetChildren() do
			local panel = cell:FindFirstChild("EscapePanel")
			local prompt = panel and panel:FindFirstChild("EscapePrompt", true)
			if prompt and prompt.Enabled and prompt.ObjectText == "Pick the lock" and (prompt.Parent.WorldPosition - root.Position).Magnitude < prompt.MaxActivationDistance then
				lastDoor = now
				fireproximityprompt(prompt)
				return
			end
		end
	end
end

local lastPrize, lastClaim = 0, 0
local function takePrize()
	local _, _, root = body()
	if not root or root.Position.Z < 1000 then return end
	local ui = me.PlayerGui:FindFirstChild("Game")
	local claim = ui and ui:FindFirstChild("ChestWinClaim")
	if claim and claim.Visible then
		if claim.Frame.Claim.Visible and os.clock() - lastClaim > 1.5 then lastClaim = os.clock() firesignal(claim.Frame.Claim.TextButton.Activated) end
		return
	end
	if os.clock() - lastPrize < 1 or os.clock() - lastClaim < 3 then return end
	for _, name in { "ClaimPrompt", "ChestPrompt" } do
		local prompt = world.EndReward:FindFirstChild(name, true)
		local spot = prompt and prompt.Parent
		local pos = spot and (spot:IsA("Attachment") and spot.WorldPosition or spot:IsA("BasePart") and spot.Position)
		if prompt and prompt.Enabled and pos and (pos - root.Position).Magnitude < prompt.MaxActivationDistance then
			lastPrize = os.clock()
			fireproximityprompt(prompt)
			return
		end
	end
end

local SPAWN, CHEST = Vector3.new(-8, 4.2, -14.6), Vector3.new(-9.8, 19.5, 1080)
local note, claimAt = nil, 0
local here, hereVel, hereOf, began, wonAt = nil, Vector3.zero, nil, nil, -10
local blinked = false
local function send(root, spot, vel)
	root.CFrame = spot
	root.AssemblyLinearVelocity = vel or Vector3.zero
end
local function farmStep()
	local c, hum, root = body()
	if not c then note = "Waiting to respawn" here, began, blinked = nil, nil, false return end
	if hereOf ~= c then hereOf, here, began, blinked = c, nil, nil, false end
	local now = os.clock()
	local left = (me:GetAttribute("EndChestReadyAt") or 0) - workspace:GetServerTimeNow()

	if left > 0.3 and began then
		if here and blinked then send(root, here, hereVel) end
		began, blinked, wonAt = nil, false, now
	end
	if now - wonAt < 4 and here and (here.Position - SPAWN).Magnitude > 14 and (root.Position - SPAWN).Magnitude < 12 and (root.Position - here.Position).Magnitude > 10 then
		send(root, here, hereVel)
	elseif not blinked then
		here, hereVel = root.CFrame, root.AssemblyLinearVelocity
	end

	if left > 0.3 then note = "Next win in " .. math.ceil(left) .. "s" return end
	if c:GetAttribute("GrabbedBy") ~= nil then note = "Breaking free" began = nil return end
	note = "Winning"
	if not began then began = now end
	if hum.SeatPart then hum.Sit = false return end

	local first = not me:GetAttribute("ClaimedEndCarpet")
	if first or now - began > 3 then
		if (root.Position - CHEST).Magnitude > 12 then blinked = true send(root, CFrame.new(CHEST)) end
		if now - began > 9 then began = now if blinked and here then send(root, here) end blinked = false end
	elseif not real then
		fake(root, CFrame.new(CHEST))
	end
	if not first and left <= 0 and now - began > 0.25 and now - claimAt > 0.25 then
		claimAt = now
		Events.EndChest:FireServer("Claim")
	end
end

local cash0 = 0
local padAt, padHome, padVel = -10, nil, Vector3.zero
local function padStep()
	local c, _, root = body()
	if not c then padHome = nil return end
	local now = os.clock()
	if now - padAt < 3 then
		if blinked then return end
		if padHome and (padHome.Position - SPAWN).Magnitude > 14 and (root.Position - SPAWN).Magnitude < 12 and (root.Position - padHome.Position).Magnitude > 10 then
			send(root, padHome, padVel)
		else
			padHome, padVel = root.CFrame, root.AssemblyLinearVelocity
		end
		return
	end
	padHome = nil
	if not on.pads or began or now - padAt < 4 or (me:GetAttribute("ObbiesCD") or 0) > 0 or c:GetAttribute("GrabbedBy") ~= nil then return end
	if on.farm and (me:GetAttribute("EndChestReadyAt") or 0) - workspace:GetServerTimeNow() < 1.5 then return end
	local pads = world:FindFirstChild("Obbies") and world.Obbies:FindFirstChild("RewardTouch")
	local pad = pads and pads:FindFirstChildWhichIsA("BasePart")
	if not pad then return end
	padAt, padHome, padVel = now, root.CFrame, root.AssemblyLinearVelocity
	task.spawn(function()
		firetouchinterest(root, pad, 0)
		task.wait(0.1)
		firetouchinterest(root, pad, 1)
	end)
end

local auraNote, auraUntil, auraDry, rolledAt = nil, 0, 0, -10
local function auraStep()
	local modules = game:GetService("ReplicatedStorage").Modules
	local total, owned, worn = 0, me.Data.EffectsInventory, {}
	for _ in require(modules.EffectsInfo) do total += 1 end
	local have = #owned:GetChildren()
	if have >= total then return "All " .. total .. " auras owned" end
	if auraDry >= 800 then return "No new auras found" end
	auraNote = "Auras " .. have .. " of " .. total
	if me.leaderstats.Money.Value < require(modules.LowerPrices).cratePrice(me) then
		auraNote = "Waiting for cash"
		task.wait(1)
		return
	end
	for _, v in owned:GetChildren() do if v.Value == true then worn[#worn + 1] = v.Name end end
	rolledAt = os.clock()
	local item, name, refund = Events.Cosmetic:InvokeServer("PurchaseCrate", false)
	if not item then task.wait(0.5) return end
	if refund then
		auraDry += 1
		cash0 += require(modules.LowerPrices).cratePrice(me)
		return
	end
	auraDry = 0
	local limit = os.clock() + 1
	repeat task.wait() until os.clock() > limit or owned:FindFirstChild(name) and owned[name].Value == true
	for _, n in worn do
		if owned:FindFirstChild(n) and owned[n].Value ~= true then Events.Cosmetic:InvokeServer("Equip", n) end
	end
end

local CLAW = CFrame.new(110.6, 14, 1637.5)
local petNote, petUntil, petPlays, petMiss, muted = nil, 0, 0, 0, nil
local function mute(yes)
	local play = me.PlayerScripts:FindFirstChild("PetClawPlay")
	if yes and play and not play.Disabled then
		local ui = me.PlayerGui:FindFirstChild("PetClawGui")
		if ui and ui.Enabled then return false end
		muted = play
		play.Disabled = true
	elseif not yes and muted then
		local area = game:GetService("ReplicatedStorage"):FindFirstChild("PetsAreaRef")
		local pit = area and area.Value and area.Value:FindFirstChild("Pit")
		if pit then pit:Destroy() end
		muted.Disabled = false
		muted = nil
	end
	return true
end
local function clawHold()
	local root = claw.root
	local now = os.clock()
	local dt = math.min(now - (claw.at or now), 0.1)
	claw.at = now
	if root.Anchored and not claw.home then claw.home = claw.last end
	if claw.home then
		local c, hum = body()
		if not c then return end
		local step = (flying(c) and claw.vel or hum.MoveDirection * hum.WalkSpeed) * dt
		if step.Magnitude < 0.001 then return end
		local rules = RaycastParams.new()
		rules.FilterDescendantsInstances = { c }
		rules.RespectCanCollide = true
		if not workspace:Raycast(claw.home.Position, step.Unit * (step.Magnitude + 1.5), rules) then claw.home += step end
		return
	end
	if not claw.last or (root.Position - claw.last.Position).Magnitude < 40 then
		claw.last, claw.vel = root.CFrame, root.AssemblyLinearVelocity
	end
	fake(root, CLAW)
end
local function wear(want)
	local act = Events.PetsAction
	local function list()
		local t = {}
		for name in (me:GetAttribute("PetEquipped") or ""):gmatch("[^,]+") do t[name] = true end
		return t
	end
	local keep = {}
	for name in want:gmatch("[^,]+") do keep[name] = true end
	for name in list() do if not keep[name] then act:InvokeServer("Unequip", name) end end
	local worn = list()
	for name in keep do if not worn[name] then act:InvokeServer("Equip", name) end end
end
local function petStep()
	local cfg = require(game:GetService("ReplicatedStorage").Modules.PetsConfig)
	local own, have, total = {}, 0, 0
	for name in (me:GetAttribute("PetsOwned") or ""):gmatch("[^,]+") do own[name] = true end
	for name in cfg.PETS do
		total += 1
		if own[name] then have += 1 end
	end
	if have >= total then return "All " .. total .. " pets owned" end
	if not me:GetAttribute("PetClawUnlocked") then return "Pet claw is still locked" end
	if petPlays >= 150 then return "Stopped after 150 claw plays" end
	if petMiss >= 5 then return "Pet claw is not answering" end
	petNote = "Pets " .. have .. " of " .. total
	if (me:GetAttribute("ClawPlays") or 0) < 1 and me.leaderstats.Money.Value < cfg.playCost(me) then
		petNote = "Waiting for cash"
		task.wait(1)
		return
	end
	local c, hum, root = body()
	local now = os.clock()
	local soon = on.farm and (me:GetAttribute("EndChestReadyAt") or 0) - workspace:GetServerTimeNow() < 3
	if not c or hum.SeatPart or root.Anchored or c:GetAttribute("GrabbedBy") ~= nil or began or soon or now - wonAt < 4 or now - padAt < 4 or now < holdTo or jailed() then task.wait(0.2) return end
	local machine = game:GetService("ReplicatedStorage").PetsAreaRef.Value.Machine
	local best, x, z = -1, nil, nil
	for key in (machine:GetAttribute("PitLayout") or ""):gmatch("[^;]+") do
		local name, px, pz = key:match("([^,]+),([^,]+),([^,]+)")
		local pet = name and not own[name] and cfg.PETS[name]
		local chance = pet and cfg.CATCH_CHANCE[pet.rarity] or -1
		if chance > best then best, x, z = chance, tonumber(px), tonumber(pz) end
	end
	if not x or not mute(true) then task.wait(1) return end

	local state, started, worn = { root = root }, false, me:GetAttribute("PetEquipped") or ""
	local link = Events.PetClaw.OnClientEvent:Connect(function(kind) if kind == "Start" then started = true end end)
	claw = state
	local ok, err = pcall(function()
		task.wait(0.35)
		fireproximityprompt(machine.ClawPrompt2.ClawPrompt)
		local limit = os.clock() + 2.5
		repeat task.wait() until started or os.clock() > limit or not root.Parent
		if not started then petMiss += 1 return end
		petMiss = 0
		petPlays += 1
		state.home = state.home or state.last
		Events.PetClawDrop:InvokeServer(x, z)
	end)
	link:Disconnect()
	if started then
		Events.PetClaw:FireServer("Done")
		local limit = os.clock() + 3
		while root.Parent and not root.Anchored and os.clock() < limit - 2.8 do task.wait() end
		while root.Parent and root.Anchored and os.clock() < limit do task.wait() end
		task.wait(0.05)
	end
	claw = nil
	if state.home and root.Parent then
		send(root, state.home, state.vel)
		local hold = root:FindFirstChild("FlightHold")
		if hold and hold:IsA("BodyPosition") then hold.Position = state.home.Position end
	end
	calm = os.clock() + 1.2
	if worn ~= "" and (me:GetAttribute("PetEquipped") or "") ~= worn then wear(worn) end
	if not ok then error(err, 0) end
	task.wait(0.4)
end

local BLOCKS = {
	blocks = { crate = "Cash Crate", pack = 9000, limit = 50000 },
	rainbow = { crate = "Pro Crate", pack = 90000, limit = 300000 },
}
local blockWon, blockSpent, blockAt, blockNote = 0, 0, -10, nil
local function money(n)
	local text = tostring(math.floor(math.abs(n))):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
	return (n < 0 and "-$" or "$") .. text
end
local function blockStep(key)
	local kind = BLOCKS[key]
	local owned = me.Data.BlocksInventory[kind.crate]
	local profit = blockWon - blockSpent
	if profit + owned.Value * kind.pack / 10 <= -kind.limit then return "Stopped, blocks lost " .. money(-profit) end
	if os.clock() - blockAt < 0.355 then return end
	if owned.Value > 0 then
		local sent = os.clock()
		local got = Events.Crate:InvokeServer("x1", kind.crate, nil, true)
		if not got then task.wait(0.03) return end
		blockAt = sent
		if got.itemName == "Money" and on[key] then blockWon += got.Amount end
	elseif me.leaderstats.Money.Value >= kind.pack then
		local sent = os.clock()
		if not Events.Crate:InvokeServer("x10", kind.crate) then task.wait(0.05) return end
		blockAt = sent
		cash0 += kind.pack
		if on[key] then blockSpent += kind.pack end
		local limit = os.clock() + 1
		repeat task.wait() until owned.Value > 0 or os.clock() > limit
	else
		task.wait(1)
	end
end

local function make(class, props, parent)
	local o = Instance.new(class)
	for k, v in props do o[k] = v end
	o.Parent = parent
	return o
end
local function round(o, r) make("UICorner", { CornerRadius = UDim.new(0, r) }, o) end

local W, H = 440, 364
local gui = make("ScreenGui", { Name = "Gui", ResetOnSpawn = false, DisplayOrder = 50 }, gethui and gethui() or me.PlayerGui)
local box = make("Frame", { Size = UDim2.fromOffset(W, H), Position = UDim2.new(0, 20, 1, -H - 20), BackgroundColor3 = Color3.fromRGB(8, 8, 11), BackgroundTransparency = 0.45, BorderSizePixel = 0, Active = true }, gui)
round(box, 16)
make("UIStroke", { Color = Color3.new(1, 1, 1), Transparency = 0.75, Thickness = 1 }, box)

local function text(props, parent)
	props.BackgroundTransparency = 1
	props.TextXAlignment = props.TextXAlignment or Enum.TextXAlignment.Left
	props.TextStrokeTransparency = 0.7
	return make("TextLabel", props, parent)
end
text({ Text = "Glass Path", Font = Enum.Font.GothamBold, TextSize = 15, TextColor3 = Color3.fromRGB(240, 240, 245), Position = UDim2.fromOffset(16, 10), Size = UDim2.fromOffset(90, 24) }, box)
local status = text({ Text = "", Font = Enum.Font.Gotham, TextSize = 12, TextColor3 = Color3.fromRGB(215, 215, 222), Position = UDim2.fromOffset(112, 11), Size = UDim2.fromOffset(230, 24) }, box)
local function corner(symbol, x)
	return make("TextButton", { Text = symbol, Font = Enum.Font.Gotham, TextSize = 20, TextColor3 = Color3.fromRGB(225, 225, 232), BackgroundTransparency = 1, Position = UDim2.new(1, x, 0, 6), Size = UDim2.fromOffset(32, 32) }, box)
end
local close, fold = corner("×", -40), corner("–", -74)

local pill = make("TextButton", { Text = "Glass Path", Font = Enum.Font.GothamMedium, TextSize = 13, TextColor3 = Color3.fromRGB(240, 240, 245), TextStrokeTransparency = 0.7, AutoButtonColor = false, Size = UDim2.fromOffset(112, 32), BackgroundColor3 = Color3.fromRGB(8, 8, 11), BackgroundTransparency = 0.45, BorderSizePixel = 0, Visible = false }, gui)
round(pill, 16)
make("UIStroke", { Color = Color3.new(1, 1, 1), Transparency = 0.75, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, pill)

local moved = false
local function place(o, x, y)
	local v, z = gui.AbsoluteSize, o.Size
	o.Position = UDim2.fromOffset(math.clamp(x, 0, math.max(0, v.X - z.X.Offset)), math.clamp(y, 0, math.max(0, v.Y - z.Y.Offset)))
end
local function spot(o)
	local p = o.AbsolutePosition - gui.AbsolutePosition
	return p.X, p.Y
end
local held, from, startX, startY
local function press(i) return i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch end
local function drag(handle, target)
	handle.InputBegan:Connect(function(i)
		if not press(i) then return end
		held, from, moved = target, i.Position, false
		startX, startY = spot(target)
	end)
end
links[#links + 1] = Input.InputChanged:Connect(function(i)
	if held and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
		local d = i.Position - from
		if not moved and Vector2.new(d.X, d.Y).Magnitude < 6 then return end
		moved = true
		place(held, startX + d.X, startY + d.Y)
	end
end)
links[#links + 1] = Input.InputEnded:Connect(function(i) if press(i) then held = nil end end)
drag(box, box)
drag(pill, pill)

fold.Activated:Connect(function()
	local x, y = spot(box)
	box.Visible, pill.Visible = false, true
	place(pill, x, y + H - 32)
end)
pill.Activated:Connect(function()
	if moved then return end
	local x, y = spot(pill)
	pill.Visible, box.Visible = false, true
	place(box, x, y - H + 32)
end)

local draws = {}
local function refresh()
	scan()
	if petNote and (on.pets or os.clock() < petUntil) then status.Text = petNote
	elseif auraNote and (on.aura or os.clock() < auraUntil) then status.Text = auraNote
	elseif blockNote and os.clock() - blockAt < 15 and not (on.blocks or on.rainbow) then status.Text = blockNote
	elseif on.farm then status.Text = (note or "Farming") .. "  ·  " .. money((me:GetAttribute("MoneyEarnedTotal") or 0) - cash0) .. " earned"
	elseif on.blocks or on.rainbow then status.Text = "Blocks  ·  " .. money(blockWon - blockSpent) .. " profit"
	else status.Text = #rows == 0 and "Bridge not found" or known .. " of " .. #rows .. " rows known" end
end

local function count()
	local left = (me:GetAttribute("EndChestReadyAt") or 0) - workspace:GetServerTimeNow()
	pill.Text = on.farm and (left > 0.3 and "Win in " .. math.ceil(left) .. "s" or "Winning") or "Glass Path"
end

local function set(key, value)
	on[key] = value
	if key == "rope" then setRope(on.rope) end
	if key == "farm" then
		note, here, began, wonAt, blinked = nil, nil, nil, -10, false
		if value then cash0 = me:GetAttribute("MoneyEarnedTotal") or 0 end
	end
	if BLOCKS[key] and value then
		blockWon, blockSpent, blockNote = 0, 0, nil
		local other = key == "blocks" and "rainbow" or "blocks"
		if on[other] then on[other] = false draws[other](0.15) end
	end
	if key == "aura" and value then auraNote, auraUntil, auraDry, rolledAt = nil, 0, 0, os.clock() end
	if key == "pets" and value then petNote, petUntil, petPlays, petMiss = nil, 0, 0, 0 end
	draws[key](0.15)
	save()
	refresh()
end

local function switch(label, key, col, line)
	local b = make("TextButton", { Text = "", AutoButtonColor = false, BackgroundColor3 = Color3.new(), BackgroundTransparency = 0.6, Position = UDim2.fromOffset(10 + col * 213, 46 + line * 44), Size = UDim2.fromOffset(207, 38) }, box)
	round(b, 10)
	text({ Text = label, Font = Enum.Font.GothamMedium, TextSize = 13, TextColor3 = Color3.fromRGB(225, 225, 232), Position = UDim2.fromOffset(12, 0), Size = UDim2.new(1, -62, 1, 0) }, b)
	local track = make("Frame", { Position = UDim2.new(1, -44, 0.5, -9), Size = UDim2.fromOffset(34, 18), BorderSizePixel = 0 }, b)
	round(track, 9)
	local dot = make("Frame", { Size = UDim2.fromOffset(14, 14), BorderSizePixel = 0 }, track)
	round(dot, 7)
	draws[key] = function(time)
		local s, i = on[key], TweenInfo.new(time)
		Tween:Create(track, i, { BackgroundColor3 = s and Color3.fromRGB(215, 218, 226) or Color3.fromRGB(48, 48, 54) }):Play()
		Tween:Create(dot, i, { Position = UDim2.fromOffset(s and 18 or 2, 2), BackgroundColor3 = s and Color3.new() or Color3.fromRGB(165, 165, 175) }):Play()
	end
	draws[key](0)
	drag(b, box)
	b.Activated:Connect(function() if not moved then set(key, not on[key]) end end)
end
switch("Show safe path", "path", 0, 0)
switch("Never fall", "solid", 0, 1)
switch("Ignore the rope", "rope", 0, 2)
switch("Auto farm", "farm", 0, 3)
switch("Anti-AFK", "afk", 0, 4)
switch("Anti-grab", "grab", 1, 0)
switch("Anti-fling", "fling", 1, 1)
switch("Anti-jail", "jail", 1, 2)
switch("Take the prize", "prize", 1, 3)
switch("Obby pads", "pads", 1, 4)
switch("Auto aura", "aura", 0, 5)
switch("Money blocks", "blocks", 1, 5)
switch("Rainbow blocks", "rainbow", 0, 6)
switch("Auto pets", "pets", 1, 6)

local fails = {}
local function try(name, f)
	local ok, err = pcall(f)
	if not ok then fails[name] = tostring(err) end
	return ok and err or nil
end
env.GlassPathFails = fails

local STEP = "GlassPathSettle"
pcall(function() Run:UnbindFromRenderStep(STEP) end)
Run:BindToRenderStep(STEP, Enum.RenderPriority.First.Value - 1, settle)
links[#links + 1] = Run.Stepped:Connect(function()
	settle()
	if active("fling") then try("ghost", ghost) end
end)
links[#links + 1] = Run.Heartbeat:Connect(function()
	settle()
	if claw then try("claw", clawHold) return end
	try("guard", guard)
	if active("grab") then try("grab", escapeGrab) end
	if active("jail") and try("jail", leaveJail) then try("lock", pickLock) end
	if active("prize") and not (on.farm and me:GetAttribute("ClaimedEndCarpet")) then try("prize", takePrize) end
	try("pads", padStep)
	if on.farm then try("farm", farmStep) end
	if active("grab") then try("dodge", dodge) end
end)

local Core = game:GetService("CoreGui")
local function clearAsk(show)
	local app = Core:FindFirstChild("AvatarEditorPromptsApp")
	if not app then return end
	for _, o in app:GetDescendants() do
		if o.Name == "Title" and o:IsA("TextLabel") then
			local layer = o:FindFirstAncestorWhichIsA("LayerCollector")
			local visible = show == true or o.Text ~= "Favorite Item"
			if layer and layer.Enabled ~= visible then layer.Enabled = visible end
		end
	end
end

local volumes = {}
pcall(function()
	for _, s in game:GetService("SoundService").Sounds.WinSounds:GetChildren() do
		if s:IsA("Sound") then volumes[s] = s.Volume end
	end
end)
local function stop()
	for s, v in volumes do s.Volume = v end
	alive = false
	pcall(clearAsk, true)
	for _, l in links do l:Disconnect() end
	pcall(function() Run:UnbindFromRenderStep(STEP) end)
	pcall(settle)
	pcall(mute, false)
	pcall(setRope, false)
	folder:Destroy()
	gui:Destroy()
	env.GlassPath = nil
end
env.GlassPath = stop
close.Activated:Connect(stop)

local function clearFlash(o)
	if o.ClassName == "Frame" and o.Parent and o.Parent.Name == "ScreenEffects" and o.BackgroundColor3 == Color3.new(1, 1, 1) and o.Size == UDim2.fromScale(1, 1) then
		o.Visible = false
	end
end
local winAt = -10
local function clearMoney(o)
	if o.Name == "MoneyImg" and o:IsA("GuiObject") and (os.clock() - winAt < 1 or os.clock() - rolledAt < 1.5 or os.clock() - blockAt < 1.5) then o.Visible = false end
end
links[#links + 1] = me.PlayerGui.DescendantAdded:Connect(function(o)
	clearFlash(o)
	clearMoney(o)
end)
links[#links + 1] = Events.VFX.OnClientEvent:Connect(function(kind)
	if kind ~= "Win" then return end
	winAt = os.clock()
	local ui = me.PlayerGui:FindFirstChild("Game")
	for _, o in ui and ui:GetChildren() or {} do clearMoney(o) end
end)
for s in volumes do s.Volume = 0 end

links[#links + 1] = Core.DescendantAdded:Connect(function(o)
	if o.Name == "Title" then clearAsk() task.defer(clearAsk) end
end)

links[#links + 1] = me.Idled:Connect(function()
	if not active("afk") then return end
	local user = game:GetService("VirtualUser")
	user:CaptureController()
	user:ClickButton2(Vector2.zero)
end)

task.spawn(function()
	while alive do
		try("scan", refresh)
		try("ask", clearAsk)
		try("pill", count)
		try("rope", function() setRope(on.rope) end)
		task.wait(0.5)
	end
end)

task.spawn(function()
	while alive do
		if on.aura then
			local done = try("aura", auraStep)
			if done then
				auraNote, auraUntil = done, os.clock() + 10
				set("aura", false)
			elseif fails.aura then task.wait(1) end
			task.wait()
		else task.wait(0.2) end
	end
end)

task.spawn(function()
	while alive do
		local key = on.rainbow and "rainbow" or on.blocks and "blocks"
		if key then
			local done = try("blocks", function() return blockStep(key) end)
			if done and on[key] then
				blockNote, blockAt = done, os.clock()
				set(key, false)
			end
			task.wait()
		else task.wait(0.2) end
	end
end)

links[#links + 1] = Events.PetClaw.OnClientEvent:Connect(function(kind)
	if kind == "Start" and muted and not claw then Events.PetClaw:FireServer("Done") end
end)
task.spawn(function()
	while alive do
		if on.pets then
			local done = try("pets", petStep)
			if done then
				petNote, petUntil = done, os.clock() + 10
				set("pets", false)
			elseif fails.pets then task.wait(1) end
			task.wait()
		else
			if muted then try("mute", function() mute(false) end) end
			task.wait(0.2)
		end
	end
	pcall(mute, false)
end)
