extends Node
class_name GameManager

static var GRID_SIZE: float = 10.0
static var GRID_SUBDIVISIONS: int = 2

static var main: GameManager

func _init() -> void:
	main = self
