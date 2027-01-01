class_name MarionetteMotionIntent
extends RefCounted

var world_anchor := Transform3D.IDENTITY
var pelvis_position := Vector3(0.0, 1.0, 0.0)
var pelvis_rotation := Quaternion.IDENTITY
var chest_rotation := Quaternion.IDENTITY
var look_target := Vector3(0.0, 1.6, -4.0)
var left_foot_position := Vector3(-0.5, 0.0, 0.0)
var right_foot_position := Vector3(0.5, 0.0, 0.0)
var left_foot_rotation := Quaternion.IDENTITY
var right_foot_rotation := Quaternion.IDENTITY
var left_hand_position := Vector3(-0.8, 1.05, 0.0)
var right_hand_position := Vector3(0.8, 1.05, 0.0)
var left_knee_pole := Vector3.FORWARD
var right_knee_pole := Vector3.FORWARD
var left_elbow_pole := Vector3.BACK
var right_elbow_pole := Vector3.BACK
var left_contact: float = 1.0
var right_contact: float = 1.0
var phase: float = 0.0
var gait_blend: float = 0.0
var stride_scale: float = 1.0
var crouch: float = 0.0
var speed: float = 0.0
var velocity := Vector3.ZERO
var acceleration := Vector3.ZERO
var ground_normal := Vector3.UP
var grounded: bool = true
var facing := Vector3.FORWARD
var active_rules := PackedStringArray()

