-- Plugs the emissions card into the base warehouse window. The base
-- registers its own cards at the same extension point with orders 20
-- (stocks) and 30 (statistics); 15 puts the card on top, above the stocks,
-- as in the industry window where it also comes before the stocks.
function data()
	return {
		type = "react-plugin ::WarehouseEowExtensionPoint",
		data = {
			filePath = "hummer_industry_pollution_display::/gui/ipd.script@WarehouseEmissionsPlugin",
			order = 15,
		},
	}
end
