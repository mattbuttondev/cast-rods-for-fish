--[[
	UiSounds (client)
	The game's shared interface sounds, played non-positionally through the SFX sound group (so
	the Settings SFX slider applies).

		UiSounds.Play("Purchase")   cash coming in: Robux products, offline earnings, "Sold for $X!" banners
		UiSounds.Play("Error")      red error banners (Scripts/Notify)
		UiSounds.Play("Success")    green success banners (Scripts/Notify), a soft bubble pop, e.g.
		                            "Bought X!" for baits ("Sold for $X!" banners play Purchase instead)
		UiSounds.Play("Announce")   announcement banners (Scripts/Notify.Announce: new bait / zone / plot)
		UiSounds.Play("CatchBannerWhoosh" / "CatchBannerChime")   lucky catch announcement cue
		UiSounds.Play("Reminder")   the offline earnings reminder announcement
		UiSounds.Play("LuckBoost" / "CashBoost" / "PowerBoost" / "WormGift")
		                            effect announcements (admin boosts, rainbow worm gifts; Scripts/Notify)
		UiSounds.Play("Tick", pitch) one tick of a counting-up number (Welcome Back earnings);
		                            pitch multiplies the speed so a count can rise as it goes
		UiSounds.Play("MoneyLand", pitch) a flying money icon landing in the cash stat (Scripts/MoneyFly)
		UiSounds.Play("WormUse")    using a rainbow worm (the Luck Claimed badge pops in)
		UiSounds.Play("WormRise")   the power meter sliding up to a rainbow worm's boosted power

	A name with no sound id is silent. The same sound asked for again within COOLDOWN seconds
	plays once (a burst of banners, two scripts reacting to one purchase).

	All the sounds are created and preloaded as soon as this module is first required, so the
	first one of a session isn't late or silent while it downloads.
]]

local UiSounds = {}

local ContentProvider = game:GetService("ContentProvider")
local SoundService = game:GetService("SoundService")

-- speed (optional) is the PlaybackSpeed: below 1 is lower and softer, above 1 higher.
-- cooldown (optional) overrides COOLDOWN for that sound.
local SOUNDS: { [string]: { id: string?, volume: number, speed: number?, cooldown: number? } } = {
	Purchase = { id = "rbxassetid://10066947742", volume = 0.7 }, -- RBLX UI Purchase (SFX)
	Error = { id = "rbxassetid://122104756433042", volume = 0.5 }, -- "ui_deny", a soft "err" (user pick U3)
	Success = { id = "rbxassetid://132948338000932", volume = 0.6 }, -- "bubble pop sound effect" (user pick T1)
	Announce = { id = "rbxassetid://111174530730534", volume = 0.6 }, -- "UI - Menu Select" (user pick)
	CatchBannerWhoosh = { id = "rbxassetid://9126015484", volume = 0.36, speed = 1.4 }, -- RevealWhoosh
	CatchBannerChime = { id = "rbxassetid://90459740584113", volume = 0.38, speed = 1.12 }, -- RevealRare
	Reminder = { id = "rbxassetid://111174530730534", volume = 0.6 }, -- same as announcements (user pick)
	Tick = { id = "rbxassetid://127634741885020", volume = 0.45, cooldown = 0.03 }, -- the luck meter's tick
	WormUse = { id = nil, volume = 0.6 }, -- not picked yet
	WormRise = { id = "rbxassetid://75223250925800", volume = 0.3, speed = 1.1 }, -- "Energy Charge Up" (DailySoundsFX), soft (user pick G3)
	MoneyLand = { id = "rbxassetid://132948338000932", volume = 0.22, cooldown = 0.005 }, -- the success bubble pop, kept quiet (every icon pops)
	-- Effect announcements (admin boosts / rainbow worm gift), one sound per effect (user picks 2026-12-04).
	LuckBoost = { id = "rbxassetid://79711108594022", volume = 0.5 }, -- "moveglint"
	CashBoost = { id = "rbxassetid://10066947742", volume = 0.7 }, -- RBLX UI Purchase, same as Purchase
	PowerBoost = { id = "rbxassetid://126048949412823", volume = 0.5 }, -- "hr_powerup-20815"
	WormGift = { id = "rbxassetid://86973704633088", volume = 0.8 }, -- "gift opening"
}
local COOLDOWN = 0.12

local sounds: { [string]: Sound } = {}
local lastPlayed: { [string]: number } = {}

local function getSound(name: string): Sound?
	local info = SOUNDS[name]
	if not (info and info.id) then
		return nil
	end
	local sound = sounds[name]
	if not sound or not sound.Parent then
		local created = Instance.new("Sound")
		created.Name = "Ui" .. name .. "Sound"
		created.SoundId = info.id :: string
		created.Volume = info.volume
		created.PlaybackSpeed = info.speed or 1
		local sfx = SoundService:FindFirstChild("SFX")
		if sfx and sfx:IsA("SoundGroup") then
			created.SoundGroup = sfx
		end
		created.Parent = SoundService
		sounds[name] = created
		sound = created
	end
	return sound
end

function UiSounds.Play(name: string, pitch: number?)
	local sound = getSound(name)
	if not sound then
		return
	end
	local info = SOUNDS[name]
	local now = os.clock()
	if now - (lastPlayed[name] or -math.huge) < (info.cooldown or COOLDOWN) then
		return
	end
	lastPlayed[name] = now
	sound.PlaybackSpeed = (info.speed or 1) * (pitch or 1)
	sound.TimePosition = 0
	sound:Play()
end

-- Swaps a sound's asset for this session only (trying sounds out in a playtest; nil = silent).
-- The choice that sticks goes in SOUNDS above.
function UiSounds.Try(name: string, id: string?, volume: number?, speed: number?)
	local info = SOUNDS[name]
	if not info then
		return
	end
	info.id = id
	if volume then
		info.volume = volume
	end
	info.speed = speed
	local sound = sounds[name]
	if sound then
		if id then
			sound.SoundId = id
			sound.Volume = info.volume
		else
			sound:Destroy()
			sounds[name] = nil
		end
	end
end

-- Preload everything up front.
task.spawn(function()
	local all = {}
	for name in SOUNDS do
		local sound = getSound(name)
		if sound then
			table.insert(all, sound)
		end
	end
	pcall(ContentProvider.PreloadAsync, ContentProvider, all)
end)

return UiSounds
