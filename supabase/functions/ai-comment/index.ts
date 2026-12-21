// 한끗루틴 AI 댓글 추천 Edge Function (2026-12-21)
// 끗짱·관리자가 인증글 댓글칸을 누르면, 그 인증의 사진·소감을 보고 존댓말 댓글 초안 2개를 만들어 줌.
// 초안은 입력칸에 채워지기만 하고, 사람이 읽고 고쳐서 직접 등록함(자동 등록 없음).
// 호출: POST { cert_id } (본인 JWT 필수). 인증 내용·사진은 서버가 직접 읽음(클라이언트가 보낸 내용은 안 믿음).
// 힘든 내용(자해·학대·위기 신호 등)이면 추천 대신 sensitive: true를 돌려줌 → 화면엔 「직접 읽고 답해 주세요」.
// 이름·닉네임은 AI에 보내지 않음.
import { createClient } from "npm:@supabase/supabase-js@2";
import { encodeBase64 } from "jsr:@std/encoding@1/base64";

const supabase = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
);

const ADMINS = ["dev@youthvoice.or.kr", "yv@youthvoice.or.kr"];
const CP_MARK = "/storage/v1/object/public/cert-photos/";
const MAX_PHOTOS = 2;
const MAX_PHOTO_BYTES = 3_500_000;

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

function cpPath(u: string): string | null {
  const i = u.indexOf(CP_MARK);
  if (i < 0) return null;
  try { return decodeURIComponent(u.slice(i + CP_MARK.length).split("?")[0]); } catch { return null; }
}
function thumbPath(p: string): string {
  return /\.[^./]+$/.test(p) ? p.replace(/\.[^./]+$/, "_t.jpg") : p + "_t.jpg";
}

// 작은 사진(_t.jpg)을 먼저, 없으면 원본(너무 크면 건너뜀)
async function loadPhoto(url: string): Promise<{ media_type: string; data: string } | null> {
  const p = cpPath(url);
  if (!p) return null;
  for (const path of [thumbPath(p), p]) {
    const { data, error } = await supabase.storage.from("cert-photos").download(path);
    if (error || !data) continue;
    if (data.size > MAX_PHOTO_BYTES) continue;
    let type = data.type || "image/jpeg";
    if (!["image/jpeg", "image/png", "image/webp", "image/gif"].includes(type)) type = "image/jpeg";
    return { media_type: type, data: encodeBase64(new Uint8Array(await data.arrayBuffer())) };
  }
  return null;
}

const SYSTEM = `당신은 학교 밖 청소년이 15일 동안 생활 루틴을 실천하는 활동 「한끗루틴」의 운영진(끗짱)을 돕습니다.
청소년이 올린 오늘의 인증(사진과 소감)을 보고, 운영진이 달 응원 댓글 초안 2개를 만드세요. 운영진이 읽고 고쳐서 직접 올립니다.

규칙:
- 존댓말(~요)로 씁니다. 각 1~2문장, 70자 안팎.
- 사진이나 소감 속 구체적인 내용을 하나 이상 짚어서, 읽어 봤다는 게 느껴지게 씁니다.
- 두 초안은 느낌을 다르게: 하나는 구체적인 공감·인정, 하나는 가벼운 질문이나 내일을 기대하는 말.
- 과한 칭찬, 평가, 훈계, 조언, 비교는 하지 않습니다. 이모지는 0~1개.
- 이름은 쓰지 않습니다. 사진 속 사람의 외모는 언급하지 않습니다.
- 소감이나 사진에 자해·자살, 학대·폭력, 심한 우울이나 위기 신호처럼 사람이 직접 살펴야 할 내용이 있으면 초안을 만들지 말고 sensitive를 true로 합니다.

JSON으로만 답하세요: {"sensitive": false, "suggestions": ["초안1", "초안2"]}`;

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json(405, { error: "POST만 지원해요" });

  const token = (req.headers.get("Authorization") ?? "").replace("Bearer ", "");
  const { data: { user }, error: authErr } = await supabase.auth.getUser(token);
  if (authErr || !user) return json(401, { error: "로그인이 필요해요" });

  // 관리자 또는 승인된 끗짱만
  const isAdmin = ADMINS.includes(user.email ?? "");
  if (!isAdmin) {
    const { data: prof } = await supabase.from("profiles").select("role,kkutjjang_status").eq("id", user.id).single();
    if (!prof || prof.role !== "kkutjjang" || prof.kkutjjang_status !== "approved") {
      return json(403, { error: "끗짱·관리자만 쓸 수 있어요" });
    }
  }

  let certId: number;
  try {
    certId = Number((await req.json())?.cert_id);
  } catch {
    return json(400, { error: "잘못된 요청이에요" });
  }
  if (!Number.isFinite(certId)) return json(400, { error: "잘못된 요청이에요" });

  const { data: cert } = await supabase.from("certifications")
    .select("id,routine_id,content,photo_url,photo_urls").eq("id", certId).single();
  if (!cert) return json(404, { error: "인증을 찾지 못했어요" });
  const { data: routine } = await supabase.from("routines").select("title").eq("id", cert.routine_id).single();

  const urls: string[] = (cert.photo_urls && cert.photo_urls.length) ? cert.photo_urls : (cert.photo_url ? [cert.photo_url] : []);
  const photos = (await Promise.all(urls.slice(0, MAX_PHOTOS).map(loadPhoto))).filter(Boolean) as { media_type: string; data: string }[];

  const content: unknown[] = photos.map((p) => ({ type: "image", source: { type: "base64", media_type: p.media_type, data: p.data } }));
  content.push({
    type: "text",
    text: `루틴: ${routine?.title ?? "(알 수 없음)"}\n사진: ${photos.length}장\n소감:\n${(cert.content ?? "").slice(0, 1500) || "(소감 없음)"}`,
  });

  const apiKey = Deno.env.get("ANTHROPIC_API_KEY");
  if (!apiKey) return json(500, { error: "AI 기능이 아직 설정되지 않았어요" });

  const res = await fetch("https://api.anthropic.com/v1/messages", {
    method: "POST",
    headers: { "Content-Type": "application/json", "x-api-key": apiKey, "anthropic-version": "2023-06-01" },
    body: JSON.stringify({
      model: "claude-haiku-5-5", // 비용을 줄이려고 가벼운 모델(2026-12-21 사용자 결정)
      max_tokens: 400,
      system: SYSTEM,
      messages: [{ role: "user", content }],
    }),
  });
  if (!res.ok) return json(502, { error: "AI 호출 실패: " + (await res.text()).slice(0, 300) });

  const data = await res.json();
  const text: string = data.content?.find((b: { type: string }) => b.type === "text")?.text ?? "";
  try {
    const m = text.match(/\{[\s\S]*\}/);
    const parsed = JSON.parse(m ? m[0] : text);
    if (parsed.sensitive === true) return json(200, { sensitive: true, suggestions: [] });
    const suggestions = (Array.isArray(parsed.suggestions) ? parsed.suggestions : [])
      .filter((s: unknown) => typeof s === "string" && s.trim()).map((s: string) => s.trim().slice(0, 200)).slice(0, 2);
    if (!suggestions.length) return json(502, { error: "추천을 만들지 못했어요" });
    return json(200, { sensitive: false, suggestions });
  } catch {
    return json(502, { error: "추천을 만들지 못했어요" });
  }
});
