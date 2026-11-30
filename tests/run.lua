-- Offline tests for the noise and pollution card and its probe commands. Run from anywhere:
--   luajit tests/run.lua
-- No game needed: the globals the scripts expect (api, ug_require, _,
-- debugPrint) are stubbed below with just enough behaviour.

local root = (arg and arg[0] or "tests/run.lua"):match("^(.*)/tests/[^/]*$") or "."

local loaders = package.loaders or package.searchers
table.insert(loaders, 2, function(name)
	local rel = name:match("^hummer_industry_pollution_display::/(.*)$")
	if rel then return assert(loadfile(root .. "/content/" .. rel)) end
end)

local failures, passes = 0, 0
local function test(name, fn)
	local ok, err = pcall(fn)
	if ok then
		passes = passes + 1
		print("PASS " .. name)
	else
		failures = failures + 1
		print("FAIL " .. name .. "\n     " .. tostring(err))
	end
end
local function eq(a, b, msg)
	if a ~= b then error((msg or "values differ") .. ": " .. tostring(a) .. " ~= " .. tostring(b), 2) end
end

------------------------------------------------------------------------
-- ipd_core (pure)
------------------------------------------------------------------------
local core = require "hummer_industry_pollution_display::/gui/ipd_core.lua"

test("round: floor(x + 0.5), like the engine's mathutil.round", function()
	eq(core.round(0), 0)
	eq(core.round(2.4), 2)
	eq(core.round(2.5), 3)
	eq(core.round(-2.5), -2)
	eq(core.round(-0.4), 0)
	eq(core.round(-0.6), -1)
end)

test("collectEmitters: skips entities without an emitter, keeps order", function()
	local comps = { [10] = { noisePower = 1 }, [30] = { noisePower = 3 } }
	local list = core.collectEmitters({ 10, 20, 30 }, function(e) return comps[e] end)
	eq(#list, 2)
	eq(list[1].noisePower, 1)
	eq(list[2].noisePower, 3)
end)

test("collectEmitters: nil / empty input gives an empty list", function()
	eq(#core.collectEmitters(nil, function() error("not called") end), 0)
	eq(#core.collectEmitters({}, function() error("not called") end), 0)
end)

test("sumEmissions: totals are rounded, count is the emitter count", function()
	local r = core.sumEmissions({
		{ noisePower = 10.2, pollutionPower = 0.4 },
		{ noisePower = 5.4, pollutionPower = 7.1 },
	})
	eq(r.noise, 16)      -- 15.6
	eq(r.pollution, 8)   -- 7.5
	eq(r.count, 2)
end)

test("sumEmissions: no emitters -> zeros and count 0", function()
	local r = core.sumEmissions({})
	eq(r.noise, 0); eq(r.pollution, 0); eq(r.count, 0)
	r = core.sumEmissions(nil)
	eq(r.count, 0)
end)

test("sumEmissions: greenified industry at 0 still counts as emitting", function()
	local r = core.sumEmissions({ { noisePower = 0, pollutionPower = 0 } })
	eq(r.count, 1)
	eq(r.pollution, 0)
end)

test("sumEmissions: a missing field is treated as 0", function()
	local r = core.sumEmissions({ { noisePower = 3 } })
	eq(r.noise, 3); eq(r.pollution, 0)
end)

test("unwrapParams: params first, or after a react ref", function()
	local p = { entityId = 1 }
	eq(core.unwrapParams(p, nil), p)
	eq(core.unwrapParams({ is_react_ref_info = true }, p), p)
end)

test("makeChangeLogger: emits a line once per key until it changes", function()
	local out = {}
	local lg = core.makeChangeLogger(function(l) out[#out + 1] = l end)
	lg(1, "a"); lg(1, "a"); lg(2, "a"); lg(1, "b"); lg(1, "b")
	eq(#out, 3)
	eq(out[3], "b")
	lg(1, "a")
	eq(#out, 4, "returning to an earlier line logs again")
end)

------------------------------------------------------------------------
-- ipd.script (plugin recipe wired to stubbed engine + react)
------------------------------------------------------------------------
local CT = {
	CONSTRUCTION = "CONSTRUCTION", EMISSION_EMITTER = "EMISSION_EMITTER", STATION_GROUP = "STATION_GROUP",
	WAREHOUSE = "WAREHOUSE", VEHICLE_DEPOT = "VEHICLE_DEPOT", INDUSTRY = "INDUSTRY", STATION = "STATION",
}
-- { entities = {id=true}, con = {conEntity -> construction}, sub2con = {sub -> con}, emitters = {id -> comp},
--   groups = {groupEntity -> STATION_GROUP component}, marks = {id -> {COMPONENT = true}} }
local world

api = {
	type = { ComponentType = CT },
	engine = {
		entityExists = function(e) return world.entities[e] == true end,
		getComponent = function(e, ct)
			-- The engine throws for an entity that does not exist (incl. -1).
			if not (world.entities[e] or world.con[e]) then error("Invalid entity: " .. tostring(e)) end
			if ct == CT.CONSTRUCTION then return world.con[e] end
			if ct == CT.STATION_GROUP then return world.groups and world.groups[e] end
			if ct == CT.EMISSION_EMITTER then
				if world.throwOnEmitter then error(world.throwOnEmitter) end
				return world.emitters[e]
			end
			return world.marks and world.marks[e] and world.marks[e][ct] or nil
		end,
		-- only here to trip a depot read that wrongly uses industry APIs
		util = { industry = { getIndustryProductivityInfo = function() return {} end } },
		system = {
			streetConnectorSystem = {
				getConstructionEntityForSubconstruction = function(e) return world.sub2con[e] end,
			},
		},
	},
}
local logs = {}
debugPrint = function(msg) logs[#logs + 1] = msg end

local registered = {}
local stepStateFn
local stepStateCalls = 0
local cards = {}
local stubs = {
	["::/gui/main/react.lua"] = {
		RegisterPluginRecipe = function(extensionPoint, name, fn)
			registered[#registered + 1] = { ep = extensionPoint, name = name }
			return fn
		end,
	},
	["::/gui/main/builtin.lua"] = {
		type = { Orientation = { Vertical = "V" } },
		BoxLayout = function(p) return { kind = "BoxLayout", p = p } end,
	},
	["::/gui/main/engine_react_util.tl"] = {
		useStepState = function(fn)
			stepStateCalls = stepStateCalls + 1
			stepStateFn = fn
			local v = fn()
			return { old = function() return v end }
		end,
	},
	["::/gui/main/content_card.tl"] = {
		ContentCard = function(p) cards[#cards + 1] = p; return { kind = "ContentCard", p = p } end,
		makeRecipeAndParam = function(recipe, param) return { recipe = recipe, param = param } end,
	},
	["::/gui/entity_window/entity_window_util.tl"] = { NoiseAndPollution = "NoiseAndPollutionRecipe" },
	["::/gui/entity_window/industry/industry_eow.script.tl"] = { IndustryEowExtensionPoint = { id = "::IndustryEowExtensionPoint" } },
	["::/gui/entity_window/maintenance_station/maintenance_station_eow.script.tl"] = { MaintenanceStationEowExtensionPoint = { id = "::MaintenanceStationEowExtensionPoint" } },
	["::/gui/entity_window/warehouse/warehouse_eow.script.tl"] = { WarehouseEowExtensionPoint = { id = "::WarehouseEowExtensionPoint" } },
	["::/gui/entity_window/station_group/station_group_eow.script.tl"] = { StationGroupEowExtensionPoint = { id = "::StationGroupEowExtensionPoint" } },
}
ug_require = function(path)
	return assert(stubs[path], "unexpected ug_require: " .. tostring(path))
end

local exports = {}
test("script: registers the industry, maintenance station, warehouse and station group plugins, exports via data()", function()
	local chunk = assert(loadfile(root .. "/content/gui/ipd.script.lua"))
	local chunkReturn = chunk()
	eq(chunkReturn, nil, "a .script.lua must not return a value")
	eq(type(data), "function", "global data() must be defined")
	exports = data()
	eq(#registered, 4)
	eq(registered[1].ep.id, "::IndustryEowExtensionPoint")
	eq(registered[1].name, "IndustryEmissionsPlugin")
	eq(registered[2].ep.id, "::MaintenanceStationEowExtensionPoint")
	eq(registered[2].name, "MaintenanceStationEmissionsPlugin")
	eq(type(exports.IndustryEmissionsPlugin), "function")
	eq(registered[3].ep.id, "::WarehouseEowExtensionPoint")
	eq(registered[3].name, "WarehouseEmissionsPlugin")
	eq(type(exports.MaintenanceStationEmissionsPlugin), "function")
	eq(type(exports.WarehouseEmissionsPlugin), "function")
	eq(registered[4].ep.id, "::StationGroupEowExtensionPoint")
	eq(registered[4].name, "StationGroupEmissionsPlugin")
	eq(type(exports.StationGroupEmissionsPlugin), "function")
end)

-- The res files are what the engine actually reads: each must name an
-- extension point and an export that the script really provides.
local function loadRes(file)
	data = nil
	assert(loadfile(root .. "/content/gui/" .. file))()
	local r = data()
	data = nil
	return r
end

test("res: each plugin resource points at its extension point and an existing export", function()
	for _, c in ipairs({
		{ file = "ipd.res.lua", ep = "::IndustryEowExtensionPoint", export = "IndustryEmissionsPlugin" },
		{ file = "ipd_maintenance.res.lua", ep = "::MaintenanceStationEowExtensionPoint", export = "MaintenanceStationEmissionsPlugin" },
		{ file = "ipd_warehouse.res.lua", ep = "::WarehouseEowExtensionPoint", export = "WarehouseEmissionsPlugin" },
		{ file = "ipd_station_group.res.lua", ep = "::StationGroupEowExtensionPoint", export = "StationGroupEmissionsPlugin" },
	}) do
		local r = loadRes(c.file)
		eq(r.type, "react-plugin " .. c.ep, c.file)
		eq(r.data.filePath, "hummer_industry_pollution_display::/gui/ipd.script@" .. c.export, c.file)
		eq(type(exports[c.export]), "function", c.file)
		eq(type(r.data.order), "number", c.file)
	end
	-- Between the base maintenance pool (20) and balance (30) cards.
	eq(loadRes("ipd_maintenance.res.lua").data.order, 25)
	-- Above the base stocks (20), like the industry card (15).
	eq(loadRes("ipd_warehouse.res.lua").data.order, 15)
	eq(loadRes("ipd.res.lua").data.order, 15)
	-- The base has no plugin in the station window; other mods use 90 and
	-- up: below them, so the card comes first, right under the notifications.
	local stationOrder = loadRes("ipd_station_group.res.lua").data.order
	eq(stationOrder, 50)
	assert(stationOrder < 90, "before the other mods' station cards")
end)

local function render(entityId, params)
	cards = {}
	params = params or {}
	params.entityId = entityId
	params.gameCtx = params.gameCtx or { ctx = true }
	params.showCalloutOnRightSide = true
	return exports.IndustryEmissionsPlugin(params)
end

test("recipe: sums the emitters of the industry's construction into a NoiseAndPollution card", function()
	world = {
		entities = { [100] = true, [101] = true, [102] = true },
		sub2con = { [100] = 50 },
		con = { [50] = { subconstructions = { 100, 101, 102 } } },
		emitters = {
			[100] = { noisePower = 40.3, pollutionPower = 12.6 },
			[102] = { noisePower = 10, pollutionPower = 3 },
		},
	}
	local node = render(100)
	eq(node.kind, "BoxLayout")
	eq(node.p.meta.class, "box-plugin-vertical-space")
	eq(#cards, 1)
	eq(cards[1].recipeAndParamPermanent.recipe, "NoiseAndPollutionRecipe")
	eq(cards[1].recipeAndParamPermanent.param.noise, 50)
	eq(cards[1].recipeAndParamPermanent.param.pollution, 16)
	eq(cards[1].gameCtx.ctx, true)
	eq(cards[1].showOnRightSide, true)
	eq(node.p.children[1].kind, "ContentCard")
end)

test("recipe: construction without any emitter renders no card", function()
	world = {
		entities = { [100] = true, [101] = true },
		sub2con = { [100] = 50 },
		con = { [50] = { subconstructions = { 100, 101 } } },
		emitters = {},
	}
	local node = render(100)
	eq(#cards, 0)
	eq(node.p.children[1], nil)
end)

test("recipe: vanished entity renders no card and does not touch the engine", function()
	world = { entities = {}, sub2con = {}, con = {}, emitters = {} }
	api.engine.system.streetConnectorSystem.getConstructionEntityForSubconstruction = function()
		error("must not be called for a vanished entity")
	end
	local node = render(999)
	eq(#cards, 0)
	eq(node.p.children[1], nil)
	api.engine.system.streetConnectorSystem.getConstructionEntityForSubconstruction = function(e) return world.sub2con[e] end
end)

test("recipe: engine's -1 'no construction' answer -> no card, no getComponent(-1)", function()
	world = { entities = { [7] = true }, sub2con = { [7] = -1 }, con = {}, emitters = {} }
	render(7)
	eq(#cards, 0)
end)

test("recipe: nil construction entity -> no card", function()
	world = { entities = { [7] = true }, sub2con = {}, con = {}, emitters = {} }
	render(7)
	eq(#cards, 0)
end)

test("recipe: exactly one useStepState hook per render, with and without a card", function()
	world = {
		entities = { [100] = true },
		sub2con = { [100] = 50 },
		con = { [50] = { subconstructions = { 100 } } },
		emitters = { [100] = { noisePower = 1, pollutionPower = 1 } },
	}
	stepStateCalls = 0
	render(100); eq(#cards, 1); eq(stepStateCalls, 1)
	world.emitters = {}
	stepStateCalls = 0
	render(100); eq(#cards, 0); eq(stepStateCalls, 1)
end)

test("recipe: params may arrive after a react ref (first/last plugin)", function()
	world = {
		entities = { [100] = true },
		sub2con = { [100] = 50 },
		con = { [50] = { subconstructions = { 100 } } },
		emitters = { [100] = { noisePower = 1, pollutionPower = 2 } },
	}
	cards = {}
	exports.IndustryEmissionsPlugin({ is_react_ref_info = true }, { entityId = 100, gameCtx = {}, showCalloutOnRightSide = false })
	eq(#cards, 1)
	eq(cards[1].recipeAndParamPermanent.param.pollution, 2)
end)

test("recipe: the engine read is deferred to the step state", function()
	world = {
		entities = { [100] = true },
		sub2con = { [100] = 50 },
		con = { [50] = { subconstructions = { 100 } } },
		emitters = { [100] = { noisePower = 0, pollutionPower = 5 } },
	}
	render(100)
	world.emitters[100].pollutionPower = 9
	eq(stepStateFn().pollution, 9)
end)

------------------------------------------------------------------------
-- maintenance station / depot window
------------------------------------------------------------------------
local function renderDepot(entityId)
	cards = {}
	return exports.MaintenanceStationEmissionsPlugin({ entityId = entityId, gameCtx = { depot = true }, showCalloutOnRightSide = false })
end

test("depot: the depot subconstruction's emitter becomes a NoiseAndPollution card", function()
	-- keyEntity of the window is the VEHICLE_DEPOT subconstruction itself.
	world = {
		entities = { [200] = true, [201] = true },
		sub2con = { [200] = 60 },
		con = { [60] = { subconstructions = { 200, 201 } } },
		emitters = { [200] = { noisePower = 35.5, pollutionPower = 75.2 } },
	}
	local node = renderDepot(200)
	eq(#cards, 1)
	eq(cards[1].recipeAndParamPermanent.recipe, "NoiseAndPollutionRecipe")
	eq(cards[1].recipeAndParamPermanent.param.noise, 36)
	eq(cards[1].recipeAndParamPermanent.param.pollution, 75)
	eq(cards[1].gameCtx.depot, true)
	eq(cards[1].showOnRightSide, false)
	eq(node.p.children[1].kind, "ContentCard")
end)

test("depot: follows pool usage changes through the step state", function()
	world = {
		entities = { [200] = true },
		sub2con = { [200] = 60 },
		con = { [60] = { subconstructions = { 200 } } },
		emitters = { [200] = { noisePower = 20, pollutionPower = 50 } },
	}
	renderDepot(200)
	world.emitters[200] = { noisePower = 40, pollutionPower = 100 }
	local r = stepStateFn()
	eq(r.noise, 40)
	eq(r.pollution, 100)
end)

test("depot: no industry API is used and nothing is logged", function()
	world = {
		entities = { [200] = true },
		sub2con = { [200] = 60 },
		con = { [60] = { subconstructions = { 200 } } },
		emitters = { [200] = { noisePower = 20, pollutionPower = 50 } },
	}
	local real = api.engine.util.industry.getIndustryProductivityInfo
	api.engine.util.industry.getIndustryProductivityInfo = function() error("industry API used for a depot") end
	logs = {}
	renderDepot(200)
	stepStateFn()
	api.engine.util.industry.getIndustryProductivityInfo = real
	eq(#logs, 0, "unexpected log: " .. tostring(logs[1]))
	eq(#cards, 1)
end)

test("depot: only the depot entity's emitter, not other emitting parts of its construction", function()
	-- e.g. a modded station with a built-in depot: the station's emission is
	-- not the depot's, and the emissions script only drives the depot entity.
	world = {
		entities = { [200] = true, [210] = true },
		sub2con = { [200] = 60, [210] = 60 },
		con = { [60] = { subconstructions = { 210, 200 } } },
		emitters = { [200] = { noisePower = 20, pollutionPower = 50 }, [210] = { noisePower = 99, pollutionPower = 99 } },
	}
	renderDepot(200)
	eq(#cards, 1)
	eq(cards[1].recipeAndParamPermanent.param.noise, 20)
	eq(cards[1].recipeAndParamPermanent.param.pollution, 50)
end)

test("depot: shown even when the engine reports no construction", function()
	world = { entities = { [200] = true }, sub2con = { [200] = -1 }, con = {}, emitters = { [200] = { noisePower = 1, pollutionPower = 2 } } }
	renderDepot(200)
	eq(#cards, 1)
	eq(cards[1].recipeAndParamPermanent.param.pollution, 2)
end)

test("depot: no emitter / vanished entity -> no card", function()
	world = { entities = { [200] = true }, sub2con = { [200] = 60 }, con = { [60] = { subconstructions = { 200 } } }, emitters = {} }
	renderDepot(200); eq(#cards, 0)
	world = { entities = {}, sub2con = {}, con = {}, emitters = {} }
	local node = renderDepot(200); eq(#cards, 0); eq(node.p.children[1], nil)
end)

test("depot: params may arrive after a react ref (first/last plugin)", function()
	world = {
		entities = { [200] = true },
		sub2con = { [200] = 60 },
		con = { [60] = { subconstructions = { 200 } } },
		emitters = { [200] = { noisePower = 1, pollutionPower = 3 } },
	}
	cards = {}
	exports.MaintenanceStationEmissionsPlugin({ is_react_ref_info = true }, { entityId = 200, gameCtx = {}, showCalloutOnRightSide = true })
	eq(#cards, 1)
	eq(cards[1].recipeAndParamPermanent.param.pollution, 3)
end)

------------------------------------------------------------------------
-- warehouse window
------------------------------------------------------------------------
local function renderWarehouse(entityId, extra)
	cards = {}
	local params = { entityId = entityId, gameCtx = { warehouse = true }, showCalloutOnRightSide = true }
	for k, v in pairs(extra or {}) do params[k] = v end
	return exports.WarehouseEmissionsPlugin(params)
end

-- As measured in game: the WAREHOUSE entity carries the emitter, its
-- construction (warehouse.con) carries none and has no subconstruction
-- worth summing.
test("warehouse: the warehouse entity's own emitter becomes a NoiseAndPollution card", function()
	world = {
		entities = { [300] = true },
		sub2con = { [300] = 70 },
		con = { [70] = { subconstructions = {} } },
		emitters = { [300] = { noisePower = 26.6, pollutionPower = 120.4 } },
	}
	logs = {}
	local node = renderWarehouse(300, { state = { isModifiable = true } })
	eq(node.kind, "BoxLayout")
	eq(node.p.meta.class, "box-plugin-vertical-space")
	eq(#cards, 1)
	eq(cards[1].recipeAndParamPermanent.recipe, "NoiseAndPollutionRecipe")
	eq(cards[1].recipeAndParamPermanent.param.noise, 27)
	eq(cards[1].recipeAndParamPermanent.param.pollution, 120)
	eq(cards[1].gameCtx.warehouse, true)
	eq(cards[1].showOnRightSide, true)
	eq(node.p.children[1].kind, "ContentCard")
	eq(#logs, 0, "unexpected log: " .. tostring(logs[1]))
end)

test("warehouse: follows the stock fill through the step state", function()
	world = { entities = { [300] = true }, sub2con = { [300] = 70 }, con = { [70] = {} }, emitters = { [300] = { noisePower = 20, pollutionPower = 100 } } }
	renderWarehouse(300)
	world.emitters[300] = { noisePower = 40, pollutionPower = 151 }
	local r = stepStateFn()
	eq(r.noise, 40)
	eq(r.pollution, 151)
end)

-- e.g. a drive-in warehouse: its construction also holds a station, which
-- is not part of the warehouse's emission
test("warehouse: only the warehouse entity, not other parts of its construction", function()
	world = {
		entities = { [300] = true, [310] = true },
		sub2con = { [300] = 70, [310] = 70 },
		con = { [70] = { subconstructions = { 310, 300 } } },
		emitters = { [300] = { noisePower = 30, pollutionPower = 140 }, [310] = { noisePower = 99, pollutionPower = 99 } },
	}
	renderWarehouse(300)
	eq(#cards, 1)
	eq(cards[1].recipeAndParamPermanent.param.noise, 30)
	eq(cards[1].recipeAndParamPermanent.param.pollution, 140)
end)

test("warehouse: no emitter / vanished / nil entity -> no card, nothing logged", function()
	logs = {}
	world = { entities = { [300] = true }, sub2con = {}, con = {}, emitters = {} }
	renderWarehouse(300); eq(#cards, 0)
	world = { entities = {}, sub2con = {}, con = {}, emitters = {} }
	local node = renderWarehouse(300); eq(#cards, 0); eq(node.p.children[1], nil)
	node = renderWarehouse(nil); eq(#cards, 0); eq(node.p.children[1], nil)
	eq(#logs, 0, "unexpected log: " .. tostring(logs[1]))
end)

-- The engine hands out components as userdata, not tables: the fields must
-- be read through the __index of that userdata.
test("warehouse: a userdata emitter is read through its __index", function()
	local emitter = newproxy(true)
	getmetatable(emitter).__index = function(_, k)
		return ({ noisePower = 33.5, pollutionPower = 101.2 })[k]
	end
	world = { entities = { [300] = true }, sub2con = {}, con = {}, emitters = { [300] = emitter } }
	logs = {}
	renderWarehouse(300)
	eq(#cards, 1)
	eq(cards[1].recipeAndParamPermanent.param.noise, 34)
	eq(cards[1].recipeAndParamPermanent.param.pollution, 101)
	eq(#logs, 0, "unexpected log: " .. tostring(logs[1]))
end)

test("warehouse: a userdata emitter that throws on a field -> no card, one log line", function()
	local emitter = newproxy(true)
	getmetatable(emitter).__index = function(_, k) error("no member " .. k) end
	world = { entities = { [300] = true }, sub2con = {}, con = {}, emitters = { [300] = emitter } }
	logs = {}
	renderWarehouse(300)
	stepStateFn(); stepStateFn()
	eq(#cards, 0)
	eq(#logs, 1)
	assert(logs[1]:find("^%[IPD%] emission read failed: .*no member"), logs[1])
end)

test("warehouse: params may arrive after a react ref (first/last plugin)", function()
	world = { entities = { [300] = true }, sub2con = {}, con = {}, emitters = { [300] = { noisePower = 1, pollutionPower = 5 } } }
	cards = {}
	exports.WarehouseEmissionsPlugin({ is_react_ref_info = true }, { entityId = 300, gameCtx = {}, showCalloutOnRightSide = false })
	eq(#cards, 1)
	eq(cards[1].recipeAndParamPermanent.param.pollution, 5)
end)

test("warehouse: a throwing read renders no card and logs", function()
	world = {
		entities = { [300] = true },
		sub2con = {}, con = {},
		emitters = { [300] = { noisePower = 1, pollutionPower = 2 } },
		throwOnEmitter = "warehouse read failed",
	}
	logs = {}
	renderWarehouse(300)
	stepStateFn()
	eq(#cards, 0)
	eq(#logs, 1)
	assert(logs[1]:find("warehouse read failed", 1, true), logs[1])
end)

------------------------------------------------------------------------
-- station window (station group)
------------------------------------------------------------------------
local function renderStationGroup(entityId)
	cards = {}
	return exports.StationGroupEmissionsPlugin({ entityId = entityId, gameCtx = { station = true }, showCalloutOnRightSide = true })
end

-- As measured in game: the group (the window's entity) has no emitter, its
-- STATION entities have one when their model defines emissions.
test("station group: the station's emitter becomes a NoiseAndPollution card", function()
	world = {
		entities = { [400] = true, [401] = true },
		sub2con = {}, con = {},
		groups = { [400] = { stations = { 401 } } },
		emitters = { [401] = { noisePower = 12.4, pollutionPower = 30.6 } },
	}
	logs = {}
	local node = renderStationGroup(400)
	eq(node.kind, "BoxLayout")
	eq(node.p.meta.class, "box-plugin-vertical-space")
	eq(#cards, 1)
	eq(cards[1].recipeAndParamPermanent.recipe, "NoiseAndPollutionRecipe")
	eq(cards[1].recipeAndParamPermanent.param.noise, 12)
	eq(cards[1].recipeAndParamPermanent.param.pollution, 31)
	eq(cards[1].gameCtx.station, true)
	eq(cards[1].showOnRightSide, true)
	eq(#logs, 0, "unexpected log: " .. tostring(logs[1]))
end)

test("station group: two or more stations -> one card with the sum of those with an emitter", function()
	world = {
		entities = { [400] = true, [401] = true, [402] = true, [403] = true },
		sub2con = {}, con = {},
		groups = { [400] = { stations = { 401, 402, 403 } } },
		-- 402 is a small stop without emission metadata
		emitters = { [401] = { noisePower = 10.3, pollutionPower = 4.2 }, [403] = { noisePower = 5.3, pollutionPower = 0.4 } },
	}
	renderStationGroup(400)
	eq(#cards, 1)
	eq(cards[1].recipeAndParamPermanent.param.noise, 16)      -- 15.6
	eq(cards[1].recipeAndParamPermanent.param.pollution, 5)   -- 4.6
end)

-- an unused bus terminal: an emitter at 0 / 0 still shows the card, as an
-- idle depot or a greenified industry does
test("station group: an emitter at 0 still shows the card", function()
	world = {
		entities = { [400] = true, [401] = true }, sub2con = {}, con = {},
		groups = { [400] = { stations = { 401 } } },
		emitters = { [401] = { noisePower = 0, pollutionPower = 0 } },
	}
	renderStationGroup(400)
	eq(#cards, 1)
	eq(cards[1].recipeAndParamPermanent.param.noise, 0)
	eq(cards[1].recipeAndParamPermanent.param.pollution, 0)
end)

test("station group: only stations without an emitter (e.g. an industry's loading station) -> no card", function()
	world = {
		entities = { [400] = true, [401] = true, [402] = true }, sub2con = {}, con = {},
		groups = { [400] = { stations = { 401, 402 } } },
		emitters = {},
	}
	logs = {}
	local node = renderStationGroup(400)
	eq(#cards, 0)
	eq(node.p.children[1], nil)
	eq(#logs, 0, "unexpected log: " .. tostring(logs[1]))
end)

test("station group: no station / no group component / vanished / nil -> no card, nothing logged", function()
	logs = {}
	world = { entities = { [400] = true }, sub2con = {}, con = {}, groups = { [400] = { stations = {} } }, emitters = {} }
	renderStationGroup(400); eq(#cards, 0)
	world.groups[400] = { }
	renderStationGroup(400); eq(#cards, 0)
	world.groups = {}
	renderStationGroup(400); eq(#cards, 0)
	world = { entities = {}, sub2con = {}, con = {}, emitters = {} }
	renderStationGroup(400); eq(#cards, 0)
	renderStationGroup(nil); eq(#cards, 0)
	eq(#logs, 0, "unexpected log: " .. tostring(logs[1]))
end)

-- the group's own emitter (none in the game) is not what the station emits;
-- a station the group still lists but that is gone is skipped, not read
test("station group: neither the group's own entity nor a vanished station is read", function()
	world = {
		entities = { [400] = true, [401] = true }, sub2con = {}, con = {},
		groups = { [400] = { stations = { 405, 401 } } },
		emitters = { [400] = { noisePower = 99, pollutionPower = 99 }, [401] = { noisePower = 3, pollutionPower = 7 } },
	}
	logs = {}
	renderStationGroup(400)
	eq(#cards, 1)
	eq(cards[1].recipeAndParamPermanent.param.noise, 3)
	eq(cards[1].recipeAndParamPermanent.param.pollution, 7)
	eq(#logs, 0, "unexpected log: " .. tostring(logs[1]))
end)

test("station group: userdata emitters are read through their __index", function()
	local function ud(n, p)
		local u = newproxy(true)
		getmetatable(u).__index = function(_, k) return ({ noisePower = n, pollutionPower = p })[k] end
		return u
	end
	world = {
		entities = { [400] = true, [401] = true, [402] = true }, sub2con = {}, con = {},
		groups = { [400] = { stations = { 401, 402 } } },
		emitters = { [401] = ud(1.5, 2.5), [402] = ud(1, 1) },
	}
	renderStationGroup(400)
	eq(cards[1].recipeAndParamPermanent.param.noise, 3)      -- 2.5
	eq(cards[1].recipeAndParamPermanent.param.pollution, 4)  -- 3.5
end)

test("station group: follows the stations' emission through the step state", function()
	world = {
		entities = { [400] = true, [401] = true }, sub2con = {}, con = {},
		groups = { [400] = { stations = { 401 } } },
		emitters = { [401] = { noisePower = 1, pollutionPower = 1 } },
	}
	renderStationGroup(400)
	world.emitters[401] = { noisePower = 8, pollutionPower = 20 }
	local r = stepStateFn()
	eq(r.noise, 8); eq(r.pollution, 20)
end)

test("station group: a throwing read renders no card and logs once", function()
	world = {
		entities = { [400] = true, [401] = true }, sub2con = {}, con = {},
		groups = { [400] = { stations = { 401 } } },
		emitters = { [401] = { noisePower = 1, pollutionPower = 2 } },
		throwOnEmitter = "station read failed",
	}
	logs = {}
	renderStationGroup(400)
	stepStateFn(); stepStateFn()
	eq(#cards, 0)
	eq(#logs, 1)
	assert(logs[1]:find("^%[IPD%] emission read failed: .*station read failed"), logs[1])
end)

test("station group: params may arrive after a react ref (first/last plugin)", function()
	world = {
		entities = { [400] = true, [401] = true }, sub2con = {}, con = {},
		groups = { [400] = { stations = { 401 } } },
		emitters = { [401] = { noisePower = 2, pollutionPower = 6 } },
	}
	cards = {}
	exports.StationGroupEmissionsPlugin({ is_react_ref_info = true }, { entityId = 400, gameCtx = {}, showCalloutOnRightSide = false })
	eq(#cards, 1)
	eq(cards[1].recipeAndParamPermanent.param.pollution, 6)
end)

------------------------------------------------------------------------
-- ipd_read: kinds and the report behind a card
------------------------------------------------------------------------
local read = require "hummer_industry_pollution_display::/gui/ipd_read.lua"

local function sampleWorld()
	return {
		entities = { [100] = true, [101] = true, [200] = true, [300] = true, [400] = true, [401] = true, [402] = true, [500] = true },
		sub2con = { [100] = 50 },
		con = { [50] = { subconstructions = { 100, 101 } } },
		groups = { [400] = { stations = { 401, 402 } } },
		marks = {
			[100] = { INDUSTRY = {} }, [200] = { VEHICLE_DEPOT = {} },
			[300] = { WAREHOUSE = {} }, [400] = { STATION_GROUP = {} },
		},
		emitters = {
			[100] = { noisePower = 4.4, pollutionPower = 9.5 },
			[200] = { noisePower = 2, pollutionPower = 3 },
			[300] = { noisePower = 20.2, pollutionPower = 100.6 },
			[401] = { noisePower = 6.2, pollutionPower = 1.1 },
		},
	}
end

test("read.detectKind: by the component each window keys on; nil for others", function()
	world = sampleWorld()
	world.groups = { [400] = world.groups[400] } -- STATION_GROUP comes from groups
	eq(read.detectKind(100), "industry")
	eq(read.detectKind(200), "depot")
	eq(read.detectKind(300), "warehouse")
	eq(read.detectKind(400), "station_group")
	eq(read.detectKind(500), nil, "an entity of another kind")
	eq(read.detectKind(999), nil, "a vanished entity")
	eq(read.detectKind(nil), nil)
end)

test("read.report: station group -> sources, raw emitters, totals, card and reason", function()
	world = sampleWorld()
	local r = read.report("station_group", 400)
	eq(r.kind, "station_group"); eq(r.entity, 400); eq(r.exists, true)
	eq(#r.sources, 2); eq(r.sources[1], 401); eq(r.sources[2], 402)
	eq(#r.emitters, 1)
	eq(r.emitters[1].entity, 401)
	eq(r.emitters[1].noisePower, 6.2)
	eq(r.emitters[1].pollutionPower, 1.1)
	eq(r.noise, 6); eq(r.pollution, 1); eq(r.count, 1)
	eq(r.card, true); eq(r.reason, "emitter")
end)

test("read.report: the same totals as the card for every kind", function()
	world = sampleWorld()
	for _, c in ipairs({ { "industry", 100 }, { "depot", 200 }, { "warehouse", 300 }, { "station_group", 400 } }) do
		local r = read.report(c[1], c[2])
		local t = read.totals(c[1], c[2])
		eq(r.noise, t.noise, c[1]); eq(r.pollution, t.pollution, c[1]); eq(r.count, t.count, c[1])
	end
	local r = read.report("industry", 100)
	eq(#r.sources, 2); eq(#r.emitters, 1); eq(r.noise, 4); eq(r.pollution, 10)
end)

test("read.report: no emitter / no station / vanished / nil -> no card with the reason", function()
	world = sampleWorld()
	world.emitters[401] = nil
	local r = read.report("station_group", 400)
	eq(r.card, false); eq(r.reason, "no-emitter"); eq(#r.emitters, 0); eq(r.count, 0)
	world.groups[400] = { stations = {} }
	r = read.report("station_group", 400)
	eq(r.card, false); eq(r.reason, "no-emitter"); eq(#r.sources, 0)
	r = read.report("station_group", 999)
	eq(r.exists, false); eq(r.card, false); eq(r.reason, "no-entity")
	r = read.report("warehouse", nil)
	eq(r.card, false); eq(r.reason, "no-entity")
end)

test("read.report: a failing read is reported, not raised", function()
	world = sampleWorld()
	world.throwOnEmitter = "boom"
	local r = read.report("station_group", 400)
	eq(r.card, false); eq(r.reason, "read-failed")
	assert(r.error:find("boom", 1, true), r.error)
	r = read.report("no_such_kind", 400)
	eq(r.reason, "read-failed")
end)

------------------------------------------------------------------------
-- remote probe commands (content/remote_probe_ext.lua)
------------------------------------------------------------------------
local function loadExt()
	local before = {}
	for k in pairs(_G) do before[k] = true end
	local ext = assert(loadfile(root .. "/content/remote_probe_ext.lua"))()
	for k in pairs(_G) do assert(before[k], "the probe file made a global: " .. tostring(k)) end
	return ext
end

local ARRAY = {}
local ctx = { array = function(t) ARRAY[t] = true; return t end }

test("probe ext: api 1, read-only commands only", function()
	local ext = loadExt()
	eq(ext.api, 1)
	local n = 0
	for name, c in pairs(ext.commands) do
		n = n + 1
		eq(c.tag, "reads", name)
		eq(type(c.run), "function", name)
		eq(type(c.description), "string", name)
	end
	eq(n, 2)
	assert(ext.commands.inspect and ext.commands.kinds)
end)

test("probe ext: kinds names each window's extension point and the res file's order", function()
	local w = loadExt().commands.kinds.run({}, ctx)
	for kind, file in pairs({ industry = "ipd.res.lua", depot = "ipd_maintenance.res.lua",
			warehouse = "ipd_warehouse.res.lua", station_group = "ipd_station_group.res.lua" }) do
		local r = loadRes(file)
		eq(w[kind].order, r.data.order, kind)
		eq("react-plugin ::" .. w[kind].extensionPoint, r.type, kind)
	end
end)

test("probe ext: inspect detects the kind and reports the card", function()
	world = sampleWorld()
	local inspect = loadExt().commands.inspect.run
	local r = inspect({ entity = 400 }, ctx)
	eq(r.kind, "station_group"); eq(r.detectedKind, "station_group")
	eq(r.window.extensionPoint, "StationGroupEowExtensionPoint")
	eq(r.card, true); eq(r.reason, "emitter"); eq(r.noise, 6)
	assert(ARRAY[r.sources] and ARRAY[r.emitters], "lists go out as JSON arrays")
	-- an explicit kind wins over the detected one
	r = inspect({ entity = 300, kind = "industry" }, ctx)
	eq(r.kind, "industry"); eq(r.detectedKind, "warehouse")
end)

test("probe ext: inspect of several entities, unknown kinds and bad input", function()
	world = sampleWorld()
	local inspect = loadExt().commands.inspect.run
	local out = inspect({ entities = { 100, 500, 999, "x" } }, ctx)
	assert(ARRAY[out.results])
	eq(#out.results, 4)
	eq(out.results[1].kind, "industry"); eq(out.results[1].card, true)
	eq(out.results[2].reason, "unknown-kind"); eq(out.results[2].card, false)
	eq(out.results[3].reason, "no-entity")
	eq(out.results[4].reason, "bad-entity")
	local r, err = inspect({}, ctx)
	eq(r, nil); assert(err:find("entity", 1, true), err)
	r, err = inspect({ entity = 400, kind = "bus" }, ctx)
	eq(r, nil); assert(err:find("kind", 1, true), err)
	r, err = inspect({ entities = 5 }, ctx)
	eq(r, nil); assert(err:find("list", 1, true), err)
end)

------------------------------------------------------------------------
-- logging: failures only
------------------------------------------------------------------------
-- A fresh load from the first render on: a working industry, depot,
-- warehouse and station, read every step, must log nothing at all.
test("a working industry, depot, warehouse and station log nothing, step after step", function()
	world = {
		entities = { [100] = true, [200] = true, [300] = true, [400] = true, [401] = true },
		sub2con = { [100] = 50, [200] = 60, [300] = 70 },
		con = { [50] = { subconstructions = { 100 } }, [60] = { subconstructions = { 200 } }, [70] = {} },
		groups = { [400] = { stations = { 401 } } },
		emitters = { [100] = { noisePower = 6, pollutionPower = 11 }, [200] = { noisePower = 2, pollutionPower = 3 }, [300] = { noisePower = 20, pollutionPower = 100 }, [401] = { noisePower = 4, pollutionPower = 1 } },
	}
	logs = {}
	registered = {}
	assert(loadfile(root .. "/content/gui/ipd.script.lua"))()
	local fresh = data()
	cards = {}
	fresh.IndustryEmissionsPlugin({ entityId = 100, gameCtx = {}, showCalloutOnRightSide = true })
	stepStateFn(); stepStateFn()
	world.emitters[100].pollutionPower = 12
	stepStateFn()
	fresh.MaintenanceStationEmissionsPlugin({ entityId = 200, gameCtx = {}, showCalloutOnRightSide = true })
	stepStateFn()
	fresh.WarehouseEmissionsPlugin({ entityId = 300, gameCtx = {}, showCalloutOnRightSide = true })
	stepStateFn()
	fresh.StationGroupEmissionsPlugin({ entityId = 400, gameCtx = {}, showCalloutOnRightSide = true })
	stepStateFn()
	eq(#cards, 4)
	eq(#logs, 0, "unexpected log: " .. tostring(logs[1]))
end)

test("a throwing read renders no card and logs each distinct error once", function()
	world = {
		entities = { [100] = true },
		sub2con = { [100] = 50 },
		con = { [50] = { subconstructions = { 100 } } },
		emitters = { [100] = { noisePower = 1, pollutionPower = 4 } },
		throwOnEmitter = "emitter read failed",
	}
	logs = {}
	local node = render(100)
	stepStateFn(); stepStateFn()
	eq(#cards, 0)
	eq(node.p.children[1], nil)
	eq(#logs, 1)
	assert(logs[1]:find("^%[IPD%] emission read failed: .*emitter read failed"), logs[1])
	world.throwOnEmitter = "another failure"
	stepStateFn()
	eq(#logs, 2, "a different error is logged too")
	-- the read recovers: the card comes back, nothing more is logged
	world.throwOnEmitter = nil
	render(100)
	eq(#cards, 1)
	eq(#logs, 2)
end)

test("depot: a throwing read renders no card and logs", function()
	world = {
		entities = { [200] = true },
		sub2con = { [200] = 60 },
		con = { [60] = { subconstructions = { 200 } } },
		emitters = { [200] = { noisePower = 1, pollutionPower = 2 } },
		throwOnEmitter = "depot read failed",
	}
	logs = {}
	renderDepot(200)
	eq(#cards, 0)
	eq(#logs, 1)
	assert(logs[1]:find("depot read failed", 1, true), logs[1])
end)

-- two windows failing at once with different messages must not alternate
-- through one shared key and log every step
test("two failing windows log once each, not every step", function()
	world = {
		entities = { [100] = true, [200] = true },
		sub2con = { [100] = 50, [200] = 60 },
		con = { [50] = { subconstructions = { 100 } }, [60] = { subconstructions = { 200 } } },
		emitters = {},
	}
	local real = api.engine.getComponent
	api.engine.getComponent = function(e, ct)
		if ct == CT.EMISSION_EMITTER then error("bad emitter " .. tostring(e)) end
		return real(e, ct)
	end
	logs = {}
	render(100)
	local industryStep = stepStateFn
	renderDepot(200)
	local depotStep = stepStateFn
	for _ = 1, 3 do industryStep(); depotStep() end
	api.engine.getComponent = real
	eq(#logs, 2, "one line per window")
	assert(logs[1]:find("bad emitter 100", 1, true), logs[1])
	assert(logs[2]:find("bad emitter 200", 1, true), logs[2])
end)

-- the change-time diagnostics of development builds stay out of the
-- release, and os.clock (process CPU time) is never a timer here
test("script: no development diagnostics or os.clock", function()
	for _, name in ipairs({ "ipd.script.lua", "ipd_core.lua", "ipd_read.lua" }) do
		local h = assert(io.open(root .. "/content/gui/" .. name))
		local src = h:read("*a")
		h:close()
		for _, needle in ipairs({ "os.clock", "missionEmissionsScriptFactor", "diagnose", "ecoLevel" }) do
			assert(not src:find(needle, 1, true), needle .. " in " .. name)
		end
	end
end)

------------------------------------------------------------------------
-- release files
------------------------------------------------------------------------
local GITHUB = "https://github.com/hummer98/tpf3-industry-pollution-display"

-- a small JSON decoder (objects, arrays, strings with escapes, numbers,
-- true/false/null): enough for strings.json and _metadata/modinfo.json,
-- whose keys contain spaces and escaped quotes
local function decodeJson(src)
	local pos = 1
	local function ws() pos = src:find("[^ \t\r\n]", pos) or #src + 1 end
	local value
	local function str()
		local out, i = {}, pos + 1
		while true do
			local c = src:sub(i, i)
			assert(c ~= "", "unterminated string")
			if c == '"' then pos = i + 1; return table.concat(out) end
			assert(c:byte() >= 0x20, "control character in string")
			if c == "\\" then
				local e = src:sub(i + 1, i + 1)
				local map = { n = "\n", t = "\t", r = "\r", b = "\b", f = "\f", ['"'] = '"', ["\\"] = "\\", ["/"] = "/" }
				if e == "u" then
					local cp = tonumber(src:sub(i + 2, i + 5), 16)
					assert(cp and cp < 0x80, "only ASCII \\u escapes are expected")
					out[#out + 1] = string.char(cp); i = i + 6
				else
					out[#out + 1] = assert(map[e], "bad escape"); i = i + 2
				end
			else
				out[#out + 1] = c; i = i + 1
			end
		end
	end
	function value()
		ws()
		local c = src:sub(pos, pos)
		if c == "{" then
			local t = {}
			pos = pos + 1; ws()
			if src:sub(pos, pos) == "}" then pos = pos + 1; return t end
			while true do
				ws(); assert(src:sub(pos, pos) == '"', "key expected at " .. pos)
				local k = str(); ws()
				assert(src:sub(pos, pos) == ":", ": expected at " .. pos); pos = pos + 1
				assert(t[k] == nil, "duplicate key " .. k)
				t[k] = value(); ws()
				local d = src:sub(pos, pos); pos = pos + 1
				if d == "}" then return t end
				assert(d == ",", ", or } expected at " .. pos)
			end
		elseif c == "[" then
			local t = {}
			pos = pos + 1; ws()
			if src:sub(pos, pos) == "]" then pos = pos + 1; return t end
			while true do
				t[#t + 1] = value(); ws()
				local d = src:sub(pos, pos); pos = pos + 1
				if d == "]" then return t end
				assert(d == ",", ", or ] expected at " .. pos)
			end
		elseif c == '"' then
			return str()
		end
		for lit, v in pairs({ ["true"] = true, ["false"] = false, ["null"] = false }) do
			if src:sub(pos, pos + #lit - 1) == lit then pos = pos + #lit; return v end
		end
		local num = src:match("^-?%d+%.?%d*[eE]?[-+]?%d*", pos)
		local n = num and tonumber(num)
		assert(n, "bad value at " .. pos)
		pos = pos + #num
		return n
	end
	local v = value(); ws()
	assert(pos > #src, "trailing data at " .. pos)
	return v
end

local function readJson(rel)
	local f = assert(io.open(root .. "/" .. rel))
	local src = f:read("*a")
	f:close()
	return decodeJson(src)
end

local GAME_LANGS = { "en", "ja", "de", "es", "fr", "it", "ko", "nl", "pl", "pt_BR", "ru", "zh_CN", "zh_TW" }

test("decodeJson: escapes, nesting, rejects broken input", function()
	local v = decodeJson('{"a \\"b\\"": ["x", 1, true], "c": {"d": "\\u0041\\n"}}')
	eq(v['a "b"'][1], "x"); eq(v['a "b"'][2], 1); eq(v['a "b"'][3], true)
	eq(v.c.d, "A\n")
	eq((pcall(decodeJson, '{"a": "b"')), false)
	eq((pcall(decodeJson, '{"a": "b",}')), false)
	eq((pcall(decodeJson, '{"a": 1, "a": 2}')), false)
	eq((pcall(decodeJson, '[1-]')), false)
	eq((pcall(decodeJson, '["a\\nb"]')), true) -- an escaped newline is fine
	eq((pcall(decodeJson, '["a' .. "\n" .. 'b"]')), false) -- a raw one is not
end)

test("_metadata/modinfo.json: readable name, summary, author, tag", function()
	local info = readJson("_metadata/modinfo.json")
	local keys = {}
	for k in pairs(info) do keys[#keys + 1] = k end
	table.sort(keys)
	eq(table.concat(keys, ","), "authors,description,name,summary,tags,url")
	-- English only (user, 2026-11-22: no Japanese in mod titles); the
	-- translations stay in strings.json and the description
	eq(info.name, "Noise & Pollution Display")
	assert(not info.name:find("[\128-\255]"), "name must be ASCII / English only")
	eq(info.name, readJson("strings.json").en.mod_name, "name = the English mod_name")
	-- mod.io limits, counted in characters (UTF-8 lead bytes)
	local function chars(str) return select(2, str:gsub("[^\128-\191]", "")) end
	assert(chars(info.name) <= 50, "name too long for mod.io")
	assert(chars(info.summary) <= 250, "summary too long for mod.io")
	assert(chars(info.description) <= 50000, "description too long for mod.io")
	eq(info.authors[1].name, "hummer")
	eq(info.authors[1].role, "CREATOR")
	-- the summary names every kind of window, stations (1.2.0) included
	for _, word in ipairs({ "industries", "warehouses", "stations", "depots", "maintenance", "産業", "貨物倉庫", "駅", "車庫", "メンテナンス用建物" }) do
		assert(info.summary:find(word, 1, true), "summary doesn't name " .. word)
	end
	eq(info.tags[1], "Script Mod")
	eq(info.url, GITHUB)
end)

local function sections(text)
	local paras, from = {}, 1
	while true do
		local at = text:find("\n\n", from, true)
		paras[#paras + 1] = text:sub(from, (at or 0) - 1)
		if not at then break end
		from = at + 2
	end
	local found = {}
	for _, para in ipairs(paras) do
		local head = para:match("^%[([^%]\n]+)%] ")
		assert(head, "paragraph without a language heading: " .. para:sub(1, 30))
		found[#found + 1] = { head = head, text = para }
	end
	return found
end

-- the game's own words (base.mo "Noise", "Pollution", "Depot"), or players
-- won't recognise what the card is about; every section names the depot,
-- the warehouse (base.mo "Warehouse") and the station (base.mo "Station" /
-- "Stations") too, since those windows are the less obvious part of the mod
local OFFICIAL = {
	en = { "English", "noise", "pollution", "depot", "warehouse", "station" },
	ja = { "日本語", "騒音", "公害", "車庫", "貨物倉庫", "駅" },
	de = { "Deutsch", "Lärm", "Verschmutzung", "Depot", "Lager", "Station" },
	es = { "Español", "ruido", "polución", "depósito", "almac", "estaci" },
	fr = { "Français", "bruit", "pollution", "dépôt", "entrepôt", "gare" },
	it = { "Italiano", "rumore", "inquinamento", "deposit", "magazzin", "stazion" },
	ko = { "한국어", "소음", "공해", "차고지", "창고", "정류장" },
	nl = { "Nederlands", "geluidsoverlast", "vervuiling", "depot", "opslagplaats", "station" },
	pl = { "Polski", "hałas", "zanieczyszcz", "baz", "magazyn", "dworc" },
	pt_BR = { "Português (Brasil)", "barulho", "poluição", "pátio", "armaz", "estaç" },
	ru = { "Русский", "шум", "загрязнени", "депо", "склад", "останов" },
	zh_CN = { "简体中文", "噪音", "污染", "车库", "仓库", "车站" },
	zh_TW = { "繁體中文", "噪音", "汙染", "倉庫", "貨物倉庫", "車站" },
}

test("modinfo description: every language, in the game's terms", function()
	local info = readJson("_metadata/modinfo.json")
	local found = sections(info.description)
	eq(#found, #GAME_LANGS, "one section per game language")
	for i, lang in ipairs(GAME_LANGS) do
		local want = OFFICIAL[lang]
		eq(found[i].head, want[1], "section " .. i)
		for j = 2, #want do
			assert(found[i].text:find(want[j], 1, true), lang .. " doesn't name " .. want[j])
		end
		-- zh_TW's depot (倉庫) is part of its warehouse (貨物倉庫), so the
		-- plain find above passes on the warehouse alone; look for the depot
		-- once every warehouse is cut out, so dropping the depot still fails
		local depot, warehouse = want[4], want[5]
		if warehouse:find(depot, 1, true) then
			local rest = {}
			local from = 1
			while true do
				local at, stop = found[i].text:find(warehouse, from, true)
				rest[#rest + 1] = found[i].text:sub(from, (at or 0) - 1)
				if not at then break end
				from = stop + 1
			end
			assert(table.concat(rest, "\0"):find(depot, 1, true), lang .. " doesn't name " .. depot .. " outside " .. warehouse)
		end
	end
	assert(found[1].text:find("License: MIT", 1, true)
		and found[1].text:find(GITHUB, 1, true), "licence and source link")
end)

-- the mod.io web page text is kept in docs/ (the uploader has no field for
-- it); it must say the same as the in-game description
test("docs/modio_description.md matches modinfo.json", function()
	local info = readJson("_metadata/modinfo.json")
	local f = assert(io.open(root .. "/docs/modio_description.md"))
	local md = f:read("*a")
	f:close()
	assert(md:find(info.summary, 1, true), "summary differs")
	for _, s in ipairs(sections(info.description)) do
		local head, title, body = s.text:match("^%[([^%]]+)%] ([^\n]+)\n(.*)$")
		assert(md:find("## " .. head .. ": " .. title .. "\n\n" .. body .. "\n", 1, true), head .. " section differs")
	end
end)

-- strings.json carries the same name and first sentence per language, so
-- the two never tell different stories
test("strings.json: name and description in every game language, matching modinfo", function()
	local langs = readJson("strings.json")
	local info = readJson("_metadata/modinfo.json")
	local found = sections(info.description)
	local known = {}
	for i, lang in ipairs(GAME_LANGS) do
		known[lang] = true
		local t = assert(langs[lang], "missing language " .. lang)
		local keys = {}
		for k in pairs(t) do keys[#keys + 1] = k end
		table.sort(keys)
		eq(table.concat(keys, ","), "mod_desc,mod_name", lang .. " keys")
		local title, body = found[i].text:match("^%[[^%]]+%] ([^\n]+)\n(.*)$")
		eq(t.mod_name, title, lang .. " name")
		eq(body:sub(1, #t.mod_desc), t.mod_desc, lang .. " description")
	end
	for lang in pairs(langs) do assert(known[lang], "unknown language " .. lang) end
	-- renamed in 1.1.0 (the card is no longer for industries only); the
	-- English name in every language, like the mod list title (no
	-- translated names, user 2026-11-22 / 2026-11-30)
	for lang in pairs(langs) do
		eq(langs[lang].mod_name, "Noise & Pollution Display", lang .. " name")
	end
end)

local function readFile(rel)
	local f = assert(io.open(root .. "/" .. rel), "missing " .. rel)
	local src = f:read("*a")
	f:close()
	return src
end

test("LICENSE: MIT, copyright hummer 2026", function()
	local lic = readFile("LICENSE")
	eq(lic:match("^[^\n]+"), "MIT License")
	assert(lic:find("Copyright (c) 2026 hummer", 1, true), "copyright line")
	assert(lic:find("THE SOFTWARE IS PROVIDED \"AS IS\"", 1, true), "full licence text")
end)

test("README: both languages, install folder, clone URL, licence", function()
	local md = readFile("README.md")
	assert(md:find("^# Noise & Pollution Display %(Transport Fever 3%)\n"), "English title first")
	assert(md:find("\n## 日本語\n", 1, true), "Japanese part")
	assert(md:find("\n# Noise & Pollution Display（Transport Fever 3）\n", 1, true), "Japanese title")
	-- the old name once, so people searching for it find the mod
	eq(select(2, md:gsub("Industry Pollution Display", "")), 1, "old name once")
	assert(md:find("git clone " .. GITHUB .. ".git hummer_industry_pollution_display_1", 1, true), "clone command")
	local n = select(2, md:gsub("%[MIT%]%(LICENSE%) © 2026 hummer", ""))
	eq(n, 2, "licence line in each language")
end)

-- each language section shows its own screenshot; GitHub renders a broken
-- image silently, so check the files are there and are 1920x1080 PNGs
test("README: images exist and are 1920x1080 PNGs, cover = English one", function()
	local md = readFile("README.md")
	local seen = {}
	for rel in md:gmatch("!%[[^%]]*%]%(([^)]+)%)") do seen[#seen + 1] = rel end
	eq(#seen, 2, "one image per language")
	eq(seen[1], "docs/images/cover_en.png")
	eq(seen[2], "docs/images/cover_ja.png")
	local function size(rel)
		local png = readFile(rel)
		eq(png:sub(1, 8), "\137PNG\r\n\26\n", rel .. " is a PNG")
		local function u32(i) local a, b, c, d = png:byte(i, i + 3) return ((a * 256 + b) * 256 + c) * 256 + d end
		return u32(17), u32(21)
	end
	for _, rel in ipairs({ seen[1], seen[2], "_metadata/0.png" }) do
		local w, h = size(rel)
		eq(w, 1920, rel .. " width")
		eq(h, 1080, rel .. " height")
	end
	eq(readFile("_metadata/0.png"), readFile("docs/images/cover_en.png"), "cover is the English screenshot")
	assert(readFile("docs/images/cover_ja.png") ~= readFile("docs/images/cover_en.png"), "Japanese screenshot is a different image")
end)

test("README links the mod.io page in both languages", function()
	local md = readFile("README.md")
	local url = "https://mod.io/g/transportfever3/m/industry-pollution-display"
	-- each language section needs its own link; extra links (badges) are fine
	local split = assert(md:find("\n## 日本語", 1, true), "Japanese section")
	assert(md:sub(1, split):find(url, 1, true), "English section link")
	assert(md:sub(split):find(url, 1, true), "Japanese section link")
	assert(not md:find("link follows after", 1, true), "English placeholder left")
	assert(not md:find("リンクを載せます", 1, true), "Japanese placeholder left")
end)

test(".gitignore: build output and Python caches", function()
	local gi = readFile(".gitignore")
	assert(gi:find("\ndist/\n", 1, true) or gi:find("^dist/\n"), "dist/")
	assert(gi:find("__pycache__/", 1, true), "__pycache__/")
end)

-- published text and code name only the mod, its author and the game;
-- the needles are split so this file does not match itself
test("no internal names in the published files", function()
	local needles = { "yama" .. "moto", "A" .. "oM", "aom" .. "-", "Age of " .. "Mobility", "the " .. "user" }
	local p = assert(io.popen('cd "' .. root .. '" && find . -path ./.git -prune -o -path ./dist -prune -o -name __pycache__ -prune -o -type f -print'))
	local checked = 0
	for rel in p:lines() do
		local src = readFile(rel:sub(3))
		for _, needle in ipairs(needles) do
			assert(not src:find(needle, 1, true), needle .. " in " .. rel)
		end
		checked = checked + 1
	end
	p:close()
	assert(checked >= 10, "file list looks wrong: " .. checked)
end)

-- the game resolves "<modId>::/..." by mod.json's modId and loads the mod
-- from "<modId>_<major>", so a rename must change all of them
test("modId, folder name and every require / filePath prefix agree", function()
	local f = assert(io.open(root .. "/mod.json"))
	local modId = f:read("*a"):match('"modId"%s*:%s*"([^"]+)"')
	f:close()
	eq(modId, "hummer_industry_pollution_display")
	local folder = (root == "." and io.popen("pwd"):read("*l") or root):match("([^/]+)/?$")
	if folder:match("_%d+$") then eq((folder:gsub("_%d+$", "")), modId, "folder name") end
	local seen = 0
	for _, name in ipairs({ "gui/ipd.res.lua", "gui/ipd_maintenance.res.lua", "gui/ipd_warehouse.res.lua",
			"gui/ipd_station_group.res.lua", "gui/ipd.script.lua", "gui/ipd_core.lua", "gui/ipd_read.lua",
			"remote_probe_ext.lua" }) do
		local h = assert(io.open(root .. "/content/" .. name))
		local src = h:read("*a")
		h:close()
		for prefix in src:gmatch('"([%w_]+)::/') do
			eq(prefix, modId, name)
			seen = seen + 1
		end
	end
	-- four res files, the script's requires of the core and the reader, the
	-- reader's of the core and the probe file's of the reader
	eq(seen, 8, "prefixed paths found")
end)

print(string.format("\n%d passed, %d failed", passes, failures))
os.exit(failures == 0 and 0 or 1)
