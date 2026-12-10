import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.4";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const json = (status: number, body: Record<string, unknown>) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });

async function sha256(value: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(value));
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

function constantTimeEqual(a: string, b: string): boolean {
  const aa = new TextEncoder().encode(a);
  const bb = new TextEncoder().encode(b);
  let diff = aa.length ^ bb.length;
  for (let i = 0; i < Math.max(aa.length, bb.length); i++) {
    diff |= (aa[i] ?? 0) ^ (bb[i] ?? 0);
  }
  return diff === 0;
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json(405, { error: "Method not allowed" });

  const url = Deno.env.get("SUPABASE_URL") ?? "";
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  const code1 = Deno.env.get("PMC_ACCESS_CODE_1") ?? "";
  const code2 = Deno.env.get("PMC_ACCESS_CODE_2") ?? "";
  const sessionEmail = Deno.env.get("PMC_SESSION_EMAIL") ?? "";
  const sessionPassword = Deno.env.get("PMC_SESSION_PASSWORD") ?? "";
  const salt = Deno.env.get("PMC_RATE_LIMIT_SALT") ?? "";

  if (!url || !anonKey || !serviceKey || !salt ||
      !/^\\d{4}$/.test(code1) || !/^\\d{4}$/.test(code2) ||
      !sessionEmail || !sessionPassword) {
    return json(503, { error: "Access service is not configured. Contact the administrator." });
  }

  let body: { passcode?: string };
  try {
    body = await req.json();
  } catch {
    return json(400, { error: "Invalid request." });
  }
  const supplied = typeof body.passcode === "string" ? body.passcode : "";
  if (!/^\\d{4}$/.test(supplied)) {
    return json(400, { error: "Enter a valid 4-digit access password." });
  }

  // Prefer the edge-provided client IP header; never store the raw IP.
  const clientIp = req.headers.get("cf-connecting-ip") ??
    req.headers.get("x-real-ip") ??
    req.headers.get("x-forwarded-for")?.split(",")[0]?.trim() ??
    "unknown";
  const ipHash = await sha256(clientIp + ":" + salt);

  const admin = createClient(url, serviceKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: allowed, error: rateError } = await admin.rpc(
    "pmc_check_access_rate_limit",
    { p_ip_hash: ipHash },
  );
  if (rateError) {
    console.error("PMC rate-limit check failed:", rateError.message);
    return json(503, { error: "Access service is temporarily unavailable." });
  }
  if (!allowed) {
    return json(429, { error: "Too many attempts. Try again in 30 minutes." });
  }

  if (!constantTimeEqual(supplied, code1) && !constantTimeEqual(supplied, code2)) {
    return json(401, { error: "Incorrect access password." });
  }

  // Dedicated non-admin Auth user; credentials are server-side secrets only.
  // Its app_metadata must include { "pmc_access": "true" } for the RLS policies.
  const publicClient = createClient(url, anonKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data, error } = await publicClient.auth.signInWithPassword({
    email: sessionEmail,
    password: sessionPassword,
  });
  if (error || !data.session) {
    console.error("PMC session sign-in failed:", error?.message ?? "No session returned");
    return json(503, { error: "Could not start a secure session. Contact the administrator." });
  }
  if (data.user?.app_metadata?.pmc_access !== "true") {
    await publicClient.auth.signOut();
    console.error("PMC session user is missing pmc_access app_metadata.");
    return json(503, { error: "PMC access account is not configured correctly." });
  }

  return json(200, {
    session: {
      access_token: data.session.access_token,
      refresh_token: data.session.refresh_token,
    },
  });
});
