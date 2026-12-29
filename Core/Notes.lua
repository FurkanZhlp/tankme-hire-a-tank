-- TankMe: what a tank should know before the pull. GPL-3.0-only (see LICENSE).
-- Written for TankMe from the classic dungeons. WoW Forever may have changed a fight: the page says so.
-- Forever's own dungeons have no notes yet.
local _, W = ...
W.NOTES = {
	rfc = {
		{ "Oggleflint", "Cleaves: turn him away from the group." },
		{ "Taragaman the Hungerer", "Fire Nova around him and an uppercut that throws you. Back to a wall, not to the lava." },
	},
	wc = {
		{ "Druids of the Fang", "They put people to sleep and heal. Interrupt, and pull them out of their packs." },
		{ "Verdan the Everliving", "Grasping Vines knock everyone near him down. Casters stay far." },
		{ "Mutanus the Devourer", "Fear and sleep. Clear the water around the camp before you wake Naralex." },
	},
	vc = {
		{ "After each boss", "A patrol walks in from behind. Wait for it before the next pull." },
		{ "Sneed's Shredder", "Sneed jumps out when it breaks, and he disarms." },
		{ "Mr. Smite", "Stuns everyone at two thirds and one third health, then changes weapon and hits harder." },
		{ "Edwin VanCleef", "Calls two guards near half health. Pick them up at once." },
	},
	sfk = {
		{ "Baron Silverlaine", "Veil of Shadow cuts the healing you get. Save your cooldowns for it." },
		{ "Commander Springvale", "Shields and heals himself, and stuns. Interrupt the heal." },
		{ "Fenrus the Devourer", "Voidwalkers come when he dies. Stay ready." },
		{ "Archmage Arugal", "Jumps between the ledges and turns people into worgen. Hold him, don't chase him." },
	},
	bfd = {
		{ "Ghamoo-ra", "Very high armour and a trample: a long fight. Casters do the work." },
		{ "Twilight Lord Kelris", "Sleep and Mind Blast. Interrupt." },
		{ "The four fires", "Every fire brings a wave. Light them one at a time." },
		{ "Aku'mai", "Poison clouds, and a rage at low health. Move out of the cloud." },
	},
	stocks = {
		{ "Prisoners", "They run at low health and the cells are close. Slow them, fight in the corridor." },
		{ "Dextren Ward", "Fears you. Clear the cells around first." },
		{ "Bazil Thredd", "A smoke bomb stuns everyone near." },
	},
	gnomer = {
		{ "Alarm bots", "Kill the alarm bot first, or it calls the room." },
		{ "Viscous Fallout", "Poison hits everyone near. Ranged stay away." },
		{ "Crowd Pummeler 9-60", "Knocks you back. Back to a wall, away from the edge." },
		{ "Mekgineer Thermaplugg", "Walking bombs drop from the pillars. Someone presses the buttons to stop them." },
	},
	rfk = {
		{ "Death Speaker Jargba", "Mind control. Interrupt, and don't kill your friend." },
		{ "Overlord Ramtusk", "Comes with two guards. Mark one, hold all three." },
		{ "Charlga Razorflank", "Chain Bolt and heals. Interrupt." },
	},
	smgy = {
		{ "Bloodmage Thalnos", "Flame Spike on the ground and Shadow Bolts. Move out of the fire." },
	},
	smlib = {
		{ "Houndmaster Loksey", "Comes with his hounds and a Bloodlust. Hold the dogs first." },
		{ "Arcanist Doan", "Shields himself near half health, then blows up. Everyone runs out." },
	},
	smarm = {
		{ "Herod", "When he whirls, everyone steps out, you too. Turn him away: he cleaves." },
		{ "After Herod", "A wave of trainees storms in. Gather them and go area damage." },
	},
	smcath = {
		{ "The chapel", "Pulling the boss brings everyone still in the hall. Clear it first." },
		{ "Commander Mograine", "Stuns with his hammer. When he falls, Whitemane comes." },
		{ "Inquisitor Whitemane", "Puts all to sleep and raises Mograine. Interrupt her heals and kill her first." },
	},
	rfd = {
		{ "The gong", "Three rings, three waves of spiders, then Tuten'kash. Drink in between." },
		{ "Mordresh Fire Eye", "Fire Nova around him. Clear his skeletons first." },
		{ "Glutton", "A disease cloud, and he rages at low health." },
		{ "Amnennar the Coldbringer", "Frost Nova and frost spectres. Pick up what he calls." },
	},
	ulda = {
		{ "Ironaya", "Knocks you away and stuns with a stomp. Back to a wall." },
		{ "Ancient Stone Keeper", "Sand Storms walk through the room. Move out of them." },
		{ "Archaedas", "Wakes stone guards again and again, bigger ones later. Pick them up, damage stays on him." },
	},
	zf = {
		{ "Antu'sul", "Calls basilisks and sets a healing ward. The ward dies first." },
		{ "Witch Doctor Zum'rah", "Graves around him open as you walk. Stay off them." },
		{ "The stairs", "Waves run up at you. Hold them at the top, drink in every gap." },
		{ "Shadowpriest Sezz'ziz", "Fears and heals. Interrupt." },
		{ "Gahz'rilla", "Freezes you and slams you into the air. Back to a wall." },
	},
	mara = {
		{ "Noxxion", "Splits into adds and comes back. Gather them." },
		{ "Razorlash", "Cleaves. Turn it away from the group." },
		{ "Landslide", "Knocks you away and calls elementals near half health." },
		{ "Princess Theradras", "Dust Field: melee step out. Her gaze scares, her boulders hurt. Back to a wall." },
	},
	st = {
		{ "Atal'alarion", "His sweep throws everyone near him." },
		{ "Jammal'an the Prophet", "Takes over a player with his hex. Kill the healing totem." },
		{ "Dreamscythe and Weaver", "Dragons: breath in front, tail behind. Turn them away, stand at the side." },
		{ "Shade of Eranikus", "Sleep, stomp and breath. The other dragons of the room must be dead first." },
	},
	brd = {
		{ "Ring of Law", "Waves first, then a boss at random. Stay in the middle until you see who." },
		{ "General Angerforge", "Calls help at low health. Save your damage for the end." },
		{ "Golem Lord Argelmach", "Two golems and Chain Lightning. Hold both golems." },
		{ "The Seven", "They come one after the other with little time between. Full mana before you start." },
		{ "The Lyceum", "The fire keepers never stop coming. Push for the torches, don't clear." },
		{ "Magmus", "The statues at the walls breathe fire. Fight in the middle of the way." },
		{ "Emperor Thaurissan", "Stuns with a hand from the ground. The princess heals him: interrupt her." },
	},
	lbrs = {
		{ "Shadow Hunter Vosh'gajin", "Hexes: when you are a frog, she runs to someone else. A second person must be ready." },
		{ "Mother Smolderweb", "Holds everyone near her in place. Healer stays far." },
		{ "Halycon", "When she dies, Gizrul comes." },
		{ "Overlord Wyrmthalak", "Two guards join at half health. Pick them up." },
	},
	ubrs = {
		{ "The Rookery", "Don't touch the eggs." },
		{ "Rend and Gyth", "Waves of dragonkin, then Rend on his dragon. Hold each wave by the gate." },
		{ "The Beast", "Charges, fears and breathes fire. Back to a wall." },
		{ "General Drakkisath", "Sets whoever holds him on fire and out of control. A second tank must be next in line, two more for the guards." },
	},
	dme = {
		{ "Zevrim Thornhoof", "Lifts a player to the altar and hurts them. Healer watches for it." },
		{ "Hydrospawn", "Splits off smaller ones. Pick them up." },
		{ "Alzzin the Wildshaper", "Changes shape, each hits another way, and calls imps near the end." },
	},
	dmw = {
		{ "Tendris Warpwood", "Protectors around him join in. Clear the way first." },
		{ "Illyanna Ravenoak", "Her bear Ferra charges. Hold both." },
		{ "Immol'thar", "Eyes keep coming and a portal takes someone off to him. Damage on him." },
		{ "Prince Tortheldrin", "Whirls and knocks back. Melee step out." },
	},
	dmn = {
		{ "Tribute", "Every guard still alive at the end is better loot. Agree on it before the first pull." },
		{ "Captain Kromcrush", "Calls two helpers and strikes back when hit from the front." },
		{ "King Gordok", "Mortal Strike, stomp and charge. Cho'Rush behind him heals or casts: deal with him first." },
	},
	scholo = {
		{ "Jandice Barov", "Makes copies of herself. Look for the real one before you spend damage." },
		{ "Rattlegore", "Hits hard, stomps and knocks away. Back to a wall." },
		{ "Ras Frostwhisper", "Fears, freezes and hits everyone with frost." },
		{ "Lady Illucia Barov", "Fear and silence." },
		{ "Darkmaster Gandling", "Sends a player into a side room full of skeletons. Everyone must survive alone for a moment." },
	},
	stratl = {
		{ "The Unforgiven", "Frost and adds. Gather them." },
		{ "Hearthsinger Forresten", "Puts people to sleep." },
		{ "Cannon Master Willey", "Riflemen keep coming. Someone fires the cannons at them." },
		{ "Balnazzar", "Comes out of Dathrohan: sleep, fear and mind control. Skeletons rise when he dies." },
	},
	stratu = {
		{ "Baroness Anastari", "Takes over a player. Hit the player until she leaves." },
		{ "Maleki the Pallid", "Ice Tomb and Drain. Interrupt." },
		{ "Magistrate Barthilas", "Grows stronger the longer it takes. Damage first, talk later." },
		{ "Ramstein the Gorger", "Stuns and tramples. Skeletons and then guards follow him: drink at once." },
		{ "Baron Rivendare", "An aura hurts everyone near. He raises skeletons and blows them up: kill them quickly." },
	},
}
function W.NotesFor(id) return W.NOTES[id] end
