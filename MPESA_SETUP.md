# Daraja M-Pesa payments setup

A secure Supabase Edge Function and small parent payment page are provided. No Daraja secret is committed to this repository. The consumer credentials shared in chat should be treated as exposed: revoke/rotate them in Safaricom Daraja immediately, then store the replacement credentials as Supabase Edge Function secrets. Do not copy secrets into HTML, GitHub, browser storage, or chat.

## What is implemented

- KSh 20 fixed monthly app subscription STK Push.
- School-fee payment based on the outstanding balance of an invoice owned by the signed-in parent; browser-supplied amounts are ignored.
- Daraja callback verification through the transaction-status API before payment settlement.
- Idempotent settlement, M-Pesa receipt capture, subscription extension, and fee invoice balance update.
- Parent payment page at `/payments.html`.

This setup script creates invoice records but does not create or assign them for your existing student/school records. The school application data model must be connected by an administrator. The Daraja payload supplied by Safaricom includes a B2Pochi endpoint using the B2C path; that is a payout API, not the normal customer-to-business collection flow. The code uses STK Push for parent collections. Confirm the correct shortcode and transaction type with Safaricom; `CustomerPayBillOnline` is the default, with `CustomerBuyGoodsOnline` available for an eligible till.

## Configure sandbox safely

1. Rotate the consumer key, consumer secret, and passkey that were posted in chat. Treat them as compromised.
2. Apply `supabase/setup/mpesa_schema.sql` in the Supabase SQL editor. Have your database owner review the policies and connect invoice creation to the real school/parent/student tables before production.
3. Set Supabase Edge Function secrets (use the rotated sandbox credentials):

   - `MPESA_ENV=sandbox`
   - `MPESA_CONSUMER_KEY`
   - `MPESA_CONSUMER_SECRET`
   - `MPESA_PASSKEY`
   - `MPESA_SHORTCODE` (Safaricom-issued shortcode for collection)
   - `MPESA_TRANSACTION_TYPE=CustomerPayBillOnline` or eligible `CustomerBuyGoodsOnline`
   - `MPESA_CALLBACK_URL=https://<project-ref>.supabase.co/functions/v1/mpesa-payments/callback`
   - `SUPABASE_URL`
   - `SUPABASE_ANON_KEY`
   - `SUPABASE_SERVICE_ROLE_KEY`

   The short code, a public callback endpoint, and the required database setup were not included in the information provided; payments will remain unavailable until configured.
4. Deploy `supabase/functions/mpesa-payments/index.ts` as the `mpesa-payments` Edge Function. Keep the service-role key and all Daraja credentials server-side. The Edge Function must be deployed with JWT verification disabled only for the function URL's callback route; the handler authenticates the initiate/status operations itself and the public callback independently verifies with Daraja before settlement. If your Supabase deployment applies JWT verification before the handler, configure a separate public callback function/route.
5. Open `/payments.html`, sign in with a parent account, and test using Safaricom sandbox phone numbers. For school-fee tests, create an invoice row with the parent's actual `parent_user_id` and the outstanding KSh balance.
6. Configure a public HTTPS callback URL in the Daraja app and confirm that Safaricom can reach it. Test success, cancellation, timeout, duplicate callbacks, query verification, and invoice balance reconciliation before production.

## Important constraints

- Do not use the sample IoT/API keys in the provided Postman collection; they are unrelated to M-Pesa payments.
- Never trust the browser to declare a payment successful or set an arbitrary fee amount.
- This integration is sandbox-configurable, not ready for live money until Safaricom enables your shortcode/transaction type and production credentials, your Supabase schema and access policies are reviewed, and callback tests pass.
