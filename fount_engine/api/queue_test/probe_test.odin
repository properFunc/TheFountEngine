package queue_test

import "core:math"
import "core:time"
import "core:slice"
import "core:fmt"
import api "fount:fount_engine/api"
import sdl "vendor:sdl3"

Probe :: #config(SPRITE_PROBE, false)
Probe_Count :: 5 when Probe else 3
Probe_Names :: [5]string{"stable", "no_sample", "interpolated", "no_blend", "cpu_uv"}

CPU_Pose :: struct {
	instance: api.Sprite_Instance,
	center, dx: [2]f32,
}

#assert(size_of(CPU_Pose) == 32)

when Probe {
	#assert(ASTC_File != "" && #config(SPRITE_MIX, false))

	probe_pipelines :: proc(device: ^sdl.GPUDevice, base: api.Pipeline, pipes: ^[5]api.Handle) -> bool {
		shaders := [?]api.Shader{
			{code=#load(Dir+"stable_table.vert"), camera=true},
			{code=#load(Dir+"table.vert"), camera=true},
			{code=#load(Dir+"cpu_uv.vert"), camera=true},
			{code=#load(Dir+"stable_color.frag")},
			{code=#load(Dir+"no_sample.frag")},
			{code=#load(Dir+"color.frag")},
			{code=#load(Dir+"cpu_uv.frag")},
		}
		specs: [5]api.Pipeline
		vertices := [5]int{0,0,1,0,2}
		fragments := [5]int{3,4,5,3,6}
		for &spec, i in specs {
			spec = base
			spec.vertex = vertices[i]
			spec.fragment = fragments[i]
		}
		specs[3].blend.enable_blend = false
		return api.create_pipelines_raw(device, shaders[:], specs[:], pipes[:])
	}

	Pack_Source :: struct {
		scale: f32,
		id: u32,
	}

	// Symmetric camera with square pixels and downward screen Y
	emit_cpu_uv :: proc "contextless" (src: Pack_Source, _: int, p: api.Pose_Instance, inside: bool, out: ^CPU_Pose) -> bool {
		if !inside { return false }
		s, c := math.sincos(f32(p.pose.z)*0.0000958738)
		pixels := src.scale/p.depth
		out.instance = {{p.pose.x,p.pose.y}, src.id<<16 | u32(p.pose.z), p.depth}
		out.center = {Mix_Width*0.5+p.pose.x*pixels, Mix_Height*0.5-p.pose.y*pixels}
		out.dx = [2]f32{c,-s}/pixels
		return true
	}

	pack_cpu_uv :: proc "contextless" (frame: ^api.Frame, batch: api.Pose2_Batch, id: int, dst: ^[4]CPU_Pose) -> int {
		scale := frame.camera.projection[1,1]*Mix_Height*0.5
		return api.pack_pose2(frame, batch, dst[:], emit_cpu_uv, Pack_Source{scale,u32(id)})
	}

	emit_plain :: proc "contextless" (id: u32, _: int, p: api.Pose_Instance, inside: bool, out: ^api.Sprite_Instance) -> bool {
		if !inside { return false }
		out^ = {{p.pose.x,p.pose.y}, id<<16 | u32(p.pose.z), p.depth}
		return true
	}

	// Same culling and packing into CPU memory, without SDL calls
	time_pack :: proc(frame: ^api.Frame, poses: ^[100]#soa[4]api.Pose_Instance, count: int) {
		samples: [2][200]time.Duration
		plain: [100][4]api.Sprite_Instance
		transformed: [100][4]CPU_Pose
		for round in 0..<200 {
			for j in 0..<2 {
				mode := (round+j)%2
				start := time.tick_now()
				for &items, i in poses {
					batch := api.Pose2_Batch{poses=items[:count], half_size={0.707107,0.707107}}
					n: int
					if mode == 0 {
						n = api.pack_pose2(frame, batch, plain[i][:], emit_plain, u32(i))
					} else {
						n = pack_cpu_uv(frame, batch, i, &transformed[i])
					}
					assert(n == count)
				}
				samples[mode][round] = time.tick_since(start)
			}
			for &items, i in transformed {
				for item, k in items[:count] {
					assert(item.instance == plain[i][k] && item.dx != {} && item.center != {})
				}
			}
		}
		for &values in samples { slice.sort(values[:]) }
		fmt.println("CPU packing plain", samples[0][100], "with transform", samples[1][100])
	}
}
