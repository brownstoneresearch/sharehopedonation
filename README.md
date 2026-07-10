# ShareHope — Supabase Donation Platform

A responsive donation website with live Supabase authentication, donor profiles, campaigns, donation records, recurring gifts, payment transaction tracking, receipts, notifications, storage and role-based administration.

## Activate Supabase

1. Create a Supabase project.
2. Open **SQL Editor** and run `supabase/schema.sql` once.
3. In `supabase-config.js`, add the project URL and public anon key.
4. In Authentication URL settings, add your production URL and `reset-password.html` redirect URL.
5. Deploy Edge Functions with the Supabase CLI:

```bash
supabase link --project-ref YOUR_PROJECT_REF
supabase functions deploy create-payment
supabase functions deploy stripe-webhook --no-verify-jwt
supabase functions deploy generate-receipt
```

6. Add secrets:

```bash
supabase secrets set STRIPE_SECRET_KEY=... STRIPE_WEBHOOK_SIGNING_SECRET=... SITE_URL=https://your-domain.example
```

7. Point Stripe's webhook endpoint to `/functions/v1/stripe-webhook` and subscribe to `checkout.session.completed`.

## Security

- Never expose the service-role key in browser code.
- The anon key is intended for browser use only when Row Level Security is enabled.
- Payment completion is updated only by a signed server-side webhook.
- Receipts are stored in a private bucket and returned through short-lived signed URLs.
- Promote an administrator manually:

```sql
insert into public.user_roles(user_id, role)
values ('AUTH_USER_UUID', 'admin')
on conflict do nothing;
```

## Local preview

Serve the folder instead of opening files directly:

```bash
python -m http.server 8080
```

Then visit `http://localhost:8080`.

## Payment methods

Card/Stripe is wired through Edge Functions. PayPal, bank transfer, BTC and USDT have frontend flows and database support; connect provider-specific verification/webhooks before production launch.
