; extends
; Finer than nvim-treesitter's own rules, for colors/brogrammer.lua. Other color schemes fall back to the
; part of each name before its last dot.

[ "global" "nonlocal" ] @keyword.storage
(function_definition "async" @keyword.storage)

(ellipsis) @constant.builtin

; __name__, and the names of methods like __init__
((identifier) @constant.builtin.magic
  (#lua-match? @constant.builtin.magic "^__%w[%w_]*__$"))

(function_definition
  name: (identifier) @function.builtin
  (#lua-match? @function.builtin "^__%w[%w_]*__$"))

(call
  function: (attribute
    attribute: (identifier) @function.builtin
    (#lua-match? @function.builtin "^__%w[%w_]*__$")))

; raise ValueError(...): the rule for calls of classes would replace the color of built-in exceptions
((call
  function: (identifier) @type.builtin)
  (#any-of? @type.builtin
    "BaseException" "Exception" "ArithmeticError" "BufferError" "LookupError" "AssertionError"
    "AttributeError" "EOFError" "FloatingPointError" "GeneratorExit" "ImportError"
    "ModuleNotFoundError" "IndexError" "KeyError" "KeyboardInterrupt" "MemoryError" "NameError"
    "NotImplementedError" "OSError" "OverflowError" "RecursionError" "ReferenceError" "RuntimeError"
    "StopIteration" "StopAsyncIteration" "SyntaxError" "IndentationError" "TabError" "SystemError"
    "SystemExit" "TypeError" "UnboundLocalError" "UnicodeError" "UnicodeEncodeError"
    "UnicodeDecodeError" "UnicodeTranslateError" "ValueError" "ZeroDivisionError" "BlockingIOError"
    "ChildProcessError" "ConnectionError" "BrokenPipeError" "ConnectionAbortedError"
    "ConnectionRefusedError" "ConnectionResetError" "FileExistsError" "FileNotFoundError"
    "InterruptedError" "IsADirectoryError" "NotADirectoryError" "PermissionError"
    "ProcessLookupError" "TimeoutError" "UserWarning" "DeprecationWarning" "RuntimeWarning"))
