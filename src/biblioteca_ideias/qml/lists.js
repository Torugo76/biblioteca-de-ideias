.pragma library

// Enter em uma lista: devolve {start, end, insert} ou null para o Enter normal.
// Marcadores: "-", "*", "+", "1." ou "1)", com ou sem caixa de checklist.
function enter(text, cursor) {
    var start = text.lastIndexOf("\n", cursor - 1) + 1
    var end = text.indexOf("\n", cursor)
    if (end < 0) end = text.length
    var line = text.substring(start, end)
    var match = /^(\s*)([-*+]|\d+[.)])( \[[ xX]\])?( +|$)(.*)$/.exec(line)
    if (!match) return null
    var prefix = match[0].length - match[5].length
    if (cursor - start < prefix) return null
    // Dentro de bloco de código o marcador é só texto.
    var fences = text.substring(0, start).match(/^\s*```/gm)
    if (fences && fences.length % 2 === 1) return null
    // Item vazio encerra a lista.
    if (match[5].trim() === "") return { start: start, end: end, insert: "" }
    var marker = match[2]
    var number = parseInt(marker, 10)
    if (!isNaN(number)) marker = (number + 1) + marker.slice(-1)
    return {
        start: cursor, end: cursor,
        insert: "\n" + match[1] + marker + (match[3] ? " [ ]" : "") + " "
    }
}
