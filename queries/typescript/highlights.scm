; extends
; For colors/brogrammer.lua, see queries/python/highlights.scm

[ "declare" "implements" ] @keyword.storage

(union_type "|" @operator)
(intersection_type "&" @operator)

; Optional: name?: string
(property_signature "?" @operator)
(method_signature "?" @operator)
(optional_parameter "?" @operator)
(public_field_definition [ "?" "!" ] @operator)
