// Works out how a line of Markdown changes when you edit it on the page. Only text in, text out, so that
// test/edits_test.js can check it without a browser.

(function (name_of_page) {
  "use strict";

  // Quotes, list markers and indentation before a table row: "> ", "- ", "1. "
  const CONTAINER = /^(?:\s*(?:>|[-*+](?=\s)|\d+[.)](?=\s)))*\s*/;

  // The cells of a table row, each { start, end } of the text between two pipes. Follows markdown-it: a pipe after a
  // backslash belongs to the text, also in code.
  function split_row(line) {
    const container = CONTAINER.exec(line)[0].length;
    const end = line.replace(/\s+$/, "").length;
    const pipes = [];
    for (let i = container; i < end; i++) {
      if (line[i] === "|" && line[i - 1] !== "\\") pipes.push(i);
    }
    const has_first_pipe = pipes[0] === container;
    const has_last_pipe = pipes.length > (has_first_pipe ? 1 : 0) && pipes[pipes.length - 1] === end - 1;
    const borders = (has_first_pipe ? [] : [container - 1]).concat(pipes, has_last_pipe ? [] : [end]);
    const cells = [];
    for (let i = 0; i + 1 < borders.length; i++) cells.push({ start: borders[i] + 1, end: borders[i + 1] });
    return { cells, container, has_first_pipe, has_last_pipe };
  }

  // The Markdown of a cell as you edit it: without "\" before a pipe, and with real line breaks
  function read_cell(line, column) {
    const cell = split_row(line).cells[column];
    if (!cell) return "";
    return line
      .slice(cell.start, cell.end)
      .trim()
      .replace(/\\\|/g, "|")
      .replace(/ *<br *\/?> */gi, "\n");
  }

  function write_cell(line, column, text) {
    const value = text
      .trim()
      .replace(/\r/g, "")
      .replace(/ *\n */g, "<br>")
      .replace(/\|/g, "\\|")
      .replace(/\\$/, "\\ "); // it would join the next pipe
    if (value === "" && read_cell(line, column) === "") return line;
    let row = split_row(line);
    if (!row.has_first_pipe) {
      // Without it, an empty first cell or a text such as "- a" would no longer be a cell
      line = line.slice(0, row.container) + "| " + line.slice(row.container);
      row = split_row(line);
    }
    if (column >= row.cells.length) {
      // Rows may have fewer cells than the table
      line = line.replace(/\s+$/, "") + (row.has_last_pipe ? "" : " |");
      line += "  |".repeat(column - row.cells.length) + " " + value + " |";
      return line;
    }
    const cell = row.cells[column];
    const old = line.slice(cell.start, cell.end);
    const old_text = old.trim();
    // Spaces that line up the columns are used for the longer text
    const before = old_text ? /^\s*/.exec(old)[0] : " ";
    const after_length = old.length - before.length - old_text.length;
    let after = " ".repeat(Math.max(0, after_length));
    if (after_length > 1 || !old_text) {
      after = " ".repeat(Math.max(1, after_length - (value.length - old_text.length)));
    }
    return line.slice(0, cell.start) + before + value + after + line.slice(cell.end);
  }

  // An empty row for below this one. A list marker becomes spaces, a quote stays a quote.
  function empty_row(line, columns) {
    const container = line.slice(0, split_row(line).container).replace(/[^\s>]/g, " ");
    return container + "|" + "  |".repeat(columns);
  }

  // Ticks or unticks the first box of a list item
  function toggle_box(line) {
    return line.replace(/\[([ xX])\]/, (_, mark) => (mark === " " ? "[x]" : "[ ]"));
  }

  // Where a line is after a change of { first, last, lines }
  function move_line(line, change) {
    const added = change.lines.length - (change.last - change.first);
    if (line >= change.last) return line + added;
    return line >= change.first && added !== 0 ? change.first : line;
  }

  // "../a/b.md" as seen from a file, for "/" and "C:/" paths
  function resolve_path(file, link) {
    const is_absolute = /^(\/|[A-Za-z]:[\\/])/.test(link);
    const names = is_absolute ? [] : file.split("/").slice(0, -1);
    for (const part of link.replace(/\\/g, "/").split("/")) {
      if (part === "..") {
        if (names.length > 1) names.pop();
      } else if (part !== "." && (part !== "" || names.length === 0)) names.push(part);
    }
    return names.join("/");
  }

  // The name of a heading in a link, as on GitHub
  function heading_name(text) {
    return text
      .trim()
      .toLowerCase()
      .replace(/[^\p{L}\p{M}\p{N}\p{Pc}\- ]/gu, "")
      .replace(/ /g, "-");
  }

  const edits = { split_row, read_cell, write_cell, empty_row, toggle_box, move_line, resolve_path, heading_name };
  if (typeof module !== "undefined") module.exports = edits;
  else window[name_of_page] = edits;
})("edits");
