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
  self.half = { x = 0.025, y = 0.075, z = 0.045 }
  self.modelMesh = nil
  self.modelBounds = nil
  self.modelTextures = nil
  self.drawTriangle = nil
  self.modelScale = 1
  return self
end

function AmmoBlock:setScale(scale)
  self.modelScale = tonumber(scale) or 1
end

function AmmoBlock:setModel(mesh, bounds, textures, drawTriangle)
  if type(mesh) ~= "table" or #mesh == 0 then return false end
  self.modelMesh = mesh
  self.modelBounds = bounds
  self.modelTextures = textures
  self.drawTriangle = drawTriangle
  return true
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

function AmmoBlock:spawn(full)
  local cam = self.camera
  local fx,fz = math.sin(cam.yaw), math.cos(cam.yaw)
  local rx,rz = math.cos(cam.yaw), -math.sin(cam.yaw)
  local function rnd(a) return (math.random()-0.5)*2*a end
  local cameraHeight = cam.y
  local startY = math.max(0.35, cameraHeight - 0.55)
  local baseX = cam.x + fx*0.55 + rx*0.30
  local baseZ = cam.z + fz*0.55 + rz*0.30
  local spawnX,spawnZ=baseX,baseZ
  local foundClearPosition=false
  for back=0,1.2,0.2 do
    for side=-0.8,0.8,0.2 do
      local x=baseX-fx*back+rx*side
      local z=baseZ-fz*back+rz*side
      if not self:isBlockedAt(nil,x,startY,z) then
        spawnX,spawnZ=x,z
        foundClearPosition=true
        break
      end
    end
    if foundClearPosition then break end
  end
  local floor = self:floorAt({ x = spawnX, z = spawnZ, y = startY })
  startY = math.max(floor + 0.35, startY)
  self.dropped[#self.dropped+1] = {
    x = spawnX,
    y = startY,
    z = spawnZ,
    vx = rx*1.25 + fx*0.55 + rnd(0.22),
    vy = 0.35,
    vz = rz*1.25 + fz*0.55 + rnd(0.22),
    ax = rnd(1), ay = cam.yaw+rnd(0.8), az = rnd(1),
    wx = rnd(9), wy = rnd(7), wz = rnd(9),
    hx = self.half.x, hy = self.half.y, hz = self.half.z,
    full = full ~= false,
    resting = false,
  }
end

function AmmoBlock:spawnAt(full,x,y,z)
  self.dropped[#self.dropped+1] = {
    x=x,y=y,z=z,
    vx=0,vy=0,vz=0,
    ax=0,ay=0,az=0,
    wx=0,wy=0,wz=0,
    hx=self.half.x,hy=self.half.y,hz=self.half.z,
    full=full~=false,resting=true,
  }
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

function AmmoBlock:isBlockedAt(m,x,y,z)
  local radius
  local halfHeight
  if m then
    radius=math.sqrt(m.hx*m.hx+m.hy*m.hy+m.hz*m.hz)
    halfHeight=m.hy
  else
    radius=math.sqrt(self.half.x*self.half.x+self.half.y*self.half.y+self.half.z*self.half.z)
    halfHeight=self.half.y
  end
  for _,c in ipairs(self.cubes) do
    local h=c[4]*0.5
    if math.abs(x-c[1]) < h+radius and
      math.abs(z-c[3]) < h+radius and
      y+halfHeight > c[2]-h and y-halfHeight < c[2]+h then
      return true
    end
  end
  return false
end

function AmmoBlock:isOccluded(x,y,z)
  local cam=self.camera
  local dx,dy,dz=x-cam.x,y-cam.y,z-cam.z
  for _,c in ipairs(self.cubes) do
    local h=c[4]*0.5
    local near,far=0,1
    local origin={cam.x,cam.y,cam.z}
    local direction={dx,dy,dz}
    local minimum={c[1]-h,c[2]-h,c[3]-h}
    local maximum={c[1]+h,c[2]+h,c[3]+h}
    local intersects=true
    for axis=1,3 do
      local o,d=origin[axis],direction[axis]
      if math.abs(d)<0.000001 then
        if o<minimum[axis] or o>maximum[axis] then
          intersects=false
          break
        end
      else
        local first=(minimum[axis]-o)/d
        local second=(maximum[axis]-o)/d
        if first>second then first,second=second,first end
        near=math.max(near,first)
        far=math.min(far,second)
        if near>far then
          intersects=false
          break
        end
      end
    end
    if intersects and far>0.001 and near<0.999 then return true end
  end
  return false
end

function AmmoBlock:update(dt)
  local q = math.pi*0.5
  for _,m in ipairs(self.dropped) do
    if not m.resting then
      m.vy = m.vy - 18*dt
      local nextX=m.x+m.vx*dt
      if self:isBlockedAt(m,nextX,m.y,m.z) then
        m.vx=-m.vx*0.2
        m.wx=m.wx*0.7
      else
        m.x=nextX
      end
      local nextZ=m.z+m.vz*dt
      if self:isBlockedAt(m,m.x,m.y,nextZ) then
        m.vz=-m.vz*0.2
        m.wz=m.wz*0.7
      else
        m.z=nextZ
      end
      local nextY=m.y+m.vy*dt
      if self:isBlockedAt(m,m.x,nextY,m.z) then
        if m.vy>0 then
          m.vy=-m.vy*0.15
        else
          m.vy=0
        end
      else
        m.y=nextY
      end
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
        local penetration = (floor+0.005)-low
        local correction = math.min(penetration, math.max(0.002, 2.5*dt))
        m.y = m.y + correction
        if m.vy < 0 then
          m.vy = -m.vy*0.18
          m.vx = m.vx*0.82
          m.vz = m.vz*0.82
          m.wx, m.wy, m.wz = m.wx*0.72, m.wy*0.72, m.wz*0.72
        end
        if math.abs(m.vy) < 0.35 then m.vy = 0 end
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

function AmmoBlock:updatePickup(player, weapon, distance)
  if not player or not weapon then return 0 end
  distance = distance or 1.0
  local collected = 0
  local kept = {}
  for _,m in ipairs(self.dropped) do
    local dx,dz = player.x-m.x,player.z-m.z
    local dy = (player.y+0.8)-m.y
    if m.full and weapon.reserveAmmo < weapon.reserveCapacity and
      math.sqrt(dx*dx+dz*dz+dy*dy) <= distance then
      local rounds = math.min(weapon.magazineSize, weapon.reserveCapacity-weapon.reserveAmmo)
      weapon.reserveAmmo = weapon.reserveAmmo + rounds
      collected = collected + 1
    else
      kept[#kept+1] = m
    end
  end
  self.dropped = kept
  return collected
end

function AmmoBlock:drawDropped(onlyMagazine)
  if not self.modelMesh or not self.modelBounds or not self.drawTriangle then
    for _,m in ipairs(self.dropped) do
      if (not onlyMagazine or m == onlyMagazine) and not self:isOccluded(m.x,m.y,m.z) then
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
    return
  end

  local b=self.modelBounds
  local cx,cy,cz=(b.minX+b.maxX)*0.5,(b.minY+b.maxY)*0.5,(b.minZ+b.maxZ)*0.5
  local worldSize=0.12
  local modelSize=math.max(b.maxX-b.minX,b.maxY-b.minY,b.maxZ-b.minZ)
  local scale=worldSize/modelSize*(self.modelScale or 1)
  local triangles={}
  for _,m in ipairs(self.dropped) do
    if (not onlyMagazine or m == onlyMagazine) and not self:isOccluded(m.x,m.y,m.z) then
      local cX,sX=math.cos(m.ax),math.sin(m.ax)
      local cY,sY=math.cos(m.ay),math.sin(m.ay)
      local cZ,sZ=math.cos(m.az),math.sin(m.az)
      for _,triangle in ipairs(self.modelMesh) do
        local points,depth={},0
        local worldPoints={}
        local visible=true
        for i=1,3 do
          local v=triangle[i]
          local px=(v[1]-cx)*scale
          local py=(v[2]-cy)*scale
          local pz=(v[3]-cz)*scale
          local y1=py*cX-pz*sX
          local z1=py*sX+pz*cX
          local x2=px*cY+z1*sY
          local z2=-px*sY+z1*cY
          local x3=x2*cZ-y1*sZ
          local y3=x2*sZ+y1*cZ
          worldPoints[i]={m.x+x3,m.y+y3,m.z+z2}
          local sx,sy,d=self.project(m.x+x3,m.y+y3,m.z+z2)
          if not sx then visible=false break end
          points[i]={sx,sy,d}
          depth=depth+d
        end
        if depth and visible then
          local area=(points[2][1]-points[1][1])*(points[3][2]-points[1][2])-
            (points[2][2]-points[1][2])*(points[3][1]-points[1][1])
          if math.abs(area)>0.15 then
            triangles[#triangles+1]={points=points,depth=depth/3,source=triangle}
          end
        end
      end
    end
  end
  table.sort(triangles,function(a,b) return a.depth>b.depth end)
  for _,t in ipairs(triangles) do
    self.drawTriangle(t.points,t.source,self.modelTextures)
  end
end

return AmmoBlock