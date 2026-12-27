extends Translation
## Shows one side of the project's "Português / English" strings.
## Every Control translates its text through TranslationServer, so labels,
## buttons, dropdown items and tooltips written as "PT / EN" pairs show only
## the active language without per-string tables. Strings that are not a pair
## pass through unchanged.

const SEPARATOR := " / "

## 0 = Portuguese (left side), 1 = English (right side).
var side := 0
## Troca as letras de tecla citadas no texto pelas do jogador (key_binds.gd); vazio com as teclas padrão.
static var fix := Callable()


func _get_message(src_message: StringName, _context: StringName) -> StringName:
	return StringName(_shown(pick(String(src_message), side)))


func _get_plural_message(src_message: StringName, src_plural_message: StringName, n: int, _context: StringName) -> StringName:
	return StringName(_shown(pick(String(src_message if n == 1 else src_plural_message), side)))


static func _shown(text: String) -> String:
	return str(fix.call(text)) if fix.is_valid() else text


## Picks one side of each "PT / EN" pair, line by line. A line with more than
## one separator is treated as "pt parts / en parts" split in the middle.
static func pick(text: String, which: int) -> String:
	if not text.contains(SEPARATOR):
		return text
	var lines := text.split("\n")
	for i in lines.size():
		lines[i] = _pick_line(lines[i], which)
	return "\n".join(lines)


static func _pick_line(line: String, which: int) -> String:
	var parts := line.split(SEPARATOR)
	if parts.size() < 2:
		return line
	if parts.size() % 2 == 0:
		# "a / b / c / d" written as two pairs of halves is rare; split in the middle.
		var half := parts.size() / 2
		var pt := SEPARATOR.join(parts.slice(0, half))
		var en := SEPARATOR.join(parts.slice(half))
		return pt if which == 0 else en
	return parts[0] if which == 0 else parts[parts.size() - 1]
