package controls

import sdl "vendor:sdl3"
import controls_data "data"
import application_data "fount:fount_android/application/data"

// Tap areas include all four edges in normalized window coordinates
@(export, link_name = "fount_android_tapped")
tapped :: proc "contextless" (event: application_data.Event, area: controls_data.Area) -> bool {
	p := event.position
	return event.kind == .Tap &&
	       p.x >= area.min.x && p.x <= area.max.x &&
	       p.y >= area.min.y && p.y <= area.max.y
}

// Only the first finger owns the gesture until release or cancellation
translate :: proc "contextless" (touch: ^controls_data.Touch, #by_ptr raw: sdl.Event) -> application_data.Event {
	finger := raw.tfinger

	#partial switch raw.type {
	case .FINGER_DOWN:
		if !touch.active {
			touch^ = {
				active = true,
				device = finger.touchID,
				finger = finger.fingerID,
				start = {finger.x, finger.y},
			}
		}
		return {}
	case .WINDOW_FOCUS_LOST:
		if !touch.active { return {} }
	case .FINGER_MOTION, .FINGER_UP, .FINGER_CANCELED:
		if !touch.active || touch.device != finger.touchID || touch.finger != finger.fingerID {
			return {}
		}
	case:
		return {}
	}

	start := touch.start
	if raw.type == .WINDOW_FOCUS_LOST || raw.type == .FINGER_CANCELED {
		touch^ = {}
		return {kind = .Cancel, start = start}
	}

	point := controls_data.Point{finger.x, finger.y}
	delta := point - start

	// Returning to the start cannot turn a drag back into a tap
	if max(abs(delta.x), abs(delta.y)) >= 0.01 {
		touch.dragging = true
	}

	if raw.type == .FINGER_MOTION {
		if !touch.dragging { return {} }
		return {kind = .Drag, start = start, position = point}
	}

	kind := touch.dragging ? application_data.Event_Kind.Drag_End : application_data.Event_Kind.Tap
	touch^ = {}
	return {kind = kind, start = start, position = point}
}
