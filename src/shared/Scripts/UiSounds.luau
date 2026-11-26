--[[
	UiSounds (client)
	The game's shared interface sounds, played non-positionally through the SFX sound group (so
	the Settings SFX slider applies).

		UiSounds.Play("Purchase")   anything bought / claimed (Robux products, baits, offline earnings)
		UiSounds.Play("Error")      red error banners (Scripts/Notify)
		UiSounds.Play("Success")    green success banners (Scripts/Notify), a soft bubble pop
		                            ("Sold for $X!" banners play Purchase instead)
		UiSounds.Play("Announce")   announcement banners (Scripts/Notify.Announce: new bait / zone / plot)
		UiSounds.Play("Reminder")   the offline earnings reminder announcement
		UiSounds.Play("Tick", pitch) one tick of a counting-up number (Welcome Back earnings);
		                            pitch multiplies the speed so a count can rise as it goes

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
	Reminder = { id = "rbxassetid://111174530730534", volume = 0.6 }, -- same as announcements (user pick)
	Tick = { id = "rbxassetid://127634741885020", volume = 0.45, cooldown = 0.03 }, -- the luck meter's tick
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
