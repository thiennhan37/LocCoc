// Invoked inside the disposable Moments integration stack after the AI fixture starts.
import assert from 'node:assert/strict';
import {execFileSync,spawn} from 'node:child_process';
import {randomUUID} from 'node:crypto';
import {openSync,closeSync,readFileSync,writeFileSync} from 'node:fs';
import {createServer} from 'node:http';
import {createRequire} from 'node:module';
import {once} from 'node:events';
import {resolve} from 'node:path';
import {pathToFileURL} from 'node:url';
import {setTimeout as delay} from 'node:timers/promises';

const root=resolve(import.meta.dirname,'../..'), env=process.env;
assert.match(env.PILOT_POSTGRES_CONTAINER??'',/^loccoc-moment-check-[a-f0-9]{8}-postgres$/);
assert.match(env.POST_TEST_DB_URL??'',/^jdbc:postgresql:\/\/127\.0\.0\.1:\d+\/moment_test$/);
assert.match(env.QDRANT_URL??'',/^http:\/\/127\.0\.0\.1:\d+$/);
const coco=env.MOMENT_PILOT_COCO==='1';
const validation=env.MOMENT_PILOT_VAL2017==='1';
const directory=resolve(root,validation?'logs/coco-val2017':coco?'logs/coco-gemini':'logs/moment-dimensions');
const read=name=>JSON.parse(readFileSync(resolve(directory,name),'utf8'));
const manifest=read('manifest.json'), vectors=read('native-images-768.json'), labels=read('description-pilot-v1.json');
const challenge=env.MOMENT_PILOT_CHALLENGE==='1', reports=resolve(root,'docs/reports');
const calibration=challenge?JSON.parse(readFileSync(resolve(reports,'2026-12-14-image-gemini.json'),'utf8')).config:null;
const queryData=read(challenge && !coco?'query-challenge-v1.json':'query-pilot-v1.json');
const queries=Object.keys(queryData).filter(q=>q!=='phương tiện đường bộ');
assert.equal(queries.length,validation?72:10);
if (validation) assert.equal(manifest.items.length,160);
const owner=randomUUID(), album=randomUUID();
const items=manifest.items.map((item,i)=>({...item,id:`00000000-0000-4000-8000-${String(i+1).padStart(12,'0')}`}));
const byId=new Map(items.map(x=>[x.id,x.label]));
const quote=value=>"'"+String(value).replaceAll("'","''")+"'";
const statements=[];
for (const item of items) {
  assert.equal(vectors[item.sha256]?.vector.length,768);
  statements.push(`INSERT INTO moments(id,owner_id,media_key,media_type,caption,asset_id,album_id,index_status,captured_at)
    VALUES(${[item.id,owner,'/posts/media/'+item.id,0,item.caption,item.id,album,'ready',item.capturedAt].map(quote)})`);
  statements.push(`INSERT INTO moment_image_descriptions(id,asset_id,asset_version,config_version,labels_json)
    VALUES(${[randomUUID(),item.id,1,'v1',JSON.stringify(labels[item.sha256].description)].map(quote)})`);
}
execFileSync('docker',['exec','-i',env.PILOT_POSTGRES_CONTAINER,'psql','-v','ON_ERROR_STOP=1','-U','postgres','-d','moment_test'],
  {input:'BEGIN;\n'+statements.join(';\n')+';\nCOMMIT;\n',stdio:['pipe','ignore','pipe']});
const inserted=await fetch(env.QDRANT_URL+'/collections/moments_gemini2_d768_v1/points?wait=true',{
  method:'PUT',headers:{'content-type':'application/json','api-key':env.QDRANT_API_KEY},
  body:JSON.stringify({points:items.map(i=>({id:i.id,vector:vectors[i.sha256].vector,payload:{
    ownerId:owner,assetId:i.id,assetVersion:1,albumId:album,profileId:'gemini2-d768-imgv1-queryv1',capturedAt:i.capturedAt}}))})});
assert.equal(inserted.status,200);
const iam=createServer((req,res)=>{
  res.writeHead(req.url==='/users/me' && req.headers.authorization==='Bearer pilot'?200:401,{'content-type':'application/json'});
  res.end(JSON.stringify({id:owner}));
});
iam.listen(0,'127.0.0.1');await once(iam,'listening');
const require=createRequire(resolve(root,'api-gateway/package.json'));
require('reflect-metadata');
const {Test}=require('@nestjs/testing'), {ConfigService}=require('@nestjs/config');
const load=name=>import(pathToFileURL(resolve(root,'api-gateway/dist/'+name+'.js')));
const {ServiceProxyController}=await load('service-proxy.controller'), {configureGateway}=await load('bootstrap');
const cfg={CORS_ORIGINS:'https://fixture.test'};
const module=await Test.createTestingModule({controllers:[ServiceProxyController],providers:[
  {provide:ConfigService,useValue:{get:k=>cfg[k],getOrThrow:k=>cfg[k]}}]}).compile();
const gateway=module.createNestApplication({logger:false});configureGateway(gateway);
const results={};
try {
  await gateway.listen(0,'127.0.0.1');
  let trials=[['B',0,0],['C',1,0],['E0',2,0]];
  if (challenge) trials=[['B',0,0],['C',calibration.weight,0],['calibrated',calibration.weight,calibration.threshold]];
  if (validation) trials=[['before',0,0],['after',0,0],['half',0,0]];
  for (const [variant,weight,threshold] of trials) {
    if (variant==='half') {
      // Simulate an album with only half of its description jobs completed.
      const ids=items.filter((item,i)=>i%2===1).map(item=>quote(item.id));
      execFileSync('docker',['exec','-i',env.PILOT_POSTGRES_CONTAINER,'psql','-v','ON_ERROR_STOP=1','-U','postgres','-d','moment_test'],
        {input:'DELETE FROM moment_image_descriptions WHERE asset_id IN ('+ids.join(',')+');',stdio:['pipe','ignore','pipe']});
    }
    const reserve=createServer();reserve.listen(0,'127.0.0.1');await once(reserve,'listening');
    const port=reserve.address().port;await new Promise(done=>reserve.close(done));
    cfg.POST_SERVICE_URL='http://127.0.0.1:'+port;
    const logPath=resolve(coco||validation?directory:resolve(root,'logs'),'moment-gateway-'+variant+'.log');
    const log=openSync(logPath,'w');
    const currentJar=env.MOMENT_PILOT_JAR??resolve(root,'post-service/target/post-service-0.0.1-SNAPSHOT.jar');
    const jar=variant==='before'?(env.MOMENT_BASELINE_JAR??currentJar):currentJar;
    const post=spawn('java',['-jar',jar,
      '--server.address=127.0.0.1'],{cwd:root,stdio:['ignore',log,log],windowsHide:true,
      env:{...env,POST_PORT:String(port),POST_WORKER_ENABLED:'false',POST_ACCOUNT_EVENTS_ENABLED:'false',
        POST_DB_URL:env.POST_TEST_DB_URL,POST_DB_PASSWORD:env.POST_TEST_DB_PASSWORD,POST_DB_USER:'postgres',
        POST_DB_DDL_AUTO:'validate',POST_AI_SERVICE_URL:env.AI_SERVICE_URL,
        POST_S3_ENDPOINT:env.POST_S3_TEST_ENDPOINT,POST_S3_ACCESS_KEY:env.MOMENTS_S3_ACCESS_KEY,
        POST_S3_SECRET_KEY:env.MOMENTS_S3_SECRET_KEY,SEARCH_DESCRIPTION_WEIGHT:String(weight),
        SEARCH_OBJECT_RERANK_ENABLED:String(variant==='after'||variant==='half'),
        SEARCH_MIN_FUSED_SCORE:String(threshold),SEARCH_EVALUATION_OWNER:owner,USER_SERVICE_URL:'http://127.0.0.1:'+iam.address().port}});
    try {
      let ready=false;
      for(let i=0;i<100 && post.exitCode===null;i++) {
        try { ready=(await fetch(cfg.POST_SERVICE_URL+'/moments')).status===401; } catch {}
        if(ready)break;
        await delay(500);
      }
      assert.ok(ready,'Post readiness failed for '+variant);
      const measurements=[];
      for(let round=0;round<4;round++) for(let i=0;i<queries.length;i++) {
        const query=queries[(i+round)%queries.length];
        const start=performance.now();
        const res=await fetch((await gateway.getUrl())+'/moments/search',{method:'POST',
          headers:{authorization:'Bearer pilot','content-type':'application/json'},
          body:JSON.stringify({query,albumId:album,limit:validation?50:10,requireSemantic:true}),signal:AbortSignal.timeout(15000)});
        const body=await res.json(),elapsed=performance.now()-start;
        assert.equal(res.status,200);assert.equal(body.mode,'hybrid');
        const ranking=body.items.map(item=>{assert.ok(byId.has(item.id));return byId.get(item.id);});
        measurements.push({query,round,requestId:body.requestId,latencyMs:Math.round(100*elapsed)/100,ranking});
      }
      results[variant]=measurements;
      console.log('Gateway pilot',variant,measurements.length,'successful queries');
    } finally {
      if(post.exitCode===null && post.signalCode===null) { const stopped=once(post,'exit');post.kill();await stopped; }
      closeSync(log);
    }
    const traces=new Map();
    for(const line of readFileSync(logPath,'utf8').split(/\r?\n/)) {
      const match=line.match(/Moment evaluation request=([\da-f-]+).* metadata=\[([^\]]*)\] descriptions=\[([^\]]*)\]/);
      if(match) traces.set(match[1],match.slice(2).map(group=>group?group.split(', ').map(id=>byId.get(id)):[]));
    }
    for(const row of results[variant]) {
      assert.ok(traces.has(row.requestId),'Missing request trace');
      [row.metadata,row.descriptions]=traces.get(row.requestId);
    }
  }
  const artifact=challenge?{config:calibration,variants:results}:results;
  const filename=challenge?'2026-12-14-image-challenge.json':'2026-12-14-image-gateway.json';
  const output=coco||validation?resolve(directory,'gateway.json'):resolve(reports,filename);
  writeFileSync(output,JSON.stringify(artifact,null,2)+'\n');
} finally {
  await gateway.close();await new Promise(done=>iam.close(done));
}
