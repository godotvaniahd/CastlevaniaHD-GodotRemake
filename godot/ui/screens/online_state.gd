# What the online menu pages remember between visits, like the exe's session record and save singleton (docs/menus/online-play.md, custom-match-create-team.md):
# `session_last` = session +0 (the last page id; the next page's ctor picks its start row from it), `quick_flag` = session +0xe5 (Quick Match search; Custom Match's ctor clears it),
# the Custom Match filters (save singleton +0x4d48 / +0x4d49 / +0x4d4a, written back by the page's dtor 0x82404570; session only, outside the saved block).
class_name OnlineState extends RefCounted
static var session_last := 2
static var quick_flag := false
static var f_hard := -1        # Custom Match Difficulty filter: -1 any, 0 Normal, 1 Hard
static var f_chapter := 0      # Custom Match Chapter filter: 0 any
