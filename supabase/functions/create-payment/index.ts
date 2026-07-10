import { createClient } from 'npm:@supabase/supabase-js@2';
import Stripe from 'npm:stripe@^18';
import { corsHeaders } from '../_shared/cors.ts';
Deno.serve(async(req)=>{if(req.method==='OPTIONS')return new Response('ok',{headers:corsHeaders});try{
 const auth=req.headers.get('Authorization')||'';
 const supabase=createClient(Deno.env.get('SUPABASE_URL')!,Deno.env.get('SUPABASE_ANON_KEY')!,{global:{headers:{Authorization:auth}}});
 const {data:{user}}=await supabase.auth.getUser();
 const {donationId}=await req.json();
 const {data:donation,error}=await supabase.from('donations').select('*').eq('id',donationId).single();if(error||!donation)throw new Error('Donation not found');
 if(donation.donor_id&&donation.donor_id!==user?.id)throw new Error('Forbidden');
 const stripe=new Stripe(Deno.env.get('STRIPE_SECRET_KEY')!);
 const session=await stripe.checkout.sessions.create({mode:'payment',success_url:`${Deno.env.get('SITE_URL')}/dashboard.html?payment=success`,cancel_url:`${Deno.env.get('SITE_URL')}/index.html?payment=cancelled`,customer_email:user?.email||donation.donor_email||undefined,line_items:[{quantity:1,price_data:{currency:donation.currency.toLowerCase(),unit_amount:Math.round(Number(donation.amount)*100),product_data:{name:`Donation: ${donation.cause_name}`}}}],metadata:{donation_id:donation.id}});
 return Response.json({checkoutUrl:session.url},{headers:{...corsHeaders}});
}catch(e){return Response.json({error:e.message},{status:400,headers:{...corsHeaders}})}});
