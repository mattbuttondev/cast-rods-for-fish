--[[
	TrainingPads (server)
	Players can only train on their own plot's pad. A client asks to "Enter" a pad it is
	standing on (with a session number); the server checks ownership and position, puts the
	root on the pad facing the pond and sets the character's PadTarget (pond point) and
	PadSession (that number) attributes. Every client plays the fishing loop for characters
	with PadTarget; the owner's client only counts itself attached once PadSession matches
	its latest request, so a stale reply can't confuse it.
	"Leave" (the player jumped or pressed STOP), drifting off the pad, dying or respawning clears it.
	The server opens and expires each bonus prompt and accepts one matching claim.
	While attached, the player earns Configs.TrainingZones.XpFor(zone tier) XP every
	XpInterval seconds, paid by the server's clock through Leveling.AwardXp (multipliers,
	validation, level-ups). Clients never send XP.
]]

local Local = {}
local Shared = {}
local TutorialGate = require(game:GetService("ReplicatedStorage"):WaitForChild("Scripts"):WaitForChild("TutorialGate"))

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local TrainingPadSpots = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("TrainingPadSpots"))
local Leveling = require(script.Parent:WaitForChild("Leveling"))
local GlobalEffects = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("GlobalEffects"))
local TrainingZonesConfig = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("TrainingZones"))

local TARGET_ATTRIBUTE = "PadTarget"
local SESSION_ATTRIBUTE = "PadSession"
local BONUS_UNTIL_ATTRIBUTE = "PadBonusUntil"
local BONUS_WINDOW_ATTRIBUTE = "PadBonusWindow"
local BONUS_EFFECT_DURATION = 0.75
local ENTER_COOLDOWN = 0.2 -- the client re-sends every 0.5s while waiting
local ENTER_MARGIN = 3 -- slack for latency (the server sees the root a little behind the client)
local DRIFT_LIMIT = 6 -- further than this from the stand (teleported, flung) and the pad is freed
local TRANSFER_RETRY_DELAY = 30
local MIN_SERVER_TIME_BEFORE_TRANSFER = TrainingZonesConfig.IdleTransferAfter - 60

Local.Occupant = {} :: { [Instance]: Player } -- pad key (plot) -> player on it
type TrainingSession = {
	key: Instance,
	stand: Vector3,
	nextXpAt: number,
	nextBonusAt: number,
	bonusUntil: number?,
}
Local.OnPad = {} :: { [Player]: TrainingSession }
Local.LastEnter = {} :: { [Player]: number }
Local.JoinedAt = {} :: { [Player]: number }
Local.LastTransfer = {} :: { [Player]: number }
Local.Transferring = {} :: { [Player]: string }
Local.ResumeCharacter = {} :: { [Player]: Model }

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
		character:SetAttribute(BONUS_WINDOW_ATTRIBUTE, nil)
	end
end

function Local.Enter(player: Player, pad: any, session: number, resume: boolean?): boolean
	if typeof(pad) ~= "Instance" or not pad:IsA("BasePart") then
		return false
	end
	if not CollectionService:HasTag(pad, TrainingPadSpots.TAG) or not pad:IsDescendantOf(workspace) then
		return false
	end
	if not TrainingPadSpots.IsOwner(pad, player.UserId) then
		return false -- not their plot
	end
	local now = os.clock()
	if Local.LastEnter[player] and now - Local.LastEnter[player] < ENTER_COOLDOWN then
		return false
	end
	Local.LastEnter[player] = now

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not humanoid or not root or not root:IsA("BasePart") or humanoid.Health <= 0 then
		return false
	end
	if not resume and not TrainingPadSpots.IsOn(pad, root.Position, ENTER_MARGIN) then
		return false
	end
	local key = TrainingPadSpots.GetKey(pad)
	if not key then
		return false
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
		nextXpAt = now + Local.XpInterval(),
		nextBonusAt = workspace:GetServerTimeNow() + Local.BonusDelay(),
	}
	character:SetAttribute(TARGET_ATTRIBUTE, TrainingPadSpots.GetTarget(pad))
	character:SetAttribute(SESSION_ATTRIBUTE, session)
	return true
end

function Local.XpInterval(): number
	local interval = TrainingZonesConfig.XpInterval
	return if typeof(interval) == "number" and interval > 0.05 then interval else 1
end

-- XP (and any level-ups) go through Leveling, which applies multipliers and validates.
function Local.AwardXp(player: Player, amount: number)
	local awarded = Leveling.AwardXp(player, amount * GlobalEffects.GetMultiplier("Power"))
	if awarded > 0 and Local.Remote then
		Local.Remote:FireClient(player, "Xp", awarded)
	end
end

function Local.BonusDelay(): number
	local low = math.max(TrainingZonesConfig.BonusDelayMin, TrainingZonesConfig.BonusMinGap)
	local high = math.max(low, TrainingZonesConfig.BonusDelayMax)
	return low + math.random() * (high - low)
end

function Local.TrainingCharacter(player: Player, entry: TrainingSession): Model?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0
		or entry.key:GetAttribute("OwnerUserId") ~= player.UserId
		or not ((root.Position - entry.stand).Magnitude <= DRIFT_LIMIT)
	then
		return nil
	end
	return character
end

function Local.TransferIdlePlayer(player: Player, idleSeconds: any)
	if RunService:IsStudio() or typeof(idleSeconds) ~= "number"
		or not (idleSeconds >= TrainingZonesConfig.IdleTransferAfter and idleSeconds < 20 * 60)
		or Local.Transferring[player]
	then
		return
	end

	local joinedAt = Local.JoinedAt[player]
	local now = os.clock()
	-- Idle duration comes from the client. Bound it by time observed on this server.
	if not joinedAt or now - joinedAt < MIN_SERVER_TIME_BEFORE_TRANSFER
		or now - (Local.LastTransfer[player] or -math.huge) < TRANSFER_RETRY_DELAY
	then
		return
	end

	local options = Instance.new("TeleportOptions")
	local reservedServerId = HttpService:GenerateGUID(false)
	options.ReservedServerId = reservedServerId
	local entry = Local.OnPad[player]
	if entry and Local.TrainingCharacter(player, entry) then
		options:SetTeleportData({ ResumeTraining = true })
	end
	Local.LastTransfer[player] = now
	Local.Transferring[player] = reservedServerId
	local ok, err = pcall(TeleportService.TeleportAsync, TeleportService, game.PlaceId, { player }, options)
	if not ok and Local.Transferring[player] == reservedServerId then
		Local.Transferring[player] = nil
		warn("[TrainingPads] Idle transfer failed:", err)
	end
end

-- Called by the plot spawn path after ownership and the training zone have been set.
function Shared.ResumeAtSpawn(player: Player, character: Model, plot: Model): boolean
	local resumed = Local.ResumeCharacter[player]
	if resumed then
		return resumed == character and Local.OnPad[player] ~= nil
	end
	local join = player:GetJoinData()
	local payload = join.TeleportData
	if join.SourceGameId ~= game.GameId or join.SourcePlaceId ~= game.PlaceId
		or typeof(payload) ~= "table" or payload.ResumeTraining ~= true
	then
		return false
	end

	-- Consider the transfer once so future respawns use the normal plot spawn.
	Local.ResumeCharacter[player] = character
	local zone = plot:FindFirstChild("TrainingZone")
	if not zone or not TutorialGate.Allowed("Training", player) then
		return false
	end
	for _, pad in CollectionService:GetTagged(TrainingPadSpots.TAG) do
		if pad:IsDescendantOf(zone) and Local.Enter(player, pad, TrainingZonesConfig.ResumedPadSession, true) then
			return true
		end
	end
	return false
end

function Local.CloseBonus(character: Model, entry: TrainingSession, now: number)
	entry.bonusUntil = nil
	entry.nextBonusAt = now + Local.BonusDelay()
	character:SetAttribute(BONUS_WINDOW_ATTRIBUTE, nil)
end

function Local.Bonus(player: Player, window: any)
	local entry = Local.OnPad[player]
	local now = workspace:GetServerTimeNow()
	if not entry or not entry.bonusUntil or window ~= entry.bonusUntil or now >= entry.bonusUntil then
		return
	end
	local character = Local.TrainingCharacter(player, entry)
	if not character then
		Local.Clear(player)
		return
	end
	Local.CloseBonus(character, entry, now)
	local base = TrainingZonesConfig.XpFor(entry.key:GetAttribute("ZoneTier")) * TrainingZonesConfig.BonusTicks
	local awarded = Leveling.AwardXp(player, base * GlobalEffects.GetMultiplier("Power"))
	if awarded > 0 then
		character:SetAttribute(BONUS_UNTIL_ATTRIBUTE, now + BONUS_EFFECT_DURATION)
		Local.Remote:FireClient(player, "Bonus", awarded)
	end
end

function Local.OnRequest(player: Player, action: any, pad: any, session: any)
	if action == "Enter" then
		-- During the tutorial the pad is only for its training steps (the client shows the error).
		if typeof(session) == "number" and session > 0 and TutorialGate.Allowed("Training", player) then
			Local.Enter(player, pad, session)
		end
	elseif action == "Leave" then
		Local.Clear(player)
	elseif action == "Bonus" then
		Local.Bonus(player, pad)
	elseif action == "IdleTransfer" then
		Local.TransferIdlePlayer(player, pad)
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
	Local.JoinedAt[player] = Local.JoinedAt[player] or os.clock()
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
	TeleportService.TeleportInitFailed:Connect(function(player, _, message, placeId, options)
		local pending = Local.Transferring[player]
		if pending and placeId == game.PlaceId and options.ReservedServerId == pending then
			Local.Transferring[player] = nil
			warn("[TrainingPads] Idle transfer failed:", message)
		end
	end)

	Players.PlayerAdded:Connect(Local.Hook)
	for _, player in Players:GetPlayers() do
		Local.Hook(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		Local.Clear(player)
		Local.LastEnter[player] = nil
		Local.JoinedAt[player] = nil
		Local.LastTransfer[player] = nil
		Local.Transferring[player] = nil
		Local.ResumeCharacter[player] = nil
	end)

	-- Each tick: free pads whose player has been moved well away (or lost the plot), and pay
	-- XP to everyone still training, once per full interval on the pad.
	task.spawn(function()
		while true do
			task.wait(1 / 30)
			local now = os.clock()
			local serverNow = workspace:GetServerTimeNow()
			for player, entry in Local.OnPad do
				local character = Local.TrainingCharacter(player, entry)
				if not character then
					Local.Clear(player)
					continue
				end
				if now >= entry.nextXpAt then
					entry.nextXpAt += Local.XpInterval()
					Local.AwardXp(player, TrainingZonesConfig.XpFor(entry.key:GetAttribute("ZoneTier")))
				end
				if entry.bonusUntil then
					if serverNow >= entry.bonusUntil then
						Local.CloseBonus(character, entry, serverNow)
					end
				elseif serverNow >= entry.nextBonusAt then
					local expiresAt = serverNow + TrainingZonesConfig.BonusShowTime
					entry.bonusUntil = expiresAt
					character:SetAttribute(BONUS_WINDOW_ATTRIBUTE, expiresAt)
				end
			end
		end
	end)
end

return Shared
