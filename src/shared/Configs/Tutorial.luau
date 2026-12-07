--[[
	Tutorial (shared config)
	New-player onboarding, run by Controllers/Tutorial (client) and Services/Tutorial (server).
	Player data `tutorialStep` is the step the player is on (1 = first step; 0 = not set yet,
	only seen on a save's first load after the tutorial was added). Finishing the last step sets
	it to `Complete`.
	`Complete` also marks players who never need the tutorial: saves from before it existed that
	have already caught something (Data.luau).

	Steps (who finishes them):
		1 FirstCatch    walk to the fishing zone and cast            FishingServer: catch recorded
		2 PlaceAnimal   place the animal anywhere on your plot        Services/Tutorial: an animal on
		                (back to 1 if no animal is left to place)     the plot
		3 BuyZone       buy the training zone (plot floor button)    Services/Tutorial: zoneTier >= 1
		4 StepOnZone    step on the training zone                     Services/Tutorial: on the pad
		5 ReachLevel    reach level `TargetLevel`                     Services/Tutorial: level
		6 PressStop     press STOP (leave the pad)                    Services/Tutorial: off the pad
		7 BuyBait       buy the next bait at the booth                Services/Tutorial: owns a 2nd bait
		8 ThrowAgain    go back to the fishing zone and throw         FishingServer: cast -> Complete

	While the tutorial is running (step 1 .. Complete - 1) every other action is blocked with
	`BlockedMessage` (Scripts/TutorialGate), except the actions listed in `Allowed` for the steps
	that need them.
]]

return {
	Complete = 1000,
	SpawnPoseAttribute = "TutorialSpawnPose",

	Steps = {
		FirstCatch = 1,
		PlaceAnimal = 2,
		BuyZone = 3,
		StepOnZone = 4,
		ReachLevel = 5,
		PressStop = 6,
		BuyBait = 7,
		ThrowAgain = 8,
	},
	LastStep = 8,

	TargetLevel = 5, -- step 5

	-- Pinned message (MessagesGui.MessageFrame.GenericMessage) shown during a step.
	Messages = {
		[1] = "Go to fishing zone",
		[2] = "Place your animal",
		[3] = "Buy a training zone",
		[4] = "Step on the training zone",
		[5] = "Reach Level 5",
		[6] = "Press STOP",
		[7] = "Buy new bait",
		[8] = "Cast Again",
	},

	BlockedMessage = "You must complete the tutorial first",

	-- Gated actions (Scripts/TutorialGate) -> the steps they're allowed in during the tutorial.
	-- Anything not listed is blocked until the tutorial is complete.
	--	Fishing      planting on a fishing zone (the power meter)
	--	PlotMenu     opening the plot menu (step 2: its Equip button places the animal)
	--	PlacePet     placing an animal on the plot
	--	ZoneUpgrade  the training zone floor button
	--	BaitShop     opening the bait booth / buying and equipping bait
	--	Training     getting on the training pad
	-- Always blocked during the tutorial: Shop (and Support), Index, SellShop, Sell (any
	-- selling), PlotUpgrade, Codes, PowerSlider, RainbowWorm, PickupPet, EquipBest.
	Allowed = {
		Fishing = { 1, 8 },
		PlotMenu = { 2 },
		PlacePet = { 2, 3, 4, 5, 6, 7, 8 },
		ZoneUpgrade = { 3 },
		Training = { 4, 5, 6 },
		BaitShop = { 7, 8 },
	},

	-- The yellow chevron, pointing right in the image (rotated in code to point elsewhere).
	ChevronImage = "rbxassetid://92846306017038",
}
