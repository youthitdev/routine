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

// ── 실제 앱 알림(2026-12-23) ─────────────────────────────────────────────
// push_subscriptions.endpoint 가 'apns:<토큰>'(아이폰) 또는 'fcm:<토큰>'(안드로이드)면 웹 푸시 대신 여기로 보냄.
// 시크릿: APNS_KEY(.p8 내용), APNS_KEY_ID, APNS_TEAM_ID / FCM_SERVICE_ACCOUNT(서비스 계정 JSON 전체)
const APNS_TOPIC = "kr.or.youthvoice.routine";
const b64url = (b: ArrayBuffer | Uint8Array | string) => {
  const bytes = typeof b === "string" ? new TextEncoder().encode(b) : new Uint8Array(b as ArrayBuffer);
  let s = ""; bytes.forEach((x) => s += String.fromCharCode(x));
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
};
const pemToDer = (pem: string) => Uint8Array.from(atob(pem.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "")), (c) => c.charCodeAt(0));

let apnsJwt: { token: string; at: number } | null = null;
async function getApnsJwt(): Promise<string | null> {
  const key = Deno.env.get("APNS_KEY"), kid = Deno.env.get("APNS_KEY_ID"), iss = Deno.env.get("APNS_TEAM_ID");
  if (!key || !kid || !iss) return null;
  const now = Math.floor(Date.now() / 1000);
  if (apnsJwt && now - apnsJwt.at < 3000) return apnsJwt.token; // 애플은 20분~1시간 사이 재사용 권장
  const k = await crypto.subtle.importKey("pkcs8", pemToDer(key), { name: "ECDSA", namedCurve: "P-256" }, false, ["sign"]);
  const unsigned = b64url(JSON.stringify({ alg: "ES256", kid })) + "." + b64url(JSON.stringify({ iss, iat: now }));
  const sig = await crypto.subtle.sign({ name: "ECDSA", hash: "SHA-256" }, k, new TextEncoder().encode(unsigned));
  apnsJwt = { token: unsigned + "." + b64url(sig), at: now };
  return apnsJwt.token;
}
// 결과: "ok" | "gone"(토큰 정리) | "fail"
async function sendApns(deviceToken: string, title: string, bodyText: string, url: string): Promise<"ok" | "gone" | "fail"> {
  const jwt = await getApnsJwt();
  if (!jwt) return "fail";
  const payload = JSON.stringify({ aps: { alert: { title, body: bodyText }, sound: "default" }, url });
  // TestFlight·앱스토어는 운영 서버, Xcode로 직접 설치한 앱은 개발 서버 토큰이라 운영에서 BadDeviceToken이면 개발 서버로 한 번 더
  for (const host of ["api.push.apple.com", "api.sandbox.push.apple.com"]) {
    const r = await fetch(`https://${host}/3/device/${deviceToken}`, {
      method: "POST",
      headers: { authorization: `bearer ${jwt}`, "apns-topic": APNS_TOPIC, "apns-push-type": "alert", "apns-priority": "10" },
      body: payload,
    });
    if (r.ok) return "ok";
    const reason = (await r.json().catch(() => ({}))).reason ?? "";
    if (r.status === 410 || reason === "Unregistered") return "gone";
    if (reason === "BadDeviceToken" && host === "api.push.apple.com") continue;
    if (reason === "BadDeviceToken") return "gone";
    console.warn("APNs 실패", r.status, reason);
    return "fail";
  }
  return "fail";
}

let fcmAuth: { token: string; exp: number; project: string } | null = null;
async function getFcmAuth() {
  const raw = Deno.env.get("FCM_SERVICE_ACCOUNT");
  if (!raw) return null;
  const now = Math.floor(Date.now() / 1000);
  if (fcmAuth && fcmAuth.exp - 60 > now) return fcmAuth;
  const sa = JSON.parse(raw);
  const k = await crypto.subtle.importKey("pkcs8", pemToDer(sa.private_key), { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
  const unsigned = b64url(JSON.stringify({ alg: "RS256", typ: "JWT" })) + "." + b64url(JSON.stringify({
    iss: sa.client_email, scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token", iat: now, exp: now + 3600,
  }));
  const sig = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", k, new TextEncoder().encode(unsigned));
  const r = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST", headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion: unsigned + "." + b64url(sig) }),
  });
  const j = await r.json();
  if (!j.access_token) { console.warn("FCM 인증 실패", j); return null; }
  fcmAuth = { token: j.access_token, exp: now + (j.expires_in ?? 3600), project: sa.project_id };
  return fcmAuth;
}
async function sendFcm(deviceToken: string, title: string, bodyText: string, url: string): Promise<"ok" | "gone" | "fail"> {
  const a = await getFcmAuth();
  if (!a) return "fail";
  const r = await fetch(`https://fcm.googleapis.com/v1/projects/${a.project}/messages:send`, {
    method: "POST",
    headers: { Authorization: `Bearer ${a.token}`, "Content-Type": "application/json" },
    body: JSON.stringify({ message: {
      token: deviceToken, notification: { title, body: bodyText }, data: { url },
      android: { priority: "high", notification: { sound: "default", color: "#2E33BC" } },
    } }),
  });
  if (r.ok) return "ok";
  const err = await r.json().catch(() => ({}));
  const code = err?.error?.details?.find?.((d: { errorCode?: string }) => d.errorCode)?.errorCode ?? err?.error?.status;
  if (r.status === 404 || code === "UNREGISTERED") return "gone";
  console.warn("FCM 실패", r.status, JSON.stringify(err).slice(0, 300));
  return "fail";
}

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
      // 원인 구분용(2026-12-23): 로그인 확인 실패인지, 관리자 아닌 계정인지
      return json(403, { error: "관리자만 발송할 수 있어요", reason: error ? `로그인 확인 실패: ${error.message}` : !user ? "로그인 정보 없음" : `관리자 아닌 계정: ${user.email}` });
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
  // 관리자가 사람을 골라 보낸 알림(user_ids)은 알림을 안 켠 사람도 알림함(🔔)에는 남김(2026-12-23)
  const recordIds = !fromService && body.user_ids?.length ? [...new Set(body.user_ids)] : uniqueUserIds;
  if (!alreadyRecorded && recordIds.length) {
    await supabase.from("notifications").insert(
      recordIds.map((uid) => ({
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
    // 실제 앱(아이폰·안드로이드) 토큰
    if (s.endpoint.startsWith("apns:") || s.endpoint.startsWith("fcm:")) {
      const url = s.app === "admin" ? (body.admin_url ?? "") : (body.url ?? "/routine/");
      const fn = s.endpoint.startsWith("apns:") ? sendApns : sendFcm;
      let r: "ok" | "gone" | "fail" = "fail";
      try { r = await fn(s.endpoint.replace(/^(apns|fcm):/, ""), body.title!, body.body ?? "", url); } catch (e) { console.warn("앱 알림 오류", e); }
      if (r === "ok") sent++;
      else if (r === "gone") { await supabase.from("push_subscriptions").delete().eq("id", s.id); removed++; }
      else failed++;
      return;
    }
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
