--[[
	Codes config
	Codes typed into MainGui.MainFrame.ShopFrame's CodesFrame (Controllers/Codes ->
	Remotes.RedeemCode -> Services/Codes). Matching ignores case and spaces. Each code can be
	redeemed once per player (Data.redeemedCodes).

		Title       Configs.Titles id the code unlocks on the overhead name tag
		Message     shown when it's redeemed
		Repeatable  true: can be redeemed any number of times and is never saved (test codes)
]]

local Shared = {}

Shared.Codes = {
	OG5000 = {
		Title = "OG",
		Message = "Code redeemed! You're an OG now!",
	},
	-- Test code: gives nothing, just shows the success banner (and its sound). Remove before
	-- release if you don't want players to find it.
	TEST123 = {
		Message = "Test code redeemed!",
		Repeatable = true,
	},
}

return Shared
