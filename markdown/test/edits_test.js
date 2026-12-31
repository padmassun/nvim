// node markdown/test/edits_test.js [folder with Markdown files]
// With a folder, it also checks every table cell in it: writing back its own text must not change the line.

const assert = require("assert");
const fs = require("fs");
const path = require("path");
const edits = require("../edits.js");

const { read_cell, write_cell, empty_row, toggle_box, move_line, resolve_path, heading_name } = edits;

// [line, column, new text, expected line]
const writes = [
  ["| Date |  |", 1, "2026-12-31", "| Date | 2026-12-31 |"],
  ["| Date | |", 1, "x", "| Date | x |"],
  ["| Date || c |", 1, "x", "| Date | x | c |"],
  ["|a|b|", 1, "new", "|a|new|"],
  ["| a   | b |", 0, "long", "| long | b |"],
  ["| abc | b |", 0, "a", "| a | b |"],
  ["| abc   | b |", 0, "a", "| a     | b |"],
  ["| a | b |", 1, "", "| a |  |"],
  ["| a | b |", 1, "x | y", "| a | x \\| y |"],
  ["| a \\| b | c |", 1, "d", "| a \\| b | d |"],
  ["| `x \\| y` | c |", 1, "d", "| `x \\| y` | d |"],
  ["| a | b |", 1, "one\ntwo", "| a | one<br>two |"],
  ["| a | b |", 1, "C:\\", "| a | C:\\  |"],
  ["| a |", 2, "x", "| a |  | x |"],
  ["| a", 1, "x", "| a | x |"],
  ["a | b", 0, "", "|  | b"],
  ["| | b |", 0, "", "| | b |"],
  ["| | b |", 0, "x", "| x | b |"],
  ["a | b", 0, "- c", "| - c | b"],
  ["  | a | b |", 0, "θ", "  | θ | b |"],
  ["- | a | b |", 1, "c", "- | a | c |"],
  ["> | a | b |", 1, "c", "> | a | c |"],
  ["| Gcal |  |  ", 1, "0.5 ° µ", "| Gcal | 0.5 ° µ |  "],
];
for (const [line, column, text, expected] of writes) {
  assert.strictEqual(write_cell(line, column, text), expected);
}

assert.strictEqual(read_cell("| a \\| b | c |", 0), "a | b");
assert.strictEqual(read_cell("| one<br>two  <br/>three |", 0), "one\ntwo\nthree");
assert.strictEqual(read_cell("| a |", 3), "");
assert.strictEqual(read_cell("1. | a | b |", 1), "b");

assert.strictEqual(empty_row("| a | b |", 2), "|  |  |");
assert.strictEqual(empty_row("- | a | b |", 2), "  |  |  |");
assert.strictEqual(empty_row("> | a |", 1), "> |  |");

assert.strictEqual(toggle_box("  - [ ] a [ ]"), "  - [x] a [ ]");
assert.strictEqual(toggle_box("1. [X] a"), "1. [ ] a");

assert.strictEqual(move_line(5, { first: 2, last: 2, lines: ["a"] }), 6);
assert.strictEqual(move_line(5, { first: 2, last: 4, lines: [] }), 3);
assert.strictEqual(move_line(5, { first: 5, last: 6, lines: ["a"] }), 5);
assert.strictEqual(move_line(5, { first: 6, last: 7, lines: [] }), 5);
assert.strictEqual(move_line(5, { first: 4, last: 8, lines: ["a"] }), 4);

assert.strictEqual(resolve_path("/a/b/c.md", "../d/e.md"), "/a/d/e.md");
assert.strictEqual(resolve_path("/a/b/c.md", "./images/x.png"), "/a/b/images/x.png");
assert.strictEqual(resolve_path("D:/a/c.md", "..\\e.md"), "D:/e.md");
assert.strictEqual(resolve_path("/a/c.md", "/x/e.md"), "/x/e.md");
assert.strictEqual(resolve_path("/a/c.md", "../../../e.md"), "/e.md");

assert.strictEqual(heading_name("3.3 Record the `values` (θcal)"), "33-record-the-values-θcal");

console.log("edits: all passed");

const folder = process.argv[2];
if (folder) {
  const MarkdownIt = require("../libraries/markdown-it/markdown-it.min.js");
  const markdown = new MarkdownIt({ html: true });
  let cells = 0;
  const wrong = [];
  const check = (file) => {
    const lines = fs.readFileSync(file, "utf8").split(/\r?\n/);
    let row = null;
    let column = 0;
    const tokens = markdown.parse(lines.join("\n"), {});
    tokens.forEach((token, i) => {
      if (token.type === "tr_open") [row, column] = [token.map[0], 0];
      if (token.type !== "td_open" && token.type !== "th_open") return;
      const line = lines[row];
      const cell = edits.split_row(line).cells[column];
      const seen = tokens[i + 1].content;
      const expected = cell ? line.slice(cell.start, cell.end).trim().replace(/\\\|/g, "|") : "";
      const text = read_cell(line, column);
      if (seen !== expected) wrong.push(`${file}:${row + 1} cell ${column}: "${expected}" is shown as "${seen}"`);
      // Line breaks may be written in another way than by the page
      const is_same = write_cell(line, column, text) === line || !cell || /<br/i.test(line.slice(cell.start, cell.end));
      if (!is_same && edits.split_row(line).has_first_pipe) wrong.push(`${file}:${row + 1} cell ${column}: changed`);
      if (read_cell(write_cell(line, column, "a|b\nc"), column) !== "a|b\nc") {
        wrong.push(`${file}:${row + 1} cell ${column}: new text is wrong`);
      }
      column++;
      cells++;
    });
  };
  const visit = (folder_path) => {
    for (const entry of fs.readdirSync(folder_path, { withFileTypes: true })) {
      const full = path.join(folder_path, entry.name);
      if (entry.isDirectory() && !entry.name.startsWith(".") && entry.name !== "node_modules") visit(full);
      else if (entry.isFile() && /\.md$/i.test(entry.name)) check(full);
    }
  };
  visit(folder);
  console.log(`${cells} cells, ${wrong.length} wrong`);
  wrong.slice(0, 20).forEach((message) => console.log(message));
  if (wrong.length) process.exit(1);
}
