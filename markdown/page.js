// The page of <Leader>m (lua/user/markdown_page.lua): shows a Markdown file of Neovim, and sends your edits to it.
// draw.js makes the elements, edits.js works out the new lines. Neovim answers each edit with the changed lines, as it
// also does for what you type there, and only then the text here changes.

(function () {
  "use strict";

  const { read_cell, write_cell, empty_row, toggle_box, move_line, resolve_path, heading_name } = window.edits;
  const { draw, draw_cell, draw_diagrams, load } = window.draw;
  const get = (id) => document.getElementById("page-" + id);
  const text_box = get("text");
  const list = (value) => (Array.isArray(value) ? value : []); // Lua sends an empty list as {}

  const state = {
    folder: "", // of the file tree
    file: "",
    copy_name: "",
    must_ask: true, // whether to change this file or a copy
    lines: [],
    version: 0,
    blocks: [], // { first, html, element }
    unsaved: [], // files
    is_connected: false,
  };

  // The text box that you type in, or null:
  //   kind       "cell", with a column, or "text", with a count of lines
  //   line       in the file. It moves along with changes above it, see "moving".
  //   original   the text at the start: a string for a cell, a list of lines for text
  //   file, block, element, area
  let field = null;

  // Everything with a "line" that has to stay at its place in the text while lines are added or deleted above it
  const moving = new Set();

  ////////////////////////////////////////////////////////////// Neovim

  async function ask_neovim(path, options) {
    let answer;
    try {
      answer = await fetch(path, options);
    } catch {
      throw new Error("Neovim does not answer. Was it closed?");
    }
    if (!answer.ok) throw new Error(await answer.text());
    return answer.json();
  }

  const post = (action, data) => ask_neovim(action, { method: "POST", body: JSON.stringify(data) });
  const address_of = (name, values) => `${name}?${new URLSearchParams(values)}`;

  let updates = null;
  let waiting = []; // { version, resolve } for edits that are not on the page yet

  function connect() {
    if (updates) updates.close();
    updates = new EventSource(address_of("updates", { file: state.file }));
    updates.onopen = () => set_connected(true);
    updates.onerror = () => set_connected(false); // the browser tries again by itself
    updates.onmessage = (event) => receive(JSON.parse(event.data));
  }

  function set_connected(is_connected) {
    state.is_connected = is_connected;
    show_state();
  }

  function receive(message) {
    if (message.kind === "text") {
      state.lines = list(message.lines);
      state.must_ask = message.must_ask;
      state.version = message.version;
      if (field) field.block.is_moved = true;
      show_text();
    } else if (message.kind === "changes") {
      const changes = list(message.changes);
      if (state.version + changes.length !== message.version) return connect(); // missed one: get the whole text
      changes.forEach(apply_change);
      state.version = message.version;
      show_text();
    } else if (message.kind === "cursor") {
      follow_cursor(message.line);
    } else if (message.kind === "unsaved") {
      state.unsaved = list(message.paths);
      show_state();
    }
    waiting = waiting.filter(({ version, resolve }) => state.version < version || resolve());
  }

  function apply_change(change) {
    change.lines = list(change.lines);
    const before = state.lines.slice(0, change.first);
    state.lines = before.concat(change.lines, state.lines.slice(change.last));
    if (change.lines.length !== change.last - change.first && field) {
      const next = state.blocks[state.blocks.indexOf(field.block) + 1];
      const is_inside = change.last > field.block.first && (!next || change.first < next.first);
      if (is_inside) field.block.is_moved = true;
    }
    for (const thing of moving) thing.line = move_line(thing.line, change);
  }

  const wait_for = (version) =>
    new Promise((resolve, reject) => {
      if (state.version >= version) return resolve();
      waiting.push({ version, resolve });
      setTimeout(() => reject(new Error("Neovim does not send its changes. Reload this page.")), 5000);
    });

  ////////////////////////////////////////////////////////////// messages

  function show_message(text) {
    get("message").firstElementChild.textContent = text;
    get("message").hidden = false;
  }
  get("message").querySelector("button").onclick = () => (get("message").hidden = true);

  function show_state() {
    const is_unsaved = state.unsaved.includes(state.file);
    const label = get("state");
    label.textContent = !state.is_connected ? "Not connected to Neovim" : is_unsaved ? "Unsaved changes" : "Saved";
    label.className = !state.is_connected ? "problem" : is_unsaved ? "unsaved" : "";
    get("save").disabled = !state.is_connected;
    for (const button of get("tree").querySelectorAll("button[data-file]")) {
      button.classList.toggle("unsaved", state.unsaved.includes(button.dataset.file));
      if (button.dataset.file === state.file) button.setAttribute("aria-current", "page");
      else button.removeAttribute("aria-current");
    }
  }

  ////////////////////////////////////////////////////////////// text

  // Draws the text. Only blocks that changed are replaced, and never the one that you are typing in.
  function show_text() {
    const drawn = draw(state.lines);
    const old = state.blocks;
    const fresh = drawn.blocks;
    if (!fresh.length) fresh.push({ first: 0, html: "" });
    const kept = field ? old.indexOf(field.block) : -1;
    if (kept === -1) {
      replace_blocks(old, fresh, null);
    } else {
      let place = fresh.findIndex((block) => block.first > field.line);
      place = (place === -1 ? fresh.length : place) - 1;
      place = Math.max(place, 0);
      field.block.html = null; // draw it again after the edit
      if (!field.block.is_moved) field.block.first = fresh[place].first;
      replace_blocks(old.slice(0, kept), fresh.slice(0, place), field.block.element);
      replace_blocks(old.slice(kept + 1), fresh.slice(place + 1), null);
      fresh[place] = field.block;
    }
    state.blocks = fresh;
    hide_row_tools();
    if (drawn.needs_formulas) load("katex").then(show_text);
  }

  function replace_blocks(old, fresh, next_element) {
    let start = 0;
    while (start < old.length && start < fresh.length && old[start].html === fresh[start].html) start++;
    let end = 0;
    const most = Math.min(old.length, fresh.length) - start;
    while (end < most && old[old.length - 1 - end].html === fresh[fresh.length - 1 - end].html) end++;
    for (let i = 0; i < start; i++) fresh[i].element = old[i].element;
    for (let i = 1; i <= end; i++) fresh[fresh.length - i].element = old[old.length - i].element;

    const before = end ? old[old.length - end].element : next_element;
    const removed = old.slice(start, old.length - end).map((block) => block.element);
    const earlier = removed.flatMap((element) =>
      [...element.querySelectorAll(".diagram")].map((box) => box.innerHTML),
    );
    removed.forEach((element) => element.remove());
    for (const block of fresh.slice(start, fresh.length - end)) {
      block.element = make_element(block.html);
      text_box.insertBefore(block.element, before);
      const count = block.element.querySelectorAll(".diagram").length;
      if (count) draw_diagrams(block.element, earlier.splice(0, count)).catch((problem) => show_message(problem.message));
    }
  }

  function make_element(html) {
    // In a template, the browser does not load the pictures yet
    const template = document.createElement("template");
    template.innerHTML = html;
    for (const image of template.content.querySelectorAll("img")) {
      const source = image.getAttribute("src") || "";
      if (/^(https?|data):/i.test(source)) continue;
      image.src = address_of("picture", { file: resolve_path(state.file, decode(source)) });
    }
    template.content.querySelectorAll("a[href]").forEach(prepare_link);
    const element = document.createElement("div");
    element.className = "block";
    element.append(template.content);
    return element;
  }

  function decode(text) {
    try {
      return decodeURIComponent(text);
    } catch {
      return text;
    }
  }

  function prepare_link(link) {
    const [path, heading] = link.getAttribute("href").split("#");
    link.title = link.title || "Ctrl+click to open";
    if (/^[a-z][a-z0-9+.-]+:/i.test(path)) {
      link.target = "_blank";
      link.rel = "noreferrer noopener";
      return;
    }
    const file = path && resolve_path(state.file, decode(path));
    const hash = heading ? "#heading-" + heading_name(decode(heading)) : "";
    link.dataset.goto = hash;
    if (file) link.dataset.file = file;
    link.href = file ? page_address(file) + hash : hash;
  }

  function follow_link(link) {
    if (link.dataset.goto === undefined) return window.open(link.href, "_blank", "noreferrer");
    const { file, goto } = link.dataset;
    if (file && !/\.(md|markdown)$/i.test(file)) return show_message("Only Markdown files open here: " + file);
    if (file && file !== state.file) return open_file(file, goto);
    go_to_heading(goto);
  }

  function go_to_heading(hash) {
    const heading = hash && document.getElementById(hash.slice(1));
    if (heading) heading.scrollIntoView();
  }

  function block_at(line) {
    let found = state.blocks[0];
    for (const block of state.blocks) if (block.first <= line) found = block;
    return found;
  }

  // The page scrolls along with the cursor in Neovim, unless you are working on the page
  function follow_cursor(line) {
    if (field || document.hasFocus() || !state.blocks.length) return;
    const block = block_at(line);
    let target = block.element.firstElementChild;
    for (const element of block.element.querySelectorAll("[data-text], [data-row]")) {
      const first = parseInt(element.dataset.text || element.dataset.row, 10);
      if (block.first + first <= line) target = element;
    }
    if (!target) return;
    const { top, bottom } = target.getBoundingClientRect();
    if (top < window.innerHeight * 0.15 || bottom > window.innerHeight * 0.8) {
      const is_high = bottom - top > window.innerHeight * 0.6;
      target.scrollIntoView({ block: is_high ? "start" : "center" });
    }
  }

  ////////////////////////////////////////////////////////////// changes

  // One after the other, because each needs the text that the one before gives.
  let last_change = Promise.resolve();

  // make() returns { first, old, new }: the lines from "first" that are "old" become "new".
  // typed: what you typed, for the message when it can't be saved
  function change(file, make, typed) {
    const result = last_change.then(async () => {
      try {
        if (file !== state.file) throw new Error("Another file was opened");
        const { version } = await post("edit", { file, ...make() });
        await wait_for(version);
        return true;
      } catch (problem) {
        const lost = typed ? `\nNot changed. You typed:\n${typed}` : "\nNothing was changed.";
        show_message(problem.message + "." + lost);
        return false;
      }
    });
    last_change = result;
    return result;
  }

  // Before the first edit of a file: this file, or a copy? False when you cancel.
  async function may_edit() {
    if (!state.is_connected) {
      show_message("Not connected to Neovim, so nothing can be changed. Was it closed?");
      return false;
    }
    if (!state.must_ask) return true;
    const question = get("question");
    if (question.open) return false;
    question.querySelector("b").textContent = state.copy_name;
    question.returnValue = "";
    question.showModal();
    await new Promise((resolve) => question.addEventListener("close", resolve, { once: true }));
    if (!question.returnValue) return false;
    try {
      const is_copy = question.returnValue === "copy";
      const { file } = await post("choose", { file: state.file, is_copy });
      if (is_copy) {
        await open_file(file);
        fill_tree();
      }
      state.must_ask = false;
      return true;
    } catch (problem) {
      show_message(problem.message);
      return false;
    }
  }
  for (const button of get("question").querySelectorAll("button")) {
    button.onclick = () => get("question").close(button.value);
  }

  // Runs while "place.line" follows the changes
  async function while_moving(place, run) {
    moving.add(place);
    try {
      return await run();
    } finally {
      moving.delete(place);
    }
  }

  ////////////////////////////////////////////////////////////// the text box

  // A place that can be edited: { kind: "cell", line, column }, { kind: "text", line, count } or { kind: "box", line }.
  // At the end of the file there is an empty one: { kind: "text", line, count: 0 }.
  function place_of(element) {
    const block = state.blocks.find((one) => one.element.contains(element));
    if (!block) return element === text_box ? { kind: "text", line: state.lines.length, count: 0 } : null;
    const box = element.closest("[data-box]");
    if (box) return { kind: "box", line: block.first + Number(box.dataset.box) };
    const cell = element.closest("[data-column]");
    if (cell) {
      const line = block.first + Number(cell.parentElement.dataset.row);
      return { kind: "cell", line, column: Number(cell.dataset.column) };
    }
    const text = element.closest("[data-text]");
    if (!text) return null;
    const [first, last] = text.dataset.text.split(" ").map(Number);
    return { kind: "text", line: block.first + first, count: last - first };
  }

  function element_at(place) {
    const block = block_at(place.line);
    const line = place.line - block.first;
    const selector =
      place.kind === "cell"
        ? `[data-row="${line}"] > [data-column="${place.column}"]`
        : `[data-text="${line} ${line + place.count}"]`;
    return block.element.querySelector(selector);
  }

  // Opens a place: the text box, or for a check box its change
  async function edit(place, is_selected) {
    if (!place) return;
    await while_moving(place, async () => {
      if (!(await may_edit())) return;
      if (place.kind === "box") return tick(place);
      open_field(place, is_selected);
    });
  }

  const tick = (place) =>
    change(state.file, () => {
      const old = state.lines[place.line];
      return { first: place.line, old: [old], new: [toggle_box(old)] };
    });

  function open_field(place, is_selected) {
    const is_new = place.kind === "text" && place.count === 0;
    const element = is_new ? null : element_at(place);
    if (!element && !is_new) return;
    const area = document.createElement("textarea");
    area.spellcheck = false;
    area.rows = 1;
    const block = is_new ? state.blocks[state.blocks.length - 1] : state.blocks.find((one) => one.element.contains(element));
    field = { ...place, file: state.file, block, element, area, is_new };
    block.is_moved = false;
    moving.add(field);
    hide_row_tools();

    if (place.kind === "cell") {
      field.original = read_cell(state.lines[place.line], place.column);
      area.value = field.original;
      fix_columns(element.closest("table"), place.column);
      element.replaceChildren(area);
    } else {
      field.original = state.lines.slice(place.line, place.line + place.count);
      area.value = field.original.join("\n");
      area.className = element && element.matches("pre, .diagram") ? "code" : "";
      if (element) {
        element.hidden = true;
        element.after(area);
      } else {
        block.element.append(area);
      }
    }
    const fit = () => {
      area.style.height = "0";
      area.style.height = area.scrollHeight + 2 + "px";
    };
    area.addEventListener("input", fit);
    area.addEventListener("keydown", on_field_key);
    area.addEventListener("blur", on_field_blur);
    fit();
    area.focus({ preventScroll: true });
    area.scrollIntoView({ block: "nearest" });
    if (is_selected) area.select();
    else area.setSelectionRange(area.value.length, area.value.length);
  }

  // The columns keep their width while you type. A narrow one, often because it is still empty, gets some of the widest.
  function fix_columns(table, column) {
    const cells = [...table.rows[0].cells];
    const widths = cells.map((cell) => cell.getBoundingClientRect().width);
    const total = widths.reduce((sum, width) => sum + width, 0);
    const missing = Math.min(200, total / cells.length) - widths[column];
    if (missing > 0) {
      widths[widths.indexOf(Math.max(...widths))] -= missing;
      widths[column] += missing;
    }
    cells.forEach((cell, i) => (cell.style.width = widths[i] + "px"));
    table.style.tableLayout = "fixed";
  }

  const is_changed = (one) =>
    one.area.value !== (one.kind === "cell" ? one.original : one.original.join("\n")) && !(one.is_new && !one.area.value.trim());

  // Sends the text of a text box to Neovim. True when it is there.
  function send_field(one) {
    if (!is_changed(one)) return Promise.resolve(true);
    const value = one.area.value;
    const place = { ...one };
    return while_moving(place, () =>
      change(
        place.file,
        () => {
          const { line, original } = place;
          if (place.kind === "cell") {
            const old = state.lines[line];
            if (old === undefined || read_cell(old, place.column) !== original) {
              throw new Error("This cell changed in Neovim meanwhile");
            }
            return { first: line, old: [old], new: [write_cell(old, place.column, value)] };
          }
          const lines = value === "" ? [] : value.split("\n");
          if (place.is_new && (state.lines[line - 1] || "").trim()) lines.unshift("");
          return { first: line, old: original, new: lines };
        },
        value,
      ),
    );
  }

  // Saves the text box while it stays open, for Ctrl+S and when you go to another window
  function send_open_field() {
    if (!field || !is_changed(field)) return;
    if (field.is_new) return close_field();
    send_field(field);
    const value = field.area.value;
    field.original = field.kind === "cell" ? value.trim().replace(/ *\n */g, "\n") : value === "" ? [] : value.split("\n");
    if (field.kind === "text") field.count = field.original.length;
  }

  // Closes the text box, and opens the next place
  function close_field(next, is_selected) {
    const one = field;
    const next_element = next && next.kind === "cell" && !one.block.is_moved && element_at(next);
    moving.delete(one);
    one.area.removeEventListener("blur", on_field_blur);
    if (one.kind === "cell" && next_element && one.block.element.contains(next_element)) {
      // In the same table it goes on at once, so that no key is lost while Neovim answers
      one.element.innerHTML = draw_cell(one.area.value);
      send_field(one);
      return open_field(next, is_selected);
    }
    field = null;
    one.block.html = null;
    const sent = send_field(one);
    sent.then(() => {
      if (!field) show_text();
    });
    if (next) while_moving(next, () => sent).then(() => !field && edit(next, is_selected));
  }

  function cancel_field() {
    const one = field;
    field = null;
    moving.delete(one);
    one.area.removeEventListener("blur", on_field_blur);
    one.block.html = null;
    show_text();
  }

  function on_field_blur() {
    if (!field) return;
    if (document.hasFocus()) close_field();
    else send_open_field(); // another window: you may come back
  }

  function type_text(text) {
    document.execCommand("insertText", false, text); // Ctrl+Z in the text box still works
  }

  function on_field_key(event) {
    if (event.isComposing) return;
    const { key, shiftKey } = event;
    const has_ctrl = event.ctrlKey || event.metaKey;
    const { area, element, kind } = field;
    if (key === "Escape") {
      event.preventDefault();
      cancel_field();
    } else if (key === "Enter" && has_ctrl) {
      event.preventDefault();
      close_field();
    } else if (kind === "cell" && key === "Tab") {
      event.preventDefault();
      const cells = [...element.closest("table").querySelectorAll("[data-column]")];
      const next = cells[cells.indexOf(element) + (shiftKey ? -1 : 1)];
      close_field(next && place_of(next), true);
    } else if (kind === "cell" && key === "Enter" && !shiftKey) {
      event.preventDefault();
      const rows = [...element.closest("table").rows];
      const below = rows[rows.indexOf(element.parentElement) + 1];
      close_field(below && place_of(below.cells[field.column]), true);
    } else if (kind === "text" && key === "Tab" && !shiftKey) {
      event.preventDefault();
      type_text("  ");
    } else if (kind === "text" && key === "Enter") {
      event.preventDefault();
      const line_start = area.value.lastIndexOf("\n", area.selectionStart - 1) + 1;
      type_text("\n" + /^[ \t]*/.exec(area.value.slice(line_start, area.selectionStart))[0]);
    }
  }

  ////////////////////////////////////////////////////////////// mouse

  let is_click_done = false;

  // With an open text box, a click elsewhere closes it first. That can replace the element under the mouse before the
  // "click" comes, so its place is taken at once.
  document.addEventListener(
    "mousedown",
    (event) => {
      is_click_done = false;
      if (!field || event.button !== 0 || event.target === field.area) return;
      if (event.target.closest("#page-bar, #page-tree, #page-row-tools, #page-message")) return;
      if (event.target === document.documentElement) return; // the scroll bar
      event.preventDefault();
      is_click_done = true;
      const link = (event.ctrlKey || event.metaKey) && event.target.closest("a[href]");
      close_field(link ? null : place_of(event.target));
      if (link) follow_link(link);
    },
    true,
  );

  text_box.addEventListener("click", (event) => {
    const link = event.target.closest("a[href]");
    const box = event.target.closest("[data-box]");
    if (link || box) event.preventDefault(); // a box is ticked when Neovim has it
    if (is_click_done || (field && event.target === field.area)) return;
    if (link && (event.ctrlKey || event.metaKey)) return follow_link(link);
    if (!window.getSelection().isCollapsed) return; // you selected text to copy it
    if (event.target.closest("summary")) return;
    edit(place_of(event.target));
  });

  text_box.addEventListener("auxclick", (event) => {
    const link = event.target.closest("a[href]");
    if (!link || link.dataset.goto === undefined) return;
    event.preventDefault();
    follow_link(link);
  });

  const row_tools = get("row-tools");
  let tools_row = null; // the row that the buttons are for

  function hide_row_tools() {
    row_tools.hidden = true;
    tools_row = null;
  }

  document.addEventListener("mouseover", (event) => {
    if (row_tools.contains(event.target)) return;
    const row = event.target.closest("#page-text tr[data-row]");
    if (!row || field) return hide_row_tools();
    if (row === tools_row) return;
    tools_row = row;
    row_tools.hidden = false;
    const { right, top, height } = row.getBoundingClientRect();
    row_tools.style.left = right + window.scrollX + "px";
    row_tools.style.top = top + window.scrollY + height / 2 + "px";
    get("delete-row").hidden = !!row.closest("thead");
  });

  async function change_row(make) {
    const row = tools_row;
    if (!row) return;
    const place = place_of(row.cells[0]);
    const columns = row.closest("table").rows[0].cells.length;
    const is_header = !!row.closest("thead");
    hide_row_tools();
    await while_moving(place, async () => {
      if (await may_edit()) await make(place, columns, is_header);
    });
  }

  get("add-row").onclick = () =>
    change_row(async (place, columns, is_header) => {
      const count = is_header ? 2 : 1; // the line below the header belongs to it
      const is_added = await change(state.file, () => {
        const old = state.lines.slice(place.line, place.line + count);
        return { first: place.line, old, new: old.concat(empty_row(old[0], columns)) };
      });
      if (is_added) open_field({ kind: "cell", line: place.line + count, column: 0 });
    });

  get("delete-row").onclick = () =>
    change_row((place) =>
      change(state.file, () => ({ first: place.line, old: [state.lines[place.line]], new: [] })),
    );

  ////////////////////////////////////////////////////////////// keys and buttons

  async function run_action(name, data) {
    send_open_field();
    await last_change;
    try {
      await post(name, { file: state.file, ...data });
    } catch (problem) {
      show_message(problem.message);
    }
  }

  get("save").onclick = () => run_action("save");

  document.addEventListener("keydown", (event) => {
    if (!(event.ctrlKey || event.metaKey) || event.altKey || get("question").open) return;
    const key = event.key.toLowerCase();
    if (key === "s") {
      event.preventDefault();
      run_action("save");
    } else if (!field && (key === "z" || key === "y")) {
      event.preventDefault();
      if (!state.must_ask) run_action("undo", { is_redo: key === "y" || event.shiftKey });
    }
  });

  window.addEventListener("beforeunload", (event) => {
    if (field && is_changed(field)) event.preventDefault();
  });

  // A browser allows six open connections, so a tab that you don't see gives up its own
  document.addEventListener("visibilitychange", () => {
    if (!state.file) return;
    if (document.visibilityState === "visible") return connect();
    updates.close();
  });

  ////////////////////////////////////////////////////////////// file tree

  const unfolded = new Set();
  const tree = get("tree");

  function fold_button(entry) {
    const button = document.createElement("button");
    button.textContent = entry.name;
    button.title = entry.name;
    if (!entry.is_folder) {
      button.dataset.file = entry.path;
      button.onclick = () => open_file(entry.path);
      return button;
    }
    button.setAttribute("aria-expanded", unfolded.has(entry.path));
    button.onclick = () => {
      if (!unfolded.delete(entry.path)) unfolded.add(entry.path);
      fill_tree();
    };
    return button;
  }

  // Asks only for the folders that are unfolded
  async function folder_list(path) {
    const { entries } = await ask_neovim(address_of("folder", { path }));
    const items = await Promise.all(
      list(entries).map(async (entry) => {
        const item = document.createElement("li");
        item.append(fold_button(entry));
        if (entry.is_folder && unfolded.has(entry.path)) {
          item.append(await folder_list(entry.path).catch(() => ""));
        }
        return item;
      }),
    );
    const element = document.createElement("ul");
    element.append(...items);
    return element;
  }

  let tree_count = 0;

  async function fill_tree() {
    const count = ++tree_count;
    try {
      const element = await folder_list(state.folder);
      if (count !== tree_count) return; // a newer one is on its way
      const title = document.createElement("h2");
      title.textContent = state.folder.split("/").pop() || state.folder;
      title.title = state.folder;
      const place = tree.scrollTop;
      tree.replaceChildren(title, element);
      tree.scrollTop = place;
      show_state();
    } catch (problem) {
      tree.textContent = problem.message;
    }
  }

  // Unfolds the folders above the open file
  function unfold_to(file) {
    let path = state.folder.replace(/\/$/, "");
    if (!file.startsWith(path + "/")) return;
    for (const name of file.slice(path.length + 1).split("/").slice(0, -1)) unfolded.add((path += "/" + name));
  }

  window.addEventListener("focus", () => state.is_connected && fill_tree()); // files can be new or gone

  // In a cookie, because the port, and so the storage of the page, is another one for each Neovim
  function show_tree(is_shown) {
    document.body.classList.toggle("without-tree", !is_shown);
    document.cookie = `markdown_tree=${is_shown ? "shown" : "hidden"}; max-age=31536000; path=/; samesite=strict`;
  }
  get("tree-button").onclick = () => show_tree(document.body.classList.contains("without-tree"));
  show_tree(!/markdown_tree=hidden/.test(document.cookie));

  ////////////////////////////////////////////////////////////// opening a file

  const scroll_places = new Map(); // by file
  const page_address = (file) => address_of("page", { folder: state.folder, file });

  async function open_file(file, heading, is_from_history) {
    if (field) close_field();
    await last_change;
    let description;
    try {
      description = await ask_neovim(address_of("describe", { file }));
    } catch (problem) {
      return show_message(problem.message);
    }
    get("message").hidden = !description.warning;
    if (description.warning) show_message(description.warning);
    if (state.file) scroll_places.set(state.file, window.scrollY);
    field = null;
    state.file = description.file;
    state.copy_name = description.copy_name;
    const url = page_address(state.file) + (heading || "");
    if (is_from_history || !state.blocks.length) history.replaceState(null, "", url);
    else history.pushState(null, "", url);
    state.blocks = [];
    state.version = 0;
    text_box.replaceChildren();
    const is_ready = wait_for(1);
    connect();
    const is_below = state.file.startsWith(state.folder.replace(/\/$/, "") + "/");
    const shown_path = is_below ? state.file.slice(state.folder.replace(/\/$/, "").length + 1) : state.file;
    get("name").textContent = shown_path;
    document.title = state.file.split("/").pop();
    unfold_to(state.file);
    fill_tree();
    await is_ready.catch((problem) => show_message(problem.message));
    if (heading) go_to_heading(heading);
    else window.scrollTo(0, is_from_history ? scroll_places.get(state.file) || 0 : 0);
  }

  function open_from_address() {
    const values = new URLSearchParams(location.search);
    state.folder = values.get("folder");
    return open_file(values.get("file"), decode(location.hash), true);
  }
  window.addEventListener("popstate", () => {
    const file = new URLSearchParams(location.search).get("file");
    if (file === state.file) go_to_heading(decode(location.hash));
    else open_from_address();
  });
  history.scrollRestoration = "manual";
  open_from_address();
})();
