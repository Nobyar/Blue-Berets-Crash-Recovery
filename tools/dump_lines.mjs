import fs from 'fs';
const src = fs.readFileSync('/home/claude/bb/src/055_lines.js', 'utf8');
const pick = a => a[0];
const f = new Function('pick', src + '\nreturn { PSI, CALL, OPLINES };');
console.log(JSON.stringify(f(pick)));
