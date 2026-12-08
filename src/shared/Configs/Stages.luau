--[[
	Stages
	The one list of fishing stages, in world order (Workspace.World.Stages "<Name> (Stage N)").

	Start / Length are cast distances in studs, measured along the cast direction (-X) from the
	lobby cast stand (Workspace.World.Lobby["Fishing Zone"].Base, stand at x = -6) to each
	stage's Water part:
		Stage 1 water spans x -8 .. -287  -> Start 2, Length 279
		Stage N water spans 280 studs each after that.
	These match the built world; don't change them to suit the progression curve.

	PowerStart / PowerLength: where the stage sits in THROW POWER, copying the lane of Throw Food
	For Animals area for area (Forest 5-173, Savanna 173-341 ... Deep Waters 1755-2045: 168 studs for
	the first five areas, then 190, 215, 240, 265, 290; derived from the level that reaches each
	area). Power (18 at level 1, +5 a level, +20 for a perfect meter) is placed in a stage by these,
	and that same fraction of the stage is where the cast lands in the world (Start / Length). So a
	level reaches the same point of a stage as in that game while the world keeps its 280-stud
	stages, and XP per level (Scripts/Progression) matches too.

	Progression (Scripts/Progression) reads this list to work out how far through the game a
	player's power puts them. Configs.Creatures.Stages (stage names) is built from it.

	Color is the stage's text colour in the UI (e.g. the power slider's "Lands in"), one distinct
	colour per stage that reads on the dark panels.

	Adding a stage: build it in the world, then append { Id, Name, Start, Length, PowerStart,
	PowerLength, Color } here
	(and make sure Configs.Progression.Pace has a value for its far boundary).

	Lunar Lagoon (Stage 11) was added 2026-12-04 with its 8 creatures. PowerStart 2045 follows on
	from The Abyss; PowerLength 315 continues the +25 step of the later lanes (190, 215 ... 290).

	Future Falls (Stage 12, water x -3367 .. -3087) was added 2026-12-04 with its 8 cyber creatures;
	PowerStart 2360 follows Lunar Lagoon and PowerLength 340 continues the +25 step.

	Stages 13-15 (Viking Fjords, Pirates Paradise, Samurai Springs; water x -3647 .. -4207, 280 each)
	were built in the world 2026-12-08 and got their 8 creatures each the same day. PowerStart follows
	on from Future Falls; PowerLength continues the +25 step (365, 390, 415).
]]

local Shared = {}

export type Stage = {
	Id: string,
	Name: string,
	Start: number,
	Length: number,
	PowerStart: number?,
	PowerLength: number?,
	Color: Color3,
}

Shared.List = {
	{ Id = "fishing_pond", Name = "Fishing Pond", Start = 2, Length = 279, PowerStart = 5, PowerLength = 168, Color = Color3.fromRGB(120, 225, 110) },
	{ Id = "river_valley", Name = "River Valley", Start = 281, Length = 280, PowerStart = 173, PowerLength = 168, Color = Color3.fromRGB(80, 190, 255) },
	{ Id = "tropical_ocean", Name = "Tropical Ocean", Start = 561, Length = 280, PowerStart = 341, PowerLength = 168, Color = Color3.fromRGB(40, 225, 215) },
	{ Id = "coral_reef", Name = "Coral Reef", Start = 841, Length = 280, PowerStart = 509, PowerLength = 168, Color = Color3.fromRGB(255, 130, 150) },
	{ Id = "murky_swamp", Name = "Murky Swamp", Start = 1121, Length = 280, PowerStart = 677, PowerLength = 168, Color = Color3.fromRGB(165, 190, 70) },
	{ Id = "frozen_tundra", Name = "Frozen Tundra", Start = 1401, Length = 280, PowerStart = 845, PowerLength = 190, Color = Color3.fromRGB(190, 235, 255) },
	{ Id = "volcanic_waters", Name = "Volcanic Waters", Start = 1681, Length = 280, PowerStart = 1035, PowerLength = 215, Color = Color3.fromRGB(255, 110, 50) },
	{ Id = "prehistoric_world", Name = "Prehistoric World", Start = 1961, Length = 280, PowerStart = 1250, PowerLength = 240, Color = Color3.fromRGB(215, 165, 95) },
	{ Id = "ancient_atlantis", Name = "Ancient Atlantis", Start = 2241, Length = 280, PowerStart = 1490, PowerLength = 265, Color = Color3.fromRGB(255, 210, 90) },
	{ Id = "the_abyss", Name = "The Abyss", Start = 2521, Length = 280, PowerStart = 1755, PowerLength = 290, Color = Color3.fromRGB(160, 115, 255) },
	{ Id = "lunar_lagoon", Name = "Lunar Lagoon", Start = 2801, Length = 280, PowerStart = 2045, PowerLength = 315, Color = Color3.fromRGB(110, 240, 200) },
	{ Id = "future_falls", Name = "Future Falls", Start = 3081, Length = 280, PowerStart = 2360, PowerLength = 340, Color = Color3.fromRGB(255, 150, 50) },
	{ Id = "viking_fjords", Name = "Viking Fjords", Start = 3361, Length = 280, PowerStart = 2700, PowerLength = 365, Color = Color3.fromRGB(140, 160, 255) },
	{ Id = "pirates_paradise", Name = "Pirates Paradise", Start = 3641, Length = 280, PowerStart = 3065, PowerLength = 390, Color = Color3.fromRGB(250, 240, 120) },
	{ Id = "samurai_springs", Name = "Samurai Springs", Start = 3921, Length = 280, PowerStart = 3455, PowerLength = 415, Color = Color3.fromRGB(255, 120, 220) },
} :: { Stage }

Shared.ById = {} :: { [string]: Stage }
Shared.Names = {} :: { string }
for index, stage in Shared.List do
	Shared.ById[stage.Id] = stage
	Shared.Names[index] = stage.Name
end

return Shared
