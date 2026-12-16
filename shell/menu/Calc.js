.pragma library

// The launcher's calculator (Runner tab), in the shell itself: no process,
// so the result is there with the keystroke. Simple formulas with exactly
// one number as their result, as KRunner offers them:
//
//   2+3*4   (1,5+2)^2   19% of 240   19 % von 240   sqrt(2)   2pi   10/3
//
// + - * / ^ (also × ÷ · − **), brackets, % (a hundredth: "19%" is 0.19;
// "of"/"von" after it multiply; "100 - 10%" is 90), a decimal comma or point, the constants pi
// (π) and e, and the functions sqrt, cbrt, abs, round, floor, ceil, ln, log
// (base 10), log2, exp. A leading or trailing "=" is ignored. Anything else
// (units, equations, a bare number, a word) is no formula: no result.

const FUNCS = {
  sqrt: Math.sqrt, cbrt: Math.cbrt, abs: Math.abs, round: Math.round,
  floor: Math.floor, ceil: Math.ceil, ln: Math.log, log: Math.log10,
  log2: Math.log2, exp: Math.exp
}
const CONSTS = { pi: Math.PI, "π": Math.PI, e: Math.E }

function tokens(text) {
  const out = []
  let i = 0
  while (i < text.length) {
    const ch = text[i]
    if (/\s/.test(ch)) { i++; continue }
    const num = /^(\d+(?:[.,]\d+)?|[.,]\d+)/.exec(text.slice(i))
    if (num) {
      out.push({ t: "num", v: Number(num[1].replace(",", ".")) })
      i += num[1].length
      continue
    }
    const word = /^([a-zäöüπ][a-z0-9äöü]*)/i.exec(text.slice(i))
    if (word) {
      out.push({ t: "id", v: word[1].toLowerCase() })
      i += word[1].length
      continue
    }
    if (text.startsWith("**", i)) { out.push({ t: "op", v: "^" }); i += 2; continue }
    const op = { "+": "+", "-": "-", "−": "-", "*": "*", "×": "*", "·": "*", "/": "/", "÷": "/",
                 "^": "^", "%": "%", "(": "(", ")": ")" }[ch]
    if (!op) return null
    out.push({ t: "op", v: op })
    i++
  }
  return out
}

// Recursive descent over the tokens; `ops` counts what makes it a formula
// (an operator, a percentage or a function), so a bare number is none.
function parse(list) {
  let pos = 0, ops = 0
  const peek = () => list[pos]
  const isOp = (v) => peek() && peek().t === "op" && peek().v === v
  const fail = () => { throw new Error("no formula") }

  function expr() {
    let v = term()
    while (isOp("+") || isOp("-")) {
      const o = list[pos++].v
      const start = pos
      const r = term()
      // "100 - 10%" is 90, as on a calculator: a bare percentage after + or
      // - is a share of what stands before it.
      const share = pos - start === 2 && list[start].t === "num" && list[start + 1].v === "%"
      v = share ? v * (o === "+" ? 1 + r : 1 - r) : o === "+" ? v + r : v - r
      ops++
    }
    return v
  }

  // Also implicit: "2pi", "2(3+4)", "(1+2)(3+4)".
  function term() {
    let v = unary()
    for (;;) {
      if (isOp("*") || isOp("/")) {
        const o = list[pos++].v
        const r = unary()
        v = o === "*" ? v * r : v / r
        ops++
      } else if (peek() && (isOp("(") || peek().t === "id") && !isWord("of")) {
        v = v * unary()
        ops++
      } else return v
    }
  }

  function isWord(w) { return peek() && peek().t === "id" && (w === "of" ? ["of", "von"].includes(peek().v) : peek().v === w) }

  function unary() {
    if (isOp("-")) { pos++; return -unary() }
    if (isOp("+")) { pos++; return unary() }
    return power()
  }

  function power() {
    const b = postfix()
    if (isOp("^")) { pos++; ops++; return Math.pow(b, unary()) }
    return b
  }

  // "19%" is 0.19; "19% of 240" (or "von") multiplies.
  function postfix() {
    let v = primary()
    while (isOp("%")) {
      pos++
      ops++
      v = v / 100
      if (isWord("of")) { pos++; v = v * unary() }
    }
    return v
  }

  function primary() {
    const t = peek()
    if (!t) fail()
    if (t.t === "num") { pos++; return t.v }
    if (isOp("(")) {
      pos++
      const v = expr()
      if (!isOp(")")) fail()
      pos++
      return v
    }
    if (t.t === "id") {
      pos++
      if (CONSTS[t.v] !== undefined) return CONSTS[t.v]
      if (FUNCS[t.v]) { ops++; return FUNCS[t.v](postfix()) }
    }
    fail()
  }

  const v = expr()
  if (pos !== list.length) fail()
  return { value: v, ops: ops }
}

// Twelve significant digits, no trailing zeros, a point as the decimal
// mark (what the clipboard gets).
function format(v) {
  if (Object.is(v, -0)) v = 0
  const a = Math.abs(v)
  if (a !== 0 && (a >= 1e15 || a < 1e-9)) return v.toPrecision(12).replace(/\.?0+e/, "e")
  return String(Number(v.toPrecision(12)))
}

// The result of TEXT as a string, or "" when it is no formula.
function evaluate(text) {
  const t = String(text || "").trim().replace(/^=+\s*/, "").replace(/\s*=+$/, "")
  if (t === "" || !/\d/.test(t) && !/\b(pi|e)\b|π/i.test(t)) return ""
  const list = tokens(t)
  if (!list || !list.length) return ""
  try {
    const r = parse(list)
    if (!r.ops || !isFinite(r.value)) return ""
    return format(r.value)
  } catch (e) {
    return ""
  }
}
