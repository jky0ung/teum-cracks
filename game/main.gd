extends Node2D
## 틈 / CRACKS — 제1방 "깨어남" (행동 로직)
## 화면 구성은 main.tscn(에디터에서 노드로 보임). 이동/웅크림/기어오르기는 Player(player.gd).
## 여기서는: 불 켜짐 시퀀스 + 사람 등장 + 들킴 판정 + 부스러기 + 힌트.

const COL_DARK := Color(0.5, 0.5, 0.55)   # 불 꺼짐(어두움)
const COL_LIT := Color(1, 1, 1)           # 불 켜짐
const HUMAN_IN_X := 760.0                  # 사람이 들어와 머무는 x (냉장고 옆, 화면 안)
const HUMAN_OUT_X := 1150.0               # 사람이 빠진 화면 밖 x
const DARK_MIN := 4.0                      # 불 꺼져있는(안전) 시간 랜덤 최소/최대
const DARK_MAX := 9.0
const HOLD_MIN := 2.0                      # 사람이 머무는(위험) 시간 랜덤 최소/최대
const HOLD_MAX := 4.0
const STOMP_TELEGRAPH := 0.6               # 발 내려찍기 전 경고(빨간 표시) 시간
const STOMP_SLAM := 0.18                   # 발이 바닥에 닿아있는 시간(이때 맞으면 죽음)
const STOMP_RECOVER := 0.45                # 발 들었다 다시 찍기까지
const STRIKE_HALF := 38.0                  # 발 명중 판정 반경(좌우)
const SCAN_SPEED := 2.6                     # 시야가 좌우로 훑는 속도
const CONE_HALF := 95.0                     # 시야 부채꼴 바닥 폭(절반)
const SCAN_NEAR := 80.0                     # 시선이 사람에 가장 가까울 때 거리
const SCAN_FAR := 330.0                     # 시선이 가장 멀리 갈 때 거리

@onready var player: CharacterBody2D = $Player
@onready var canvas_mod: CanvasModulate = $CanvasModulate
@onready var human: ColorRect = $Human
@onready var crumb: ColorRect = $Crumb
@onready var hint: Label = $UI/Hint

var light_on := false
var light_state := 0      # 0 어둠대기 / 1 켜짐 / 2 머무름(위험) / 3 꺼짐 → 다시 0
var light_time := 0.0
var dark_wait := 0.0      # 다음 불까지 남은 어둠 시간 (랜덤)
var hold_time := 3.0      # 이번에 사람이 머무는 시간 (랜덤)
var spotted_flash := 0.0
var won := false
var start_pos: Vector2
var human_y := 0.0

# 시야각 + 발 피하기
var vision_cone: Polygon2D
var foot: ColorRect
var telegraph: ColorRect
var alerted := false        # 시야에 발각된 상태(=발이 쫓아옴)
var stomp_phase := 0        # 0 대기 / 1 경고 / 2 내려찍음 / 3 발 들기
var stomp_timer := 0.0
var stomp_x := 0.0          # 이번에 찍을 바닥 위치
var scan_time := 0.0        # 시야 좌우 스캔용 누적 시간


func _ready() -> void:
	start_pos = player.position
	human_y = human.position.y
	hint.add_theme_font_size_override("font_size", 18)
	canvas_mod.color = COL_DARK
	dark_wait = randf_range(3.0, 6.0)   # 첫 불은 몇 초 뒤에
	_build_threat_visuals()


func _build_threat_visuals() -> void:
	# 시야 부채꼴 (반투명 노랑)
	vision_cone = Polygon2D.new()
	vision_cone.color = Color(1, 0.85, 0.3, 0.14)
	vision_cone.visible = false
	add_child(vision_cone)
	# 발 내려찍기 경고(바닥의 빨간 표시)
	telegraph = ColorRect.new()
	telegraph.color = Color(1, 0.25, 0.2, 0.4)
	telegraph.size = Vector2(2.0 * STRIKE_HALF, 14)
	telegraph.visible = false
	add_child(telegraph)
	# 발 (내려찍는 검은 덩어리)
	foot = ColorRect.new()
	foot.color = Color(0.04, 0.04, 0.06, 1)
	foot.size = Vector2(2.0 * STRIKE_HALF, 150)
	foot.visible = false
	add_child(foot)


func _physics_process(delta: float) -> void:
	if spotted_flash > 0.0:
		spotted_flash -= delta
	if won:
		_update_hint()
		return
	_update_light(delta)
	_update_threat(delta)
	_check_crumb()
	_update_hint()


func _set_human_x(x: float) -> void:
	human.position = Vector2(x, human_y)


func _update_light(delta: float) -> void:
	match light_state:
		0:  # 어둠 — 다음 불까지 랜덤 대기 (이 동안 자유롭게 이동)
			light_on = false
			canvas_mod.color = COL_DARK
			_set_human_x(HUMAN_OUT_X)
			dark_wait -= delta
			if dark_wait <= 0.0:
				light_state = 1
				light_time = 0.0
		1:  # 불 켜지며 사람 등장 (경고 — 아직 안 들킴, 숨을 시간)
			light_on = true
			light_time += delta
			var t: float = clampf(light_time / 0.9, 0.0, 1.0)
			canvas_mod.color = COL_DARK.lerp(COL_LIT, t)
			_set_human_x(lerpf(HUMAN_OUT_X, HUMAN_IN_X, t))
			if light_time >= 0.9:
				light_state = 2
				light_time = 0.0
				hold_time = randf_range(HOLD_MIN, HOLD_MAX)   # 머무는 시간 랜덤
		2:  # 사람이 머무름 (가장 무서운 구간 — 위험)
			light_on = true
			canvas_mod.color = COL_LIT
			_set_human_x(HUMAN_IN_X)
			light_time += delta
			if light_time >= hold_time:
				light_state = 3
				light_time = 0.0
		3:  # 불 꺼지며 사람 퇴장
			light_on = true
			light_time += delta
			var t2: float = clampf(light_time / 0.6, 0.0, 1.0)
			canvas_mod.color = COL_LIT.lerp(COL_DARK, t2)
			_set_human_x(lerpf(HUMAN_IN_X, HUMAN_OUT_X, t2))
			if light_time >= 0.6:
				light_state = 0
				light_on = false
				dark_wait = randf_range(DARK_MIN, DARK_MAX)   # 다음 어둠 길이 랜덤


func _update_threat(delta: float) -> void:
	# 사람이 머무는 동안(state 2)에만 시야가 작동
	if light_state == 2:
		scan_time += delta
		vision_cone.polygon = _cone_points()
		vision_cone.visible = true
		alerted = _is_detected()
		# 발각되면 시야가 빨갛게
		vision_cone.color = Color(1, 0.2, 0.15, 0.18) if alerted else Color(1, 0.85, 0.3, 0.14)
	else:
		vision_cone.visible = false
		alerted = false
	_update_stomp(delta)


func _cone_points() -> PackedVector2Array:
	# 사람은 왼쪽(부엌)을 본다. 평소엔 좌우로 훑고, 발각되면 바퀴에 시선 고정.
	var hx: float = human.position.x
	var apex := Vector2(hx, 250)               # 눈높이 (꼭짓점)
	var center_x: float
	if alerted:
		center_x = player.global_position.x    # 시선 고정 — 바퀴를 노려봄
	else:
		var s: float = (sin(scan_time * SCAN_SPEED) + 1.0) * 0.5   # 0..1 왕복
		center_x = hx - lerpf(SCAN_NEAR, SCAN_FAR, s)
	return PackedVector2Array([
		apex,
		Vector2(center_x - CONE_HALF, 478),
		Vector2(center_x + CONE_HALF, 478),
	])


func _is_detected() -> bool:
	# 그늘/틈에 숨었으면 시야 안이어도 안 보임
	if _in_hide() or player.global_position.x < 270.0:
		return false
	return Geometry2D.is_point_in_polygon(player.global_position, vision_cone.polygon)


func _update_stomp(delta: float) -> void:
	if not alerted:
		stomp_phase = 0
		stomp_timer = 0.0
		foot.visible = false
		telegraph.visible = false
		return

	match stomp_phase:
		0:  # 새로 조준 (바퀴 현재 위치를 찍을 자리로)
			stomp_x = player.global_position.x
			stomp_timer = 0.0
			stomp_phase = 1
		1:  # 경고 — 바닥에 빨간 표시, 이 동안 피하면 됨
			telegraph.visible = true
			telegraph.position = Vector2(stomp_x - STRIKE_HALF, 470)
			foot.visible = false
			stomp_timer += delta
			if stomp_timer >= STOMP_TELEGRAPH:
				stomp_phase = 2
				stomp_timer = 0.0
		2:  # 내려찍음 — 발이 바닥에. 이 자리 있으면 죽음
			telegraph.visible = false
			foot.visible = true
			foot.position = Vector2(stomp_x - STRIKE_HALF, 330)
			if absf(player.global_position.x - stomp_x) < STRIKE_HALF:
				_spotted()
				return
			stomp_timer += delta
			if stomp_timer >= STOMP_SLAM:
				stomp_phase = 3
				stomp_timer = 0.0
		3:  # 발 들고 쿨다운 → 아직 발각이면 다시 찍음
			foot.visible = false
			stomp_timer += delta
			if stomp_timer >= STOMP_RECOVER:
				stomp_phase = 0


func _in_hide() -> bool:
	for z in get_tree().get_nodes_in_group("hide"):
		if z is Area2D and z.overlaps_body(player):
			return true
	return false


func _spotted() -> void:
	# 들킴 → 시작점으로 되돌리고 불 리셋 (다시 접근)
	player.position = start_pos
	player.velocity = Vector2.ZERO
	light_state = 0
	light_time = 0.0
	light_on = false
	dark_wait = randf_range(3.0, 6.0)   # 죽은 뒤엔 잠깐 숨 돌릴 시간
	canvas_mod.color = COL_DARK
	_set_human_x(HUMAN_OUT_X)
	alerted = false
	stomp_phase = 0
	stomp_timer = 0.0
	foot.visible = false
	telegraph.visible = false
	vision_cone.visible = false
	spotted_flash = 1.4


func _check_crumb() -> void:
	if not crumb.visible:
		return
	var r := Rect2(crumb.global_position, crumb.size).grow(6.0)
	if r.has_point(player.global_position):
		won = true
		crumb.visible = false


func _update_hint() -> void:
	if won:
		hint.text = "첫 끼니. 살아남았다.   — 제1방 클리어"
		return
	if spotted_flash > 0.0:
		hint.text = "밟혔다!  발을 피해 시야 밖으로 도망쳐야 함"
		return
	if alerted:
		hint.text = "발각! 발(빨간 표시)을 피해 — 시야 밖/그늘/틈으로 도망쳐!"
		return
	if light_state == 1:
		hint.text = "불이 켜진다 — 숨어!  찬장 밑 그늘이나 왼쪽 벽 틈으로"
		return
	if light_on:
		hint.text = "사람이 본다 — 노란 시야 밖에 있어!  그늘/틈으로"
		return
	if player.position.x < 250.0:
		hint.text = "←→ 이동.  칸막이 밑 좁은 틈은 Shift로 웅크려 통과."
		return
	hint.text = "부스러기로.  냉장고 왼쪽 면에 붙어 ↑ 기어오르기."
