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
      scale = 3,
      length = 0.07,
      height = 0.16,
      width  = 0.05,
      back   = 0.3,
      down   = 0.2,
      side   = 0,
    },

    recoil = {
      -- Stage 1 moves into the recoil pose; wait holds it; stage 2 returns to rest.
      -- Position is screen/depth offset; rotation is degrees. Tune each X/Y/Z.
      stage1 = {
        duration = 0.08,
        position = { x = 10, y = 18, z = -20 },
        rotation = { x = 0, y = 0, z = 8 },
      },
      wait = {
        duration = 0.04,
      },
      stage2 = {
        duration = 0.16,
        position = { x = 0, y = 0, z = 0 },
        rotation = { x = 0, y = 0, z = 0 },
      },
      duration = 0.28,
    },
    reloadAnimation = {
      -- Moves the pistol model only; the character's reload arm animation is separate.
      -- Position uses screen/depth units and rotation uses degrees.
      stage1 = {
        duration = 0.32,
        position = { x = 0, y = 0, z = 0 },
        rotation = { x = 0, y = 0, z = -90 },
      },
      wait = {
        duration = 0.7
      },
      stage2 = {
        duration = 0.7,
        position = { x = 0, y = 0, z = 0 },
        rotation = { x = 0, y = 0, z = 0 },
      },
    },
  },

  -- Portal gun: model barrel points along -X, so rotation y = -90 aims it
  -- into the screen and puts the blue handle on the left, orange on the right.
  portalgun = {
    scale = 0.5,
    rotation = { x = 8, y = -80, z = 0 },
    position = { x = 0, y = 0, z = 0 },
    anchor = { x = 0.62, y = 0.82 },
    fire = {
      duration = 0.18,
      rotation = { x = -8, y = 0, z = 0 },
      move = { x = 0, y = -12, z = -30 },
    },
  },

  crossbow = {
    scale = 0.42,
    rotation = { x = 0, y = -90, z = 0 },
    -- z pulls the crossbow closer: it looks the same on screen but the hands can reach it.
    position = { x = 0, y = -50, z = -1.18 },
    anchor = { x = 0.70, y = 0.78 },
    materialGamma = 0.45,
    bow = {
      scale = 0.95,
      position = { x = 1, y = 1.2, z = 0.6 },
      rotation = { x = 0, y = 0, z = 0 },
      materialGamma = 0.45,
      pocketPosition = { x = 2, y = -5, z = 0 },
      pocketRotation = { x = -35, y = 0, z = 65 },
      reloadDuration = 0.8,
      launchSpeed = 30,
      launchRotation = { x = 0, y = 0, z = 0 },
    },
    leftArm = {
      grip = { x = 0.67, y = 0.85 },
      pocket = { x = 0.20, y = 1.10 },
      bowContact = { x = 0.80, y = 0.78 },
      elbow = { x = 0.30, y = 1.03 },
      extendedElbow = { x = 0.47, y = 0.96 },
      returnDuration = 0.28,
      sleeve = { x = 43, y = 117, z = 108 },
      skin = { x = 190, y = 139, z = 101 },
      hand = { x = 211, y = 158, z = 118 },
    },
    string = {
      position = { x = 0.2, y = 0.05, z = 0 },
      rotation = { x = 0, y = -90, z = 0 },
      scale = 0.9,
      left = { x = -0.30, y = 0.03, z = 0 },
      right = { x = 0.48, y = 0.03, z = 0 },
      sag = 0.035,
      drawBack = 0.4,
      drawDuration = 0.45,
      releaseDuration = 0.14,
      gravity = -0.08,
      pluckSpeed = 1.8,
    },
  },
}