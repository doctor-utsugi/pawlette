class_name JobDrop
extends RefCounted

## Background jobs no longer wanted. Taking one waits for it to finish (a model cannot stop half
## way through), which froze the app; dropped here, each is taken once it is done (main.gd's _process).

static var _jobs: Array[int] = []
static var _models: Array[int] = []


static func job(id: int) -> void:
	if id != 0:
		_jobs.append(id)


## An Upscale job (a plugin's model): asked to stop, then taken once it has.
static func model(id: int) -> void:
	if id != 0:
		Upscale.cancel(id)
		_models.append(id)


static func reap() -> void:
	for id: int in _jobs.duplicate():
		if Jobs.done(id):
			Jobs.take(id)
			_jobs.erase(id)
	for id: int in _models.duplicate():
		if Upscale.done(id):
			Upscale.take(id)
			_models.erase(id)
