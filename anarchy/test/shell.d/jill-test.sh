#!/bin/bash

set -euo pipefail

source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/base-test.sh"

# Jill's answers are written by an agent that also reads web pages and files,
# so nothing in one may reach Qt as markup, where a picture would be fetched.
run_node_test <<'JS'
const fs = require('fs')
const source = fs.readFileSync(path.join(root, 'shell/plugins/jill/Answer.js'), 'utf8').replace(/^\.pragma library\s*\n/, '')
const { parse, inline } = new Function(source + '\nreturn { parse, inline }')()

const tags = text => inline(text, '#fff').match(/<[^>]*>/g) || []
assertDeepEqual(tags('<img src="http://x/y"> ![p](http://x/y) <a href="x">z</a>'), [], 'markup and pictures in an answer are shown as text')
assertDeepEqual(tags('`<img src=x>` and **<img src=x>**'), ['<font color="#fff">', '</font>', '<b>', '</b>'], 'markup inside bold and code is shown as text too')

assertEqual(inline('**`a**b**`** x', '#fff'), '<b><font color="#fff">a**b**</font></b> x', 'bold goes around code without changing it')

const kinds = text => parse(text).map(block => block.kind)
assertDeepEqual(kinds('Hi.\n\n- Music\n- Games\n- Work\n- go\n\n## More\n1. one\n2. two\n```\na\n```'), ['text', 'names', 'title', 'list', 'code'], 'an answer is split into the blocks it is made of')
assertDeepEqual(parse('| a | b |\n|---|---|\n| 1 |').map(t => [t.columns, t.cells]), [[2, ['a', 'b', '1', '']]], 'a table row that is short is filled up')
assertDeepEqual([kinds('```\nstill being written'), kinds('| a |'), kinds('-'), kinds('')], [['code'], ['text'], ['text'], []], 'an answer half arrived still lays out')
JS
