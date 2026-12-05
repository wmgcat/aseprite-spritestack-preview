local render = {}
local pc = app.pixelColor
local EMPTY = string.pack("<I4", 0)

function render.layerCount(sheetWidth, cfg)
  return math.max(0, (sheetWidth + cfg.gapX) // (cfg.width + cfg.gapX))
end

function render.slice(sheet, cfg, row)
  local layers = {}
  local top = (row - 1) * (cfg.height + cfg.gapY)
  for i = 1, render.layerCount(sheet.width, cfg) do
    local left = (i - 1) * (cfg.width + cfg.gapX)
    local pixels = {}
    for y = 0, cfg.height - 1 do
      for x = 0, cfg.width - 1 do
        local sx, sy = left + x, top + y
        if sx < sheet.width and sy < sheet.height then
          local color = sheet:getPixel(sx, sy)
          if pc.rgbaA(color) > 0 then
						pixels[y * cfg.width + x] = color
					end
        end
      end
    end

    layers[i] = pixels
  end
  while #layers > 0 and next(layers[#layers]) == nil do
    layers[#layers] = nil
  end
  if cfg.reverse then
    local reversed = {}
    for i = #layers, 1, -1 do reversed[#reversed + 1] = layers[i] end
    layers = reversed
  end

  return layers
end

local function blend(top, bottom)
  local ta, ba = pc.rgbaA(top), pc.rgbaA(bottom)
  if ta == 255 or ba == 0 then
		return top
	end
  local rest = ba * (255 - ta) // 255
  local a = ta + rest
  local function mix(get) return (get(top) * ta + get(bottom) * rest) // a end

  return pc.rgba(mix(pc.rgbaR), mix(pc.rgbaG), mix(pc.rgbaB), a)
end

function render.stack(layers, width, height, angle, thickness)
  local size = math.ceil(math.sqrt(width * width + height * height))
  local count = math.max(#layers, 1)
  local outHeight = size + count * thickness - 1
  local rad = math.rad(angle)
  local cos, sin = math.cos(rad), math.sin(rad)
  local from, to, n = {}, {}, 0
	local out = {}

  for y = 0, size - 1 do
    local dy = y + 0.5 - size / 2
    for x = 0, size - 1 do
      local dx = x + 0.5 - size / 2
      local sx = math.floor(cos * dx + sin * dy + width / 2)
      local sy = math.floor(cos * dy - sin * dx + height / 2)
      if sx >= 0 and sx < width and sy >= 0 and sy < height then
        n = n + 1
        from[n], to[n] = sy * width + sx, y * size + x
      end
    end
  end

  for i = 1, #layers do
    local layer = layers[i]
    for step = 0, thickness - 1 do
      local shift = ((count - i + 1) * thickness - 1 - step) * size
      for k = 1, n do
        local color = layer[from[k]]
        if color then
          local at = to[k] + shift
          out[at] = out[at] and blend(color, out[at]) or color
        end
      end
    end
  end

  local bytes = {}
  for i = 0, size * outHeight - 1 do
    bytes[i + 1] = out[i] and string.pack("<I4", out[i]) or EMPTY
  end
  local image = Image(size, outHeight, ColorMode.RGB)
  image.bytes = table.concat(bytes)

  return image
end

return render
