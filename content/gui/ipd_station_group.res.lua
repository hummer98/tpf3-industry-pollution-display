-- Plugs the emissions card into the base station window (one window per
-- station group). The base registers no card of its own at this extension
-- point: station_group.tl puts every plugin in one block after the
-- notifications and before the waiting halls, terminals and statistics.
-- Other mods' station cards use e.g. 90 and 100; 50 puts this card before
-- them, at the top of that block right under the notifications (as in the
-- warehouse window) unless a mod with a lower order (some use 15, or none,
-- which counts as 0) is installed, and leaves room on both sides.
function data()
	return {
		type = "react-plugin ::StationGroupEowExtensionPoint",
		data = {
			filePath = "hummer_industry_pollution_display::/gui/ipd.script@StationGroupEmissionsPlugin",
			order = 50,
		},
	}
end
