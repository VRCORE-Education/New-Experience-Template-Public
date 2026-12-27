extends ScenePlan
## The example's first scene as data (ScenePlan says what each list means).

const MOVERS := [
	{"id": "bird", "title": "Bird", "model": "make:bird", "study": 1.6, "speed": 0.6, "flutter": 0.03,
		"path": [[4.0, 5.0, 1.1, 0.0], [7.0, 4.5, 1.2, 0.0], [8.5, 8.0, 1.0, 0.0], [5.5, 9.5, 1.15, 0.0]]},
	{"id": "beetle", "title": "Beetle", "model": "make:beetle", "study": 2.0, "times": 2, "speed": 0.15, "smooth": false, "on_ground": true,
		"path": [[10.9, 6.3, 0.7, 2.0], [10.9, 8.7, 0.7, 2.0]]},
]
const PIECES := [
	{"id": "ball", "model": "make:ball", "at": "ball", "goes": ["round"], "label": "Ball"},
	{"id": "block", "model": "make:block", "at": "block", "goes": ["square"], "label": "Block"},
]
const JOBS := [
	{"id": "job_fly", "text": "Flies", "parts": ["Wing"], "station": "jobs", "at": [1.4, 10.5]},
	{"id": "job_cover", "text": "Protects", "parts": ["Shell"], "station": "jobs", "at": [1.4, 11.5]},
]
const STATIONS := {
	"shapes": {"rect": [1.0, 1.8, 3.0, 5.0], "top": 0.8, "first": "Bring each toy to the spot with its shape",
		"more": "%d of %d toys home", "done": "Both toys are home. Well done", "hint": "Not that spot. Look at the toy's shape",
		"slots": {"round": [1.4, 3.6, 0.14], "square": [1.4, 4.4, 0.14]}, "words": {"round": "Round", "square": "Square"}},
	"jobs": {"rect": [1.0, 1.8, 10.0, 12.0], "top": 0.8, "first": "Pull the animals apart and bring each part to its job",
		"more": "%d of %d parts matched", "done": "Every part has its job. Well done", "hint": "That part does another job. Try again"},
}
const SPOTS := {"ball": [2.6, 14.0, 0.75], "block": [4.0, 14.0, 0.75]}
const SOLIDS := [["rect", 10.6, 11.2, 6.0, 9.0, 0.7]]     # the low wall the beetle walks along
const GUIDES := {"leader": [6.0, 19.4, 0.0], "scientist": [-1.4, 11.0, 90.0], "builder": [-1.4, 4.0, 90.0]}
