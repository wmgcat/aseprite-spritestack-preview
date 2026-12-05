local TICK = 1 / 30
local CACHE_LIMIT = 720

local DEFAULTS = {
  width = 16,
	height = 16,
	gapX = 0,
	gapY = 0,
	animations = 1,
	reverse = false,
  zoom = 4,
	thickness = 1,
	speed = 90,
	fps = 8,
  autoRotate = false,
	playRows = false,
	winWidth = 250,
	winHeight = 244,
	collapsed = false,
  right = 0,
	bottom = 18
}

local COLLAPSED_WIDTH, COLLAPSED_HEIGHT = 120, 44
local render, grid
local session

local function createSession(prefs)
  for key, value in pairs(DEFAULTS) do
    if prefs[key] == nil then
			prefs[key] = value
		end
  end

  local dlg, settings, timer, siteListener
  local sprite, frame, spriteListener
  local sheet, layers, cache, cached = nil, {}, {}, 0
  local angle, row, rowTime = 0, 1, 0
  local dragX, dragAngle
  local placed, mainWidth, mainHeight
  local syncGrid

  local function clearImages()
    cache, cached = {}, 0
  end

  local function invalidate()
    sheet, layers = nil, {}
    clearImages()
  end

  local function repaint()
    dlg:repaint()
  end

  local function reload()
    invalidate()
    repaint()
  end

  local function unwatchSprite()
    if spriteListener then
      pcall(function() sprite.events:off(spriteListener) end)
      spriteListener = nil
    end
  end

  local function watchSite()
    local current = app.sprite
    local number = app.frame and app.frame.frameNumber
    if current == sprite and number == frame then
			return
		end
    if current ~= sprite then
      unwatchSprite()
      sprite = current
      if sprite then
				endspriteListener = sprite.events:on("change", reload)
			end
    end
    frame = number
    reload()
    syncGrid()
  end

  local function currentImage()
    if not sprite then return nil end
    if not sheet then
      sheet = Image(sprite.width, sprite.height, ColorMode.RGB)
      sheet:drawSprite(sprite, frame or 1)
    end
    if not layers[row] then
			layers[row] = render.slice(sheet, prefs, row)
		end
    if #layers[row] == 0 then
			return nil
		end

    local degrees = math.floor(angle + 0.5) % 360
    local key = row * 360 + degrees
    if not cache[key] then
      if cached >= CACHE_LIMIT then
				clearImages()
			end
      cache[key] = render.stack(layers[row], prefs.width, prefs.height, degrees, prefs.thickness)
      cached = cached + 1
    end

    return cache[key]
  end

  local function paint(ev)
    local gc = ev.context
    gc.color = Color { r = 40, g = 42, b = 54 }
    gc:fillRect(Rectangle(0, 0, gc.width, gc.height))

    local image = currentImage()
    if image then
      local w, h = image.width * prefs.zoom, image.height * prefs.zoom
      gc:drawImage(image,
        Rectangle(0, 0, image.width, image.height),
        Rectangle((gc.width - w) // 2, (gc.height - h) // 2, w, h))
    else
      local text = sprite and "No layers: check sheet settings" or "Open a sprite"
      local size = gc:measureText(text)
      gc.color = Color { r = 220, g = 220, b = 220 }
      gc:fillText(text, (gc.width - size.width) // 2, (gc.height - size.height) // 2)
    end
  end

  -- modify() lays the window out again and resets its size, so put it back.
  local function keepBounds(window, values)
    local bounds = Rectangle(window.bounds)
    window:modify(values)
    window.bounds = bounds
  end

  local function sync(values)
    if settings then
			keepBounds(settings, values)
		end
  end

  local track -- defined below, needed before the preview is modified

  local function change(values)
    if not placed then
			dlg:modify(values)
			return
		end
    track()
    keepBounds(dlg, values)
    placed = Rectangle(dlg.bounds)
  end

  local function setAngle(value)
    angle = value % 360
    sync {
			id = "angle",
			value = math.floor(angle + 0.5) % 360
		}
    repaint()
  end

  local function setRow(value)
    row = (value - 1) % prefs.animations + 1
    sync {
			id = "row",
			option = tostring(row)
		}
    repaint()
  end

  local function setZoom(value)
    prefs.zoom = math.max(1, math.min(16, value))
    sync {
			id = "zoom",
			value = prefs.zoom
		}
    repaint()
  end

  local function setAutoRotate(value)
    prefs.autoRotate = value
    sync {
			id = "autoRotate",
			selected = value
		}
    change {
			id = "spin",
			text = value and "Stop" or "Spin"
		}
  end

  local function clamp(value, max)
    return math.max(0, math.min(value, max))
  end

  local function place()
    local main = app.window
    if not main then
			return
		end
    local width, height = COLLAPSED_WIDTH, COLLAPSED_HEIGHT
    if not prefs.collapsed then
      width = math.min(prefs.winWidth, main.width)
      height = math.min(prefs.winHeight, main.height)
    end
    dlg.bounds = Rectangle(
      clamp(main.width - prefs.right - width, main.width - width),
      clamp(main.height - prefs.bottom - height, main.height - height),
      width, height)
    placed = Rectangle(dlg.bounds)
    mainWidth, mainHeight = main.width, main.height
  end

  function track()
    local main = app.window
    if not main or not placed then
			return
		end
    if main.width ~= mainWidth or main.height ~= mainHeight then
      place()
      return
    end
    local now = dlg.bounds
    if now.x ~= placed.x or now.y ~= placed.y
        or now.width ~= placed.width or now.height ~= placed.height then
      prefs.right = main.width - now.x - now.width
      prefs.bottom = main.height - now.y - now.height
      if not prefs.collapsed
          and (now.width ~= placed.width or now.height ~= placed.height) then
        prefs.winWidth, prefs.winHeight = now.width, now.height
      end
      placed = Rectangle(now)
    end
  end

  local function resetPosition()
    prefs.right, prefs.bottom = DEFAULTS.right, DEFAULTS.bottom
    place()
    repaint()
  end

  function syncGrid()
    local on = sprite ~= nil and grid.isOn(sprite)
    sync {
			id = "grid",
			selected = on
		}
    change {
			id = "gridButton",
			text = on and "No grid" or "Grid"
		}
  end

  local function setGrid(on)
    if not sprite then
			return
		end
    grid.set(sprite, prefs, render.layerCount(sprite.width, prefs), on)
    syncGrid()
  end

  local function updateGrid()
    if sprite and grid.isOn(sprite) then
			setGrid(true)
		end
  end

  local function applyCollapsed()
    for _, id in ipairs { "canvas", "spin", "gridButton", "settings" } do
      dlg:modify {
				id = id,
				visible = not prefs.collapsed
			}
    end
    dlg:modify {
			id = "collapse",
			text = prefs.collapsed and "Show SpriteStack" or "Hide"
		}
    place()
    repaint()
  end

  local function rowOptions()
    local options = {}
    for i = 1, prefs.animations do
			options[i] = tostring(i)
		end

    return options
  end

  local function sheetNumber(id, label, min)
    settings:number {
      id = id, label = label, text = tostring(prefs[id]), decimals = 0,
      onchange = function()
        local value = math.floor(settings.data[id])
        if value < min or value > 1024 or value == prefs[id] then
					return
				end
        prefs[id] = value
        if id == "animations" then
          row = math.min(row, value)
          sync {
						id = "row",
						options = rowOptions(),
						option = tostring(row)
					}
        end
        reload()
        updateGrid()
      end,
    }
  end

  local function viewSlider(id, label, min, max, onchange)
    settings:slider {
      id = id, label = label, min = min, max = max, value = prefs[id],
      onchange = function()
        prefs[id] = settings.data[id]
        if onchange then
					onchange()
				end
        repaint()
      end,
    }
  end

  local function openSettings()
    if settings then
			return
		end
    settings = Dialog {
      title = "Settings",
      onclose = function()
				settings = nil
			end
    }
    settings:separator { text = "View" }
    settings:check {
      id = "autoRotate",
			text = "Auto-rotate",
			selected = prefs.autoRotate,
      onclick = function()
				setAutoRotate(settings.data.autoRotate)
			end
    }
    settings:check {
      id = "playRows",
			text = "Play rows",
			selected = prefs.playRows,
      onclick = function()
        prefs.playRows, rowTime = settings.data.playRows, 0
      end
    }
    settings:combobox {
      id = "row",
			label = "Animation:",
			options = rowOptions(),
			option = tostring(row),
      onchange = function()
				setRow(tonumber(settings.data.row))
			end
    }
    settings:slider {
      id = "angle",
			label = "Angle:",
			min = 0,
			max = 359,
      value = math.floor(angle + 0.5) % 360,
      onchange = function()
        angle = settings.data.angle
        repaint()
      end
    }
    viewSlider("speed", "Speed:", -360, 360)
    viewSlider("zoom", "Zoom:", 1, 16)
    viewSlider("thickness", "Thickness:", 1, 4, clearImages)
    viewSlider("fps", "FPS:", 1, 30)

    settings:separator { text = "Sheet" }
    sheetNumber("width", "Layer W / H:", 1)
    sheetNumber("height", nil, 1)
    sheetNumber("gapX", "Gap X / Y:", 0)
    sheetNumber("gapY", nil, 0)
    sheetNumber("animations", "Animations:", 1)
    settings:check {
      id = "reverse",
			text = "First layer is the top",
			selected = prefs.reverse,
      onclick = function()
        prefs.reverse = settings.data.reverse
        reload()
      end
    }
    settings:check {
      id = "grid",
			text = "Frame grid on sprite",
      selected = sprite ~= nil and grid.isOn(sprite),
      onclick = function()
				setGrid(settings.data.grid)
			end
    }
    settings:button {
			text = "Refresh",
			onclick = reload
		}
    settings:button {
			text = "Reset position",
			onclick = resetPosition
		}
    settings:button {
			text = "Close",
			onclick = function()
				settings:close()
			end
		}
    settings:show { wait = false }
  end

  dlg = Dialog {
    title = "SpriteStack",
    onclose = function()
      track()
      timer:stop()
      app.events:off(siteListener)
      unwatchSprite()
      if settings then
				settings:close()
			end
      session = nil
    end,
  }

  timer = Timer {
    interval = TICK,
    ontick = function()
      track()
      if prefs.collapsed then return end
      if prefs.playRows and prefs.animations > 1 then
        rowTime = rowTime + TICK
        if rowTime >= 1 / prefs.fps then
          rowTime = 0
          setRow(row + 1)
        end
      end
      if prefs.autoRotate then
				setAngle(angle + prefs.speed * TICK)
			end
    end,
  }

  dlg:canvas {
    id = "canvas",
		width = 100,
		height = 100,
		hexpand = true,
		vexpand = true,
    onpaint = paint,
    onmousedown = function(ev)
      if ev.button == MouseButton.LEFT then
				dragX, dragAngle = ev.x, angle
			end
    end,
    onmousemove = function(ev)
      if dragX then 
				setAngle(dragAngle + ev.x - dragX)
			end
    end,
    onmouseup = function()
			dragX = nil
		end,
    onwheel = function(ev)
			setZoom(prefs.zoom + (ev.deltaY < 0 and 1 or -1))
		end
  }
  dlg:button {
    id = "spin",
		text = prefs.autoRotate and "Stop" or "Spin",
    onclick = function()
			setAutoRotate(not prefs.autoRotate)
		end
  }
  dlg:button {
    id = "gridButton",
		text = "Grid",
    onclick = function()
			setGrid(not (sprite and grid.isOn(sprite)))
		end
  }
  dlg:button {
		id = "settings",
		text = "Settings",
		onclick = openSettings
	}
  dlg:button {
    id = "collapse",
		text = "Hide",
    onclick = function()
      track()
      prefs.collapsed = not prefs.collapsed
      applyCollapsed()
    end,
  }

  siteListener = app.events:on("sitechange", watchSite)
  session = {
    close = function()
			dlg:close()
		end,
    openSettings = function()
      if prefs.collapsed then
        track()
        prefs.collapsed = false
        applyCollapsed()
      end
      openSettings()
    end,
  }
  watchSite()
  dlg:show { wait = false }
  syncGrid()
  applyCollapsed()
  timer:start()
end

function init(plugin)
  render = dofile(app.fs.joinPath(plugin.path, "render.lua"))
  grid = dofile(app.fs.joinPath(plugin.path, "grid.lua"))

  local function available()
    return session ~= nil or app.sprite ~= nil
  end

  plugin:newMenuGroup {
    id = "spritestack_menu",
		title = "SpriteStack",
		group = "view_animation_helpers",
  }
  plugin:newCommand {
    id = "SpriteStackPreview",
    title = "Preview",
    group = "spritestack_menu",
    onclick = function()
      if session then 
				session.close() else createSession(plugin.preferences)
			end
    end,
    onenabled = available
  }
  plugin:newCommand {
    id = "SpriteStackSettings",
    title = "Settings",
    group = "spritestack_menu",
    onclick = function()
      if not session then 
				createSession(plugin.preferences)
			end
      session.openSettings()
    end,
    onenabled = available
  }
end

function exit(plugin)
  if session then 
		session.close()
	end
end
