#!/usr/bin/env node
// Simulate the subset of op used by Cerrojo.
const assert = require('node:assert/strict');
const args = process.argv.slice(2);
const env = process.env;
const fs = require('node:fs');
const log = process.argv[1] + '.calls';
if (fs.existsSync(log)) fs.appendFileSync(log, 'op\n');
for (const key of ['BW_SESSION', 'BITWARDENCLI_APPDATA_DIR', 'OP_SERVICE_ACCOUNT_TOKEN', 'NODE_OPTIONS']) {
  assert.equal(env[key], undefined);
}
if (fs.existsSync(log + '.manual')) {
  assert.equal(env.OP_BIOMETRIC_UNLOCK_ENABLED, 'false');
  assert.equal(env.OP_SESSION, 'fixture-session');
  assert.equal(env.OP_CONFIG_DIR, require('node:path').join(require('node:path').dirname(process.argv[1]),'manual'));
  assert(!args.some(s=>s.includes('fixture-session')));
  if (fs.existsSync(log + '.expired')) process.exit(1);
} else {
  assert.equal(env.OP_BIOMETRIC_UNLOCK_ENABLED, 'true');
  assert.equal(env.OP_SESSION, undefined);
  assert.equal(env.OP_CONFIG_DIR, undefined);
}
assert.equal(env.OP_CACHE, 'false');
if (fs.existsSync(log + '.offline')) process.exit(1);
const item = 'a'.repeat(26);
const vault = 'b'.repeat(26);
const row = {
  id: item, vault: { id: vault, name: 'Privada' }, title: 'Código', favorite: true,
  category: 'LOGIN', additional_information: 'ana', state: 'ACTIVE',
  urls: [{ href: 'https://op.invalid/login?skip=1' }],
  notes: 'not searchable'
};
const north = {id:'d'.repeat(26),name:'Norte'};
const items = [
  {id:'g'.repeat(26),vault:north,title:'Viaje',category:'SECURE_NOTE',additional_information:'secret preview',
    fields:[{id:'notesPlain',type:'STRING',value:'Datos reservados\n' + 'Texto de ejemplo. '.repeat(150)}]},
  {id:'h'.repeat(26),vault:north,title:'Gastos',category:'CREDIT_CARD',additional_information:'xxxx4444',
    fields:[{id:'ccnum',type:'CREDIT_CARD_NUMBER',value:'00004444'},{id:'cvv',type:'CONCEALED',value:'123'}]},
  {id:'i'.repeat(26),vault:north,title:'Oficina',category:'SERVER',
    fields:[{id:'host',label:'Host',type:'STRING',value:'server.invalid'},{type:'OTP',value:'seed'}]},
  {id:'j'.repeat(26),vault:north,title:'Respaldo',category:'PASSWORD',
    fields:[{id:'password',type:'CONCEALED',value:' key '}]}];
const server = {id:'c'.repeat(26), vault:north, title:'Servidor', category:'LOGIN', fields:[]};
const extras = fs.existsSync(log+'.mass') ? Array.from({length: 50}, (_, i) => ({
  id:String(i).padStart(26,'0'), vault:north, title:'Extra ' + i, category:'SECURE_NOTE',
  fields:[{id:'notesPlain',type:'STRING',value:'example } { with "quotes" and \\ braces { ' + i}]
})) : [];
const all = [row, server, ...items, ...extras];
function details(id) {
  if (id !== item) return all.find(x=>x.id===id);
  return {...row,fields:[
    {id:'username',type:'STRING',value:'ana'},
    {id:'password',type:'CONCEALED',value:fs.existsSync(log+'.rotated')?'updated secret':'cached secret'},
    {id:'otp',type:'OTP',value:'excluded seed'}
  ]};
}
const empty = {id:'e'.repeat(26), name:'Vacía'};
if (args[0] === 'vault') {
  assert.deepEqual(args, ['vault', 'list', '--format', 'json']);
  process.stdout.write(JSON.stringify([row.vault, empty, {id:'--bad',name:'Bad'}]));
} else if (args[1] === 'create') {
  assert.deepEqual(args, ['item', 'create', '-', '--vault', empty.id, '--format', 'json']);
  const data = JSON.parse(require('node:fs').readFileSync(0, 'utf8'));
  assert.equal(data.title, 'Prueba');
  const fields = Object.fromEntries(data.fields.map(f => [f.id, f]));
  if (data.category === 'LOGIN') {
    assert.equal(fields.username.purpose, 'USERNAME');
    assert.equal(fields.password.type, 'CONCEALED');
    assert.equal(fields.password.value, ' clave á ');
    assert.equal(data.urls[0].href, 'https://example.invalid/path');
  } else {
    assert.equal(data.category, 'SECURE_NOTE');
    assert.equal(data.fields.length, 1);
    assert.equal(fields.notesPlain.purpose, 'NOTES');
    assert.equal(fields.notesPlain.value, ' una\nnota á ');
  }
  process.stdout.write(JSON.stringify({...data, id:'f'.repeat(26), vault:empty}));
} else if (args[0] === 'read') {
  const field = args[1].split('/').pop();
  assert.deepEqual(args, ['read', `op://${vault}/${item}/${field}`, '--no-newline']);
  assert.ok(['username', 'password'].includes(field));
  process.stdout.write(field === 'username' ? 'ana' : ' op example \n');
} else if (args[1] === 'get') {
  if (args.includes('--share-link')) {
    const obj = all.find(entry => entry.id === args[2]);
    assert(obj);
    assert.deepEqual(args, ['item', 'get', obj.id, '--vault', obj.vault.id, '--share-link']);
    const link = 'https://start.1password.com/open/i?a=' + 'A'.repeat(26) +
      '&v=' + obj.vault.id + '&i=' + obj.id + '&h=team.1password.eu';
    const override = log + '.link';
    return process.stdout.write(fs.existsSync(override) ? fs.readFileSync(override) : link + '\n');
  }
  if (args.includes('--reveal')) {
    if (args[2] === '-') {
      assert.deepEqual(args, ['item','get','-','--format','json','--reveal']);
      const refs = JSON.parse(fs.readFileSync(0,'utf8'));
      assert(refs.length > 0 && refs.length <= 50);
      const objects = refs.map(ref => {
        const obj = details(ref.id);
        assert.deepEqual(ref,{id:obj.id, vault:{id:obj.vault.id}});
        assert(!(obj.id === item && fs.existsSync(log+'.removed')));
        return obj;
      }).reverse();
      if (fs.existsSync(log+'.wrong') && refs.length < 50) objects[0] = {...objects[0],vault:empty};
      if (fs.existsSync(log+'.partial')) objects.pop();
      if (fs.existsSync(log+'.rotated')) return process.stdout.write(JSON.stringify(objects));
      return process.stdout.write(objects.map(x=>JSON.stringify(x,null,2)).join('\n')+'\n');
    }
    const obj = details(args[2]);
    assert(obj);
    assert.deepEqual(args,['item','get',obj.id,'--vault',obj.vault.id,'--format','json','--reveal']);
    return process.stdout.write(JSON.stringify(obj));
  }
  assert.deepEqual(args, ['item', 'get', item, '--vault', vault, '--otp']);
  process.stdout.write('012345\n');
} else {
  assert.deepEqual(args, ['item', 'list', '--format', 'json']);
  process.stdout.write(JSON.stringify([
    fs.existsSync(log+'.removed') ? {...row,state:'ARCHIVED'} : row,
    server, { ...row, state: 'ARCHIVED' }, ...items, ...extras,
    { ...row, id: 'a'.repeat(20) + '/other' }, { ...row, vault: {id: '../bad', name: 'bad'} },
  ]));
}
