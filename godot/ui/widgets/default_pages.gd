# Default page pictures of the book (factory tail 0x82417e48, docs/menus/shared-widgets.md section 10, CONFIRMED): left {book00, left_page00, left_page01}, right
# {book01, right_page00, right_page01} (name table 0x821d03e8). Each new page takes one random bit (random stream 0), +1 when it is >= the previous page's index
# (book +0x51a / +0x51b): a random choice among the two pictures the previous page did not use. A fresh book starts at index 0, book ctor 0x82416d10.
class_name DefaultPages extends RefCounted
const NAMES := [["book00", "left_page00", "left_page01"], ["book01", "right_page00", "right_page01"]]

static func index_after(bit: int, last: int) -> int:
	return (bit & 1) + int((bit & 1) >= last)

# [left, right] indexes of the next page from the previous page's pair and one random number per side
static func next_pair(last: Array, rand_left: int, rand_right: int) -> Array:
	return [index_after(rand_left, last[0]), index_after(rand_right, last[1])]

static func name_of(side: int, index: int) -> String:
	return NAMES[side][index]
