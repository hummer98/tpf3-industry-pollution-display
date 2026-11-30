-- Engine reads behind the card: which entities' EMISSION_EMITTER a window
-- sums, and why a window shows a card or not. The window plugins
-- (ipd.script.lua) and the remote probe commands (remote_probe_ext.lua) both
-- use these, so what the probe reports is what the card computes. The
-- engine is reached through the global `api` at call time (the GUI states of
-- both callers have it; the offline tests stub it).
local core = require "hummer_industry_pollution_display::/gui/ipd_core.lua"

local read = {}

local function component(entity, name)
	return api.engine.getComponent(entity, api.type.ComponentType[name])
end

local function emitterOf(entity)
	return component(entity, "EMISSION_EMITTER")
end

-- The entities whose emitters make up one window's card, per window kind.
-- Each gets an entity that exists.
local sources = {}

-- Industry: every subconstruction of the construction the industry belongs
-- to; the emissions game script rewrites each emitting one from the
-- production state, and the base headquarters window (perk.tl) sums a
-- construction the same way.
function sources.industry(entityId)
	-- -1 (not nil) when there is no construction; the base (industry.tl)
	-- guards it the same way, and getComponent on a bad entity throws.
	local conEntity = api.engine.system.streetConnectorSystem.getConstructionEntityForSubconstruction(entityId)
	local con = conEntity and conEntity >= 0 and component(conEntity, "CONSTRUCTION") or nil
	return con and con.subconstructions or {}
end

-- Depot / maintenance station and warehouse: the entity's own emitter is
-- the one the emissions script drives (maintenance pool usage, stock fill);
-- other emitting parts of the same construction (e.g. a station a mod adds)
-- are not this building's emission.
function sources.own(entityId)
	return { entityId }
end

-- Station group (the station window): the emitters sit on the STATION
-- entities of the group, not on the group, and only on stations whose
-- model defines emissions (modular train / road stations, harbours,
-- airports; street stops and an industry's loading station have none). A
-- group of several stations shows their sum. A station the group still
-- lists but that is gone is skipped: getComponent on it would throw.
function sources.station_group(entityId)
	local group = component(entityId, "STATION_GROUP")
	local out = {}
	for _, station in ipairs(group and group.stations or {}) do
		if api.engine.entityExists(station) then
			out[#out + 1] = station
		end
	end
	return out
end

-- window kind -> how its entities are found
read.SOURCES = {
	industry = sources.industry,
	depot = sources.own,
	warehouse = sources.own,
	station_group = sources.station_group,
}

-- Kind of window an entity opens, from the component that window keys on
-- (view_manager_util.tl): the probe takes any of them. A depot and a
-- maintenance station both carry VEHICLE_DEPOT.
read.KIND_COMPONENTS = {
	{ "station_group", "STATION_GROUP" },
	{ "warehouse", "WAREHOUSE" },
	{ "depot", "VEHICLE_DEPOT" },
	{ "industry", "INDUSTRY" },
}

function read.detectKind(entityId)
	if entityId == nil or not api.engine.entityExists(entityId) then
		return nil
	end
	for _, kc in ipairs(read.KIND_COMPONENTS) do
		if component(entityId, kc[2]) ~= nil then
			return kc[1]
		end
	end
	return nil
end

-- What a window of this kind reads for the entity: whether the entity
-- exists, the entities looked at (sources), the emitters found and the
-- entity each came from. Raises on an engine error; the callers catch it.
function read.collect(kind, entityId)
	local find = assert(read.SOURCES[kind], "unknown kind " .. tostring(kind))
	if entityId == nil or not api.engine.entityExists(entityId) then
		return { exists = false, sources = {}, emitters = {}, entities = {} }
	end
	local list = find(entityId) or {}
	local emitters, entities = core.collectEmitters(list, emitterOf)
	return { exists = true, sources = list, emitters = emitters, entities = entities }
end

-- The card's numbers (core.sumEmissions) for a window of this kind.
function read.totals(kind, entityId)
	return core.sumEmissions(read.collect(kind, entityId).emitters)
end

-- Everything behind one window's card, as plain values: what was read,
-- what the card shows and why. A failed read is reported, not raised.
function read.report(kind, entityId)
	local r = { kind = kind, entity = entityId }
	local ok, err = pcall(function()
		local c = read.collect(kind, entityId)
		r.exists = c.exists
		r.sources = {}
		for i, e in ipairs(c.sources) do r.sources[i] = e end
		r.emitters = {}
		for i, em in ipairs(c.emitters) do
			r.emitters[i] = {
				entity = c.entities[i],
				noisePower = em.noisePower or 0,
				pollutionPower = em.pollutionPower or 0,
			}
		end
		local t = core.sumEmissions(c.emitters)
		r.noise, r.pollution, r.count = t.noise, t.pollution, t.count
		r.card, r.reason = core.cardDecision(c.exists, t)
	end)
	if not ok then
		r.card, r.reason, r.error = false, "read-failed", tostring(err)
	end
	return r
end

return read
