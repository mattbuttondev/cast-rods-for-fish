--[[
	Stages
	The one list of fishing stages, in world order (Workspace.World.Stages "<Name> (Stage N)").

	Start / Length are cast distances in studs, measured along the cast direction (-X) from the
	lobby cast stand (Workspace.World.Lobby["Fishing Zone"].Base, stand at x = -6) to each
	stage's Water part:
		Stage 1 water spans x -8 .. -287  -> Start 2, Length 279
		Stage N water spans 280 studs each after that.
	These match the built world; don't change them to suit the progression curve.

	Progression (Scripts/Progression) reads this list to work out how far through the game a
	player's power puts them. Configs.Creatures.Stages (stage names) is built from it.

	Color is the stage's text colour in the UI (e.g. the power slider's "Lands in"), one distinct
	colour per stage that reads on the dark panels.

	Adding a stage: build it in the world, then append { Id, Name, Start, Length, Color } here
	(and make sure Configs.Progression.Pace has a value for its far boundary).
]]

local Shared = {}

export type Stage = {
	Id: string,
	Name: string,
	Start: number,
	Length: number,
	Color: Color3,
}

Shared.List = {
	{ Id = "fishing_pond", Name = "Fishing Pond", Start = 2, Length = 279, Color = Color3.fromRGB(120, 225, 110) },
	{ Id = "river_valley", Name = "River Valley", Start = 281, Length = 280, Color = Color3.fromRGB(80, 190, 255) },
	{ Id = "tropical_ocean", Name = "Tropical Ocean", Start = 561, Length = 280, Color = Color3.fromRGB(40, 225, 215) },
	{ Id = "coral_reef", Name = "Coral Reef", Start = 841, Length = 280, Color = Color3.fromRGB(255, 130, 150) },
	{ Id = "murky_swamp", Name = "Murky Swamp", Start = 1121, Length = 280, Color = Color3.fromRGB(165, 190, 70) },
	{ Id = "frozen_tundra", Name = "Frozen Tundra", Start = 1401, Length = 280, Color = Color3.fromRGB(190, 235, 255) },
	{ Id = "volcanic_waters", Name = "Volcanic Waters", Start = 1681, Length = 280, Color = Color3.fromRGB(255, 110, 50) },
	{ Id = "prehistoric_world", Name = "Prehistoric World", Start = 1961, Length = 280, Color = Color3.fromRGB(215, 165, 95) },
	{ Id = "ancient_atlantis", Name = "Ancient Atlantis", Start = 2241, Length = 280, Color = Color3.fromRGB(255, 210, 90) },
	{ Id = "the_abyss", Name = "The Abyss", Start = 2521, Length = 280, Color = Color3.fromRGB(160, 115, 255) },
} :: { Stage }

Shared.ById = {} :: { [string]: Stage }
Shared.Names = {} :: { string }
for index, stage in Shared.List do
	Shared.ById[stage.Id] = stage
	Shared.Names[index] = stage.Name
end

return Shared
