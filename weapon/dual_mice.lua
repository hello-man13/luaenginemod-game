-- Two mice at once (Desk VR): every mouse read on its own.
--
-- macOS joins all mice into one pointer, so SDL can't tell them apart. Here
-- we ask macOS's HID layer (IOKit) for each mouse directly and read its own
-- movement, wheel and buttons. The normal pointer still moves too (the game
-- just ignores it while Desk VR is on).
--
-- macOS may ask to allow "Input Monitoring" for the game the first time
-- (System Settings > Privacy & Security > Input Monitoring).
--
-- Only on a Mac; elsewhere M.available is false.

local ffi = require("ffi")

local M = { available = false, problem = nil, mice = {} }

if ffi.os ~= "OSX" then
  M.problem = "TWO MICE NEED A MAC FOR NOW"
  function M.scan() return M.mice end
  function M.poll() end
  function M.take() return 0, 0, 0 end
  function M.button() return false end
  function M.lastMoved() return nil end
  function M.access() return "denied" end
  function M.requestAccess() end
  function M.find() return nil end
  return M
end

for _, line in ipairs({
  "typedef long CFIndex;",
  "typedef const void *CFTypeRef;",
  "void CFRelease(CFTypeRef cf);",
  "CFTypeRef CFRetain(CFTypeRef cf);",
  "CFTypeRef CFStringCreateWithCString(CFTypeRef alloc, const char *cStr, uint32_t encoding);",
  "uint8_t CFStringGetCString(CFTypeRef theString, char *buffer, CFIndex bufferSize, uint32_t encoding);",
  "uint8_t CFNumberGetValue(CFTypeRef number, CFIndex theType, void *valuePtr);",
  "unsigned long CFGetTypeID(CFTypeRef cf);",
  "unsigned long CFStringGetTypeID(void);",
  "unsigned long CFNumberGetTypeID(void);",
  "CFIndex CFSetGetCount(CFTypeRef set);",
  "void CFSetGetValues(CFTypeRef set, const void **values);",
  "CFIndex CFArrayGetCount(CFTypeRef a);",
  "const void *CFArrayGetValueAtIndex(CFTypeRef a, CFIndex i);",
  "CFTypeRef IOHIDManagerCreate(CFTypeRef allocator, uint32_t options);",
  "void IOHIDManagerSetDeviceMatching(CFTypeRef manager, CFTypeRef matching);",
  "CFTypeRef IOHIDManagerCopyDevices(CFTypeRef manager);",
  "uint8_t IOHIDDeviceConformsTo(CFTypeRef device, uint32_t usagePage, uint32_t usage);",
  "CFTypeRef IOHIDDeviceGetProperty(CFTypeRef device, CFTypeRef key);",
  "int IOHIDDeviceOpen(CFTypeRef device, uint32_t options);",
  "int IOHIDDeviceClose(CFTypeRef device, uint32_t options);",
  "CFTypeRef IOHIDDeviceCopyMatchingElements(CFTypeRef device, CFTypeRef matching, uint32_t options);",
  "uint32_t IOHIDElementGetUsagePage(CFTypeRef element);",
  "uint32_t IOHIDElementGetUsage(CFTypeRef element);",
  "CFTypeRef IOHIDQueueCreate(CFTypeRef allocator, CFTypeRef device, CFIndex depth, uint32_t options);",
  "void IOHIDQueueAddElement(CFTypeRef queue, CFTypeRef element);",
  "void IOHIDQueueStart(CFTypeRef queue);",
  "void IOHIDQueueStop(CFTypeRef queue);",
  "CFTypeRef IOHIDQueueCopyNextValueWithTimeout(CFTypeRef queue, double timeout);",
  "CFTypeRef IOHIDValueGetElement(CFTypeRef value);",
  "CFIndex IOHIDValueGetIntegerValue(CFTypeRef value);",
  "int IOHIDCheckAccess(int requestType);",
  "uint8_t IOHIDRequestAccess(int requestType);",
}) do pcall(ffi.cdef, line) end

local okCF, CF = pcall(ffi.load, "/System/Library/Frameworks/CoreFoundation.framework/CoreFoundation")
local okIO, IO = pcall(ffi.load, "/System/Library/Frameworks/IOKit.framework/IOKit")
if not okCF or not okIO then
  M.problem = "COULD NOT LOAD IOKIT"
  function M.scan() return M.mice end
  function M.poll() end
  function M.take() return 0, 0, 0 end
  function M.button() return false end
  function M.lastMoved() return nil end
  function M.access() return "denied" end
  function M.requestAccess() end
  function M.find() return nil end
  return M
end
M.available = true

local UTF8 = 0x08000100
local SINT32 = 3
local LISTEN_EVENT = 1 -- kIOHIDRequestTypeListenEvent (Input Monitoring)
local PAGE_DESKTOP, PAGE_BUTTON = 0x01, 0x09
local USAGE_MOUSE, USAGE_X, USAGE_Y, USAGE_WHEEL = 0x02, 0x30, 0x31, 0x38

local function cfString(text) return CF.CFStringCreateWithCString(nil, text, UTF8) end
local KEY_PRODUCT = cfString("Product")
local KEY_LOCATION = cfString("LocationID")
local KEY_VENDOR = cfString("VendorID")
local KEY_PRODUCT_ID = cfString("ProductID")
local textBuffer = ffi.new("char[256]")
local numberBuffer = ffi.new("int32_t[1]")

local function propertyText(device, key)
  local value = IO.IOHIDDeviceGetProperty(device, key)
  if value == nil or CF.CFGetTypeID(value) ~= CF.CFStringGetTypeID() then return nil end
  if CF.CFStringGetCString(value, textBuffer, 256, UTF8) == 0 then return nil end
  return ffi.string(textBuffer)
end
local function propertyNumber(device, key)
  local value = IO.IOHIDDeviceGetProperty(device, key)
  if value == nil or CF.CFGetTypeID(value) ~= CF.CFNumberGetTypeID() then return nil end
  if CF.CFNumberGetValue(value, SINT32, numberBuffer) == 0 then return nil end
  return tonumber(numberBuffer[0])
end

-- Is the game allowed to read mice? "granted", "denied" or "unknown" (never asked)
function M.access()
  local ok, result = pcall(IO.IOHIDCheckAccess, LISTEN_EVENT)
  if not ok then return "granted" end -- (older macOS: no such question)
  result = tonumber(result)
  return result == 0 and "granted" or result == 1 and "denied" or "unknown"
end
function M.requestAccess() pcall(IO.IOHIDRequestAccess, LISTEN_EVENT) end

-- Every open device: { device, queue, mouse = the M.mice entry it feeds }
local open = {}
-- what each element (X, Y, wheel, a button) means, by its address
local roles = {}

local function closeAll()
  for _, entry in ipairs(open) do
    if entry.queue ~= nil then IO.IOHIDQueueStop(entry.queue) CF.CFRelease(entry.queue) end
    IO.IOHIDDeviceClose(entry.device, 0)
    CF.CFRelease(entry.device)
  end
  open, roles = {}, {}
end

local function addressOf(pointer) return tonumber(ffi.cast("intptr_t", pointer)) end

-- Find the mice plugged in now. Each mouse: { key, name, dx, dy, wheel,
-- buttons = {}, moved = seconds when it last moved, working = it opened,
-- travel = how far it has moved in all: movement only, not clicks }
-- The key stays the same next time (saved as your left / right hand).
function M.scan()
  closeAll()
  local previous = {}
  for _, mouse in ipairs(M.mice) do previous[mouse.key] = mouse end
  M.mice = {}
  M.problem = nil
  local manager = IO.IOHIDManagerCreate(nil, 0)
  if manager == nil then M.problem = "IOKIT DID NOT START" return M.mice end
  IO.IOHIDManagerSetDeviceMatching(manager, nil)
  local set = IO.IOHIDManagerCopyDevices(manager)
  if set == nil then CF.CFRelease(manager) M.problem = "NO DEVICES FOUND" return M.mice end
  local count = tonumber(CF.CFSetGetCount(set))
  local values = ffi.new("const void*[?]", math.max(1, count))
  CF.CFSetGetValues(set, values)
  local byKey, denied = {}, false
  for i = 0, count - 1 do
    local device = values[i]
    if IO.IOHIDDeviceConformsTo(device, PAGE_DESKTOP, USAGE_MOUSE) ~= 0 then
      local name = propertyText(device, KEY_PRODUCT) or "MOUSE"
      local location = propertyNumber(device, KEY_LOCATION) or 0
      local vendor = propertyNumber(device, KEY_VENDOR) or 0
      local product = propertyNumber(device, KEY_PRODUCT_ID) or 0
      local key = string.format("%04x%04x%08x", vendor % 0x10000, product % 0x10000, location % 0x100000000)
      local mouse = byKey[key]
      if not mouse then
        local old = previous[key]
        mouse = { key = key, name = name, dx = 0, dy = 0, wheel = 0, buttons = {},
          moved = old and old.moved or nil, travel = old and old.travel or 0, working = false }
        byKey[key] = mouse
        M.mice[#M.mice + 1] = mouse
      end
      -- open it (read only; the pointer keeps working) and queue its X, Y, wheel, buttons
      local result = IO.IOHIDDeviceOpen(device, 0)
      if result == 0 then
        CF.CFRetain(device)
        local entry = { device = device, mouse = mouse }
        local elements = IO.IOHIDDeviceCopyMatchingElements(device, nil, 0)
        if elements ~= nil then
          local queue = IO.IOHIDQueueCreate(nil, device, 512, 0)
          if queue ~= nil then
            local added = 0
            for e = 0, tonumber(CF.CFArrayGetCount(elements)) - 1 do
              local element = CF.CFArrayGetValueAtIndex(elements, e)
              local page, usage = IO.IOHIDElementGetUsagePage(element), IO.IOHIDElementGetUsage(element)
              local role
              if page == PAGE_DESKTOP and usage == USAGE_X then role = "x"
              elseif page == PAGE_DESKTOP and usage == USAGE_Y then role = "y"
              elseif page == PAGE_DESKTOP and usage == USAGE_WHEEL then role = "wheel"
              elseif page == PAGE_BUTTON and usage >= 1 and usage <= 5 then role = tonumber(usage)
              end
              if role then
                roles[addressOf(element)] = role
                IO.IOHIDQueueAddElement(queue, element)
                added = added + 1
              end
            end
            if added > 0 then
              IO.IOHIDQueueStart(queue)
              entry.queue = queue
              mouse.working = true
            else
              CF.CFRelease(queue)
            end
          end
          CF.CFRelease(elements)
        end
        open[#open + 1] = entry
      elseif result == -536870174 then -- kIOReturnNotPermitted (0xE00002E2)
        denied = true
      end
    end
  end
  CF.CFRelease(set)
  CF.CFRelease(manager)
  if denied and M.access() ~= "granted" then M.problem = "ALLOW INPUT MONITORING" end
  return M.mice
end

-- Read everything the mice sent since last time (call once a frame).
function M.poll(now)
  for _, entry in ipairs(open) do
    if entry.queue ~= nil then
      local mouse = entry.mouse
      for _ = 1, 400 do -- (never stuck here)
        local value = IO.IOHIDQueueCopyNextValueWithTimeout(entry.queue, 0)
        if value == nil then break end
        local role = roles[addressOf(IO.IOHIDValueGetElement(value))]
        local amount = tonumber(IO.IOHIDValueGetIntegerValue(value))
        CF.CFRelease(value)
        if role == "x" then mouse.dx = mouse.dx + amount mouse.travel = mouse.travel + math.abs(amount)
        elseif role == "y" then mouse.dy = mouse.dy + amount mouse.travel = mouse.travel + math.abs(amount)
        elseif role == "wheel" then mouse.wheel = mouse.wheel + amount
        end
        -- (the same movement for every other reader, see M.take)
        if role == "x" or role == "y" or role == "wheel" then
          mouse.readers = mouse.readers or {}
          for _, name in ipairs(M.readers) do
            local r = mouse.readers[name]
            if not r then r = { dx = 0, dy = 0, wheel = 0 } mouse.readers[name] = r end
            if role == "x" then r.dx = r.dx + amount elseif role == "y" then r.dy = r.dy + amount
            else r.wheel = r.wheel + amount end
          end
        end
        if type(role) == "number" then mouse.buttons[role] = amount ~= 0 end -- (a button)
        if role and amount ~= 0 then mouse.moved = now end
      end
    end
  end
end

function M.find(key)
  for _, mouse in ipairs(M.mice) do if mouse.key == key then return mouse end end
  return nil
end

-- The movement (dx, dy) and wheel clicks of one mouse since the last take.
-- reader: a name for another part of the game that reads the same mice
-- (Desk VR reads without one; the two players' cursors are "players"):
-- each reader gets all the movement, one taking it leaves it for the others.
M.readers = M.readers or {}
function M.take(key, reader)
  local mouse = M.find(key)
  if not mouse then return 0, 0, 0 end
  if reader then
    local known = false
    for _, name in ipairs(M.readers) do if name == reader then known = true end end
    if not known then M.readers[#M.readers + 1] = reader end
    local r = mouse.readers and mouse.readers[reader]
    if not r then return 0, 0, 0 end
    local dx, dy, wheel = r.dx, r.dy, r.wheel
    r.dx, r.dy, r.wheel = 0, 0, 0
    return dx, dy, wheel
  end
  local dx, dy, wheel = mouse.dx, mouse.dy, mouse.wheel
  mouse.dx, mouse.dy, mouse.wheel = 0, 0, 0
  return dx, dy, wheel
end

-- button: 1 left, 2 right, 3 middle
function M.button(key, button)
  local mouse = M.find(key)
  return mouse and mouse.buttons[button] or false
end

-- when this mouse last moved or clicked (seconds), or nil
function M.lastMoved(key)
  local mouse = M.find(key)
  return mouse and mouse.moved
end

return M
