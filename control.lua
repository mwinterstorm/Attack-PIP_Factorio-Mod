local FRAME_NAME = "attack_pip_frame"
local TITLEBAR_NAME = "attack_pip_titlebar"
local TITLE_NAME = "attack_pip_title"
local PIN_NAME = "attack_pip_pin"
local CLOSE_NAME = "attack_pip_close"
local CAM_FRAME_NAME = "attack_pip_cam_frame"
local CAMERA_NAME = "attack_pip_camera"

local SAME_CLUSTER_SQ = 32 * 32
local NEARBY_VIEW_SQ = 28 * 28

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

local function surface_caption(surface)
  if surface.platform and surface.platform.valid then
    return "Attack: " .. surface.platform.name
  end
  if surface.localised_name then
    return { "", "Attack: ", surface.localised_name }
  end
  return "Attack: " .. surface.name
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

local function show_or_update_pip(player, surface, pos, tick)
  local settings = player.mod_settings
  if not settings["attack-pip-enabled"].value then
    return
  end

  -- Skip if the player is already looking directly at this area
  if player.surface_index == surface.index and dist_sq(player.position, pos) <= NEARBY_VIEW_SQ then
    return
  end

  local state = get_state(player.index)
  local timeout_ticks = settings["attack-pip-timeout-seconds"].value * 60
  local retarget_ticks = settings["attack-pip-retarget-cooldown"].value * 60
  local size = settings["attack-pip-size"].value
  local zoom = settings["attack-pip-zoom"].value

  local frame = player.gui.screen[FRAME_NAME]
  if frame and frame.valid then
    local same_cluster = state.surface_index == surface.index
      and state.position ~= nil
      and dist_sq(state.position, pos) <= SAME_CLUSTER_SQ

    if same_cluster then
      -- Refresh timer without jittering between adjacent tiles
      state.expires_tick = tick + timeout_ticks
      return
    end

    if state.last_retarget_tick and (tick - state.last_retarget_tick) < retarget_ticks then
      return
    end

    local titlebar = frame[TITLEBAR_NAME]
    if titlebar and titlebar.valid and titlebar[TITLE_NAME] then
      titlebar[TITLE_NAME].caption = surface_caption(surface)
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
      caption = surface_caption(surface),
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
      tooltip = "Keep window open (disable auto-hide)"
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
  state.last_retarget_tick = tick
  state.expires_tick = tick + timeout_ticks
end

local function on_entity_damaged(event)
  local entity = event.entity
  local attacker_force = event.force
  if not (entity and entity.valid and attacker_force and attacker_force.valid) then
    return
  end

  local target_force = entity.force
  if not (target_force and target_force.valid) then
    return
  end

  local players = target_force.connected_players
  if #players == 0 or not target_force.is_enemy(attacker_force) then
    return
  end

  local surface = entity.surface
  local pos = entity.position
  local tick = event.tick

  for i = 1, #players do
    show_or_update_pip(players[i], surface, pos, tick)
  end
end

script.on_init(ensure_storage)
script.on_configuration_changed(ensure_storage)

script.on_event(
  defines.events.on_entity_damaged,
  on_entity_damaged,
  { { filter = "final-damage-amount", comparison = ">", value = 0 } }
)

script.on_event(defines.events.on_gui_click, function(event)
  local element = event.element
  if not (element and element.valid) then
    return
  end

  local player = game.get_player(event.player_index)
  if not (player and player.valid) then
    return
  end

  local state = get_state(player.index)

  if element.name == CLOSE_NAME then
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
    local timeout_ticks = player.mod_settings["attack-pip-timeout-seconds"].value * 60
    state.expires_tick = event.tick + timeout_ticks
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
    if state.surface_index == event.surface_index then
      local player = game.get_player(player_index)
      if player and player.valid then
        close_pip(player, state)
      end
      state.surface_index = nil
    end
  end
end)

script.on_nth_tick(30, function(event)
  ensure_storage()
  for player_index, state in pairs(storage.players) do
    if state.expires_tick and not state.pinned and event.tick >= state.expires_tick then
      local player = game.get_player(player_index)
      if player and player.valid then
        close_pip(player, state)
      else
        state.expires_tick = nil
      end
    end
  end
end)

