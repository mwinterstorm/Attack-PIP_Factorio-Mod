data:extend({
  {
    type = "bool-setting",
    name = "attack-pip-enabled",
    setting_type = "runtime-per-user",
    default_value = true,
    order = "0"
  },
  {
    type = "bool-setting",
    name = "attack-pip-turret-engagements",
    setting_type = "runtime-per-user",
    default_value = false,
    order = "1"
  },
  {
    type = "int-setting",
    name = "attack-pip-timeout-seconds",
    setting_type = "runtime-per-user",
    default_value = 12,
    minimum_value = 3,
    maximum_value = 120,
    order = "a"
  },
  {
    type = "int-setting",
    name = "attack-pip-retarget-cooldown",
    setting_type = "runtime-per-user",
    default_value = 3,
    minimum_value = 0,
    maximum_value = 30,
    order = "b"
  },
  {
    type = "int-setting",
    name = "attack-pip-size",
    setting_type = "runtime-per-user",
    default_value = 300,
    minimum_value = 160,
    maximum_value = 640,
    order = "c"
  },
  {
    type = "double-setting",
    name = "attack-pip-zoom",
    setting_type = "runtime-per-user",
    default_value = 0.45,
    minimum_value = 0.15,
    maximum_value = 1.5,
    order = "d"
  }
})

