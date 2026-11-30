-- Noise & Pollution Display: read-only commands for the remote probe
-- (hummer_remote_probe), to see what the card of a window reads and shows
-- without opening the window. Only the remote probe requires this file (as
-- hummer_industry_pollution_display::/remote_probe_ext.lua); the game
-- itself never loads it, and loading it makes no globals and reads nothing.
--
--   tf3ctl.py mod hummer_industry_pollution_display inspect '{"entity": 12345}' --read-only
--   tf3ctl.py mod hummer_industry_pollution_display inspect '{"entities": [1, 2], "kind": "station_group"}' --read-only
--
-- The answer is worked out here with the same functions the window plugins
-- use (gui/ipd_read.lua), from the engine's current values: it is what the
-- card computes on its next step, not a copy of a drawn window. Both
-- commands only read the game, so they work in any game at any time. The
-- fields: docs/probe.md.
local read = require "hummer_industry_pollution_display::/gui/ipd_read.lua"

-- the window and extension point of each kind, as in the res files
local WINDOWS = {
	industry = { window = "industry", extensionPoint = "IndustryEowExtensionPoint", order = 15 },
	depot = { window = "depot / maintenance station", extensionPoint = "MaintenanceStationEowExtensionPoint", order = 25 },
	warehouse = { window = "warehouse", extensionPoint = "WarehouseEowExtensionPoint", order = 15 },
	station_group = { window = "station", extensionPoint = "StationGroupEowExtensionPoint", order = 50 },
}

local function inspectOne(entity, kind, ctx)
	if type(entity) ~= "number" then
		return { entity = entity, card = false, reason = "bad-entity" }
	end
	local detected = read.detectKind(entity)
	local useKind = kind or detected
	if not useKind then
		local exists = api.engine.entityExists(entity)
		return { entity = entity, exists = exists, detectedKind = detected, card = false,
			reason = exists and "unknown-kind" or "no-entity" }
	end
	local r = read.report(useKind, entity)
	r.detectedKind = detected
	r.window = WINDOWS[useKind]
	r.sources = ctx.array(r.sources or {})
	r.emitters = ctx.array(r.emitters or {})
	return r
end

return {
	api = 1,
	commands = {
		inspect = {
			tag = "reads",
			description = "what the noise / pollution card reads for an entity (industry, depot, warehouse, station group): "
				.. "the entities looked at, each emitter's raw values, the rounded totals, and whether the card shows and why. "
				.. "Args: entity (or entities, a list), optional kind (industry, depot, warehouse, station_group)",
			run = function(args, ctx)
				local kind = args.kind
				if kind ~= nil and not read.SOURCES[kind] then
					return nil, "kind must be one of industry, depot, warehouse, station_group"
				end
				if args.entities ~= nil then
					if type(args.entities) ~= "table" then
						return nil, "entities must be a list of entity ids"
					end
					local out = {}
					for i, e in ipairs(args.entities) do
						out[i] = inspectOne(e, kind, ctx)
					end
					return { results = ctx.array(out) }
				end
				if args.entity == nil then
					return nil, "give entity (an entity id) or entities (a list of them)"
				end
				return inspectOne(args.entity, kind, ctx)
			end,
		},
		kinds = {
			tag = "reads",
			description = "the window kinds with a card: each one's window, extension point and order",
			run = function()
				return WINDOWS
			end,
		},
	},
}
