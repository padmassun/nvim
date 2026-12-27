#!/bin/sh
# Makes vimrc.combined from vimrc and vimrc.tiny. Run it again after a change in one of them.
cd "$(dirname "$0")" || exit 1
{
  echo '" For every Vim: vimrc.tiny and vimrc in one file. Copy it to ~/.vimrc.'
  echo '" Made by combine.sh. Change those two files, not this one.'
  echo
  echo '" vim.tiny does not know "while" and "if 1": it runs the first part, and skips the second. Other Vims do the opposite.'
  echo 'silent! while 0'
  cat vimrc.tiny
  echo 'silent! endwhile'
  echo
  echo 'if 1'
  cat vimrc
  echo 'endif'
} > vimrc.combined
