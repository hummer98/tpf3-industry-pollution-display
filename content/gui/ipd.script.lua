-- Industry, warehouse, maintenance-building and station window plugins: a
-- "Current Noise / Current Pollution" card.
--
-- The industry window collects its content through the base
-- IndustryEowExtensionPoint (gui/entity_window/industry/industry.tl),
-- warehouses through WarehouseEowExtensionPoint
-- (gui/entity_window/warehouse/warehouse.tl), depots / maintenance
-- stations through MaintenanceStationEowExtensionPoint
-- (gui/entity_window/maintenance_station/maintenance_station.tl) and
-- stations through StationGroupEowExtensionPoint
-- (gui/entity_window/station_group/station_group.tl), so these are regular
-- react-plugins (ipd.res.lua, ipd_warehouse.res.lua,
-- ipd_maintenance.res.lua, ipd_station_group.res.lua) and nothing in the
-- base is overridden.
--
-- The numbers are the EMISSION_EMITTER powers the emissions game script
-- (game_mechanics/emission/emissions.script.tl) writes. Which entities'
-- emitters a window sums is in ipd_read.lua, shared with the remote probe
-- commands (remote_probe_ext.lua): an industry sums every emitting
-- subconstruction of its construction, a depot and a warehouse show their
-- own entity's emitter, and a station group sums the emitters of the
-- stations it holds.
local react = ug_require "::/gui/main/react.lua"
local builtin = ug_require "::/gui/main/builtin.lua"
local engine_react_util = ug_require "::/gui/main/engine_react_util.tl"
local content_card = ug_require "::/gui/main/content_card.tl"
local entity_window_util = ug_require "::/gui/entity_window/entity_window_util.tl"
local industry_eow = ug_require "::/gui/entity_window/industry/industry_eow.script.tl"
local maintenance_station_eow = ug_require "::/gui/entity_window/maintenance_station/maintenance_station_eow.script.tl"
local warehouse_eow = ug_require "::/gui/entity_window/warehouse/warehouse_eow.script.tl"
local station_group_eow = ug_require "::/gui/entity_window/station_group/station_group_eow.script.tl"
local core = require "hummer_industry_pollution_display::/gui/ipd_core.lua"
local read = require "hummer_industry_pollution_display::/gui/ipd_read.lua"

local function log(msg)
	debugPrint("[IPD] " .. msg)
end

-- Failures only: readEmissions runs every step, so a broken read (an engine
-- API change, a modded construction the engine rejects) would otherwise
-- repeat the same line each frame; one line per window and distinct error is
-- enough to report it, and a working game logs nothing. The key is per
-- window: with one shared key, two windows failing with different messages
-- (e.g. each naming its entity) would alternate and log every step.
local logOnChange = core.makeChangeLogger(log)

-- A failed read shows no card: the error is not passed on into the base
-- window's step state, whose other cards (production, stocks) do not
-- depend on this one.
local function guardedRead(kind, readEmissions, entityId)
	local ok, result = pcall(readEmissions, entityId)
	if ok then
		return result
	end
	logOnChange(kind .. " " .. tostring(entityId), "emission read failed: " .. tostring(result))
	return core.sumEmissions({})
end

-- The card's totals for one window kind (ipd_read.lua). Called from a step
-- state, so it runs where engine reads are allowed.
local function reader(kind)
	return function(entityId)
		return read.totals(kind, entityId)
	end
end

-- All four windows hand their plugins the same fields (entityId, gameCtx,
-- showCalloutOnRightSide), so one recipe body serves every extension point.
local function makeEmissionsRecipe(kind, readEmissions)
	return function(a, b)
		local params = core.unwrapParams(a, b)

		-- Hooks are unconditional so their order is identical on every render.
		local emissionsState = engine_react_util.useStepState(function()
			return guardedRead(kind, readEmissions, params.entityId)
		end)
		local emissions = emissionsState:old()

		-- No emitter at all: no card (core.cardDecision says why).
		local card = nil
		if core.cardDecision(true, emissions) then
			card = content_card.ContentCard{
				initialCalloutTextPermanent = "",
				recipeAndParamPermanent = content_card.makeRecipeAndParam(
					entity_window_util.NoiseAndPollution,
					{
						noise = emissions.noise,
						pollution = emissions.pollution,
					}
				),
				gameCtx = params.gameCtx,
				showOnRightSide = params.showCalloutOnRightSide,
			}
		end

		return builtin.BoxLayout{
			meta = { class = "box-plugin-vertical-space" },
			orientation = builtin.type.Orientation.Vertical,
			children = { card },
		}
	end
end

local IndustryEmissionsPlugin = react.RegisterPluginRecipe(industry_eow.IndustryEowExtensionPoint, "IndustryEmissionsPlugin", makeEmissionsRecipe("industry", reader("industry")))
if not IndustryEmissionsPlugin then
	log("plugin recipe not registered")
end

local MaintenanceStationEmissionsPlugin = react.RegisterPluginRecipe(maintenance_station_eow.MaintenanceStationEowExtensionPoint, "MaintenanceStationEmissionsPlugin", makeEmissionsRecipe("depot", reader("depot")))
if not MaintenanceStationEmissionsPlugin then
	log("maintenance station plugin recipe not registered")
end

local WarehouseEmissionsPlugin = react.RegisterPluginRecipe(warehouse_eow.WarehouseEowExtensionPoint, "WarehouseEmissionsPlugin", makeEmissionsRecipe("warehouse", reader("warehouse")))
if not WarehouseEmissionsPlugin then
	log("warehouse plugin recipe not registered")
end

local StationGroupEmissionsPlugin = react.RegisterPluginRecipe(station_group_eow.StationGroupEowExtensionPoint, "StationGroupEmissionsPlugin", makeEmissionsRecipe("station group", reader("station_group")))
if not StationGroupEmissionsPlugin then
	log("station group plugin recipe not registered")
end

-- Entry point of a .script.lua resource: the engine (loaderHelper:useFn)
-- ignores the chunk return value and calls the global data() instead. A
-- trailing `return {...}` aborts the GUI bootstrap with
-- "function data() not defined".
function data()
	return {
		IndustryEmissionsPlugin = IndustryEmissionsPlugin,
		MaintenanceStationEmissionsPlugin = MaintenanceStationEmissionsPlugin,
		WarehouseEmissionsPlugin = WarehouseEmissionsPlugin,
		StationGroupEmissionsPlugin = StationGroupEmissionsPlugin,
	}
end
