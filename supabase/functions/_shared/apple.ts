// Apple로 로그인 토큰 도우미(2026-12-28, 애플 심사 5.1.1(v) — 탈퇴 시 Apple 토큰 끊기)
// 비밀 값은 Supabase 대시보드 Edge Functions → Secrets에만 넣음: APPLE_KEY_ID, APPLE_PRIVATE_KEY(.p8 파일 내용 전체)
import { importPKCS8, SignJWT } from "npm:jose@5";

export const APPLE_TEAM_ID = "CHXB6N42WJ";
export const APPLE_CLIENT_ID = "kr.or.youthvoice.routine"; // 앱 번들 ID(네이티브 로그인의 aud)

// Apple에 보낼 client_secret(ES256 JWT, 5분짜리)
export async function appleClientSecret(): Promise<string | null> {
  const kid = Deno.env.get("APPLE_KEY_ID");
  const pem = Deno.env.get("APPLE_PRIVATE_KEY");
  if (!kid || !pem) return null;
  const key = await importPKCS8(pem.replace(/\\n/g, "\n").trim(), "ES256");
  const now = Math.floor(Date.now() / 1000);
  return await new SignJWT({})
    .setProtectedHeader({ alg: "ES256", kid })
    .setIssuer(APPLE_TEAM_ID)
    .setIssuedAt(now)
    .setExpirationTime(now + 300)
    .setAudience("https://appleid.apple.com")
    .setSubject(APPLE_CLIENT_ID)
    .sign(key);
}

// 로그인 때 받은 authorizationCode → refresh_token
export async function appleExchangeCode(code: string): Promise<{ refresh_token?: string; error?: string }> {
  const secret = await appleClientSecret();
  if (!secret) return { error: "APPLE_KEY_ID / APPLE_PRIVATE_KEY 시크릿이 없어요" };
  const res = await fetch("https://appleid.apple.com/auth/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ client_id: APPLE_CLIENT_ID, client_secret: secret, code, grant_type: "authorization_code" }),
  });
  const j = await res.json().catch(() => ({}));
  if (!res.ok) return { error: j.error || `HTTP ${res.status}` };
  return { refresh_token: j.refresh_token };
}

// 탈퇴 때 Apple 연결 끊기
export async function appleRevoke(refreshToken: string): Promise<boolean> {
  const secret = await appleClientSecret();
  if (!secret) return false;
  const res = await fetch("https://appleid.apple.com/auth/revoke", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ client_id: APPLE_CLIENT_ID, client_secret: secret, token: refreshToken, token_type_hint: "refresh_token" }),
  });
  return res.ok;
}
