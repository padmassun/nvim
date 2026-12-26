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

; Members of an enum, which language servers also color as constants
(enum_body name: (property_identifier) @constant)
(enum_assignment name: (property_identifier) @constant)
