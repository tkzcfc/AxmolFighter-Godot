extends RefCounted

# Slot names are also command names and Session fields. Mesh names are explicit GLB contracts.
const VARIANTS := {
	"outfit": ["Suit0", "Suit1"],
	"weapon": ["Blade0", "Blade1"],
	"collar": ["Collar0", "Collar1"],
	"hair": ["Hair0", "Hair1"],
	"pants": ["Pants0", "Pants1"],
	"boots": ["Boots0", "Boots1"],
}
const ALWAYS := ["Body", "Face", "Gloves"]
const BASE := ["BaseTop", "BaseLegs"]
const REPLACED_BY_BASE := ["outfit", "collar", "pants"]


static func all_parts() -> Array:
	var parts := ALWAYS + BASE
	for variants: Array in VARIANTS.values():
		parts.append_array(variants)
	return parts


static func valid_choice(slot: String, index: int) -> bool:
	return VARIANTS.has(slot) and index >= 0 and index < VARIANTS[slot].size()


static func visible_parts(choices: Dictionary, base_preview: bool) -> Array:
	var shown := ALWAYS.duplicate()
	if base_preview:
		shown.append_array(BASE)
	for slot: String in VARIANTS:
		var index: int = choices[slot]
		if not valid_choice(slot, index):
			push_error("Invalid wardrobe choice for %s: %d" % [slot, index])
			return []
		if not base_preview or slot not in REPLACED_BY_BASE:
			shown.append(VARIANTS[slot][index])
	return shown
