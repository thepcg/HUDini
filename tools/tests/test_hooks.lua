-- Core/Hooks.lua: how a lower layer reaches a higher one by hook name only.

local function World()
	local w = H.world()
	w.errors = {}
	w.env.geterrorhandler = function()
		return function(e) table.insert(w.errors, e) end
	end
	w:load("Core/Hooks.lua")
	return w, w.ns
end

H.test("Fire runs every listener in the order they were added, with the values", function()
	local _, ns = World()
	local got = {}
	ns.On("COLOR", function(key) got[#got + 1] = "a " .. key end)
	ns.On("COLOR", function(key) got[#got + 1] = "b " .. key end)
	ns.Fire("COLOR", "mana")
	H.eq(table.concat(got, ","), "a mana,b mana")
end)

H.test("an error in one listener is reported and stops no other", function()
	local w, ns = World()
	local ran = false
	ns.On("APPLY", function() error("broken feature") end)
	ns.On("APPLY", function() ran = true end)
	ns.Fire("APPLY")
	H.eq(ran, true, "the next one ran")
	H.eq(#w.errors, 1, "one report")
	H.ok(tostring(w.errors[1]):find("broken feature", 1, true) ~= nil, "it names the error")
end)

H.test("Ask gives the first answer, and asks no one after it", function()
	local _, ns = World()
	local asked = 0
	ns.On("WHY_SHOW", function() return nil end)
	ns.On("WHY_SHOW", function() return false end)
	ns.On("WHY_SHOW", function() return "a buff is off" end)
	ns.On("WHY_SHOW", function() asked = asked + 1 return "later" end)
	H.eq(ns.Ask("WHY_SHOW"), "a buff is off")
	H.eq(asked, 0)
end)

H.test("Ask with no listener, or with one that fails, has no answer", function()
	local w, ns = World()
	H.eq(ns.Ask("WHY_HOLD"), nil)
	ns.On("WHY_HOLD", function() error("no") end)
	H.eq(ns.Ask("WHY_HOLD"), nil)
	H.eq(#w.errors, 1)
end)

H.test("a hook name that is not in the list is an error at once", function()
	local _, ns = World()
	H.eq(pcall(ns.On, "APLY", function() end), false)
	H.eq(pcall(ns.Fire, "APLY"), false)
	H.eq(pcall(ns.Ask, "APLY"), false)
end)
