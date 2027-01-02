// Turns Markdown into the elements of the page. Each one that you can edit knows its lines in the file:
//   data-text="3 5"   text, a heading or code: from line 3 up to and without line 5
//   data-row="7"      a table row, with data-column="2" on its cells
//   data-box="9"      a check box
// The lines are counted from the start of the block (a paragraph, table, list and so on) that the element is in, so that
// a block that only moves needs no new drawing.

(function () {
  "use strict";

  const LIBRARIES = "assets/libraries/";
  const loading = {};

  // Diagrams and formulas are large, so they are loaded when a file has one
  function load(name) {
    loading[name] =
      loading[name] ||
      new Promise((resolve, reject) => {
        const script = document.createElement("script");
        script.src = `${LIBRARIES}${name}/${name}.min.js`;
        script.onload = resolve;
        script.onerror = reject;
        document.head.append(script);
        if (name !== "katex") return;
        const style = document.createElement("link");
        style.rel = "stylesheet";
        style.href = LIBRARIES + "katex/katex.min.css";
        document.head.append(style);
      });
    return loading[name];
  }

  const markdown = window.markdownit({ html: true, linkify: false });
  const escape = markdown.utils.escapeHtml;

  // The same code or formula is only worked out once
  function remember(make) {
    const known = new Map();
    return (text, kind) => {
      const key = kind + "\n" + text;
      if (!known.has(key)) {
        if (known.size > 2000) known.clear();
        known.set(key, make(text, kind));
      }
      return known.get(key);
    };
  }

  const color = remember((code, language) => {
    if (!window.hljs.getLanguage(language)) return escape(code);
    const html = window.hljs.highlight(code, { language, ignoreIllegals: true }).value;
    // Two things that Neovim colors in another way than other keywords and texts
    return html
      .replace(/hljs-keyword(?=">(def|class|function|lambda|local function)<)/g, "definition")
      .replace(/(^|\n)([ \t]*<span class=")hljs-string(?=">(&quot;&quot;&quot;|&#x27;&#x27;&#x27;))/g, "$1$2documentation");
  });

  const formula = remember((source, kind) =>
    window.katex.renderToString(source, { displayMode: kind === "block", throwOnError: false }),
  );

  ////////////////////////////////////////////////////////////// formulas: $x$ and $$x$$

  function formula_in_text(state, silent) {
    const { src, pos, posMax } = state;
    if (src[pos] !== "$") return false;
    const mark = src[pos + 1] === "$" ? "$$" : "$";
    const start = pos + mark.length;
    let end = src.indexOf(mark, start);
    while (end > 0 && src[end - 1] === "\\") end = src.indexOf(mark, end + 1);
    if (end === -1 || end >= posMax) return false;
    const source = src.slice(start, end);
    // Not prices and shell variables: "$5 and $6", "$HOME and $PATH"
    if (!source.trim()) return false;
    if (mark === "$" && (/^\s|\s$/.test(source) || /\d/.test(src[end + 1] || ""))) return false;
    if (!silent) state.push("formula", "", 0).content = source;
    state.pos = end + mark.length;
    return true;
  }

  function formula_block(state, start, end, silent) {
    const line_of = (i) => state.src.slice(state.bMarks[i] + state.tShift[i], state.eMarks[i]).trim();
    const first = line_of(start);
    if (!first.startsWith("$$")) return false;
    let last = start;
    if (!(first.length > 4 && first.endsWith("$$"))) {
      do last++;
      while (last < end && !line_of(last).endsWith("$$"));
      if (last >= end) return false;
    }
    if (silent) return true;
    const lines = [];
    for (let i = start; i <= last; i++) lines.push(line_of(i));
    const token = state.push("formula_block", "", 0);
    token.content = lines.join("\n").replace(/^\$\$|\$\$$/g, "");
    token.map = [start, last + 1];
    state.line = last + 1;
    return true;
  }

  markdown.inline.ruler.after("escape", "formula", formula_in_text);
  markdown.block.ruler.after("fence", "formula_block", formula_block, { alt: ["paragraph", "blockquote", "list"] });

  ////////////////////////////////////////////////////////////// where things are in the file

  markdown.core.ruler.push("places", (state) => {
    const { tokens } = state;
    let row = null;
    let column = 0;
    tokens.forEach((token, i) => {
      if (token.type === "tr_open") {
        [row, column] = [token.map[0], 0];
        token.places = { "data-row": row };
      } else if (token.type === "th_open" || token.type === "td_open") {
        token.places = { "data-column": column++ };
      } else if (token.type === "paragraph_open" || token.type === "heading_open") {
        token.places = { "data-text": token.map };
        if (token.hidden) {
          // A list without empty lines has no paragraphs, but its text needs an element
          const close = tokens[i + 2];
          token.hidden = close.hidden = false;
          token.tag = close.tag = "span";
        }
        if (token.type === "heading_open") {
          const text = tokens[i + 1].children.map((child) => (/text|code/.test(child.type) ? child.content : ""));
          token.attrSet("id", "heading-" + window.edits.heading_name(text.join("")));
        } else if (i > 0 && tokens[i - 1].type === "list_item_open") add_box(state, tokens[i - 1], tokens[i + 1], token);
      } else if (/^(fence|code_block|html_block|formula_block)$/.test(token.type)) {
        token.places = { "data-text": token.map };
      }
    });
  });

  // "- [ ] text"
  function add_box(state, item, inline, paragraph) {
    const text = inline.children[0];
    const found = text && text.type === "text" && /^\[([ xX])\](\s|$)/.exec(inline.content);
    if (!found) return;
    text.content = text.content.slice(3).trimStart();
    const box = new state.Token("box", "input", 0);
    box.places = { "data-box": paragraph.map[0] };
    box.is_ticked = found[1] !== " ";
    inline.children.unshift(box);
    item.attrJoin("class", "task-list-item");
  }

  function places_of(token, first_line) {
    return Object.entries(token.places || {})
      .map(([name, value]) => {
        if (name === "data-column") return ` ${name}="${value}"`;
        const lines = [].concat(value).map((line) => line - first_line);
        return ` ${name}="${lines.join(" ")}"`;
      })
      .join("");
  }

  const rules = markdown.renderer.rules;
  const default_open = (tokens, i, options, env, self) =>
    self.renderToken(tokens, i, options).replace(/>(\n?)$/, places_of(tokens[i], env.first_line) + ">$1");
  for (const type of ["paragraph_open", "heading_open", "tr_open", "th_open", "td_open"]) rules[type] = default_open;

  rules.box = (tokens, i, options, env) =>
    `<input type="checkbox"${tokens[i].is_ticked ? " checked" : ""}${places_of(tokens[i], env.first_line)}>`;

  const code_box = (token, env, html, language = "text") =>
    `<pre${places_of(token, env.first_line)}><code class="language-${escape(language)}">${html}</code></pre>\n`;
  rules.code_block = (tokens, i, options, env) => code_box(tokens[i], env, escape(tokens[i].content));
  rules.fence = (tokens, i, options, env) => {
    const token = tokens[i];
    const language = token.info.trim().split(/\s+/)[0].toLowerCase();
    if (language !== "mermaid") return code_box(token, env, color(token.content, language), language);
    const place = places_of(token, env.first_line);
    return `<div class="diagram"${place}><pre><code>${escape(token.content)}</code></pre></div>\n`;
  };
  rules.html_block = (tokens, i, options, env) =>
    `<div${places_of(tokens[i], env.first_line)}>${tokens[i].content}</div>\n`;

  function draw_formula(source, kind, env) {
    if (window.katex) return formula(source, kind);
    env.needs_formulas = true;
    return `<code>${escape(source)}</code>`;
  }
  rules.formula = (tokens, i, options, env) => draw_formula(tokens[i].content, "text", env);
  rules.formula_block = (tokens, i, options, env) =>
    `<div${places_of(tokens[i], env.first_line)}>${draw_formula(tokens[i].content, "block", env)}</div>\n`;

  ////////////////////////////////////////////////////////////// drawing

  // Settings between "---" at the start of a file
  function settings_end(lines) {
    if (lines[0] !== "---") return 0;
    const end = lines.findIndex((line, i) => i > 0 && /^(---|\.\.\.)\s*$/.test(line));
    return end === -1 || !/^[\w-]+\s*:/.test(lines[1]) ? 0 : end + 1;
  }

  // Returns { blocks, needs_formulas }, where each block is { first, html }: its line in the file, and its content
  function draw(lines) {
    const settings = settings_end(lines);
    const env = {};
    const text = settings ? "\n".repeat(settings) + lines.slice(settings).join("\n") : lines.join("\n");
    const tokens = markdown.parse(text, env);
    const blocks = [];
    if (settings) {
      const code = color(lines.slice(1, settings - 1).join("\n"), "yaml");
      blocks.push({ first: 0, html: `<pre data-text="0 ${settings}"><code>${code}</code></pre>` });
    }
    let start = 0;
    tokens.forEach((token, i) => {
      if (token.level !== 0 || token.nesting === 1) return;
      const block = tokens.slice(start, i + 1);
      start = i + 1;
      const first = block[0].map ? block[0].map[0] : 0;
      env.first_line = first;
      blocks.push({ first, html: markdown.renderer.render(block, markdown.options, env) });
    });
    return { blocks, needs_formulas: env.needs_formulas };
  }

  // The content of one table cell, to show it before the table is drawn again
  function draw_cell(text) {
    return markdown.renderInline(text.replace(/\n/g, "<br>"), {});
  }

  ////////////////////////////////////////////////////////////// diagrams

  const diagrams = new Map(); // the drawn ones, by their source
  let diagram_count = 0;

  // Replaces the source of the diagrams in an element. "earlier" are drawn ones that it replaces: they are shown until the
  // new ones are ready, so that the page does not jump while you type in a diagram.
  async function draw_diagrams(element, earlier) {
    const boxes = [...element.querySelectorAll(".diagram")];
    boxes.forEach((box, i) => {
      box.source = box.textContent;
      if (diagrams.has(box.source)) box.innerHTML = diagrams.get(box.source);
      else if (earlier[i]) box.innerHTML = earlier[i];
    });
    const missing = boxes.filter((box) => !diagrams.has(box.source));
    if (!missing.length) return;
    await load("mermaid");
    window.mermaid.initialize({ startOnLoad: false, securityLevel: "strict", theme: "default" });
    for (const box of missing) {
      if (!box.isConnected) continue; // it changed again
      try {
        const { svg } = await window.mermaid.render(`diagram-${++diagram_count}`, box.source);
        diagrams.set(box.source, svg);
        box.innerHTML = svg;
      } catch (problem) {
        document.getElementById(`ddiagram-${diagram_count}`)?.remove(); // what mermaid leaves behind
        box.innerHTML = `<pre><code>${escape(box.source)}</code></pre><p class="problem"></p>`;
        box.lastElementChild.textContent = problem.message || String(problem);
      }
    }
  }

  window.draw = { draw, draw_cell, draw_diagrams, load };
})();
