-- Car wreck: when the crusher flattens the car, the engine blows up and the
-- car's own polygons are cut into chunks (frame poles, engine parts, wheels,
-- panels) that fly away hot, spin, fall, bounce and cool down.
--
-- While a piece is flying fast or still glowing hot it hurts: the game asks
-- wreck.hits(state, x, y, z, radius) for the player and the enemy.

local wreck = {}

local GRAVITY = 9.8
local COOL_TIME = 6.0  -- seconds from glowing orange to cold metal
local CELL = 0.55      -- chunk size (m): polygons in one cell fly as one piece

local function sub(a, b) return { a[1] - b[1], a[2] - b[2], a[3] - b[3] } end

-- rotate v by axis-angle (k must be unit length)
local function rotate(v, k, ca, sa)
  local kv = k[1] * v[1] + k[2] * v[2] + k[3] * v[3]
  local cx = k[2] * v[3] - k[3] * v[2]
  local cy = k[3] * v[1] - k[1] * v[3]
  local cz = k[1] * v[2] - k[2] * v[1]
  return { v[1] * ca + cx * sa + k[1] * kv * (1 - ca),
    v[2] * ca + cy * sa + k[2] * kv * (1 - ca),
    v[3] * ca + cz * sa + k[3] * kv * (1 - ca) }
end

-- polys: the car's polygons (world space) right now; blast = {x,y,z} the engine
function wreck.explode(polys, blast)
  local cells, order = {}, {}
  for _, poly in ipairs(polys) do
    if not poly.smoke and poly.color then
      local c = { 0, 0, 0 }
      for _, q in ipairs(poly.points) do
        c[1], c[2], c[3] = c[1] + q[1], c[2] + q[2], c[3] + q[3]
      end
      local n = #poly.points
      c[1], c[2], c[3] = c[1] / n, c[2] / n, c[3] / n
      local key = math.floor(c[1] / CELL) .. "," .. math.floor(c[2] / CELL) .. "," .. math.floor(c[3] / CELL)
      local cell = cells[key]
      if not cell then
        cell = { polys = {}, sum = { 0, 0, 0 } }
        cells[key] = cell
        order[#order + 1] = cell
      end
      cell.polys[#cell.polys + 1] = poly
      cell.sum = { cell.sum[1] + c[1], cell.sum[2] + c[2], cell.sum[3] + c[3] }
    end
  end
  local state = { pieces = {}, fire = {}, time = 0, blast = blast }
  for _, cell in ipairs(order) do
    local n = #cell.polys
    local centre = { cell.sum[1] / n, cell.sum[2] / n, cell.sum[3] / n }
    local faces, radius = {}, 0.1
    for _, poly in ipairs(cell.polys) do
      local loc = {}
      for i, q in ipairs(poly.points) do
        loc[i] = sub(q, centre)
        radius = math.max(radius, math.sqrt(loc[i][1] ^ 2 + loc[i][2] ^ 2 + loc[i][3] ^ 2))
      end
      faces[#faces + 1] = { loc = loc, normal = poly.normal, color = poly.color, noCull = poly.noCull }
    end
    -- thrown away from the engine, and up
    local away = sub(centre, blast)
    local d = math.sqrt(away[1] ^ 2 + away[2] ^ 2 + away[3] ^ 2)
    if d < 0.05 then away, d = { math.random() - 0.5, 1, math.random() - 0.5 }, 1 end
    local power = 3 + math.random() * 3.5
    power = power / (0.8 + d * 0.4)
    local axis = { math.random() - 0.5, math.random() - 0.5, math.random() - 0.5 }
    local al = math.sqrt(axis[1] ^ 2 + axis[2] ^ 2 + axis[3] ^ 2) + 1e-6
    state.pieces[#state.pieces + 1] = {
      faces = faces,
      x = centre[1], y = centre[2], z = centre[3],
      vx = away[1] / d * power + (math.random() - 0.5) * 2,
      vy = math.abs(away[2] / d) * power * 0.5 + 3 + math.random() * 3.5,
      vz = away[3] / d * power + (math.random() - 0.5) * 2,
      axis = { axis[1] / al, axis[2] / al, axis[3] / al },
      angle = 0,
      spin = (math.random() * 2 - 1) * 12,
      radius = math.min(radius, 0.9),
      heat = 0.75 + 0.25 * math.random(),
    }
  end
  -- fireball: bright puffs that grow, rise and fade; then dark smoke
  for i = 1, 34 do
    local a, e = math.random() * math.pi * 2, math.random() * 1.2
    local s = 1.5 + math.random() * 4
    state.fire[i] = {
      x = blast[1], y = blast[2] + 0.3, z = blast[3],
      vx = math.cos(a) * math.cos(e) * s, vy = math.sin(e) * s + 1.5, vz = math.sin(a) * math.cos(e) * s,
      size = 0.35 + math.random() * 0.4,
      life = 0, maxLife = 0.7 + math.random() * 1.1,
      smoke = i > 22,
    }
  end
  return state
end

function wreck.update(state, dt, groundAt)
  state.time = state.time + dt
  for _, p in ipairs(state.pieces) do
    p.heat = math.max(0, p.heat - dt / COOL_TIME)
    if not p.resting then
      p.vy = p.vy - GRAVITY * dt
      p.x, p.y, p.z = p.x + p.vx * dt, p.y + p.vy * dt, p.z + p.vz * dt
      p.angle = p.angle + p.spin * dt
      local edge = wreck.edge or 499.5 -- edge of the world
      if math.abs(p.x) > edge then p.x = edge * (p.x > 0 and 1 or -1); p.vx = -p.vx * 0.4 end
      if math.abs(p.z) > edge then p.z = edge * (p.z > 0 and 1 or -1); p.vz = -p.vz * 0.4 end
      local floor = groundAt(p.x, p.z) + p.radius * 0.35
      if p.y < floor then
        p.y = floor
        if p.vy < -1.5 then
          p.vy = -p.vy * 0.3 -- bounce
          p.vx, p.vz = p.vx * 0.6, p.vz * 0.6
          p.spin = p.spin * 0.5
        else
          p.vy = 0
          p.vx, p.vz = p.vx * (1 - math.min(1, dt * 6)), p.vz * (1 - math.min(1, dt * 6))
          p.spin = p.spin * (1 - math.min(1, dt * 6))
          if p.vx * p.vx + p.vz * p.vz < 0.01 then p.resting = true end
        end
      end
    end
  end
  for _, f in ipairs(state.fire) do
    f.life = f.life + dt
    local drag = 1 - math.min(1, dt * 2.5)
    f.vx, f.vz = f.vx * drag, f.vz * drag
    f.vy = f.vy * drag + (f.smoke and 1.2 or 0.6) * dt
    f.x, f.y, f.z = f.x + f.vx * dt, f.y + f.vy * dt, f.z + f.vz * dt
  end
end

-- Is something at (x, y, z) with this radius hit by a dangerous piece?
-- Dangerous = still flying fast, or glowing hot.
function wreck.hits(state, x, y, z, radius)
  for _, p in ipairs(state.pieces) do
    local speed2 = p.vx * p.vx + p.vy * p.vy + p.vz * p.vz
    if speed2 > 9 or p.heat > 0.35 then
      local dx, dy, dz = p.x - x, p.y - y, p.z - z
      local reach = p.radius * 0.7 + radius
      if dx * dx + dy * dy + dz * dz < reach * reach then return true end
    end
  end
  return false
end

-- World polygons of one piece (points, normal, color, heat).
function wreck.piecePolys(p)
  local ca, sa = math.cos(p.angle), math.sin(p.angle)
  local out = {}
  for _, f in ipairs(p.faces) do
    local pts = {}
    for i, l in ipairs(f.loc) do
      local r = rotate(l, p.axis, ca, sa)
      pts[i] = { p.x + r[1], p.y + r[2], p.z + r[3] }
    end
    out[#out + 1] = { points = pts, normal = rotate(f.normal, p.axis, ca, sa), color = f.color,
      noCull = f.noCull, heat = p.heat }
  end
  return out
end

-- Fire / smoke puffs still alive: { x, y, z, size, r, g, b, alpha }
function wreck.puffs(state)
  local out = {}
  for _, f in ipairs(state.fire) do
    local t = f.life / f.maxLife
    if t < 1 then
      local size = f.size * (1 + t * 2.2)
      if f.smoke then
        out[#out + 1] = { f.x, f.y, f.z, size * 1.3, 40, 38, 36, math.floor(150 * (1 - t)) }
      else
        local g = math.floor(220 - 170 * t)
        out[#out + 1] = { f.x, f.y, f.z, size, 255, g, math.floor(60 * (1 - t)), math.floor(235 * (1 - t * t)) }
      end
    end
  end
  return out
end

return wreck
