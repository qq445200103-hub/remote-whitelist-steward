import fs from 'node:fs';
import {verifyPassword} from '../src/core.mjs';
const input=JSON.parse(fs.readFileSync(0,'utf8').replace(/^\uFEFF/,''));
process.stdout.write(JSON.stringify({matched:verifyPassword(input.candidate,input.stored),differentRejected:!verifyPassword(input.candidate+'9',input.stored)}));
