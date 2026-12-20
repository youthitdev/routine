const CACHE_NAME = 'hankkut-routine-v10';
// 앱이 놓인 경로(끝에 / 포함). 옛 주소(youthitdev.github.io/youthit-routine/)와 새 주소
// (youthit.youthvoice.or.kr/routine/) 양쪽에서 같은 코드가 돌도록 서비스 워커 범위(scope)에서 뽑음
const BASE = new URL(self.registration.scope).pathname;
// 홈 화면 아이콘 숫자 = 앱을 마지막으로 연 뒤 받은 푸시 수(2026-12-20). 예전엔 서버의 「안 읽은 알림 전체 수」를
// 실어 보내서, 푸시 5개를 받았는데 25처럼 크게 뜸(배너로만 보고 앱을 안 연 옛 알림까지 다 셈). 앱을 열면 0으로
const BADGE_CACHE = 'app-badge', BADGE_KEY = BASE + '__badge';
const ASSETS = ['', 'index.html', 'manifest.json', 'icon-192.png', 'icon-512.png',
  'tabler-icons/tabler-icons.css', 'tabler-icons/tabler-icons-subset.woff2'].map(f => BASE + f);
// DB·푸시가 보내는 알림 링크는 옛 접두어(/youthit-routine/)로 저장돼 있어서, 지금 경로로 바꿔 줌
const _normUrl = (u) => {
  if (!u) return BASE;
  for (const old of ['/youthit-routine/', '/routine/']) {
    if (u.startsWith(old)) return BASE + u.slice(old.length);
  }
  return u === '/youthit-routine' || u === '/routine' ? BASE : u;
};

self.addEventListener('install', e => {
  e.waitUntil(caches.open(CACHE_NAME).then(c => c.addAll(ASSETS)));
  self.skipWaiting();
});

self.addEventListener('activate', e => {
  e.waitUntil(
    caches.keys().then(keys =>
      Promise.all(keys.filter(k => k !== CACHE_NAME && k !== BADGE_CACHE).map(k => caches.delete(k)))
    )
  );
  self.clients.claim();
});

self.addEventListener('fetch', e => {
  if (!e.request.url.startsWith(self.location.origin)) return;
  e.respondWith(
    fetch(e.request)
      .then(res => {
        const clone = res.clone();
        caches.open(CACHE_NAME).then(c => c.put(e.request, clone));
        return res;
      })
      .catch(() => caches.match(e.request))
  );
});

self.addEventListener('push', e => {
  let data = {};
  try { data = e.data ? e.data.json() : {}; }
  catch { data = { title: '한끗루틴', body: e.data ? e.data.text() : '' }; }
  // 홈 화면 아이콘 숫자 — 받은 푸시를 하나씩 셈(관리자 앱 푸시는 badge가 없어 세지 않음)
  const setBadge = (typeof data.badge === 'number' && self.navigator && 'setAppBadge' in self.navigator)
    ? (async () => {
        const c = await caches.open(BADGE_CACHE);
        const r = await c.match(BADGE_KEY);
        const n = (r ? parseInt(await r.text(), 10) || 0 : 0) + 1;
        await c.put(BADGE_KEY, new Response(String(n)));
        await self.navigator.setAppBadge(n);
      })().catch(() => {})
    : Promise.resolve();
  e.waitUntil(Promise.all([setBadge, self.registration.showNotification(data.title || '한끗루틴', {
    body: data.body || '',
    icon: BASE + 'icon-192.png',
    badge: BASE + 'icon-192.png',
    // 모든 사용자 알림 진동 끔(2026-12-14 요청). 웹 알림은 진동만 따로 끌 수 없어 소리도 같이 꺼짐(silent).
    // 아이폰은 이 값을 무시할 수 있음 — 그땐 기기 설정 → 알림 → 한끗루틴 → 사운드 끄기
    silent: true, vibrate: [],
    data: { url: _normUrl(data.url) },
  })]));
});

self.addEventListener('notificationclick', e => {
  e.notification.close();
  const url = _normUrl(e.notification.data && e.notification.data.url);
  // 유스잇 화면(예: 소모임 /#program-g7)처럼 한끗루틴 밖 주소는 그 주소를 바로 엶(2026-12-15)
  if (!url.startsWith(BASE)) { e.waitUntil(clients.openWindow(url)); return; }
  // tab 외에 routine/post/cert 같은 구체적인 대상도 같이 실어서, 앱이 이미 열려있을 때도
  // "그 화면"으로 바로 들어갈 수 있게 함(QA 요청 — 예전엔 tab만 뽑아서 다 MY탭으로 갔음)
  const pick = (key) => { const m = url.match(new RegExp('[?&]' + key + '=(\\w+)')); return m ? m[1] : null; };
  const nav = { tab: pick('tab'), routine: pick('routine'), post: pick('post'), cert: pick('cert'), survey: pick('survey') };
  const hasTarget = nav.tab || nav.routine || nav.post || nav.cert || nav.survey;
  e.waitUntil(
    clients.matchAll({ type: 'window', includeUncontrolled: true }).then(list => {
      // 관리자 앱(admin.html) 알림은 관리자 창을, 한끗루틴 앱 알림은 앱 창을 찾아 열어줌(둘이 같이 열려 있어도 섞이지 않게)
      const wantsAdmin = /admin\.html/.test(url);
      for (const c of list) {
        const cp = new URL(c.url).pathname;
        if (cp.startsWith(BASE) && /admin\.html$/.test(cp) !== wantsAdmin) continue;
        if (cp.startsWith(BASE) && 'focus' in c) {
          // 앱이 이미 열려있으면 postMessage로 이동을 알려줌 — Client.navigate()는 iOS
          // Safari 등 일부 환경에서 안정적으로 동작 안 해서(그냥 focus만 되고 화면은 그대로
          // "홈"에 남아있는 것처럼 보이던 문제), 새로고침 없이 페이지 쪽에서 직접 화면을
          // 바꾸도록 위임
          if (hasTarget) c.postMessage({ type: 'notif-navigate', ...nav });
          return c.focus();
        }
      }
      return clients.openWindow(url);
    })
  );
});
