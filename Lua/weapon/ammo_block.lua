-- weapon/ammo_block.lua
local AmmoBlock = {}
AmmoBlock.__index = AmmoBlock

local FACES  = {{1,2,4,3},{5,6,8,7},{1,2,6,5},{3,4,8,7},{1,3,7,5},{2,4,8,6}}
local SHADES = {0.8,1.0,0.7,1.1,0.9,0.75}
local BASE   = {58,62,68}

function AmmoBlock.new(deps)
  local self = setmetatable({}, AmmoBlock)
  self.camera  = deps.camera
  self.cubes   = deps.cubes
  self.project = deps.project
  self.fill    = deps.fill
  self.dropped = {}
  self.maxDropped = 8
  self.half = { x = 0.025, y = 0.075, z = 0.045 }
  return self
end

local function rotate(m, px, py, pz)
  local cX,sX = math.cos(m.ax), math.sin(m.ax)
  local cY,sY = math.cos(m.ay), math.sin(m.ay)
  local cZ,sZ = math.cos(m.az), math.sin(m.az)
  local y1 = py*cX - pz*sX
  local z1 = py*sX + pz*cX
  local x2 = px*cY + z1*sY
  local z2 = -px*sY + z1*cY
  local x3 = x2*cZ - y1*sZ
  local y3 = x2*sZ + y1*cZ
  return x3, y3, z2
end

function AmmoBlock:drawBox(pts, farFirstDescending)
  local order = {}
  for i,f in ipairs(FACES) do
    local d = 0
    for _,c in ipairs(f) do d = d + pts[c][3] end
    order[#order+1] = { i, d }
  end
  if farFirstDescending then
    table.sort(order, function(a,b) return a[2]>b[2] end)
  else
    table.sort(order, function(a,b) return a[2]<b[2] end)
  end
  for _,o in ipairs(order) do
    local f, s = FACES[o[1]], SHADES[o[1]]
    self.fill({ pts[f[1]], pts[f[2]], pts[f[3]], pts[f[4]] },
      math.floor(BASE[1]*s), math.floor(BASE[2]*s), math.floor(BASE[3]*s))
  end
end

function AmmoBlock:drawOnGun(ctx)
  local weapon, xf, ai, sign = ctx.weapon, ctx.xf, ctx.ai, ctx.sign
  local ranges, scale, unit = ctx.ranges, ctx.scale, ctx.unit
  local mg = ctx.cfg.magazine or {}

  local progress = 1
  if weapon.reloadStage == 1 then
    local u = weapon.reloadTime / weapon.reload1Duration
    progress = math.max(0, (u-0.45)/0.55) * 0.8
  elseif weapon.reloadStage == 2 then
    progress = 0.8 + 0.2*math.min(1, weapon.reloadTime / weapon.reload2Duration)
  end
  if progress <= 0 then return end

  local others = {}
  for i=1,3 do if i~=ai then others[#others+1] = i end end
  local hi, wi = others[1], others[2]
  if ranges[wi] > ranges[hi] then hi, wi = wi, hi end

  local half = { ranges[1]*scale*0.5, ranges[2]*scale*0.5, ranges[3]*scale*0.5 }
  local function screenY(axis, v)
    local p = {0,0,0}; p[axis] = v
    local _, yy = xf(p[1], p[2], p[3])
    return yy
  end
  local downSign = screenY(hi, half[hi]) > screenY(hi, -half[hi]) and 1 or -1

  local ml = (mg.length or 0.07)*unit
  local mh = (mg.height or 0.16)*unit
  local mw = (mg.width  or 0.05)*unit
  local center = {0,0,0}
  center[ai] = -sign*(mg.back or 0.12)*unit
  center[hi] = downSign*(half[hi] - mh*0.5 + (mg.down or 0.02)*unit)
  center[wi] = (mg.side or 0)*unit
  local ext = {0,0,0}
  ext[ai] = ml*0.5; ext[hi] = mh*0.5; ext[wi] = mw*0.5

  local dropPx = (1-progress) * (ctx.screenHeight or 720) * 0.35
  local pts = {}
  for ix=0,1 do for iy=0,1 do for iz=0,1 do
    local sx,sy,d = xf(center[1]+(ix*2-1)*ext[1],
                       center[2]+(iy*2-1)*ext[2],
                       center[3]+(iz*2-1)*ext[3])
    pts[ix*4+iy*2+iz+1] = { sx, sy+dropPx, d }
  end end end
  self:drawBox(pts, false)
end

function AmmoBlock:spawn()
  local cam = self.camera
  local fx,fz = math.sin(cam.yaw), math.cos(cam.yaw)
  local rx,rz = math.cos(cam.yaw), -math.sin(cam.yaw)
  local function rnd(a) return (math.random()-0.5)*2*a end
  self.dropped[#self.dropped+1] = {
    x = cam.x + fx*0.55 + rx*0.30,
    y = cam.y - 0.45,
    z = cam.z + fz*0.55 + rz*0.30,
    vx = rx*0.9 + fx*0.4 + rnd(0.2),
    vy = -0.3,
    vz = rz*0.9 + fz*0.4 + rnd(0.2),
    ax = rnd(1), ay = rnd(3), az = rnd(1),
    wx = rnd(8), wy = rnd(6), wz = rnd(8),
    hx = self.half.x, hy = self.half.y, hz = self.half.z,
    resting = false,
  }
  if #self.dropped > self.maxDropped then table.remove(self.dropped, 1) end
end

function AmmoBlock:floorAt(m)
  local top = 0
  for _,c in ipairs(self.cubes) do
    local h = c[4]*0.5
    local t = c[2]+h
    if math.abs(m.x-c[1])<=h and math.abs(m.z-c[3])<=h and t<=m.y+0.3 and t>top then
      top = t
    end
  end
  return top
end

function AmmoBlock:update(dt)
  local q = math.pi*0.5
  for _,m in ipairs(self.dropped) do
    if not m.resting then
      m.vy = m.vy - 18*dt
      m.x = m.x + m.vx*dt
      m.y = m.y + m.vy*dt
      m.z = m.z + m.vz*dt
      m.ax = m.ax + m.wx*dt
      m.ay = m.ay + m.wy*dt
      m.az = m.az + m.wz*dt

      local low = math.huge
      for sx=-1,1,2 do for sy=-1,1,2 do for sz=-1,1,2 do
        local _,oy = rotate(m, sx*m.hx, sy*m.hy, sz*m.hz)
        low = math.min(low, m.y+oy)
      end end end

      local floor = self:floorAt(m)
      local grounded = false
      if low <= floor+0.005 then
        grounded = true
        m.y = m.y + (floor-low)
        if m.vy < 0 then
          m.vy = -m.vy*0.3
          m.vx = m.vx*0.7
          m.vz = m.vz*0.7
          m.wx, m.wy, m.wz = m.wx*0.6, m.wy*0.6, m.wz*0.6
        end
        if math.abs(m.vy) < 0.6 then m.vy = 0 end
      end

      if grounded then
        local fr = math.max(0, 1-8*dt)
        m.vx, m.vz = m.vx*fr, m.vz*fr
        local ad = math.max(0, 1-6*dt)
        m.wx, m.wy, m.wz = m.wx*ad, m.wy*ad, m.wz*ad
        local k = math.min(1, 10*dt)
        m.ax = m.ax + (math.floor(m.ax/q+0.5)*q - m.ax)*k
        m.az = m.az + (math.floor(m.az/q+0.5)*q - m.az)*k

        local speed = math.abs(m.vx)+math.abs(m.vz)
        local spin = math.abs(m.wx)+math.abs(m.wy)+math.abs(m.wz)
        if speed < 0.05 and spin < 0.3 and m.vy == 0 then
          m.resting = true
          m.ax = math.floor(m.ax/q+0.5)*q
          m.az = math.floor(m.az/q+0.5)*q
          m.vx, m.vz, m.wx, m.wy, m.wz = 0,0,0,0,0
        end
      end
    end
  end
end

function AmmoBlock:drawDropped()
  for _,m in ipairs(self.dropped) do
    local pts, ok = {}, true
    for ix=0,1 do for iy=0,1 do for iz=0,1 do
      local ox,oy,oz = rotate(m, (ix*2-1)*m.hx, (iy*2-1)*m.hy, (iz*2-1)*m.hz)
      local sx,sy,d = self.project(m.x+ox, m.y+oy, m.z+oz)
      if not sx then ok = false end
      pts[ix*4+iy*2+iz+1] = { sx, sy, d }
    end end end
    if ok then self:drawBox(pts, true) end
  end
end

return AmmoBlock