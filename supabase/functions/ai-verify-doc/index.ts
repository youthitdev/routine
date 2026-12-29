// 한끗루틴 청소년 확인 서류 AI 미리 판독 Edge Function (2026-12-29, 마이그레이션 2026-12-29g)
// 서류가 올라오면 DB 트리거가 service_role 키로 호출(POST { user_id }). 관리자는 본인 JWT로 다시 판독 가능.
// 결과는 verify_ai_checks 표에만 저장(관리자만 읽음). 승인·반려는 하지 않음 — 운영진 심사 보조용.
// 개인정보 처리방침 시행일(2027-01-06 KST) 전에는 아무것도 보내지 않고 건너뜀.
import { createClient } from "npm:@supabase/supabase-js@2";
import { encodeBase64 } from "jsr:@std/encoding@1/base64";

const SR_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const supabase = createClient(Deno.env.get("SUPABASE_URL")!, SR_KEY);

const ADMINS = ["dev@youthvoice.or.kr", "yv@youthvoice.or.kr"];
const START_KST = "2027-01-06";
const MODEL = "claude-sonnet-5-6"; // 서류 글씨를 읽어야 해서 댓글 추천(Haiku)보다 정확한 모델
const MAX_BYTES = 4_500_000;

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};
function json(status: number, data: unknown): Response {
  return new Response(JSON.stringify(data), { status, headers: { "Content-Type": "application/json", ...corsHeaders } });
}
function todayKst(): string {
  return new Date(Date.now() + 9 * 3600_000).toISOString().slice(0, 10);
}

const SCHOOL_LABEL: Record<string, string> = {
  out_of_school: "학교 밖 청소년", alternative: "대안학교", enrolled: "재학 중",
};

const SYSTEM = `당신은 청소년 활동 「한끗루틴」 운영진의 서류 심사를 돕습니다. 청소년이 낸 확인 서류 사진(또는 PDF)을 읽고, 가입 정보와 맞는지 미리 판독합니다.
최종 승인·반려는 운영진이 직접 하므로, 확실하지 않은 것은 확실하지 않다고 씁니다. 추측으로 채우지 않습니다.

학교 밖 청소년(대안학교 포함) 인정 서류: 정원외관리증명서, 검정고시 합격증서·합격증명서, 대안학교 재학증명서, 제적증명서, 자퇴 확인서 등 학교 밖임을 보여 주는 서류.
재학 청소년 인정 서류: 학생증(이름·학교가 보이는 면), 재학증명서, 청소년증.

확인할 것:
1. 서류 종류
2. 서류의 이름이 가입 실명과 같은지(띄어쓰기·가림 표시는 무시)
3. 서류의 생년월일이 가입 생년월일과 같은지(서류에 없으면 null)
4. 서류가 보여 주는 상태(학교 밖·대안·재학)가 가입한 재학 상태와 맞는지
5. 발급일·기준일(있으면), 너무 오래되지 않았는지(1년 넘으면 메모)
6. 흐림·잘림·화면 캡처·편집 흔적처럼 운영진이 직접 봐야 할 점
주민등록번호 뒷자리 같은 민감한 숫자는 결과에 옮겨 적지 않습니다.

JSON으로만 답하세요:
{"readable": true, "doc_type": "서류 종류(한국어)", "name_on_doc": "서류의 이름 또는 null", "name_match": true|false|null,
 "birth_match": true|false|null, "status_on_doc": "out_of_school|alternative|enrolled|unknown", "status_match": true|false|null,
 "issue_date": "YYYY-MM-DD 또는 null", "concerns": ["운영진이 볼 점"], "verdict": "looks_ok|check|likely_reject", "summary": "한 줄 요약(40자 안팎)"}`;

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json(405, { error: "POST만 지원해요" });

  const token = (req.headers.get("Authorization") ?? "").replace("Bearer ", "");
  let trusted = token === SR_KEY;
  if (!trusted) {
    const { data: { user } } = await supabase.auth.getUser(token);
    if (!user || !ADMINS.includes(user.email ?? "")) return json(403, { error: "관리자만 쓸 수 있어요" });
    trusted = true;
  }

  let userId = "";
  try { userId = String((await req.json())?.user_id ?? ""); } catch { /* */ }
  if (!/^[0-9a-f-]{36}$/i.test(userId)) return json(400, { error: "잘못된 요청이에요" });

  if (todayKst() < START_KST) return json(200, { skipped: "개인정보 처리방침 시행일(2027-01-06) 전이라 판독하지 않았어요" });

  const { data: prof } = await supabase.from("profiles")
    .select("real_name,birth_date,school_status,verify_doc_url,role").eq("id", userId).single();
  if (!prof || !prof.verify_doc_url) return json(404, { error: "제출한 서류가 없어요" });

  const path: string = prof.verify_doc_url;
  const save = async (result: Record<string, unknown>) => {
    await supabase.from("verify_ai_checks").upsert({
      user_id: userId, doc_path: path, result, model: MODEL, created_at: new Date().toISOString(),
    }, { onConflict: "user_id" });
    return json(200, { ok: true, result });
  };

  const { data: file, error: dlErr } = await supabase.storage.from("verify-docs").download(path);
  if (dlErr || !file) return save({ readable: false, verdict: "check", summary: "서류 파일을 열지 못했어요", concerns: ["파일을 직접 확인해 주세요"] });
  if (file.size > MAX_BYTES) return save({ readable: false, verdict: "check", summary: "파일이 커서 AI가 읽지 않았어요", concerns: ["파일을 직접 확인해 주세요"] });

  const lower = path.toLowerCase();
  let block: unknown;
  const b64 = encodeBase64(new Uint8Array(await file.arrayBuffer()));
  if (lower.endsWith(".pdf") || file.type === "application/pdf") {
    block = { type: "document", source: { type: "base64", media_type: "application/pdf", data: b64 } };
  } else {
    let t = file.type || "";
    if (!["image/jpeg", "image/png", "image/webp", "image/gif"].includes(t)) {
      if (/\.(jpe?g)$/.test(lower)) t = "image/jpeg";
      else if (lower.endsWith(".png")) t = "image/png";
      else if (lower.endsWith(".webp")) t = "image/webp";
      else return save({ readable: false, verdict: "check", summary: "AI가 읽을 수 없는 파일 형식이에요(HEIC 등)", concerns: ["파일을 직접 확인해 주세요"] });
    }
    block = { type: "image", source: { type: "base64", media_type: t, data: b64 } };
  }

  const apiKey = Deno.env.get("ANTHROPIC_API_KEY");
  if (!apiKey) return json(500, { error: "AI 기능이 아직 설정되지 않았어요" });

  const info = `가입 정보\n- 실명: ${prof.real_name ?? "(없음)"}\n- 생년월일: ${prof.birth_date ?? "(없음)"}\n- 재학 상태: ${SCHOOL_LABEL[prof.school_status ?? ""] ?? "(없음)"}\n- 오늘: ${todayKst()}`;
  const res = await fetch("https://api.anthropic.com/v1/messages", {
    method: "POST",
    headers: { "Content-Type": "application/json", "x-api-key": apiKey, "anthropic-version": "2023-06-01" },
    body: JSON.stringify({
      model: MODEL, max_tokens: 600, system: SYSTEM,
      messages: [{ role: "user", content: [block, { type: "text", text: info }] }],
    }),
  });
  if (!res.ok) return save({ readable: false, verdict: "check", summary: "AI 호출에 실패했어요", concerns: [(await res.text()).slice(0, 200)] });

  const data = await res.json();
  const text: string = data.content?.find((b: { type: string }) => b.type === "text")?.text ?? "";
  try {
    const m = text.match(/\{[\s\S]*\}/);
    const r = JSON.parse(m ? m[0] : text);
    const verdict = ["looks_ok", "check", "likely_reject"].includes(r.verdict) ? r.verdict : "check";
    return save({
      readable: r.readable !== false,
      doc_type: String(r.doc_type ?? "").slice(0, 60),
      name_on_doc: r.name_on_doc ? String(r.name_on_doc).slice(0, 30) : null,
      name_match: typeof r.name_match === "boolean" ? r.name_match : null,
      birth_match: typeof r.birth_match === "boolean" ? r.birth_match : null,
      status_on_doc: String(r.status_on_doc ?? "unknown").slice(0, 20),
      status_match: typeof r.status_match === "boolean" ? r.status_match : null,
      issue_date: r.issue_date ? String(r.issue_date).slice(0, 10) : null,
      concerns: (Array.isArray(r.concerns) ? r.concerns : []).map((c: unknown) => String(c).slice(0, 120)).slice(0, 5),
      verdict,
      summary: String(r.summary ?? "").slice(0, 80),
    });
  } catch {
    return save({ readable: false, verdict: "check", summary: "AI 답을 읽지 못했어요", concerns: ["서류를 직접 확인해 주세요"] });
  }
});
