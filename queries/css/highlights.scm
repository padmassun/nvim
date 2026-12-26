; extends
; For colors/brogrammer.lua, see queries/python/highlights.scm. The same rules are in css and scss.

(class_selector "." @type)
(id_selector "#" @constant)

; a:hover has another color than li::before
(pseudo_class_selector ":" @attribute)
(pseudo_element_selector
  "::" @attribute.element
  (tag_name) @attribute.element)

(color_value) @number
(color_value "#" @number)
(unit) @keyword.unit

; Words such as auto and flex, but not --variables
(declaration
  (plain_value) @constant.value
  (#not-lua-match? @constant.value "^[-][-]"))
(arguments
  (plain_value) @constant.value
  (#not-lua-match? @constant.value "^[-][-]"))
(keyword_query) @constant.value

[ (from) (to) ] @attribute
