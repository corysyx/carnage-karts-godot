class_name Tracks
extends RefCounted
## The courses. Each one is generated from its seed and dressed with its theme.
## To add a track, copy an entry and change the seed and colours.

const THEMES := [
	{
		"name": "Meadow Loop",
		# centre line in metres: the seeded random circuit with every corner opened out to a 20 m radius or more
		"path": [Vector2(37.7, 82.1), Vector2(27.7, 83.0), Vector2(17.7, 83.9), Vector2(7.8, 85.4), Vector2(-1.8, 88.0), Vector2(-11.3, 91.2), Vector2(-21.2, 92.4), Vector2(-31.2, 92.4), Vector2(-41.2, 92.1), Vector2(-51.2, 91.6), Vector2(-61.2, 90.5), Vector2(-71.0, 88.7), Vector2(-80.5, 85.5), Vector2(-89.1, 80.4), Vector2(-96.6, 73.7), Vector2(-103.1, 66.2), Vector2(-108.9, 58.0), Vector2(-113.6, 49.2), Vector2(-117.0, 39.8), Vector2(-117.4, 29.9), Vector2(-113.4, 20.8), Vector2(-106.9, 13.1), Vector2(-99.8, 6.1), Vector2(-92.8, -1.1), Vector2(-87.0, -9.2), Vector2(-82.3, -18.0), Vector2(-79.0, -27.5), Vector2(-77.5, -37.4), Vector2(-77.5, -47.4), Vector2(-78.3, -57.3), Vector2(-79.2, -67.3), Vector2(-79.8, -77.3), Vector2(-79.3, -87.3), Vector2(-75.3, -96.4), Vector2(-67.6, -102.6), Vector2(-58.0, -105.2), Vector2(-48.0, -106.0), Vector2(-38.0, -105.8), Vector2(-28.0, -105.2), Vector2(-18.1, -103.7), Vector2(-8.4, -101.2), Vector2(1.0, -97.8), Vector2(10.0, -93.5), Vector2(18.0, -87.5), Vector2(23.6, -79.2), Vector2(28.8, -70.7), Vector2(36.3, -64.1), Vector2(45.4, -60.1), Vector2(55.1, -57.6), Vector2(64.9, -55.6), Vector2(74.8, -53.8), Vector2(84.6, -51.8), Vector2(94.3, -49.3), Vector2(103.5, -45.5), Vector2(112.0, -40.2), Vector2(119.4, -33.6), Vector2(125.2, -25.4), Vector2(128.7, -16.1), Vector2(129.9, -6.1), Vector2(128.9, 3.8), Vector2(126.5, 13.5), Vector2(122.8, 22.8), Vector2(118.0, 31.6), Vector2(112.7, 40.1), Vector2(106.8, 48.2), Vector2(100.4, 55.9), Vector2(93.3, 62.9), Vector2(85.4, 69.1), Vector2(76.7, 74.0), Vector2(67.3, 77.4), Vector2(57.5, 79.6), Vector2(47.6, 81.0)], "wall": "picket", "blurb": "Rolling hills, picket fences and a big blue lake.",
		"seed": 20261112, "h_off": 0.40, "h_scale": 64.0, "radius": [36.0, 20.0], "size": 108.0, "wobble": 0.34, "cps": 14, "lake": true,
		"grass_a": "6cc65c", "grass_b": "a3dc6c", "sand": "f3dc9c", "rock": "9c88ae", "snow": "f6f4ff",
		"water": "62b4f0", "verge": "8fd770", "far": "86cf6c", "asphalt": "5f5a70",
		"hills": ["b49bd6", "8fcf88"], "fence": "e6b47a", "post": "8a5634",
		"trees": {"pine": 0.4, "round": 0.3, "candy": 0.15, "bush": 0.15},
		"pine_col": "3fae5a", "round_col": "5cc860", "candy_col": "ff92c8", "bush_col": "4fb85a", "trunk": "9a6640",
		"sky_top": "5fb0ff", "sky_horizon": "ffe0f3", "fog": "ffe0f3", "ambient": "c9c0ff", "sun": "fff6e8",
	},
	{
		"name": "Candy Canyon",
		# centre line in metres: the seeded random circuit with every corner opened out to a 20 m radius or more
		"path": [Vector2(-53.7, 88.7), Vector2(-57.6, 79.4), Vector2(-61.7, 70.3), Vector2(-65.9, 61.3), Vector2(-69.3, 51.9), Vector2(-70.8, 42.0), Vector2(-70.7, 32.1), Vector2(-69.4, 22.2), Vector2(-67.4, 12.4), Vector2(-65.1, 2.7), Vector2(-62.9, -7.1), Vector2(-61.0, -16.9), Vector2(-59.5, -26.8), Vector2(-58.9, -36.7), Vector2(-58.7, -46.7), Vector2(-59.0, -56.7), Vector2(-59.3, -66.7), Vector2(-59.5, -76.7), Vector2(-59.4, -86.7), Vector2(-58.6, -96.6), Vector2(-57.3, -106.5), Vector2(-55.2, -116.3), Vector2(-49.8, -124.6), Vector2(-41.3, -129.7), Vector2(-31.8, -132.6), Vector2(-21.9, -134.3), Vector2(-12.0, -135.6), Vector2(-2.1, -136.4), Vector2(7.9, -136.8), Vector2(17.9, -136.8), Vector2(27.9, -136.0), Vector2(37.5, -133.5), Vector2(45.8, -128.0), Vector2(51.0, -119.5), Vector2(54.0, -110.0), Vector2(56.4, -100.3), Vector2(58.2, -90.5), Vector2(59.4, -80.5), Vector2(60.3, -70.6), Vector2(60.8, -60.6), Vector2(60.9, -50.6), Vector2(60.5, -40.6), Vector2(58.6, -30.9), Vector2(54.3, -21.9), Vector2(49.6, -13.1), Vector2(47.8, -3.3), Vector2(50.6, 6.2), Vector2(56.1, 14.5), Vector2(62.2, 22.4), Vector2(68.4, 30.3), Vector2(73.6, 38.8), Vector2(76.2, 48.3), Vector2(75.3, 58.2), Vector2(71.6, 67.5), Vector2(66.5, 76.1), Vector2(61.0, 84.4), Vector2(55.2, 92.6), Vector2(49.2, 100.5), Vector2(42.9, 108.3), Vector2(36.3, 115.8), Vector2(29.5, 123.1), Vector2(22.2, 130.0), Vector2(14.5, 136.3), Vector2(6.5, 142.2), Vector2(-2.0, 147.5), Vector2(-11.7, 149.8), Vector2(-21.3, 147.4), Vector2(-28.7, 140.8), Vector2(-34.1, 132.4), Vector2(-38.7, 123.5), Vector2(-42.9, 114.5), Vector2(-46.9, 105.3), Vector2(-50.7, 96.1)], "wall": "candy", "road": "candy", "blurb": "Sugar-pink cliffs and lollipop forests. Sticky.",
		"seed": 777123, "h_off": 0.36, "h_scale": 64.0, "radius": [38.0, 18.0], "size": 112.0, "wobble": 0.4, "cps": 13,
		"road_hills": 0.62, "hairpins": 0.1, "min_r": 20.0, "min_gap": 36.0, "smooth": 4, "bank_ease": 22, "bank_turn": 0.17,
		"grass_a": "ffb3d6", "grass_b": "ffd3ea", "sand": "fff0c8", "rock": "c590e8", "snow": "ffffff",
		"water": "8fe8ff", "verge": "ffc6e2", "far": "ffc0de", "asphalt": "6e3b2c",
		"hills": ["d6a0f0", "ff9fcf"], "fence": "fff0f6", "post": "ff6fa8",
		"trees": {"pine": 0.05, "round": 0.2, "candy": 0.6, "bush": 0.15},
		"pine_col": "7be0b0", "round_col": "ffd36e", "candy_col": "ff6fb0", "bush_col": "a0e8ff", "trunk": "fff4fa",
		"sky_top": "b88cff", "sky_horizon": "ffd6f0", "fog": "ffd6f0", "ambient": "e0c8ff", "sun": "fff0f8",
	},
	{
		"name": "Frosty Peaks",
		# centre line in metres: the seeded random circuit with every corner opened out to a 20 m radius or more
		"path": [Vector2(84.6, -75.3), Vector2(90.3, -67.1), Vector2(95.6, -58.6), Vector2(100.4, -49.8), Vector2(104.0, -40.5), Vector2(105.4, -30.7), Vector2(104.2, -20.8), Vector2(100.9, -11.4), Vector2(96.4, -2.5), Vector2(91.2, 6.1), Vector2(85.0, 13.9), Vector2(77.2, 20.1), Vector2(69.1, 26.0), Vector2(63.6, 34.3), Vector2(62.7, 44.1), Vector2(66.4, 53.3), Vector2(72.1, 61.5), Vector2(75.1, 70.9), Vector2(73.4, 80.7), Vector2(67.3, 88.5), Vector2(58.6, 93.3), Vector2(49.4, 97.3), Vector2(40.0, 100.7), Vector2(30.5, 103.8), Vector2(20.7, 105.6), Vector2(11.1, 103.5), Vector2(3.1, 97.5), Vector2(-3.6, 90.1), Vector2(-9.7, 82.2), Vector2(-15.7, 74.2), Vector2(-22.2, 66.6), Vector2(-30.4, 61.2), Vector2(-40.3, 60.2), Vector2(-49.5, 63.9), Vector2(-57.5, 69.9), Vector2(-66.5, 74.1), Vector2(-76.3, 73.7), Vector2(-85.1, 69.1), Vector2(-92.6, 62.4), Vector2(-99.2, 55.0), Vector2(-105.2, 47.0), Vector2(-110.2, 38.3), Vector2(-114.3, 29.2), Vector2(-117.3, 19.7), Vector2(-119.0, 9.9), Vector2(-119.0, -0.1), Vector2(-116.8, -9.9), Vector2(-112.6, -18.9), Vector2(-107.1, -27.2), Vector2(-100.8, -35.0), Vector2(-94.0, -42.3), Vector2(-86.9, -49.3), Vector2(-79.5, -56.0), Vector2(-71.6, -62.1), Vector2(-62.9, -67.1), Vector2(-53.3, -69.7), Vector2(-43.3, -70.2), Vector2(-33.3, -69.9), Vector2(-23.4, -69.5), Vector2(-13.4, -69.2), Vector2(-4.2, -72.9), Vector2(2.6, -80.1), Vector2(8.0, -88.5), Vector2(13.3, -97.0), Vector2(19.4, -104.9), Vector2(27.4, -110.7), Vector2(37.2, -112.3), Vector2(47.0, -110.2), Vector2(55.8, -105.5), Vector2(63.6, -99.4), Vector2(70.7, -92.3), Vector2(77.2, -84.7), Vector2(83.4, -76.9)], "wall": "snow", "road": "ice", "blurb": "Snowy switchbacks between pine forests. Brrr.",
		"seed": 424242, "h_off": 0.37, "h_scale": 74.0, "radius": [35.0, 21.0], "size": 110.0, "wobble": 0.40, "cps": 15,
		"grass_a": "eaf2ff", "grass_b": "d6e6ff", "sand": "cfdcef", "rock": "8f9fc8", "snow": "ffffff",
		"water": "7ccaff", "verge": "e4eeff", "far": "dfe9fb", "asphalt": "8299b4",
		"hills": ["c6d4f5", "eef4ff"], "fence": "c99a6a", "post": "6e4630",
		"trees": {"pine": 0.75, "round": 0.0, "candy": 0.0, "bush": 0.25},
		"pine_col": "2f8f6a", "round_col": "5cc860", "candy_col": "ff92c8", "bush_col": "d8eaff", "trunk": "7a5236",
		"sky_top": "7fb4ff", "sky_horizon": "eef4ff", "fog": "eef4ff", "ambient": "c8d8ff", "sun": "ffffff",
	},
	{
		"name": "Sunset Shores", "wall": "tyres", "blurb": "A long forest circuit with hairpins and a hidden lake.",
		"seed": 909090, "h_off": 0.46, "h_scale": 58.0, "radius": [37.0, 19.0],
		# Hand-traced layout (from the user's track editor plan), image pixels -> metres.
		"layout": {
			"scale": 0.28,
			"center": Vector2(679.5, 944.0),   # fixed, so the trees and dash panels placed from the picture stay put
			# centre line: traced from the plan, then every hairpin opened out (min. 20 m radius, stretches 42 m apart)
			"points": [Vector2(1075.0, 833.0), Vector2(1081.8, 797.9), Vector2(1088.0, 762.8), Vector2(1093.1, 727.4), Vector2(1096.5, 691.9), Vector2(1098.0, 656.2), Vector2(1097.0, 620.5), Vector2(1092.8, 585.1), Vector2(1083.8, 550.6), Vector2(1068.9, 518.2), Vector2(1048.1, 489.2), Vector2(1023.4, 463.4), Vector2(996.7, 439.8), Vector2(968.6, 417.7), Vector2(939.5, 397.1), Vector2(909.2, 378.1), Vector2(877.8, 361.2), Vector2(844.9, 347.4), Vector2(810.8, 336.7), Vector2(776.0, 328.7), Vector2(740.8, 322.8), Vector2(705.4, 318.0), Vector2(670.1, 312.7), Vector2(635.9, 302.9), Vector2(603.0, 289.0), Vector2(568.6, 279.9), Vector2(533.6, 285.4), Vector2(505.5, 306.8), Vector2(490.9, 339.0), Vector2(493.5, 374.2), Vector2(512.0, 404.4), Vector2(536.5, 430.4), Vector2(552.1, 462.2), Vector2(550.8, 497.5), Vector2(533.0, 528.0), Vector2(502.7, 546.4), Vector2(467.4, 549.5), Vector2(432.0, 544.6), Vector2(396.5, 541.4), Vector2(361.1, 545.4), Vector2(328.5, 559.6), Vector2(304.4, 585.5), Vector2(295.2, 619.7), Vector2(303.4, 654.1), Vector2(327.1, 680.3), Vector2(360.2, 692.8), Vector2(395.8, 695.8), Vector2(431.4, 698.7), Vector2(466.9, 702.2), Vector2(502.6, 702.1), Vector2(537.9, 696.9), Vector2(572.5, 688.1), Vector2(607.4, 680.5), Vector2(643.0, 680.4), Vector2(677.7, 688.6), Vector2(709.7, 704.1), Vector2(735.5, 728.5), Vector2(750.4, 760.7), Vector2(754.3, 796.1), Vector2(750.7, 831.6), Vector2(742.0, 866.2), Vector2(729.1, 899.5), Vector2(712.5, 931.1), Vector2(692.7, 960.8), Vector2(670.5, 988.8), Vector2(646.7, 1015.3), Vector2(620.5, 1039.6), Vector2(591.7, 1060.7), Vector2(561.6, 1079.8), Vector2(531.6, 1099.2), Vector2(502.4, 1119.8), Vector2(474.6, 1142.1), Vector2(448.7, 1166.7), Vector2(425.5, 1193.9), Vector2(405.6, 1223.5), Vector2(389.6, 1255.4), Vector2(377.8, 1289.1), Vector2(370.7, 1324.0), Vector2(368.4, 1359.6), Vector2(370.9, 1395.2), Vector2(378.1, 1430.2), Vector2(390.5, 1463.6), Vector2(408.5, 1494.4), Vector2(431.8, 1521.4), Vector2(459.4, 1544.0), Vector2(490.4, 1561.6), Vector2(524.5, 1571.6), Vector2(559.8, 1568.2), Vector2(589.2, 1548.7), Vector2(605.9, 1517.5), Vector2(605.6, 1482.1), Vector2(588.7, 1451.0), Vector2(561.9, 1427.6), Vector2(536.5, 1402.6), Vector2(522.7, 1370.0), Vector2(523.3, 1334.5), Vector2(535.8, 1301.2), Vector2(556.6, 1272.2), Vector2(582.6, 1247.8), Vector2(611.4, 1226.8), Vector2(641.8, 1208.0), Vector2(673.1, 1190.9), Vector2(705.8, 1176.5), Vector2(739.4, 1164.4), Vector2(772.7, 1151.6), Vector2(805.3, 1137.0), Vector2(837.3, 1121.1), Vector2(868.6, 1103.9), Vector2(899.2, 1085.6), Vector2(929.2, 1066.2), Vector2(958.3, 1045.5), Vector2(985.7, 1022.7), Vector2(1010.5, 997.0), Vector2(1031.4, 968.1), Vector2(1047.7, 936.4), Vector2(1059.4, 902.7), Vector2(1067.9, 868.0)],
			"profile": [Vector2(0.0000, 11.94), Vector2(0.0312, 10.02), Vector2(0.0567, 13.62), Vector2(0.0851, 16.74), Vector2(0.1087, 17.22), Vector2(0.1295, 14.58), Vector2(0.1512, 12.42), Vector2(0.1824, 14.10), Vector2(0.2146, 11.70), Vector2(0.2363, 8.82), Vector2(0.2505, 9.54), Vector2(0.2713, 12.66), Vector2(0.2883, 11.94), Vector2(0.3072, 11.22), Vector2(0.3355, 7.14), Vector2(0.3620, 4.50), Vector2(0.3828, 8.10), Vector2(0.4083, 10.50), Vector2(0.4348, 13.86), Vector2(0.4650, 16.98), Vector2(0.4868, 14.58), Vector2(0.5198, 10.50), Vector2(0.5406, 11.46), Vector2(0.5681, 13.14), Vector2(0.5955, 14.58), Vector2(0.6229, 16.98), Vector2(0.6456, 19.62), Vector2(0.6664, 19.38), Vector2(0.6900, 19.14), Vector2(0.7136, 21.06), Vector2(0.7344, 22.02), Vector2(0.7609, 18.90), Vector2(0.7892, 18.42), Vector2(0.8129, 19.62), Vector2(0.8270, 17.22), Vector2(0.8507, 14.82), Vector2(0.8743, 11.22), Vector2(0.8932, 8.82), Vector2(0.9234, 6.90), Vector2(0.9565, 9.54), Vector2(0.9783, 11.94), Vector2(1.0000, 11.94)],
			"forest": [Vector2(250, 165), Vector2(560, 140), Vector2(1000, 150), Vector2(1160, 250), Vector2(1255, 360), Vector2(1275, 700), Vector2(1270, 1000), Vector2(1240, 1240), Vector2(1100, 1540), Vector2(700, 1545), Vector2(230, 1545), Vector2(220, 1200), Vector2(330, 960), Vector2(100, 860), Vector2(90, 450), Vector2(150, 360), Vector2(250, 330)],
			"lake": [Vector2(885, 1352), Vector2(125, 95)],
			"trees": 900,
			# dash panels (plan pixels, placed in the driving direction)
			"pads": [Vector2(994, 437), Vector2(716, 929), Vector2(911, 1079)],
		},

		"grass_a": "8ccf5a", "grass_b": "bddd6a", "sand": "ffd99a", "rock": "d8936a", "snow": "fff2dc",
		"water": "3fc4d8", "verge": "a7dd7a", "far": "9fd468", "asphalt": "655a6e",
		"hills": ["e8a07a", "c68ad0"], "fence": "f0c890", "post": "9a5a34",
		"trees": {"pine": 0.0, "round": 0.55, "candy": 0.2, "bush": 0.25},
		"pine_col": "3fae5a", "round_col": "4cc070", "candy_col": "ff9f6e", "bush_col": "5cc860", "trunk": "b07a48",
		"sky_top": "7a7cff", "sky_horizon": "ffc890", "fog": "ffcca0", "ambient": "ffd2c8", "sun": "ffd2a0",
	},
]

static func col(theme: Dictionary, key: String) -> Color:
	return Color(String(theme[key]))
