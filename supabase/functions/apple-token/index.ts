// 한끗루틴 Apple 토큰 보관 Edge Function (2026-12-28)
// 아이폰 앱에서 Apple로 로그인한 직후 웹이 호출: POST { code } (본인 JWT 필수)
// authorizationCode(5분·한 번만 쓸 수 있음)를 refresh_token으로 바꿔 apple_tokens 표에 보관 → 탈퇴 때 Apple 연결 끊기에 씀
import { createClient } from "npm:@supabase/supabase-js@2";
import { appleExchangeCode } from "../_shared/apple.ts";

const supabase = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
const json = (status: number, data: unknown) =>
  new Response(JSON.stringify(data), { status, headers: { "Content-Type": "application/json", ...corsHeaders } });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json(405, { error: "POST만 지원해요" });
  const token = (req.headers.get("Authorization") ?? "").replace("Bearer ", "");
  const { data: { user }, error: authErr } = await supabase.auth.getUser(token);
  if (authErr || !user) return json(401, { error: "로그인이 필요해요" });
  if (!(user.identities ?? []).some((i) => i.provider === "apple")) return json(400, { error: "Apple 로그인 계정이 아니에요" });

  const { code } = await req.json().catch(() => ({}));
  if (!code || typeof code !== "string" || code.length > 2000) return json(400, { error: "code가 없어요" });

  const r = await appleExchangeCode(code);
  if (!r.refresh_token) return json(502, { error: r.error || "토큰을 받지 못했어요" });
  const { error } = await supabase.from("apple_tokens")
    .upsert({ user_id: user.id, refresh_token: r.refresh_token, updated_at: new Date().toISOString() });
  if (error) return json(500, { error: error.message });
  return json(200, { ok: true });
});
