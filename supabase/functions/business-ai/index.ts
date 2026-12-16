import {createClient} from 'https://esm.sh/@supabase/supabase-js@2.49.1';
const headers={'Access-Control-Allow-Origin':'*','Access-Control-Allow-Headers':'authorization, apikey, content-type, x-client-info','Content-Type':'application/json'};
const reply=(body:unknown,status=200)=>new Response(JSON.stringify(body),{status,headers});
Deno.serve(async req=>{if(req.method==='OPTIONS')return new Response(null,{headers});if(req.method!=='POST')return reply({error:'Method not allowed'},405);try{
const auth=req.headers.get('Authorization');if(!auth)return reply({error:'Unauthorized'},401);
const db=createClient(Deno.env.get('SUPABASE_URL')!,Deno.env.get('SUPABASE_ANON_KEY')!,{global:{headers:{Authorization:auth}}});
const {data:{user}}=await db.auth.getUser();if(!user)return reply({error:'Unauthorized'},401);
const {organization_id,question}=await req.json();if(typeof question!=='string'||!question.trim()||question.length>2000)return reply({error:'Invalid question'},400);
const allowed=await db.rpc('can_business_tool',{p_org:organization_id,p_module:'ai_assistant'});if(allowed.error||allowed.data!==true)return reply({error:'Access denied'},403);
const [stock,sales]=await Promise.all([db.from('inventory_balances').select('stock,low_stock').eq('organization_id',organization_id).eq('archived',false).limit(1000),db.from('sales_invoices').select('total').eq('organization_id',organization_id).gte('created_at',new Date(Date.now()-30*86400000).toISOString()).limit(1000)]);
const context={inventory:stock.error?'Unavailable':{sampleSize:stock.data.length,lowStock:stock.data.filter(x=>Number(x.stock)<=Number(x.low_stock)).length},sales:sales.error?'Unavailable':{sampleSize:sales.data.length,total:sales.data.reduce((s,x)=>s+Number(x.total),0)},note:'At most 1000 rows per source, not necessarily complete; sales window 30 days.'};
const key=Deno.env.get('GEMINI_API_KEY'),model=Deno.env.get('GEMINI_MODEL');if(!key||!model||!/^gemini-[a-zA-Z0-9.-]+$/.test(model))return reply({error:'Configure Gemini secrets'},503);
const res=await fetch(`https://generativelanguage.googleapis.com/v1beta/models/${model}:generateContent`,{method:'POST',headers:{'Content-Type':'application/json','x-goog-api-key':key},body:JSON.stringify({systemInstruction:{parts:[{text:'Business assistant. Use only supplied aggregates, disclose sample limits, never invent data. No transaction actions.'}]},contents:[{parts:[{text:JSON.stringify({context,question})}]}],generationConfig:{maxOutputTokens:1024}})});if(!res.ok)return reply({error:'Gemini request failed'},502);const result=await res.json();return reply({answer:result.candidates?.[0]?.content?.parts?.map((p:any)=>p.text??'').join('')||'No response'});
}catch{return reply({error:'Request failed'},400)}});
