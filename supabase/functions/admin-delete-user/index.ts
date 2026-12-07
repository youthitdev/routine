// 한끗루틴 관리자용 계정 삭제 Edge Function
// 호출: POST { user_id, force? } (관리자 JWT 필수)
// 안전장치:
//  · 관리자·본인 계정은 삭제 불가, 담당 끗짱(routines.led_by)인 루틴이 있으면 삭제 불가(force여도)
//  · 루틴 신청·인증 기록이 있으면 force=true(「활동 기록까지 모두 삭제」 확인)일 때만 삭제
// 처리: 삭제 기록(admin_delete_log, 이름·연락처 없음) 저장 → 스토리지(verify-docs, cert-photos) 정리 → auth 계정 삭제
//       (프로필·신청·인증 등은 auth.users ON DELETE CASCADE로 함께 정리, 후기·편지는 SET NULL로 글만 남음)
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

async function countOf(table: string, col: string, id: string): Promise<number> {
  const { count, error } = await supabase.from(table).select("*", { count: "exact", head: true }).eq(col, id);
  if (error) throw new Error(`${table} 확인 중 오류: ${error.message}`);
  return count ?? 0;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json(405, { error: "POST만 지원해요" });

  const token = (req.headers.get("Authorization") ?? "").replace("Bearer ", "");
  const { data: { user }, error: authErr } = await supabase.auth.getUser(token);
  if (authErr || !user) return json(401, { error: "로그인이 필요해요" });
  if (!ADMINS.includes(user.email ?? "")) return json(403, { error: "관리자만 사용할 수 있어요" });

  let targetId = "";
  let force = false;
  try {
    const body = await req.json();
    targetId = String(body.user_id ?? "");
    force = body.force === true;
  } catch (_e) { /* 아래에서 처리 */ }
  if (!targetId) return json(400, { error: "삭제할 계정이 지정되지 않았어요" });
  if (targetId === user.id) return json(400, { error: "본인 계정은 삭제할 수 없어요" });

  const { data: target, error: tErr } = await supabase.auth.admin.getUserById(targetId);
  if (tErr || !target?.user) return json(404, { error: "계정을 찾을 수 없어요" });
  if (ADMINS.includes(target.user.email ?? "")) return json(400, { error: "관리자 계정은 삭제할 수 없어요" });

  let role: string | null = null;
  const { data: prof } = await supabase.from("profiles").select("role").eq("id", targetId).maybeSingle();
  role = prof?.role ?? null;

  try {
    // 1) 담당 끗짱인 루틴이 있으면 어떤 경우에도 삭제 불가
    const leads = await countOf("routines", "led_by", targetId);
    if (leads > 0) return json(400, { error: `담당 끗짱으로 지정된 루틴이 ${leads}개 있어요. 담당 끗짱을 먼저 바꿔 주세요` });

    // 2) 활동 기록이 있으면 force일 때만
    const participants = await countOf("routine_participants", "user_id", targetId);
    const certs = await countOf("certifications", "user_id", targetId);
    if ((participants > 0 || certs > 0) && !force) {
      return json(400, { error: `활동 기록이 있어 삭제할 수 없어요 (루틴 신청 ${participants}건, 인증 ${certs}건)` });
    }
    const comments = await countOf("cert_comments", "user_id", targetId);
    const posts = await countOf("posts", "author_id", targetId);

    // 3) 삭제 기록 먼저 저장(이름·연락처는 남기지 않음) — 기록이 안 남으면 삭제하지 않음
    const { error: logErr } = await supabase.from("admin_delete_log").insert({
      admin_email: user.email, target_role: role, participants, certs, comments, posts, forced: force && (participants > 0 || certs > 0),
    });
    if (logErr) return json(500, { error: `삭제 기록을 저장하지 못했어요: ${logErr.message} (마이그레이션 2026-12-07f를 실행했는지 확인해 주세요)` });
  } catch (e) {
    return json(500, { error: (e as Error).message });
  }

  // 4) 스토리지 파일 정리 (증빙서류는 민감정보)
  for (const bucket of ["verify-docs", "cert-photos"]) {
    try {
      const { data: files } = await supabase.storage.from(bucket).list(targetId, { limit: 1000 });
      if (files?.length) {
        await supabase.storage.from(bucket).remove(files.map((f) => `${targetId}/${f.name}`));
      }
    } catch (_e) { /* 파일 정리 실패가 삭제 자체를 막지는 않음 */ }
  }

  // 5) 계정 삭제
  const { error: delErr } = await supabase.auth.admin.deleteUser(targetId);
  if (delErr) return json(500, { error: delErr.message });

  return json(200, { ok: true });
});
