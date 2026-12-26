; extends
; For colors/brogrammer.lua, see queries/python/highlights.scm. Used by JavaScript and TypeScript.

[ "const" "let" "var" "get" "set" "extends" "async" "=>" ] @keyword.storage

(regex "/" @string.regexp)

; Objects of the browser and Node.js, unlike `this`
((identifier) @variable.builtin.object
  (#any-of? @variable.builtin.object "document" "window" "console" "module"))

(hash_bang_line) @comment ; #!/usr/bin/env node
