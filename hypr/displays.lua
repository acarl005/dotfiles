-- Clamshell handling (built-in eDP enable/disable) and automatic workspace distribution.
--
-- Key invariants (see inline comments for details):
--   1. Built-in display spec is persisted to $XDG_RUNTIME_DIR so config reloads while the lid
--      is closed don't forget its mode/position/scale (or leave it dark on re-enable).
--   2. Hotplug/lid-close/wake/unlock events use a 2000ms debounce so Thunderbolt docks can finish
--      DP link training (which can flap for ~1-2s) before we toggle monitors; lid-open and
--      internal post-mutation re-syncs use a shorter 200ms settle debounce.
--   3. While hyprlock is running, disabling eDP is deferred until unlock (via hypridle's
--      on_unlock_cmd) to avoid destroying wl_output globals mid-hotplug while clients hold or
--      race to bind them (Hyprland#15635 / Aquamarine#466). Re-enabling eDP IS still allowed
--      while locked so waking undocked with the lid open never leaves a black screen.

local M = {}

-- Two debounce windows:
--   * HOTPLUG_DEBOUNCE_MS (2000ms): external/lifecycle events (hotplug, layout change, lid close,
--     wake, unlock, startup/reload) to outwait Thunderbolt/DP dock link-training flaps (~1-2s).
--   * SETTLE_DEBOUNCE_MS (200ms): lid-open and internal post-mutation re-syncs (after toggling eDP
--     or updating persistent workspace rules) where Hyprland only needs a brief async settle tick.
local HOTPLUG_DEBOUNCE_MS = 2000
local SETTLE_DEBOUNCE_MS = 200

local saved_builtin_spec = nil
local display_sync_timer = nil
local persistent_rules = {}

-- Hyprland's Lua API has no session-lock query, so probe hyprlock directly.
-- Checking the live process avoids desync across config reloads or crashed lockscreens, and is
-- only called when we are about to disable eDP.
local function is_screen_locked()
	local ok = os.execute("pidof -q hyprlock")
	return ok == true or ok == 0
end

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

-- Persist the built-in monitor's mode/position/scale across Hyprland config reloads (which clear
-- in-memory Lua state) so re-enabling eDP after a reload in clamshell mode restores the right spec.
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
		-- Both explicit disabled = false and dpms on are required: after suspend or config reload,
		-- omitting either can leave the built-in panel dark even when the lid is open.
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
	-- Only snapshot while enabled; a disabled monitor reports empty/stale geometry and would
	-- overwrite the persisted state file (e.g. during a config reload in clamshell mode).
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
		-- Defer tearing down eDP while locked so we don't destroy wl_output globals under hyprlock
		-- during dock wake/hotplug (Hyprland#15635). hypridle's on_unlock_cmd calls schedule_sync()
		-- to finish disabling it after unlock. Return false so M.sync() doesn't re-arm the timer in
		-- a loop while locked.
		if is_screen_locked() then
			return false
		end
		apply_builtin_monitor(false)
		return true
	elseif not should_disable and not builtin_on then
		-- Always allow re-enabling eDP even while locked: waking undocked by opening the lid after
		-- suspending in clamshell mode can swallow switch:off:Lid Switch, and dpms on alone will
		-- not wake a disabled output.
		apply_builtin_monitor(true)
		return true
	end

	return false
end

local function target_monitor_for(monitors, id)
	return monitors[((id - 1) % #monitors) + 1]
end

local function monitor_logical_bounds(mon)
	if
		not mon
		or not mon.scale
		or mon.scale <= 0
		or not mon.width
		or mon.width <= 0
		or not mon.height
		or mon.height <= 0
	then
		return nil
	end
	local w = mon.width / mon.scale
	local h = mon.height / mon.scale
	if mon.transform and (mon.transform % 2 == 1) then
		w, h = h, w
	end
	return { x = mon.x or 0, y = mon.y or 0, w = w, h = h }
end

-- Center any mapped floating window that has zero overlap with all active monitors
-- (e.g. stranded in dead coordinates after a dock disconnect or failed DRM restore).
local function rescue_offscreen_floating_windows(monitors)
	local bounds_by_name = {}
	local all_bounds = {}
	for _, mon in ipairs(monitors) do
		local b = monitor_logical_bounds(mon)
		if b then
			bounds_by_name[mon.name] = b
			table.insert(all_bounds, b)
		end
	end
	if #all_bounds == 0 then
		return
	end

	for _, win in ipairs(hl.get_windows()) do
		if win.floating and win.mapped and not win.hidden and win.at and win.size and win.address then
			local wx, wy = win.at.x, win.at.y
			local ww, wh = win.size.x, win.size.y
			if ww and wh and ww > 0 and wh > 0 then
				local visible = false
				for _, b in ipairs(all_bounds) do
					if wx + ww > b.x and wx < b.x + b.w and wy + wh > b.y and wy < b.y + b.h then
						visible = true
						break
					end
				end
				if not visible then
					local target = (win.monitor and bounds_by_name[win.monitor.name]) or all_bounds[1]
					local tx = math.floor(target.x + math.max(0, (target.w - ww) / 2))
					local ty = math.floor(target.y + math.max(0, (target.h - wh) / 2))
					hl.dispatch(hl.dsp.window.move({
						x = tx,
						y = ty,
						exact = true,
						window = "address:" .. win.address,
					}))
				end
			end
		end
	end
end

-- Key rules by workspace id (not id:monitor) and disable the old rule before creating a replacement
-- when a workspace's target monitor changes, so stale persistent rules don't accumulate or conflict.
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

-- Debounce helper (also exported for hypridle's after_sleep_cmd and on_unlock_cmd).
-- Defaults to HOTPLUG_DEBOUNCE_MS when delay_ms is omitted.
function M.schedule_sync(delay_ms)
	if display_sync_timer then
		display_sync_timer:set_enabled(false)
		display_sync_timer = nil
	end
	display_sync_timer = hl.timer(function()
		display_sync_timer = nil
		M.sync()
	end, { timeout = delay_ms or HOTPLUG_DEBOUNCE_MS, type = "oneshot" })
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
		M.schedule_sync(SETTLE_DEBOUNCE_MS)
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
	-- Use mon:set_workspace() rather than focus dispatchers so inactive monitors don't steal focus.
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

	rescue_offscreen_floating_windows(monitors)
end

function M.sync()
	local changed = sync_lid_state()
	if changed then
		-- Wait for Hyprland's async monitor enable/disable to settle before redistributing workspaces.
		M.schedule_sync(SETTLE_DEBOUNCE_MS)
		return
	end
	M.redistribute()
end

function M.setup()
	-- Apply initial clamshell state synchronously during config load so reloading hyprland.lua
	-- while closed+docked immediately overrides the enabled eDP hl.monitor() rule declared earlier
	-- in hyprland.lua (avoiding an eDP flicker). When eDP is already disabled, reapply disabled
	-- even while locked so the earlier rule doesn't turn it back on; if eDP is currently enabled
	-- and the screen is locked, defer disabling until unlock.
	local should_disable = is_lid_closed() and has_external_monitor()
	if should_disable then
		if not is_builtin_enabled() or not is_screen_locked() then
			apply_builtin_monitor(false)
		end
	elseif not is_builtin_enabled() then
		apply_builtin_monitor(true)
	end

	-- Route lid switches through schedule_sync() + sync_lid_state() so lid toggles respect
	-- screen-lock deferral and coalesce cleanly with dock events (2000ms on close to wait out dock
	-- transitions, 200ms on open so the panel wakes promptly).
	hl.bind("switch:on:Lid Switch", function()
		M.schedule_sync()
	end, { locked = true, description = "Sync display state on lid close" })

	hl.bind("switch:off:Lid Switch", function()
		M.schedule_sync(SETTLE_DEBOUNCE_MS)
	end, { locked = true, description = "Sync display state on lid open" })

	for _, event in ipairs({
		"monitor.added",
		"monitor.removed",
		"monitor.layout_changed",
		"hyprland.start",
		"config.reloaded",
	}) do
		hl.on(event, function()
			M.schedule_sync()
		end)
	end

	hl.on("config.unload", function()
		if display_sync_timer then
			display_sync_timer:set_enabled(false)
			display_sync_timer = nil
		end
	end)

	M.schedule_sync()
end

return M
