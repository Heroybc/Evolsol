class_name Rng
extends RefCounted
## 与 HTML 版同构的确定性伪随机源（mulberry32）。
## 同种子 → 同序列，供 Parity 测试分别驱动 JS 与 Godot 并逐字段比对。

var state: int = 0


func seed_value(n: int) -> void:
	var u := n & 0xFFFFFFFF
	state = u if u != 0 else 0x9e3779b9


func next_float() -> float:
	state = (state + 0x6D2B79F5) & 0xFFFFFFFF
	var t: int = state
	t = ((t ^ (t >> 15)) * (1 | t)) & 0xFFFFFFFF
	var add: int = ((t + (((t ^ (t >> 7)) * (61 | t)) & 0xFFFFFFFF)) & 0xFFFFFFFF) ^ t
	t = (add ^ (add >> 14)) & 0xFFFFFFFF
	return float(t) / 4294967296.0


func rand_int(n: int) -> int:
	if n <= 0:
		return 0
	return int(floor(next_float() * float(n)))


## 与 game.js 的 shuffle 同构：复制一份数组，Fisher-Yates 从尾到头。
func shuffled(arr: Array) -> Array:
	var a := arr.duplicate()
	for i in range(a.size() - 1, 0, -1):
		var j := rand_int(i + 1)
		var t: Variant = a[i]
		a[i] = a[j]
		a[j] = t
	return a
