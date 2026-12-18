" Go html/template: HTML syntax plus {{ ... }} actions.
if exists("b:current_syntax")
  finish
endif

runtime! syntax/html.vim
unlet! b:current_syntax

syn case match

" {{ ... }} / {{- ... -}} anywhere, including inside HTML strings and attributes.
syn region gotmplAction matchgroup=gotmplDelim start=/{{-\?\(\s*\/\*\)\@!/ end=/-\?}}/
      \ contains=gotmplKeyword,gotmplFunc,gotmplString,gotmplRawString,gotmplNumber,gotmplBool,gotmplVar,gotmplField,gotmplOp
      \ containedin=ALL keepend
syn region gotmplComment start=/{{-\?\s*\/\*/ end=/\*\/\s*-\?}}/ containedin=ALL keepend

syn keyword gotmplKeyword contained if else end range with define template block break continue
syn keyword gotmplFunc contained and or not len index slice print printf println html js urlquery call eq ne lt le gt ge
syn keyword gotmplBool contained true false nil
syn region gotmplString contained start=/"/ skip=/\\"/ end=/"/
syn region gotmplRawString contained start=/`/ end=/`/
syn match gotmplNumber contained /\<\d\+\(\.\d\+\)\?\>/
syn match gotmplVar contained /\$\w*/
syn match gotmplField contained /\.\w\+/
syn match gotmplOp contained /|\|:=\|=/

hi def link gotmplDelim     PreProc
hi def link gotmplKeyword   Keyword
hi def link gotmplFunc      Function
hi def link gotmplBool      Boolean
hi def link gotmplString    String
hi def link gotmplRawString String
hi def link gotmplNumber    Number
hi def link gotmplVar       Identifier
hi def link gotmplField     Identifier
hi def link gotmplOp        Operator
hi def link gotmplComment   Comment

let b:current_syntax = "gotmpl"
