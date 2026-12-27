extends ScenePlan
## The example's second scene: the student is half their size, so everything stands twice as big. Its tables stand
## where the Meadow's do, so a classmate still in the Meadow never seems to stand inside one.

const MOVERS := [
	{"id": "bird", "title": "Bird", "model": "make:bird", "life": 2.0, "study": 2.0, "times": 2, "speed": 0.5, "flutter": 0.04,
		"path": [[4.5, 4.0, 1.1, 0.0], [8.0, 6.0, 1.0, 0.0], [5.5, 9.0, 1.15, 0.0]]},
]
const TAKE_APARTS := [
	{"id": "car", "model": "make:car", "scale": 2.0, "at": [10.9, 7.5, 0.7], "label": "Pull the car apart"},
]
const PIECES := [
	{"id": "battery", "model": "make:battery", "scale": 2.0, "at": "battery", "goes": ["power"], "after": "apart_car", "label": "Battery"},
	{"id": "wheel", "model": "make:wheel", "scale": 2.0, "at": "wheel", "goes": ["rolls"], "after": "apart_car", "label": "Wheel"},
]
const JOBS := [
	{"id": "job_eat", "text": "Picks up food", "parts": ["Beak"], "station": "jobs", "at": [1.4, 10.5]},
	{"id": "job_steer", "text": "Steers", "parts": ["Tail"], "station": "jobs", "at": [1.4, 11.5]},
]
const STATIONS := {
	"bench": {"rect": [1.0, 1.8, 3.0, 5.0], "top": 0.8, "first": "Pull the car apart, then bring each part to what it does",
		"more": "%d of %d parts home", "done": "The car can go. Well done", "hint": "That part does something else. Try the other spot",
		"slots": {"power": [1.4, 3.6, 0.16], "rolls": [1.4, 4.4, 0.16]}, "words": {"power": "Power", "rolls": "Rolls"}},
	"jobs": {"rect": [1.0, 1.8, 10.0, 12.0], "top": 0.8, "first": "Bring each part to the job it does",
		"more": "%d of %d parts matched", "done": "Every part has its job. Well done", "hint": "That part does another job. Try again"},
}
const SPOTS := {"battery": [2.6, 14.0, 0.75], "wheel": [4.0, 14.0, 0.75]}
const SOLIDS := [["rect", 10.6, 11.2, 6.0, 9.0, 0.7]]
const CORE := {"found": 1, "apart": 1}
const GUIDES := {"leader": [6.0, 19.4, 0.0], "scientist": [-1.4, 11.0, 90.0], "builder": [-1.4, 4.0, 90.0]}
