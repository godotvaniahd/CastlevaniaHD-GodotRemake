# Dracula form 3 shots (docs/enemies/DRA3.md "RE pass 4"). Index of the shot classes (each built from its exe class, one file each, pass 4 2026-11-10):
#   DraculaWeb / DraculaWebCopy (dracula_web*.gd)   S3 claw web 0x824c6690 + flying copy: triangle region, additive triangle, copies every 0.5 s
#   DraculaCharm / DraculaHeart                     S6 charm ring 0x824c49d8 of 16 p_asyu hearts (grab 15 s)
#   DraculaRayFan                                   S8 ray fan 0x824bbdb8: 15 rays over 8 steps + warning lines
#   DraculaMegiddo                                  S7 Demonic Megiddo (union object 0x8251ddb8): dome + three circle regions
#   DraculaThor                                     S9 Hard Thor's Hammer (union object 0x8254b470) + its lightning bolts
#   DraculaGust                                     S4 / S5 wing gust effect 0x8228dbd0 (no box)
# Rule 9 (SHOT_FLAGS.md scan + pass 4 per class): NONE is breakable (no bit-8 writer, no HP, only the base hit slots); only the charm ring and its hearts look at the owner; the other shots outlive DRA3 and end by their own clocks (2026-12-25).
class_name DraculaShots extends RefCounted

static func gone(boss) -> bool:
	return boss == null or not is_instance_valid(boss) or boss.get("removed") == true
