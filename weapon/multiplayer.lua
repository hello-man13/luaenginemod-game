local ffi = require("ffi")
local windows = package.config:sub(1, 1) == "\\"
local maxPlayers = 12

ffi.cdef[[
typedef unsigned short game_net_u16;
typedef unsigned int game_net_u32;
game_net_u16 htons(game_net_u16 value);
game_net_u32 inet_addr(const char *text);
]]

local system
local process
if windows then
  ffi.cdef[[
  typedef struct {
    game_net_u16 sin_family;
    game_net_u16 sin_port;
    game_net_u32 sin_addr;
    char sin_zero[8];
  } game_net_sockaddr_in;
  typedef struct {
    game_net_u16 sa_family;
    char sa_data[14];
  } game_net_sockaddr;
  typedef unsigned long long game_net_socket;
  typedef unsigned long game_net_ulong;
  unsigned long GetCurrentProcessId(void);
  int WSAStartup(game_net_u16 version, void *data);
  int WSACleanup(void);
  int WSAGetLastError(void);
  game_net_socket socket(int family, int type, int protocol);
  int bind(game_net_socket socket, const game_net_sockaddr *address, int length);
  int ioctlsocket(game_net_socket socket, long command, game_net_ulong *value);
  int sendto(game_net_socket socket, const char *buffer, int length, int flags,
    const game_net_sockaddr *address, int addressLength);
  int connect(game_net_socket socket, const game_net_sockaddr *address, int length);
  int listen(game_net_socket socket, int backlog);
  int getsockname(game_net_socket socket, game_net_sockaddr *address, int *length);
  int recvfrom(game_net_socket socket, char *buffer, int length, int flags,
    game_net_sockaddr *address, int *addressLength);
  int closesocket(game_net_socket socket);
  ]]
  system = ffi.load("ws2_32")
  process = ffi.load("kernel32")
else
  ffi.cdef[[
  typedef struct {
    unsigned char sin_len;
    unsigned char sin_family;
    game_net_u16 sin_port;
    game_net_u32 sin_addr;
    char sin_zero[8];
  } game_net_sockaddr_in;
  typedef struct {
    unsigned char sa_len;
    unsigned char sa_family;
    char sa_data[14];
  } game_net_sockaddr;
  int getpid(void);
  typedef struct {
    unsigned char sa_len;
    unsigned char sa_family;
    char sa_data[14];
  } game_net_sockaddr_header;
  typedef struct game_net_ifaddrs {
    struct game_net_ifaddrs *ifa_next;
    char *ifa_name;
    unsigned int ifa_flags;
    struct game_net_sockaddr *ifa_addr;
    struct game_net_sockaddr *ifa_netmask;
    struct game_net_sockaddr *ifa_broadaddr;
    void *ifa_data;
  } game_net_ifaddrs;
  int getifaddrs(game_net_ifaddrs **interfaces);
  void freeifaddrs(game_net_ifaddrs *interfaces);
  int socket(int family, int type, int protocol);
  int bind(int socket, const game_net_sockaddr *address, unsigned int length);
  int fcntl(int socket, int command, ...);
  int sendto(int socket, const char *buffer, unsigned long length, int flags,
    const game_net_sockaddr *address, unsigned int addressLength);
  int connect(int socket, const game_net_sockaddr *address, unsigned int length);
  int listen(int socket, int backlog);
  int getsockname(int socket, game_net_sockaddr *address, unsigned int *length);
  int recvfrom(int socket, char *buffer, unsigned long length, int flags,
    game_net_sockaddr *address, unsigned int *addressLength);
  int close(int socket);
  ]]
  system = ffi.C
  process = ffi.C
end

local function networkError(action)
  local code = windows and system.WSAGetLastError() or ffi.errno()
  return action .. " failed (socket error " .. tostring(code) .. ")"
end

local function isWouldBlock(code)
  return windows and code == 10035 or not windows and (code == 11 or code == 35)
end

local function hasNetworkRoute()
  if not windows then
    local interfaces=ffi.new("game_net_ifaddrs *[1]")
    if system.getifaddrs(interfaces)~=0 then return false end
    local found=false
    local current=interfaces[0]
    while current~=nil do
      if current.ifa_addr~=nil and current.ifa_flags%2==1 then
        local address=ffi.cast("game_net_sockaddr_in *",current.ifa_addr)
        local ip=tonumber(address.sin_addr)
        local family=ffi.cast("game_net_sockaddr_header *",current.ifa_addr).sa_family
        if family==2 and ip~=0 and
          ip~=tonumber(system.inet_addr("127.0.0.1")) then
          found=true
          break
        end
      end
      current=current.ifa_next
    end
    system.freeifaddrs(interfaces[0])
    return found
  end

  if windows then
    local startupData=ffi.new("char[512]")
    if system.WSAStartup(0x0202,startupData)~=0 then return false end
  end
  local fd=system.socket(2,2,17)
  local invalid=windows and fd==ffi.cast("game_net_socket",-1) or
    not windows and fd<0
  if invalid then
    if windows then system.WSACleanup() end
    return false
  end
  local target=ffi.new("game_net_sockaddr_in")
  target.sin_family=2
  target.sin_port=system.htons(53)
  target.sin_addr=system.inet_addr("1.1.1.1")
  local localAddress=ffi.new("game_net_sockaddr_in")
  local length=ffi.new(windows and "int[1]" or "unsigned int[1]",
    ffi.sizeof(localAddress))
  local connected=system.connect(fd,ffi.cast("game_net_sockaddr *",target),
    ffi.sizeof(target))==0
  local hasRoute=connected and system.getsockname(fd,
    ffi.cast("game_net_sockaddr *",localAddress),length)==0 and
    tonumber(localAddress.sin_addr)~=0
  if windows then
    system.closesocket(fd)
    system.WSACleanup()
  else
    system.close(fd)
  end
  return hasRoute
end

local function cleanWeapon(name)
  if type(name) == "string" and name:match("^%a+$") and #name <= 10 then return name end
  return "none"
end

-- Player names travel as letters/digits/underscores (spaces become "_").
local function cleanName(name)
  if type(name) ~= "string" then return "Player" end
  name = name:gsub(" ", "_"):gsub("[^%w_]", ""):sub(1, 16)
  if name == "" then return "Player" end
  return name
end

local function parsePosition(data)
  local id, x, y, z, yaw, weapon, name =
    data:match("^P1|([%w%-]+)|([^|]+)|([^|]+)|([^|]+)|([^|]+)|(%a+)|([%w_]+)$")
  if not id then
    id, x, y, z, yaw, weapon =
      data:match("^P1|([%w%-]+)|([^|]+)|([^|]+)|([^|]+)|([^|]+)|(%a+)$")
  end
  if not id then
    id, x, y, z, yaw =
      data:match("^P1|([%w%-]+)|([^|]+)|([^|]+)|([^|]+)|([^|]+)$")
  end
  x, y, z, yaw = tonumber(x), tonumber(y), tonumber(z), tonumber(yaw)
  if not id or #id > 16 or not x or not y or not z or not yaw or
    x ~= x or y ~= y or z ~= z or yaw ~= yaw or
    math.abs(x) > 100000 or math.abs(y) > 100000 or
    math.abs(z) > 100000 or math.abs(yaw) > 100000 then
    return nil
  end
  return { id=id,x=x,y=y,z=z,yaw=yaw,height=1.8,weapon=cleanWeapon(weapon),name=cleanName(name) }
end

local function parseSnapshot(data)
  if data == "FULL" then return nil, true end
  if data:sub(1,3) ~= "S1|" then return nil end
  -- optional host settings right after "S1|": "P1|" portals on, "P0|" off
  local body = data:sub(4)
  local settings
  local portalFlag = body:match("^P([01])|")
  if portalFlag then
    settings = { portals = portalFlag == "1" }
    body = body:sub(4)
  end
  local players = {}
  for record in body:gmatch("[^;]+") do
    local id,x,y,z,yaw,weapon,name = record:match(
      "^([%w%-]+),([^,]+),([^,]+),([^,]+),([^,]+),(%a+),([%w_]+)$"
    )
    if not id then
      id,x,y,z,yaw,weapon = record:match(
        "^([%w%-]+),([^,]+),([^,]+),([^,]+),([^,]+),(%a+)$"
      )
    end
    if not id then
      id,x,y,z,yaw = record:match(
        "^([%w%-]+),([^,]+),([^,]+),([^,]+),([^,]+)$"
      )
    end
    x,y,z,yaw=tonumber(x),tonumber(y),tonumber(z),tonumber(yaw)
    if not id or #id>16 or not x or not y or not z or not yaw or
      x~=x or y~=y or z~=z or yaw~=yaw or
      math.abs(x)>100000 or math.abs(y)>100000 or
      math.abs(z)>100000 or math.abs(yaw)>100000 then
      return nil
    end
    players[#players+1]={id=id,x=x,y=y,z=z,yaw=yaw,height=1.8,weapon=cleanWeapon(weapon),name=cleanName(name)}
    if #players>maxPlayers then return nil end
  end
  if #players==0 then return nil end
  return players, nil, settings
end

-- Ask the OS for permission to receive connections: open a LISTENING TCP
-- socket on the port and keep it open. On macOS (running as an app) this
-- makes the "Allow incoming network connections?" question appear, and the
-- answer then covers the game's UDP hosting too. TCP and UDP ports are
-- separate, so this doesn't get in the way of hosting. Done once per launch.
local permissionSocket
local function probeIncoming(portNumber)
  if permissionSocket then return true end
  local port=tonumber(portNumber) or 27015
  if windows then
    local startupData=ffi.new("char[512]")
    if system.WSAStartup(0x0202,startupData)~=0 then return false end
  end
  local fd=system.socket(2,1,6) -- TCP
  local invalid=windows and fd==ffi.cast("game_net_socket",-1) or not windows and fd<0
  if invalid then return false end
  local address=ffi.new("game_net_sockaddr_in")
  if not windows then address.sin_len=ffi.sizeof(address) end
  address.sin_family=2
  address.sin_port=system.htons(port)
  address.sin_addr=0
  if system.bind(fd,ffi.cast("game_net_sockaddr *",address),ffi.sizeof(address))~=0 or
    system.listen(fd,1)~=0 then
    if windows then system.closesocket(fd) else system.close(fd) end
    return false
  end
  permissionSocket=fd -- kept open on purpose (closed when the game quits)
  return true
end

local function makeId()
  local processId=tonumber(windows and process.GetCurrentProcessId() or process.getpid())
  return string.format("%08x%08x",processId,
    math.floor(os.clock()*1000000)%4294967296)
end

return function(role, host, portText)
  local network = {
    role=role or "off",remote=nil,players={},connected=false,
    error=nil,hasNetwork=hasNetworkRoute,probeIncoming=probeIncoming,
    update=function() end,close=function() end,
  }
  if network.role=="" then network.role="off" end
  if network.role=="off" then return network end
  if network.role~="host" and network.role~="client" then
    error("LUA_GAME_ROLE must be 'host', 'client', or unset",0)
  end

  local port=tonumber(portText or "27015")
  if not port or port%1~=0 or port<1 or port>65535 then
    error("LUA_GAME_PORT must be a valid UDP port from 1 to 65535",0)
  end
  network.port=port
  if network.role=="client" and (not host or host=="") then
    error("LUA_GAME_HOST must contain the host's numeric IPv4 address",0)
  end

  if windows then
    local startupData=ffi.new("char[512]")
    if system.WSAStartup(0x0202,startupData)~=0 then
      error(networkError("WSAStartup"),0)
    end
  end
  local fd=system.socket(2,2,17)
  if (windows and fd==ffi.cast("game_net_socket",-1)) or
    (not windows and fd<0) then
    error(networkError("Creating UDP socket"),0)
  end

  local function closeSocket()
    if windows then
      system.closesocket(fd)
      system.WSACleanup()
    else
      system.close(fd)
    end
  end
  local function configureNonblocking()
    if windows then
      local nonblocking=ffi.new("game_net_ulong[1]",1)
      if system.ioctlsocket(fd,-2147195266,nonblocking)~=0 then
        error(networkError("Setting UDP socket nonblocking"),0)
      end
    else
      local flags=system.fcntl(fd,3)
      if flags<0 or system.fcntl(fd,4,ffi.cast("int",flags+4))<0 then
        error(networkError("Setting UDP socket nonblocking"),0)
      end
    end
  end

  local destination=ffi.new("game_net_sockaddr_in")
  if not windows then destination.sin_len=ffi.sizeof(destination) end
  destination.sin_family=2
  destination.sin_port=system.htons(port)
  if network.role=="host" then
    destination.sin_addr=0
    if system.bind(fd,ffi.cast("game_net_sockaddr *",destination),
      ffi.sizeof(destination))~=0 then
      closeSocket()
      error(networkError("Binding UDP host port "..tostring(port)),0)
    end
  else
    destination.sin_addr=system.inet_addr(host)
    if tonumber(destination.sin_addr)==4294967295 then
      closeSocket()
      error("LUA_GAME_HOST must be a numeric IPv4 address",0)
    end
  end
  local configured,configureError=pcall(configureNonblocking)
  if not configured then
    closeSocket()
    error(configureError,0)
  end

  local clientId=makeId()
  network.localId=network.role=="host" and "HOST" or clientId
  local peers={}
  local peerById={}
  local lastSend,lastSnapshot=0,0
  local lastHostUpdate=0
  local closed=false
  local buffer=ffi.new("char[2048]")
  local sender=ffi.new("game_net_sockaddr_in")
  local senderLength=ffi.new(windows and "int[1]" or "unsigned int[1]",
    ffi.sizeof(sender))

  local function updateRemoteList(list)
    network.players=list
    network.remote=nil
    for _,entry in ipairs(list) do
      if entry.id~=network.localId then
        network.remote=entry
        break
      end
    end
    network.connected=network.role=="host" or network.remote~=nil
  end

  local function sendTo(address,packet)
    local sent=system.sendto(fd,packet,#packet,0,
      ffi.cast("game_net_sockaddr *",address),ffi.sizeof(address))
    if sent<0 then
      local code=windows and system.WSAGetLastError() or ffi.errno()
      if not isWouldBlock(code) then error(networkError("Sending multiplayer packet"),0) end
    elseif sent~=#packet then
      error("Sending multiplayer packet failed (partial datagram)",0)
    end
  end

  local function hostReceive(data)
    if data:sub(1,3)=="J1|" and #data<=20 then
      local id=data:sub(4)
      if not id:match("^[%w%-]+$") or #id>16 then return end
      local key=ffi.string(ffi.cast("char *",sender),ffi.sizeof(sender))
      local existing=peerById[id]
      if existing then
        existing.address=ffi.new("game_net_sockaddr_in")
        ffi.copy(existing.address,sender,ffi.sizeof(sender))
        existing.key=key
        existing.lastSeen=os.clock()
      elseif #peers<maxPlayers-1 then
        local peer={id=id,address=ffi.new("game_net_sockaddr_in"),
          key=key,lastSeen=os.clock(),x=0,y=0,z=0,yaw=0}
        ffi.copy(peer.address,sender,ffi.sizeof(sender))
        peers[#peers+1]=peer
        peerById[id]=peer
      else
        sendTo(sender,"FULL")
      end
      return
    end

    local position=parsePosition(data)
    if not position then return end
    local key=ffi.string(ffi.cast("char *",sender),ffi.sizeof(sender))
    local peer=peerById[position.id]
    if not peer then
      if #peers>=maxPlayers-1 then
        sendTo(sender,"FULL")
        return
      end
      peer={id=position.id,address=ffi.new("game_net_sockaddr_in"),
        key=key,lastSeen=os.clock()}
      ffi.copy(peer.address,sender,ffi.sizeof(sender))
      peers[#peers+1]=peer
      peerById[position.id]=peer
    end
    peer.address=ffi.new("game_net_sockaddr_in")
    ffi.copy(peer.address,sender,ffi.sizeof(sender))
    peer.key=key
    peer.lastSeen=os.clock()
    peer.x,peer.y,peer.z,peer.yaw=position.x,position.y,position.z,position.yaw
    peer.weapon=position.weapon
    peer.name=position.name
  end

  local function hostBroadcast(x,y,z,yaw,weapon,name,now)
    if now-lastSnapshot<0.05 then return end
    lastSnapshot=now
    local records={string.format("HOST,%.2f,%.2f,%.2f,%.2f,%s,%s",x,y,z,yaw,cleanWeapon(weapon),cleanName(name))}
    for _,peer in ipairs(peers) do
      if now-peer.lastSeen<=5 then
        records[#records+1]=string.format("%s,%.2f,%.2f,%.2f,%.2f,%s,%s",
          peer.id,peer.x or 0,peer.y or 0,peer.z or 0,peer.yaw or 0,cleanWeapon(peer.weapon),cleanName(peer.name))
      end
    end
    local packet="S1|"..(network.portalsEnabled==false and "P0|" or "P1|")..table.concat(records,";")
    for index=#peers,1,-1 do
      local peer=peers[index]
      if now-peer.lastSeen>5 then
        peerById[peer.id]=nil
        table.remove(peers,index)
      else
        sendTo(peer.address,packet)
      end
    end
    local list=parseSnapshot(packet)
    updateRemoteList(list or {})
  end

  -- weapon: what this player holds ("crowbar", "pistol", "crossbow" or "none")
  function network:update(x,y,z,yaw,weapon,name)
    while true do
      senderLength[0]=ffi.sizeof(sender)
      local received=system.recvfrom(fd,buffer,2048,0,
        ffi.cast("game_net_sockaddr *",sender),senderLength)
      if received<0 then
        local code=windows and system.WSAGetLastError() or ffi.errno()
        if not isWouldBlock(code) then error(networkError("Receiving multiplayer packet"),0) end
        break
      end
      if received==0 then break end
      local data=ffi.string(buffer,received)
      if network.role=="host" then
        hostReceive(data)
      else
        local players,full,settings=parseSnapshot(data)
        if settings then network.hostPortalsEnabled=settings.portals end
        if full then
          network.error="Server is full (maximum 12 players)"
        elseif players then
          network.error=nil
          lastHostUpdate=os.clock()
          updateRemoteList(players)
        end
      end
    end

    local now=os.clock()
    if network.role=="host" then
      hostBroadcast(x,y,z,yaw,weapon,name,now)
    elseif now-lastSend>=0.05 then
      if not network.connected then
        sendTo(destination,"J1|"..clientId)
      end
      local packet=string.format("P1|%s|%.2f|%.2f|%.2f|%.2f|%s|%s",
        clientId,x,y,z,yaw,cleanWeapon(weapon),cleanName(name))
      sendTo(destination,packet)
      lastSend=now
    end
    if network.role=="client" and lastHostUpdate>0 and now-lastHostUpdate>5 then
      network.connected=false
      network.players={}
      network.remote=nil
    end
  end

  function network:close()
    if not closed then
      closeSocket()
      closed=true
    end
  end

  io.stdout:write("Multiplayer ",network.role," ready on UDP port ",
    tostring(port),"; maximum ",tostring(maxPlayers)," players\n")
  return network
end
