--[[
	Rods
	Fishing rods a player can own; one is equipped at a time. The equipped rod is slung on the
	player's back (Services/BackRod) and is the one cast with (Scripts/FishingCast). The server
	(Services/Rods) mirrors the equipped Id onto the character as the "Rod" attribute.

	Models live in ReplicatedStorage.Assets.Models: the starter is Models.FishingRod, the others
	Models.Rods.<Id>. Every rod model follows the same layout: PrimaryPart "Grip" (held in the
	hand) with a "LineAttachment" at the tip, the rod running along the Grip's -Z, the reel
	hanging off its -Y, all parts unanchored, massless and welded to the Grip.

	The Fishing Shop reads prices and luck here. Profiles keep the rod IDs when a rod is purchased.
]]

export type Rod = {
	Id: string,
	Name: string,
	Order: number,
	Price: number,
	Rarity: string,
	Luck: number,
}

local Shared = {}

Shared.Default = "Basic"

Shared.List = {
	{ Id = "Basic", Name = "Basic Rod", Order = 1, Rarity = "Common", Price = 0, Luck = 0 },
	{ Id = "Bamboo", Name = "Bamboo Rod", Order = 2, Rarity = "Uncommon", Price = 40e6, Luck = 1 },
	{ Id = "Carbon", Name = "Lily Pad Rod", Order = 3, Rarity = "Rare", Price = 200e12, Luck = 2 },
	{ Id = "Golden", Name = "Toadstool Rod", Order = 4, Rarity = "Epic", Price = 50e18, Luck = 3 },
	{ Id = "Titanium", Name = "Moonvine Rod", Order = 5, Rarity = "Legendary", Price = 100e21, Luck = 4 },
} :: { Rod }

local byId: { [string]: Rod } = {}
for _, rod in Shared.List do
	byId[rod.Id] = rod
end

function Shared.Get(id: any): Rod?
	return if typeof(id) == "string" then byId[id] else nil
end

-- Extra catch rolls granted by the equipped rod.
function Shared.ExtraLuckOf(id: any): number
	local rod = Shared.Get(id)
	return if rod then rod.Luck else 0
end

-- The model to clone for a rod Id (unknown / missing ids fall back to the starter rod).
function Shared.Template(id: any): Model
	local models = game:GetService("ReplicatedStorage"):WaitForChild("Assets"):WaitForChild("Models")
	if Shared.Get(id) and id ~= Shared.Default then
		local folder = models:FindFirstChild("Rods")
		local model = folder and folder:FindFirstChild(id)
		if model then
			return model
		end
	end
	return models:WaitForChild("FishingRod")
end

return Shared
