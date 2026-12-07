// 한끗루틴 관리자용 「가입 미완료 계정」 삭제 Edge Function
// 호출: POST { user_id } (관리자 JWT 필수)
// 안전장치: 관리자 계정 불가 / 본인 불가 / 필수 정보가 모두 채워진 정상 계정 불가 /
//          루틴 신청·인증·인솔·참관 기록이 하나라도 있으면 거절
// 처리: 스토리지의 해당 계정 파일(증빙서류·인증사진) 삭제 → auth 계정 삭제
//       (프로필 등 DB 기록은 auth.users ON DELETE CASCADE로 함께 정리)
import { createClient } from "npm:@supabase/supabase-js@2";

const ADMINS = ["dev@youthvoice.or.kr", "yv@youthvoice.or.kr"];

const supabase = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
);

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

function json(status: number, data: unknown): Response {
  return new Response(JSON.stringify(data), {
    status,
    headers: { "Content-Type": "application/json", ...corsHeaders },
  });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json(405, { error: "POST만 지원해요" });

  const token = (req.headers.get("Authorization") ?? "").replace("Bearer ", "");
  const { data: { user }, error: authErr } = await supabase.auth.getUser(token);
  if (authErr || !user) return json(401, { error: "로그인이 필요해요" });
  if (!ADMINS.includes(user.email ?? "")) return json(403, { error: "관리자만 사용할 수 있어요" });

  let targetId = "";
  try { targetId = String((await req.json()).user_id ?? ""); } catch (_e) { /* 아래에서 처리 */ }
  if (!targetId) return json(400, { error: "삭제할 계정이 지정되지 않았어요" });
  if (targetId === user.id) return json(400, { error: "본인 계정은 삭제할 수 없어요" });

  const { data: target, error: tErr } = await supabase.auth.admin.getUserById(targetId);
  if (tErr || !target?.user) return json(404, { error: "계정을 찾을 수 없어요" });
  if (ADMINS.includes(target.user.email ?? "")) return json(400, { error: "관리자 계정은 삭제할 수 없어요" });

  // 1) 정말 가입 미완료인지 서버에서 다시 확인 (화면 표시와 같은 기준)
  const { data: prof } = await supabase.from("profiles")
    .select("role,real_name,birth_date,phone,region_sido").eq("id", targetId).maybeSingle();
  if (prof) {
    const done = prof.role === "youth"
      ? !!(prof.real_name && prof.birth_date && prof.phone && prof.region_sido)
      : !!(prof.real_name && prof.phone);
    if (done) return json(400, { error: "가입 정보가 모두 입력된 계정이라 삭제할 수 없어요" });
  }

  // 2) 활동 기록이 있으면 거절 (삭제하면 함께 사라지므로)
  const counts: Record<string, number> = {};
  const checks: [string, string, string][] = [
    ["루틴 신청", "routine_participants", "user_id"],
    ["인증 기록", "certifications", "user_id"],
    ["루틴 인솔", "routines", "led_by"],
    ["참관 지정", "routine_observers", "user_id"],
  ];
  for (const [label, table, col] of checks) {
    const { count, error } = await supabase.from(table).select("*", { count: "exact", head: true }).eq(col, targetId);
    if (error) return json(500, { error: `${label} 확인 중 오류: ${error.message}` });
    counts[label] = count ?? 0;
  }
  const used = Object.entries(counts).filter(([, n]) => n > 0).map(([l, n]) => `${l} ${n}건`);
  if (used.length) return json(400, { error: `활동 기록이 있어 삭제할 수 없어요 (${used.join(", ")})` });

  // 3) 스토리지 파일 정리 (증빙서류는 민감정보)
  for (const bucket of ["verify-docs", "cert-photos"]) {
    try {
      const { data: files } = await supabase.storage.from(bucket).list(targetId, { limit: 1000 });
      if (files?.length) {
        await supabase.storage.from(bucket).remove(files.map((f) => `${targetId}/${f.name}`));
      }
    } catch (_e) { /* 파일 정리 실패가 삭제 자체를 막지는 않음 */ }
  }

  // 4) 계정 삭제
  const { error: delErr } = await supabase.auth.admin.deleteUser(targetId);
  if (delErr) return json(500, { error: delErr.message });

  return json(200, { ok: true });
});
