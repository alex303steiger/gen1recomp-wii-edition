-- Wii platform detection, narrow WiiLÖVE aliases and input aggregation.
-- Self-contained: luajit tests/engine/platform_wii_test.lua

package.path = "./?.lua;./?/init.lua;" .. package.path
local T = require("tests.harness")
local eq = T.eq
local savedLove = _G.love

local lastColor, lastBackground, lastClear
_G.love = {
  system = { getConsole = function() return "Wii" end },
  graphics = {
    newTexture = function(path) return "texture:" .. path end,
    setColor = function(...) lastColor = {...} end,
    setBackgroundColor = function(...) lastBackground = {...} end,
    clear = function(...) lastClear = {...} end,
  },
}
package.loaded["src.platform.WiiCompat"] = nil
local WiiCompat = require("src.platform.WiiCompat")
eq(WiiCompat.install(), true, "WiiLÖVE detected")
eq(love.system.getOS(), "Wii", "LÖVE OS compatibility name")
eq(love.graphics.newImage("icon.png"), "texture:icon.png", "image alias")
love.graphics.setDefaultFilter("nearest", "nearest")
local linearOk = pcall(love.graphics.setDefaultFilter, "linear", "linear")
eq(linearOk, false, "unsupported linear filtering is rejected")
love.graphics.setColor(1, 0.5, 0, 1)
eq(lastColor[1], 255, "normalized red channel")
eq(lastColor[2], 128, "normalized green channel")
eq(lastColor[3], 0, "normalized blue channel")
eq(lastColor[4], 255, "normalized alpha channel")
love.graphics.setBackgroundColor(0.25, 0.5, 0.75, 1)
eq(lastBackground[1], 64, "background color conversion")
love.graphics.clear(0, 0, 0, 1)
eq(lastClear[4], 255, "clear alpha conversion")
love.graphics.setColor(255, 128, 0, 255)
eq(lastColor[1], 255, "byte-valued colors preserved")
eq(lastColor[2], 128, "byte-valued color channels preserved")
local quitRequested = false
love.event = { quit = function() quitRequested = true end }
love.homepressed()
eq(quitRequested, true, "HOME requests orderly application quit")
local wiiPoll = function() end
love.event.poll = wiiPoll
eq(WiiCompat.eventPollIterator(), wiiPoll, "Wii event poll is used as iterator")

package.loaded["src.core.Platform"] = nil
local Platform = require("src.core.Platform")
Platform._resetForTests()
local caps = Platform.detect()
eq(caps.os, "Wii", "Wii platform name")
eq(caps.wii, true, "Wii platform flag")
eq(caps.console, true, "Wii is a console")
eq(caps.canSpawnProcess, false, "cannot spawn host processes")
eq(caps.networkValidated, false, "network/updater gated")
eq(caps.canFetchRemote, false, "no HTTP bridge")
eq(Platform.isWii(), true, "isWii helper")

local held = {}
_G.love = {
  keypressed = function(key) held[key] = true end,
  keyreleased = function(key) held[key] = nil end,
  wiimote = {
    isConnected = function(id) return id == 0 or id == 1 end,
    getExtension = function(id) return id == 0 and "Nunchuk" or "Classic Controller" end,
    isDown = function(id, button)
      if id == 0 then return button == "up" or button == "a" or button == "c" end
      return button == "a"
    end,
    isClassicDown = function(id, button) return id == 1 and button == "right" end,
  },
}
package.loaded["src.platform.WiiInput"] = nil
local WiiInput = require("src.platform.WiiInput")
eq(WiiInput.update(), true, "controller poll succeeds")
eq(held.up, true, "Wiimote D-pad maps to movement")
eq(held.z, true, "Wiimote A maps to game A")
eq(held.q, true, "Nunchuk C maps to L")
eq(held.right, true, "Classic Controller maps digital D-pad")
_G.love.wiimote.isConnected = function(id) return id == 1 end
_G.love.wiimote.isDown = function(id, button) return id == 1 and button == "a" end
eq(WiiInput.update(), true, "second poll succeeds")
eq(held.z, true, "remaining remote retains A")
_G.love.wiimote.isConnected = function() return false end
WiiInput.update()
eq(held.z, nil, "A released after all remotes release")
eq(held.up, nil, "movement released on disconnect")

_G.love = { system = { getOS = function() return "Linux" end } }
package.loaded["src.platform.WiiCompat"] = nil
local DesktopCompat = require("src.platform.WiiCompat")
eq(DesktopCompat.install(), false, "desktop runtime unchanged")
local desktopIterator = function() end
_G.love.event = { poll = function() return desktopIterator end }
eq(DesktopCompat.eventPollIterator(), desktopIterator, "desktop poll returns iterator")

_G.love = savedLove
package.loaded["src.core.Platform"] = nil
package.loaded["src.platform.WiiCompat"] = nil
package.loaded["src.platform.WiiInput"] = nil
T.finish()
