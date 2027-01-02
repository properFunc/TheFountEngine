package fount_api

// Stable counting sort of indices or draw pointers leaves the source and all references intact
group_indices :: proc "contextless" (items: []$T, order: []$U, base := 0) {
	if len(items) == 0 { return }
	if len(items) == 1 {
		when U == int { order[0] = base } else { order[0] = items[0] }
		return
	}
	next: [256]int
	for &item in items { next[item.group] += 1 }
	at := 0
	for &n in next { n, at = at, at + n }
	for &item, i in items {
		when U == int { order[next[item.group]] = base+i } else { order[next[item.group]] = item }
		next[item.group] += 1
	}
}

Block :: struct($T: typeid) {
	group: u8,
	records: []T,
	first: u32,
}

// Each block keeps its original identity and receives its element offset
pack_blocks :: proc "contextless" (blocks: []Block($T), dst: []T, order: []int) -> int {
	if len(order) < len(blocks) { return -1 }
	group_indices(blocks, order)
	at := 0
	for i in order[:len(blocks)] {
		b := &blocks[i]
		if len(b.records) > len(dst)-at { return -1 }
		b.first = u32(at)
		at += copy(dst[at:], b.records)
	}
	return at
}

upload_blocks :: proc "contextless" (
	frame: ^Frame, stream: ^Stream([$N]$T, $Usage), blocks: []Block(T), order: []int,
) -> bool {
	if frame.cmd == nil { return false }
	dst := map_stream(stream)
	if dst == nil { return false }
	count := pack_blocks(blocks, dst[:], order)
	if count < 0 {
		discard_mapping(&stream.storage)
		return false
	}
	return upload_count(stream, frame.cmd, count)
}

// One reorderable span in one pass, with a complete draw template per group
// Vertex uniform zero holds the first record in the shared storage buffer
batch_blocks :: proc "contextless" (
	blocks: []Block($T), templates: []Draw, dst: []T, order: []int, draws: []Draw, base: u32 = 0,
) -> (records, batches: int, ok: bool) {
	records = pack_blocks(blocks, dst, order)
	if records < 0 || u64(base)+u64(records) > u64(max(u32)) { return 0, 0, false }
	last := -1
	for i in order[:len(blocks)] {
		block := &blocks[i]
		block.first += base
		if len(block.records) == 0 { continue }
		key := int(block.group)
		if last != key {
			if key >= len(templates) || batches == len(draws) { return 0, 0, false }
			d := &draws[batches]
			d^ = templates[key]
			if len(d.vertex[0]) != 0 { return 0, 0, false }
			d.batched = true
			d.first = block.first
			d.instances = 0
			d.group = 0
			batches += 1
			last = key
		}
		draws[batches-1].instances += u32(len(block.records))
	}
	return records, batches, true
}

// Each stage owns a distinct writable template slice indexed by block group
// Replace templates with active draws and upload all spans together
write_batches :: proc "contextless" (
	group: ^$Target, stream: ^Stream([$N]$T, $Usage), stages: []Stage, spans: [][]Block(T), scratch: []int = nil,
) -> bool {
	if group.cmd == nil || len(stages) != len(spans) { return false }
	local: [256]int = ---
	order := scratch != nil ? scratch : local[:]
	dst := map_stream(stream)
	if dst == nil { return false }
	defer if stream.mapped { discard_mapping(&stream.storage) }

	at := 0
	for &stage, i in stages {
		if stage.compute != nil { return false }
		// Ascending keys put each output at or before its template
		n, count, ok := batch_blocks(spans[i], stage.draws, dst[at:], order, stage.draws, u32(at))
		if !ok { return false }
		stage.draws = stage.draws[:count]
		for &d in stage.draws {
			if d.storage == nil && (d.resources == nil || d.resources.vertex == {}) {
				d.storage = stream.buffer
			}
		}
		at += n
	}
	_, ok := finish_count(group, &stream.storage, at, N, size_of(T))
	return ok
}
