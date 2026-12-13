extends RefCounted
static var english: Translation
static func install():
	if english!=null: return
	english=Translation.new()
	english.locale="en"
	var strings: Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://i18n/en.json"))
	for source in strings: english.add_message(source,strings[source])
	TranslationServer.add_translation(english)
