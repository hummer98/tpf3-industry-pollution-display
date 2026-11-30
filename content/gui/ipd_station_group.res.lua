-- Plugs the emissions card into the base station window (one window per
-- station group). The base registers no card of its own at this extension
-- point: station_group.tl puts every plugin in one block after the
-- notifications and before the waiting halls, terminals and statistics.
-- Other mods use orders 90 and up (e.g. 90, 100); 50 puts the card first in
-- that block, at the top of the window right under the notifications, as
-- in the warehouse window, and leaves room on both sides.
function data()
	return {
		type = "react-plugin ::StationGroupEowExtensionPoint",
		data = {
			filePath = "hummer_industry_pollution_display::/gui/ipd.script@StationGroupEmissionsPlugin",
			order = 50,
		},
	}
end
