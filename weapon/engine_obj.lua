-- Loads the engine model (engine.obj exported from Roblox Studio) for the car.
--
-- The file is made of named parts. They are turned into car space (x right,
-- y up, z forward, metres), flat triangles are joined back into faces (so it
-- draws fast), and each part gets a job:
--   static     Engine1 (block), Exaust1/2
--   pump       EnginePartPump1: the tube on top, stays still
--   piston     Part2 (the piston) + Part1 (its end plate): slides in and out
--              of the tube along the same line, does not roll
--   spinX      EngineWheel1/2: the big wheel on the end, turns round its x axis
--   rope1/2    RopeHere1 + Part5/6, RopeHere2 + Part3/4: the two rope wheels,
--              turn round their upright axis
--   belt       FanBelt1..48: pieces of the rubber rope; they run round the loop
--
-- Roblox space is right handed (z points back), the game is left handed
-- (z points forward), so z is flipped: the exhaust (Roblox +z) ends up at the
-- back of the car.

local M = {}

local function readObj(path)
  local file = io.open(path, "r")
  if not file then return nil end
  local V, N, groups, cur = {}, {}, {}, nil
  for line in file:lines() do
    local kind, rest = line:match("^(%S+)%s+(.*)$")
    if kind == "v" then
      local x, y, z = rest:match("(%S+)%s+(%S+)%s+(%S+)")
      V[#V + 1] = { tonumber(x), tonumber(y), tonumber(z) }
    elseif kind == "vn" then
      local x, y, z = rest:match("(%S+)%s+(%S+)%s+(%S+)")
      N[#N + 1] = { tonumber(x), tonumber(y), tonumber(z) }
    elseif kind == "g" then
      cur = { name = rest:match("^(%S+)"), faces = {} }
      groups[#groups + 1] = cur
    elseif kind == "usemtl" and cur then
      cur.material = rest:match("^(%S+)")
    elseif kind == "f" and cur then
      local face = {}
      for token in rest:gmatch("%S+") do
        local v, _, n = token:match("^(%d+)/?(%d*)/?(%d*)")
        face[#face + 1] = { tonumber(v), tonumber(n) }
      end
      cur.faces[#cur.faces + 1] = face
    end
  end
  file:close()
  return V, N, groups
end

local function sub(a, b) return { a[1] - b[1], a[2] - b[2], a[3] - b[3] } end
local function dot(a, b) return a[1] * b[1] + a[2] * b[2] + a[3] * b[3] end
local function cross(a, b) return { a[2] * b[3] - a[3] * b[2], a[3] * b[1] - a[1] * b[3], a[1] * b[2] - a[2] * b[1] } end
local function norm(a)
  local l = math.sqrt(dot(a, a))
  if l < 1e-12 then return { 0, 1, 0 } end
  return { a[1] / l, a[2] / l, a[3] / l }
end

-- Join coplanar triangles of one part into single faces when they make a
-- convex shape (cylinder caps, box sides, the quads round a cylinder).
local function mergeFaces(tris)
  -- group triangles lying in the same plane (small tolerance)
  local clusters, order, planes = {}, {}, {}
  for _, t in ipairs(tris) do
    local n = t.n
    local d = dot(n, t.pts[1])
    local key
    for i, pl in ipairs(planes) do
      if dot(n, pl.n) > 0.9995 and math.abs(d - pl.d) < 0.002 then key = i; break end
    end
    if not key then
      planes[#planes + 1] = { n = n, d = d }
      key = #planes
      clusters[key] = {}
      order[#order + 1] = key
    end
    local list = clusters[key]
    list[#list + 1] = t
  end
  local out = {}
  for _, key in ipairs(order) do
    local list = clusters[key]
    if #list == 1 then
      out[#out + 1] = list[1]
    else
      local n = list[1].n
      local u = norm(cross(n, math.abs(n[2]) < 0.9 and { 0, 1, 0 } or { 1, 0, 0 }))
      local v = cross(n, u)
      local pts, seen, area = {}, {}, 0
      for _, t in ipairs(list) do
        area = area + 0.5 * math.sqrt(dot(cross(sub(t.pts[2], t.pts[1]), sub(t.pts[3], t.pts[1])),
          cross(sub(t.pts[2], t.pts[1]), sub(t.pts[3], t.pts[1]))))
        for _, p in ipairs(t.pts) do
          local k = string.format("%.4f,%.4f,%.4f", p[1], p[2], p[3])
          if not seen[k] then seen[k] = true; pts[#pts + 1] = { p, dot(p, u), dot(p, v) } end
        end
      end
      table.sort(pts, function(a, b) return a[2] < b[2] or (a[2] == b[2] and a[3] < b[3]) end)
      local function turn(o, a, b) return (a[2] - o[2]) * (b[3] - o[3]) - (a[3] - o[3]) * (b[2] - o[2]) end
      local hull = {}
      for _, p in ipairs(pts) do
        while #hull >= 2 and turn(hull[#hull - 1], hull[#hull], p) <= 1e-12 do hull[#hull] = nil end
        hull[#hull + 1] = p
      end
      local lower = #hull + 1
      for i = #pts - 1, 1, -1 do
        local p = pts[i]
        while #hull >= lower and turn(hull[#hull - 1], hull[#hull], p) <= 1e-12 do hull[#hull] = nil end
        hull[#hull + 1] = p
      end
      hull[#hull] = nil
      local hullArea = 0
      for i = 1, #hull do
        local a, b = hull[i], hull[i % #hull + 1]
        hullArea = hullArea + a[2] * b[3] - b[2] * a[3]
      end
      hullArea = math.abs(hullArea) * 0.5
      if #hull >= 3 and math.abs(hullArea - area) <= area * 0.02 + 1e-9 then
        local poly = {}
        for i, h in ipairs(hull) do poly[i] = h[1] end
        out[#out + 1] = { pts = poly, n = n }
      else
        for _, t in ipairs(list) do out[#out + 1] = t end
      end
    end
  end
  return out
end

-- Join pairs of neighbouring 4-sided faces that bend only a little (the
-- strips round a cylinder): half the faces, same look at game size.
local function pairStrips(faces, maxAngle)
  local cosMax = math.cos(math.rad(maxAngle))
  local function key(p) return string.format("%.4f,%.4f,%.4f", p[1], p[2], p[3]) end
  local edges = {}
  for fi, f in ipairs(faces) do
    if #f.pts == 4 then
      for i = 1, 4 do
        local a, b = key(f.pts[i]), key(f.pts[i % 4 + 1])
        local k = a < b and (a .. "|" .. b) or (b .. "|" .. a)
        edges[k] = edges[k] or {}
        table.insert(edges[k], fi)
      end
    end
  end
  local used, out = {}, {}
  for fi, f in ipairs(faces) do
    if not used[fi] then
      local merged
      if #f.pts == 4 then
        for i = 1, 4 do
          local u, v = f.pts[i], f.pts[i % 4 + 1]
          local ku, kv = key(u), key(v)
          local k = ku < kv and (ku .. "|" .. kv) or (kv .. "|" .. ku)
          for _, gi in ipairs(edges[k] or {}) do
            local g = faces[gi]
            if gi ~= fi and not used[gi] and dot(f.n, g.n) >= cosMax then
              -- polygon: v .. (rest of f) .. u, then the rest of g
              local poly = {}
              for j = 0, 3 do poly[#poly + 1] = f.pts[(i + j) % 4 + 1] end -- v, f..., u
              local start
              for j = 1, 4 do if key(g.pts[j]) == ku then start = j end end
              if start then
                for j = 1, 3 do
                  local q = g.pts[(start + j - 1) % 4 + 1]
                  if key(q) ~= kv then poly[#poly + 1] = q end
                end
                if #poly == 6 then
                  merged = { pts = poly, n = norm({ f.n[1] + g.n[1], f.n[2] + g.n[2], f.n[3] + g.n[3] }) }
                  used[gi] = true
                  break
                end
              end
            end
          end
          if merged then break end
        end
      end
      used[fi] = true
      out[#out + 1] = merged or f
    end
  end
  return out
end

local JOBS = {
  EngineWheel1 = "spinX", EngineWheel2 = "spinX",
  RopeHere1 = "rope1", Part5 = "rope1", Part6 = "rope1",
  RopeHere2 = "rope2", Part3 = "rope2", Part4 = "rope2",
  EnginePartPump1 = "pump", Part1 = "piston", Part2 = "piston",
}

-- opts: size (metres per Roblox stud), centreX, centreZ (where the block's
-- middle goes in the car), floorY (engine bottom height)
function M.load(path, opts)
  local V, N, groups = readObj(path)
  if not V then return nil end
  local s = opts.size
  -- block middle and engine bottom (in Roblox units)
  local block
  for _, g in ipairs(groups) do if g.name == "Engine1" then block = g end end
  if not block then return nil end
  local bmin, bmax = { math.huge, math.huge, math.huge }, { -math.huge, -math.huge, -math.huge }
  for _, f in ipairs(block.faces) do
    for _, c in ipairs(f) do
      local p = V[c[1]]
      for k = 1, 3 do bmin[k] = math.min(bmin[k], p[k]); bmax[k] = math.max(bmax[k], p[k]) end
    end
  end
  local yMin = math.huge
  for _, p in ipairs(V) do yMin = math.min(yMin, p[2]) end
  local bx, bz = (bmin[1] + bmax[1]) / 2, (bmin[3] + bmax[3]) / 2
  local function place(p)
    return { opts.centreX + (p[1] - bx) * s, opts.floorY + (p[2] - yMin) * s, opts.centreZ - (p[3] - bz) * s }
  end
  local function turnNormal(n) return norm({ n[1], n[2], -n[3] }) end

  local mesh = { static = {}, spinX = {}, rope1 = {}, rope2 = {}, belt = {}, pump = {}, piston = {} }
  local pumpPoints = {}
  local centres = {}
  for _, g in ipairs(groups) do
    local tris = {}
    local gmin, gmax = { math.huge, math.huge, math.huge }, { -math.huge, -math.huge, -math.huge }
    for _, f in ipairs(g.faces) do
      local pts, nsum = {}, { 0, 0, 0 }
      for i, c in ipairs(f) do
        pts[i] = place(V[c[1]])
        for k = 1, 3 do gmin[k] = math.min(gmin[k], pts[i][k]); gmax[k] = math.max(gmax[k], pts[i][k]) end
        local vn = c[2] and N[c[2]]
        if vn then nsum = { nsum[1] + vn[1], nsum[2] + vn[2], nsum[3] + vn[3] } end
      end
      -- flat face normal from the corners, pointing the way the file's
      -- (smooth) normals point
      local n = norm(cross(sub(pts[3], pts[1]), sub(pts[2], pts[1])))
      if dot(nsum, nsum) > 1e-12 and dot(n, turnNormal(nsum)) < 0 then n = { -n[1], -n[2], -n[3] } end
      tris[#tris + 1] = { pts = pts, n = n }
    end
    local centre = { (gmin[1] + gmax[1]) / 2, (gmin[2] + gmax[2]) / 2, (gmin[3] + gmax[3]) / 2 }
    if g.name == "EnginePartPump1" then
      for _, t in ipairs(tris) do for _, q in ipairs(t.pts) do pumpPoints[#pumpPoints + 1] = q end end
    end
    centres[g.name] = { centre = centre, min = gmin, max = gmax }
    local belt = g.name:match("^FanBelt")
    local faces = mergeFaces(tris)
    if not belt then faces = pairStrips(faces, 16) end
    local part = { name = g.name, faces = faces, belt = belt and true or false, centre = centre }
    local job = belt and "belt" or (JOBS[g.name] or "static")
    local list = mesh[job]
    list[#list + 1] = part
  end
  mesh.block = centres.Engine1
  -- pump drum: its middle, long axis (the way its points spread most) and radius
  if #pumpPoints > 0 then
    local c = { 0, 0, 0 }
    for _, q in ipairs(pumpPoints) do for k = 1, 3 do c[k] = c[k] + q[k] / #pumpPoints end end
    local C = { { 0, 0, 0 }, { 0, 0, 0 }, { 0, 0, 0 } }
    for _, q in ipairs(pumpPoints) do
      for i = 1, 3 do for j = 1, 3 do C[i][j] = C[i][j] + (q[i] - c[i]) * (q[j] - c[j]) end end
    end
    local axis = { 1, 0.1, 0.4 }
    for _ = 1, 60 do
      axis = norm({ C[1][1] * axis[1] + C[1][2] * axis[2] + C[1][3] * axis[3],
        C[2][1] * axis[1] + C[2][2] * axis[2] + C[2][3] * axis[3],
        C[3][1] * axis[1] + C[3][2] * axis[2] + C[3][3] * axis[3] })
    end
    if math.abs(axis[2]) < 0.1 then axis = norm({ axis[1], 0, axis[3] }) end -- it lies flat
    local lo, hi, radius = math.huge, -math.huge, 0
    for _, q in ipairs(pumpPoints) do
      local d = sub(q, c)
      local along = dot(d, axis)
      lo, hi = math.min(lo, along), math.max(hi, along)
      local off = sub(d, { axis[1] * along, axis[2] * along, axis[3] * along })
      radius = math.max(radius, math.sqrt(dot(off, off)))
    end
    mesh.pump.pivot, mesh.pump.axis, mesh.pump.radius = c, axis, radius
    mesh.pump.from, mesh.pump.to = lo, hi
    -- piston slides out through the end plate's side of the tube
    local plate = centres.Part1 or centres.Part2
    if plate then
      local out = dot(sub(plate.centre, c), axis) < 0 and -1 or 1
      mesh.piston.dir = { axis[1] * out, axis[2] * out, axis[3] * out }
      mesh.piston.stroke = (hi - lo) * 0.35
    end
  end
  mesh.wheelAxis = centres.EngineWheel1 and centres.EngineWheel1.centre
  mesh.rope1.pivot = centres.RopeHere1 and centres.RopeHere1.centre
  mesh.rope2.pivot = centres.RopeHere2 and centres.RopeHere2.centre
  if centres.RopeHere1 then mesh.ropeRadius = (centres.RopeHere1.max[1] - centres.RopeHere1.min[1]) / 2 end
  -- exhaust end: the back-most face of Exaust2 (or Exaust1)
  local ex = centres.Exaust2 or centres.Exaust1
  if ex then
    mesh.tip = { (ex.min[1] + ex.max[1]) / 2, (ex.min[2] + ex.max[2]) / 2, ex.min[3] }
    mesh.tipRadius = (ex.max[2] - ex.min[2]) / 2
  end

  -- rubber rope loop: two half circles round the rope wheels joined by
  -- straight runs; every belt piece remembers where on the loop it sits
  local A, B = mesh.rope1.pivot, mesh.rope2.pivot
  if A and B and #mesh.belt > 0 then
    local radius = 0
    for _, piece in ipairs(mesh.belt) do
      local c = piece.centre
      local da = math.sqrt((c[1] - A[1]) ^ 2 + (c[3] - A[3]) ^ 2)
      local db = math.sqrt((c[1] - B[1]) ^ 2 + (c[3] - B[3]) ^ 2)
      radius = radius + math.min(da, db)
    end
    radius = radius / #mesh.belt
    local dx, dz = B[1] - A[1], B[3] - A[3]
    local D = math.sqrt(dx * dx + dz * dz)
    local d = { dx / D, dz / D }
    local p = { -d[2], d[1] }
    local L = 2 * D + 2 * math.pi * radius
    -- position, tangent and outward direction at distance s round the loop
    local function at(s)
      s = s % L
      if s < D then
        return A[1] + p[1] * radius + d[1] * s, A[3] + p[2] * radius + d[2] * s, d[1], d[2], p[1], p[2]
      end
      s = s - D
      if s < math.pi * radius then
        local t = s / radius
        local ox, oz = math.cos(t) * p[1] + math.sin(t) * d[1], math.cos(t) * p[2] + math.sin(t) * d[2]
        return B[1] + ox * radius, B[3] + oz * radius, -math.sin(t) * p[1] + math.cos(t) * d[1],
          -math.sin(t) * p[2] + math.cos(t) * d[2], ox, oz
      end
      s = s - math.pi * radius
      if s < D then
        return B[1] - p[1] * radius - d[1] * s, B[3] - p[2] * radius - d[2] * s, -d[1], -d[2], -p[1], -p[2]
      end
      local t = math.pi + (s - D) / radius
      local ox, oz = math.cos(t) * p[1] + math.sin(t) * d[1], math.cos(t) * p[2] + math.sin(t) * d[2]
      return A[1] + ox * radius, A[3] + oz * radius, -math.sin(t) * p[1] + math.cos(t) * d[1],
        -math.sin(t) * p[2] + math.cos(t) * d[2], ox, oz
    end
    mesh.beltAt, mesh.beltLength, mesh.beltRadius = at, L, radius
    for _, piece in ipairs(mesh.belt) do
      local c = piece.centre
      local best, bestS = math.huge, 0
      for i = 0, 719 do
        local s = i / 720 * L
        local x, z = at(s)
        local e = (x - c[1]) ^ 2 + (z - c[3]) ^ 2
        if e < best then best, bestS = e, s end
      end
      local _, _, tx, tz, ox, oz = at(bestS)
      piece.s0 = bestS
      -- shape of the piece in its own loop frame (along, out, up)
      for _, f in ipairs(piece.faces) do
        f.loc = {}
        for i, q in ipairs(f.pts) do
          local rx, rz = q[1] - c[1], q[3] - c[3]
          f.loc[i] = { rx * tx + rz * tz, rx * ox + rz * oz, q[2] - c[2] }
        end
        f.nloc = { f.n[1] * tx + f.n[3] * tz, f.n[1] * ox + f.n[3] * oz, f.n[2] }
      end
      piece.y = c[2]
      -- keep only the faces you can see: the outside and the top of the rope
      local keep = {}
      for _, f in ipairs(piece.faces) do
        if f.nloc[2] > 0.6 or f.nloc[3] > 0.6 then keep[#keep + 1] = f end
      end
      piece.faces = keep
    end
  end
  return mesh
end

-- shared with other OBJ models (the plane)
M.readObj, M.mergeFaces, M.pairStrips = readObj, mergeFaces, pairStrips

return M
