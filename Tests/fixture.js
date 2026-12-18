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
    const north = '11111111-1111-4111-8111-111111111111';
    const south = '22222222-2222-4222-8222-222222222222';
    const folder = '33333333-3333-4333-8333-333333333333';
    const child = '44444444-4444-4444-8444-444444444444';
    const shared = '55555555-5555-4555-8555-555555555555';
    const nested = '66666666-6666-4666-8666-666666666666';
    const other = '77777777-7777-4777-8777-777777777777';
    if (args[1] === 'organizations') {
      return out(JSON.stringify([{id:south,name:'Sur'},{id:north,name:'Norte'}]));
    }
    if (args[1] === 'folders') {
      if (fs.existsSync('no-folders')) process.exit(1);
      return out(JSON.stringify([{id:null,name:'No Folder'},{id:child,name:'Casa/Servicios'},{id:folder,name:'Casa'}]));
    }
    if (args[1] === 'collections') {
      return out(JSON.stringify([{id:shared,organizationId:north,name:'Equipo'},
        {id:nested,organizationId:north,name:'Equipo/Apps'},{id:other,organizationId:south,name:'Equipo'}]));
    }
    assert.equal(args[1],'items');
    const login = {username:'demo',password:'fake',totp:'unused',uris:[{uri:'https://ejemplo.invalid/path?skip=1'}]};
    const row = {id,name:'Código',type:1,reprompt:0,login};
    out(JSON.stringify([{...row,folderId:child,organizationId:null,collectionIds:null},
      {...row,id:'bc259eef-5b3e-47fd-aaf4-90d4dd1318df',name:'Trabajo',favorite:true,
        organizationId:north,collectionIds:[shared,nested]},
      {...row,id:'ec259eef-5b3e-47fd-aaf4-90d4dd1318df',name:'Portal',
        organizationId:south,collectionIds:[other],folderId:child},
      {...row,reprompt:1},{...row,reprompt:undefined},{...row,type:2},{...row,id:'bad'},
      {...row,deletedDate:'today'},{...row,archivedDate:'yesterday'}].map(item=>item.id==='bad'?{...item,id:null}:item)));
  } else {
    assert.equal(args[0],'get');
    assert.equal(args[2],id);
    out({username:'demo',password:' demo example ',totp:'020304'}[args[1]]);
  }
}
