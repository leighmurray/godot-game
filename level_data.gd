extends RefCounted
## All course data. Positions are centres; a course runs towards -Z. "par" is the time for the third star.
## A box is [position, size] or [position, size, rotation in degrees].

const PER_WORLD := 4

const WORLDS := [
	{"name": "Neon City", "horizon": Vector3(0.75, 0.06, 0.55), "haze": Vector3(0.05, 0.25, 0.75), "grid": Vector3(0.55, 0.08, 0.95)},
	{"name": "Cyber Reef", "horizon": Vector3(0.02, 0.50, 0.62), "haze": Vector3(0.10, 0.15, 0.80), "grid": Vector3(0.05, 0.55, 0.75)},
	{"name": "Solar Core", "horizon": Vector3(0.95, 0.27, 0.04), "haze": Vector3(0.60, 0.05, 0.30), "grid": Vector3(0.90, 0.20, 0.10)},
]

const COURSES := [
	{
		"name": "First Roll", "time": 60.0, "par": 10.0, "start": Vector3(0, 1, 1),
		"line": Color("1fd8ff"), "rim": Color("ff2d95"),
		"boxes": [
			[Vector3(0, -0.5, -2), Vector3(8, 1, 10)],
			[Vector3(0, -0.5, -17), Vector3(5, 1, 20)],
			[Vector3(0, -0.5, -32), Vector3(9, 1, 10)],
		],
		"movers": [],
		"crystals": [Vector3(0, 0.9, -8), Vector3(0, 0.9, -12), Vector3(0, 0.9, -16), Vector3(0, 0.9, -20), Vector3(0, 0.9, -24)],
		"goal": Vector3(0, 0, -34),
	},
	{
		"name": "Switchback", "time": 75.0, "par": 18.0, "start": Vector3(0, 1, 0),
		"line": Color("ff7a1f"), "rim": Color("ffe14a"),
		"boxes": [
			[Vector3(0, -0.5, -6), Vector3(6, 1, 16)],
			[Vector3(7, -0.5, -12), Vector3(14, 1, 4)],
			[Vector3(12, -0.5, -22), Vector3(4, 1, 16)],
			[Vector3(6, -0.5, -29), Vector3(10, 1, 2)],
			[Vector3(0, -0.5, -34), Vector3(6, 1, 10)],
		],
		"movers": [],
		"crystals": [Vector3(7, 0.9, -12), Vector3(12, 0.9, -18), Vector3(12, 0.9, -24), Vector3(8, 0.9, -29), Vector3(4, 0.9, -29), Vector3(0, 0.9, -33)],
		"goal": Vector3(0, 0, -37),
	},
	{
		"name": "Updraft", "time": 90.0, "par": 18.0, "start": Vector3(0, 1, 0),
		"line": Color("a04dff"), "rim": Color("3dff9e"),
		"boxes": [
			[Vector3(0, -0.5, -3), Vector3(6, 1, 10)],
			[Vector3(0, 0.81, -12.96), Vector3(5, 1, 10), Vector3(15, 0, 0)],
			[Vector3(0, 2.09, -21.5), Vector3(6, 1, 8)],
			[Vector3(0, 2.09, -44), Vector3(8, 1, 9)],
		],
		"movers": [
			{"a": Vector3(0, 2.09, -27.6), "b": Vector3(0, 2.09, -37.4), "size": Vector3(4, 1, 4), "period": 7.0},
		],
		"crystals": [Vector3(0, 2.2, -12.8), Vector3(-2, 3.5, -21), Vector3(2, 3.5, -21), Vector3(0, 3.5, -42)],
		"goal": Vector3(0, 2.59, -46),
	},
	{
		"name": "Pinball", "time": 75.0, "par": 15.0, "start": Vector3(0, 1, 0),
		"line": Color("ff3d8b"), "rim": Color("2fd9ff"),
		"boxes": [
			[Vector3(0, -0.5, -1), Vector3(6, 1, 8)],
			[Vector3(0, -0.5, -17), Vector3(10, 1, 24)],
			[Vector3(0, -0.5, -34), Vector3(6, 1, 10)],
		],
		"movers": [],
		"bumpers": [Vector3(-2.5, 0, -9), Vector3(2.5, 0, -9), Vector3(0, 0, -13), Vector3(-3, 0, -17), Vector3(3, 0, -17), Vector3(0, 0, -21), Vector3(-2.5, 0, -25), Vector3(2.5, 0, -25)],
		"crystals": [Vector3(0, 0.9, -9), Vector3(-2.4, 0.9, -13), Vector3(2.4, 0.9, -13), Vector3(0, 0.9, -17), Vector3(-2.4, 0.9, -21), Vector3(2.4, 0.9, -21), Vector3(0, 0.9, -25)],
		"goal": Vector3(0, 0, -37),
	},
	{
		"name": "Turnstile", "time": 90.0, "par": 20.0, "start": Vector3(0, 1, 0),
		"line": Color("2f8dff"), "rim": Color("ffb020"),
		"boxes": [
			[Vector3(0, -0.5, -1), Vector3(6, 1, 8)],
			[Vector3(0, -0.5, -11), Vector3(10, 1, 12)],
			[Vector3(0, -0.5, -20), Vector3(3, 1, 6)],
			[Vector3(0, -0.5, -29), Vector3(10, 1, 12)],
			[Vector3(0, -0.5, -39), Vector3(6, 1, 8)],
		],
		"movers": [],
		"spinners": [
			{"at": Vector3(0, 0.5, -11), "length": 8.0, "speed": 0.8},
			{"at": Vector3(0, 0.5, -29), "length": 8.0, "speed": -1.0},
		],
		"crystals": [Vector3(-3.2, 0.9, -11), Vector3(3.2, 0.9, -11), Vector3(0, 0.9, -20), Vector3(-3.2, 0.9, -29), Vector3(3.2, 0.9, -29)],
		"goal": Vector3(0, 0, -41),
	},
	{
		"name": "Tightrope", "time": 120.0, "par": 32.0, "start": Vector3(0, 1, 0),
		"line": Color("19c98f"), "rim": Color("ff4fd8"),
		"boxes": [
			[Vector3(0, -0.5, -1), Vector3(6, 1, 8)],
			[Vector3(0, -0.5, -11), Vector3(1.5, 1, 12)],
			[Vector3(0, -0.5, -19.5), Vector3(5, 1, 5)],
			[Vector3(7.5, -0.5, -19.5), Vector3(10, 1, 1.5)],
			[Vector3(14.5, -0.5, -19.5), Vector3(4, 1, 5)],
			[Vector3(14.5, -0.5, -38.5), Vector3(5, 1, 5)],
			[Vector3(14.5, -0.5, -46), Vector3(1.5, 1, 10)],
			[Vector3(14.5, -0.5, -54), Vector3(6, 1, 6)],
		],
		"movers": [
			{"a": Vector3(14.5, -0.5, -24.1), "b": Vector3(14.5, -0.5, -33.9), "size": Vector3(4, 1, 4), "period": 7.0},
		],
		"crystals": [Vector3(0, 0.9, -9), Vector3(0, 0.9, -13), Vector3(5, 0.9, -19.5), Vector3(9, 0.9, -19.5), Vector3(14.5, 0.9, -38.5), Vector3(14.5, 0.9, -44), Vector3(14.5, 0.9, -48)],
		"goal": Vector3(14.5, 0, -55),
	},
	{
		"name": "Launch Pad", "time": 60.0, "par": 12.0, "start": Vector3(0, 1, 1),
		"line": Color("ff8a2f"), "rim": Color("3df0ff"),
		"boxes": [
			[Vector3(0, -0.5, -4), Vector3(6, 1, 14)],
			[Vector3(0, -0.5, -22), Vector3(6, 1, 10)],
			[Vector3(0, 1.5, -38), Vector3(6, 1, 12)],
		],
		"jumps": [
			{"at": Vector3(0, 0, -9.5), "velocity": Vector3(0, 14, -11)},
			{"at": Vector3(0, 0, -25.5), "velocity": Vector3(0, 16, -11)},
		],
		"crystals": [Vector3(0, 0.9, -5), Vector3(0, 3.6, -13.5), Vector3(-2, 0.9, -22), Vector3(2, 0.9, -22), Vector3(0, 4.6, -29.5), Vector3(0, 2.9, -38)],
		"goal": Vector3(0, 2, -42),
	},
	{
		"name": "Crumble", "time": 60.0, "par": 14.0, "start": Vector3(0, 1, 0),
		"line": Color("ff3b3b"), "rim": Color("ffd23d"),
		"boxes": [
			[Vector3(0, -0.5, -1), Vector3(6, 1, 8)],
			[Vector3(5, -0.5, -24), Vector3(6, 1, 8)],
		],
		"crumbles": [Vector3(0, -0.5, -6.25), Vector3(0, -0.5, -8.75), Vector3(0, -0.5, -11.25), Vector3(2.5, -0.5, -11.25), Vector3(5, -0.5, -11.25), Vector3(5, -0.5, -13.75), Vector3(5, -0.5, -16.25), Vector3(5, -0.5, -18.75)],
		"crystals": [Vector3(0, 0.9, -8.75), Vector3(2.5, 0.9, -11.25), Vector3(5, 0.9, -15), Vector3(3, 0.9, -23), Vector3(7, 0.9, -23)],
		"goal": Vector3(5, 0, -26),
	},
	{
		"name": "Speedway", "time": 45.0, "par": 9.0, "start": Vector3(0, 1, 1),
		"line": Color("35e0ff"), "rim": Color("ff5b2e"),
		"boxes": [
			[Vector3(0, -0.5, -6), Vector3(5, 1, 18)],
			[Vector3(0, -1.5, -30), Vector3(6, 1, 22)],
			[Vector3(0, -1.5, -62), Vector3(10, 1, 24)],
		],
		"boosts": [
			{"at": Vector3(0, 0, -8), "velocity": Vector3(0, 0, -22)},
			{"at": Vector3(0, -1, -27), "velocity": Vector3(0, 0, -22)},
		],
		"jumps": [{"at": Vector3(0, -1, -38), "velocity": Vector3(0, 15, -16)}],
		"crystals": [Vector3(0, 0.9, -5), Vector3(0, 0.9, -13), Vector3(0, -0.1, -30), Vector3(0, -0.1, -34), Vector3(0, 2.7, -45), Vector3(0, -0.1, -60)],
		"goal": Vector3(0, -1, -70),
	},
	{
		"name": "Crossfire", "time": 90.0, "par": 22.0, "start": Vector3(0, 1, 0),
		"line": Color("c04dff"), "rim": Color("a6ff3d"),
		"boxes": [
			[Vector3(0, -0.5, -1), Vector3(6, 1, 8)],
			[Vector3(0, -0.5, -11.2), Vector3(4, 1, 4)],
			[Vector3(0, -0.5, -22.4), Vector3(8, 1, 10)],
		],
		"movers": [
			{"a": Vector3(-3, -0.5, -7.1), "b": Vector3(3, -0.5, -7.1), "size": Vector3(4, 1, 4), "period": 6.0},
			{"a": Vector3(3, -0.5, -15.3), "b": Vector3(-3, -0.5, -15.3), "size": Vector3(4, 1, 4), "period": 5.0},
		],
		"bumpers": [Vector3(-2, 0, -21), Vector3(2, 0, -21)],
		"crystals": [Vector3(-3, 0.9, -7.1), Vector3(3, 0.9, -7.1), Vector3(0, 0.9, -11.2), Vector3(-3, 0.9, -15.3), Vector3(3, 0.9, -15.3), Vector3(0, 0.9, -21)],
		"goal": Vector3(0, 0, -25),
	},
	{
		"name": "Spiral Climb", "time": 90.0, "par": 24.0, "start": Vector3(0, 1, 0),
		"line": Color("2fff8a"), "rim": Color("ff4d6d"),
		"boxes": [
			[Vector3(0, -0.5, -1), Vector3(6, 1, 8)],
			[Vector3(0, 0.81, -9.96), Vector3(4, 1, 10), Vector3(15, 0, 0)],
			[Vector3(0, 2.09, -17), Vector3(5, 1, 5)],
			[Vector3(7.46, 3.4, -17), Vector3(10, 1, 4), Vector3(0, 0, 15)],
			[Vector3(14.5, 4.68, -17), Vector3(5, 1, 5)],
			[Vector3(14.5, 5.99, -24.46), Vector3(3, 1, 10), Vector3(15, 0, 0)],
			[Vector3(14.5, 7.27, -32.5), Vector3(6, 1, 7)],
		],
		"crystals": [Vector3(0, 2.2, -10), Vector3(0, 3.5, -17), Vector3(7.5, 4.8, -17), Vector3(14.5, 6.1, -17), Vector3(14.5, 7.4, -25)],
		"goal": Vector3(14.5, 7.77, -34),
	},
	{
		"name": "The Gauntlet", "time": 120.0, "par": 28.0, "start": Vector3(0, 1, 1),
		"line": Color("ff2d95"), "rim": Color("ffffff"),
		"boxes": [
			[Vector3(0, -0.5, -4), Vector3(6, 1, 14)],
			[Vector3(0, -0.5, -24.5), Vector3(10, 1, 15)],
			[Vector3(0, -0.5, -44.5), Vector3(10, 1, 10)],
			[Vector3(0, -0.5, -52.5), Vector3(6, 1, 6)],
		],
		"jumps": [{"at": Vector3(0, 0, -9.5), "velocity": Vector3(0, 14, -11)}],
		"spinners": [{"at": Vector3(0, 0.5, -26), "length": 8.0, "speed": 0.9}],
		"crumbles": [Vector3(0, -0.5, -33.25), Vector3(0, -0.5, -35.75), Vector3(0, -0.5, -38.25)],
		"bumpers": [Vector3(-2.5, 0, -43), Vector3(2.5, 0, -43), Vector3(0, 0, -46.5)],
		"crystals": [Vector3(0, 0.9, -5), Vector3(0, 3.6, -13.5), Vector3(-3.4, 0.9, -26), Vector3(3.4, 0.9, -26), Vector3(0, 0.9, -35.75), Vector3(0, 0.9, -43), Vector3(-2.4, 0.9, -46.5), Vector3(2.4, 0.9, -46.5)],
		"goal": Vector3(0, 0, -54),
	},
]

## Gem Rush: collect as many gems as possible in the arena before the clock runs out.
const RUSH := {
	"start": Vector3(0, 1, 0), "line": Color("1fd8ff"), "rim": Color("ffe14a"),
	"boxes": [[Vector3(0, -0.5, 0), Vector3(20, 1, 20)]],
	"bumpers": [Vector3(-5, 0, -5), Vector3(5, 0, -5), Vector3(-5, 0, 5), Vector3(5, 0, 5)],
	"spinners": [{"at": Vector3(0, 0.5, -7.5), "length": 5.0, "speed": 1.2}, {"at": Vector3(0, 0.5, 7.5), "length": 5.0, "speed": -1.2}],
	"crystals": [],
}
