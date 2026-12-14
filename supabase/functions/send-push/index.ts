// 한끗루틴 Web Push 발송 Edge Function
// 호출: POST { user_id | user_ids | (target:'all') | (target:'routine', routine_id), title, body?, url?, admin_url? }
// admin_url: 관리자 앱(admin.html, push_subscriptions.app='admin') 홈 화면으로 보낼 때 누르면 열 주소.
//   admin_url 이 없으면 관리자 앱 구독으로는 보내지 않음(인증글·댓글 같은 알림은 한끗루틴 앱으로만)
// 권한: 관리자 계정 JWT 또는 service_role 키만 발송 가능
//   (anon 키는 클라이언트에 공개돼 있어, 그것만으로 발송을 허용하면
//    누구나 임의 사용자에게 푸시를 보낼 수 있음)
import webpush from "npm:web-push@3.6.7";
import { createClient } from "npm:@supabase/supabase-js@2";

const ADMINS = ["dev@youthvoice.or.kr", "yv@youthvoice.or.kr"];

const supabase = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
);

webpush.setVapidDetails(
  Deno.env.get("VAPID_SUBJECT") ?? "mailto:dev@youthvoice.or.kr",
  Deno.env.get("VAPID_PUBLIC_KEY")!,
  Deno.env.get("VAPID_PRIVATE_KEY")!,
);

// admin.html(GitHub Pages)이 다른 도메인(supabase.co)의 함수를 fetch로 호출하므로
// CORS 헤더가 없으면 브라우저가 요청 자체를 막아버림 ("Failed to send a request" 에러로 나타남)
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

// 토큰이 진짜 service 키인지 검증: 문자열 비교(레거시 JWT) 또는
// 그 키로 관리자 전용 API가 실제로 호출되는지 확인 (신형 sb_secret 키 대응)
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

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json(405, { error: "POST만 지원해요" });

  const token = (req.headers.get("Authorization") ?? "").replace("Bearer ", "");
  const fromService = await isServiceKey(token); // 트리거(notify_push)가 부른 경우 true, 관리자 화면이 직접 부른 경우 false
  if (!fromService) {
    const { data: { user }, error } = await supabase.auth.getUser(token);
    if (error || !user || !ADMINS.includes(user.email ?? "")) {
      return json(403, { error: "관리자만 발송할 수 있어요" });
    }
  }

  let body: {
    user_id?: string; user_ids?: string[]; target?: "all" | "routine"; routine_id?: number;
    title?: string; body?: string; url?: string; admin_url?: string; admin_only?: boolean;
  };
  try {
    body = await req.json();
  } catch {
    return json(400, { error: "JSON 본문이 필요해요" });
  }
  if (!body.title) return json(400, { error: "title은 필수예요" });

  let subs: { id: number; user_id: string; endpoint: string; p256dh: string; auth: string; app?: string }[] | null = null;
  let subErr: { message: string } | null = null;

  if (body.target === "all") {
    ({ data: subs, error: subErr } = await supabase
      .from("push_subscriptions").select("id,user_id,endpoint,p256dh,auth,app"));
  } else if (body.target === "routine") {
    if (!body.routine_id) return json(400, { error: "routine_id가 필요해요" });
    const { data: approved, error: rpErr } = await supabase
      .from("routine_participants").select("user_id")
      .eq("routine_id", body.routine_id).eq("status", "approved");
    if (rpErr) return json(500, { error: rpErr.message });
    const ids = (approved ?? []).map((p) => p.user_id);
    ({ data: subs, error: subErr } = ids.length
      ? await supabase.from("push_subscriptions").select("id,user_id,endpoint,p256dh,auth,app").in("user_id", ids)
      : { data: [], error: null });
  } else {
    const targets = body.user_ids ?? (body.user_id ? [body.user_id] : null);
    if (!targets?.length) return json(400, { error: "user_id·user_ids 또는 target이 필요해요" });
    ({ data: subs, error: subErr } = await supabase
      .from("push_subscriptions").select("id,user_id,endpoint,p256dh,auth,app").in("user_id", targets));
  }
  if (subErr) return json(500, { error: subErr.message });

  // 관리자 앱 구독(app='admin')은 admin_url 이 있는 알림만 받음 — 그 주소로 보냄
  subs = (subs ?? []).filter((s) => s.app !== "admin" || !!body.admin_url);
  // 관리자용 알림(notify_admin_push, 2026-12-14)은 관리자 앱 구독에만 — 한끗루틴 앱으로는 안 보냄
  if (body.admin_only) subs = subs.filter((s) => s.app === "admin");

  // 관리자가 보낸 알림이 폰 배너(그 순간 못 보면 사라짐)로만 남고 앱 안 알림 내역(🔔)엔
  // 안 남는다는 피드백(QA) — 일반 트리거 알림은 notify_push()가 notifications 테이블에도
  // 같이 남기는데, 이 함수는 관리자가 직접 호출하는 경로라 그게 빠져있었음. service role로
  // RLS 없이 직접 insert(사용자당 구독 기기가 여러 대일 수 있어 user_id로 중복 제거)
  // 트리거 알림(service 키 + user_id 한 명)은 notify_push()가 이미 notifications에 한 줄 남겼으므로 여기서 또 넣지 않음
  // (예전엔 둘 다 넣어서 앱 알림 내역에 같은 알림이 두 번씩 보였음). 예약 발송(target all/routine)과
  // 관리자 화면에서 직접 보낸 알림은 notify_push를 거치지 않으니 여기서 남김
  const alreadyRecorded = fromService && !!body.user_id && !body.target;
  const uniqueUserIds = [...new Set((subs ?? []).map((s) => s.user_id))];
  if (!alreadyRecorded && uniqueUserIds.length) {
    await supabase.from("notifications").insert(
      uniqueUserIds.map((uid) => ({
        user_id: uid,
        title: body.title,
        body: body.body ?? "",
        link: body.url ?? null,
      })),
    );
  }

  // 홈 화면 아이콘 숫자 배지 — 사용자별 "안 읽은 알림 수"(방금 넣은 알림 포함)를 푸시에 실어 보냄.
  // 서비스워커가 setAppBadge로 표시. 관리자 앱(app='admin')은 알림 내역함이 없어 배지를 붙이지 않음
  const unreadByUser = new Map<string, number>();
  await Promise.all(uniqueUserIds.map(async (uid) => {
    const { count } = await supabase.from("notifications")
      .select("id", { count: "exact", head: true }).eq("user_id", uid).eq("read", false).eq("for_admin", false);
    unreadByUser.set(uid, count ?? 0);
  }));

  const payloadFor = (app?: string, uid?: string) => JSON.stringify({
    title: body.title,
    body: body.body ?? "",
    url: app === "admin" ? body.admin_url : (body.url ?? "/youthit-routine/"),
    badge: app === "admin" || !uid ? undefined : unreadByUser.get(uid),
  });

  let sent = 0, removed = 0, failed = 0;
  await Promise.all((subs ?? []).map(async (s) => {
    try {
      await webpush.sendNotification(
        { endpoint: s.endpoint, keys: { p256dh: s.p256dh, auth: s.auth } },
        payloadFor(s.app, s.user_id),
      );
      sent++;
    } catch (e) {
      const status = (e as { statusCode?: number }).statusCode;
      // 410 Gone / 404: 구독이 만료됐거나 사용자가 브라우저에서 알림을 꺼버린 경우 → 정리
      if (status === 404 || status === 410) {
        await supabase.from("push_subscriptions").delete().eq("id", s.id);
        removed++;
      } else {
        failed++;
      }
    }
  }));

  return json(200, { sent, removed, failed, total: subs?.length ?? 0 });
});
