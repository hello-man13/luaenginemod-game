-- Sorts a list of things with a .depth, farthest first (the order they are
-- painted in). Does the same as
--   table.sort(list, function(a, b) return a.depth > b.depth end)
-- but much faster in LuaJIT (table.sort calling a Lua function can't be
-- compiled), keeps equal depths in their order, and never fails on a bad
-- (NaN) depth.
local tmp = {}

return function(list, n)
  n = n or #list
  if n < 2 then return end
  local RUN = 16
  -- short runs: insertion sort
  for lo = 1, n, RUN do
    local hi = lo + RUN - 1
    if hi > n then hi = n end
    for i = lo + 1, hi do
      local item = list[i]
      local d = item.depth
      local j = i - 1
      while j >= lo and list[j].depth < d do
        list[j + 1] = list[j]
        j = j - 1
      end
      list[j + 1] = item
    end
  end
  -- then merge the runs, two by two
  local src, dst = list, tmp
  local width = RUN
  while width < n do
    local lo = 1
    while lo <= n do
      local mid = lo + width
      if mid > n + 1 then mid = n + 1 end
      local hi = lo + 2 * width
      if hi > n + 1 then hi = n + 1 end
      local i, j, k = lo, mid, lo
      while i < mid and j < hi do
        local a, b = src[i], src[j]
        if b.depth > a.depth then
          dst[k] = b
          j = j + 1
        else
          dst[k] = a
          i = i + 1
        end
        k = k + 1
      end
      while i < mid do dst[k] = src[i] i = i + 1 k = k + 1 end
      while j < hi do dst[k] = src[j] j = j + 1 k = k + 1 end
      lo = lo + 2 * width
    end
    src, dst = dst, src
    width = width * 2
  end
  if src ~= list then
    for i = 1, n do list[i] = src[i] end
  end
end
