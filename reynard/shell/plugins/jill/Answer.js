.pragma library

// Turns what an agent writes, which is Markdown, into blocks the card lays
// out itself. Qt's own Markdown would fetch any picture the text names, so
// nothing of the text reaches it as markup.

const plain = text => text.replace(/!?\[([^\]]*)\]\([^)]*\)/g, "$1").replace(/\*\*|__|`/g, "").trim()

// One line or paragraph as Qt's StyledText: bold and code only, with
// everything else in it shown as written.
function inline(text, codeColor) {
  const code = []
  return text.replace(/\u0000/g, "")
    .replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
    // Code is set aside, so that bold can go around it but not change it.
    .replace(/`([^`\n]+)`/g, (_, words) => `\u0000${code.push(words) - 1}\u0000`)
    .replace(/!?\[([^\]]*)\]\([^)]*\)/g, "$1")
    .replace(/\*\*(\S(?:.*?\S)?)\*\*/g, "<b>$1</b>")
    .replace(/\n/g, "<br>")
    .replace(/\u0000(\d+)\u0000/g, (_, n) => `<font color="${codeColor}">${code[n]}</font>`)
}

const cells = line => line.trim().replace(/^\||\|$/g, "").split("|").map(c => c.trim())

function parse(text) {
  const lines = String(text || "").replace(/\r/g, "").split("\n")
  const blocks = []
  let i = 0
  while (i < lines.length) {
    const line = lines[i]
    if (!line.trim()) {
      i++
    } else if (/^\s*```/.test(line)) {
      const code = []
      for (i++; i < lines.length && !/^\s*```/.test(lines[i]); i++) code.push(lines[i])
      i++
      blocks.push({ kind: "code", text: code.join("\n") })
    } else if (/^\s*#{1,6}\s/.test(line)) {
      blocks.push({ kind: "title", text: plain(line.replace(/^\s*#+\s*/, "")) })
      i++
    } else if (line.includes("|") && /^\s*\|?\s*:?-+:?\s*(\|\s*:?-+:?\s*)+\|?\s*$/.test(lines[i + 1] || "")) {
      const columns = cells(line).length, rows = [cells(line)]
      for (i += 2; i < lines.length && lines[i].includes("|"); i++) rows.push(cells(lines[i]))
      blocks.push({ kind: "table", columns, cells: [].concat(...rows.map(row => Array.from({ length: columns }, (_, n) => row[n] || ""))) })
    } else if (/^\s*([-*•]|\d+[.)])\s+\S/.test(line)) {
      const items = []
      for (; i < lines.length; i++) {
        const item = lines[i].match(/^(\s*)([-*•]|\d+[.)])\s+(.*)$/)
        if (item) items.push({ mark: /\d/.test(item[2]) ? item[2].replace(")", ".") : "•", deep: item[1].length > 1, text: item[3] })
        else if (items.length && /^\s+\S/.test(lines[i])) items[items.length - 1].text += " " + lines[i].trim()
        else break
      }
      // Many short names read best side by side.
      const names = items.length > 3 && items.every(one => one.mark === "•" && !one.deep && plain(one.text).length <= 24)
      blocks.push(names ? { kind: "names", items: items.map(one => plain(one.text)) } : { kind: "list", items })
    } else {
      const words = []
      for (; i < lines.length && lines[i].trim() && (!words.length || !/^\s*(```|#{1,6}\s|([-*•]|\d+[.)])\s+\S)/.test(lines[i])); i++) words.push(lines[i].trim())
      blocks.push({ kind: "text", text: words.join("\n") })
    }
  }
  return blocks
}
