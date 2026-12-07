local HttpService = game:GetService("HttpService")

local Countdown = {}
Countdown.MaxSeconds = 3600
Countdown.RemoteName = "SetCountdown"
Countdown.StateAttribute = "CountdownState"

export type Snapshot = {
	endsAt: number,
	text: string,
	revision: number,
	messageColor: string?,
	timerColor: string?,
}

function Countdown.Read(remote: Instance): Snapshot?
	local encoded = remote:GetAttribute(Countdown.StateAttribute)
	if typeof(encoded) ~= "string" then
		return nil
	end
	local ok, state = pcall(HttpService.JSONDecode, HttpService, encoded)
	if ok and typeof(state) == "table" and typeof(state.text) == "string" and typeof(state.endsAt) == "number" then
		return state
	end
	return nil
end

function Countdown.SecondsLeft(endsAt: number): number
	return math.max(0, math.ceil(endsAt - workspace:GetServerTimeNow()))
end

function Countdown.Format(seconds: number): string
	if seconds >= 3600 then
		return string.format("%d:%02d:%02d", math.floor(seconds / 3600), math.floor(seconds / 60) % 60, seconds % 60)
	end
	return string.format("%02d:%02d", math.floor(seconds / 60), seconds % 60)
end

return Countdown
