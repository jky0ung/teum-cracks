extends CharacterBody2D
## 틈 / CRACKS — 바퀴 조작
## ←→↑↓ 이동 / 'climb' 그룹 구역(가구 면)에서 ↑↓로 기어오르기 / Shift = 웅크리기(납작)
##
## 일반화: 어느 가구든 'climb' 그룹 Area2D를 면에 붙이면 동일하게 타짐.
##         윗면에 올라서려면 그 위에 one-way StaticBody 발판을 두면 됨 (냉장고와 동일).
##         올라타기 판정은 "그 구역의 꼭대기 근처"라 가구 높이와 무관하게 작동.

const WALK_SPEED := 130.0
const CLIMB_SPEED := 95.0
const GRAVITY := 1000.0
const W := 26.0
const H_NORMAL := 22.0
const H_SQUEEZE := 9.0
const CLIMB_VERTICAL_ONLY := true   # true면 기어오를 때 좌우 잠금(위아래만)
const MOUNT_MARGIN := 22.0          # 기어오르기 구역 꼭대기 이만큼 근처면 좌우 풀림(올라타기)

@onready var col: CollisionShape2D = $Col
@onready var vis: ColorRect = $Vis

var squeezing := false


func _physics_process(delta: float) -> void:
	var dx := Input.get_axis("ui_left", "ui_right")
	var dy := Input.get_axis("ui_up", "ui_down")

	# 웅크리기: 충돌 + 보이는 네모 높이를 줄임
	squeezing = Input.is_key_pressed(KEY_SHIFT)
	var h := H_SQUEEZE if squeezing else H_NORMAL
	(col.shape as RectangleShape2D).size = Vector2(W, h)
	vis.size = Vector2(W, h)
	vis.position = Vector2(-W * 0.5, -h * 0.5)

	# 기어오르기 구역 안 + (위아래 입력 중이거나 공중)일 때만 climb.
	# 바닥에 가만히/좌우면 걷기 → 가구 밑에서도 좌우 이동 됨.
	var zone := _climb_zone()
	var want_climb: bool = zone != null and (dy != 0.0 or not is_on_floor())
	if want_climb:
		# 벽에선 좌우 잠금. 단 그 구역 꼭대기 근처로 오르면 좌우 풀어 발판에 올라타게.
		var near_top: bool = global_position.y < _zone_top(zone) + MOUNT_MARGIN
		var lock_h: bool = CLIMB_VERTICAL_ONLY and not near_top
		velocity.x = 0.0 if lock_h else dx * CLIMB_SPEED
		velocity.y = dy * CLIMB_SPEED
	else:
		velocity.x = dx * WALK_SPEED
		velocity.y += GRAVITY * delta

	move_and_slide()


# 지금 겹친 'climb' 구역(없으면 null). 어느 가구든 동일 적용.
func _climb_zone() -> Area2D:
	for z in get_tree().get_nodes_in_group("climb"):
		if z is Area2D and z.overlaps_body(self):
			return z
	return null


# 그 구역의 월드 좌표 윗변 y (구역 높이/위치와 무관하게 계산)
func _zone_top(zone: Area2D) -> float:
	for c in zone.get_children():
		if c is CollisionShape2D and c.shape is RectangleShape2D:
			return c.global_position.y - (c.shape as RectangleShape2D).size.y * 0.5
	return zone.global_position.y


func is_squeezing() -> bool:
	return squeezing
