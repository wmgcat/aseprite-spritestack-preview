local grid = {}
local MARK = "spritestack-grid"
local LIMIT = 1024

local function ours(sprite)
  local found = {}
  for _, slice in ipairs(sprite.slices) do
    if slice.data == MARK
			then found[#found + 1] = slice
		end
  end

  return found
end

function grid.isOn(sprite)
  return #ours(sprite) > 0
end

local function clear(sprite)
  for _, slice in ipairs(ours(sprite)) do
		sprite:deleteSlice(slice)
	end
end

local function build(sprite, cfg, columns)
  local count = 0
  for row = 1, cfg.animations do
    local top = (row - 1) * (cfg.height + cfg.gapY)
    if top + cfg.height > sprite.height then
			break
		end
    for column = 1, columns do
      if count >= LIMIT then return end
      local left = (column - 1) * (cfg.width + cfg.gapX)
      local slice = sprite:newSlice(Rectangle(left, top, cfg.width, cfg.height))

      slice.name = "stack " .. row .. "-" .. column
      slice.data = MARK
      slice.color = Color { r = 120, g = 230, b = 180, a = 50 }
      count = count + 1
    end
  end
end

function grid.set(sprite, cfg, columns, on)
  if not on and not grid.isOn(sprite) then return end
  app.transaction("Spritestack layers grid", function()
    clear(sprite)
    if on then build(sprite, cfg, columns) end
  end)
  if on then app.preferences.document(sprite).show.slices = true end
  app.refresh()
end

return grid
