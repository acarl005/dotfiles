-- Automatically adjust built-in display refresh rate based on AC/battery state.

local M = {}

local find_builtin = nil
local battery_hz = 60

local function find_preferred_mode(mon)
	for _, mode in ipairs(mon.available_modes or {}) do
		if mode.preferred then
			return mode
		end
	end
	return nil
end

local function is_already_at_target_mode(mon, on_battery)
	if not mon.refresh_rate then
		return false
	end
	if on_battery then
		return math.abs(mon.refresh_rate - battery_hz) < 1
	end
	local preferred = find_preferred_mode(mon)
	if not preferred then
		return false
	end
	return mon.width == preferred.width
		and mon.height == preferred.height
		and math.abs(mon.refresh_rate - preferred.refresh_rate) < 1
end

function M.set_on_battery(on_battery)
	local mon = find_builtin and find_builtin() or nil
	if not mon or mon.enabled == false then
		return
	end

	-- Skip no-op hl.monitor() calls: every call re-runs Hyprland's applyMonitorRule() /
	-- DRM atomic test path, which can crash on stale front FBs during dock flaps (Aquamarine#466).
	if is_already_at_target_mode(mon, on_battery) then
		return
	end

	local mode = on_battery and string.format("%dx%d@%d", mon.width, mon.height, battery_hz) or "preferred"
	hl.monitor({
		output = mon.name,
		mode = mode,
		position = string.format("%dx%d", mon.x, mon.y),
		scale = mon.scale,
	})
end

function M.setup(builtin_finder, opts)
	find_builtin = builtin_finder
	battery_hz = (opts and opts.battery_hz) or 60

	-- Only re-sync when the built-in panel itself is added (e.g. re-enabled on lid open).
	-- External dock hotplugs don't affect eDP refresh rate and shouldn't trigger extra
	-- upower-sync.sh / hl.monitor() calls mid-hotplug.
	hl.on("monitor.added", function(mon)
		local builtin = find_builtin and find_builtin() or nil
		if builtin and mon and mon.name == builtin.name then
			hl.exec_cmd("$HOME/.config/hypr/scripts/upower-sync.sh")
		end
	end)

	hl.on("config.reloaded", function()
		hl.exec_cmd("$HOME/.config/hypr/scripts/upower-sync.sh")
	end)
end

return M
