#+build !freestanding
package fount_api

import "core:testing"

@(test)
packed_offsets :: proc(t: ^testing.T) {
	src := [5]u32{10,11,20,30,31}
	blocks := [?]Block(u32){
		{group = 255, records = src[:2]},
		{group = 1, records = src[2:3]},
		{group = 255, records = src[3:]},
	}
	dst: [5]u32
	order: [3]int
	testing.expect_value(t, pack_blocks(blocks[:], dst[:], order[:]), 5)
	testing.expect(t, dst == [5]u32{20,10,11,30,31})
	testing.expect(t, blocks[0].first == 1 && blocks[1].first == 0 && blocks[2].first == 3)
	testing.expect_value(t, pack_blocks(blocks[:], dst[:4], order[:]), -1)
	testing.expect_value(t, pack_blocks(blocks[:], dst[:], order[:2]), -1)
}

@(test)
instance_ranges :: proc(t: ^testing.T) {
	blocks := [?]Block(u32){
		{group=1, records={5,9}}, {group=0, records={2}}, {group=1, records={7}}, {group=2},
	}
	templates := [?]Draw{{vertices=3}, {vertices=6}}
	dst: [4]u32
	order: [4]int
	draws: [2]Draw
	n, count, ok := batch_blocks(blocks[:], templates[:], dst[:], order[:], draws[:], 8)
	testing.expect(t, ok && n == 4 && count == 2)
	testing.expect(t, dst == [4]u32{2,5,9,7})
	testing.expect(t, draws[0].instances == 1 && draws[0].vertices == 3)
	testing.expect(t, draws[1].instances == 3 && draws[1].vertices == 6)
	testing.expect(t, blocks[1].first == 8 && blocks[0].first == 9 && blocks[2].first == 11)
	testing.expect(t, draws[1].batched && draws[1].first == 9)
	_, _, short := batch_blocks(blocks[:], templates[:], dst[:], order[:], draws[:1])
	_, _, missing := batch_blocks(blocks[:], templates[:1], dst[:], order[:], draws[:])
	testing.expect(t, !short && !missing)
}

@(test)
draw_defaults :: proc(t: ^testing.T) {
	stage := render(nil, {draw(nil, 3), draw(nil, 6, 0)})
	testing.expect(t, stage.load == .CLEAR && stage.depth_load == .CLEAR && stage.depth_store == .STORE)
	testing.expect(t, stage.draws[0].instances == 1 && stage.draws[1].instances == 0)
}
