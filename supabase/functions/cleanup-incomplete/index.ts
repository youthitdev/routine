// 가입 미완료 계정 자동 삭제 Edge Function (2026-12-29, 마이그레이션 2026-12-29i)
// 매일 pg_cron이 service_role 키로 호출(POST {}). 관리자 JWT로 부르면 dry_run 목록만 돌려줌.
// 대상: 청소년·끗짱 중 추가 정보 입력을 끝내지 않은 채 가입 후 30일이 지난 계정
//  · 청소년: 실명·생년월일·휴대폰·지역 중 하나라도 비어 있음 / 끗짱: 실명·휴대폰 중 하나라도 비어 있음
//  · 참관·관리자 계정, 담당 루틴·신청·인증 기록이 있는 계정은 건드리지 않음
//  · 서류만 안 낸 계정(가입은 마침)은 대상이 아님
// 개인정보 처리방침 시행일(2027-01-06 KST) 전에는 지우지 않음.
import { createClient } from "npm:@supabase/supabase-js@2";

const SR_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const supabase = createClient(Deno.env.get("SUPABASE_URL")!, SR_KEY);
const ADMINS = ["dev@youthvoice.or.kr", "yv@youthvoice.or.kr"];
const START_KST = "2027-01-06";
const DAYS = 30;

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
function json(status: number, data: unknown): Response {
  return new Response(JSON.stringify(data), { status, headers: { "Content-Type": "application/json", ...corsHeaders } });
}
async function countOf(table: string, col: string, id: string): Promise<number> {
  const { count, error } = await supabase.from(table).select("*", { count: "exact", head: true }).eq(col, id);
  if (error) throw new Error(`${table}: ${error.message}`);
  return count ?? 0;
}
type P = { id: string; role: string; real_name: string | null; birth_date: string | null; phone: string | null; region_sido: string | null };
function incomplete(p: P): boolean {
  if (p.role === "youth") return !(p.real_name && p.birth_date && p.phone && p.region_sido);
  if (p.role === "kkutjjang") return !(p.real_name && p.phone);
  return false;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json(405, { error: "POST만 지원해요" });

  const token = (req.headers.get("Authorization") ?? "").replace("Bearer ", "");
  let dryRun = false;
  if (token !== SR_KEY) {
    const { data: { user } } = await supabase.auth.getUser(token);
    if (!user || !ADMINS.includes(user.email ?? "")) return json(403, { error: "관리자만 쓸 수 있어요" });
    dryRun = true; // 관리자가 부르면 지우지 않고 대상만 보여 줌
  }

  const todayKst = new Date(Date.now() + 9 * 3600_000).toISOString().slice(0, 10);
  if (!dryRun && todayKst < START_KST) return json(200, { skipped: `시행일(${START_KST}) 전이라 지우지 않았어요` });

  const cutoff = new Date(Date.now() - DAYS * 86400_000).toISOString();
  const { data: profs, error } = await supabase.from("profiles")
    .select("id,role,real_name,birth_date,phone,region_sido,created_at")
    .in("role", ["youth", "kkutjjang"]).lt("created_at", cutoff);
  if (error) return json(500, { error: error.message });

  const deleted: string[] = [], skipped: { id: string; why: string }[] = [];
  for (const p of (profs ?? []) as P[]) {
    if (!incomplete(p)) continue;
    try {
      const { data: au } = await supabase.auth.admin.getUserById(p.id);
      if (ADMINS.includes(au?.user?.email ?? "")) { skipped.push({ id: p.id, why: "관리자" }); continue; }
      const leads = await countOf("routines", "led_by", p.id);
      const parts = await countOf("routine_participants", "user_id", p.id);
      const certs = await countOf("certifications", "user_id", p.id);
      if (leads || parts || certs) { skipped.push({ id: p.id, why: "활동 기록 있음" }); continue; }
      if (dryRun) { deleted.push(p.id); continue; }

      const { error: logErr } = await supabase.from("admin_delete_log").insert({
        admin_email: "auto:incomplete-30d", target_role: p.role, participants: 0, certs: 0, comments: 0, posts: 0, forced: false,
      });
      if (logErr) { skipped.push({ id: p.id, why: "삭제 기록 실패" }); continue; }
      for (const bucket of ["verify-docs", "cert-photos", "avatars"]) {
        try {
          const { data: files } = await supabase.storage.from(bucket).list(p.id, { limit: 1000 });
          if (files?.length) await supabase.storage.from(bucket).remove(files.map((f) => `${p.id}/${f.name}`));
        } catch (_e) { /* 파일 정리 실패가 삭제를 막지는 않음 */ }
      }
      const { error: delErr } = await supabase.auth.admin.deleteUser(p.id);
      if (delErr) skipped.push({ id: p.id, why: delErr.message }); else deleted.push(p.id);
    } catch (e) {
      skipped.push({ id: p.id, why: (e as Error).message });
    }
  }
  return json(200, { dry_run: dryRun, deleted: deleted.length, ids: dryRun ? deleted : undefined, skipped });
});
