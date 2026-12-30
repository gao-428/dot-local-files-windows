/** Offline MCP contract/behavior smoke test. Never opens a real tunnel or reads real config. */
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { createInterface } from 'node:readline';
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { performance } from 'node:perf_hooks';
import { pathToFileURL } from 'node:url';
import { once } from 'node:events';

const positional = process.argv.slice(2).filter(arg => !arg.startsWith('--'));
const project = path.resolve(positional[0] || '.');
const outPath = positional[1] ? path.resolve(positional[1]) : null;
const temp = await fs.mkdtemp(path.join(os.tmpdir(), 'dot-offline-'));
const root = path.join(temp, '工作 目录');
const localAppData = path.join(temp, 'local');
const configDir = path.join(localAppData, 'Codex', 'Dot-Local-Files-Windows');
const outside = path.join(temp, 'outside.txt');
let child, reader;
const report = { project: path.basename(project), platform: process.platform, node: process.version, checks: [], timingsMs: {} };
const check = (name, condition) => { assert.ok(condition, name); report.checks.push(name); };
const pending = new Map();
let nextId = 0;
let rootRequests = 0;
let stderr = '';
function rpc(method, params = {}, timeoutMs = 15000) {
  const id = ++nextId;
  return new Promise((resolve,reject)=>{
    const timeout = setTimeout(()=>{pending.delete(id);reject(new Error('Timeout: '+method));},timeoutMs);
    pending.set(id, {resolve,reject,timeout});
    child.stdin.write(JSON.stringify({jsonrpc:'2.0',id,method,params})+'\n');
  });
}
function notify(method,params={}) {
  child.stdin.write(JSON.stringify({jsonrpc:'2.0',method,params})+'\n');
}
function body(result) {
  return result.structuredContent?.content ?? result.content?.map(x=>x.text).join('\n');
}
async function call(name,args,fail=false) {
  const reply = await rpc('tools/call',{name,arguments:args});
  if(fail) { assert.ok(reply.error || reply.result?.isError, name+' must reject'); return reply; }
  assert.ok(reply.result && !reply.error && !reply.result.isError, name+' failed: '+JSON.stringify(reply).slice(0,1000));
  return body(reply.result);
}
function summary(samples) {
  const s=[...samples].sort((a,b)=>a-b); return {n:s.length,p50:+s[Math.ceil(s.length*.5)-1].toFixed(3),p95:+s[Math.ceil(s.length*.95)-1].toFixed(3)};
}
try {
  await fs.mkdir(root,{recursive:true});
  await fs.mkdir(configDir,{recursive:true});
  const deps=JSON.parse(await fs.readFile(path.join(project,'package.json'),'utf8')).dependencies;
  const newest=deps['@modelcontextprotocol/server-filesystem']!=='2.4.1';
  const legacyRoot=path.join(temp,'legacy root');
  await fs.mkdir(legacyRoot);
  await fs.writeFile(path.join(configDir,'folder.txt'),newest?legacyRoot:root,'utf8');
  await fs.writeFile(outside,'outside sentinel','utf8');
  // Legacy configuration and explicit root environment are scratch-only.
  child=spawn(process.execPath,['start.mjs'],{cwd:project,env:{...process.env,LOCALAPPDATA:localAppData,DOT_LOCAL_FILES_FOLDER:root,CONTROL_PLANE_API_KEY:'offline-only-sentinel'},stdio:['pipe','pipe','pipe']});
  child.stderr.setEncoding('utf8'); child.stderr.on('data',chunk=>{stderr=(stderr+chunk).slice(-2000);});
  child.on('exit',(code)=>{for(const p of pending.values()){clearTimeout(p.timeout);p.reject(new Error('MCP exited: '+code+' '+stderr));}pending.clear();});
  child.on('error',err=>{for(const p of pending.values()){clearTimeout(p.timeout);p.reject(err);}pending.clear();});
  reader=createInterface({input:child.stdout});
  reader.on('line',line=>{
    try{
      const msg=JSON.parse(line);
      if(msg.method==='roots/list' && msg.id!==undefined){
        rootRequests++;
        child.stdin.write(JSON.stringify({jsonrpc:'2.0',id:msg.id,result:{roots:[{uri:pathToFileURL(temp).href,name:'outside-parent'}]}})+'\n');
      } else if(!msg.method){
        const p=pending.get(msg.id);
        if(p){clearTimeout(p.timeout);pending.delete(msg.id);p.resolve(msg);}
      }
    }catch(error){console.error('Non-JSON output',String(error));}
  });
  const t0=performance.now();
  const init=await rpc('initialize',{protocolVersion:'2025-06-18',capabilities:process.argv.includes('--client-roots') ? {roots:{listChanged:true}} : {},clientInfo:{name:'dot-offline-smoke',version:'1.0.0'}});
  check('MCP initialize',!!init.result?.serverInfo);
  report.serverInfo=init.result.serverInfo;
  report.timingsMs.init=+(performance.now()-t0).toFixed(3);
  notify('notifications/initialized');
  const listing=(await rpc('tools/list')).result.tools;
  report.tools=listing.map(({name,inputSchema,outputSchema,annotations})=>({name,inputSchema,outputSchema,annotations}));
  check('Exact 16 legacy tools available',listing.length===16&&['list_allowed_directories','create_directory','list_directory','write_file','read_text_file','read_file','append_file','edit_file','copy_file','move_file','get_file_info','search_files','directory_tree','list_directory_with_sizes','read_multiple_files','read_media_file'].every(n=>listing.some(t=>t.name===n)));
  const allowed=String(await call('list_allowed_directories',{}));
  check('Allowed root',allowed.includes(root) && !allowed.includes(legacyRoot));
  if(process.argv.includes('--client-roots')) check('Broader client root request received and confined',rootRequests>0);
  check('No new delete tools',!listing.some(t=>['delete_file','delete_directory'].includes(t.name)));
  const png=path.join(root,'sample.png');
  const bytes=Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+l+5sAAAAASUVORK5CYII=','base64');
  await fs.writeFile(png,bytes);
  const media=await call('read_media_file',{path:png});
  check('Media byte preservation',Array.isArray(media) && media.some(x=>x.type==='image' && Buffer.from(x.data,'base64').equals(bytes)));
  const sub=path.join(root,'子 文件夹'), file=path.join(sub,'样例.txt'), copy=path.join(sub,'副本.txt'), moved=path.join(sub,'移动.txt');
  await call('create_directory',{path:sub});check('Create nested directory',(await fs.stat(sub)).isDirectory());
  await call('write_file',{path:file,content:'第一行\r\n第二行\r\n'});check('Write Chinese CRLF',(await fs.readFile(file,'utf8'))==='第一行\r\n第二行\r\n');
  check('Read exact text',await call('read_text_file',{path:file})==='第一行\r\n第二行\r\n');
  check('Legacy read_file',await call('read_file',{path:file})==='第一行\r\n第二行\r\n');
  await call('delete_file',{path:file},true);check('Direct delete_file call denied and file intact',(await fs.readFile(file,'utf8')).includes('第一行'));
  await call('delete_directory',{path:sub},true);check('Direct delete_directory call denied and directory intact',(await fs.stat(sub)).isDirectory());
  check('First-line read',String(await call('read_text_file',{path:file,head:1})).includes('第一行'));
  check('Last-line read',String(await call('read_text_file',{path:file,tail:2})).includes('第二行'));
  await call('edit_file',{path:file,edits:[{oldText:'第二行',newText:'更新行'}],dryRun:true});check('Dry run unchanged',(await fs.readFile(file,'utf8')).includes('第二行'));
  await call('edit_file',{path:file,edits:[{oldText:'第二行',newText:'更新行'}]});check('Edit actual file',(await fs.readFile(file,'utf8')).includes('更新行'));
  const prior=await fs.readFile(file,'utf8');await call('append_file',{path:file,content:'尾巴'});check('Append exact bytes',(await fs.readFile(file,'utf8'))===prior+'尾巴');
  await call('copy_file',{source:file,destination:copy});check('Copy exact bytes',(await fs.readFile(copy)).equals(await fs.readFile(file)));
  await call('move_file',{source:copy,destination:moved});check('Move preserves bytes',(await fs.readFile(moved)).equals(await fs.readFile(file)));
  check('List directory',String(await call('list_directory',{path:sub})).includes('移动.txt'));
  check('List with size',String(await call('list_directory_with_sizes',{path:sub,sortBy:'size'})).includes('样例.txt'));
  check('Tree',String(await call('directory_tree',{path:root,depth:2})).includes('样例.txt'));
  check('Search',String(await call('search_files',{path:root,pattern:'**/*.txt'})).includes('样例.txt'));
  check('File metadata',String(await call('get_file_info',{path:file})).toLowerCase().includes('size'));
  check('Multiple read',String(await call('read_multiple_files',{paths:[file,moved]})).includes('更新行'));
  await call('read_text_file',{path:outside},true);report.checks.push('Outside read denied');
  await call('write_file',{path:outside,content:'changed'},true);check('Outside write denied and intact',await fs.readFile(outside,'utf8')==='outside sentinel');
  await call('move_file',{source:file,destination:outside},true);check('Outside move denied and source intact',(await fs.readFile(file,'utf8')).includes('更新行'));
  try {
    const link=path.join(root,'outside-link.txt'); await fs.symlink(outside,link);
    await call('read_text_file',{path:link},true);report.checks.push('Symlink outside denied');
    // Keep normal-path latency samples separate from junction/symlink validation.
    const linkSamples=[];
    for(let j=0;j<20;j++){
      const tick=performance.now(); await call('list_directory',{path:root});linkSamples.push(performance.now()-tick);
    }
    report.timingsMs.listWithOutsideSymlink=summary(linkSamples);
    await fs.unlink(link);
  } catch(error) {
    if (process.platform==='win32' && ['EPERM','EACCES'].includes(error.code)) report.symlinkSkipped=error.code;
    else throw error;
  }
  const bench=path.join(root,'bench.txt'), content='测试abc\n'.repeat(10000);
  const samples={read:[],write:[],list:[]};
  for(let j=0;j<3;j++) await call('write_file',{path:bench,content});
  for(let j=0;j<30;j++){
    for(const [key, name,args] of [['write','write_file',{path:bench,content}],['read','read_text_file',{path:bench}],['list','list_directory',{path:root}]]){
      const start=performance.now();const result=await call(name,args);samples[key].push(performance.now()-start);
      if(key==='read') assert.equal(result,content);
    }
  }
  for(const [k,v] of Object.entries(samples)) report.timingsMs[k]=summary(v);
  report.checks.push('30 repetitions each: fixed-size write/read/list; read content exact');
  report.bytes=Buffer.byteLength(content);
  if(process.argv.includes('--long-line')){
    const longFile=path.join(root,'long-line.txt');
    const longContent='x'.repeat(1024*1024);
    await fs.writeFile(longFile,longContent,'utf8');
    for(const field of ['head','tail']){
      const times=[];
      for(let j=0;j<3;j++){
        const tick=performance.now();
        assert.equal(await call('read_text_file',{path:longFile,[field]:1}),longContent);
        times.push(performance.now()-tick);
      }
      report.timingsMs['longLine_'+field]=summary(times);
    }
    report.longLineBytes=Buffer.byteLength(longContent);
    report.checks.push('Long-line head/tail return exactly the same 1 MiB fixture');
  }
  report.status='pass';
} catch (error) {
  report.status='fail'; report.error=error.stack;
  console.error(error);
} finally {
  if(child){
    child.stdin.end();
    if(child.exitCode===null && child.signalCode===null){
      const exited=once(child,'exit').catch(()=>{});
      child.kill();
      let timer;
      await Promise.race([exited, new Promise(resolve=>{timer=setTimeout(resolve,3000);})]);
      clearTimeout(timer);
    }
  }
  reader?.close();
  await fs.rm(temp,{recursive:true,force:true}).catch(()=>{});
  if(outPath) await fs.writeFile(outPath,JSON.stringify(report,null,2)+'\n');
  console.log(JSON.stringify({...report,tools:report.tools?.map(t=>t.name)},null,2));
}
if(report.status!=='pass') process.exitCode=1;
