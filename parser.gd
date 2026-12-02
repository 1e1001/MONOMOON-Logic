@tool
class_name Parser
extends EditorScript

const ALPHABET = "qwertyuiopasdfghjklzxcvbnmQWERTYUIOPASDFGHJKLZXCVBNM"

enum Tokens {
	Or, And, LeftParen, RightParen, Word
}

@abstract
class AST extends RefCounted:
	pass

class Parenthesis extends AST:
	var contained: AST
	
	func _to_string() -> String:
		return "Paren(%s)" % contained

class Or extends AST:
	var left: AST
	var right: AST
	
	func _to_string() -> String:
		return "Or(left=%s, right=%s)" % [left, right]

class And extends AST:
	var left: AST
	var right: AST
	
	func _to_string() -> String:
		return "And(left=%s, right=%s)" % [left, right]

class Word extends AST:
	var word: String
	
	func _init(w: String) -> void:
		word = w
	
	func _to_string() -> String:
		return "Word(\"%s\")" % word

var _rule: PackedStringArray = []
var _index: int = 0

var stack: Array = []
var result: Array = []

func _run() -> void:
	parse("((True | Porcupines) & (True | Pulleys))")

func parse(rule: String) -> void:
	_rule = rule.split("")
	_index = 0
	result.clear()
	stack.clear()
	_parse()
	print(result)

func _parse() -> void:
	while true:
		if _index >= _rule.size(): break
		
		var c := _rule[_index]
		match c:
			"|":
				stack.append(Tokens.Or)
				_index += 1
			"&":
				stack.append(Tokens.And)
				_index += 1
			"(":
				stack.append(Tokens.LeftParen)
				_index += 1
			")":
				stack.append(Tokens.RightParen)
				_index += 1
			" ":
				_index += 1
			_:
				var s := []
				stack.append(Tokens.Word)
				while _index < _rule.size() and _rule[_index] in ALPHABET:
					s.append(_rule[_index])
					_index += 1
				stack.append("".join(s))
	
	var ast = _parse_ast()
	print(ast)

func _parse_ast() -> AST:
	var token = stack.pop_front()
	
	if token == null:
		assert(false, "stack empty or null token")
		return null
		
	if token == Tokens.Word:
		var w = Word.new(stack.pop_front())
		token = stack.pop_front()
		if token == Tokens.Or:
			var o := Or.new()
			o.left = w
			o.right = _parse_ast()
			return o
		elif token == Tokens.And:
			var a := And.new()
			a.left = w
			a.right = _parse_ast()
			return a
		elif token == Tokens.RightParen:
			return w
		else:
			assert(false, "Invalid syntax (unexpected char %d)" % token)
			return null
	
	if token == Tokens.RightParen:
		assert(false, "Invalid syntax (mismatched parenthesis)")
		return null
	
	if token == Tokens.LeftParen:
		var p := Parenthesis.new()
		p.contained = _parse_ast()
		token = stack.pop_front()
		if token == null or token == Tokens.RightParen: return p
		
		if token == Tokens.Or:
			var o := Or.new()
			o.left = p
			o.right = _parse_ast()
			return o
		
		if token == Tokens.And:
			var a := And.new()
			a.left = p
			a.right = _parse_ast()
			return a
		
		assert(false, "Invalid syntax (unexpected char %d)" % token)
		return null
	
	assert(false, "Invalid syntax (unexpected char %d)" % token)
	return null
