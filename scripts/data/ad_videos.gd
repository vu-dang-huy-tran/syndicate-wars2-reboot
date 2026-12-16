extends RefCounted
## ad_videos.gd – Werbevideos für die Bildschirme der Stadt.
## Quelle: DEMO-10A..13A anim.AVI (96x64, 8 Bilder/s), umgewandelt in Atlas-Texturen:
## alle Einzelbilder zeilenweise in einem Raster mit COLUMNS Spalten (assets/ads/ad_video_<n>.png).

const FRAME_SIZE := Vector2i(96, 64)
const COLUMNS := 24

const VIDEOS := [
	{"atlas": "res://assets/ads/ad_video_1.png", "frames": 555, "rows": 24, "fps": 8.0},
	{"atlas": "res://assets/ads/ad_video_2.png", "frames": 421, "rows": 18, "fps": 8.0},
	{"atlas": "res://assets/ads/ad_video_3.png", "frames": 537, "rows": 23, "fps": 8.0},
	{"atlas": "res://assets/ads/ad_video_4.png", "frames": 637, "rows": 27, "fps": 8.0},
]

## Seitenverhältnis der Videos (Breite / Höhe)
static func aspect() -> float:
	return float(FRAME_SIZE.x) / float(FRAME_SIZE.y)
