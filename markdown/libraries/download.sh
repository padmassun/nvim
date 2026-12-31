#!/bin/sh
# Downloads the libraries of the Markdown page (lua/user/markdown_page.lua) into this folder. They are in the repository,
# so this is only needed to update them: change the version and the SHA-256 below, and run it on Linux or WSL.
# Nothing is replaced unless every file has the right checksum.
set -eu

cd "$(dirname "$0")"
new=$(mktemp -d)
trap 'rm -rf "$new"' EXIT

# SHA-256, file on the npm mirror, file here
while read -r sum source target; do
  mkdir -p "$new/$(dirname "$target")"
  curl -fsSL --retry 2 -o "$new/$target" "https://cdn.jsdelivr.net/npm/$source"
  echo "$sum  $new/$target" | sha256sum --check --quiet
done <<FILES
38c70a1e7ca91ab40e2d9e6e60129851a717ed1c7d4acbbdd41bf9503791cf68 markdown-it@14.1.0/dist/markdown-it.min.js markdown-it/markdown-it.min.js
792c48c5a849a15fdf9e37e8bcf9e6d1dd13b32b46c642a748a0a46a9919d473 markdown-it@14.1.0/LICENSE markdown-it/LICENSE
c4a399dd6f488bc97a3546e3476747b3e714c99c57b9473154c6fb8d259b9381 @highlightjs/cdn-assets@11.11.1/highlight.min.js highlight/highlight.min.js
8357484cd585fb36f36d0b3eab33518e7fdfdc2e54f1066a4ce73e505567e166 @highlightjs/cdn-assets@11.11.1/languages/powershell.min.js highlight/powershell.min.js
6c081431591d9df696c82dc598fe1423765b8a299b200ed00b281afd0f64c490 @highlightjs/cdn-assets@11.11.1/LICENSE highlight/LICENSE
07e37dfa97b337ccc85365d57eddf99b9706f09db3b59b260d0333b23b343c4b mermaid@11.12.0/dist/mermaid.min.js mermaid/mermaid.min.js
ec9fb67dcb25eccc416ed56e1aab819222c805a2a4bfe4cb19e7556bf2ffde80 mermaid@11.12.0/LICENSE mermaid/LICENSE
0cdd387c9590a1a9f9794560022dbb59654a7d86f187aa0c81495ad42d3a7308 katex@0.16.22/dist/fonts/KaTeX_AMS-Regular.woff2 katex/fonts/KaTeX_AMS-Regular.woff2
de7701e42cf1f4cf0b766c03fb27977207eee2f4fd5d76fa82188406da43ea4c katex@0.16.22/dist/fonts/KaTeX_Caligraphic-Bold.woff2 katex/fonts/KaTeX_Caligraphic-Bold.woff2
5d53e70ad607c2352162dec9e0923fb54ecdafaccbf604cd8dcf7d00facb989b katex@0.16.22/dist/fonts/KaTeX_Caligraphic-Regular.woff2 katex/fonts/KaTeX_Caligraphic-Regular.woff2
74444efd593c005e3f4573b44524704c0af0a937fe911cca9e94068d0d140d3f katex@0.16.22/dist/fonts/KaTeX_Fraktur-Bold.woff2 katex/fonts/KaTeX_Fraktur-Bold.woff2
51814d270d06ff0255dba0799994fa4d8c84d11f09951d47595f4abb1f3602dc katex@0.16.22/dist/fonts/KaTeX_Fraktur-Regular.woff2 katex/fonts/KaTeX_Fraktur-Regular.woff2
0f60d1b897938ec918c8ce073092411baf9438f6739465693ff18b0f9d20b021 katex@0.16.22/dist/fonts/KaTeX_Main-Bold.woff2 katex/fonts/KaTeX_Main-Bold.woff2
99cd42a3c072d918f2f44984a807cf7aa16e13545fd0875fc07c6c65f99e715b katex@0.16.22/dist/fonts/KaTeX_Main-BoldItalic.woff2 katex/fonts/KaTeX_Main-BoldItalic.woff2
97479ca6cce906abc961ecac96faa5f9ca2e61b8e7670d475826bcdee9a7c267 katex@0.16.22/dist/fonts/KaTeX_Main-Italic.woff2 katex/fonts/KaTeX_Main-Italic.woff2
c2342cd8b869e01752a9321dc17213fc40d4d04c79688c1d43f2cf316abd7866 katex@0.16.22/dist/fonts/KaTeX_Main-Regular.woff2 katex/fonts/KaTeX_Main-Regular.woff2
dc47344dbb6cb5b655c8460d561f4df5f501b90c804ad3c6cec65fe322351ab1 katex@0.16.22/dist/fonts/KaTeX_Math-BoldItalic.woff2 katex/fonts/KaTeX_Math-BoldItalic.woff2
7af58c5ec8f132a2ddde9027c6d7814decce4d3b822a11192a42a20e2e973264 katex@0.16.22/dist/fonts/KaTeX_Math-Italic.woff2 katex/fonts/KaTeX_Math-Italic.woff2
e99ae51144bf1232efcc1bfe5add36262c6866b0faab24fa75740e1b98577a62 katex@0.16.22/dist/fonts/KaTeX_SansSerif-Bold.woff2 katex/fonts/KaTeX_SansSerif-Bold.woff2
00b26ac825e2095056396e0553b8ac26d3f8ad158c3826e28b4c45b385c4714a katex@0.16.22/dist/fonts/KaTeX_SansSerif-Italic.woff2 katex/fonts/KaTeX_SansSerif-Italic.woff2
68e8c73ef42afd3ccec58bf0fba302cce448938e7fc020a5e31f8a952eee1342 katex@0.16.22/dist/fonts/KaTeX_SansSerif-Regular.woff2 katex/fonts/KaTeX_SansSerif-Regular.woff2
036d4e95149b69ff9bcc0cd55771efeb25ffa3947293e69acd78d5ac328c684b katex@0.16.22/dist/fonts/KaTeX_Script-Regular.woff2 katex/fonts/KaTeX_Script-Regular.woff2
6b47c40166b6dbe21a5dfca7718413f2147fd2399be1ba605d8ad39cedf25dfe katex@0.16.22/dist/fonts/KaTeX_Size1-Regular.woff2 katex/fonts/KaTeX_Size1-Regular.woff2
d04c54219f9eaec6d4d4fd42dfb28785975a4794d6b2fc71e566b9cd6db842dd katex@0.16.22/dist/fonts/KaTeX_Size2-Regular.woff2 katex/fonts/KaTeX_Size2-Regular.woff2
73d591271b1604960cb10bb90fee021670af7297017e0e98480b332d11f51995 katex@0.16.22/dist/fonts/KaTeX_Size3-Regular.woff2 katex/fonts/KaTeX_Size3-Regular.woff2
a4af7d414440a1c1790825cfb700cf9cf43b0f2c4b04f0ebc523011ad9853ec0 katex@0.16.22/dist/fonts/KaTeX_Size4-Regular.woff2 katex/fonts/KaTeX_Size4-Regular.woff2
71d517d67827787cfabdf186914cc3358eda539e37931941f2b2fd4a21f68c0b katex@0.16.22/dist/fonts/KaTeX_Typewriter-Regular.woff2 katex/fonts/KaTeX_Typewriter-Regular.woff2
19095127357ed6d29fe0a63a6b000c913a89f7f1963b765dd3715e97c9852e75 katex@0.16.22/dist/katex.min.css katex/katex.min.css
e8d885505949f3a5f4abdd5dd0d53696bd1371ad26ffbf4f310dcd77c8cdae89 katex@0.16.22/dist/katex.min.js katex/katex.min.js
766ccc1f306c885aa45542a9846bbd0a505b27a0374f146778171c2254ce18e3 katex@0.16.22/LICENSE katex/LICENSE
FILES

cp -r "$new"/. .
echo "Downloaded $(find "$new" -type f | wc -l) files."
