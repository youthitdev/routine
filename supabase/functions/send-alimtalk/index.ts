// 한끗루틴 카카오 알림톡 발송 Edge Function (발송 업체: 솔라피 Solapi)
// 호출: POST { kind: 'participation_approved', user_id, routine_id } | { kind: 'verify_approved', user_id }
//        | { kind: 'meeting_day' | 'meeting_soon', user_id, routine_id, meeting: 'kickoff'|'closing' } | { kind: 'routine_start', user_id, routine_id }
//   - 루틴 참여 승인 / 학교밖청소년 서류 승인: DB 트리거가 호출(supabase-schema.sql 2026-12-03a)
//   - meeting_day: OT·공유회 당일 오전 9시(한국 시간) 예약 작업이 승인된 참여자마다 호출(2026-12-03b). 줌 링크는
//     본문에 넣지 않고 버튼으로 앱 루틴 화면에 연결(거기서 「줌 열기」)
//   - meeting_soon: OT·공유회 시작 1시간 전(예약 작업이 10분마다 확인, 2026-12-09b). 템플릿 「모임1시간전안내」, 변수는 meeting_day와 같음.
//     대체 문자(LMS)에는 제목(subject)을 붙임
//   - routine_start: 루틴 시작일 오전 9시(한국 시간) 예약 작업이 호출(2026-12-07d). 시작일에 OT가 있는 루틴은 호출하지 않음(OT 당일 안내가 대신 감)
//   - routine_midway: 루틴 절반 되는 날 19시(한국 시간) 예약 작업이 호출(2026-12-16c). 완주 기준을 아직 못 채웠고 남은 날에 채울 수 있는 사람만.
//     변수 #{이름}·#{루틴명}·#{인증수}·#{남은인증}·#{루틴번호}. 인증 수·기준은 여기서 다시 계산
//   - 알림톡을 못 받는 번호(카카오톡 미사용 등)는 솔라피가 같은 내용을 문자(SMS/LMS)로 대신 보냄
// 권한: 관리자 계정 JWT 또는 service_role 키만 발송 가능(send-push와 동일)
// 필요한 비밀값(supabase secrets set): SOLAPI_API_KEY, SOLAPI_API_SECRET, SOLAPI_PF_ID(카카오 채널 연동 ID),
//   SOLAPI_SENDER(등록된 발신번호, 숫자만), SOLAPI_TPL_PARTICIPATION, SOLAPI_TPL_VERIFY, SOLAPI_TPL_VERIFY_STUDENT(재학생 서류 승인), SOLAPI_TPL_MEETING, SOLAPI_TPL_MEETING_SOON(모임 1시간 전 안내), SOLAPI_TPL_START(루틴 시작 안내), SOLAPI_TPL_MIDWAY(루틴 중간 응원) (승인된 템플릿 ID)
// 비밀값이 없으면 아무것도 보내지 않고 로그만 남김(설정 전에 DB 트리거가 먼저 켜져 있어도 안전)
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

async function isServiceKey(token: string): Promise<boolean> {
  if (!token) return false;
  if (token === Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")) return true;
  try {
    const probe = createClient(Deno.env.get("SUPABASE_URL")!, token);
    const { error } = await probe.auth.admin.listUsers({ page: 1, perPage: 1 });
    return !error;
  } catch {
    return false;
  }
}

async function hmacHex(secret: string, message: string): Promise<string> {
  const key = await crypto.subtle.importKey(
    "raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"],
  );
  const sig = await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(message));
  return Array.from(new Uint8Array(sig)).map((b) => b.toString(16).padStart(2, "0")).join("");
}
async function solapiAuth(apiKey: string, apiSecret: string): Promise<string> {
  const date = new Date().toISOString();
  const salt = crypto.randomUUID().replace(/-/g, "");
  const signature = await hmacHex(apiSecret, date + salt);
  return `HMAC-SHA256 apiKey=${apiKey}, date=${date}, salt=${salt}, signature=${signature}`;
}

// 날짜를 한국 시간 기준으로 보기 좋게
const KST = "Asia/Seoul";
function fmtDate(d: string | null): string {
  if (!d) return "";
  const dt = new Date(d.length <= 10 ? d + "T00:00:00+09:00" : d);
  const parts = new Intl.DateTimeFormat("ko-KR", { timeZone: KST, month: "numeric", day: "numeric", weekday: "short" }).formatToParts(dt);
  const g = (t: string) => parts.find((p) => p.type === t)?.value ?? "";
  return `${g("month")}/${g("day")}(${g("weekday")})`; // 예) 12/9(수)
}
function fmtDateTime(d: string | null): string {
  if (!d) return "";
  const t = new Intl.DateTimeFormat("ko-KR", { timeZone: KST, hour: "2-digit", minute: "2-digit", hour12: false }).format(new Date(d));
  return `${fmtDate(d)} ${t}`;
}

async function log(user_id: string, kind: string, key: string, status: string, detail: string, toTail = "") {
  // 전화번호는 뒤 4자리만 남김(개인정보 최소화)
  await supabase.from("alimtalk_log").insert({ user_id, kind, key, status, detail: detail.slice(0, 500), to_tail: toTail });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json(405, { error: "POST만 지원해요" });

  const token = (req.headers.get("Authorization") ?? "").replace("Bearer ", "");
  if (!(await isServiceKey(token))) {
    const { data: { user }, error } = await supabase.auth.getUser(token);
    if (error || !user || !ADMINS.includes(user.email ?? "")) {
      return json(403, { error: "관리자만 발송할 수 있어요" });
    }
  }

  let body: { kind?: string; user_id?: string; routine_id?: number; meeting?: string };
  try { body = await req.json(); } catch { return json(400, { error: "JSON 본문이 필요해요" }); }
  const { kind, user_id } = body;
  if (!user_id || (kind !== "participation_approved" && kind !== "verify_approved" && kind !== "meeting_day" && kind !== "meeting_soon" && kind !== "routine_start" && kind !== "routine_midway")) {
    return json(400, { error: "kind(participation_approved|verify_approved|meeting_day|meeting_soon|routine_start|routine_midway)와 user_id가 필요해요" });
  }
  if ((kind === "routine_start" || kind === "routine_midway") && !body.routine_id) {
    return json(400, { error: "routine_start·routine_midway는 routine_id가 필요해요" });
  }
  if ((kind === "meeting_day" || kind === "meeting_soon") && (!body.routine_id || (body.meeting !== "kickoff" && body.meeting !== "closing"))) {
    return json(400, { error: "meeting_day·meeting_soon은 routine_id와 meeting(kickoff|closing)이 필요해요" });
  }

  const env = (k: string) => Deno.env.get(k) ?? "";
  const apiKey = env("SOLAPI_API_KEY"), apiSecret = env("SOLAPI_API_SECRET"), pfId = env("SOLAPI_PF_ID");
  const sender = env("SOLAPI_SENDER").replace(/\D/g, "");
  // 서류 승인은 재학 상태에 따라 템플릿이 다름 — 재학생(enrolled)은 「청소년 인증 승인」, 그 외(학교밖·대안학교)는 「학교밖 승인」
  let isStudent = false;
  if (kind === "verify_approved") {
    const { data: sp } = await supabase.from("profiles").select("school_status").eq("id", user_id).single();
    isStudent = sp?.school_status === "enrolled";
  }
  const templateId = kind === "participation_approved" ? env("SOLAPI_TPL_PARTICIPATION")
    : kind === "meeting_day" ? env("SOLAPI_TPL_MEETING")
    : kind === "meeting_soon" ? env("SOLAPI_TPL_MEETING_SOON")
    : kind === "routine_start" ? env("SOLAPI_TPL_START")
    : kind === "routine_midway" ? env("SOLAPI_TPL_MIDWAY")
    : isStudent ? env("SOLAPI_TPL_VERIFY_STUDENT") : env("SOLAPI_TPL_VERIFY");
  const key = kind === "participation_approved" ? `routine:${body.routine_id ?? ""}`
    : kind === "meeting_day" ? `meeting:${body.routine_id}:${body.meeting}`
    : kind === "meeting_soon" ? `meeting_soon:${body.routine_id}:${body.meeting}`
    : kind === "routine_start" ? `start:${body.routine_id}`
    : kind === "routine_midway" ? `midway:${body.routine_id}` : "verify";
  if (!apiKey || !apiSecret || !pfId || !sender || !templateId) {
    await log(user_id, kind, key, "skipped", "비밀값(SOLAPI_*)이 아직 설정되지 않음");
    return json(200, { ok: false, skipped: "not_configured" });
  }

  // 같은 사람에게 같은 알림을 두 번 보내지 않음(승인 → 되돌림 → 재승인 등)
  const { data: dup } = await supabase.from("alimtalk_log").select("id")
    .eq("user_id", user_id).eq("kind", kind).eq("key", key).eq("status", "sent").limit(1);
  if (dup && dup.length) return json(200, { ok: false, skipped: "already_sent" });

  const { data: prof } = await supabase.from("profiles").select("name,real_name,phone").eq("id", user_id).single();
  const phone = (prof?.phone ?? "").replace(/\D/g, "");
  if (!/^01\d{8,9}$/.test(phone)) {
    await log(user_id, kind, key, "skipped", "전화번호가 없거나 휴대폰 번호 형식이 아님");
    return json(200, { ok: false, skipped: "no_phone" });
  }
  const tail = phone.slice(-4);
  const name = prof?.real_name || prof?.name || "회원";

  let variables: Record<string, string>;
  let text: string; // 알림톡 실패 시 대체 문자 내용
  if (kind === "participation_approved") {
    if (!body.routine_id) return json(400, { error: "routine_id가 필요해요" });
    const { data: r } = await supabase.from("routines")
      .select("title,start_date,end_date,kickoff_at,is_free").eq("id", body.routine_id).single();
    if (!r) { await log(user_id, kind, key, "failed", "루틴을 찾지 못함", tail); return json(404, { error: "루틴 없음" }); }
    const period = r.is_free ? "참여 승인일부터 개인별 진행" : `${fmtDate(r.start_date)} ~ ${fmtDate(r.end_date)}`;
    const ot = r.kickoff_at ? fmtDateTime(r.kickoff_at) : "별도 안내 예정";
    variables = {
      "#{이름}": name, "#{루틴명}": r.title, "#{기간}": period, "#{OT}": ot, "#{루틴번호}": String(body.routine_id),
    };
    text = `[한끗루틴] ${name}님, 루틴 참여가 승인됐어요! 기간과 오티 일정은 앱에서 확인해 주세요.`;
  } else if (kind === "routine_start") {
    const { data: r } = await supabase.from("routines").select("title").eq("id", body.routine_id!).single();
    if (!r) { await log(user_id, kind, key, "failed", "루틴을 찾지 못함", tail); return json(404, { error: "루틴 없음" }); }
    variables = { "#{이름}": name, "#{루틴명}": r.title, "#{루틴번호}": String(body.routine_id) };
    text = `[한끗루틴] ${name}님, 오늘부터 루틴이 시작돼요! 앱에서 첫 인증을 남겨 보세요.`;
  } else if (kind === "routine_midway") {
    const { data: r } = await supabase.from("routines")
      .select("title,start_date,end_date,is_free,completion_ratio_pct").eq("id", body.routine_id!).single();
    const { data: rp } = await supabase.from("routine_participants")
      .select("duration_days").eq("routine_id", body.routine_id!).eq("user_id", user_id).single();
    const { count } = await supabase.from("certifications")
      .select("id", { count: "exact", head: true }).eq("routine_id", body.routine_id!).eq("user_id", user_id);
    if (!r) { await log(user_id, kind, key, "failed", "루틴을 찾지 못함", tail); return json(404, { error: "루틴 없음" }); }
    const days = r.is_free ? (rp?.duration_days ?? 0)
      : Math.round((Date.parse(r.end_date) - Date.parse(r.start_date)) / 86400000) + 1;
    const goal = Math.max(1, Math.floor(days * (r.completion_ratio_pct ?? 67) / 100));
    const cnt = count ?? 0, need = goal - cnt;
    if (need <= 0) { await log(user_id, kind, key, "skipped", "이미 완주 기준 달성", tail); return json(200, { ok: false, skipped: "goal_met" }); }
    variables = { "#{이름}": name, "#{루틴명}": r.title, "#{인증수}": String(cnt), "#{남은인증}": String(need), "#{루틴번호}": String(body.routine_id) };
    text = `[한끗루틴] ${name}님, 벌써 절반 왔어요! ${need}번만 더 인증하면 완주예요. 오늘도 한끗 남겨요!`;
  } else if (kind === "meeting_day" || kind === "meeting_soon") {
    const { data: r } = await supabase.from("routines")
      .select("title,kickoff_at,closing_at").eq("id", body.routine_id!).single();
    const at = body.meeting === "kickoff" ? r?.kickoff_at : r?.closing_at;
    if (!r || !at) { await log(user_id, kind, key, "failed", "루틴 또는 모임 일시를 찾지 못함", tail); return json(404, { error: "모임 없음" }); }
    const label = body.meeting === "kickoff" ? "오리엔테이션" : "공유회";
    variables = { "#{이름}": name, "#{루틴명}": r.title, "#{모임}": label, "#{일시}": fmtDateTime(at), "#{루틴번호}": String(body.routine_id) };
    text = kind === "meeting_soon"
      ? `[한끗루틴] ${name}님, 참여하시는 ${r.title} 루틴의 ${label}이 1시간 뒤에 시작돼요! (${fmtDateTime(at)}) 앱의 「줌 열기」로 입장해 주세요.`
      : `[한끗루틴] ${name}님, 오늘 오티·공유회예요! 앱의 「줌 열기」로 입장해 주세요.`;
  } else {
    variables = { "#{이름}": name };
    text = isStudent
      ? `[한끗루틴] ${name}님, 청소년 인증 완료! 이제 원하는 루틴을 신청할 수 있어요.`
      : `[한끗루틴] ${name}님, 서류 확인 완료! 학교밖청소년 전용 루틴에도 참여할 수 있어요.`;
  }

  const message = {
    to: phone, from: sender, text, type: "ATA",
    ...(kind === "meeting_soon" ? { subject: "[한끗루틴] 모임 1시간 전 안내" } : {}), // 대체 문자가 장문(LMS)이 될 때의 제목
    kakaoOptions: { pfId, templateId, variables, disableSms: false }, // 알림톡 실패 시 문자로 대체 발송
  };
  try {
    const res = await fetch("https://api.solapi.com/messages/v4/send", {
      method: "POST",
      headers: { "Content-Type": "application/json", Authorization: await solapiAuth(apiKey, apiSecret) },
      body: JSON.stringify({ message }),
    });
    const out = await res.text();
    if (!res.ok) {
      await log(user_id, kind, key, "failed", `HTTP ${res.status} ${out}`, tail);
      return json(502, { ok: false, error: out });
    }
    await log(user_id, kind, key, "sent", out, tail);
    return json(200, { ok: true });
  } catch (e) {
    await log(user_id, kind, key, "failed", String(e), tail);
    return json(500, { ok: false, error: String(e) });
  }
});
