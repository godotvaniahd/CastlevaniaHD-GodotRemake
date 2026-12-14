# Headless test: godot --headless --path godot --script res://tests/ui/book_view_test.gd
# MN-shared-1..4 (docs/menus/shared-widgets.md section 1): book mesh at rest, leaf timing / curve easing / direction remap, page-change linking, riffle.
extends SceneTree
var th := TestHarness.new(self)

func _init() -> void:
	_mesh()
	_leaf()
	_linking()
	_riffle()
	th.finish()

func _mesh() -> void:
	# MN-shared-1: rest shape of the left page (dir 0, t 0) at 1080p
	var l := PageLeaf.new(0)
	var cv := l.curve()
	th.check_near("edge sample x 464", 1168.0 + cv[0].x * 704.0, 464.0, 0.01)
	th.check_near("sample 12 x 1003", 1168.0 + cv[12].x * 704.0, 1003.0, 1.0)
	th.check_near("sample 12 z 41", cv[12].y * 704.0, 41.0, 1.0)
	th.check_near("sample 8 z 31", cv[8].y * 704.0, 31.0, 1.0)
	th.check_eq("spine sample is (0, 0)", cv[16], Vector2.ZERO)
	var top12 := BookView.project(BookView.vertex(cv[12], BookView.TOP_Y)) / BookView.K
	th.check_near("page top vertex 12 -> y 128.4", top12.y, 128.4, 0.3)
	var top8 := BookView.project(BookView.vertex(cv[8], BookView.TOP_Y)) / BookView.K
	th.check_near("page top vertex 8 -> y 132.3", top8.y, 132.3, 0.3)
	var c0 := BookView.project(BookView.vertex(cv[0], BookView.TOP_Y)) / BookView.K
	th.check_near("(464, 144) maps to itself", c0.x + c0.y * 0.0, 464.0, 0.01)
	th.check_near("(464, 144) y", c0.y, 144.0, 0.01)
	var sp := BookView.project(BookView.vertex(cv[16], BookView.TOP_Y)) / BookView.K
	th.check_eq("spine top (1168, 144) maps to itself", sp.round(), Vector2(1168, 144))
	var r := PageLeaf.new(1)
	th.check_eq("rest: one flat quad per half (no curl: the resting page is straight, V 2026-12-14)", [BookView.half_quads(0, l, 0.0).size(), BookView.half_quads(1, r, 0.0).size()], [1, 1])
	var fq: Dictionary = BookView.half_quads(1, r, 0.0)[0]   # the flat quad is a 1:1 blit of the half: corners at z 0 project to themselves
	var fpts: PackedVector2Array = fq.pts
	th.check_eq("flat quad corners 1:1 (720p)", [fpts[0].round(), fpts[2].round()], [(Vector2(1168, 144) * BookView.K).round(), (Vector2(1872, 1040) * BookView.K).round()])
	th.check_eq("hidden halves: left at t 1, right at t 0", [BookView.half_hidden(0, PageLeaf.new(1)), BookView.half_hidden(1, PageLeaf.new(0))], [true, true])
	var arc := PageLeaf.arc_params()
	th.check_near("arc table sample 1", arc[1], 0.0604, 0.0005)
	th.check_near("arc table sample 8", arc[8], 0.3938, 0.0005)
	th.check_near("arc table sample 15", arc[15], 0.8149, 0.0005)

func _leaf() -> void:
	# MN-shared-2
	var l := PageLeaf.new(1)
	l.change_dir(0)
	th.check_near("dir 1 at rest -> dir 0 restarts at t 0.99", l.t, 0.99, 0.0001)
	var n := 0
	while l.t > 0.0:
		l.advance(1.0 / 60.0)
		n += 1
	th.check_near("dir 0 leaf from t 0.99 reaches 0 after 0.792 s", n / 60.0, 0.8, 0.02)
	var l2 := PageLeaf.new(1)
	l2.change_dir(0)
	l2.advance(0.0)
	var acc := 0.0
	var steps := 0
	while l2.t > 0.0:
		var dt := 0.792 / 1000.0
		l2.advance(dt)
		acc += dt
		steps += 1
	th.check_near("exact 0.792 s (0.99 / 1.25)", acc, 0.792, 0.002)
	# tau 0.25 target edge before smoothing
	var tg := PageLeaf.targets(0.25, true)
	th.check_near("tau 0.25 target edge x", 1168.0 + tg[0].x * 704.0, 745.6, 0.01)
	th.check_near("tau 0.25 target edge z", tg[0].y * 704.0, 211.2, 0.01)
	# points ease 0.4 per 60 Hz frame
	var e := PageLeaf.new(1)
	e.change_dir(0)
	var before: Vector2 = e.pts[0]
	var goal: Vector2 = PageLeaf.targets(1.0 - (0.99 - 1.25 / 60.0), true)[0]
	e.advance(1.0 / 60.0)
	th.check_near("edge point moves 0.4 of the way in one frame", before.distance_to(e.pts[0]), before.distance_to(goal) * 0.4, 0.0005)
	th.check_near("tau after one frame", e.tau(), 1.0 - (0.99 - 1.25 / 60.0), 0.0001)
	# direction remap
	var a := PageLeaf.new(0)
	a.change_dir(1)
	th.check_near("rest dir 0 -> 1 restarts at t 0.01", a.t, 0.01, 0.0001)
	var m := PageLeaf.new(1)
	m.t = 0.5
	m.change_dir(0)   # u = 0.5 < 0.7 -> r 0.01
	th.check_near("mid-turn 1 -> 0: u 0.5 -> t 0.99", m.t, 0.99, 0.0001)
	m = PageLeaf.new(1)
	m.t = 0.2   # u = 0.8 -> 0.8 / 3 - 0.2
	m.change_dir(0)
	th.check_near("u 0.8 -> r 0.0667", 1.0 - m.t, 0.8 / 3.0 - 0.2, 0.0001)
	m = PageLeaf.new(1)
	m.t = 0.075   # u = 0.925 -> 3u - 2.6
	m.change_dir(0)
	th.check_near("u 0.925 -> r 0.175", 1.0 - m.t, 0.175, 0.0001)
	m = PageLeaf.new(1)
	m.t = 0.02   # u = 0.98 -> 0.28
	m.change_dir(0)
	th.check_near("u 0.98 -> r 0.28", 1.0 - m.t, 0.28, 0.0001)

func _linking() -> void:
	# MN-shared-3: forward change from a page at rest
	var tex_a := PlaceholderTexture2D.new()
	var tex_b := PlaceholderTexture2D.new()
	var v := BookView.new()
	v.open(tex_a, null, false)
	th.check_eq("fresh forward: left leaf t 0.99 dir 0, right flat", [v.current().l.t, v.current().l.dir, v.current().r.t, v.current().r.dir], [0.99, 0, 1.0, 1])
	var v1 := BookView.new()
	v1.open(tex_a, null, true)
	th.check_eq("fresh backward: left flat, right leaf t 0.01 dir 1", [v1.current().l.t, v1.current().r.t, v1.current().r.dir], [0.0, 0.01, 1])
	var p := BookView.new()
	p.open(tex_a, null, false)
	p.pages[0].l.t = 0.0
	p.pages[0].r.t = 1.0
	p.pages[0].r.dir = 1
	var snap := p.snapshot(tex_a)
	var q := BookView.new()
	q.open(tex_b, snap, false)
	th.check_eq("forward: old + new page, old bias -1", [q.pages.size(), q.pages[0].bias], [2, -1.0])
	th.check_eq("new left half shares the old right leaf", q.current().l == snap.r, true)
	th.check_eq("old right leaf starts turning left (t 0.99, dir 0)", [snap.r.t, snap.r.dir], [0.99, 0])
	th.check_eq("new right half is a fresh flat leaf", [q.current().r.t, q.current().r.dir], [1.0, 1])
	# old right page is visible on the turning leaf first, then the new left page after the edge passes the spine
	var seen_old := _visible_tex(q, 0.01)
	var seen_new := false
	var edge_old_gone := -1.0
	for i in 60:
		q.step(1.0 / 60.0)
		var t := float(i + 1) / 60.0
		if edge_old_gone < 0.0 and not _right_half_drawn(q, 0, tex_a):
			edge_old_gone = t
	th.check_near("old right half drops out once the leaf passes the spine (~0.3..0.5 s)", edge_old_gone, 0.4, 0.15)
	th.check_eq("old page removed when its leaves rest", [q.pages.size(), q.current().tex == tex_b], [1, true])
	th.check_eq("seen old page at start", seen_old, true)
	seen_new = _left_half_drawn(q, 0, tex_b)
	th.check_eq("new left page shown after the turn", seen_new, true)
	# backward: mirror
	var b := BookView.new()
	b.open(tex_a, null, false)
	b.pages[0].l.t = 0.0
	b.pages[0].r.t = 1.0
	b.pages[0].r.dir = 1
	var s2 := b.snapshot(tex_a)
	var bb := BookView.new()
	bb.open(tex_b, s2, true)
	th.check_eq("backward: new right half shares the old left leaf, restarted t 0.01 dir 1", [bb.current().r == s2.l, s2.l.t, s2.l.dir], [true, 0.01, 1])
	th.check_eq("backward: new left half = fresh flat-left leaf", [bb.current().l.t, bb.current().l.dir], [0.0, 0])
	# content hidden between 0.2 and 0.8
	var h := BookView.new()
	h.open(tex_a, null, false)
	th.check_eq("PS3-results-3: hidden at once on a fresh forward open (left leaf t 0.99 dir 0)", h.content_hidden(), true)
	h.step(0.3)
	th.check_eq("hidden at t 0.615", h.content_hidden(), true)
	h.step(0.6)
	th.check_eq("visible after the turn", h.content_hidden(), false)
	var cl: Dictionary = h.current()
	cl.l.t = 0.19
	cl.l.dir = 0
	th.check_eq("PS3-results-3: left leaf t 0.19 dir 0 visible", h.content_hidden(), false)
	cl.l.t = 0.2
	th.check_eq("PS3-results-3: left leaf t 0.2 dir 0 hidden", h.content_hidden(), true)
	cl.l.t = 0.0
	cl.r.dir = 1
	cl.r.t = 0.01
	th.check_eq("PS3-results-3: backward flip right leaf t 0.01 dir 1 hidden", h.content_hidden(), true)
	cl.r.t = 0.81
	th.check_eq("PS3-results-3: right leaf t 0.81 dir 1 visible", h.content_hidden(), false)
	cl.r.t = 1.0
	th.check_eq("PS3-results-3: resting page visible", h.content_hidden(), false)
	# sort key (w x 3000 + bias + max z)
	var lf := PageLeaf.new(0)
	lf.t = 0.425   # side 0: c 0.85, e 0 -> w 0.5
	th.check_near("sort key side 0", BookView.sort_key(0, lf, -1.0, 10.0), 0.5 * 3000.0 - 1.0 + 10.0, 0.001)
	lf.t = 0.575   # side 1: c 0.15, e 1 -> w (0.575 - 1) / (0.15 - 1) = 0.5
	th.check_near("sort key side 1", BookView.sort_key(1, lf, 0.0, 0.0), 1500.0, 0.001)

func _visible_tex(v: BookView, _t: float) -> bool:
	return _right_half_drawn(v, 0, v.pages[0].tex) if v.pages.size() > 1 else false

# does the right half of page entry i get any quad drawn (not culled / hidden)?
func _right_half_drawn(v: BookView, i: int, _tex) -> bool:
	if i >= v.pages.size():
		return false
	var e: Dictionary = v.pages[i]
	return BookView.half_quads(1, e.r, e.bias).size() > 0

func _left_half_drawn(v: BookView, i: int, _tex) -> bool:
	var e: Dictionary = v.pages[i]
	return BookView.half_quads(0, e.l, e.bias).size() > 0

func _riffle() -> void:
	# MN-shared-4
	var rf := PageRiffle.new()
	var ses := [0]
	rf.se.connect(func(k): ses[0] += 1 if k == 6 else 0)
	var fin: Array = []
	rf.finished.connect(func(id, bk): fin.append([id, bk]))
	rf.next_id = 7
	var t := 0.0
	var done_at := -1.0
	while t < 1.5 and not rf.done:
		t += 1.0 / 60.0
		rf.step(1.0 / 60.0, t >= PageRiffle.READY_TIME)
		if rf.done:
			done_at = t
	th.check_near("base riffle finishes at the first period end after 0.75 s (~0.8 s)", done_at, 0.8, 0.02)
	th.check_eq("8 SEs, the stopping period end included", ses[0], 8)
	th.check_eq("next page requested once, forward", fin, [[7, false]])
	th.check_eq("period 0.1 s", PageRiffle.new().period(), 0.1)
	th.check_eq("loading period 0.15 s", (func():
		var r := PageRiffle.new()
		r.factor = 1.2
		return snappedf(r.period(), 0.0001)).call(), 0.15)
	# loading: 0.5 s = 3 leaves started, 3 SEs
	var lr := PageRiffle.new()
	lr.factor = 1.2
	var n := [0]
	lr.se.connect(func(_k): n[0] += 1)
	for i in 30:
		lr.step(1.0 / 60.0, false)
	th.check_eq("loading 0.5 s: 3 leaves started, 3 SEs", [lr.started, n[0]], [3, 3])
	th.check_eq("a started leaf is dir 0, turning left (t < 0.99 after frames)", lr.leaves[0].dir, 0)
	# at most 8 leaves live (ring of 8); a leaf goes inactive when its turn ends
	for i in 120:
		lr.step(1.0 / 60.0, false)
	th.check_eq("ring of 8: no more than 8 active", lr.active_count() <= 8, true)
	th.check_eq("not done without a stop request", lr.done, false)
