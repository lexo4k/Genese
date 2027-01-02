import { createClient } from "https://esm.sh/@supabase/supabase-js@2.57.0";
const MODE = "card";
const cors = { "Access-Control-Allow-Origin":"https://telaviva.dev.br", "Access-Control-Allow-Headers":"authorization, apikey, content-type", "Access-Control-Allow-Methods":"POST, OPTIONS", "Vary":"Origin" };
Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", {headers:cors});
  if (req.method !== "POST") return Response.json({error:"method_not_allowed"},{status:405,headers:cors});
  const url=Deno.env.get("SUPABASE_URL"), anon=Deno.env.get("SUPABASE_ANON_KEY"), token=Deno.env.get("MP_ACCESS_TOKEN");
  const missing=[["SUPABASE_URL",url],["SUPABASE_ANON_KEY",anon],["MP_ACCESS_TOKEN",token]].filter(([,v])=>!v).map(([k])=>k);
  if(missing.length){console.error("TV_MP_MISSING_CONFIG",missing.join(","));return Response.json({error:"billing_not_configured"},{status:503,headers:cors});}
  const bearer=(req.headers.get("authorization")||"").replace(/^Bearer\s+/i,"").trim();
  if(!bearer)return Response.json({error:"authentication_required"},{status:401,headers:cors});
  const sb=createClient(url!,anon!,{auth:{persistSession:false,autoRefreshToken:false},global:{headers:{Authorization:"Bearer "+bearer}}});
  const {data:ad,error:ae}=await sb.auth.getUser(bearer), user=ad?.user;
  if(ae||!user)return Response.json({error:"invalid_session"},{status:401,headers:cors});
  const {data:ent,error:ee}=await sb.from("viewer_entitlements").select("user_id,vip_expires_at").eq("user_id",user.id).maybeSingle();
  if(ee){console.error("TV_MP_ENTITLEMENT_ERROR",ee.code||"query_failed");return Response.json({error:"vip_status_unavailable",message:"Não foi possível consultar a validade desta conta. Tente novamente."},{status:502,headers:cors});}
  if(ent){
    const vipExpiresAt=Date.parse(ent.vip_expires_at);
    if(!Number.isFinite(vipExpiresAt))return Response.json({error:"vip_status_unavailable",message:"Não foi possível confirmar a validade do seu VIP. Tente novamente."},{status:503,headers:cors});
    if(vipExpiresAt>Date.now())return Response.json({error:"vip_already_active",message:"Seu acesso TelaViva VIP já está ativo. Nenhuma nova cobrança será gerada enquanto sua validade estiver vigente."},{status:409,headers:cors});
  }
  const pref:Record<string,unknown>={
    items:[{id:"telaviva-vip-30-days",title:"TelaViva Play VIP — 30 dias",description:"Pagamento único de R$ 19,40. Acesso por 30 dias, sem renovação automática.",quantity:1,currency_id:"BRL",unit_price:19.40}],
    external_reference:"telaviva|"+user.id,
    metadata:{application:"telaviva",user_id:user.id,payment_type:"vip_30_days",checkout_method:MODE},
    notification_url:"https://yyktbudzdjkjgcrtbeid.supabase.co/functions/v1/telaviva-mercadopago-webhook",
    back_urls:{success:"https://telaviva.dev.br/account?payment=success",pending:"https://telaviva.dev.br/account?payment=pending",failure:"https://telaviva.dev.br/account?payment=failed"},
    auto_return:"approved",statement_descriptor:"TELAVIVA PLAY"
  };
  if(user.email)pref.payer={email:user.email};
  if(MODE==="pix") pref.payment_methods={default_payment_method_id:"pix",excluded_payment_types:[{id:"credit_card"},{id:"debit_card"},{id:"prepaid_card"},{id:"ticket"}],installments:1};
  else pref.payment_methods={excluded_payment_types:[{id:"bank_transfer"},{id:"ticket"},{id:"atm"}],installments:1};
  try{
    const response=await fetch("https://api.mercadopago.com/checkout/preferences",{method:"POST",headers:{Authorization:"Bearer "+token,"Content-Type":"application/json"},body:JSON.stringify(pref)});
    const result=await response.json().catch(()=>({}));
    if(!response.ok||typeof result?.init_point!=="string"){
      console.error("TV_MP_PREFERENCE_FAILED",response.status,result?.code||result?.error||"unknown",result?.blocked_by||"",result?.message||"",JSON.stringify(result?.cause||[]).slice(0,1500));
      return Response.json({error:"checkout_creation_failed",message:"O Mercado Pago recusou a criação do checkout. Consulte o registro técnico para identificar a causa."},{status:502,headers:cors});
    }
    console.info("TV_MP_PREFERENCE_CREATED",{mode:MODE,preferenceId:result.id||"unavailable"});
    return Response.json({url:result.init_point},{headers:cors});
  }catch(e){console.error("TV_MP_NETWORK_ERROR",String(e));return Response.json({error:"mercadopago_connection_failed"},{status:503,headers:cors});}
});