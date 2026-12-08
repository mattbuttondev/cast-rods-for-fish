--[[
	OfflineEarnings config
	While a player is away their placed plot pets keep earning (Services/OfflineEarnings). On the
	next join MainGui.MainFrame.OfflineEarningsFrame (Controllers/OfflineEarnings) shows the
	amount: CLAIM adds it to their cash, 2x CLAIM (a Developer Product) adds double.

	Earned = plot income ($/s when they left) x away seconds (capped at MaxSeconds) x RateMultiplier.
	Unclaimed earnings are saved and carry over to the next join.
]]

local Shared = {}

-- Shorter absences than this pay nothing and show no popup.
Shared.MinSeconds = 60

-- Away time beyond this is not paid.
-- As in Throw Food For Animals: 2 minutes of income for every hour away, for up to 48 hours.
Shared.MaxSeconds = 48 * 60 * 60

-- Fraction of the normal plot income paid while away (1 = full rate). Half, so 2x CLAIM pays
-- what staying online would have.
Shared.RateMultiplier = 2 / 60

-- Reminder banner (MessagesGui.MessageFrame.OfflineEarningsReminder, Controllers/OfflineEarnings):
-- "Your animals earn $X offline!", X = plot income x MaxSeconds x RateMultiplier (a full
-- MaxSeconds away, claimed normally). Not shown while the plot earns nothing. Seconds.
Shared.ReminderFirstDelay = 10 * 60
Shared.ReminderInterval = 10 * 60
Shared.ReminderDuration = 6

-- Developer Product for 2x CLAIM. 0 = not set up yet: the button says it's coming soon.
Shared.DoubleProductId = 3737319975

return Shared
