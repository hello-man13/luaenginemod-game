return {
  walkRate = 8,
  legSwing = 32,
  armSwing = 20,
  -- Running only (degrees): lift the arms out to the sides and turn them so
  -- the bent forearms point outward (wide, like skipping), not across the chest.
  runArmSpread = 20,
  runArmTwist = 30,
  -- Combine enemy: both hands on the pistol (degrees, solved so the hands meet
  -- on the grip). aim = arms out at you (chase/attack); ready = gun held low
  -- in front (patrol/search). aimTilt: how far the upper body bends to point
  -- the gun up/down at you (1 = fully).
  enemyPistol = {
    aim = { right = { upper = { x = -68, y = -15, z = -72 }, forearm = { x = 0, y = 43, z = -28 } },
      left = { upper = { x = 93, y = 19, z = -63 }, forearm = { x = 0, y = -65, z = -8 } } },
    ready = { right = { upper = { x = 59, y = -32, z = -37 }, forearm = { x = 0, y = -54, z = -3 } },
      left = { upper = { x = 32, y = 36, z = -27 }, forearm = { x = 0, y = -5, z = -58 } } },
    aimTilt = 1,
    spineSign = -1, -- which way the chest bends so the gun points up at you
  },
  bodyArms = {
    position = {
      right = { x = 0, y = 0, z = 0 },
      left = { x = 0, y = 0, z = 0 },
    },
    rotation = {
      right = { x = 0, y = 0, z = 0 },
      left = { x = 0, y = 0, z = 0 },
    },
  },
  firstPerson = {
    scale = 1.15,
    depth = 1.15,
    vertical = -1.55,
    bodyPosition = { x = 0, y = -0.3, z = -1.15 },
    bodyRotation = { x = 0, y = 180, z = 0 },
    weaponPoses = {
      crowbar = { position = { x = 0, y = 0, z = 0 }, rotation = { x = 0, y = 0, z = 0 } },
      pistol = { position = { x = 0, y = 0, z = 0 }, rotation = { x = 0, y = 0, z = 0 } },
      pistolReload = { position = { x = 0, y = 0, z = 0 }, rotation = { x = 0, y = 0, z = 0 } },
      crossbow = { position = { x = 0.22, y = -0.03, z = -0.02 }, rotation = { x = 0, y = 0, z = 0 } },
      crossbowReload = { position = { x = 0.22, y = -0.03, z = -0.02 }, rotation = { x = 0, y = 0, z = 0 } },
      bow = { position = { x = 0.22, y = -0.03, z = -0.02 }, rotation = { x = 0, y = 0, z = 0 } },
      portalgun = { position = { x = -0.05, y = -0.09, z = -0.01 }, rotation = { x = 0, y = 0, z = 0 } },
    },
    -- First-person walk/run shake: small on purpose (running is about 2x walking).
    walk = {
      armSwing = 2,
      forearmSwing = 1,
      sway = { x = 0.008, y = 0.008, z = 0.003 },
      bob = 0.006,
    },
  },
  armPosition = {
    right = { x = 0, y = 0, z = 0 },
    left = { x = 0, y = 0, z = 0 },
  },
  armRotation = {
    right = { x = 0, y = 0, z = 0 },
    left = { x = 0, y = 0, z = 0 },
  },
  -- Weapon select animation. Values are joint rotations in degrees.
  -- upper = shoulder-to-elbow bone; forearm = elbow-to-wrist bone.
  equip = {
    duration = 0.32,
    right = { upper = { x = 8, y = 0, z = -5 }, forearm = { x = -8, y = 0, z = 0 } },
    left = { upper = { x = 8, y = 0, z = 5 }, forearm = { x = -8, y = 0, z = 0 } },
  },
  -- Idle holding poses. Only the listed arm holds each weapon.
  weaponHold = {
    crowbar = {
      right = { upper = { x = 36, y = 100, z = -18 }, forearm = { x = 0, y = 0, z = -4 } },
      left = { upper = { x = 0, y = 0, z = 0 }, forearm = { x = 0, y = 0, z = 0 } },
    },
    pistol = {
      right = { upper = { x = 36, y = 100, z = -18} , forearm = { x = -32, y = 0, z = 0 } },
      left = { upper = { x = 0, y = 0, z = 0 }, forearm = { x = 0, y = 0, z = 0 } },
    },
    -- Solved so the right hand holds the handle and the left hand the front of the rail.
    crossbow = {
      right = { upper = { x = -34, y = 52, z = -63 }, forearm = { x = 110, y = 19, z = 0 } },
      left = { upper = { x = -22, y = 51, z = 67 }, forearm = { x = -36, y = 24, z = 0 } },
    },
    -- Portal gun, both hands: left on the blue handle, right on the orange one.
    portalgun = {
      right = { upper = { x = 58, y = -43, z = -95 }, forearm = { x = -41, y = 12, z = 0 } },
      left = { upper = { x = -38, y = 27, z = 61 }, forearm = { x = 43, y = -119, z = 0 } },
    },
    -- Fork and knife: knife in the right hand, fork in the left (mirrored).
    forkknife = {
      right = { upper = { x = 36, y = 100, z = -18 }, forearm = { x = 0, y = 0, z = -4 } },
      left = { upper = { x = 36, y = -100, z = 18 }, forearm = { x = 0, y = 0, z = 4 } },
    },
    -- Left arm while the bow has been fired (crossbow empty).
    crossbowEmpty = {
      left = { upper = { x = -46, y = 51, z = 80 }, forearm = { x = -14, y = 24, z = -12 } },
    },
  },
  -- Left arm keyframes for pistol reload stages; at is normalized from 0 to 1.
  pistolReload = {
    stage1 = {
      { at = 0, upper = { x = 0, y = -100, z = 12 }, forearm = { x = 100, y = -90, z = 0 } },
      { at = 0.18, upper = { x = 100, y = -100, z = 28 }, forearm = { x = 100, y = -100, z = -12 } },
      { at = 0.58, upper = { x = 0, y = 0, z = 36 }, forearm = { x = 0, y = 0, z = -18 } },
      { at = 1, upper = { x = 48, y = 0, z = 12 }, forearm = { x = -42, y = 0, z = 0 } },
    },
    stage2 = {
      { at = 0, upper = { x = 0, y = 100, z = 12 }, forearm = { x = -100, y = 90, z = -16 } },
      { at = 0.32, upper = { x = -100, y = 0, z = 36 }, forearm = { x = -66, y = 0, z = -18 } },
      { at = 0.68, upper = { x = 32, y = 0, z = 24 }, forearm = { x = -56, y = 0, z = -8 } },
      { at = 1, upper = { x = 48, y = 0, z = 12 }, forearm = { x = -42, y = 0, z = 0 } },
    },
  },
  -- Left arm working the crossbow pump (R): from the hold on the pump, pull
  -- it back toward you (elbow bends), push it forward again. at 0..1 of the
  -- whole pump (pull + push in weapon/animation.lua crossbow.pump).
  crossbowPump = {
    { at = 0, upper = { x = -22, y = 51, z = 67 }, forearm = { x = -36, y = 24, z = 0 } },
    { at = 0.53, upper = { x = -22, y = 51, z = 50 }, forearm = { x = -62, y = 24, z = 0 } },
    { at = 1, upper = { x = -22, y = 51, z = 67 }, forearm = { x = -36, y = 24, z = 0 } },
  },
  -- Left arm keyframes while retrieving and remounting the crossbow bow.
  crossbowReload = {
    -- hand on the bow in its pocket, then carrying it up, then back to the rail grip
    { at = 0, upper = { x = -32, y = 33, z = 64 }, forearm = { x = -24, y = 50, z = 0 } },
    { at = 0.5, upper = { x = -50, y = 67, z = 39 }, forearm = { x = -17, y = 15, z = 0 } },
    { at = 1, upper = { x = -22, y = 51, z = 67 }, forearm = { x = -36, y = 24, z = 0 } },
  },
  -- Eating with the fork and knife (each model follows its hand). Times match
  -- the phases in weapon/animation.lua (forkknife: holdAt, cutStart, ...).
  -- Right arm (knife): saws back and forth while the fork holds, then rests.
  forkKnifeEat = {
    { at = 0, upper = { x = 36, y = 100, z = -18 }, forearm = { x = 0, y = 0, z = -4 } },
    { at = 0.14, upper = { x = 20, y = 100, z = -30 }, forearm = { x = 0, y = 0, z = -4 } },
    { at = 0.2, upper = { x = 28, y = 85, z = -24 }, forearm = { x = 0, y = 0, z = -4 } },
    { at = 0.26, upper = { x = 20, y = 100, z = -30 }, forearm = { x = 0, y = 0, z = -4 } },
    { at = 0.32, upper = { x = 28, y = 85, z = -24 }, forearm = { x = 0, y = 0, z = -4 } },
    { at = 0.4, upper = { x = 20, y = 100, z = -30 }, forearm = { x = 0, y = 0, z = -4 } },
    { at = 0.48, upper = { x = 36, y = 100, z = -18 }, forearm = { x = 0, y = 0, z = -4 } },
    { at = 1, upper = { x = 36, y = 100, z = -18 }, forearm = { x = 0, y = 0, z = -4 } },
  },
  -- Left arm (fork): pin the food, hold while cutting, bring the piece up to
  -- the mouth, chew, back.
  forkKnifeEatLeft = {
    { at = 0, upper = { x = 36, y = -100, z = 18 }, forearm = { x = 0, y = 0, z = 4 } },
    { at = 0.12, upper = { x = 20, y = -100, z = 30 }, forearm = { x = 0, y = 0, z = 4 } },
    { at = 0.53, upper = { x = 20, y = -100, z = 30 }, forearm = { x = 0, y = 0, z = 4 } },
    { at = 0.68, upper = { x = 76, y = -131, z = 15 }, forearm = { x = 3, y = -1, z = 27 } },
    { at = 0.9, upper = { x = 76, y = -131, z = 15 }, forearm = { x = 3, y = -1, z = 27 } },
    { at = 1, upper = { x = 36, y = -100, z = 18 }, forearm = { x = 0, y = 0, z = 4 } },
  },
  -- Right arm keyframes for a crowbar swing; at is normalized from 0 to 1.
  crowbarSwing = {
    { at = 0, upper = { x = 36, y = 100, z = -18 }, forearm = { x = 36, y = 100, z = -18 } },
    { at = 0.5, upper = { x = 36, y = -100, z = -18 }, forearm = { x = 36, y = 100, z = -18 } },
    { at = 1, upper = { x = 36, y = 100, z = -18 }, forearm = { x = 36, y = -100, z = -18 } },
  },
  -- Freecam (third-person body) only. Same layout as weaponHold / equip /
  -- pistolReload / crossbowReload / crowbarSwing above, but the arms bend
  -- forward so the body looks right when seen from outside. Each hand reaches
  -- the same spot as the first-person animation at every keyframe.
  -- First person never reads this table.
  freecamPoses = {
    -- Weapon held in the right hand in freecam / multiplayer.
    -- length: size in metres. rotation: degrees, turns the model so it points
    -- forward. grip: point on the weapon that sits in the palm, as a fraction of
    -- length (x right, y up, z forward, from the model's centre).
    weapons = {
      crowbar = { length = 0.75, rotation = { x = 0, y = -140, z = 0 }, flipZ = true,
        grip = { x = 0, y = -0.38, z = -0.08 } },
      pistol = { length = 0.24, rotation = { x = 10, y = 20, z = 5 }, flipZ = true,
        grip = { x = 0, y = -0.15, z = -0.7 } },
      portalgun = { length = 0.7, rotation = { x = 0, y = -90, z = 0 }, flipZ = true,
        grip = { x = 0.1, y = -0.25, z = -0.25 } },
      crossbow = { length = 0.85, rotation = { x = 0, y = -90, z = 0 }, flipZ = false,
        grip = { x = 0, y = -0.12, z = -0.40 } },
      forkknife = { length = 0.3, rotation = { x = 0, y = -140, z = 0 }, flipZ = true,
        grip = { x = 0, y = -0.3, z = 0 } },
    },
    equip = {
      duration = 0.32,
      right = { upper = { x = 8, y = -2, z = 5 }, forearm = { x = -8, y = 10, z = 1 } },
      left = { upper = { x = 8, y = -7, z = -5 }, forearm = { x = -8, y = 13, z = 0 } },
    },
    weaponHold = {
      -- both hands, matching first person: left on blue, right on orange
      portalgun = {
        right = { upper = { x = 36, y = 16, z = 82 }, forearm = { x = -49, y = -1, z = -5 } },
        left = { upper = { x = -42, y = -38, z = -76 }, forearm = { x = 6, y = 3, z = -8 } },
      },
      crowbar = { right = { upper = { x = -28, y = 48, z = 44 }, forearm = { x = 0, y = 0, z = 17 } }, left = { upper = { x = 0, y = 0, z = 0 }, forearm = { x = 0, y = 0, z = 0 } } },
      pistol = { right = { upper = { x = -31, y = 70, z = 12 }, forearm = { x = -25, y = -1, z = 15 } }, left = { upper = { x = 0, y = 0, z = 0 }, forearm = { x = 0, y = 0, z = 0 } } },
      crossbow = {
        right = { upper = { x = -41, y = 41, z = 28 }, forearm = { x = -41, y = 4, z = 82 } },
        left = { upper = { x = -44, y = -66, z = -59 }, forearm = { x = -28, y = -8, z = 0 } },
      },
      forkknife = { right = { upper = { x = -28, y = 48, z = 44 }, forearm = { x = 0, y = 0, z = 17 } },
        left = { upper = { x = -28, y = -48, z = -44 }, forearm = { x = 0, y = 0, z = -17 } } },
      crossbowEmpty = { left = { upper = { x = -59, y = -39, z = -72 }, forearm = { x = -12, y = -34, z = -5 } } },
    },
    pistolReload = {
      stage1 = {
        { at = 0, upper = { x = -24, y = -37, z = 16 }, forearm = { x = -70, y = -22, z = 17 } },
        { at = 0.18, upper = { x = -52, y = -45, z = -57 }, forearm = { x = -66, y = -32, z = 27 } },
        { at = 0.58, upper = { x = 31, y = 34, z = -4 }, forearm = { x = -7, y = 8, z = -22 } },
        { at = 1, upper = { x = 1, y = -10, z = -12 }, forearm = { x = 53, y = -16, z = -14 } },
      },
      stage2 = {
        { at = 0, upper = { x = -30, y = -96, z = 8 }, forearm = { x = 6, y = 1, z = -42 } },
        { at = 0.32, upper = { x = -60, y = 30, z = 18 }, forearm = { x = -72, y = 11, z = 3 } },
        { at = 0.68, upper = { x = -2, y = 43, z = -6 }, forearm = { x = 56, y = 7, z = -11 } },
        { at = 1, upper = { x = 1, y = -10, z = -12 }, forearm = { x = 53, y = -16, z = -14 } },
      },
    },
    crossbowPump = {
      { at = 0, upper = { x = -44, y = -66, z = -59 }, forearm = { x = -28, y = -8, z = 0 } },
      { at = 0.53, upper = { x = -44, y = -66, z = -42 }, forearm = { x = -54, y = -8, z = 0 } },
      { at = 1, upper = { x = -44, y = -66, z = -59 }, forearm = { x = -28, y = -8, z = 0 } },
    },
    crossbowReload = {
      { at = 0, upper = { x = -33, y = -47, z = -66 }, forearm = { x = -21, y = -24, z = 2 } },
      { at = 0.5, upper = { x = -80, y = -66, z = -39 }, forearm = { x = 6, y = 0, z = -3 } },
      { at = 1, upper = { x = -44, y = -66, z = -59 }, forearm = { x = -28, y = -8, z = 0 } },
    },
    -- eating: left hand (fork) holds, right hand (knife) saws, then the fork
    -- takes the piece to the mouth
    forkKnifeEat = {
      { at = 0, upper = { x = -28, y = 48, z = 44 }, forearm = { x = 0, y = 0, z = 17 } },
      { at = 0.14, upper = { x = -45, y = 30, z = 20 }, forearm = { x = -20, y = 0, z = 10 } },
      { at = 0.2, upper = { x = -40, y = 40, z = 30 }, forearm = { x = -35, y = 0, z = 10 } },
      { at = 0.26, upper = { x = -45, y = 30, z = 20 }, forearm = { x = -20, y = 0, z = 10 } },
      { at = 0.32, upper = { x = -40, y = 40, z = 30 }, forearm = { x = -35, y = 0, z = 10 } },
      { at = 0.4, upper = { x = -45, y = 30, z = 20 }, forearm = { x = -20, y = 0, z = 10 } },
      { at = 0.48, upper = { x = -28, y = 48, z = 44 }, forearm = { x = 0, y = 0, z = 17 } },
      { at = 1, upper = { x = -28, y = 48, z = 44 }, forearm = { x = 0, y = 0, z = 17 } },
    },
    forkKnifeEatLeft = {
      { at = 0, upper = { x = -28, y = -48, z = -44 }, forearm = { x = 0, y = 0, z = -17 } },
      { at = 0.12, upper = { x = -45, y = -30, z = -20 }, forearm = { x = -20, y = 0, z = -10 } },
      { at = 0.53, upper = { x = -45, y = -30, z = -20 }, forearm = { x = -20, y = 0, z = -10 } },
      { at = 0.68, upper = { x = -40, y = -30, z = -30 }, forearm = { x = -110, y = 0, z = -10 } },
      { at = 0.9, upper = { x = -40, y = -30, z = -30 }, forearm = { x = -110, y = 0, z = -10 } },
      { at = 1, upper = { x = -28, y = -48, z = -44 }, forearm = { x = 0, y = 0, z = -17 } },
    },
    crowbarSwing = {
      { at = 0, upper = { x = -47, y = 34, z = 18 }, forearm = { x = -25, y = 68, z = -9 } },
      { at = 0.5, upper = { x = 32, y = -27, z = 2 }, forearm = { x = -54, y = -43, z = 24 } },
      { at = 1, upper = { x = 59, y = -53, z = 16 }, forearm = { x = 3, y = 2, z = 22 } },
    },
  },
  -- Sitting in the car / plane (degrees). Legs bent at the hip and knee,
  -- both hands forward on the steering wheel (car) or the control stick
  -- (plane). car: the starting grip; the game moves the hands round the rim
  -- with the wheel. plane: arms stay still (the stick doesn't move).
  sit = {
    thigh = 82, knee = 88, lean = -6,
    car = {
      right = { upper = { x = -20, y = 20, z = 55 }, forearm = { x = 0, y = 0, z = 40 } },
      left = { upper = { x = -20, y = -20, z = -55 }, forearm = { x = 0, y = 0, z = -40 } },
    },
    -- plane: right hand on the stick, left hand resting on the leg
    plane = {
      right = { upper = { x = -55, y = 30, z = 45 }, forearm = { x = 0, y = 0, z = 35 } },
      left = { upper = { x = -50, y = -10, z = -35 }, forearm = { x = 0, y = 0, z = -40 } },
    },
    -- passenger seat (Lua 3D Engine Mod): both hands resting on the legs
    passenger = {
      right = { upper = { x = -50, y = 10, z = 35 }, forearm = { x = 0, y = 0, z = 40 } },
      left = { upper = { x = -50, y = -10, z = -35 }, forearm = { x = 0, y = 0, z = -40 } },
    },
  },
}
