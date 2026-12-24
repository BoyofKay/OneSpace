import assert from "node:assert/strict";
import {test} from "node:test";
import {generateKeyPairSync} from "node:crypto";
const pem=generateKeyPairSync("rsa",{modulusLength:2048,
 publicKeyEncoding:{type:"spki",format:"pem"},
 privateKeyEncoding:{type:"pkcs8",format:"pem"}}).privateKey;
const vault="fake-vault-secret";
let env,handler,calls,messages;
globalThis.Deno={env:{get:k=>env[k]},serve:fn=>{handler=fn}};
await import("../functions/onespace-push-delivery/index.ts");
function setup({envSecret,vaultReply=()=>Response.json(vault),task={}}={}){
 env={SUPABASE_URL:"https://example.supabase.co",SUPABASE_SERVICE_ROLE_KEY:"fake-service",
  ONESPACE_FIREBASE_SERVICE_ACCOUNT_JSON:JSON.stringify(
   {project_id:"p",client_email:"a@example.com",private_key:pem}),
  ONESPACE_PUSH_CRON_SECRET:envSecret};
 calls=[];messages=[];
 globalThis.fetch=async (url,init)=>{
  const a=String(url);calls.push(a.split("/").pop());
  if(a.endsWith("/rpc/push_worker_secret"))return vaultReply();
  if(a==="https://oauth2.googleapis.com/token")return Response.json({access_token:"t"});
  if(a.endsWith("/rpc/claim_push_outbox"))return Response.json(
   [{delivery_id:"d",registration_token:"r",notification_id:"n",title:"T",body:"B",tag:"x",...task}]);
  if(a.endsWith("/messages:send")){messages.push(JSON.parse(init.body).message);return Response.json({name:"m"});}
  if(a.endsWith("/rpc/complete_push_delivery"))return Response.json(null);
  throw Error("unexpected call "+a);
 };
}
const call=secret=>handler(new Request("https://example.supabase.co/f",
 {method:"POST",headers:secret?{"x-onespace-push-secret":secret}:{}}));
test("without an env secret the Vault secret authorizes delivery",async()=>{
 setup();const r=await call(vault);
 assert.equal(r.status,200);
 assert.deepEqual(await r.json(),{processed:1,sent:1,retried:0,invalid:0});
});
test("a wrong secret never reaches the queue",async()=>{
 setup();assert.equal((await call("wrong")).status,401);
 assert.deepEqual(calls,["push_worker_secret"]);
});
test("a missing header is refused without any backend call",async()=>{
 setup();assert.equal((await call()).status,401);assert.deepEqual(calls,[]);
});
test("an unavailable or empty Vault secret fails closed",async()=>{
 for(const vaultReply of [()=>Response.json({code:"X"},{status:500}),()=>Response.json(null)]){
  setup({vaultReply});assert.equal((await call(vault)).status,503);
  assert.deepEqual(calls,["push_worker_secret"]);
 }
});
test("a configured env secret still wins",async()=>{
 setup({envSecret:"env-secret"});assert.equal((await call(vault)).status,401);
 assert.equal((await call("env-secret")).status,200);
 assert.ok(!calls.includes("push_worker_secret"));
});
const reminder={rich:true,locale:"ar",action_set:"reminder",action_token:"a".repeat(64)};
test("older app versions and backends without 0354 keep the plain notification",async()=>{
 for(const task of [{},{platform:"android",rich:false,action_set:null,action_token:null}]){
  setup({task});await call(vault);const m=messages[0];
  assert.deepEqual(m.notification,{title:"T",body:"B"});
  assert.deepEqual(m.data,{type:"notification",notification_id:"n"});
  assert.equal(m.apns.payload.aps.category,undefined);
 }
});
test("a rich Android phone gets data only, with its buttons",async()=>{
 setup({task:{platform:"android",...reminder}});await call(vault);const m=messages[0];
 assert.equal(m.notification,undefined);assert.equal(m.android.priority,"high");
 assert.deepEqual(m.data,{type:"notification",notification_id:"n",title:"T",body:"B",tag:"x",
  locale:"ar",action_set:"reminder",action_token:"a".repeat(64)});
});
test("a rich iPhone still gets an alert, plus the button category",async()=>{
 setup({task:{platform:"ios",...reminder}});await call(vault);const m=messages[0];
 assert.deepEqual(m.notification,{title:"T",body:"B"});
 assert.equal(m.apns.payload.aps.category,"onespace_reminder_ar");
 assert.equal(m.data.action_token,"a".repeat(64));
});
test("every data value is a string, as FCM requires",async()=>{
 setup({task:{platform:"android",rich:true,locale:null,action_set:null,action_token:null,summary:true}});
 await call(vault);assert.ok(Object.values(messages[0].data).every(v=>typeof v==="string"));
});
test("an idea carries its button and picture; iPhone uses the fixed View button",async()=>{
 const idea={rich:true,locale:"en",action_set:"open",cta:"Plan a trip",art:"trips"};
 setup({task:{...idea,platform:"android"}});await call(vault);
 assert.equal(messages[0].notification,undefined);
 assert.equal(messages[0].data.cta,"Plan a trip");
 assert.equal(messages[0].data.art,"trips");
 assert.equal(messages[0].data.action_set,"open");
 setup({task:{...idea,platform:"ios"}});await call(vault);
 assert.equal(messages[0].apns.payload.aps.category,"onespace_view_en");
});
