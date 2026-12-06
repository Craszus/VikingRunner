class_name Chapters
## The chapters of the map (the chapter select of the start menu): each is
## one or more of the run's environments (Envs.DATA). A chapter opens the
## first time a run reaches one of its environments, and a run can then be
## started there. Chapters whose environments are not made yet stay locked.

## `envs`: the environments of the chapter, as named in Envs.DATA (those not
## there yet are not built). `at`: where its mark stands on the scroll.
const LIST: Array[Dictionary] = [
	{"id": "fjord", "name": "Fjordlandet", "envs": ["trestle", "pier", "shore"], "at": Vector2(0.27, 0.40)},
	{"id": "forest", "name": "Den mørke skogen", "envs": ["forest"], "at": Vector2(0.39, 0.70)},
	{"id": "snow", "name": "Tåkeheim", "envs": ["snow"], "at": Vector2(0.53, 0.45)},
	{"id": "heath", "name": "Jutehavet", "envs": ["heath"], "at": Vector2(0.75, 0.39)},
	{"id": "valhall", "name": "Valhalls port", "envs": [], "at": Vector2(0.69, 0.72)},
]
const FIRST := "fjord" ## always open, and where a run starts unless another is chosen


static func find(id: String) -> Dictionary:
	for chapter in LIST:
		if chapter.id == id:
			return chapter
	return LIST[0]


## The environments of a chapter that exist.
static func envs(id: String) -> Array:
	var result := []
	for env: String in find(id).envs:
		if Envs.DATA.has(env):
			result.append(env)
	return result


## Whether the chapter can be played at all yet.
static func built(id: String) -> bool:
	return not envs(id).is_empty()


## The chapter an environment belongs to ("" for none).
static func of_env(env: String) -> String:
	for chapter in LIST:
		if env in chapter.envs:
			return chapter.id
	return ""


static func is_open(id: String) -> bool:
	return built(id) and (id == FIRST or id in Settings.chapters_open)


## The chapter a run starts in: the one chosen, if it is (still) open.
static func start() -> String:
	return Settings.chapter if is_open(Settings.chapter) else FIRST


## A run has come to this environment: its chapter opens, and is saved.
## Returns the chapter's name the first time, else "".
static func reach(env: String) -> String:
	var id := of_env(env)
	if id == "" or is_open(id) or not built(id):
		return ""
	Settings.chapters_open.append(id)
	Settings.save()
	return find(id).name
