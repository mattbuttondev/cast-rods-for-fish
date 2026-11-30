--[[
	TrainingPads (server)
	Players can only train on their own plot's pad. A client asks to "Enter" a pad it is
	standing on (with a session number); the server checks ownership and position, puts the
	root on the pad facing the pond and sets the character's PadTarget (pond point) and
	PadSession (that number) attributes. Every client plays the fishing loop for characters
	with PadTarget; the owner's client only counts itself attached once PadSession matches
	its latest request, so a stale reply can't confuse it.
	"Leave" (the player jumped or pressed STOP), drifting off the pad, dying or respawning clears it.
	"Bonus" (tapped the pop-up x2 button) pays XpFor(tier) * BonusTicks once, no more often than
	BonusMinGap seconds. Every XP gain is sent back to the player for the "+XP" pop-ups:
	("Xp", xp) for each training tick, ("Bonus", xp) for a tap bonus.
	While attached, the player earns Configs.TrainingZones.XpFor(zone tier) XP every
	XpInterval seconds, paid by the server's clock through Leveling.AwardXp (multipliers,
	validation, level-ups). Clients only ask to Enter/Leave; they never send XP.
]]

local Local = {}
local Shared = {}
local TutorialGate = require(game:GetService("ReplicatedStorage"):WaitForChild("Scripts"):WaitForChild("TutorialGate"))

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TrainingPadSpots = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("TrainingPadSpots"))
local Leveling = require(script.Parent:WaitForChild("Leveling"))
local TrainingZonesConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("TrainingZones"))

local TARGET_ATTRIBUTE = "PadTarget"
local SESSION_ATTRIBUTE = "PadSession"
local BONUS_UNTIL_ATTRIBUTE = "PadBonusUntil"
local BONUS_EFFECT_DURATION = 0.75
local ENTER_COOLDOWN = 0.2 -- the client re-sends every 0.5s while waiting
local ENTER_MARGIN = 3 -- slack for latency (the server sees the root a little behind the client)
local DRIFT_LIMIT = 6 -- further than this from the stand (teleported, flung) and the pad is freed

Local.Occupant = {} :: { [Instance]: Player } -- pad key (plot) -> player on it
Local.OnPad = {} :: { [Player]: { key: Instance, stand: Vector3, nextXpAt: number, lastBonus: number } }
Local.LastEnter = {} :: { [Player]: number }

function Local.Clear(player: Player)
	local entry = Local.OnPad[player]
	if entry then
		if Local.Occupant[entry.key] == player then
			Local.Occupant[entry.key] = nil
		end
		Local.OnPad[player] = nil
	end
	local character = player.Character
	if character then
		character:SetAttribute(TARGET_ATTRIBUTE, nil)
		character:SetAttribute(SESSION_ATTRIBUTE, nil)
		character:SetAttribute(BONUS_UNTIL_ATTRIBUTE, nil)
	end
end

function Local.Enter(player: Player, pad: any, session: any)
	if typeof(pad) ~= "Instance" or not pad:IsA("BasePart") or typeof(session) ~= "number" then
		return
	end
	if not CollectionService:HasTag(pad, TrainingPadSpots.TAG) or not pad:IsDescendantOf(workspace) then
		return
	end
	if not TrainingPadSpots.IsOwner(pad, player.UserId) then
		return -- not their plot
	end
	local now = os.clock()
	if Local.LastEnter[player] and now - Local.LastEnter[player] < ENTER_COOLDOWN then
		return
	end
	Local.LastEnter[player] = now

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or not root:IsA("BasePart") or humanoid.Health <= 0 then
		return
	end
	if not TrainingPadSpots.IsOn(pad, root.Position, ENTER_MARGIN) then
		return
	end
	local key = TrainingPadSpots.GetKey(pad)
	if not key then
		return
	end

	Local.Clear(player)
	local hip = humanoid.HipHeight + root.Size.Y / 2
	local stand = TrainingPadSpots.GetStand(pad, hip)
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	root.CFrame = stand
	Local.Occupant[key] = player
	Local.OnPad[player] = {
		key = key,
		stand = stand.Position,
		nextXpAt = os.clock() + Local.XpInterval(),
		lastBonus = os.clock(),
	}
	character:SetAttribute(TARGET_ATTRIBUTE, TrainingPadSpots.GetTarget(pad))
	character:SetAttribute(SESSION_ATTRIBUTE, session)
end

function Local.XpInterval(): number
	local interval = TrainingZonesConfig.XpInterval
	return if typeof(interval) == "number" and interval > 0.05 then interval else 1
end

-- XP (and any level-ups) go through Leveling, which applies multipliers and validates.
function Local.AwardXp(player: Player, amount: number)
	local awarded = Leveling.AwardXp(player, amount)
	if awarded > 0 and Local.Remote then
		Local.Remote:FireClient(player, "Xp", awarded)
	end
end

-- The tap bonus: only while on the pad, and rate-limited by the server's clock.
function Local.Bonus(player: Player)
	local entry = Local.OnPad[player]
	if not entry then
		return
	end
	local now = os.clock()
	local gap = TrainingZonesConfig.BonusMinGap
	if typeof(gap) ~= "number" then
		gap = 2.5
	end
	if now - entry.lastBonus < gap then
		return
	end
	entry.lastBonus = now
	local ticks = TrainingZonesConfig.BonusTicks
	local base = TrainingZonesConfig.XpFor(entry.key:GetAttribute("ZoneTier")) * (if typeof(ticks) == "number" then ticks else 1)
	local awarded = Leveling.AwardXp(player, base)
	if awarded > 0 then
		local character = player.Character
		if character then
			character:SetAttribute(BONUS_UNTIL_ATTRIBUTE, workspace:GetServerTimeNow() + BONUS_EFFECT_DURATION)
		end
		if Local.Remote then
			Local.Remote:FireClient(player, "Bonus", awarded)
		end
	end
end

function Local.OnRequest(player: Player, action: any, pad: any, session: any)
	if action == "Enter" then
		-- During the tutorial the pad is only for its training steps (the client shows the error).
		if TutorialGate.Allowed("Training", player) then
			Local.Enter(player, pad, session)
		end
	elseif action == "Leave" then
		Local.Clear(player)
	elseif action == "Bonus" then
		Local.Bonus(player)
	end
end

function Local.EnsureRemote(): RemoteEvent
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotes then
		remotes = Instance.new("Folder")
		remotes.Name = "Remotes"
		remotes.Parent = ReplicatedStorage
	end
	local remote = remotes:FindFirstChild("TrainingPad")
	if remote and remote:IsA("RemoteEvent") then
		return remote
	end
	if remote then
		remote:Destroy()
	end
	remote = Instance.new("RemoteEvent")
	remote.Name = "TrainingPad"
	remote.Parent = remotes
	return remote
end

function Local.Hook(player: Player)
	player.CharacterRemoving:Connect(function()
		Local.Clear(player)
	end)
	player.CharacterAdded:Connect(function(character)
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid and humanoid:IsA("Humanoid") then
			humanoid.Died:Connect(function()
				Local.Clear(player)
			end)
		end
	end)
end

function Shared.OnStart()
	Local.Remote = Local.EnsureRemote()
	Local.Remote.OnServerEvent:Connect(Local.OnRequest)

	Players.PlayerAdded:Connect(Local.Hook)
	for _, player in Players:GetPlayers() do
		Local.Hook(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		Local.Clear(player)
		Local.LastEnter[player] = nil
	end)

	-- Each tick: free pads whose player has been moved well away (or lost the plot), and pay
	-- XP to everyone still training, once per full interval on the pad.
	task.spawn(function()
		while true do
			task.wait(1 / 30)
			local now = os.clock()
			for player, entry in Local.OnPad do
				local character = player.Character
				local root = character and character:FindFirstChild("HumanoidRootPart")
				local owns = entry.key:GetAttribute("OwnerUserId") == player.UserId
				if
					not owns
					or not root
					or not root:IsA("BasePart")
					or (root.Position - entry.stand).Magnitude > DRIFT_LIMIT
				then
					Local.Clear(player)
				elseif now >= entry.nextXpAt then
					entry.nextXpAt += Local.XpInterval()
					Local.AwardXp(player, TrainingZonesConfig.XpFor(entry.key:GetAttribute("ZoneTier")))
				end
			end
		end
	end)
end

return Shared
