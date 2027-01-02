package main

import "core:fmt"
import "core:time"

Position :: [2]f32

Compact_Instance :: struct {
	position: Position,
	angle: Angle,
	flags: u16,
}

Rigid_Instance :: struct {
	position, axis: Position,
}

Affine_Instance :: struct {
	position, axis_x, axis_y: Position,
}

#assert(size_of(Compact_Instance) == 12 && offset_of(Compact_Instance, angle) == 8)
#assert(size_of(Rigid_Instance) == 16 && offset_of(Rigid_Instance, axis) == 8)
#assert(size_of(Affine_Instance) == 24 && offset_of(Affine_Instance, axis_y) == 16)

to_float :: #force_inline proc(x, y: Scalar) -> Position {
	return {f32(x)/one, f32(y)/one}
}

pack_instances :: #force_no_inline proc(dst: []$Instance, bodies: #soa[]$State) {
	assert(len(dst) == len(bodies))

	for index in 0..<len(dst) {
		position := to_float(bodies.x[index], bodies.y[index])
		when Instance == Compact_Instance {
			dst[index] = {position, bodies.z[index], 0}
		} else when State == Pose {
			axis := directions[bodies.z[index]]
			dst[index] = {position, to_float(axis.x, axis.y)}
		} else when State == Rigid {
			dst[index] = {position, to_float(bodies.angle_x[index], bodies.angle_y[index])}
		} else {
			axis_x := to_float(bodies.xx[index], bodies.yx[index])
			axis_y := to_float(bodies.xy[index], bodies.yy[index])
			dst[index] = {position, axis_x, axis_y}
		}
	}
}

check_instances :: proc(data: []$Instance, orbits: #soa[]Orbit, frame: int) {
	assert(len(data) == len(orbits))

	for record, index in data {
		orbit := orbits[index]
		angle := Angle(int(orbit.initial) + frame*int(orbit.velocity))
		axis := directions[angle]
		x := f64(axis.x)/one
		y := f64(axis.y)/one
		radius := f64(orbit.radius)/one
		assert(abs(f64(record.position.x) - (1-radius*x)) < 0.00001)
		assert(abs(f64(record.position.y) - (2-radius*y)) < 0.00001)
		when Instance == Compact_Instance {
			assert(record.angle == angle && record.flags == 0)
		} else when Instance == Rigid_Instance {
			assert(abs(f64(record.axis.x)-x) < 1e-7 && abs(f64(record.axis.y)-y) < 1e-7)
		} else {
			assert(abs(f64(record.axis_x.x)-x) < 1e-7 && abs(f64(record.axis_x.y)-y) < 1e-7)
			assert(abs(f64(record.axis_y.x)+y) < 1e-7 && abs(f64(record.axis_y.y)-x) < 1e-7)
		}
	}
}

measure_instances :: proc($Batch, $Instance: typeid, name: string, orbits: #soa[]Orbit) {
	bodies := make_soa_aligned(Batch, count, 64)
	defer delete(bodies)
	data := make_aligned([]Instance, count, 64)
	defer delete(data)

	reset(bodies, orbits)
	for _ in 0..<warmup_frames {
		advance(bodies, orbits)
		pack_instances(data, bodies)
	}

	reset(bodies, orbits)
	update, pack: [frames]time.Duration
	for frame in 0..<frames {
		start := time.tick_now()
		advance(bodies, orbits)
		updated := time.tick_now()
		pack_instances(data, bodies)
		pack[frame] = time.tick_since(updated)
		update[frame] = time.tick_diff(start, updated)
	}

	check_instances(data, orbits, frames)
	for frame in 0..<frames {
		fmt.printf("%s,%d,%d,%d,%d\n", name, frame+1, size_of(Instance), i64(update[frame]), i64(pack[frame]))
	}
}

benchmark_instances :: proc(orbits: #soa[]Orbit) {
	fmt.println("source,frame,bytes,update_ns,pack_ns")

	// Each layout runs once in each timing slot
	for trial in 0..<4 {
		for slot in 0..<4 {
			switch (trial + slot) % 4 {
			case 0: measure_instances(#soa[]Pose, Compact_Instance, "Pose2", orbits)
			case 1: measure_instances(#soa[]Pose, Rigid_Instance, "Pose2Expanded", orbits)
			case 2: measure_instances(#soa[]Rigid, Rigid_Instance, "Rigid2", orbits)
			case 3: measure_instances(#soa[]Affine, Affine_Instance, "Affine2", orbits)
			}
		}
	}
}
