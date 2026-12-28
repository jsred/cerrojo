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
const note = {id:'aaaaaaaa-1234-4000-8000-000000000001',name:'Viaje',type:2,reprompt:0,
  secureNote:{type:0},notes:'Reserva privada\nSegunda línea con acentos.'};
const card = {id:'aaaaaaaa-1234-4000-8000-000000000002',name:'Compras',type:3,reprompt:0,
  card:{brand:'Visa',cardholderName:'Persona de prueba',number:'0000111122223333',
    expMonth:'07',expYear:'2032',code:'012'},fields:[{type:1,name:'PIN',value:'9876'}]};
const out = x => process.stdout.write(x);
if (args[0] === 'status') {
  if (fs.existsSync('bw-status-failed')) process.exit(1);
  if (fs.existsSync('bw-disconnected')) return out(JSON.stringify({status:'unauthenticated'}));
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
  if (args[0] === 'sync') {
    fs.appendFileSync('bw-sync.calls', 's');
    if (fs.existsSync('bw-offline')) process.exit(1);
    out('ok');
  }
  else if (args[0] === 'create') {
    assert.deepEqual(args, ['create', 'item']);
    const raw = fs.readFileSync(0, 'utf8');
    const data = JSON.parse(Buffer.from(raw, 'base64'));
    if (data.name === 'error') process.exit(1);
    if (data.name === 'invalid') return out('{}');
    if (data.name === 'slow') return setTimeout(() => out('{}'), 2000);
    assert.equal(data.name, 'Prueba');
    if (data.type === 1) {
      assert.equal(data.login.password, ' clave á ');
      assert.equal(data.login.username, 'demo');
      assert.deepEqual(data.login.uris, [{uri:'https://example.invalid/path'}]);
      assert.equal(data.folderId, '44444444-4444-4444-8444-444444444444');
    } else if (data.type === 2) {
      assert.deepEqual(data.secureNote, {type:0});
      assert.equal(data.notes, 'á\n'.repeat(30000));
      assert.equal(data.login, undefined);
    } else {
      assert.equal(data.type, 3);
      assert.equal(data.organizationId, '11111111-1111-4111-8111-111111111111');
      assert.deepEqual(data.collectionIds, ['66666666-6666-4666-8666-666666666666']);
      assert.deepEqual(data.card, {number:'0000',brand:'Amex',expMonth:'03',expYear:'2032',code:'001'});
      assert.deepEqual(data.fields, [{name:'Tipo de tarjeta',type:0,value:'Débito'}]);
    }
    out(JSON.stringify({...data, id:'eeeeeeee-eeee-4eee-8eee-eeeeeeeeeeee'}));
  }
  else if (args[0] === 'list') {
    const north = '11111111-1111-4111-8111-111111111111';
    const south = '22222222-2222-4222-8222-222222222222';
    const folder = '33333333-3333-4333-8333-333333333333';
    const child = '44444444-4444-4444-8444-444444444444';
    const shared = '55555555-5555-4555-8555-555555555555';
    const nested = '66666666-6666-4666-8666-666666666666';
    const other = '77777777-7777-4777-8777-777777777777';
    if (args[1] === 'organizations') {
      // Let the panel test release this read independently of item reads.
      const wait = new Int32Array(new SharedArrayBuffer(4));
      const deadline = Date.now() + 15000;
      while (fs.existsSync('hold-locations') && Date.now() < deadline) Atomics.wait(wait, 0, 0, 20);
      return out(JSON.stringify([{id:south,name:'Sur'},{id:north,name:'Norte'}]));
    }
    if (args[1] === 'folders') {
      if (fs.existsSync('no-folders')) process.exit(1);
      const rows = [{id:child,name:'Casa/Servicios'},{id:folder,name:'Casa'}];
      rows.push({object:'folder',id:fs.existsSync('legacy-folders') ? null : '',name:'No Folder'});
      if (fs.existsSync('bad-folder-id')) rows.push({id:'invalid',name:'Bad folder'});
      return out(JSON.stringify(rows));
    }
    if (args[1] === 'collections') {
      return out(JSON.stringify([{id:shared,organizationId:north,name:'Equipo'},
        {id:nested,organizationId:north,name:'Equipo/Apps'},{id:other,organizationId:south,name:'Equipo'}]));
    }
    assert.equal(args[1],'items');
    const wait = new Int32Array(new SharedArrayBuffer(4));
    const deadline = Date.now() + 15000;
    while (fs.existsSync('hold-items') && Date.now() < deadline) Atomics.wait(wait, 0, 0, 20);
    if (fs.existsSync('fail-items')) process.exit(1);
    const login = {username:'demo',password:'fake',totp:'unused',uris:[{uri:'https://ejemplo.invalid/path?skip=1'}]};
    const row = {id,name:'Código',type:1,reprompt:0,login};
    const extra = fs.existsSync('extra-login') ?
      [{...row,id:'ab259eef-5b3e-47fd-aaf4-90d4dd1318df',name:'A Código'}] : [];
    out(JSON.stringify([...extra,{...row,reprompt:fs.existsSync('reprompt') ? 1 : 0,folderId:child,organizationId:null,collectionIds:null},
      {...row,id:'bc259eef-5b3e-47fd-aaf4-90d4dd1318df',name:'Trabajo',favorite:true,
        organizationId:north,collectionIds:[shared,nested]},
      {...row,id:'ec259eef-5b3e-47fd-aaf4-90d4dd1318df',name:'Portal',
        organizationId:south,collectionIds:[other],folderId:child},
      {...row,reprompt:1},{...row,reprompt:undefined},note,card,{...row,type:999},{...note,reprompt:1},{...row,id:'bad'},
      {...row,deletedDate:'today'},{...row,archivedDate:'yesterday'}].map(item=>item.id==='bad'?{...item,id:null}:item)));
  } else {
    assert.equal(args[0],'get');
    if (args[1] === 'item') {
      assert.equal(args.length,3);
      const record = [note,card,{id,type:1,reprompt:fs.existsSync('reprompt') ? 1 : 0,login:{username:'demo',password:'fake',totp:'unused'}}]
        .find(x=>x.id===args[2]);
      assert(record);
      return out(JSON.stringify(record));
    }
    assert.equal(args[2],id);
    out({username:'demo',password:' demo example ',totp:'020304'}[args[1]]);
  }
}
