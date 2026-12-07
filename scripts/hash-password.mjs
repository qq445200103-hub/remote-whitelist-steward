import fs from 'node:fs';
import {hashPassword} from '../src/core.mjs';
// JSON on stdin avoids password exposure in command-line/process listings.
const input=JSON.parse(fs.readFileSync(0,'utf8').replace(/^\uFEFF/,''));
process.stdout.write(JSON.stringify(hashPassword(input.password)));
