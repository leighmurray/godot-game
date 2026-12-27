extends RefCounted
## All course data. Courses are built from track segments: see track.gd for what they can do.
## Everything placed on a course uses Vector2(distance along the track, distance right of the middle).
## "par" is the time for the third star. "shots" are the gold pads: risky shortcuts that throw the ball
## from one point of the track to another in "time" seconds.

const PER_WORLD := 4

const WORLDS := [
	{"name": "Neon City", "horizon": Vector3(0.75, 0.06, 0.55), "haze": Vector3(0.05, 0.25, 0.75), "grid": Vector3(0.55, 0.08, 0.95)},
	{"name": "Cyber Reef", "horizon": Vector3(0.02, 0.50, 0.62), "haze": Vector3(0.10, 0.15, 0.80), "grid": Vector3(0.05, 0.55, 0.75)},
	{"name": "Solar Core", "horizon": Vector3(0.95, 0.27, 0.04), "haze": Vector3(0.60, 0.05, 0.30), "grid": Vector3(0.90, 0.20, 0.10)},
]

const COURSES := [
	{	# One idea: rolling downhill is fast.
		"name": "First Drop", "time": 60.0, "par": 9.0, "line": Color("1fd8ff"), "rim": Color("ff2d95"),
		"track": [
			{"len": 12.0, "width": 7.0}, {"len": 24.0, "rise": -7.0, "curl": 30.0},
			{"len": 22.0, "turn": 60.0, "curl": 45.0}, {"len": 22.0, "turn": -60.0}, {"len": 16.0, "curl": 0.0},
		],
		"gems": [Vector2(16, 0), Vector2(24, 0), Vector2(32, 0), Vector2(48, -2), Vector2(70, 2)],
		"shots": [{"from": Vector2(38, 2.4), "to": Vector2(82, 0), "time": 1.9}],
	},
	{	# Ride the walls round the bends.
		"name": "Snake Pipe", "time": 60.0, "par": 12.0, "line": Color("ff7a1f"), "rim": Color("ffe14a"),
		"track": [
			{"len": 9.0, "width": 7.0}, {"len": 9.0, "curl": 75.0, "width": 9.0, "rise": -2.0},
			{"len": 30.0, "turn": 100.0}, {"len": 44.0, "turn": -180.0, "rise": -2.0}, {"len": 26.0, "turn": 80.0},
			{"len": 14.0, "curl": 0.0, "width": 7.0},
		],
		"gems": [Vector2(18, 0), Vector2(34, -3), Vector2(48, 0), Vector2(60, 3), Vector2(72, 3), Vector2(104, -3)],
		"shots": [{"from": Vector2(40, 3.0), "to": Vector2(94, 0), "time": 1.7}],
	},
	{	# Hills: too fast and the crests throw you.
		"name": "Big Dipper", "time": 60.0, "par": 10.0, "line": Color("2fff8a"), "rim": Color("35e8ff"),
		"track": [
			{"len": 10.0, "width": 6.0}, {"len": 18.0, "rise": -9.0}, {"len": 14.0, "rise": 5.0}, {"len": 16.0, "rise": -8.0},
			{"len": 13.0, "rise": 4.0}, {"len": 14.0, "rise": -4.0}, {"len": 14.0},
		],
		"gems": [Vector2(20, 0), Vector2(28, 0), Vector2(42, 0), Vector2(58, 0), Vector2(71, 0)],
		"shots": [{"from": Vector2(9, 2.0), "to": Vector2(60, 0), "time": 2.3}],
	},
	{	# Commit to the jump.
		"name": "Kicker", "time": 60.0, "par": 10.0, "line": Color("c04dff"), "rim": Color("ff8a2f"),
		"track": [
			{"len": 9.0, "width": 6.0}, {"len": 24.0, "rise": -9.0, "curl": 25.0}, {"len": 9.0, "rise": 2.6, "ease": "in", "curl": 0.0},
			{"len": 9.0, "rise": -3.0, "gap": true},
			{"len": 24.0, "width": 9.0, "curl": 40.0, "rise": -3.0}, {"len": 24.0, "turn": 75.0, "curl": 50.0}, {"len": 14.0, "curl": 0.0, "width": 7.0},
		],
		"gems": [Vector2(16, 0), Vector2(26, 0), Vector2(60, 0), Vector2(74, 0), Vector2(88, -2.5)],
		"boosts": [Vector3(35, 0, 22)],
		"shots": [{"from": Vector2(66, 3.0), "to": Vector2(104, 0), "time": 1.7}],
	},
	{	# A spiral down. Dropping off the inside to the ring below is the shortcut.
		"name": "Corkscrew", "time": 60.0, "par": 14.0, "line": Color("35e0ff"), "rim": Color("a6ff3d"),
		"track": [
			{"len": 9.0, "width": 6.0}, {"len": 8.0, "rise": -1.0},
			{"len": 108.0, "turn": 540.0, "rise": -16.0, "bank": 10.0, "curl": 40.0, "width": 6.5}, {"len": 16.0, "curl": 0.0},
		],
		"gems": [Vector2(30, 0), Vector2(48, 1.5), Vector2(66, 0), Vector2(84, -2), Vector2(104, 0), Vector2(122, 0)],
	},
	{	# The floor falls away on both sides.
		"name": "Razorback", "time": 60.0, "par": 16.0, "line": Color("ff4d6d"), "rim": Color("ffd23d"),
		"track": [
			{"len": 10.0, "width": 6.0}, {"len": 10.0, "curl": -32.0, "width": 5.0}, {"len": 18.0}, {"len": 26.0, "turn": 45.0},
			{"len": 8.0, "curl": 0.0, "width": 6.0}, {"len": 10.0, "curl": -40.0, "width": 4.5}, {"len": 16.0, "rise": -2.0}, {"len": 12.0, "curl": 0.0, "width": 7.0},
		],
		"gems": [Vector2(22, 0), Vector2(32, 1), Vector2(44, -1), Vector2(56, 0), Vector2(84, 0)],
		"shots": [{"from": Vector2(8, -2.2), "to": Vector2(66, 0), "time": 2.4}],
	},
	{	# A stormy floor.
		"name": "Rough Sea", "time": 60.0, "par": 13.0, "line": Color("1f9dff"), "rim": Color("ff2d95"),
		"track": [
			{"len": 9.0, "width": 7.0}, {"len": 36.0, "wave": Vector2(1.2, 5)}, {"len": 28.0, "turn": 90.0, "wave": Vector2(1.0, 4), "bank": 12.0},
			{"len": 24.0, "wave": Vector2(2.2, 3), "rise": -3.0, "width": 5.5}, {"len": 14.0, "width": 7.0},
		],
		"gems": [Vector2(13, -2), Vector2(20, 2), Vector2(27, -2), Vector2(34, 2), Vector2(59, 0), Vector2(85, 0)],
		"shots": [{"from": Vector2(42, 2.4), "to": Vector2(76, 0), "time": 1.6}],
	},
	{	# Two bowls with a hole in the bottom. Swing round it.
		"name": "The Drain", "time": 60.0, "par": 11.0, "line": Color("3df0ff"), "rim": Color("ff5b2e"),
		"track": [
			{"len": 9.0, "width": 6.0}, {"len": 12.0, "rise": -3.0}, {"len": 26.0, "gap": true}, {"len": 9.0, "width": 7.0},
			{"len": 14.0, "turn": 40.0, "rise": -3.0, "curl": 30.0}, {"len": 6.0, "curl": 0.0}, {"len": 24.0, "gap": true}, {"len": 14.0, "width": 7.0},
		],
		"dishes": [{"at": 34.0, "radius": 13.2, "depth": 3.5, "hole": 3.0}, {"at": 88.0, "radius": 12.2, "depth": 3.0, "hole": 4.5}],
		"gems": [Vector2(15, 0), Vector2(51, 0), Vector2(62, 0), Vector2(104, 0)],
		"shots": [{"from": Vector2(72, 2.4), "to": Vector2(105, 0), "time": 1.9}],
	},
	{	# Slow hands.
		"name": "Needle", "time": 60.0, "par": 17.0, "line": Color("ff3b3b"), "rim": Color("ffe14a"),
		"track": [
			{"len": 10.0, "width": 6.0}, {"len": 18.0, "width": 1.8}, {"len": 16.0, "turn": 50.0, "width": 2.0}, {"len": 9.0, "width": 6.0},
			{"len": 18.0, "width": 1.3}, {"len": 14.0, "turn": -50.0, "width": 1.6}, {"len": 12.0, "width": 7.0},
		],
		"gems": [Vector2(22, 0), Vector2(36, 0), Vector2(48, 2), Vector2(64, 0), Vector2(78, 0)],
		"shots": [{"from": Vector2(8, 2.2), "to": Vector2(49, 0), "time": 2.2}],
	},
	{	# Never stop.
		"name": "Domino Run", "time": 60.0, "par": 9.0, "line": Color("ffd23d"), "rim": Color("ff3b3b"),
		"track": [
			{"len": 9.0, "width": 6.0}, {"len": 20.0, "gap": true}, {"len": 8.0, "width": 5.0},
			{"len": 25.0, "turn": 90.0, "gap": true}, {"len": 14.0, "width": 7.0},
		],
		"crumbles": [10.25, 12.75, 15.25, 17.75, 20.25, 22.75, 25.25, 27.75, 38.25, 40.75, 43.25, 45.75, 48.25, 50.75, 53.25, 55.75, 58.25, 60.75],
		"gems": [Vector2(14, 0), Vector2(24, 0), Vector2(33, 0), Vector2(44, 0), Vector2(56, 0)],
		"shots": [{"from": Vector2(35, 1.6), "to": Vector2(68, 0), "time": 1.8}],
	},
	{	# Read the gaps.
		"name": "Hammer Alley", "time": 60.0, "par": 14.0, "line": Color("c04dff"), "rim": Color("ff8a2f"),
		"track": [
			{"len": 10.0, "width": 8.0}, {"len": 10.0, "curl": 25.0}, {"len": 50.0, "rise": -5.0}, {"len": 22.0, "turn": 70.0, "curl": 40.0}, {"len": 14.0, "curl": 0.0},
		],
		"slides": [
			{"at": 26.0, "reach": 2.5, "period": 3.2, "phase": 0.0}, {"at": 36.0, "reach": 2.5, "period": 2.8, "phase": 0.5},
			{"at": 46.0, "reach": 2.5, "period": 2.5, "phase": 0.25}, {"at": 56.0, "reach": 2.5, "period": 2.2, "phase": 0.75},
		],
		"gems": [Vector2(16, 0), Vector2(31, 2), Vector2(41, -2), Vector2(51, 2), Vector2(66, 0), Vector2(82, -2)],
		"shots": [{"from": Vector2(8, -3.2), "to": Vector2(64, 0), "time": 2.4}],
	},
	{	# Everything at once.
		"name": "Meteor", "time": 90.0, "par": 24.0, "line": Color("ff2d95"), "rim": Color("ffffff"),
		"track": [
			{"len": 10.0, "width": 6.0}, {"len": 26.0, "rise": -9.0, "curl": 30.0}, {"len": 9.0, "rise": 2.6, "ease": "in", "curl": 0.0},
			{"len": 9.0, "rise": -3.0, "gap": true}, {"len": 24.0, "width": 9.0, "curl": 45.0},
			{"len": 78.0, "turn": -360.0, "rise": -11.0, "bank": 10.0, "curl": 45.0, "width": 7.0}, {"len": 10.0, "curl": 0.0},
			{"len": 14.0, "turn": 40.0, "width": 2.0}, {"len": 8.0, "width": 6.0}, {"len": 26.0, "wave": Vector2(1.3, 4)}, {"len": 14.0},
		],
		"boosts": [Vector3(37, 0, 22)],
		"gems": [Vector2(18, 0), Vector2(30, 0), Vector2(64, 0), Vector2(98, 0), Vector2(120, 0), Vector2(144, 0), Vector2(171, 0), Vector2(192, 0)],
		"shots": [{"from": Vector2(162, 2.2), "to": Vector2(187, 0), "time": 1.6}],
	},
]

## Gem Rush: collect as many gems as possible in the bowl before the clock runs out.
const RUSH := {
	"line": Color("1fd8ff"), "rim": Color("ffe14a"), "gems": [],
	"dishes": [{"radius": 13.0, "depth": 2.6, "hole": 0.0}],
	"posts": [Vector2(6, 0), Vector2(-6, 0), Vector2(0, 6), Vector2(0, -6)],
}

## Comet Drop: race down the ramp, fly, and stop as near the middle of the target as you can.
const COMET := {
	"line": Color("c04dff"), "rim": Color("35e8ff"),
	"track": [{"len": 10.0, "width": 6.0, "curl": 20.0}, {"len": 34.0, "rise": -18.0, "curl": 45.0}, {"len": 12.0, "rise": 4.5, "ease": "in", "curl": 15.0}],
	"gems": [],
}
