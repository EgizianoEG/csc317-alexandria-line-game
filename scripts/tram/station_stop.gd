class_name StationStop
extends Node
# بيراقب الترام وبيقيس دقة الوقوف عند كل محطة

signal stopped_at(index: int, offset: float, rating: String)
signal missed(index: int)

const ZONE := 13.0        # نص طول الرصيف بالمتر
const STOP_SPEED := 0.3   # تحت السرعة دي يعتبر واقف

var tram: Tram
var done: Array = []      # المحطات اللي اتحسبت خلاص


func _ready():
	done.resize(GameWorld.STATION_Z.size())
	done.fill(false)


func _process(_delta):
	if tram == null:
		return
	for i in range(GameWorld.STATION_Z.size()):
		if done[i]:
			continue
		# موجب = لسه قبل نقطة الوقوف، سالب = عدّيتيها
		var offset = tram.position.z - GameWorld.STATION_Z[i]
		if offset < -ZONE:
			done[i] = true
			missed.emit(i)
		elif abs(offset) <= ZONE and tram.speed < STOP_SPEED:
			done[i] = true
			stopped_at.emit(i, offset, _rate(abs(offset)))


func _rate(d: float) -> String:
	if d <= 1.0:
		return "Perfect"
	elif d <= 3.0:
		return "Good"
	return "Okay"
