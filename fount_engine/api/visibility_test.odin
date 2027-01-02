#+build !freestanding
package fount_api

import "core:testing"

@(test)
frustum_edges :: proc(t: ^testing.T) {
	view := Frustum{{1, 0.5}, 1, 10}
	testing.expect(t, visible(view, {2.5, -1.5}, {0.5, 0.5}, 2))
	testing.expect(t, !visible(view, {-2.6, 0}, {0.5, 0.5}, 2))
	testing.expect(t, !visible(view, {0, 1.6}, {0.5, 0.5}, 2))
	testing.expect(t, visible(view, {0, 1.6}, {0.5, 0.5}, 4))
	testing.expect(t, !visible(view, {}, {}, -1))
	testing.expect(t, !visible(view, {}, {}, 11))
	testing.expect(t, visible(view, {1, 0}, {}, 0.75, 0.25))
	testing.expect(t, visible(view, {10, 0}, {}, 10.5, 0.5))
	testing.expect(t, !visible(view, {10.1, 0}, {}, 10.5, 1))
}
