import Stripe from 'npm:stripe@^18';
import { createClient } from 'npm:@supabase/supabase-js@2';
const stripe=new Stripe(Deno.env.get('STRIPE_SECRET_KEY')!);
Deno.serve(async(req)=>{try{const body=await req.text(),sig=req.headers.get('stripe-signature')!;const event=await stripe.webhooks.constructEventAsync(body,sig,Deno.env.get('STRIPE_WEBHOOK_SIGNING_SECRET')!);const admin=createClient(Deno.env.get('SUPABASE_URL')!,Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);
 if(event.type==='checkout.session.completed'){const s=event.data.object as Stripe.Checkout.Session;const id=s.metadata?.donation_id;if(id){await admin.from('donations').update({status:'completed',provider:'stripe',provider_reference:s.payment_intent as string,paid_at:new Date().toISOString()}).eq('id',id);await admin.from('payment_transactions').upsert({donation_id:id,provider:'stripe',provider_event_id:event.id,event_type:event.type,status:'completed',raw_payload:event});}}
 return new Response('ok');}catch(e){return new Response(e.message,{status:400})}});
