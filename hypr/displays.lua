-- Automatic workspace movement to accomodate external displays or laptop lid opening/closure.

local M = {}

local saved_builtin_spec = nil
local display_sync_timer = nil
local persistent_rules = {}

local function is_lid_closed()
	local f = io.open("/proc/acpi/button/lid/LID0/state", "r") or io.open("/proc/acpi/button/lid/LID/state", "r")
	if not f then
		return false
	end
	local content = f:read("*a") or ""
	f:close()
	return content:find("closed", 1, true) ~= nil
end

local function is_builtin_monitor(mon)
	return mon ~= nil and mon.name ~= nil and mon.name:match("^eDP") ~= nil
end

local function is_real_monitor(mon)
	return mon and mon.enabled ~= false and not mon.is_mirror and mon.name ~= nil and not mon.name:match("^FALLBACK")
end

local function get_active_monitors()
	local monitors = {}
	for _, mon in ipairs(hl.get_monitors()) do
		if is_real_monitor(mon) then
			table.insert(monitors, mon)
		end
	end
	table.sort(monitors, function(a, b)
		if a.y ~= b.y then
			return a.y < b.y
		end
		if a.x ~= b.x then
			return a.x < b.x
		end
		return a.name < b.name
	end)
	return monitors
end

local function has_external_monitor()
	for _, mon in ipairs(hl.get_monitors()) do
		if is_real_monitor(mon) and not is_builtin_monitor(mon) then
			return true
		end
	end
	return false
end

function M.find_builtin()
	for _, mon in ipairs(hl.get_monitors({ all = true })) do
		if mon and not mon.is_mirror and is_builtin_monitor(mon) then
			return mon
		end
	end
	return nil
end

local function is_builtin_enabled()
	local mon = M.find_builtin()
	return mon ~= nil and mon.enabled ~= false
end

local function builtin_state_path()
	local runtime_dir = os.getenv("XDG_RUNTIME_DIR")
	if not runtime_dir or runtime_dir == "" then
		return nil
	end
	return runtime_dir .. "/hypr-builtin-monitor.state"
end

local function save_builtin_spec(spec)
	saved_builtin_spec = spec
	local path = builtin_state_path()
	if not path then
		return
	end
	local f = io.open(path, "w")
	if not f then
		return
	end
	f:write(string.format("%s\n%s\n%s\n%s\n", spec.output, spec.mode, spec.position, tostring(spec.scale)))
	f:close()
end

local function load_builtin_spec(output)
	if saved_builtin_spec and saved_builtin_spec.output == output then
		return saved_builtin_spec
	end
	local path = builtin_state_path()
	if not path then
		return nil
	end
	local f = io.open(path, "r")
	if not f then
		return nil
	end
	local saved_output = f:read("*l")
	local mode = f:read("*l")
	local position = f:read("*l")
	local scale_str = f:read("*l")
	f:close()
	if saved_output ~= output or not mode or not position or not scale_str then
		return nil
	end
	saved_builtin_spec = {
		output = saved_output,
		mode = mode,
		position = position,
		scale = tonumber(scale_str) or scale_str,
	}
	return saved_builtin_spec
end

local function apply_builtin_monitor(enabled)
	local mon = M.find_builtin()
	if not mon then
		return
	end
	if enabled then
		local spec = load_builtin_spec(mon.name)
			or { output = mon.name, mode = "preferred", position = "auto", scale = "auto" }
		hl.monitor({
			output = spec.output,
			disabled = false,
			mode = spec.mode,
			position = spec.position,
			scale = spec.scale,
		})
		hl.dispatch(hl.dsp.dpms({ action = "on", monitor = mon.name }))
		return
	end
	if mon.enabled ~= false then
		save_builtin_spec({
			output = mon.name,
			mode = string.format("%dx%d@%.0f", mon.width, mon.height, mon.refresh_rate),
			position = string.format("%dx%d", mon.x, mon.y),
			scale = mon.scale,
		})
	end
	hl.monitor({ output = mon.name, disabled = true })
end

local function sync_lid_state()
	local should_disable = is_lid_closed() and has_external_monitor()
	local builtin_on = is_builtin_enabled()

	if should_disable and builtin_on then
		apply_builtin_monitor(false)
		return true
	elseif not should_disable and not builtin_on then
		apply_builtin_monitor(true)
		return true
	end

	return false
end

local function target_monitor_for(monitors, id)
	return monitors[((id - 1) % #monitors) + 1]
end

local function sync_persistent_workspaces(monitors, count)
	local changed = false

	for id = 1, count do
		local target_mon = target_monitor_for(monitors, id)
		local entry = persistent_rules[id]
		if not entry then
			persistent_rules[id] = {
				rule = hl.workspace_rule({
					workspace = tostring(id),
					monitor = target_mon.name,
					persistent = true,
				}),
				monitor = target_mon.name,
			}
			changed = true
		elseif entry.monitor ~= target_mon.name then
			if entry.rule:is_enabled() then
				entry.rule:set_enabled(false)
			end
			entry.rule = hl.workspace_rule({
				workspace = tostring(id),
				monitor = target_mon.name,
				persistent = true,
			})
			entry.monitor = target_mon.name
			changed = true
		elseif not entry.rule:is_enabled() then
			entry.rule:set_enabled(true)
			changed = true
		end
	end

	for id, entry in pairs(persistent_rules) do
		if id > count and entry.rule:is_enabled() then
			entry.rule:set_enabled(false)
			changed = true
		end
	end

	return changed
end

-- Debounce helper
local function schedule_display_sync(delay_ms)
	if display_sync_timer then
		display_sync_timer:set_enabled(false)
		display_sync_timer = nil
	end
	display_sync_timer = hl.timer(function()
		display_sync_timer = nil
		M.sync()
	end, { timeout = delay_ms or 200, type = "oneshot" })
end

function M.redistribute()
	local monitors = get_active_monitors()
	local n = #monitors
	if n == 0 then
		return
	end

	-- Don't place workspaces on the built-in display while the lid is closed if external displays are available.
	if is_lid_closed() and n > 1 then
		local external = {}
		for _, mon in ipairs(monitors) do
			if not is_builtin_monitor(mon) then
				table.insert(external, mon)
			end
		end
		if #external > 0 then
			monitors = external
			n = #monitors
		end
	end

	-- Updating workspace rules schedules an async refresh in Hyprland that can move workspaces,
	-- so wait for it to settle before moving/focusing workspaces.
	if sync_persistent_workspaces(monitors, math.min(n * 3, 10)) then
		schedule_display_sync(50)
		return
	end

	local workspaces = {}
	for _, ws in ipairs(hl.get_workspaces()) do
		if not ws.special and ws.id and ws.id >= 1 then
			table.insert(workspaces, ws)
		end
	end
	table.sort(workspaces, function(a, b)
		return a.id < b.id
	end)

	local first_nonempty_for_monitor = {}
	local first_persistent_for_monitor = {}
	for _, ws in ipairs(workspaces) do
		local target_mon = target_monitor_for(monitors, ws.id)
		if not ws.is_empty and not first_nonempty_for_monitor[target_mon.name] then
			first_nonempty_for_monitor[target_mon.name] = ws.id
		end
		if ws.is_persistent and not first_persistent_for_monitor[target_mon.name] then
			first_persistent_for_monitor[target_mon.name] = ws.id
		end
		if not ws.monitor or ws.monitor.name ~= target_mon.name then
			hl.dispatch(hl.dsp.workspace.move({ workspace = ws.id, monitor = target_mon.name }))
		end
	end

	-- On each monitor currently showing an empty workspace, switch to a non-empty workspace if one exists
	-- (or to a persistent workspace if left on an empty non-persistent one).
	for _, mon in ipairs(monitors) do
		local active = mon.active_workspace
		local candidate_id = nil
		if not active or active.is_empty then
			candidate_id = first_nonempty_for_monitor[mon.name]
			if not candidate_id and (not active or not active.is_persistent) then
				candidate_id = first_persistent_for_monitor[mon.name]
			end
		end
		local candidate = candidate_id and hl.get_workspace(candidate_id) or nil
		if candidate and (not active or active.id ~= candidate.id) then
			mon:set_workspace(candidate)
		end
	end
end

function M.sync()
	local changed = sync_lid_state()
	if changed then
		schedule_display_sync(200)
		return
	end
	M.redistribute()
end

function M.setup()
	if is_lid_closed() and has_external_monitor() then
		apply_builtin_monitor(false)
	elseif not is_builtin_enabled() then
		apply_builtin_monitor(true)
	end

	hl.bind("switch:on:Lid Switch", function()
		if has_external_monitor() then
			apply_builtin_monitor(false)
			schedule_display_sync(200)
		end
	end, { locked = true, description = "Disable built-in display on lid close" })

	hl.bind("switch:off:Lid Switch", function()
		apply_builtin_monitor(true)
		schedule_display_sync(200)
	end, { locked = true, description = "Enable built-in display on lid open" })

	for _, event in ipairs({
		"monitor.added",
		"monitor.removed",
		"monitor.layout_changed",
		"hyprland.start",
		"config.reloaded",
	}) do
		hl.on(event, function()
			schedule_display_sync(200)
		end)
	end

	hl.on("config.unload", function()
		if display_sync_timer then
			display_sync_timer:set_enabled(false)
			display_sync_timer = nil
		end
	end)

	schedule_display_sync(200)
end

return M
