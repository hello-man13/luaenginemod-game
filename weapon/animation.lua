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
        -- Hold the tilted pistol until the left hand has put the magazine in
        -- (fraction of stage 2, 0.68 = the arm's insert keyframe), then turn back.
        returnAfter = 0.68,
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
    -- pump.glb under the crossbow. R = reload in two stages: 1) the left
    -- hand goes to the pump, pulls it back (the string is dragged back and
    -- held) and pushes it forward; 2) the hand loads a bolt (bow.reloadDuration,
    -- your crossbowReload keyframes). position/rotation like bow above.
    pump = {
      scale = 0.85,
      position = { x = 0.4, y = -0.6, z = 0 },  -- just in front of the trigger
      rotation = { x = 0, y = 90, z = 0 },
      materialGamma = 0.45,
      pullBack = 0.6,        -- how far it slides back toward you (crossbow units)
      handBelow = 2.4,       -- left palm this far under the pump (the arm comes down to it)
      reachDuration = 0.15,  -- seconds for the left hand to reach the pump (stage 1)
      pullDuration = 0.32,   -- seconds to pull back
      pushDuration = 0.28,   -- seconds to push forward
    },
    -- right click (hold): look through the crossbow's glass. You can shoot.
    scope = {
      zoom = 4,              -- how many times closer
      speed = 7,             -- how fast it zooms in / out
      radius = 0.46,         -- glass circle size (part of the screen height)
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
  -- Fork and knife (slot 5): knife in the right hand, fork in the left.
  -- Left click slashes with the knife (uses swing1/swing2 above).
  -- Right click next to a dead enemy: the knife cuts, the fork takes the bite
  -- up to your mouth.
  forkknife = {
    knife = { scale = 0.42, rotation = { x = 0, y = -140, z = 0 }, position = { x = 0, y = 0, z = 0 },
      anchor = { x = 0.70, y = 0.76 } },
    fork = { scale = 0.42, rotation = { x = 0, y = 140, z = 0 }, position = { x = 0, y = 0, z = 0 },
      anchor = { x = 0.30, y = 0.76 } },
    damage = 3,
    attackCooldown = 0.22,
    missCooldown = 0.35,
    reach = 2.2,
    -- eating (right click next to a dead enemy). Phases are 0..1 of eatDuration:
    -- fork holds the food -> knife saws a piece off -> fork takes it up to the
    -- mouth -> om nom nom. Food: a dead enemy (with blood) or the steak on the table.
    eatDuration = 3.4,
    eatReach = 2.4,       -- metres from the body
    heal = 15,            -- per piece
    -- pieces cut off one by one, in this order (the hips stay)
    eatOrder = { "leftForearm", "rightForearm", "leftShin", "rightShin", "leftUpperArm",
      "rightUpperArm", "leftThigh", "rightThigh", "head", "chest" },
    holdAt = 0.12,        -- fork pins the body
    cutStart = 0.14,      -- knife starts sawing (sound, blood)
    cutEnd = 0.4,         -- piece comes off, stuck on the fork
    pickAt = 0.53,        -- fork starts lifting it
    mouthAt = 0.68,       -- at the mouth
    biteAt = 0.72,        -- om nom nom + blood
    healAt = 0.86,        -- piece eaten, heal
    backAt = 0.9,         -- fork goes back
    -- extra fork turn while at the mouth (tip toward the mouth)
    eatRotation = { x = 0, y = -40, z = -35 },
    -- the arm can't reach all the way: slide the fork this much more toward
    -- the mouth (screen pixels, z = closer)
    eatMouthShift = { x = 110, y = 70, z = 0.45 },
    -- the enemy piece on the fork tip (screen pixels from the fork's anchor)
    piece = { scale = 0.13, offset = { x = 55, y = -95, z = 0 }, rotation = { x = -60, y = 0, z = 0 } },
    -- steak on a plate on the table (only the steak uses the plate)
    plate = { size = 0.45 },
    steakHeal = 20,       -- per bite
    steakRespawn = 20,    -- seconds until a new steak is served
    steakPiece = { scale = 0.1, offset = { x = 55, y = -95, z = 0 }, rotation = { x = -60, y = 0, z = 0 } },
  },
}
