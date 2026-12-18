#!/usr/bin/env node
// Synthetic data only. No network, account or credential files.
const fs = require('node:fs');
const assert = require('node:assert/strict');
const args = process.argv.slice(2);
const token = Buffer.alloc(64, 17).toString('base64');
assert.deepEqual(args.splice(-2), ['--nointeraction', '--raw']);
assert(!process.env.NODE_OPTIONS);
assert(!process.env.BW_PASSWORD);
assert(!process.env.BW_CLIENTSECRET);
assert.equal(fs.realpathSync(process.env.BITWARDENCLI_APPDATA_DIR), fs.realpathSync(process.cwd()));
const id = 'ba419ec0-a413-4111-b8b6-aff6b822b02e';
const out = x => process.stdout.write(x);
if (args[0] === 'status') {
  const status = process.env.BW_SESSION === token ? 'unlocked' : 'locked';
  out(JSON.stringify({status, userId:'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'}));
}
else if (args[0] === 'unlock') {
  assert.deepEqual(args, ['unlock','--passwordfile','/dev/stdin']);
  assert.equal(process.env.BW_SESSION,undefined);
  if (fs.readFileSync('/dev/stdin','utf8') !== ' clave _ ficticia á \n') process.exit(1);
  out(token);
} else if (['lock','logout'].includes(args[0])) {
  assert.equal(process.env.BW_SESSION,undefined);
} else {
  assert.equal(process.env.BW_SESSION,token);
  if (args[0] === 'sync') out('ok');
  else if (args[0] === 'list') {
    const login = {username:'demo',password:'fake',totp:'unused',uris:[{uri:'https://ejemplo.invalid/path?skip=1'}]};
    const row = {id,name:'Código',type:1,reprompt:0,login};
    out(JSON.stringify([row,{...row,id:'bc259eef-5b3e-47fd-aaf4-90d4dd1318df',name:'Trabajo',favorite:true},
      {...row,reprompt:1},{...row,reprompt:undefined},{...row,type:2},{...row,id:'bad'},
      {...row,deletedDate:'today'},{...row,archivedDate:'yesterday'}].map(item=>item.id==='bad'?{...item,id:null}:item)));
  } else {
    assert.equal(args[0],'get');
    assert.equal(args[2],id);
    out({username:'demo',password:' demo example ',totp:'020304'}[args[1]]);
  }
}
