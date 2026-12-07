--[[
	RodHook (server)
	Players holding their rod in the lobby can hook each other (see Configs/RodHook).

	Client -> Remotes.RodHook:FireServer(targetPlayer)
	Server checks: attacker is holding the rod (BackRod's "RodHeld"), both alive, both in the
	lobby, within range, neither down / casting / on a training pad, target is outside the tutorial,
	allows hooks and is not immune, attacker off cooldown. Then:
		FireAllClients("Line", attacker, target)   every client draws the line
		FireClient(target, "Fall", pullDirection)   the target's client knocks them over (delayed)
	and the target's character gets RodHooked (while down) and RodHookImmuneUntil, plus a visible
	ForceField through the cooldown after they get up. The rod whip is client-side (each client
	poses the hooker's arm), the fall waits until the line has reached the target.
]]

local Local = {}
local Shared = {}

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(ReplicatedStorage:WaitForChild("Data"))
local Config = require(ReplicatedStorage:WaitForChild("Configs"):WaitForChild("RodHook"))
local TutorialGate = require(ReplicatedStorage:WaitForChild("Scripts"):WaitForChild("TutorialGate"))

local RANGE_SLACK = 8 -- the server sees roots a little behind the clients

Local.LastHook = {} :: { [Player]: number }
Local.Remote = nil :: RemoteEvent?

function Local.Root(character: Model?): BasePart?
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

function Local.Alive(character: Model?): boolean
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

function Local.Busy(player: Player, character: Model): boolean
	return player:GetAttribute("Casting") == true or character:GetAttribute("PadSession") ~= nil
end

-- Forcefield on the character from when they get up until they can be hooked again. Taken off
-- early if they start a cast (casters are hidden from everyone, CastHiding).
function Local.ShieldDuringCooldown(player: Player, character: Model)
	local old = character:FindFirstChild(Config.FORCEFIELD_NAME)
	if old then
		old:Destroy()
	end
	local field = Instance.new("ForceField")
	field.Name = Config.FORCEFIELD_NAME
	field.Visible = true
	field.Parent = character
	local casting
	casting = player:GetAttributeChangedSignal("Casting"):Connect(function()
		if player:GetAttribute("Casting") == true then
			field:Destroy()
		end
	end)
	task.delay(Config.ImmuneTime, function()
		casting:Disconnect()
		field:Destroy()
	end)
end

function Local.OnHook(player: Player, target: any)
	if typeof(target) ~= "Instance" or not target:IsA("Player") or target == player then
		return
	end
	local now = os.clock()
	if now - (Local.LastHook[player] or 0) < Config.Cooldown then
		return
	end

	local targetData = Data.server[target]
	if not targetData or targetData.preventPlayerHooks() or TutorialGate.InTutorial(target) then
		return
	end

	local character, targetCharacter = player.Character, target.Character
	if not character or not targetCharacter then
		return
	end
	if character:GetAttribute("RodHeld") ~= true then
		return
	end
	if not Local.Alive(character) or not Local.Alive(targetCharacter) then
		return
	end
	if Local.Busy(player, character) or Local.Busy(target, targetCharacter) then
		return
	end
	if character:GetAttribute(Config.HOOKED_ATTR) == true or Config.Immune(targetCharacter) then
		return
	end
	local root, targetRoot = Local.Root(character), Local.Root(targetCharacter)
	if not root or not targetRoot then
		return
	end
	if not Config.InLobby(root.Position) or not Config.InLobby(targetRoot.Position) then
		return
	end
	local offset = root.Position - targetRoot.Position
	if offset.Magnitude > Config.Range + RANGE_SLACK then
		return
	end

	Local.LastHook[player] = now
	local flat = Vector3.new(offset.X, 0, offset.Z)
	local pull = if flat.Magnitude > 0.01 then flat.Unit else -targetRoot.CFrame.LookVector

	targetCharacter:SetAttribute(Config.HOOKED_ATTR, true)
	targetCharacter:SetAttribute(
		Config.IMMUNE_ATTR,
		workspace:GetServerTimeNow() + Config.WhipSnap + Config.LineTravel + Config.FallTime + Config.ImmuneTime
	)
	-- Every client plays the whip and line; the target falls when the line reaches them.
	local remote = Local.Remote :: RemoteEvent
	remote:FireAllClients("Line", player, target)
	local reach = Config.WhipSnap + Config.LineTravel
	task.delay(reach, function()
		if target.Parent and target.Character == targetCharacter then
			remote:FireClient(target, "Fall", pull)
		end
	end)
	task.delay(reach + Config.FallTime, function()
		if targetCharacter.Parent then
			targetCharacter:SetAttribute(Config.HOOKED_ATTR, nil)
			Local.ShieldDuringCooldown(target, targetCharacter)
		end
	end)
end

function Shared.OnStart()
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotes then
		remotes = Instance.new("Folder")
		remotes.Name = "Remotes"
		remotes.Parent = ReplicatedStorage
	end
	local remote = remotes:FindFirstChild("RodHook")
	if not (remote and remote:IsA("RemoteEvent")) then
		if remote then
			remote:Destroy()
		end
		remote = Instance.new("RemoteEvent")
		remote.Name = "RodHook"
		remote.Parent = remotes
	end
	Local.Remote = remote
	remote.OnServerEvent:Connect(Local.OnHook)

	Players.PlayerRemoving:Connect(function(player)
		Local.LastHook[player] = nil
	end)
end

return Shared
