package main

import "core:fmt"
import "core:math"
import "core:time"

count :: 200_000
frames :: 10
warmup_frames :: #config(WARMUP_FRAMES, 10)

check_frame :: proc(bodies: #soa[]$State, orbits: #soa[]Orbit, frame: int) -> f64 {
	worst: f64
	for body, index in bodies {
		orbit := orbits[index]
		expected := int(orbit.initial) + frame*int(orbit.velocity)
		sine, cosine := math.sincos(f64(expected)*2*math.PI/turns)
		facing: Vector
		when State == Pose {
			assert(body.z == Angle(expected))
			facing = directions[body.z]
		} else when State == Rigid {
			facing = {body.angle_x, body.angle_y}
		} else {
			assert(body.xy == -body.yx && body.yy == body.xx)
			facing = {body.xx, body.yx}
		}
		assert(abs(f64(facing.x)/one - cosine) < 1e-8)
		assert(abs(f64(facing.y)/one - sine) < 1e-8)
		error_x := (f64(center.x-body.x) - f64(orbit.radius)*cosine)/one
		error_y := (f64(center.y-body.y) - f64(orbit.radius)*sine)/one
		worst = max(worst, math.sqrt(error_x*error_x + error_y*error_y))
	}
	assert(worst < 1e-6)
	return worst
}

run :: proc($Batch: typeid, name: string, orbits: #soa[]Orbit) {
	bodies := make_soa_aligned(Batch, count, 64)
	defer delete(bodies)
	reset(bodies, orbits)
	for _ in 0..<warmup_frames {
		advance(bodies, orbits)
	}

	reset(bodies, orbits)
	samples: [frames]time.Duration
	for &sample in samples {
		start := time.tick_now()
		advance(bodies, orbits)
		sample = time.tick_since(start)
	}

	// Replay intermediate frames outside the timed loop
	worst_error := check_frame(bodies, orbits, frames)
	reset(bodies, orbits)
	for elapsed, index in samples {
		worst_error = max(worst_error, check_frame(bodies, orbits, index))
		advance(bodies, orbits)
		fmt.printf("%s,%d,%d\n", name, index+1, i64(elapsed))
	}
	fmt.eprintln(name, "max position error", worst_error)
}

main :: proc() {
	orbits := make_soa_aligned(#soa[]Orbit, count, 64)
	defer delete(orbits)
	initialize(orbits)
	when #config(GPU_PREP, false) {
		benchmark_instances(orbits)
		return
	}

	wraps := 0
	for orbit in orbits {
		final := int(orbit.initial) + frames*int(orbit.velocity)
		if final < 0 || final >= turns {
			wraps += 1
		}
	}
	fmt.eprintln("Angle wraps", wraps)
	fmt.println("type,frame,ns")
	run(#soa[]Pose, "Pose2", orbits)
	run(#soa[]Rigid, "Rigid2", orbits)
	run(#soa[]Affine, "Affine2", orbits)
}
