extends RefCounted
## Main-thread queue; drops detached CPU value references on WorkerThreadPool.
## Callers never enqueue scene nodes, rendering resources or mutable live owners.

var queued: Array = []
var _task_id := -1
var _holder: Dictionary = {}
var running_count := 0
var stats: Dictionary = {"batches": 0, "values": 0, "worker_ms": 0.0, "worker_peak_ms": 0.0}


func enqueue(values: Array) -> void:
	queued.append_array(values)


func pending() -> bool:
	return _task_id >= 0 or not queued.is_empty()


func pending_count() -> int:
	return running_count + queued.size()


static func _release_values(values: Array, holder: Dictionary) -> void:
	var began := Time.get_ticks_usec()
	var count := values.size()
	values.clear()
	holder["values"] = count
	holder["worker_ms"] = float(Time.get_ticks_usec() - began) / 1000.0


func _join() -> void:
	if _task_id < 0:
		return
	WorkerThreadPool.wait_for_task_completion(_task_id)
	_task_id = -1
	running_count = 0
	stats.batches += 1
	stats.values += int(_holder.get("values", 0))
	var worker_ms := float(_holder.get("worker_ms", 0.0))
	stats.worker_ms += worker_ms
	stats.worker_peak_ms = maxf(float(stats.worker_peak_ms), worker_ms)
	_holder = {}


func pump() -> void:
	if _task_id >= 0:
		if not WorkerThreadPool.is_task_completed(_task_id):
			return
		_join()
	if queued.is_empty():
		return
	var batch := queued
	queued = []
	running_count = batch.size()
	_holder = {}
	_task_id = WorkerThreadPool.add_task(_release_values.bind(batch, _holder), false, "CPURetirement")


func close() -> void:
	if _task_id >= 0:
		_join()
	if not queued.is_empty():
		pump()
		_join()
