; extends
; For colors/brogrammer.lua, see queries/python/highlights.scm

; The # signs, which have another color than the heading
[
  (atx_h1_marker) (atx_h2_marker) (atx_h3_marker) (atx_h4_marker) (atx_h5_marker) (atx_h6_marker)
] @markup.heading.marker

(block_quote_marker) @markup.quote
((block_continuation) @markup.quote
  (#has-ancestor? @markup.quote block_quote))
