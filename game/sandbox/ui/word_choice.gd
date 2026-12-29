class_name WordChoice
extends OptionButton
## A dropdown over words of the console: weapons, markers, bots. It asks `source` again now and then, so what a command newly accepts
## turns up by itself.

## The person chose a word. Not emitted by `show_word`.
signal chosen(word: String)

## `func() -> PackedStringArray`
var source: Callable
## Shown for the empty word, which comes first. Without it there is none.
var blank: String = ""

var _words: PackedStringArray = []


func _init(words: Callable, blank_label: String = "") -> void:
	source = words
	blank = blank_label
	fit_to_longest_item = false
	clip_text = true
	item_selected.connect(func(index: int) -> void: chosen.emit(_words[index]))
	refill()


func get_word() -> String:
	return _words[selected] if selected >= 0 and selected < _words.size() else ""


## Selects a word; one that is not in the list is added.
func show_word(word: String) -> void:
	if not _words.has(word):
		_words.append(word)
		add_item(word)
	if get_word() != word or selected < 0:
		select(_words.find(word))


## Picks a word as the person would.
func choose(word: String) -> void:
	show_word(word)
	item_selected.emit(selected)


func refill() -> void:
	var words: PackedStringArray = PackedStringArray([""]) if not blank.is_empty() else PackedStringArray()
	words.append_array(source.call())
	if words == _words or (is_inside_tree() and get_popup().visible):
		return
	var before: String = get_word()
	_words = words
	clear()
	for word: String in words:
		add_item(word if not word.is_empty() else blank)
	if not words.is_empty():
		select(maxi(0, words.find(before)))
