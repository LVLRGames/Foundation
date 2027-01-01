extends RefCounted

## Who runs a shop, café, office or works: a trade with a logo of its own, a name no other business of the city has,
## and letters that suit both the trade and the period. What a trade sells also decides what stands inside.

const Layout = preload("res://addons/foundation/city/city_layout.gd")
const Kit = preload("res://addons/foundation/city/city_kit.gd")
const Letters = preload("res://addons/foundation/city/city_letters.gd")
const Plans = preload("res://addons/foundation/city/city_plans.gd")

const SHOP := "shop"
const CAFE := "cafe"
const CLINIC := "clinic"
const OFFICE := "office"
const WORKS := "works"
## Only where a district has such a venue, see District.VENUES.
const VENUE := "venue"
const KINDS := {
	Layout.SHOP: SHOP, Layout.FLATS_OVER_SHOP: SHOP, Layout.CAFE: CAFE, Layout.CLINIC: CLINIC, Layout.OFFICE: OFFICE, Layout.WAREHOUSE: WORKS,
}
## Lettering by mood. A period with only "" has one set for everybody, and one without any writes with pictures.
const FACES := {
	&"modern": {
		"classic": [&"Cinzel", &"CinzelDecorative", &"OverlockSC", &"GermaniaOne", &"Arbutus"],
		"script": [&"Sail", &"Sarina", &"Knewave"],
		"fun": [&"Chango", &"Chewy", &"TitanOne", &"FredokaOne", &"Coiny", &"Ranchers", &"Slackey", &"Lemon", &"SupermercadoOne"],
		"bold": [&"Montserrat", &"RedHatDisplay", &"PasseroOne", &"SigmarOne", &"Rowdies", &"Graduate", &"ConcertOne"],
		"deco": [&"Limelight", &"Fascinate", &"FascinateInline", &"PollerOne", &"Plaster"],
	},
	&"noir": {
		"classic": [&"SpecialElite", &"Cinzel", &"OverlockSC"],
		"script": [&"Sarina", &"Sail"],
		"fun": [&"Ranchers", &"SupermercadoOne", &"Lemon"],
		"bold": [&"PollerOne", &"Graduate", &"PasseroOne"],
		"deco": [&"Limelight", &"Fascinate", &"FascinateInline", &"Plaster"],
	},
	&"western": {"": [&"Rye", &"Arbutus", &"Peralta", &"Ribeye", &"JollyLodger"]},
	&"medieval": {"": [&"UnifrakturMaguntia", &"PirataOne", &"Fruktur", &"CinzelDecorative", &"IrishGrover", &"JotiOne"]},
	&"wasteland": {"": [&"Butcherman", &"Creepster", &"Knewave", &"SpecialElite", &"Rowdies", &"Piedra"]},
	&"future": {"": [&"Asimovian", &"MonomaniacOne", &"SilkscreenBold", &"Plaster", &"PasseroOne"]},
}
## Trades of each period: [kind, logo, mood, what the main room becomes, names]. "%s" is a family and "%p" a place,
## of which every business gets its own. A name without either is used once in the whole city.
const TRADES := {
	&"modern": [
		[SHOP, "book", "classic", &"bookshop", ["Blue Door Books", "Paper & Ink", "The Last Page", "Fox & Quill", "%s Books", "%p Books", "%s & Daughters Booksellers"]],
		[SHOP, "shirt", "script", &"boutique", ["Threadbare", "The Fitting Room", "Northbound", "%s & Co", "House of %s", "%p Clothing"]],
		[SHOP, "boot", "bold", &"", ["The Shoe Bench", "Sole Mates", "Good Stride", "%s Shoes", "%p Shoe Repair"]],
		[SHOP, "spool", "classic", &"boutique", ["Needle & Thread", "%s Tailors", "%s & Sons Tailors", "%p Alterations"]],
		[SHOP, "gem", "classic", &"jeweller", ["Bright & Fine", "%s Jewellers", "%s & Daughter", "%p Gold"]],
		[SHOP, "clock", "classic", &"jeweller", ["Tick Tock Clocks", "%s Clocks", "%s Watchmakers"]],
		[SHOP, "note", "fun", &"music_shop", ["Sunday Records", "B-Side Records", "Groove Hall", "%s Music", "%p Records"]],
		[SHOP, "dice", "fun", &"toy_shop", ["Little Fox Toys", "Tin Soldier Toys", "Hobby Horse", "%s's Toys", "%p Toys & Games"]],
		[SHOP, "flower", "script", &"florist", ["Green Thumb", "Petal & Stem", "The Bloom Room", "%s Florist", "%p Flowers"]],
		[SHOP, "hammer", "bold", &"tool_shop", ["Nuts & Bolts", "The Tool Shed", "%s Hardware", "%p Hardware & Paint"]],
		[SHOP, "paw", "fun", &"", ["Happy Tails", "Paws & Claws", "%s Pets", "%p Pet Supply"]],
		[SHOP, "camera", "deco", &"jeweller", ["Camera Exchange", "%s Photo", "%p Camera Shop"]],
		[SHOP, "palette", "script", &"", ["Easel & Brush", "%s Art Supply", "%p Art Shop"]],
		[SHOP, "wheel", "bold", &"tool_shop", ["Two Wheels", "Spoke & Chain", "%s Cycles", "%p Bikes"]],
		[SHOP, "scissors", "deco", &"salon", ["The Razor's Edge", "Shear Bliss", "%s's Barbers", "%p Barber Shop", "Salon %s"]],
		[SHOP, "cow", "bold", &"butcher", ["Prime Cuts", "%s & Sons Butchers", "%s Meats", "%p Butcher"]],
		[SHOP, "fish", "bold", &"butcher", ["The Fish Slab", "%s Fishmonger", "%p Seafood"]],
		[SHOP, "carrot", "fun", &"greengrocer", ["Harvest Market", "Ripe", "%s Greengrocer", "%p Fruit & Veg"]],
		[SHOP, "ice_cream", "fun", &"toy_shop", ["Sugar Rush", "Sweet Tooth", "%s's Sweets", "%p Candy"]],
		[SHOP, "drop", "bold", &"launderette", ["Spin Cycle", "Bubbles", "%s Laundry", "%p Launderette"]],
		[SHOP, "key", "classic", &"", ["Lantern Antiques", "Second Hand Rose", "%s Antiques", "%p Curios"]],
		[SHOP, "bulb", "bold", &"", ["Bright Ideas", "%s Lighting", "%p Electric"]],
		[SHOP, "eye", "bold", &"jeweller", ["Clear View", "%s Opticians", "%p Eyewear"]],
		[CAFE, "cup", "script", &"", ["Copper Kettle", "Morning Cup", "The Daily Grind", "Café Lumen", "The Quiet Bean", "Café %s", "%p Coffee", "%s's Coffee House"]],
		[CAFE, "pizza", "fun", &"pizzeria", ["Slice of Life", "Pizzeria %s", "%p Pizza", "%s's Pizza"]],
		[CAFE, "cutlery", "deco", &"", ["Noon Diner", "Two Spoons", "%s's Diner", "%p Grill", "%p Kitchen"]],
		[CAFE, "cake", "script", &"", ["Crumb & Co", "%s's Cakes", "%p Tea Room"]],
		[CAFE, "hen", "fun", &"", ["Cluck Yeah", "%s's Fried Chicken", "%p Chicken"]],
		[CLINIC, "tooth", "bold", &"", ["%s Dental", "%p Dental Practice"]],
		[CLINIC, "eye", "bold", &"", ["%s Eye Clinic", "%p Eye Care"]],
		[CLINIC, "heart", "bold", &"", ["%p Family Clinic", "Dr %s & Partners"]],
		[CLINIC, "paw", "fun", &"", ["%s Vets", "%p Animal Clinic"]],
		[OFFICE, "mountain", "bold", &"", ["Atlas House", "Summit Group", "%s Holdings", "%p Capital"]],
		[OFFICE, "sun", "bold", &"", ["Meridian House", "Solaris Energy", "%s Energy", "%p Power & Light"]],
		[OFFICE, "star", "classic", &"", ["Compass Offices", "Northlight House", "%s & %s", "%p Trust"]],
		[OFFICE, "scales", "classic", &"", ["%s & %s Law", "%s Legal", "%p Law Chambers"]],
		[OFFICE, "house", "bold", &"", ["Keystone Homes", "%s Realty", "%p Estates"]],
		[OFFICE, "leaf", "bold", &"", ["Juniper House", "%s Foods", "%p Water"]],
		[OFFICE, "umbrella", "bold", &"", ["Evergreen Mutual", "%s Insurance", "%p Assurance"]],
		[OFFICE, "plane", "deco", &"", ["Orbit House", "%s Air", "%p Travel"]],
		[OFFICE, "film", "deco", &"", ["Beacon Studios", "%s Pictures", "%p Media"]],
		[OFFICE, "gear", "bold", &"", ["%s Engineering", "%p Systems", "%s Industries"]],
		[WORKS, "gear", "bold", &"", ["%s Ironworks", "%p Machine Works", "%s Tool & Die"]],
		[WORKS, "drop", "bold", &"", ["%p Cold Storage", "%s Pump Works", "%p Dairy"]],
		[WORKS, "wheel", "bold", &"", ["%s Freight", "%p Haulage", "%s & Sons Removals"]],
		[WORKS, "saw", "bold", &"", ["%s Timber", "%p Lumber Yard", "%s Joinery"]],
		[WORKS, "letter", "classic", &"", ["%s Print Works", "%p Paper Mill"]],
		[WORKS, "bottle", "deco", &"", ["%s Bottling", "%p Brewery", "%s Brewing Co"]],
		[WORKS, "car", "bold", &"", ["%s Motors", "%p Auto Body", "%s Tyres"]],
		[WORKS, "anchor", "bold", &"", ["%s Marine", "%p Boat Yard", "%s Shipping"]],
		[VENUE, "dice", "deco", &"casino", ["Lucky Star Casino", "The Golden Dice", "Silver Spade", "%s's Casino", "%p Casino"]],
		[VENUE, "gamepad", "fun", &"arcade", ["Pixel Palace", "Joystick Hall", "Pier Amusements", "%p Arcade", "%s's Amusements"]],
		[VENUE, "mask", "deco", &"theatre", ["The Orpheum", "Grand Theatre", "The Little Theatre", "Opera House", "The %s Theatre", "%p Playhouse"]],
		[VENUE, "film", "deco", &"cinema", ["The Roxy", "Cinema %p", "%s Picture House", "The Majestic", "%p Multiplex"]],
		[VENUE, "mug", "deco", &"saloon", ["The Velvet Room", "Blue Note", "Last Call", "The Anchor", "The Old Mooring", "%s's Bar", "%p Tap", "The %s Arms"]],
		[VENUE, "coin", "classic", &"bank", ["First City Bank", "Merchants Bank", "Trust & Savings", "%s Bank", "Bank of %p"]],
		[VENUE, "barbell", "bold", &"gym", ["Iron Gym", "Pulse Fitness", "The Boxing Club", "%s's Gym", "%p Fitness"]],
		[VENUE, "moon", "classic", &"shrine", ["St Anne's Chapel", "The Old Shrine", "Mission Chapel", "Chapel at %p", "%p Chapel"]],
		[VENUE, "shield", "bold", &"control_room", ["Command Post", "Signals Hall", "%p Control"]],
		[VENUE, "bulb", "bold", &"laboratory", ["Testing House", "%s Laboratories", "%p Research"]],
		[VENUE, "heart", "bold", &"med_bay", ["%p Medical Centre", "%s Memorial Clinic"]],
		[VENUE, "shield", "bold", &"bunk_room", ["Barracks %p"]],
	],
	&"western": [
		[SHOP, "wheat", "", &"", ["%s's General Store", "%p Dry Goods", "%s Feed & Seed"]],
		[SHOP, "horseshoe", "", &"tool_shop", ["%s Saddlery", "%p Harness Shop"]],
		[SHOP, "star", "", &"tool_shop", ["%s Gunsmith", "%p Firearms"]],
		[SHOP, "scissors", "", &"salon", ["%s's Barber & Bath", "%p Barber"]],
		[SHOP, "hat", "", &"boutique", ["%s's Hats", "%p Outfitters"]],
		[SHOP, "scales", "", &"jeweller", ["%p Assay Office", "%s Gold & Silver"]],
		[SHOP, "cross", "", &"tool_shop", ["%s & Sons Undertakers"]],
		[CAFE, "cutlery", "", &"", ["Chuck House", "%s's Eats", "%p Chop House"]],
		[CAFE, "cup", "", &"", ["%s's Coffee & Pie", "%p Dining Room"]],
		[CLINIC, "cross", "", &"", ["Doctor %s", "%s Physician & Surgeon"]],
		[OFFICE, "horseshoe", "", &"", ["%s Stage Line", "%p Cattle Company"]],
		[OFFICE, "letter", "", &"", ["%p Telegraph", "The %p Gazette"]],
		[OFFICE, "mountain", "", &"", ["%p Land Office", "%s Mining Company"]],
		[WORKS, "hammer", "", &"", ["%s Blacksmith", "%p Stamp Mill"]],
		[WORKS, "saw", "", &"", ["%s Sawmill", "%p Lumber"]],
		[WORKS, "wheel", "", &"", ["%s Wagon Works", "%p Freight"]],
		[VENUE, "mug", "", &"saloon", ["Silver Spur", "Long Branch", "Red Garter", "%s's Saloon", "%p Saloon"]],
		[VENUE, "dice", "", &"casino", ["Lucky Nugget", "%s's Card House", "%p Gambling Hall"]],
		[VENUE, "mask", "", &"theatre", ["Bird Cage Theatre", "%p Opera House"]],
		[VENUE, "coin", "", &"bank", ["%p Bank", "%s Bank & Trust"]],
		[VENUE, "cross", "", &"shrine", ["%p Mission"]],
	],
	&"medieval": [
		[SHOP, "boot", "", &"", ["%s Cordwainer", "%p Shoemaker"]],
		[SHOP, "flame", "", &"", ["%s Chandler", "%p Candles"]],
		[SHOP, "spool", "", &"boutique", ["%s Draper", "%p Cloth Hall"]],
		[SHOP, "leaf", "", &"greengrocer", ["%s Spice Merchant", "%p Herbs"]],
		[SHOP, "key", "", &"tool_shop", ["%s Locksmith", "%p Ironmonger"]],
		[SHOP, "gem", "", &"jeweller", ["%s Goldsmith"]],
		[SHOP, "cow", "", &"butcher", ["%s Butcher", "%p Shambles"]],
		[CAFE, "crown", "", &"", ["The Red Lion", "The Three Crowns", "The Boar's Head", "The %s Arms", "%p Inn"]],
		[CAFE, "mug", "", &"", ["The Pilgrim", "The Green Dragon", "%s's Alehouse", "%p Tavern"]],
		[CAFE, "moon", "", &"", ["The Half Moon", "The White Hart", "%p Rest"]],
		[CLINIC, "mortar", "", &"", ["%s Barber Surgeon", "%p Herbalist"]],
		[OFFICE, "shield", "", &"", ["%p Guild Hall", "%s Notary"]],
		[OFFICE, "book", "", &"", ["%p Scriptorium", "%s Scrivener"]],
		[OFFICE, "scales", "", &"", ["%p Weigh House", "%s Merchant"]],
		[WORKS, "hammer", "", &"", ["%s Smith", "%p Forge"]],
		[WORKS, "wheel", "", &"", ["%s Wheelwright", "%p Tannery"]],
		[WORKS, "bottle", "", &"", ["%s Cooper", "%p Brewhouse"]],
		[VENUE, "mug", "", &"saloon", ["The Black Swan", "%s's Tavern", "%p Taproom"]],
		[VENUE, "mask", "", &"theatre", ["The Players' Hall", "%p Players"]],
		[VENUE, "dice", "", &"casino", ["%p Gaming House"]],
		[VENUE, "coin", "", &"bank", ["%s Money Lender"]],
		[VENUE, "cross", "", &"shrine", ["Chapel at %p", "%p Shrine"]],
	],
	&"noir": [
		[SHOP, "key", "classic", &"", ["%s Pawn Broker", "%p Loans"]],
		[SHOP, "flame", "bold", &"", ["%s Cigars & News", "%p Smoke Shop"]],
		[SHOP, "hat", "deco", &"boutique", ["Rialto Hats", "%s Hatters", "%p Hats"]],
		[SHOP, "bottle", "deco", &"", ["%s Liquor", "%p Wine & Spirits"]],
		[SHOP, "star", "bold", &"", ["%p Five & Dime", "%s's Variety"]],
		[SHOP, "spool", "script", &"boutique", ["Ace Tailors", "%s Tailors", "Madame %s"]],
		[SHOP, "camera", "deco", &"jeweller", ["Camera Exchange", "%s Photo"]],
		[SHOP, "scissors", "deco", &"salon", ["%s's Barbers", "%p Barber Shop"]],
		[SHOP, "gem", "classic", &"jeweller", ["%s Jewelers", "%p Gems"]],
		[CAFE, "cup", "deco", &"", ["Nite Owl", "%s's Diner", "%p Lunch Counter"]],
		[CAFE, "cutlery", "script", &"", ["Blue Dahlia", "Chez %s", "%p Grill"]],
		[CLINIC, "cross", "classic", &"", ["Dr %s", "%p Infirmary"]],
		[CLINIC, "tooth", "classic", &"", ["%s Painless Dentist"]],
		[OFFICE, "eye", "classic", &"", ["%s Investigations", "%s & %s Detectives"]],
		[OFFICE, "letter", "classic", &"", ["The Daily %p", "%p Tribune"]],
		[OFFICE, "scales", "classic", &"", ["%s Attorney", "%s & %s Law"]],
		[OFFICE, "ship", "deco", &"", ["%s Shipping Lines", "%p Import Export"]],
		[WORKS, "gear", "bold", &"", ["%s Machine Works", "%p Foundry"]],
		[WORKS, "fish", "bold", &"", ["%s Cannery", "%p Cold Storage"]],
		[WORKS, "bottle", "deco", &"", ["%s Bottling", "%p Brewery"]],
		[VENUE, "wine", "deco", &"saloon", ["Club Onyx", "The Back Room", "Club %s", "%p Lounge"]],
		[VENUE, "dice", "deco", &"casino", ["Lucky Seven", "%s's Card Room", "%p Casino"]],
		[VENUE, "mask", "deco", &"theatre", ["The Rialto", "The %s", "%p Theatre"]],
		[VENUE, "film", "deco", &"cinema", ["The Bijou", "%p Picture House", "The %s Cinema"]],
		[VENUE, "coin", "classic", &"bank", ["%s Savings & Loan", "%p Trust"]],
		[VENUE, "barbell", "bold", &"gym", ["%s's Boxing Gym"]],
		[VENUE, "moon", "classic", &"shrine", ["%p Mission"]],
		[VENUE, "gamepad", "fun", &"arcade", ["%p Penny Arcade"]],
	],
	&"wasteland": [
		[SHOP, "gear", "", &"tool_shop", ["Scrap & Parts", "%s's Scrap", "%p Salvage"]],
		[SHOP, "bolt", "", &"tool_shop", ["%s's Ammo", "%p Guns"]],
		[SHOP, "drop", "", &"", ["Clean Water", "%p Water", "%s's Wells"]],
		[SHOP, "cutlery", "", &"", ["Last Stop", "%s's Tins", "%p Rations"]],
		[SHOP, "shirt", "", &"boutique", ["%s's Rags", "%p Hides"]],
		[CAFE, "mug", "", &"", ["The Rusty Tap", "Roach Bar", "%s's Swill"]],
		[CAFE, "flame", "", &"", ["Stew Pot", "%s's Stew", "%p Grub"]],
		[CLINIC, "saw", "", &"", ["Bone Saw", "Doc %s", "%p Sick Bay"]],
		[OFFICE, "scales", "", &"", ["%p Ration Board", "%s's Trade Council"]],
		[OFFICE, "shield", "", &"", ["%p Wardens", "%s's Crew"]],
		[WORKS, "flame", "", &"", ["%s's Smelter", "%p Fuel Dump"]],
		[WORKS, "car", "", &"", ["%s's Chop Shop", "%p Wrecks"]],
		[WORKS, "bottle", "", &"", ["%s's Still House"]],
		[VENUE, "mug", "", &"saloon", ["Dead Man's Drink", "%s's Bar", "%p Dive"]],
		[VENUE, "dice", "", &"casino", ["Snake Eyes", "%s's Den"]],
		[VENUE, "mask", "", &"theatre", ["The Freak Show", "%p Stage"]],
		[VENUE, "film", "deco", &"cinema", ["Last Picture Show", "%p Pictures"]],
		[VENUE, "coin", "", &"bank", ["%p Cap Vault"]],
		[VENUE, "cross", "", &"shrine", ["Church of %p"]],
		[VENUE, "gamepad", "", &"arcade", ["The Last Arcade", "%s's Machines"]],
	],
	&"future": [
		[SHOP, "gem", "", &"jeweller", ["Nano Goods", "%s Nano", "%p Optics"]],
		[SHOP, "gear", "", &"tool_shop", ["Mech & Mod", "%s Robotics", "%p Mods"]],
		[SHOP, "shirt", "", &"boutique", ["Synth Wear", "%s Synth", "%p Skins"]],
		[SHOP, "eye", "", &"", ["Holo Hut", "%s Holo", "%p Data Den"]],
		[SHOP, "star", "", &"", ["Star Supply", "%s Surplus", "%p Orbital"]],
		[CAFE, "moon", "", &"", ["Zero G", "Orbit Lounge", "%p Noodles"]],
		[CAFE, "cutlery", "", &"", ["Ramen 24", "Protein Bar", "%s's Ramen"]],
		[CLINIC, "heart", "", &"", ["%p Gene Clinic", "%s Med Pod"]],
		[OFFICE, "bolt", "", &"", ["Helix Corp", "%s Dynamics", "%p Fusion"]],
		[OFFICE, "mountain", "", &"", ["Titan Systems", "%s Group", "%p Arcology"]],
		[OFFICE, "star", "", &"", ["Vega Group", "%s Astro", "%p Ion Works"]],
		[WORKS, "gear", "", &"", ["%s Drone Works", "%p Fab Plant"]],
		[WORKS, "bolt", "", &"", ["%p Reactor", "%s Cargo Hub"]],
		[VENUE, "bottle", "", &"saloon", ["Nebula Bar", "%p Neon", "%s's Bar"]],
		[VENUE, "dice", "", &"casino", ["Quantum Dice", "%p Casino"]],
		[VENUE, "gamepad", "", &"arcade", ["Sim City Arcade", "%p Sims"]],
		[VENUE, "film", "", &"cinema", ["Holodrome", "%p Holo Theatre"]],
		[VENUE, "coin", "", &"bank", ["%p Credit", "%s Exchange"]],
		[VENUE, "barbell", "", &"gym", ["%p Grav Gym"]],
		[VENUE, "bulb", "", &"laboratory", ["%s Labs"]],
	],
	&"tribal": [
		[SHOP, "spool", "", &"", ["%p Weavers"]], [SHOP, "gem", "", &"jeweller", ["%p Beads"]], [SHOP, "leaf", "", &"greengrocer", ["%p Spices"]], [SHOP, "drop", "", &"", ["%p Potters"]],
		[CAFE, "cutlery", "", &"", ["%p Long Table"]], [CAFE, "flame", "", &"", ["%p Hearth Hall"]],
		[CLINIC, "leaf", "", &"", ["%p Healer"]], [OFFICE, "eye", "", &"", ["%p Elders", "%p Story House", "%p Song Keepers"]],
		[WORKS, "ship", "", &"", ["%p Boat Builders"]], [WORKS, "wheat", "", &"", ["%p Grain Store"]],
		[VENUE, "mug", "", &"saloon", ["%p Drum House"]], [VENUE, "sun", "", &"shrine", ["%p Spirit House"]], [VENUE, "mask", "", &"theatre", ["%p Dancers"]],
	],
	&"primitive": [
		[SHOP, "gem", "", &"", ["%p Flint"]], [SHOP, "paw", "", &"", ["%p Furs"]], [SHOP, "carrot", "", &"greengrocer", ["%p Berries"]], [SHOP, "fish", "", &"", ["%p Shells"]],
		[CAFE, "flame", "", &"", ["%p Fire"]], [CAFE, "cow", "", &"", ["%p Roast"]],
		[CLINIC, "leaf", "", &"", ["%p Healer"]], [OFFICE, "moon", "", &"", ["%p Star Watchers", "%p Bone Readers", "%p Dreamers"]], [OFFICE, "eye", "", &"", ["%p Elders", "%p Fire Keepers", "%p Path Finders"]],
		[WORKS, "hammer", "", &"", ["%p Knappers"]], [WORKS, "cow", "", &"", ["%p Tanners"]],
		[VENUE, "sun", "", &"shrine", ["%p Painted Cave"]],
	],
}
const FAMILIES: PackedStringArray = [
	"Abbott", "Adler", "Alvarez", "Archer", "Bailey", "Barlow", "Becker", "Bellamy", "Bishop", "Blake", "Bonetti", "Brandt", "Brooks", "Burke", "Carver", "Castell",
	"Chandler", "Clarke", "Cole", "Conti", "Cooper", "Costa", "Crane", "Dalton", "Delgado", "Doyle", "Draper", "Duval", "Ellis", "Farrow", "Ferrara", "Finch", "Fisher",
	"Fletcher", "Foster", "Garcia", "Gibbs", "Grant", "Greene", "Hale", "Harlow", "Hart", "Hayes", "Holt", "Hughes", "Ito", "Jansen", "Kaplan", "Keller", "Kim", "Klein",
	"Lambert", "Lane", "Larsen", "Lopez", "Marlow", "Marsh", "Mason", "Mercer", "Meyer", "Molina", "Moreau", "Moss", "Nash", "Nolan", "Novak", "Okafor", "Olsen", "Ortega",
	"Page", "Park", "Patel", "Pierce", "Porter", "Quinn", "Ramsey", "Reed", "Rossi", "Rowe", "Russo", "Sato", "Sawyer", "Shaw", "Silva", "Stone", "Sutton", "Tanaka",
	"Thorne", "Turner", "Vance", "Vega", "Walsh", "Webb", "Weston", "York", "Zander",
]
const PLACES: PackedStringArray = [
	"Harbour", "Juniper", "Riverside", "Old Town", "Hillside", "Bridge", "Parkside", "Sunset", "North End", "Cedar", "Union", "Garden", "Elm Street", "Lakeside", "Market",
	"Granite", "Silver", "Meadow", "Fulton", "Corner", "Liberty", "Canal", "Maple", "Eastside", "Orchard", "Sterling", "Foxglove", "Hawthorn", "Bayview", "Copper", "Willow",
	"Kingston", "Westgate", "Summit", "Birch", "Lantern", "Windmill", "Stonebridge", "Ashford", "Mill Lane", "Redwood", "Falcon", "Clover", "Southgate", "Pine", "Crescent", "Ivy", "Rosewood",
]
## For people who know nothing but their own valley.
const WILDS: PackedStringArray = [
	"River", "Red Hill", "Two Rocks", "Tall Tree", "Bear", "Raven", "Deep Water", "Wolf", "White Stone", "Sun", "Long Grass", "Eagle", "Thunder", "Salt", "Elk", "Morning",
	"Black Rock", "Cedar", "Fox", "Windy Gap", "Snow", "Otter", "Smoke", "Half Moon",
]
## The look of those who serve the whole city: [logo, mood], and what those with more than one house call each.
const PUBLIC := {
	&"town_hall": ["crown", "classic"], &"court": ["scales", "classic"], &"library": ["book", "classic"], &"college": ["book", "classic"], &"school": ["bell", "bold"],
	&"hospital": ["cross", "bold"], &"clinic": ["cross", "bold"], &"police": ["shield", "bold"], &"fire": ["flame", "bold"], &"post": ["letter", "bold"],
	&"grocery": ["apple", "fun"], &"bakery": ["bread", "script"], &"pharmacy": ["mortar", "bold"], &"bank": ["coin", "classic"], &"fuel": ["pump", "bold"],
	&"mall": ["star", "fun"], &"stadium": ["star", "bold"], &"arena": ["barbell", "deco"], &"cemetery": ["tree", "classic"], &"castle": ["shield", "classic"],
}
const BRANCHES := {
	&"school": ["%p Elementary", "%s Elementary School"], &"clinic": ["%p Health Centre"], &"grocery": ["%p Market", "%s's Supermarket", "%p Foods"],
	&"bakery": ["Golden Crust", "The Rolling Pin", "Flour & Salt", "%s's Bakery", "%p Bakery"], &"pharmacy": ["%s Pharmacy", "%p Pharmacy"],
	&"bank": ["%p Savings Bank", "%s & %s Bank"], &"library": ["%p Library"], &"college": ["%p College"], &"court": ["%p Court House"],
	&"stadium": ["%p Stadium", "%s Field"], &"arena": ["%p Arena"], &"mall": ["%p Plaza", "%p Shopping Centre"],
}
## The largest civic building of a tile is the first of these, and so on down.
const CIVIC := {"City Offices": "crown", "Records Office": "letter", "Tax Office": "coin", "Planning Office": "house", "Archive": "book", "Museum": "star", "Education Office": "bell"}
## Before the name of a place once all of them are taken.
const DISTANT: Array[String] = ["", "Upper ", "New ", "Lower ", "Great ", "Little ", "North ", "South ", "East ", "West ", "Far ", "Old "]
## Before the name of a family once all of them are taken.
const INITIALS := "JWMTHCEA"
## Gas stations are called after the family of pieces they are built of.
const STATIONS := {
	"clover": ["Clover", "leaf"], "depot": ["Depot", "gear"], "rocket": ["Rocket", "plane"], "sunny": ["Sunny", "sun"], "star": ["Star", "star"], "volt": ["Volt", "bolt"],
	"pulse": ["Pulse", "heart"], "dusty": ["Dusty", "car"], "salvage": ["Salvage", "wrench"],
}
const LIGHT: Array[Color] = [Color("fbf7ea"), Color("f9e7b0"), Color("fdd35c"), Color("bfe8e0"), Color("ffd0c0")]
const DARK: Array[Color] = [Color("2f3438"), Color("7a2230"), Color("1f4f6b"), Color("2c5a3c"), Color("5a2f6b")]


## The brand of a business: {"name", "logo", "face", "pick", "room"}. `number` is the place of its tile among the
## `tiles` of the city and `used` holds the names and trades that tile already has. A trade takes premises of `area`
## square metres only if it can fill them and has room there.
static func found(kind: StringName, venue: StringName, area: float, number: int, tiles: int, used: Dictionary, pick: int) -> Dictionary:
	var trades: Array = TRADES.get(Kit.period, [])
	if venue.is_empty():
		trades = trades.filter(func(trade: Array) -> bool: return trade[0] == KINDS.get(kind, ""))
		var fitting := trades.filter(func(trade: Array) -> bool: return Plans.suits(trade[3], area))
		trades = trades if fitting.is_empty() else fitting
	else:
		trades = trades.filter(func(trade: Array) -> bool: return trade[0] == VENUE and trade[3] == venue)
	if trades.is_empty():
		return {}
	# The one there is least of in these streets, and for the first of each any.
	var best: Array = trades[0]
	var least := INF
	for trade: Array in trades:
		var share: float = used.get(trade, 0) + float(posmod(hash([trade[1], trade[3], number]), 1000)) / 1001.0
		if share < least:
			least = share
			best = trade
	used[best] = used.get(best, 0) + 1
	return _brand(best[4], best[1], best[2], number, tiles, used, pick).merged({"room": best[3]})


## Whether there is such a place in this period, see District.VENUES.
static func knows(venue: StringName) -> bool:
	return TRADES.get(Kit.period, []).any(func(trade: Array) -> bool: return trade[0] == VENUE and trade[3] == venue)


## The brand of a public service; `title` is what it is called where there is only one.
static func serving(need: StringName, title: String, number: int, tiles: int, used: Dictionary, pick: int) -> Dictionary:
	var facts: Array = PUBLIC.get(need, ["star", "classic"])
	# Shops there are several of go by the name of their street.
	var names: Array = ["%p " + title] if need in [&"grocery", &"bakery", &"pharmacy"] else [title]
	return _brand(BRANCHES.get(need, names) if Kit.period == Kit.MODERN else names, facts[0], facts[1], number, tiles, used, pick)


static func station(front: StringName, pick: int) -> Dictionary:
	var facts: Array = STATIONS.get(Kit.PIECES[front].get("family", "") if Kit.PIECES.has(front) else "", ["City", "pump"])
	return named("%s %s" % [facts[0], {&"future": "Charge", &"wasteland": "Fuel"}.get(Kit.period, "Gas")], facts[1], "bold", pick)


static func church(number: int, tiles: int, used: Dictionary, pick: int) -> Dictionary:
	return _brand(["St Mary", "St Peter", "Holy Trinity", "All Saints", "Grace Chapel", "St Brigid", "Good Shepherd", "%p Church"], "cross", "classic", number, tiles, used, pick)


static func civic(number: int, tiles: int, used: Dictionary, pick: int) -> Dictionary:
	var office: String = CIVIC.keys()[used.get(CIVIC, 0) % CIVIC.size()]
	used[CIVIC] = used.get(CIVIC, 0) + 1
	return _brand([office, "%p " + office], CIVIC[office], "classic", number, tiles, used, pick)


static func named(title: String, logo: String, mood: String, pick: int) -> Dictionary:
	return {"name": title, "logo": logo, "face": _face(mood, pick), "pick": pick}


static func _brand(names: Array, logo: String, mood: String, number: int, tiles: int, used: Dictionary, pick: int) -> Dictionary:
	var trade := hash(names)
	var open: Array = []
	var title := ""
	for index in names.size():
		var name: String = names[index]
		if name.contains("%"):
			open.append(name)
		elif title.is_empty() and not used.has(name) and (names.size() == 1 or posmod(trade + index * 7, tiles) == number):
			title = name
	if title.is_empty() and not open.is_empty():
		# The businesses of a trade are numbered through the whole city, and every number has a name of its own.
		var turn: int = number + tiles * used.get([trade], 0)
		used[[trade]] = used.get([trade], 0) + 1
		title = open[turn % open.size()]
		turn /= open.size()
		var places := WILDS if Kit.period in [&"tribal", &"primitive"] else PLACES
		var size := FAMILIES.size() if title.contains("%s") else places.size()
		# 41 has no divisor in common with either, so that it takes all of them before it comes back to the first.
		var slot := posmod(trade + turn * 41, size)
		title = title.replace("%p", DISTANT[turn / size % DISTANT.size()] + places[slot % places.size()])
		for other in title.count("%s"):
			var at := title.find("%s")
			var first := "" if turn < size or other > 0 else INITIALS[(turn / size - 1) % INITIALS.length()] + ". "
			title = title.substr(0, at) + first + FAMILIES[(slot + other * 41) % size] + title.substr(at + 2)
	used[title] = true
	return named(title, logo, mood, pick)


static func _face(mood: String, pick: int) -> StringName:
	var faces: Dictionary = FACES.get(Kit.period, {})
	if faces.is_empty():
		return &""
	var some: Array = faces.get(mood, faces.values()[0])
	return some[posmod(pick, some.size())]


## The blank signs of a type a business uses, smallest first: all of one make, which suits the age of its house.
static func makes(brand: Dictionary, type: String, era: StringName) -> Array:
	var fitting: Array = []
	for family: String in Kit.FAMILIES if not brand.is_empty() else {}:
		var list: Array = Kit.FAMILIES[family].get(type, [])
		if not list.is_empty() and String(era) in Kit.PIECES[list[0]].get("ages", [String(era)]):
			fitting.append(list)
	return fitting[posmod(int(brand["pick"]) / 5, fitting.size())] if not fitting.is_empty() else []


## Whether the name goes on a board in letters half as high as the board.
static func fits(brand: Dictionary, size: Vector2) -> bool:
	return StringName(brand["face"]).is_empty() or Letters.width(brand["face"], brand["name"]) * size.y * 0.5 + size.y < size.x


## Writes on all the boards of a piece: who it is, and prices where it has boards for those.
static func label(labels: Array[Dictionary], brand: Dictionary, asset: StringName, frame: Transform3D) -> void:
	var boards: Dictionary = Kit.PIECES[asset].get("boards", {})
	for anchor: String in boards:
		var board: Array = boards[anchor]
		var turn := deg_to_rad(board[2]) if board.size() > 2 else 0.0
		var spot := (frame * Transform3D(Basis(Vector3.UP, turn), Kit.anchor(asset, anchor))).translated_local(Vector3(0.0, 0.0, 0.015))
		var back := Color(Kit.PIECES[asset].get("faces", {}).get(anchor, Kit.PIECES[asset]["color"]))
		if anchor.begins_with("price"):
			var price := "%d.%02d" % [2 + posmod(int(brand["pick"]), 2), posmod(int(brand["pick"]) + 11 * int(anchor.right(1)), 90) + 9]
			labels.append({"text": price, "transform": spot, "height": minf(board[1] * 0.6, board[0] / 4.0), "color": LIGHT[2] if back.get_luminance() < 0.28 else LIGHT[0] if back.get_luminance() < 0.5 else DARK[0], "glow": 1.0})
		elif anchor.begins_with("sign"):
			write(labels, named("Tickets", "star", "bold", brand["pick"]) if Kit.type_of(asset) == "ticket_booth" else brand, spot, Vector2(board[0], board[1]), back, 0.8)


## Writes a brand on a board of `size` metres, whose middle is at `frame` with +Z to the reader. `back` is the colour
## of the board. Narrow boards get only the logo, and so does everybody where nobody can read.
static func write(labels: Array[Dictionary], brand: Dictionary, frame: Transform3D, size: Vector2, back: Color, glow := 0.0) -> void:
	var inks := DARK if back.get_luminance() > 0.5 else LIGHT
	var pick: int = brand["pick"]
	# Colours only read well on what is clearly dark or clearly light.
	var plain := back.get_luminance() > 0.28 and back.get_luminance() < 0.72
	var ink: Color = inks[0 if plain else posmod(pick / 7, inks.size())]
	var mark: Color = inks[0 if plain else posmod(pick / 7 + pick / 31 % 2, inks.size())]
	var logo := {"logo": brand["logo"], "color": mark, "glow": glow}
	if String(brand["name"]).is_valid_int():
		# The number of a counter.
		labels.append({"text": brand["name"], "transform": frame, "height": size.y * 0.7, "color": mark, "glow": 1.0})
		return
	if StringName(brand["face"]).is_empty() or size.x < size.y * 1.5:
		labels.append(logo.merged({"transform": frame, "height": minf(size.x, size.y) * 0.9}))
		return
	var text: String = brand["name"]
	if pick / 3 % 3 == 0 and brand["face"] not in [&"UnifrakturMaguntia", &"Sail", &"Sarina", &"Fruktur"]:
		text = text.to_upper()
	# The logo in front of the name, at both ends of it, or none where there is no room.
	var style := pick / 11 % 4
	var side := size.y * 0.92
	var marks := 0 if style == 3 else (2 if style == 2 else 1)
	while marks > 0 and (size.x - side * marks) / Letters.width(brand["face"], text) < size.y * 0.3:
		marks -= 1
	var room := size.x - side * 1.12 * marks
	var high := minf(size.y * 0.58, room * 0.96 / Letters.width(brand["face"], text))
	var wide := high * Letters.width(brand["face"], text)
	var shift := side * 0.5 if marks == 1 else 0.0
	labels.append({"text": text, "face": brand["face"], "transform": frame.translated_local(Vector3(shift, 0.0, 0.0)), "height": high, "color": ink, "glow": glow})
	for index in marks:
		var x := (-1.0 if index == 0 else 1.0) * (wide * 0.5 + side * 0.56) + shift
		labels.append(logo.merged({"transform": frame.translated_local(Vector3(x, 0.0, 0.0)), "height": side * 0.9}))
