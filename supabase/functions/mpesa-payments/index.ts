// Secure Safaricom Daraja STK Push and payment confirmation endpoint.
// Required Supabase secrets (never expose these in browser code):
// MPESA_CONSUMER_KEY, MPESA_CONSUMER_SECRET, MPESA_PASSKEY, MPESA_SHORTCODE,
// MPESA_TRANSACTION_TYPE, MPESA_ENV=sandbox|production, MPESA_CALLBACK_URL,
// SUPABASE_URL, SUPABASE_ANON_KEY, SUPABASE_SERVICE_ROLE_KEY.
// The SQL in supabase/setup/mpesa_schema.sql must be applied before deployment.
const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
const env = (key: string) => Deno.env.get(key)?.trim() ?? "";
const dbHeaders = () => ({ apikey: env("SUPABASE_SERVICE_ROLE_KEY"), Authorization: `Bearer ${env("SUPABASE_SERVICE_ROLE_KEY")}`, "Content-Type": "application/json" });
const dbUrl = () => `${env("SUPABASE_URL")}/rest/v1`;
const dbFetch = (path: string, init: RequestInit = {}) => fetch(`${dbUrl()}${path}`, { ...init, headers: { ...dbHeaders(), ...(init.headers ?? {}) } });
const darajaBase = () => env("MPESA_ENV") === "production" ? "https://api.safaricom.co.ke" : "https://sandbox.safaricom.co.ke";
function normalizePhone(raw: unknown) {
  let value = String(raw ?? "").replace(/[\s()+-]/g, "");
  if (value.startsWith("0")) value = `254${value.slice(1)}`;
  if (value.startsWith("7") || value.startsWith("1")) value = `254${value}`;
  if (!/^254[17]\d{8}$/.test(value)) throw new Error("Enter a valid Kenyan mobile number, e.g. 0712345678.");
  return value;
}
function darajaTimestamp() {
  const d = new Date();
  return `${d.getUTCFullYear()}${String(d.getUTCMonth()+1).padStart(2,"0")}${String(d.getUTCDate()).padStart(2,"0")}${String(d.getUTCHours()).padStart(2,"0")}${String(d.getUTCMinutes()).padStart(2,"0")}${String(d.getUTCSeconds()).padStart(2,"0")}`;
}
async function accessToken() {
  const key = env("MPESA_CONSUMER_KEY"), secret = env("MPESA_CONSUMER_SECRET");
  if (!key || !secret) throw new Error("Daraja credentials are not configured.");
  const response = await fetch(`${darajaBase()}/oauth/v1/generate?grant_type=client_credentials`, {
    headers: { Authorization: `Basic ${btoa(`${key}:${secret}`)}` },
  });
  const result = await response.json();
  if (!response.ok || !result.access_token) throw new Error("Could not authenticate with Daraja.");
  return result.access_token as string;
}
async function authenticate(request: Request) {
  const token = request.headers.get("Authorization")?.match(/^Bearer\s+(.+)$/i)?.[1];
  if (!token) return null;
  const response = await fetch(`${env("SUPABASE_URL")}/auth/v1/user`, {
    headers: { apikey: env("SUPABASE_ANON_KEY"), Authorization: `Bearer ${token}` },
  });
  if (!response.ok) return null;
  return await response.json();
}
async function callback(request: Request) {
  let callbackData: any;
  try { callbackData = await request.json(); } catch { return json({ error: "Invalid callback JSON." }, 400); }
  const stk = callbackData?.Body?.stkCallback;
  const checkoutId = stk?.CheckoutRequestID;
  if (typeof checkoutId !== "string" || !checkoutId) return json({ error: "Missing checkout request ID." }, 400);
  const lookup = await dbFetch(`/mpesa_payments?checkout_request_id=eq.${encodeURIComponent(checkoutId)}&select=id,user_id,payment_type,invoice_id,amount,status&limit=1`);
  if (!lookup.ok) return json({ error: "Payment record lookup failed." }, 500);
  const rows = await lookup.json();
  const payment = rows[0];
  if (!payment) return json({ ResultCode: 0, ResultDesc: "No matching payment." });
  if (payment.status === "paid") return json({ ResultCode: 0, ResultDesc: "Already processed." });
  if (Number(stk.ResultCode) !== 0) {
    await dbFetch(`/mpesa_payments?id=eq.${payment.id}`, { method: "PATCH", body: JSON.stringify({ status: "failed", callback_payload: callbackData, updated_at: new Date().toISOString() }) });
    return json({ ResultCode: 0, ResultDesc: "Failure recorded." });
  }
  const items = stk.CallbackMetadata?.Item ?? [];
  const receipt = items.find((item: any) => item.Name === "MpesaReceiptNumber")?.Value;
  if (!receipt) return json({ error: "Successful callback did not contain a receipt." }, 500);
  try {
    const token = await accessToken();
    const shortcode = env("MPESA_SHORTCODE"), passkey = env("MPESA_PASSKEY"), timestamp = darajaTimestamp();
    const verify = await fetch(`${darajaBase()}/mpesa/stkpushquery/v1/query`, {
      method: "POST", headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
      body: JSON.stringify({ BusinessShortCode: shortcode, Password: btoa(`${shortcode}${passkey}${timestamp}`), Timestamp: timestamp, CheckoutRequestID: checkoutId }),
    });
    const result = await verify.json();
    if (!verify.ok || String(result.ResultCode) !== "0") {
      console.error("Daraja transaction verification pending/failed", result.ResponseCode ?? "unknown");
      return json({ ResultCode: 0, ResultDesc: "Callback received; transaction verification is pending." });
    }
  } catch (error) {
    console.error("Daraja callback verification failed", error instanceof Error ? error.message : "unknown");
    return json({ ResultCode: 0, ResultDesc: "Callback received; verification will be retried." });
  }
  const applied = await dbFetch("/rpc/apply_mpesa_payment", {
    method: "POST", body: JSON.stringify({ p_checkout_id: checkoutId, p_receipt: String(receipt), p_payload: callbackData }),
  });
  if (!applied.ok) { console.error("Payment settlement failed", applied.status); return json({ error: "Could not settle verified payment." }, 500); }
  return json({ ResultCode: 0, ResultDesc: "Payment verified and recorded." });
}
Deno.serve(async (request: Request) => {
  if (request.method === "OPTIONS") return new Response("ok", { headers: cors });
  const url = new URL(request.url);
  if (url.pathname.endsWith("/callback")) {
    if (request.method !== "POST") return json({ error: "Method not allowed." }, 405);
    return await callback(request);
  }
  if (request.method !== "POST") return json({ error: "Method not allowed." }, 405);
  const user = await authenticate(request);
  if (!user?.id) return json({ error: "Sign in to make a payment." }, 401);
  if (!env("SUPABASE_SERVICE_ROLE_KEY") || !env("MPESA_SHORTCODE") || !env("MPESA_PASSKEY") || !env("MPESA_CALLBACK_URL")) return json({ error: "Payment service is not configured." }, 503);
  let body: any;
  try { body = await request.json(); } catch { return json({ error: "Request body must be valid JSON." }, 400); }
  if (body.action === "status") {
    const id = String(body.paymentId ?? "");
    if (!/^[0-9a-f-]{36}$/i.test(id)) return json({ error: "Invalid payment ID." }, 400);
    const response = await dbFetch(`/mpesa_payments?id=eq.${id}&user_id=eq.${user.id}&select=id,payment_type,amount,status,mpesa_receipt,created_at&limit=1`);
    if (!response.ok) return json({ error: "Could not retrieve payment status." }, 500);
    const rows = await response.json();
    return rows[0] ? json({ payment: rows[0] }) : json({ error: "Payment not found." }, 404);
  }
  if (body.action !== "initiate") return json({ error: "Unsupported payment action." }, 400);
  const type = body.paymentType;
  if (type !== "subscription" && type !== "school_fee") return json({ error: "Choose a valid payment type." }, 400);
  let amount = 20, invoiceId: string | null = null;
  if (type === "school_fee") {
    invoiceId = String(body.invoiceId ?? "");
    if (!/^[0-9a-f-]{36}$/i.test(invoiceId)) return json({ error: "Enter a valid school fee invoice ID." }, 400);
    const invoiceResponse = await dbFetch(`/school_fee_invoices?id=eq.${invoiceId}&parent_user_id=eq.${user.id}&select=id,amount_due,amount_paid,status&limit=1`);
    if (!invoiceResponse.ok) return json({ error: "Could not verify the school fee invoice." }, 500);
    const invoice = (await invoiceResponse.json())[0];
    if (!invoice || invoice.status === "paid") return json({ error: "Invoice not found or already paid." }, 404);
    amount = Math.max(0, Math.ceil(Number(invoice.amount_due) - Number(invoice.amount_paid)));
    if (!Number.isSafeInteger(amount) || amount < 1) return json({ error: "There is no outstanding amount on this invoice." }, 400);
  }
  let phone: string;
  try { phone = normalizePhone(body.phone); } catch (error) { return json({ error: (error as Error).message }, 400); }
  const shortcode = env("MPESA_SHORTCODE"), passkey = env("MPESA_PASSKEY"), transactionType = env("MPESA_TRANSACTION_TYPE") || "CustomerPayBillOnline";
  if (!["CustomerPayBillOnline", "CustomerBuyGoodsOnline"].includes(transactionType)) return json({ error: "Unsupported Daraja transaction type configuration." }, 503);
  const insert = await dbFetch("/mpesa_payments", { method: "POST", headers: { Prefer: "return=representation" }, body: JSON.stringify({ user_id: user.id, payment_type: type, invoice_id: invoiceId, amount, phone, status: "initiating" }) });
  if (!insert.ok) return json({ error: "Could not create a payment record. Apply the payment database setup and try again." }, 503);
  const payment = (await insert.json())[0];
  try {
    const token = await accessToken(), timestamp = darajaTimestamp();
    const response = await fetch(`${darajaBase()}/mpesa/stkpush/v1/processrequest`, {
      method: "POST", headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
      body: JSON.stringify({ BusinessShortCode: shortcode, Password: btoa(`${shortcode}${passkey}${timestamp}`), Timestamp: timestamp, TransactionType: transactionType, Amount: amount, PartyA: phone, PartyB: shortcode, PhoneNumber: phone, CallBackURL: env("MPESA_CALLBACK_URL"), AccountReference: type === "subscription" ? `CAMPUS-${user.id.slice(0,8)}` : `FEE-${invoiceId!.slice(0,8)}`, TransactionDesc: type === "subscription" ? "Campus monthly subscription" : "School fee payment" }),
    });
    const result = await response.json();
    if (!response.ok || !result.CheckoutRequestID) throw new Error(result.errorMessage || "Daraja did not accept the payment request.");
    const update = await dbFetch(`/mpesa_payments?id=eq.${payment.id}`, { method: "PATCH", body: JSON.stringify({ status: "pending", checkout_request_id: result.CheckoutRequestID, merchant_request_id: result.MerchantRequestID ?? null, updated_at: new Date().toISOString() }) });
    if (!update.ok) throw new Error("Could not save payment request status.");
    return json({ paymentId: payment.id, checkoutRequestId: result.CheckoutRequestID, amount, message: "M-Pesa prompt sent. Enter your PIN only on your phone, then wait for confirmation." });
  } catch (error) {
    await dbFetch(`/mpesa_payments?id=eq.${payment.id}`, { method: "PATCH", body: JSON.stringify({ status: "failed", updated_at: new Date().toISOString() }) });
    console.error("STK Push failed", error instanceof Error ? error.message : "unknown error");
    return json({ error: error instanceof Error ? error.message : "Could not start M-Pesa payment." }, 502);
  }
});
