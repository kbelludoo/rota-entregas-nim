const fs = require('fs'), vm = require('vm'), assert = require('assert/strict');
const ctx = vm.createContext({});
vm.runInContext(fs.readFileSync(process.argv[2] || 'public/app.js', 'utf8'), ctx);
const parse = text => JSON.parse(ctx.rotaExtrair(text));
const addr = 'Rua Modelo, 100, Cidade Teste - MG';
const a = 'A1 - ' + addr + '\n', b = 'B2 - ' + addr + '\n';
assert.deepEqual(parse(a + b + a + b).map(x => x.codigo), ['A1', 'B2']);
assert.equal(parse('a-1 - ' + addr + '\n' + a).length, 1);
console.log('PASS distinct explicit package codes and normalized duplicates');
