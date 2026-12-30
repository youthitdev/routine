// 루틴 공유 링크용 미리보기 페이지 생성 (2026-12-02)
// 카톡·슬랙 같은 곳은 자바스크립트를 실행하지 않고 처음 받은 HTML만 읽어서 링크 미리보기를 만들기 때문에,
// 루틴마다 그 루틴의 제목·설명·대표 이미지가 담긴 작은 페이지(s/<번호>.html)를 만들어 둠.
// 사람이 열면 바로 앱(/routine/?routine=<번호>)으로 넘어감. GitHub Actions(.github/workflows/share-pages.yml)가 주기적으로 실행.
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const SITE = 'https://youthit.youthvoice.or.kr/routine/';
const OUT = path.join(ROOT, 's');

// 앱(index.html)에 이미 공개돼 있는 주소·공개 키를 그대로 읽어 씀(따로 비밀 값 없음 — 비로그인 방문자와 같은 권한으로 읽음)
const html = fs.readFileSync(path.join(ROOT, 'index.html'), 'utf8');
const SB_URL = (html.match(/const SB_URL = '([^']+)'/) || [])[1];
const SB_KEY = (html.match(/const SB_KEY = '([^']+)'/) || [])[1];
if (!SB_URL || !SB_KEY) throw new Error('index.html에서 SB_URL/SB_KEY를 찾지 못했어요');

// 비로그인(anon)은 routines의 정해진 칸만 읽을 수 있어서(2026-12-11~) select=*는 401 — 쓰는 칸만 골라 읽음
const res = await fetch(`${SB_URL}/rest/v1/routines?select=id,title,emoji,description,start_date,end_date,partner_org,recruit_end_date,status,archived,cover_image_url&order=id.asc`, {
  headers: { apikey: SB_KEY, Authorization: `Bearer ${SB_KEY}` },
});
if (!res.ok) throw new Error(`루틴 목록을 읽지 못했어요: ${res.status} ${await res.text()}`);
const routines = (await res.json()).filter(r => !r.archived && r.status !== 'cancelled');

const esc = (s) => String(s ?? '').replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;');
const oneLine = (s) => String(s ?? '').replace(/\s+/g, ' ').trim();
const clip = (s, n) => (s.length > n ? s.slice(0, n - 1) + '…' : s);
const ymd = (d) => (d ? d.slice(2).replace(/-/g, '.') : '');   // 2026-12-09 → 26.12.09
const mdKo = (d) => { if (!d) return ''; const [, m, dd] = d.split('-'); return `${+m}월 ${+dd}일`; };

function pageFor(r) {
  const period = r.start_date && r.end_date ? `${ymd(r.start_date)}–${ymd(r.end_date)}` : '';
  const bits = [];
  if (r.partner_org) bits.push(`🤝 ${oneLine(r.partner_org)}`);
  if (period) bits.push(period);
  if (r.recruit_end_date && r.status === 'recruit') bits.push(`${mdKo(r.recruit_end_date)}까지 모집`);
  const intro = clip(oneLine(r.description), 70);
  const desc = [bits.join(' · '), intro].filter(Boolean).join(' — ') || '한끗루틴에서 함께해요';
  const title = `${r.emoji ? r.emoji + ' ' : ''}${oneLine(r.title)} — 한끗루틴`;
  const image = r.cover_image_url || `${SITE}og-image.png`;
  const target = `${SITE}?routine=${r.id}`;
  const own = `${SITE}s/${r.id}.html`;
  return `<!doctype html>
<html lang="ko">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${esc(title)}</title>
<meta name="robots" content="noindex">
<meta name="description" content="${esc(desc)}">
<meta property="og:type" content="website">
<meta property="og:site_name" content="한끗루틴">
<meta property="og:title" content="${esc(title)}">
<meta property="og:description" content="${esc(desc)}">
<meta property="og:url" content="${esc(own)}">
<meta property="og:image" content="${esc(image)}">
<meta name="twitter:card" content="summary_large_image">
<script>location.replace(${JSON.stringify(target)});</script>
</head>
<body style="font-family:-apple-system,'Apple SD Gothic Neo',sans-serif;text-align:center;padding:60px 20px;color:#333;">
  <p>한끗루틴으로 이동 중이에요…</p>
  <p><a href="${esc(target)}" style="color:#2E33BC;font-weight:700;">바로 가기</a></p>
</body>
</html>
`;
}

fs.mkdirSync(OUT, { recursive: true });
const keep = new Set();
for (const r of routines) {
  const file = `${r.id}.html`;
  keep.add(file);
  const next = pageFor(r);
  const f = path.join(OUT, file);
  if (!fs.existsSync(f) || fs.readFileSync(f, 'utf8') !== next) fs.writeFileSync(f, next);
}
// 사라지거나 보관·폐강된 루틴의 페이지는 지움(링크는 404.html이 앱으로 보내 줌)
for (const f of fs.readdirSync(OUT)) if (f.endsWith('.html') && !keep.has(f)) fs.unlinkSync(path.join(OUT, f));
console.log(`공유 페이지 ${routines.length}개 (${[...keep].join(', ')})`);
