return {
  position = { x = 1, y = 0, z = 0 },
  rotation = { x = 0, y = -140, z = 0 },
  anchor = { x = 0.68, y = 0.70 },
  scale = 0.72,
  swing1Chance = 0.8,
  swing1 = {
    duration = 0.35,
    rotation = { x = 10, y = 0, z = 70 },
    move = { x = -100, y = 150, z = -100 },
  },
  swing2 = {
    duration = 0.35,
    rotation = { x = -10, y = 0, z = -70 },
    move = { x = 70, y = -40, z = 25 },
  },

  pistol = {
    scale = 0.34,
    rotation = { x = 10, y = 20, z = 5 },
    position = { x = 0, y = 0, z = 0 },
    anchor = { x = 0.72, y = 0.78 },

    muzzle = {
      sign = -1, length = 0.30, width = 0.08,
      offset = { x = 0, y = 0, z = 0 },
      rot    = { x = 0, y = 0, z = 0 },
    },

    magazine = {
      length = 0.07,
      height = 0.16,
      width  = 0.05,
      back   = 0.12,
      down   = 0.02,
      side   = 0,
    },

    recoil = {
      duration = 0.12,
      rotation = { x = 0, y = 0, z = 8 },
      move = { x = 10, y = 18, z = -20 },
    },
  },
}