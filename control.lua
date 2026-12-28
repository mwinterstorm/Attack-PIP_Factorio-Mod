local FRAME_NAME = "attack_pip_frame"
local TITLEBAR_NAME = "attack_pip_titlebar"
local TITLE_NAME = "attack_pip_title"
local PIN_NAME = "attack_pip_pin"
local CLOSE_NAME = "attack_pip_close"
local CAM_FRAME_NAME = "attack_pip_cam_frame"
local CAMERA_NAME = "attack_pip_camera"

local SAME_CLUSTER_SQ = 32 * 32
local NEARBY_VIEW_SQ = 28 * 28
local UPDATE_INTERVAL = 30
local TURRET_TYPES = {
  ["turret"] = true,
  ["ammo-turret"] = true,
  ["electric-turret"] = true,
  ["fluid-turret"] = true,
  ["artillery-turret"] = true
}

local function ensure_storage()
  storage.players = storage.players or {}
end

local function get_state(player_index)
  ensure_storage()
  local state = storage.players[player_index]
  if not state then
    state = { pinned = false }
    storage.players[player_index] = state
  end
  return state
end

local function dist_sq(a, b)
  local dx = a.x - b.x
  local dy = a.y - b.y
  return dx * dx + dy * dy
end

local function same_cluster(spot, surface_index, pos)
  return spot.surface_index == surface_index and spot.position
    and dist_sq(spot.position, pos) <= SAME_CLUSTER_SQ
end

local function nearby(player, surface_index, pos)
  return player.surface_index == surface_index and dist_sq(player.position, pos) <= NEARBY_VIEW_SQ
end

local function timeout_ticks(settings)
  return settings["attack-pip-timeout-seconds"].value * 60
end

local function next_retarget_tick(state, settings)
  if not state.last_retarget_tick then
    return 0
  end
  return state.last_retarget_tick + settings["attack-pip-retarget-cooldown"].value * 60
end

local function surface_caption(surface, turret_fire)
  local platform = surface.platform
  local name = platform and platform.valid and platform.name or surface.localised_name or surface.name
  return { turret_fire and "attack-pip.turret-caption" or "attack-pip.attack-caption", name }
end

local function close_pip(player, state)
  local frame = player.gui.screen[FRAME_NAME]
  if frame and frame.valid then
    state.location = frame.location
    frame.destroy()
  end
  state.expires_tick = nil
  state.pinned = false
end

local function show_pip(player, state, surface, pos, tick, turret_fire, last_hit_tick)
  local settings = player.mod_settings
  local size = settings["attack-pip-size"].value
  local zoom = settings["attack-pip-zoom"].value

  local frame = player.gui.screen[FRAME_NAME]
  if frame and frame.valid then
    local titlebar = frame[TITLEBAR_NAME]
    if titlebar and titlebar.valid and titlebar[TITLE_NAME] then
      titlebar[TITLE_NAME].caption = surface_caption(surface, turret_fire)
    end

    local cam_frame = frame[CAM_FRAME_NAME]
    local cam = cam_frame and cam_frame.valid and cam_frame[CAMERA_NAME]
    if cam and cam.valid then
      cam.surface_index = surface.index
      cam.position = pos
      cam.zoom = zoom
      cam.style.width = size
      cam.style.height = size
    end
  else
    frame = player.gui.screen.add({
      type = "frame",
      name = FRAME_NAME,
      direction = "vertical"
    })
    frame.style.padding = 6

    if state.location then
      frame.location = state.location
    else
      local res = player.display_resolution
      local scale = player.display_scale or 1
      frame.location = {
        x = math.max(12, math.floor(res.width - (size + 36) * scale)),
        y = math.floor(310 * scale)
      }
    end

    local titlebar = frame.add({
      type = "flow",
      name = TITLEBAR_NAME,
      direction = "horizontal"
    })
    titlebar.style.vertical_align = "center"
    titlebar.style.bottom_margin = 4
    titlebar.drag_target = frame

    local title = titlebar.add({
      type = "label",
      name = TITLE_NAME,
      caption = surface_caption(surface, turret_fire),
      style = "frame_title",
      ignored_by_interaction = true
    })
    title.style.maximal_width = math.max(100, size - 90)

    local drag = titlebar.add({
      type = "empty-widget",
      style = "draggable_space"
    })
    drag.style.horizontally_stretchable = true
    drag.style.height = 24
    drag.drag_target = frame

    titlebar.add({
      type = "checkbox",
      name = PIN_NAME,
      caption = "Pin",
      state = false,
      tooltip = { "attack-pip.pin-tooltip" }
    })

    titlebar.add({
      type = "sprite-button",
      name = CLOSE_NAME,
      style = "frame_action_button",
      sprite = "utility/close",
      tooltip = "Close"
    })

    local cam_frame = frame.add({
      type = "frame",
      name = CAM_FRAME_NAME,
      style = "inside_deep_frame"
    })
    local cam = cam_frame.add({
      type = "camera",
      name = CAMERA_NAME,
      position = pos,
      surface_index = surface.index,
      zoom = zoom,
      tooltip = "Click to jump in Remote View"
    })
    cam.style.width = size
    cam.style.height = size
  end

  state.surface_index = surface.index
  state.position = { x = pos.x, y = pos.y }
  state.turret_fire = turret_fire
  state.last_hit_tick = last_hit_tick
  state.last_retarget_tick = tick
  state.expires_tick = tick + timeout_ticks(settings)
end

local function show_pending(player, state, tick)
  local pending = state.pending
  if not pending then
    return
  end

  local settings = player.mod_settings
  local ready_tick = next_retarget_tick(state, settings)
  local expires_tick = math.max(pending.last_hit_tick + timeout_ticks(settings), ready_tick + UPDATE_INTERVAL)
  if tick > expires_tick or not settings["attack-pip-enabled"].value
    or (pending.turret_fire and not settings["attack-pip-turret-engagements"].value)
    or nearby(player, pending.surface_index, pending.position) then
    state.pending = nil
    return
  end

  if state.pinned or tick < ready_tick or not player.connected then
    return
  end

  state.pending = nil
  local surface = game.get_surface(pending.surface_index)
  if surface and surface.valid then
    show_pip(player, state, surface, pending.position, tick, pending.turret_fire, pending.last_hit_tick)
  end
end

local function record_combat(player, surface, pos, tick, turret_fire)
  local settings = player.mod_settings
  if not settings["attack-pip-enabled"].value
    or (turret_fire and not settings["attack-pip-turret-engagements"].value) then
    return
  end

  local state = get_state(player.index)
  local idle_ticks = timeout_ticks(settings)
  for _, muted in ipairs(state.muted or {}) do
    if tick - muted.last_hit_tick < idle_ticks and same_cluster(muted, surface.index, pos) then
      muted.last_hit_tick = tick
      return
    end
  end

  if nearby(player, surface.index, pos) then
    return
  end

  local frame = player.gui.screen[FRAME_NAME]
  if frame and same_cluster(state, surface.index, pos) then
    state.last_hit_tick = tick
    state.expires_tick = tick + idle_ticks
    if state.turret_fire and not turret_fire then
      frame[TITLEBAR_NAME][TITLE_NAME].caption = surface_caption(surface, false)
      state.turret_fire = false
    end
    return
  end

  if not state.pending and not state.pinned and (not frame or tick >= next_retarget_tick(state, settings)) then
    show_pip(player, state, surface, pos, tick, turret_fire, tick)
    return
  end

  local pending = state.pending
  -- Incoming damage takes precedence over a turret-only alert during the wait.
  if not pending or pending.turret_fire or not turret_fire then
    state.pending = {
      surface_index = surface.index,
      position = { x = pos.x, y = pos.y },
      last_hit_tick = tick,
      turret_fire = turret_fire
    }
  end
end

local function on_combat_damage(event)
  local target = event.entity or event.segmented_unit
  local attacker_force = event.force
  if not (target and target.valid and attacker_force and attacker_force.valid) then
    return
  end

  local target_force = target.force
  if not (target_force and target_force.valid) then
    return
  end

  local defenders
  if target_force.is_enemy(attacker_force) then
    defenders = target_force.connected_players
  end

  local attackers
  local turret = event.cause
  if turret and turret.valid and TURRET_TYPES[turret.type] and turret.force == attacker_force
    and attacker_force.is_enemy(target_force) then
    attackers = attacker_force.connected_players
  end

  if (not defenders or #defenders == 0) and (not attackers or #attackers == 0) then
    return
  end

  local surface = target.surface
  -- Segmented units report damage for the whole unit. Use the head as the view position.
  local pos = event.entity and target.position or target.get_body_nodes()[1]
  for _, player in pairs(defenders or {}) do
    record_combat(player, surface, pos, event.tick, false)
  end
  for _, player in pairs(attackers or {}) do
    record_combat(player, surface, pos, event.tick, true)
  end
end

script.on_init(ensure_storage)
script.on_configuration_changed(function()
  ensure_storage()
  for player_index in pairs(storage.players) do
    local player = game.get_player(player_index)
    local frame = player and player.gui.screen[FRAME_NAME]
    if frame then
      frame[TITLEBAR_NAME][PIN_NAME].tooltip = { "attack-pip.pin-tooltip" }
    end
  end
end)

script.on_event(
  defines.events.on_entity_damaged,
  on_combat_damage,
  { { filter = "final-damage-amount", comparison = ">", value = 0 } }
)
script.on_event(
  defines.events.on_segmented_unit_damaged,
  on_combat_damage,
  { { filter = "final-damage-amount", comparison = ">", value = 0 } }
)

script.on_event(defines.events.on_gui_click, function(event)
  local element = event.element
  if not (element and element.valid and (element.name == CLOSE_NAME or element.name == CAMERA_NAME)) then
    return
  end

  local player = game.get_player(event.player_index)
  if not (player and player.valid) then
    return
  end

  local state = get_state(player.index)

  if element.name == CLOSE_NAME then
    local last_hit_tick = state.last_hit_tick or event.tick
    if event.tick - last_hit_tick < timeout_ticks(player.mod_settings) then
      state.muted = state.muted or {}
      state.muted[#state.muted + 1] = {
        surface_index = state.surface_index,
        position = state.position,
        last_hit_tick = last_hit_tick
      }
    end
    close_pip(player, state)
  elseif element.name == CAMERA_NAME then
    local surface = state.surface_index and game.get_surface(state.surface_index)
    if surface and surface.valid and state.position and player.controller_type ~= defines.controllers.cutscene then
      player.set_controller({
        type = defines.controllers.remote,
        position = state.position,
        surface = surface
      })
      if not state.pinned then
        close_pip(player, state)
      end
    end
  end
end)

script.on_event(defines.events.on_gui_checked_state_changed, function(event)
  local element = event.element
  if not (element and element.valid and element.name == PIN_NAME) then
    return
  end
  local player = game.get_player(event.player_index)
  if not (player and player.valid) then
    return
  end
  local state = get_state(player.index)
  state.pinned = element.state
  if not state.pinned then
    state.expires_tick = event.tick + timeout_ticks(player.mod_settings)
    show_pending(player, state, event.tick)
  end
end)

script.on_event(defines.events.on_gui_location_changed, function(event)
  local element = event.element
  if element and element.valid and element.name == FRAME_NAME then
    local state = get_state(event.player_index)
    state.location = element.location
  end
end)

script.on_event(defines.events.on_runtime_mod_setting_changed, function(event)
  if not event.player_index then
    return
  end
  local player = game.get_player(event.player_index)
  if not (player and player.valid) then
    return
  end
  local state = get_state(player.index)

  if event.setting == "attack-pip-enabled" and not player.mod_settings["attack-pip-enabled"].value then
    close_pip(player, state)
    state.pending = nil
    state.muted = nil
  elseif event.setting == "attack-pip-turret-engagements"
    and not player.mod_settings["attack-pip-turret-engagements"].value
    and state.pending and state.pending.turret_fire then
    state.pending = nil
  elseif event.setting == "attack-pip-size" or event.setting == "attack-pip-zoom" then
    local frame = player.gui.screen[FRAME_NAME]
    local cam_frame = frame and frame.valid and frame[CAM_FRAME_NAME]
    local cam = cam_frame and cam_frame.valid and cam_frame[CAMERA_NAME]
    if cam and cam.valid then
      local size = player.mod_settings["attack-pip-size"].value
      cam.style.width = size
      cam.style.height = size
      cam.zoom = player.mod_settings["attack-pip-zoom"].value
    end
  end
end)

script.on_event(defines.events.on_surface_deleted, function(event)
  ensure_storage()
  for player_index, state in pairs(storage.players) do
    if state.pending and state.pending.surface_index == event.surface_index then
      state.pending = nil
    end
    if state.muted then
      for i = #state.muted, 1, -1 do
        if state.muted[i].surface_index == event.surface_index then
          table.remove(state.muted, i)
        end
      end
    end
    if state.surface_index == event.surface_index then
      local player = game.get_player(player_index)
      if player and player.valid then
        close_pip(player, state)
      end
      state.surface_index = nil
    end
  end
end)

script.on_nth_tick(UPDATE_INTERVAL, function(event)
  ensure_storage()
  for player_index, state in pairs(storage.players) do
    if state.expires_tick or state.pending or state.muted then
      local player = game.get_player(player_index)
      if not player then
        storage.players[player_index] = nil
      else
        show_pending(player, state, event.tick)
        if state.expires_tick and not state.pinned and event.tick >= state.expires_tick then
          close_pip(player, state)
        end
        if state.muted then
          local idle_ticks = timeout_ticks(player.mod_settings)
          for i = #state.muted, 1, -1 do
            if event.tick - state.muted[i].last_hit_tick >= idle_ticks then
              table.remove(state.muted, i)
            end
          end
          if #state.muted == 0 then
            state.muted = nil
          end
        end
      end
    end
  end
end)

