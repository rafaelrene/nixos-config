-- Refresh the native provider when its filesystem watcher misses changes.
local function refreshNotifications()
	omniwm.run("notifications refresh")
	local timer, err = omniwm.after(5, refreshNotifications)
	assert(timer, err)
end

local timer, err = omniwm.after(0.01, refreshNotifications)
assert(timer, err)
