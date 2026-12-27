class_name DiscoLightTuning
extends RefCounted

## Single tuning table for the disco light system: automatic mode schedule,
## movement timings/speeds, color cadence, brightness and shared palettes.
## All values are in logical venue pixels and seconds.

enum Mode { FLOW, GROOVE, PEAK }
enum MotionKind { ORBIT, SWEEP_HORIZONTAL, SWEEP_DIAGONAL, HOLD }

# --- Automatic mode schedule -------------------------------------------------
const MODE_SEQUENCE: Array[int] = [
	Mode.FLOW, Mode.GROOVE, Mode.FLOW, Mode.PEAK, Mode.FLOW,
]
const MODE_DURATION_MIN: Array[float] = [18.0, 10.0, 8.0, 5.0, 15.0]
const MODE_DURATION_MAX: Array[float] = [24.0, 14.0, 12.0, 7.0, 22.0]
const MODE_TRANSITION_MIN := 1.0
const MODE_TRANSITION_MAX := 1.5
const PALETTE_TRANSITION_MAX := 0.8
const PALETTE_TRANSITION_RATIO := 0.7

# Motion sequence used when Groove picks a new movement model (every 5-7 s).
const GROOVE_MOTION_SEQUENCE: Array[int] = [
	MotionKind.ORBIT,
	MotionKind.SWEEP_DIAGONAL,
	MotionKind.ORBIT,
	MotionKind.SWEEP_HORIZONTAL,
]
# Peak alternates fast orbits and diagonal sweeps every movement cycle.
const PEAK_MOTION_SEQUENCE: Array[int] = [
	MotionKind.ORBIT,
	MotionKind.SWEEP_DIAGONAL,
]

# --- Shared look -------------------------------------------------------------
const COLOR_NAMES: Array[String] = ["red", "green", "blue"]
const SHAPE_NAMES: Array[String] = ["square", "circle", "triangle"]
const TRUE_RGB_COLORS: Array[Color] = [
	Color("#e51a1a"),
	Color("#19b33c"),
	Color("#1a3fe0"),
]
const PEAK_RGB_COLORS: Array[Color] = [
	Color("#ff1212"),
	Color("#08e84a"),
	Color("#123cff"),
]
const WHITE_ACCENT_COLOR := Color("#f2f6ff")
const WHITE_ACCENT_STRENGTH := 0.82

const FLOW_INTENSITY := 0.68
const GROOVE_INTENSITY := 0.80
const PEAK_INTENSITY := 0.90
const INTENSITY_RESPONSE := 3.2
const HOLD_VELOCITY_DAMPING := 11.0
const MOVE_VELOCITY_RESPONSE := 3.2
const FLOW_VELOCITY_RESPONSE := 1.9
const PEAK_VELOCITY_RESPONSE := 5.0
const ORBIT_CAPTURE_GAIN := 2.6

# --- Shape switching ---------------------------------------------------------
const FLOW_SHAPE_INTERVAL_MIN := 2.8
const FLOW_SHAPE_INTERVAL_MAX := 4.5
const GROOVE_SHAPE_INTERVAL_MIN := 1.4
const GROOVE_SHAPE_INTERVAL_MAX := 2.4
const PEAK_SHAPE_INTERVAL_MIN := 1.0
const PEAK_SHAPE_INTERVAL_MAX := 1.8
const SHAPE_PHASE_SPREAD := 0.7

# --- Effect 1: Flow / Ambient ------------------------------------------------
const FLOW_ORBIT_CYCLE_MIN := 5.0
const FLOW_ORBIT_CYCLE_MAX := 7.0
const FLOW_HOLD_MIN := 1.6
const FLOW_HOLD_MAX := 2.6
const FLOW_ORBIT_RX_MIN_RATIO := 0.09
const FLOW_ORBIT_RX_MAX_RATIO := 0.16
const FLOW_ORBIT_RY_MIN_RATIO := 0.08
const FLOW_ORBIT_RY_MAX_RATIO := 0.14
const FLOW_ORBIT_ROTATION_DEG := 32.0
const FLOW_SWEEP_SPEED_MIN := 78.0
const FLOW_SWEEP_SPEED_MAX := 112.0
const FLOW_SWEEP_HORIZONTAL_WEIGHT := 0.16
const FLOW_SWEEP_DIAGONAL_WEIGHT := 0.20
const FLOW_HOLD_WEIGHT := 0.22
const FLOW_COLOR_INTERVAL_MIN := 2.0
const FLOW_COLOR_INTERVAL_MAX := 3.0
const FLOW_COLOR_FADE_MIN := 1.1
const FLOW_COLOR_FADE_MAX := 1.6
const FLOW_PHASE_SPREAD := 1.2

# --- Effect 2: Groove / Dance ------------------------------------------------
const GROOVE_CYCLE_MIN := 2.0
const GROOVE_CYCLE_MAX := 3.0
const GROOVE_PATTERN_MIN := 5.0
const GROOVE_PATTERN_MAX := 7.0
const GROOVE_MOVE_RATIO := 0.72
const GROOVE_ORBIT_RX_MIN_RATIO := 0.07
const GROOVE_ORBIT_RX_MAX_RATIO := 0.11
const GROOVE_ORBIT_RY_MIN_RATIO := 0.06
const GROOVE_ORBIT_RY_MAX_RATIO := 0.10
const GROOVE_ORBIT_ROTATION_DEG := 48.0
const GROOVE_SWEEP_SPEED_MIN := 205.0
const GROOVE_SWEEP_SPEED_MAX := 290.0
const GROOVE_COLOR_STEP_MIN := 0.30
const GROOVE_COLOR_STEP_MAX := 0.50
const GROOVE_COLOR_FADE_MIN := 0.60
const GROOVE_COLOR_FADE_MAX := 0.95

# --- Effect 3: Peak / Disco Drop ---------------------------------------------
const PEAK_CYCLE_MIN := 1.5
const PEAK_CYCLE_MAX := 2.5
const PEAK_MOVE_RATIO := 0.74
const PEAK_ORBIT_RX_MIN_RATIO := 0.09
const PEAK_ORBIT_RX_MAX_RATIO := 0.14
const PEAK_ORBIT_RY_MIN_RATIO := 0.075
const PEAK_ORBIT_RY_MAX_RATIO := 0.12
const PEAK_ORBIT_ROTATION_DEG := 62.0
const PEAK_SWEEP_SPEED_MIN := 340.0
const PEAK_SWEEP_SPEED_MAX := 480.0
const PEAK_COLOR_STEP_MIN := 0.20
const PEAK_COLOR_STEP_MAX := 0.35
const PEAK_COLOR_FADE_MIN := 0.20
const PEAK_COLOR_FADE_MAX := 0.32
const PEAK_WHITE_ACCENT_CHANCE := 0.24
const PEAK_WHITE_ACCENT_COOLDOWN_MIN := 1.8
const PEAK_WHITE_ACCENT_COOLDOWN_MAX := 3.0
const PEAK_WHITE_ACCENT_DURATION_MIN := 0.16
const PEAK_WHITE_ACCENT_DURATION_MAX := 0.28
const PEAK_PULSE_CHANCE := 0.55
const PEAK_PULSE_COOLDOWN_MIN := 0.45
const PEAK_PULSE_COOLDOWN_MAX := 0.75
const PEAK_PULSE_STRENGTH_MIN := 1.22
const PEAK_PULSE_STRENGTH_MAX := 1.42
const PEAK_PULSE_DURATION_MIN := 0.18
const PEAK_PULSE_DURATION_MAX := 0.30
const PEAK_HOLD_ACCENT_PULSE := 1.24
const PEAK_HOLD_ACCENT_DURATION := 0.20
