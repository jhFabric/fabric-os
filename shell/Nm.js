// nmcli -t prints fields separated by ":" and escapes ":" and "\" inside a
// field with a backslash. Splits one such line into its fields.
.pragma library

function fields(line) {
  const out = []
  let cur = "", esc = false
  for (const ch of line) {
    if (esc) { cur += ch; esc = false }
    else if (ch === "\\") esc = true
    else if (ch === ":") { out.push(cur); cur = "" }
    else cur += ch
  }
  out.push(cur)
  return out
}

function rows(text) {
  return text.split("\n").filter(l => l !== "").map(fields)
}
