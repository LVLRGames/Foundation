class_name MarionetteTerrainSettings
extends Resource

@export_flags_3d_physics var collision_mask: int = 1
@export_range(0.05, 2.0, 0.01) var probe_up: float = 0.55
@export_range(0.05, 3.0, 0.01) var probe_down: float = 1.1
@export_range(0.0, 1.0, 0.01) var maximum_step_height: float = 0.45
@export_range(0.0, 89.0, 1.0) var maximum_slope_degrees: float = 50.0
@export_range(0.0, 80.0, 1.0) var maximum_foot_tilt_degrees: float = 38.0
@export_range(0.0, 1.0, 0.01) var anchor_break_distance: float = 0.42
@export_range(0.0, 1.0, 0.01) var contact_hysteresis: float = 0.08
@export_range(0.1, 40.0, 0.1) var settle_speed: float = 18.0
@export var enabled: bool = true

