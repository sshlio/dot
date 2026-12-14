-- ~/.hammerspoon/init.lua

G = {}

print("V13")
require("hs.ipc")

local load = function(name)
  local path = hs.spoons.resourcePath(name .. ".lua")
  if not hs.fs.attributes(path) then
    print("SKIP missing ", name)
    return
  end

  local ok, err = pcall(dofile, path)
  if not ok then
    print("ERROR loading ", name)
    print(err)
  end
end

load("init.local")
load("signal")
load("local")
load("ui")
load("layer")
load("signal.test")
load("chrome")

---- - - - - ------

-- Page Down/Up scroll step size (pixels per key press)
local pageScrollStep = 550
local pageScrollStepSmall = 200

-- Map horizontal scroll to Cmd+[ or Cmd]
local eventtap = require("hs.eventtap")
local eventTypes = eventtap.event.types

-- Threshold for horizontal scroll detection
local scrollThreshold = 15

local lastScrollTime = 1
local cooldown = 0.3

local function chrome(work)
  Chrome:focus(work)
end

-- Create the scroll event watcher
scrollWatcher = eventtap.new({eventTypes.scrollWheel}, function(e)
  local continuous = e:getProperty(
    eventtap.event.properties.scrollWheelEventIsContinuous
  )

  if continuous ~= 0 then
    return false -- leave trackpad scrolling untouched
  end

  local mods = e:getFlags()

  local delta = e:getProperty(hs.eventtap.event.properties.scrollWheelEventDeltaAxis2)

  local now = hs.timer.secondsSinceEpoch()

  if now - lastScrollTime < cooldown then
    return true
  end

  if delta == 0 then
    return false
  end

  if mods.shift then
    return false
  end

  if delta >= 5 then
    lastScrollTime = now

    if mods.cmd then
      hs.eventtap.keyStroke({"cmd"}, "[", 0)
    else
      hs.eventtap.keyStroke({"cmd", "shift"}, "[", 0)
      hs.timer.doAfter(0.1, function()
        OnTitleChanged(hs.window.focusedWindow())
      end)
    end

    return true
  elseif delta <= -5 then
    lastScrollTime = now

    if mods.cmd then
      hs.eventtap.keyStroke({"cmd"}, "]", 0)
    else
      hs.eventtap.keyStroke({"cmd", "shift"}, "]", 0)
      hs.timer.doAfter(0.1, function()
        OnTitleChanged(hs.window.focusedWindow())
      end)
    end

    return true
  end

  if delta ~= 0 then
    return true
  end
end)


-- Mouse button 4 is usually "button 4" (back side button)
button4Watcher = eventtap.new({ eventTypes.otherMouseDown }, function(event)
  local button = event:getProperty(eventtap.event.properties.mouseEventButtonNumber)

  print("button", button)

  if button == 3 then -- Mouse button numbering starts at 0 (0=left,1=right,2=middle,3=button4)
    hs.eventtap.keyStroke({"cmd"}, "w", 0)

    return true
  end

  if button == 4 then -- Mouse button numbering starts at 0 (0=left,1=right,2=middle,3=button4)
    hs.eventtap.keyStroke({"cmd"}, ";", 0)
    return true -- swallow the event
  end

  if button == 5 then -- Mouse button numbering starts at 0 (0=left,1=right,2=middle,3=button4)
    hs.eventtap.keyStroke({}, "return", 0)
    return true -- swallow the event
  end

  if button == 6 then
    chrome(true)
    local output = hs.audiodevice.defaultOutputDevice()
    output:setMuted(true)
    return true -- swallow the event
  end

  return false
end)

local middleClickInProgress = false
local pointerFreezeTimer

local pointerFreezeWatcher = eventtap.new({
  eventTypes.mouseMoved,
  eventTypes.leftMouseDragged,
  eventTypes.rightMouseDragged,
  eventTypes.otherMouseDragged,
}, function()
  return true
end)

local function freezePointer()
  pointerFreezeWatcher:start()

  if pointerFreezeTimer then
    pointerFreezeTimer:stop()
  end

  pointerFreezeTimer = hs.timer.doAfter(1, function()
    pointerFreezeWatcher:stop()
    pointerFreezeTimer = nil
  end)
end

local function middleMouseEvent(eventType, event)
  return eventtap.event.newMouseEvent(eventType, event:location(), {})
      :setProperty(eventtap.event.properties.mouseEventButtonNumber, 2)
end

-- Retain the watcher after init.lua returns so garbage collection cannot stop it.
G.cmdClickWatcher = eventtap.new({
  eventTypes.leftMouseDown,
  eventTypes.leftMouseDragged,
  eventTypes.leftMouseUp,
}, function(event)
  local kind = event:getType()
  if kind == eventTypes.leftMouseDown then
    middleClickInProgress = event:getFlags().cmd == true
  end

  if not middleClickInProgress then
    return false
  end

  local middleKind = eventTypes.otherMouseDragged
  if kind == eventTypes.leftMouseDown then
    middleKind = eventTypes.otherMouseDown
  elseif kind == eventTypes.leftMouseUp then
    middleKind = eventTypes.otherMouseUp
    middleClickInProgress = false
    freezePointer()
  end

  return true, { middleMouseEvent(middleKind, event) }
end)

hs.hotkey.bind({"cmd"}, "1", function()
  hs.application.launchOrFocus(G.termApp or "kitty")
end)

seschs = hs.hotkey.bind({"cmd"}, "§", function()
  hs.eventtap.keyStroke({"cmd"}, "`")
end)

local appWindows = hs.window.filter.new()
-- Keep focus events tracked between hotkey presses.
appWindows:subscribe(hs.window.filter.windowFocused, function() end)

seschs = hs.hotkey.bind({"cmd"}, "b", function()
  print("")
  print("---- CMD B")
  print(windowFocused)

  local app = hs.application.frontmostApplication()
  local current = hs.window.focusedWindow()

  if not app or not current then return end

  local appid = app and app:bundleID()

  local ids = {}

  for id, info in pairs(windowFocused) do
    if appid and info.appid == appid then
      ids[#ids + 1] = id
    end
  end

  table.sort(ids, function(a, b)
    return windowFocused[a].epoch > windowFocused[b].epoch
  end)

  for _, id in ipairs(ids) do
    local info = windowFocused[id]
    print(id, info.epoch, info.title, info.appid)

    if id ~= current:id() then
      local window = hs.window.get(id)
      if window then
        window:focus()
        return
      end
    end
  end

  print("----")
  print("")
  print("")
end)

hs.hotkey.bind({}, "§", function()
  hs.eventtap.keyStroke({}, "`", 0)
end)

hs.hotkey.bind({"shift"}, "§", function()
  hs.eventtap.keyStroke({"shift"}, "`", 0)
end)

Layer:bind({"cmd"}, "3", function()
  if G.cmd3App then
    hs.application.launchOrFocus(G.cmd3App)
    return
  end
  if not hs.application.launchOrFocus("Slack") then
    hs.application.launchOrFocus("Messages")
  end
end)

Layer:bind({"cmd"}, "2", function()
  Chrome:focus(true)
end)

Layer:bind({"cmd"}, "4", function()
  Chrome:focus(false, "Google Chrome")
end)

hs.hotkey.bind({}, "F11", function()
  output = hs.audiodevice.defaultOutputDevice()

  output:setVolume(output:volume() - 10)
end)

hs.hotkey.bind({}, "F12", function()
  output = hs.audiodevice.defaultOutputDevice()

  output:setVolume(output:volume() + 10)
end)

local ignoreNext = false

chromebinding = hs.hotkey.bind({"cmd"}, "d", function()
    hs.eventtap.scrollWheel({0, -pageScrollStep}, {}, "pixel")
end)

chromebinding2 = hs.hotkey.bind({"cmd"}, "e", function()
    hs.eventtap.keyStroke({"cmd", "shift"}, "[")
end)

chromebinding3 = hs.hotkey.bind({"cmd"}, "s", function()
    hs.eventtap.keyStroke({"cmd", "shift"}, "]")
end)


chromebinding5 = hs.hotkey.bind({"cmd"}, "u", function()
    hs.eventtap.scrollWheel({0, pageScrollStep}, {}, "pixel")
end)

chromebinding:disable()
chromebinding2:disable()
chromebinding3:disable()
-- chromebinding4:disable()
chromebinding5:disable()

-- Page Down/Up to scroll events
hs.hotkey.bind({}, "pagedown", function()
  hs.eventtap.scrollWheel({0, -pageScrollStep}, {}, "pixel")
end)

hs.hotkey.bind({}, "pageup", function()
  hs.eventtap.scrollWheel({0, pageScrollStep}, {}, "pixel")
end)

hs.hotkey.bind({"shift"}, "pagedown", function()
  hs.eventtap.scrollWheel({0, -pageScrollStepSmall}, {}, "pixel")
end)

hs.hotkey.bind({"shift"}, "pageup", function()
  hs.eventtap.scrollWheel({0, pageScrollStepSmall}, {}, "pixel")
end)

thingsbinding = hs.hotkey.bind({"cmd"}, "d", function()
    for _, pressed in ipairs({ true, false }) do
      hs.eventtap.event.newKeyEvent({"cmd"}, "k", pressed)
        :setProperty(hs.eventtap.event.properties.eventSourceUserData, FastBindingBypass)
        :post()
    end
end)
thingsbinding:disable()

w = hs.application.watcher.new(function(name, ev)
  print("APP", name, ev == hs.application.watcher.activated)

  if ev == hs.application.watcher.activated then
    if name == "Google Chrome" or name == "Helium" or name == "Slack" then
      chromebinding:enable()
      chromebinding2:enable()
      chromebinding3:enable()
      -- chromebinding4:enable()
      chromebinding5:enable()
    else
      chromebinding:disable()
      chromebinding2:disable()
      chromebinding3:disable()
      -- chromebinding4:disable()
      chromebinding5:disable()
    end
  end

  if name == "Things" then
    if ev == hs.application.watcher.activated then
      thingsbinding:enable()
    else
      thingsbinding:disable()
    end
  end
end)

w:start()



scrollWatcher:start()
button4Watcher:start()
-- G.cmdClickWatcher:start()

hs.urlevent.bind("chrome", function(_, params)
  chrome(false)
end)

hs.hotkey.bind({"cmd"}, "'", function()
  hs.application.launchOrFocus("kitty")

  hs.eventtap.keyStroke({"control"}, "p", 0, hs.application.get("kitty"))
end)


ActiveLayer:set(Layer)


