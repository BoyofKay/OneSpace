// D144 retention: removes the files of items cleared after their 30-day
// restore period. Called by the scheduler only when files are waiting; needs
// the Vault-held cleanup secret (the same one as the shared-media worker).
// The database leases only files no row uses any more; this worker deletes
// them with Storage.remove, never by deleting storage.objects rows (which
// would orphan the bytes).
import {createClient} from "npm:@supabase/supabase-js@2.58.0";
import {qaVaultSecretMatches} from "../_shared/qa_worker_secret.ts";

const env=(key:string)=>(Deno.env.get(key)??"").trim();
const json=(status:number,body:Record<string,unknown>)=>
 new Response(JSON.stringify(body),{status,headers:{
  "content-type":"application/json","cache-control":"no-store",
  "x-content-type-options":"nosniff",
 }});

// Every OneSpace bucket that holds user files (shared and personal).
const BUCKETS=new Set([
 "onespace-note-images","onespace-memory-photos","onespace-trip-documents",
 "onespace-activity-media","onespace-activity-voice","onespace-share-in",
 "onespace-private-note-images","onespace-private-memory-photos","onespace-private-trip-documents",
 "onespace-private-activity-media","onespace-private-activity-voice","onespace-private-share-in",
]);
const UUID=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
type Job={bucket_id:string;object_path:string;lease_id:string};

export function safeJob(raw:unknown):Job|null{
 if(!raw||typeof raw!=="object")return null;
 const {bucket_id,object_path,lease_id}=raw as Record<string,unknown>;
 if(typeof bucket_id!=="string"||!BUCKETS.has(bucket_id))return null;
 if(typeof lease_id!=="string"||!UUID.test(lease_id))return null;
 if(typeof object_path!=="string"||object_path.length<3||object_path.length>400||
    object_path.startsWith("/")||object_path.includes("..")||object_path.includes("\\")||
    object_path.includes("*")||object_path.endsWith("/"))return null;
 return {bucket_id,object_path,lease_id};
}

Deno.serve(async(req:Request)=>{
 if(req.method!=="POST")return json(405,{error:"POST required"});
 const url=env("SUPABASE_URL");
 const service=env("SUPABASE_SERVICE_ROLE_KEY");
 let projectUrl:URL;
 try{projectUrl=new URL(url);}catch{return json(503,{error:"Backend not configured"});}
 if(projectUrl.protocol!=="https:"||
   !["ugwrpeduzyzrujkizqfo.supabase.co","letcgxbnblohhfyeuigz.supabase.co"].includes(projectUrl.hostname)||
   !service)return json(503,{error:"Backend verification failed"});
 const db=createClient(url,service,{auth:{persistSession:false,autoRefreshToken:false}});
 if(!await qaVaultSecretMatches(db,"onespace_qa_media_purge_secret",
   req.headers.get("x-onespace-qa-media-purge-secret")))
  return json(401,{error:"Unauthorized"});

 let claimed:unknown[];
 try{
  const {data,error}=await db.rpc("retention_claim_files",{p_limit:20});
  if(error||!Array.isArray(data))throw new Error("lease");
  claimed=data;
 }catch{return json(503,{error:"Retention file queue unavailable"});}

 let removed=0,failed=0,invalid=0,ackFailed=0;
 for(const raw of claimed){
  const job=safeJob(raw);
  if(!job){invalid++;continue;} // left leased; retried later, then reviewed
  let ok=false,message:string|null=null;
  try{
   const {error}=await db.storage.from(job.bucket_id).remove([job.object_path]);
   ok=!error;
   if(error)message=error.message?.slice(0,200)??"remove failed";
  }catch(e){message=String(e).slice(0,200);}
  try{
   const {data,error}=await db.rpc("retention_ack_file",{
    p_bucket_id:job.bucket_id,p_object_path:job.object_path,p_lease_id:job.lease_id,
    p_succeeded:ok,p_error:message,
   });
   if(error||data!==true)throw new Error("ack");
   if(ok)removed++;else failed++;
  }catch{ackFailed++;}
 }
 const allOk=failed===0&&invalid===0&&ackFailed===0;
 return json(allOk?200:503,{claimed:claimed.length,removed,failed,invalid,ack_failed:ackFailed});
});
