# Static rules of the lobby (chapter masks, Finalize choice, ping bars, refuse texts); moved out of net_session.gd in M10 P4, NetSession keeps forwarding statics with the same names.
extends RefCounted

# Network error texts (exe table 0x82442670, docs/menus/network-error.md "Popup text", CONFIRMED): error code (HRESULT) -> text [category, index]; anything else 16/394.
const EXE_CODES := {
	0x800705b4: [16, 0], 0x800704ca: [16, 556], 0x800704cd: [16, 75], 0x800704d0: [16, 582], 0x800704d3: [16, 0], 0x800704dd: [11, 24],
	0x80070555: [16, 75], 0x80070651: [16, 553], 0x800710e0: [16, 582], 0x80155201: [16, 399], 0x80155202: [16, 582], 0x80155209: [16, 75]}
const DEFAULT_TEXT := [16, 394]   # "Network error."
# our reason keys -> the exe's text ids: disbanded 16/556, kicked 16/553, unreachable 16/582, timeout 16/0, disconnected 16/75 (also the link lost: save bits 3 / 4),
# unsigned 11/24 and unauthorised 16/399 (no Xbox sign-in on PC: unused), lost 16/549 (no code reference found: the closest exe text for a Survival loss, INFERRED use)
const REASONS := {"disbanded": [16, 556], "kicked": [16, 553], "unreachable": [16, 582], "timeout": [16, 0], "disconnected": [16, 75], "unsigned": [11, 24],
	"unauthorised": [16, 399], "lost": [16, 549]}
# Project-specific messages for internet play (NET_SERVER.md).
const OWN_REASONS := {"full": "The team is full.", "started": "The game has already started.", "closed": "The team is closed to new members.",
	"version": "The game versions do not match.", "server": "Unable to reach the matchmaking server.", "nocode": "No team has this code.", "relay": "Unable to connect to the team."}

static func reason_text(reason: String) -> String:
	if REASONS.has(reason):
		return GameText.get_text(REASONS[reason][0], REASONS[reason][1])
	if OWN_REASONS.has(reason):
		return OWN_REASONS[reason]
	return GameText.get_text(DEFAULT_TEXT[0], DEFAULT_TEXT[1])

# the exe's code -> text function 0x82442670
static func code_text(code: int) -> String:
	var t: Array = EXE_CODES.get(code, DEFAULT_TEXT)
	return GameText.get_text(t[0], t[1])

# Unlocked-chapter mask of a save: Normal chapters in the low 32 bits, Hard in the high 32 (the exe's member record +0x10).
static func unlocked_mask(save: SaveData) -> int:
	var m := 0
	for hard in [false, true]:
		if hard and not save.hard_unlocked():
			continue
		for c in LevelRegistry.open_numbers(save, hard):
			m |= 1 << ((c - 1) + (32 if hard else 0))
	return m

static func mask_open(mask: int, chapter: int, hard: bool) -> bool:
	return (mask >> ((chapter - 1) + (32 if hard else 0))) & 1 == 1

# The exe's Finalize loop (0x8240b700, HARD_MODE.md RE 6): [chapter, hard] for the team mask and the host's choice.
# Hard descends through the Hard chapters; when "Hard is open" (Hard ch 1) is closed it falls to Normal from chapter 6 down.
static func finalize_choice(team: int, chapter: int, hard: bool) -> Array:
	var c := maxi(chapter, 1)
	while c >= 1:
		if c == 1:
			if not hard or mask_open(team, 1, true):
				return [1, hard]
			hard = false
			c = 6
			continue
		if mask_open(team, c, hard):
			return [c, hard]
		c -= 1
	return [1, false]

# The team chapter rule: Survival keeps chapter 1 and only drops Hard when Hard is not open to the whole team (docs/menus/multiplayer-lobby.md "Fallback"), Co-op walks down.
static func team_choice(team: int, chapter: int, hard: bool, survival: bool) -> Array:
	return [1, hard and mask_open(team, 1, true)] if survival else finalize_choice(team, chapter, hard)

static func ping_bars(ping_ms: int) -> int:   # 5 - min(ping / 60 ms, 5) (card draw 0x824008a8)
	return 5 - mini(ping_ms / 60, 5)

static func unlocked_chapters(hard := false) -> Array:   # chapter numbers this save has open on that difficulty
	return LevelRegistry.open_numbers(SaveData.current(), hard and SaveData.current().hard_unlocked())
