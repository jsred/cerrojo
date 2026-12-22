#!/usr/bin/env node
// Simulate just the read-only subset of op used by Cerrojo.
const assert = require('node:assert/strict');
const args = process.argv.slice(2);
const env = process.env;
for (const key of ['BW_SESSION', 'BITWARDENCLI_APPDATA_DIR', 'OP_SESSION', 'OP_SERVICE_ACCOUNT_TOKEN', 'NODE_OPTIONS']) {
  assert.equal(env[key], undefined);
}
assert.equal(env.OP_BIOMETRIC_UNLOCK_ENABLED, 'true');
assert.equal(env.OP_CACHE, 'false');
const item = 'a'.repeat(26);
const vault = 'b'.repeat(26);
const row = {
  id: item, vault: { id: vault, name: 'Privada' }, title: 'Código', favorite: true,
  category: 'LOGIN', additional_information: 'ana', state: 'ACTIVE',
  urls: [{ href: 'https://op.invalid/login?skip=1' }],
  notes: 'not searchable'
};
if (args[0] === 'read') {
  const field = args[1].split('/').pop();
  assert.deepEqual(args, ['read', `op://${vault}/${item}/${field}`, '--no-newline']);
  assert.ok(['username', 'password'].includes(field));
  process.stdout.write(field === 'username' ? 'ana' : ' op example \n');
} else if (args[1] === 'get') {
  assert.deepEqual(args, ['item', 'get', item, '--vault', vault, '--otp']);
  process.stdout.write('012345\n');
} else {
  assert.deepEqual(args, ['item', 'list', '--categories', 'Login', '--format', 'json']);
  process.stdout.write(JSON.stringify([
    row,
    { id: 'c'.repeat(26), vault: { id: 'd'.repeat(26), name: 'Norte' }, title: 'Servidor', category: 'LOGIN' },
    { ...row, state: 'ARCHIVED' }, { ...row, category: 'PASSWORD' },
    { ...row, id: 'a'.repeat(20) + '/other' }, { ...row, vault: {id: '../bad', name: 'bad'} },
  ]));
}
