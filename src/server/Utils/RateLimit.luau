type Window = {
	expiresAt: number,
	remaining: number,
}

local Shared = {}

function Shared.new(limit: number, seconds: number): (Player) -> boolean
	local windows: { [Player]: Window } = setmetatable({}, { __mode = "k" })

	return function(player: Player): boolean
		local now = os.clock()
		local window = windows[player]
		if not window or now >= window.expiresAt then
			windows[player] = { expiresAt = now + seconds, remaining = limit - 1 }
			return true
		end
		if window.remaining <= 0 then
			return false
		end
		window.remaining -= 1
		return true
	end
end

return Shared
