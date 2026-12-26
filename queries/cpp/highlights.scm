; extends
; For colors/brogrammer.lua, see queries/python/highlights.scm

[ "explicit" "constexpr" "friend" "noexcept" ] @keyword.modifier

((identifier) @keyword.operator
  (#any-of? @keyword.operator "static_cast" "dynamic_cast" "const_cast" "reinterpret_cast"))
