extends RefCounted
## Жесты героя (колесо эмоций, клавиша R). Только математика поз: сам герой — hero.gd, колесо — emote_wheel.gd.
## Координаты рук — от плеча, «зеркально»: x — наружу, y — вверх, z — вперёд (для левой руки x отражается).
## Руки видно прямо от первого лица: кисти держим перед камерой (z ≈ 0.6 вперёд от плеча).

const IDS := ["wave", "point", "dance", "clap", "shrug", "hug"]
const NAMES := {"wave": "Помахать", "point": "Показать", "dance": "Танец", "clap": "Хлопать", "shrug": "Не знаю", "hug": "Обнять"}
const DUR := {"wave": 2.4, "point": 3.0, "dance": 600.0, "clap": 2.6, "shrug": 2.2, "hug": 3.2}
const HUG_R := 1.8             # обнимаем друга, если он ближе (м)
const HUG_STAND := 0.88        # подходим на такое расстояние

static func valid(id: Variant) -> bool:
	return id is String and id in IDS

static func dur(id: String) -> float:
	return DUR.get(id, 2.0)

static func _mk(h: Vector3, bow: Vector3, palm: Vector3, fing: Vector3, curl: float, shape := []) -> Dictionary:
	return {"on": true, "h": h, "bow": bow, "palm": palm, "fing": fing, "curl": curl, "shape": shape}

## Поза одной руки: side +1 правая, -1 левая; look — куда смотрит игрок (в системе тела, z вперёд);
## fr — торс друга в системе тела (центр груди героя — начало), для объятий.
static func pose(id: String, t: float, side: float, look: Vector3, fr: Vector3) -> Dictionary:
	match id:
		"wave":
			if side > 0.0:
				var s := sin(t * 9.0)
				return _mk(Vector3(-0.08 + s * 0.15, 0.22, 0.62), Vector3(0.25, -0.10, -0.05), Vector3(0, 0, 1), Vector3(s * 0.5, 1.0, 0.2), 0.0)
		"point":
			if side > 0.0:
				var jab := 1.0 + 0.05 * sin(t * 6.0)
				return _mk(look.normalized() * 0.80 * jab, Vector3(0.08, -0.14, 0), Vector3(-0.7, -0.7, 0), look, 1.0, [1.0, 1.0, 0.0, 0.35])
		"dance":
			var b := t * 9.0 + (PI if side < 0.0 else 0.0)
			return _mk(Vector3(0.02 + 0.12 * sin(b * 0.5), 0.20 + 0.22 * sin(b), 0.60), Vector3(0.30, -0.12, 0), Vector3(0, 0.2, 1), Vector3(0, 1, 0.2), 0.3)
		"clap":
			var g := 0.5 + 0.5 * cos(t * 22.0)
			return _mk(Vector3(-0.255 + 0.15 * g, 0.10, 0.60), Vector3(0.30, -0.10, 0.05), Vector3(-1, 0, 0), Vector3(0, 0.5, 1), 0.05)
		"shrug":
			var up := maxf(0.0, sin(t * 5.0)) * 0.05
			return _mk(Vector3(0.10 + 0.03 * sin(t * 8.0), 0.08 + up, 0.62), Vector3(0.35, -0.25, -0.10), Vector3(0, 1, 0.1), Vector3(0.5, 0.2, 1), 0.1)
		"hug":
			var closed := Vector3(fr.x * side - 0.14 - 0.315, fr.y + 0.05, fr.z + 0.05)
			var open := Vector3(0.55, 0.05, 0.62)
			var k := smoothstep(0.35, 0.95, t)
			var sq := 0.02 * sin(t * 7.0) * k
			var h := open.lerp(closed, k) + Vector3(-sq, 0, 0)
			return _mk(h, Vector3(0.35, 0.10, -0.10), Vector3(0, 0, 1).lerp(Vector3(-0.2, 0, 1), k), Vector3(0.3, 0.3, 1).lerp(Vector3(0, 1, 0.3), k), 0.3)
	return {"on": false}

## Тело: [нога Л, нога П, наклон вбок, наклон вперёд (минус — вперёд), подскок (м), поворот головы вбок]
static func body(id: String, t: float) -> Array:
	match id:
		"dance":
			var b := t * 9.0
			return [sin(b) * 0.9, -sin(b) * 0.9, sin(b * 0.5) * 0.16, 0.06 * sin(b), absf(sin(b * 0.5)) * 0.16, sin(b * 0.5) * 0.18]
		"wave":
			return [0.0, 0.0, sin(t * 4.5) * 0.04, 0.0, 0.0, sin(t * 4.5) * 0.1]
		"clap":
			return [0.0, 0.0, 0.0, 0.0, absf(sin(t * 11.0)) * 0.03, 0.0]
		"shrug":
			return [0.0, 0.0, 0.0, 0.05, 0.0, sin(t * 5.0) * 0.12]
		"hug":
			return [0.0, 0.0, 0.0, -0.12 * smoothstep(0.35, 0.95, t), 0.0, 0.0]
		"point":
			return [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	return [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
