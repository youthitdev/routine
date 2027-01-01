-- =====================================================
-- 한끗루틴 Supabase 스키마
-- Supabase > SQL Editor > New Query 에 붙여넣고 실행
-- =====================================================

-- 1. 프로필 (auth.users 확장)
CREATE TABLE profiles (
  id            uuid REFERENCES auth.users ON DELETE CASCADE PRIMARY KEY,
  name          text NOT NULL,
  role          text NOT NULL DEFAULT 'youth' CHECK (role IN ('youth', 'kkutjjang')),
  cert_count    int  DEFAULT 0,
  comm_count    int  DEFAULT 0,
  nadaeum       int  DEFAULT 0,
  cert_dates    text[] DEFAULT '{}',
  verify_status text DEFAULT 'none' CHECK (verify_status IN ('none','pending','approved','rejected')),
  verify_doc_url text,
  real_name     text,
  birth_date    date,
  phone         text,
  region_sido   text,
  region_sigugun text,
  school_status text CHECK (school_status IN ('out_of_school','enrolled','alternative')),
  created_at    timestamptz DEFAULT now()
);

-- 2. 루틴
CREATE TABLE routines (
  id          bigint PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  title       text NOT NULL,
  emoji       text DEFAULT '🌱',
  description text,
  partner_org text,
  tag         text,
  start_date  date,
  end_date    date,
  max_people  int  DEFAULT 10,
  eligibility text DEFAULT 'all' CHECK (eligibility IN ('all', 'out_of_school')),
  kickoff_at  timestamptz,
  closing_at  timestamptz,
  meeting_link text,
  status      text DEFAULT 'recruit' CHECK (status IN ('recruit', 'active', 'done')),
  created_by  uuid REFERENCES auth.users ON DELETE SET NULL,
  created_at  timestamptz DEFAULT now()
);
-- 기존 DB 마이그레이션: 이미 routines 테이블이 있는 경우 아래 한 줄만 실행하세요.
-- ALTER TABLE routines ADD COLUMN IF NOT EXISTS partner_org text;

-- 3. 루틴 참여자
CREATE TABLE routine_participants (
  routine_id  bigint REFERENCES routines(id) ON DELETE CASCADE,
  user_id     uuid   REFERENCES auth.users   ON DELETE CASCADE,
  status      text   DEFAULT 'pending' CHECK (status IN ('pending', 'approved', 'rejected')),
  application_note text,
  joined_at   timestamptz DEFAULT now(),
  PRIMARY KEY (routine_id, user_id)
);

-- 4. 인증
CREATE TABLE certifications (
  id          bigint PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  routine_id  bigint REFERENCES routines(id) ON DELETE CASCADE,
  user_id     uuid   REFERENCES auth.users   ON DELETE CASCADE,
  content     text,
  photo_url   text,
  created_at  timestamptz DEFAULT now()
);

-- 5. 인증 좋아요
CREATE TABLE cert_likes (
  cert_id     bigint REFERENCES certifications(id) ON DELETE CASCADE,
  user_id     uuid   REFERENCES auth.users          ON DELETE CASCADE,
  PRIMARY KEY (cert_id, user_id)
);

-- 6. 인증 댓글
CREATE TABLE cert_comments (
  id          bigint PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  cert_id     bigint REFERENCES certifications(id) ON DELETE CASCADE,
  user_id     uuid   REFERENCES auth.users          ON DELETE CASCADE,
  content     text   NOT NULL,
  created_at  timestamptz DEFAULT now()
);

-- 7. 커뮤니티 게시글
CREATE TABLE posts (
  id          bigint PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  type        text   CHECK (type IN ('notice', 'review')),
  title       text,
  content     text,
  author_id   uuid   REFERENCES auth.users ON DELETE SET NULL,
  routine_id  bigint REFERENCES routines(id) ON DELETE SET NULL,
  created_at  timestamptz DEFAULT now()
);

-- 8. 게시글 좋아요
CREATE TABLE post_likes (
  post_id     bigint REFERENCES posts(id) ON DELETE CASCADE,
  user_id     uuid   REFERENCES auth.users ON DELETE CASCADE,
  PRIMARY KEY (post_id, user_id)
);

-- 9. 끗짱에게 편지
CREATE TABLE letters (
  id            bigint PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  from_user_id  uuid   REFERENCES auth.users ON DELETE SET NULL,
  routine_id    bigint REFERENCES routines(id) ON DELETE SET NULL,
  content       text,
  opened        boolean DEFAULT false,
  created_at    timestamptz DEFAULT now()
);

-- 10. 나다움 포인트 로그
CREATE TABLE nadaeum_log (
  id          bigint PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  user_id     uuid   REFERENCES auth.users ON DELETE CASCADE,
  amount      int    NOT NULL,
  reason      text,
  created_at  timestamptz DEFAULT now()
);

-- =====================================================
-- RLS (Row Level Security) 활성화
-- =====================================================

ALTER TABLE profiles              ENABLE ROW LEVEL SECURITY;
ALTER TABLE routines              ENABLE ROW LEVEL SECURITY;
ALTER TABLE routine_participants  ENABLE ROW LEVEL SECURITY;
ALTER TABLE certifications        ENABLE ROW LEVEL SECURITY;
ALTER TABLE cert_likes            ENABLE ROW LEVEL SECURITY;
ALTER TABLE cert_comments         ENABLE ROW LEVEL SECURITY;
ALTER TABLE posts                 ENABLE ROW LEVEL SECURITY;
ALTER TABLE post_likes            ENABLE ROW LEVEL SECURITY;
ALTER TABLE letters               ENABLE ROW LEVEL SECURITY;
ALTER TABLE nadaeum_log           ENABLE ROW LEVEL SECURITY;

-- =====================================================
-- RLS 정책
-- =====================================================

-- profiles: 누구나 읽기, 본인만 수정
CREATE POLICY "profiles_select" ON profiles FOR SELECT USING (true);
CREATE POLICY "profiles_insert" ON profiles FOR INSERT WITH CHECK (auth.uid() = id);
CREATE POLICY "profiles_update" ON profiles FOR UPDATE USING (auth.uid() = id);

-- routines: 누구나 읽기, 끗짱만 생성
CREATE POLICY "routines_select" ON routines FOR SELECT USING (true);
CREATE POLICY "routines_insert" ON routines FOR INSERT WITH CHECK (auth.uid() = created_by);
CREATE POLICY "routines_update" ON routines FOR UPDATE USING (auth.uid() = created_by);

-- routine_participants: 누구나 읽기, 본인만 신청/삭제
CREATE POLICY "rp_select" ON routine_participants FOR SELECT USING (true);
CREATE POLICY "rp_insert" ON routine_participants FOR INSERT WITH CHECK (auth.uid() = user_id);
CREATE POLICY "rp_update" ON routine_participants FOR UPDATE USING (
  auth.uid() = user_id OR
  auth.uid() IN (SELECT created_by FROM routines WHERE id = routine_id)
);

-- certifications: 누구나 읽기, 본인만 작성
CREATE POLICY "cert_select" ON certifications FOR SELECT USING (true);
CREATE POLICY "cert_insert" ON certifications FOR INSERT WITH CHECK (auth.uid() = user_id);

-- cert_likes: 누구나 읽기, 본인만 좋아요
CREATE POLICY "cl_select" ON cert_likes FOR SELECT USING (true);
CREATE POLICY "cl_insert" ON cert_likes FOR INSERT WITH CHECK (auth.uid() = user_id);
CREATE POLICY "cl_delete" ON cert_likes FOR DELETE USING (auth.uid() = user_id);

-- cert_comments: 누구나 읽기, 로그인 사용자 작성
CREATE POLICY "cc_select" ON cert_comments FOR SELECT USING (true);
CREATE POLICY "cc_insert" ON cert_comments FOR INSERT WITH CHECK (auth.uid() = user_id);
CREATE POLICY "cc_delete" ON cert_comments FOR DELETE USING (auth.uid() = user_id);

-- posts: 누구나 읽기, 로그인 사용자 작성
CREATE POLICY "posts_select" ON posts FOR SELECT USING (true);
CREATE POLICY "posts_insert" ON posts FOR INSERT WITH CHECK (auth.uid() = author_id);

-- post_likes: 누구나 읽기, 본인만 좋아요
CREATE POLICY "pl_select" ON post_likes FOR SELECT USING (true);
CREATE POLICY "pl_insert" ON post_likes FOR INSERT WITH CHECK (auth.uid() = user_id);
CREATE POLICY "pl_delete" ON post_likes FOR DELETE USING (auth.uid() = user_id);

-- letters: 본인이 보낸/받은 것만
CREATE POLICY "letters_select" ON letters FOR SELECT USING (
  auth.uid() = from_user_id OR
  auth.uid() IN (SELECT created_by FROM routines WHERE id = routine_id)
);
CREATE POLICY "letters_insert" ON letters FOR INSERT WITH CHECK (auth.uid() = from_user_id);
CREATE POLICY "letters_update" ON letters FOR UPDATE USING (
  auth.uid() IN (SELECT created_by FROM routines WHERE id = routine_id)
);

-- nadaeum_log: 본인만
CREATE POLICY "nadaeum_select" ON nadaeum_log FOR SELECT USING (auth.uid() = user_id);
CREATE POLICY "nadaeum_insert" ON nadaeum_log FOR INSERT WITH CHECK (auth.uid() = user_id);

-- =====================================================
-- 신규 가입 시 profiles 자동 생성 트리거
-- =====================================================

CREATE OR REPLACE FUNCTION handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO profiles (id, name, role, real_name, birth_date, phone, region_sido, region_sigugun, school_status, kkutjjang_status)
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data->>'name', '익명'),
    COALESCE(NEW.raw_user_meta_data->>'role', 'youth'),
    NEW.raw_user_meta_data->>'real_name',
    NULLIF(NEW.raw_user_meta_data->>'birth_date','')::date,
    NEW.raw_user_meta_data->>'phone',
    NEW.raw_user_meta_data->>'region_sido',
    NEW.raw_user_meta_data->>'region_sigugun',
    NEW.raw_user_meta_data->>'school_status',
    CASE
      WHEN COALESCE(NEW.raw_user_meta_data->>'role','youth') <> 'kkutjjang' THEN 'none'
      WHEN NEW.email IN ('dev@youthvoice.or.kr','yv@youthvoice.or.kr') THEN 'approved'
      ELSE 'pending'
    END
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION handle_new_user();

-- =====================================================
-- 샘플 루틴 데이터 (선택 - 나중에 실제 데이터로 교체)
-- =====================================================
-- 주의: 실제 끗짱 계정 생성 후 created_by 를 채워서 실행하세요
-- INSERT INTO routines (title, emoji, description, tag, start_date, end_date, max_people, status)
-- VALUES ('아침 루틴 21일', '🌱', '매일 아침 기상 후 물 한 잔, 스트레칭 5분, 오늘 할 일 3가지 적기.', '생활', '2026-06-10', '2026-06-30', 10, 'active');

-- =====================================================
-- [마이그레이션 2026-07-08] 학교밖 인증 서류 (2단계)
-- 기존 프로젝트에 이미 profiles 등이 생성돼 있다면 아래만 실행하세요.
-- =====================================================

-- 1) profiles 컬럼 추가 (이미 있으면 무시)
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS verify_status text DEFAULT 'none' CHECK (verify_status IN ('none','pending','approved','rejected'));
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS verify_doc_url text;

-- 2) 관리자 판별 함수 (하드코딩된 관리자 이메일 — index.html의 ADMINS와 동일하게 유지)
CREATE OR REPLACE FUNCTION is_admin() RETURNS boolean AS $$
  SELECT auth.email() IN ('dev@youthvoice.or.kr', 'yv@youthvoice.or.kr');
$$ LANGUAGE sql STABLE;

-- 3) 본인이 verify_status를 임의로 'approved'로 바꾸지 못하게 가드
--    (본인은 서류 제출 시 'pending'으로만 바꿀 수 있고, 승인/거절은 관리자만 가능)
CREATE OR REPLACE FUNCTION guard_verify_status() RETURNS TRIGGER AS $$
BEGIN
  IF NEW.verify_status IS DISTINCT FROM OLD.verify_status THEN
    IF NOT is_admin() AND NEW.verify_status <> 'pending' THEN
      RAISE EXCEPTION '인증 상태는 관리자만 변경할 수 있어요';
    END IF;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trg_guard_verify_status ON profiles;
CREATE TRIGGER trg_guard_verify_status BEFORE UPDATE ON profiles
  FOR EACH ROW EXECUTE FUNCTION guard_verify_status();

-- 4) 관리자는 모든 프로필을 수정할 수 있도록 정책 추가 (승인/거절 처리용)
DROP POLICY IF EXISTS "profiles_admin_update" ON profiles;
CREATE POLICY "profiles_admin_update" ON profiles FOR UPDATE USING (is_admin());

-- 5) Storage 버킷 생성 (서류 이미지 저장, 비공개)
INSERT INTO storage.buckets (id, name, public)
VALUES ('verify-docs', 'verify-docs', false)
ON CONFLICT (id) DO NOTHING;

-- 6) Storage 정책: 본인 폴더(자신의 uid 폴더)에만 업로드, 본인 또는 관리자만 조회
DROP POLICY IF EXISTS "verify_docs_insert_own" ON storage.objects;
CREATE POLICY "verify_docs_insert_own" ON storage.objects FOR INSERT WITH CHECK (
  bucket_id = 'verify-docs' AND (storage.foldername(name))[1] = auth.uid()::text
);
DROP POLICY IF EXISTS "verify_docs_select_own_or_admin" ON storage.objects;
CREATE POLICY "verify_docs_select_own_or_admin" ON storage.objects FOR SELECT USING (
  bucket_id = 'verify-docs' AND ((storage.foldername(name))[1] = auth.uid()::text OR is_admin())
);
DROP POLICY IF EXISTS "verify_docs_delete_own" ON storage.objects;
CREATE POLICY "verify_docs_delete_own" ON storage.objects FOR DELETE USING (
  bucket_id = 'verify-docs' AND (storage.foldername(name))[1] = auth.uid()::text
);

-- =====================================================
-- [마이그레이션 2026-07-08b] 루틴 대표 이미지
-- =====================================================

-- 1) routines 컬럼 추가
ALTER TABLE routines ADD COLUMN IF NOT EXISTS cover_image_url text;

-- 2) Storage 버킷 생성 (루틴 대표 이미지, 공개 — 누구나 볼 수 있어야 함)
INSERT INTO storage.buckets (id, name, public)
VALUES ('routine-covers', 'routine-covers', true)
ON CONFLICT (id) DO NOTHING;

-- 3) Storage 정책: 로그인 사용자만 업로드, 누구나 조회(공개 버킷)
DROP POLICY IF EXISTS "routine_covers_insert_auth" ON storage.objects;
CREATE POLICY "routine_covers_insert_auth" ON storage.objects FOR INSERT WITH CHECK (
  bucket_id = 'routine-covers' AND auth.uid() IS NOT NULL
);
DROP POLICY IF EXISTS "routine_covers_select_all" ON storage.objects;
CREATE POLICY "routine_covers_select_all" ON storage.objects FOR SELECT USING (
  bucket_id = 'routine-covers'
);

-- =====================================================
-- [마이그레이션 2026-07-07c] 가입 시 기본정보 + 루틴 참여자격 + 신청 각오
-- 기존 프로젝트에 이미 profiles/routines/routine_participants가 있다면 아래만 실행하세요.
-- =====================================================

-- 1) profiles: 가입 시 받는 기본정보
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS real_name text;
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS birth_date date;
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS phone text;
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS region_sido text;
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS region_sigugun text;
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS school_status text CHECK (school_status IN ('out_of_school','enrolled','alternative'));
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS signup_reason text;

-- 2) routines: 참여 자격 (전체 / 학교밖청소년 전용)
ALTER TABLE routines ADD COLUMN IF NOT EXISTS eligibility text DEFAULT 'all' CHECK (eligibility IN ('all', 'out_of_school'));

-- 3) routine_participants: 신청 시 각오/소감
ALTER TABLE routine_participants ADD COLUMN IF NOT EXISTS application_note text;

-- 4) 신규 가입 트리거 갱신 (기본정보까지 함께 저장)
CREATE OR REPLACE FUNCTION handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO profiles (id, name, role, real_name, birth_date, phone, region_sido, region_sigugun, school_status, kkutjjang_status)
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data->>'name', '익명'),
    COALESCE(NEW.raw_user_meta_data->>'role', 'youth'),
    NEW.raw_user_meta_data->>'real_name',
    NULLIF(NEW.raw_user_meta_data->>'birth_date','')::date,
    NEW.raw_user_meta_data->>'phone',
    NEW.raw_user_meta_data->>'region_sido',
    NEW.raw_user_meta_data->>'region_sigugun',
    NEW.raw_user_meta_data->>'school_status',
    CASE
      WHEN COALESCE(NEW.raw_user_meta_data->>'role','youth') <> 'kkutjjang' THEN 'none'
      WHEN NEW.email IN ('dev@youthvoice.or.kr','yv@youthvoice.or.kr') THEN 'approved'
      ELSE 'pending'
    END
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- =====================================================
-- [마이그레이션 2026-07-07d] 학교 밖 여부 → 재학 상태 셀렉트로 변경
-- 위 2026-07-07c를 이미 실행한 프로젝트라면 아래만 실행하세요.
-- =====================================================
ALTER TABLE profiles DROP COLUMN IF EXISTS is_out_of_school;
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS school_status text CHECK (school_status IN ('out_of_school','enrolled','alternative'));

-- =====================================================
-- [마이그레이션 2026-07-09] OT/클로징 온라인 모임 (줌 연동)
-- 기존 프로젝트는 아래만 실행하세요.
-- =====================================================
ALTER TABLE routines ADD COLUMN IF NOT EXISTS kickoff_at timestamptz;
ALTER TABLE routines ADD COLUMN IF NOT EXISTS closing_at timestamptz;
ALTER TABLE routines ADD COLUMN IF NOT EXISTS meeting_link text;

-- =====================================================
-- [마이그레이션 2026-07-10] 끗짱 가입 승인제 + 루틴 담당 끗짱 지정
-- 기존 프로젝트는 아래만 실행하세요.
-- =====================================================

-- 1) 끗짱 가입 승인 상태 (관리자 승인 전엔 앱 진입 불가)
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS kkutjjang_status text DEFAULT 'none' CHECK (kkutjjang_status IN ('none','pending','approved','rejected'));

-- 1-1) 신규 가입 트리거 갱신 (kkutjjang_status까지 함께 저장)
CREATE OR REPLACE FUNCTION handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO profiles (id, name, role, real_name, birth_date, phone, region_sido, region_sigugun, school_status, kkutjjang_status)
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data->>'name', '익명'),
    COALESCE(NEW.raw_user_meta_data->>'role', 'youth'),
    NEW.raw_user_meta_data->>'real_name',
    NULLIF(NEW.raw_user_meta_data->>'birth_date','')::date,
    NEW.raw_user_meta_data->>'phone',
    NEW.raw_user_meta_data->>'region_sido',
    NEW.raw_user_meta_data->>'region_sigugun',
    NEW.raw_user_meta_data->>'school_status',
    CASE
      WHEN COALESCE(NEW.raw_user_meta_data->>'role','youth') <> 'kkutjjang' THEN 'none'
      WHEN NEW.email IN ('dev@youthvoice.or.kr','yv@youthvoice.or.kr') THEN 'approved'
      ELSE 'pending'
    END
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 2) 본인이 승인 상태를 임의로 바꾸지 못하게 가드 (관리자만 승인/반려 가능)
CREATE OR REPLACE FUNCTION guard_kkutjjang_status() RETURNS TRIGGER AS $$
BEGIN
  IF NEW.kkutjjang_status IS DISTINCT FROM OLD.kkutjjang_status THEN
    IF NOT is_admin() AND NEW.kkutjjang_status <> 'pending' THEN
      RAISE EXCEPTION '끗짱 승인 상태는 관리자만 변경할 수 있어요';
    END IF;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_guard_kkutjjang_status ON profiles;
CREATE TRIGGER trg_guard_kkutjjang_status BEFORE UPDATE ON profiles
  FOR EACH ROW EXECUTE FUNCTION guard_kkutjjang_status();

-- 3) 루틴 담당 끗짱(리더) 지정 — 관리자가 루틴 생성 시 선택
ALTER TABLE routines ADD COLUMN IF NOT EXISTS led_by uuid REFERENCES auth.users ON DELETE SET NULL;

-- 4) 루틴 생성은 관리자만 (당분간 — 추후 끗짱 자율 개설 허용 예정)
DROP POLICY IF EXISTS "routines_insert" ON routines;
CREATE POLICY "routines_insert" ON routines FOR INSERT WITH CHECK (is_admin());

-- 5) 담당 끗짱도 자신이 이끄는 루틴을 관리(수정)할 수 있도록
DROP POLICY IF EXISTS "routines_update" ON routines;
CREATE POLICY "routines_update" ON routines FOR UPDATE USING (
  auth.uid() = created_by OR auth.uid() = led_by OR is_admin()
);

-- 6) 참여 신청 승인/거절 — 담당 끗짱 + 관리자도 가능하도록 확장
DROP POLICY IF EXISTS "rp_update" ON routine_participants;
CREATE POLICY "rp_update" ON routine_participants FOR UPDATE USING (
  auth.uid() = user_id
  OR auth.uid() IN (SELECT created_by FROM routines WHERE id = routine_id)
  OR auth.uid() IN (SELECT led_by FROM routines WHERE id = routine_id)
  OR is_admin()
);

-- 7) 편지 조회/응답 — 담당 끗짱 + 관리자도 가능하도록 확장
DROP POLICY IF EXISTS "letters_select" ON letters;
CREATE POLICY "letters_select" ON letters FOR SELECT USING (
  auth.uid() = from_user_id
  OR auth.uid() IN (SELECT created_by FROM routines WHERE id = routine_id)
  OR auth.uid() IN (SELECT led_by FROM routines WHERE id = routine_id)
  OR is_admin()
);
DROP POLICY IF EXISTS "letters_update" ON letters;
CREATE POLICY "letters_update" ON letters FOR UPDATE USING (
  auth.uid() IN (SELECT created_by FROM routines WHERE id = routine_id)
  OR auth.uid() IN (SELECT led_by FROM routines WHERE id = routine_id)
  OR is_admin()
);

-- =====================================================
-- [마이그레이션 2026-07-11] 참여 계기(signup_reason) 필드 제거
-- =====================================================
ALTER TABLE profiles DROP COLUMN IF EXISTS signup_reason;

-- =====================================================
-- [마이그레이션 2026-07-11b] 인증 사진 저장
-- =====================================================

-- 1) certifications: 여러 장 지원 (기존 photo_url은 그대로 두고 배열 컬럼 추가)
ALTER TABLE certifications ADD COLUMN IF NOT EXISTS photo_urls text[] DEFAULT '{}';

-- 2) Storage 버킷 생성 (인증 사진, 공개 — 피드에서 누구나 볼 수 있어야 함)
INSERT INTO storage.buckets (id, name, public)
VALUES ('cert-photos', 'cert-photos', true)
ON CONFLICT (id) DO NOTHING;

-- 3) Storage 정책: 로그인 사용자만 업로드, 누구나 조회(공개 버킷)
DROP POLICY IF EXISTS "cert_photos_insert_auth" ON storage.objects;
CREATE POLICY "cert_photos_insert_auth" ON storage.objects FOR INSERT WITH CHECK (
  bucket_id = 'cert-photos' AND auth.uid() IS NOT NULL
);
DROP POLICY IF EXISTS "cert_photos_select_all" ON storage.objects;
CREATE POLICY "cert_photos_select_all" ON storage.objects FOR SELECT USING (
  bucket_id = 'cert-photos'
);

-- =====================================================
-- [마이그레이션 2026-07-11c] 관리자 끗짱 자동승인 + 서버측 검증
-- 클라이언트가 보낸 kkutjjang_status를 신뢰하지 않고, 이메일을 서버(DB)에서
-- 직접 확인해 관리자 이메일만 즉시 승인되도록 변경 (임의 승인 요청 악용 방지)
-- =====================================================
CREATE OR REPLACE FUNCTION handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO profiles (id, name, role, real_name, birth_date, phone, region_sido, region_sigugun, school_status, kkutjjang_status)
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data->>'name', '익명'),
    COALESCE(NEW.raw_user_meta_data->>'role', 'youth'),
    NEW.raw_user_meta_data->>'real_name',
    NULLIF(NEW.raw_user_meta_data->>'birth_date','')::date,
    NEW.raw_user_meta_data->>'phone',
    NEW.raw_user_meta_data->>'region_sido',
    NEW.raw_user_meta_data->>'region_sigugun',
    NEW.raw_user_meta_data->>'school_status',
    CASE
      WHEN COALESCE(NEW.raw_user_meta_data->>'role','youth') <> 'kkutjjang' THEN 'none'
      WHEN NEW.email IN ('dev@youthvoice.or.kr','yv@youthvoice.or.kr') THEN 'approved'
      ELSE 'pending'
    END
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- =====================================================
-- [마이그레이션 2026-07-09] 게시글/댓글 삭제 권한 (본인 또는 관리자)
-- =====================================================
DROP POLICY IF EXISTS "posts_delete" ON posts;
CREATE POLICY "posts_delete" ON posts FOR DELETE USING (auth.uid() = author_id OR is_admin());

DROP POLICY IF EXISTS "cc_delete" ON cert_comments;
CREATE POLICY "cc_delete" ON cert_comments FOR DELETE USING (auth.uid() = user_id OR is_admin());

-- =====================================================
-- [마이그레이션 2026-07-09b] 관리자 이메일 변경 (soon@ → dev@)
-- =====================================================
CREATE OR REPLACE FUNCTION is_admin() RETURNS boolean AS $$
  SELECT auth.email() IN ('dev@youthvoice.or.kr', 'yv@youthvoice.or.kr');
$$ LANGUAGE sql STABLE;

-- =====================================================
-- [마이그레이션 2026-07-09c] 인증은 승인된 참여자만 가능하도록 서버측 검증
-- (기존엔 로그인만 하면 신청 안 한 루틴도 인증 가능했음)
-- =====================================================
DROP POLICY IF EXISTS "cert_insert" ON certifications;
CREATE POLICY "cert_insert" ON certifications FOR INSERT WITH CHECK (
  auth.uid() = user_id AND (
    EXISTS (
      SELECT 1 FROM routine_participants rp
      WHERE rp.routine_id = certifications.routine_id
        AND rp.user_id = auth.uid()
        AND rp.status = 'approved'
    )
    OR EXISTS (
      SELECT 1 FROM routines r
      WHERE r.id = certifications.routine_id
        AND (r.created_by = auth.uid() OR r.led_by = auth.uid())
    )
    OR is_admin()
  )
);

-- =====================================================
-- [마이그레이션 2026-07-09d] 루틴 보관(archived) + 관리자 삭제 권한
-- =====================================================
ALTER TABLE routines ADD COLUMN IF NOT EXISTS archived boolean DEFAULT false;

DROP POLICY IF EXISTS "routines_delete" ON routines;
CREATE POLICY "routines_delete" ON routines FOR DELETE USING (is_admin());

-- =====================================================
-- [마이그레이션 2026-07-09e] Web Push 구독 저장
-- 사용자가 "알림 켜기"를 누르면 브라우저 푸시 구독 정보를 저장.
-- 발송은 Edge Function(send-push)이 service_role로 읽어서 처리.
-- endpoint는 기기·브라우저마다 고유하므로 UNIQUE — 같은 기기에서
-- 다시 켜면 upsert로 갱신됨 (upsert에 UPDATE 정책 필요)
-- =====================================================
CREATE TABLE push_subscriptions (
  id          bigint PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  user_id     uuid NOT NULL REFERENCES auth.users ON DELETE CASCADE,
  endpoint    text NOT NULL UNIQUE,
  p256dh      text NOT NULL,
  auth        text NOT NULL,
  created_at  timestamptz DEFAULT now()
);

ALTER TABLE push_subscriptions ENABLE ROW LEVEL SECURITY;
CREATE POLICY "ps_select" ON push_subscriptions FOR SELECT USING (auth.uid() = user_id);
CREATE POLICY "ps_insert" ON push_subscriptions FOR INSERT WITH CHECK (auth.uid() = user_id);
CREATE POLICY "ps_update" ON push_subscriptions FOR UPDATE USING (auth.uid() = user_id);
CREATE POLICY "ps_delete" ON push_subscriptions FOR DELETE USING (auth.uid() = user_id);

-- =====================================================
-- [마이그레이션 2026-07-10] Web Push 2단계 — 자동 알림 트리거
-- 참여 승인/거절, 인증 좋아요, 인증 댓글 발생 시 DB 트리거가
-- pg_net으로 send-push Edge Function을 호출해 푸시 발송.
--
-- ★ 사전 준비 (이 블록 실행 전에 1회):
--   대시보드 Settings → API 에서 service_role 키를 복사한 뒤 아래 실행
--   SELECT vault.create_secret('<여기에 service_role 키>', 'sr_key_for_push');
-- =====================================================
CREATE EXTENSION IF NOT EXISTS pg_net WITH SCHEMA extensions;

-- 공용 발송 헬퍼: Vault에서 키를 읽어 send-push 함수를 비동기 호출
CREATE OR REPLACE FUNCTION notify_push(target_user uuid, push_title text, push_body text)
RETURNS void AS $$
DECLARE
  sr_key text;
BEGIN
  SELECT decrypted_secret INTO sr_key FROM vault.decrypted_secrets WHERE name = 'sr_key_for_push';
  IF sr_key IS NULL THEN RETURN; END IF;  -- 키 미설정 시 알림만 조용히 스킵 (본 동작엔 영향 없음)
  PERFORM net.http_post(
    url := 'https://ynqvhsffoesjzefitafv.supabase.co/functions/v1/send-push',
    headers := jsonb_build_object('Content-Type', 'application/json', 'Authorization', 'Bearer ' || sr_key),
    body := jsonb_build_object('user_id', target_user, 'title', push_title, 'body', push_body, 'url', '/youthit-routine/')
  );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 1) 루틴 참여 승인/거절 → 신청자에게
CREATE OR REPLACE FUNCTION on_participant_status_change()
RETURNS TRIGGER AS $$
DECLARE
  r_title text;
BEGIN
  IF NEW.status IS NOT DISTINCT FROM OLD.status OR NEW.status NOT IN ('approved','rejected') THEN
    RETURN NEW;
  END IF;
  SELECT title INTO r_title FROM routines WHERE id = NEW.routine_id;
  IF NEW.status = 'approved' THEN
    PERFORM notify_push(NEW.user_id, '루틴 참여가 승인됐어요! 🎉', '"' || coalesce(r_title,'루틴') || '" 이제 함께 시작해요!');
  ELSE
    PERFORM notify_push(NEW.user_id, '루틴 참여 안내', '"' || coalesce(r_title,'루틴') || '" 참여가 이번엔 어려워요. 다른 루틴도 둘러봐요.');
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trg_participant_status_push ON routine_participants;
CREATE TRIGGER trg_participant_status_push
  AFTER UPDATE ON routine_participants
  FOR EACH ROW EXECUTE FUNCTION on_participant_status_change();

-- 2) 인증 좋아요 → 인증 작성자에게 (본인이 본인 글에 누른 건 제외)
CREATE OR REPLACE FUNCTION on_cert_like_push()
RETURNS TRIGGER AS $$
DECLARE
  cert_owner uuid;
  liker_name text;
BEGIN
  SELECT user_id INTO cert_owner FROM certifications WHERE id = NEW.cert_id;
  IF cert_owner IS NULL OR cert_owner = NEW.user_id THEN RETURN NEW; END IF;
  SELECT name INTO liker_name FROM profiles WHERE id = NEW.user_id;
  PERFORM notify_push(cert_owner, '❤️ 응원이 도착했어요', coalesce(liker_name,'누군가') || '님이 내 인증을 응원해요!');
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trg_cert_like_push ON cert_likes;
CREATE TRIGGER trg_cert_like_push
  AFTER INSERT ON cert_likes
  FOR EACH ROW EXECUTE FUNCTION on_cert_like_push();

-- 3) 인증 댓글 → 인증 작성자에게 (본인 댓글 제외, 내용은 40자까지만)
CREATE OR REPLACE FUNCTION on_cert_comment_push()
RETURNS TRIGGER AS $$
DECLARE
  cert_owner uuid;
  commenter_name text;
BEGIN
  SELECT user_id INTO cert_owner FROM certifications WHERE id = NEW.cert_id;
  IF cert_owner IS NULL OR cert_owner = NEW.user_id THEN RETURN NEW; END IF;
  SELECT name INTO commenter_name FROM profiles WHERE id = NEW.user_id;
  PERFORM notify_push(
    cert_owner,
    '💬 댓글이 달렸어요',
    coalesce(commenter_name,'누군가') || ': ' || left(coalesce(NEW.content,''), 40) || CASE WHEN length(coalesce(NEW.content,'')) > 40 THEN '…' ELSE '' END
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trg_cert_comment_push ON cert_comments;
CREATE TRIGGER trg_cert_comment_push
  AFTER INSERT ON cert_comments
  FOR EACH ROW EXECUTE FUNCTION on_cert_comment_push();

-- =====================================================
-- [마이그레이션 2026-07-10b] 알림 메시지 템플릿
-- admin.html "알림 보내기" 탭에서 자주 쓰는 제목/내용을 저장해두고
-- 드롭다운으로 불러 쓰는 용도. 관리자만 읽기/쓰기 가능.
-- =====================================================
CREATE TABLE notify_templates (
  id          bigint PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  title       text NOT NULL,
  body        text,
  created_at  timestamptz DEFAULT now()
);

ALTER TABLE notify_templates ENABLE ROW LEVEL SECURITY;
CREATE POLICY "nt_select" ON notify_templates FOR SELECT USING (is_admin());
CREATE POLICY "nt_insert" ON notify_templates FOR INSERT WITH CHECK (is_admin());
CREATE POLICY "nt_delete" ON notify_templates FOR DELETE USING (is_admin());

-- =====================================================
-- [마이그레이션 2026-07-11] Web Push 4단계 — 마일스톤 축하 + 인증 리마인드
-- ① 마일스톤: 인증 저장 시 해당 루틴 누적 인증이 5/10/15/20회면 축하 푸시 (트리거)
-- ② 리마인드: 사용자가 고른 시간(reminder_hour, KST)에 아직 오늘 인증 전이면
--    푸시 발송 — pg_cron이 매시 정각에 send_cert_reminders() 실행
-- =====================================================
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS reminder_hour int
  CHECK (reminder_hour >= 0 AND reminder_hour <= 23);

-- ① 마일스톤 축하 트리거
CREATE OR REPLACE FUNCTION on_cert_milestone()
RETURNS TRIGGER AS $$
DECLARE
  cnt int;
  r_title text;
BEGIN
  SELECT count(*) INTO cnt FROM certifications
   WHERE routine_id = NEW.routine_id AND user_id = NEW.user_id;
  IF cnt IN (5, 10, 15, 20) THEN
    SELECT title INTO r_title FROM routines WHERE id = NEW.routine_id;
    PERFORM notify_push(
      NEW.user_id,
      '🎉 ' || cnt || '번째 인증 달성!',
      '"' || coalesce(r_title, '루틴') || '" 꾸준함이 빛나고 있어요. 계속 가봐요!'
    );
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trg_cert_milestone_push ON certifications;
CREATE TRIGGER trg_cert_milestone_push
  AFTER INSERT ON certifications
  FOR EACH ROW EXECUTE FUNCTION on_cert_milestone();

-- ② 인증 리마인드 (pg_cron)
CREATE EXTENSION IF NOT EXISTS pg_cron;

CREATE OR REPLACE FUNCTION send_cert_reminders()
RETURNS void AS $$
DECLARE
  u record;
BEGIN
  FOR u IN
    SELECT p.id FROM profiles p
    WHERE p.reminder_hour = EXTRACT(hour FROM now() AT TIME ZONE 'Asia/Seoul')::int
      -- 진행 중 루틴에 승인 참여 중인 사람만
      AND EXISTS (
        SELECT 1 FROM routine_participants rp
        JOIN routines r ON r.id = rp.routine_id
        WHERE rp.user_id = p.id AND rp.status = 'approved'
          AND r.status = 'active' AND coalesce(r.archived, false) = false
      )
      -- 오늘(KST) 이미 인증했으면 제외
      AND NOT EXISTS (
        SELECT 1 FROM certifications c
        WHERE c.user_id = p.id
          AND (c.created_at AT TIME ZONE 'Asia/Seoul')::date = (now() AT TIME ZONE 'Asia/Seoul')::date
      )
  LOOP
    PERFORM notify_push(u.id, '🔔 오늘의 한끗, 잊지 않으셨죠?', '아직 오늘 인증 전이에요. 지금 한 끗 남겨봐요!');
  END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 매시 정각 실행 (이미 등록돼 있으면 교체)
SELECT cron.unschedule('hankkut-cert-reminder')
 WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'hankkut-cert-reminder');
SELECT cron.schedule('hankkut-cert-reminder', '0 * * * *', 'SELECT send_cert_reminders()');

-- =====================================================
-- [마이그레이션 2026-07-11b] 거절 사유 안내
-- 서류 반려/끗짱 가입 반려/루틴 참여 거절 시 사유를 저장해서
-- 신청자 본인에게 보여주기 위한 컬럼들
-- =====================================================
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS verify_reject_reason text;
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS kkutjjang_reject_reason text;
ALTER TABLE routine_participants ADD COLUMN IF NOT EXISTS reject_reason text;

-- =====================================================
-- [마이그레이션 2026-07-14] 가입 시 개인정보 수집·이용 동의 저장
-- 필수 동의(만 14세 이상 확인 + 개인정보 수집·이용 동의)는 체크해야만
-- 가입이 진행되므로 가입 시점 = 동의 시점으로 기록. 마케팅 동의는 선택.
-- =====================================================
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS privacy_agreed_at timestamptz;
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS marketing_agreed boolean NOT NULL DEFAULT false;

CREATE OR REPLACE FUNCTION handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO profiles (id, name, role, real_name, birth_date, phone, region_sido, region_sigugun, school_status, kkutjjang_status, privacy_agreed_at, marketing_agreed)
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data->>'name', '익명'),
    COALESCE(NEW.raw_user_meta_data->>'role', 'youth'),
    NEW.raw_user_meta_data->>'real_name',
    NULLIF(NEW.raw_user_meta_data->>'birth_date','')::date,
    NEW.raw_user_meta_data->>'phone',
    NEW.raw_user_meta_data->>'region_sido',
    NEW.raw_user_meta_data->>'region_sigugun',
    NEW.raw_user_meta_data->>'school_status',
    CASE
      WHEN COALESCE(NEW.raw_user_meta_data->>'role','youth') <> 'kkutjjang' THEN 'none'
      WHEN NEW.email IN ('dev@youthvoice.or.kr','yv@youthvoice.or.kr') THEN 'approved'
      ELSE 'pending'
    END,
    now(),
    COALESCE((NEW.raw_user_meta_data->>'marketing_agreed')::boolean, false)
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- =====================================================
-- [마이그레이션 2026-07-14b] 최소 인원 미달 폐강 (수동)
-- min_people은 선택 입력(NULL이면 폐강 기능 자체를 안 씀).
-- 자동 전환 아님 — 끗짱/관리자가 "폐강 처리" 버튼으로만 status를 cancelled로 전환.
-- =====================================================
ALTER TABLE routines ADD COLUMN IF NOT EXISTS min_people integer;

ALTER TABLE routines DROP CONSTRAINT IF EXISTS routines_status_check;
ALTER TABLE routines ADD CONSTRAINT routines_status_check CHECK (status IN ('recruit','active','done','cancelled'));

-- 폐강 시 이미 신청(대기/승인)한 청소년들에게 자동 알림
CREATE OR REPLACE FUNCTION on_routine_cancelled()
RETURNS TRIGGER AS $$
DECLARE p RECORD;
BEGIN
  IF NEW.status IS DISTINCT FROM OLD.status AND NEW.status = 'cancelled' THEN
    FOR p IN SELECT user_id FROM routine_participants WHERE routine_id = NEW.id AND status IN ('approved','pending') LOOP
      PERFORM notify_push(p.user_id, '루틴이 폐강됐어요', '"' || NEW.title || '" 루틴이 최소 인원 미달로 폐강됐어요.');
    END LOOP;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trg_routine_cancelled ON routines;
CREATE TRIGGER trg_routine_cancelled AFTER UPDATE ON routines
  FOR EACH ROW EXECUTE FUNCTION on_routine_cancelled();

-- =====================================================
-- [마이그레이션 2026-07-14c] 리워드 시스템 (나다움 포인트 + 상점) — DB
-- 인증 나다움은 화면 연출은 즉시, 실제 지급은 루틴 완주 기준(2/3) 달성 시
-- 그동안 쌓인 인증분을 한 번에, 이후 추가 인증은 즉시 지급.
-- 댓글(+1)/후기(+30)는 기존처럼 즉시 지급 유지(변경 없음).
-- =====================================================

CREATE TABLE rewards (
  id          bigint PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  title       text NOT NULL,
  description text,
  cost        int NOT NULL CHECK (cost > 0),
  stock       int NOT NULL DEFAULT 0,
  image_url   text,
  active      boolean NOT NULL DEFAULT true,
  created_at  timestamptz DEFAULT now()
);

CREATE TABLE reward_redemptions (
  id           bigint PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  user_id      uuid REFERENCES auth.users ON DELETE CASCADE,
  reward_id    bigint REFERENCES rewards(id) ON DELETE CASCADE,
  status       text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','fulfilled')),
  requested_at timestamptz DEFAULT now(),
  fulfilled_at timestamptz
);

ALTER TABLE rewards             ENABLE ROW LEVEL SECURITY;
ALTER TABLE reward_redemptions  ENABLE ROW LEVEL SECURITY;

CREATE POLICY "rewards_select" ON rewards FOR SELECT USING (true);
CREATE POLICY "rewards_admin_insert" ON rewards FOR INSERT WITH CHECK (is_admin());
CREATE POLICY "rewards_admin_update" ON rewards FOR UPDATE USING (is_admin());
CREATE POLICY "rewards_admin_delete" ON rewards FOR DELETE USING (is_admin());

CREATE POLICY "redemptions_select" ON reward_redemptions FOR SELECT USING (auth.uid() = user_id OR is_admin());
CREATE POLICY "redemptions_insert" ON reward_redemptions FOR INSERT WITH CHECK (auth.uid() = user_id);
CREATE POLICY "redemptions_admin_update" ON reward_redemptions FOR UPDATE USING (is_admin());

-- 루틴별 완주 지급 중복 방지
ALTER TABLE routine_participants ADD COLUMN IF NOT EXISTS nadaeum_paid boolean NOT NULL DEFAULT false;

-- 인증 저장 시: 완주 기준 최초 달성 순간 누적분 일괄 지급, 이후엔 인증마다 즉시 지급
CREATE OR REPLACE FUNCTION on_cert_nadaeum_payout()
RETURNS TRIGGER AS $$
DECLARE
  cnt int;
  r_start date;
  r_end date;
  day_count int;
  cert_goal int;
  paid boolean;
BEGIN
  SELECT count(*) INTO cnt FROM certifications WHERE routine_id = NEW.routine_id AND user_id = NEW.user_id;
  SELECT start_date, end_date INTO r_start, r_end FROM routines WHERE id = NEW.routine_id;
  day_count := GREATEST(1, COALESCE((r_end - r_start), 20) + 1);
  cert_goal := GREATEST(1, FLOOR(day_count * 2.0 / 3)::int);

  SELECT nadaeum_paid INTO paid FROM routine_participants WHERE routine_id = NEW.routine_id AND user_id = NEW.user_id;

  IF paid THEN
    UPDATE profiles SET nadaeum = nadaeum + 10 WHERE id = NEW.user_id;
    INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (NEW.user_id, 10, '루틴 인증 (완주 후 추가 인증)');
  ELSIF cnt >= cert_goal THEN
    UPDATE profiles SET nadaeum = nadaeum + (cnt * 10) WHERE id = NEW.user_id;
    INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (NEW.user_id, cnt * 10, '루틴 완주 기준 달성 (인증 ' || cnt || '회 적립분 일괄 지급)');
    UPDATE routine_participants SET nadaeum_paid = true WHERE routine_id = NEW.routine_id AND user_id = NEW.user_id;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trg_cert_nadaeum_payout ON certifications;
CREATE TRIGGER trg_cert_nadaeum_payout
  AFTER INSERT ON certifications
  FOR EACH ROW EXECUTE FUNCTION on_cert_nadaeum_payout();

-- 리워드 교환: 잔액·재고·활성여부 확인 후 원자적으로 차감 (조건 위반 시 신청 자체를 막음)
CREATE OR REPLACE FUNCTION guard_redemption()
RETURNS TRIGGER AS $$
DECLARE
  bal int;
  r_cost int;
  r_stock int;
  r_active boolean;
  r_title text;
BEGIN
  SELECT nadaeum INTO bal FROM profiles WHERE id = NEW.user_id;
  SELECT cost, stock, active, title INTO r_cost, r_stock, r_active, r_title FROM rewards WHERE id = NEW.reward_id;
  IF r_cost IS NULL THEN
    RAISE EXCEPTION '존재하지 않는 리워드예요';
  END IF;
  IF NOT r_active THEN
    RAISE EXCEPTION '지금은 교환할 수 없는 리워드예요';
  END IF;
  IF r_stock <= 0 THEN
    RAISE EXCEPTION '재고가 없어요';
  END IF;
  IF COALESCE(bal,0) < r_cost THEN
    RAISE EXCEPTION '나다움 포인트가 부족해요';
  END IF;
  UPDATE profiles SET nadaeum = nadaeum - r_cost WHERE id = NEW.user_id;
  UPDATE rewards SET stock = stock - 1 WHERE id = NEW.reward_id;
  INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (NEW.user_id, -r_cost, '리워드 교환: ' || r_title);
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trg_guard_redemption ON reward_redemptions;
CREATE TRIGGER trg_guard_redemption
  BEFORE INSERT ON reward_redemptions
  FOR EACH ROW EXECUTE FUNCTION guard_redemption();

-- 관리자가 다른 참가자에게 수동으로 포인트를 지급/기록할 수 있도록 허용
CREATE POLICY "nadaeum_admin_insert" ON nadaeum_log FOR INSERT WITH CHECK (is_admin());

-- =====================================================
-- [마이그레이션 2026-07-14d] 나다움 포인트 소멸기간 (적립 후 3개월)
-- nadaeum_log를 장부 삼아 선입선출로 계산: "3개월 지난 적립 총액 − 지금까지
-- 쓴 총액(교환·소멸 포함)"의 초과분을 매일 자정에 소멸 처리.
-- 소멸 내역도 음수 로그로 남아서 다음 실행 때 이중 소멸되지 않음(멱등).
-- 전제: 모든 적립이 nadaeum_log에 기록돼야 함 — 인증(트리거)·교환(트리거)·
-- 수동지급(admin)은 이미 기록 중, 댓글/후기는 index.html earnNadaeum에서 기록 추가함.
-- =====================================================

-- 소멸기간 도입 전에 쌓인 잔액은 로그가 없으므로 현재 시점 적립분으로 백필
-- (= 기존 보유분도 오늘부터 3개월 뒤 소멸 대상이 됨)
INSERT INTO nadaeum_log(user_id, amount, reason)
SELECT id, nadaeum, '기존 적립분 (소멸기간 도입 시점 백필)'
FROM profiles WHERE nadaeum > 0;

CREATE OR REPLACE FUNCTION expire_nadaeum()
RETURNS void AS $$
DECLARE
  u RECORD;
  e_old int;
  spent int;
  exp int;
BEGIN
  FOR u IN SELECT id, nadaeum FROM profiles WHERE nadaeum > 0 LOOP
    -- 3개월 지난 적립 총액
    SELECT COALESCE(SUM(amount),0) INTO e_old FROM nadaeum_log
     WHERE user_id = u.id AND amount > 0 AND created_at < now() - interval '3 months';
    -- 지금까지 쓴 총액 (교환 차감 + 과거 소멸분, 음수 로그의 절댓값 합)
    SELECT COALESCE(-SUM(amount),0) INTO spent FROM nadaeum_log
     WHERE user_id = u.id AND amount < 0;
    exp := LEAST(u.nadaeum, GREATEST(0, e_old - spent));
    IF exp > 0 THEN
      UPDATE profiles SET nadaeum = nadaeum - exp WHERE id = u.id;
      INSERT INTO nadaeum_log(user_id, amount, reason)
      VALUES (u.id, -exp, '포인트 소멸 (적립 후 3개월 경과)');
    END IF;
  END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 매일 00:10 실행 (이미 등록돼 있으면 교체)
SELECT cron.unschedule('hankkut-nadaeum-expiry')
 WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'hankkut-nadaeum-expiry');
SELECT cron.schedule('hankkut-nadaeum-expiry', '10 0 * * *', 'SELECT expire_nadaeum()');

-- =====================================================
-- [마이그레이션 2026-07-14e] 완주 지급 순간 푸시 알림
-- 완주 기준(2/3) 최초 달성으로 나다움이 일괄 지급되는 순간,
-- 루틴명과 지급 총액을 푸시로 알림. 완주 후 추가 인증(+10)은 알림 없음(피로 방지).
-- =====================================================
CREATE OR REPLACE FUNCTION on_cert_nadaeum_payout()
RETURNS TRIGGER AS $$
DECLARE
  cnt int;
  r_start date;
  r_end date;
  r_title text;
  day_count int;
  cert_goal int;
  paid boolean;
BEGIN
  SELECT count(*) INTO cnt FROM certifications WHERE routine_id = NEW.routine_id AND user_id = NEW.user_id;
  SELECT start_date, end_date, title INTO r_start, r_end, r_title FROM routines WHERE id = NEW.routine_id;
  day_count := GREATEST(1, COALESCE((r_end - r_start), 20) + 1);
  cert_goal := GREATEST(1, FLOOR(day_count * 2.0 / 3)::int);

  SELECT nadaeum_paid INTO paid FROM routine_participants WHERE routine_id = NEW.routine_id AND user_id = NEW.user_id;

  IF paid THEN
    UPDATE profiles SET nadaeum = nadaeum + 10 WHERE id = NEW.user_id;
    INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (NEW.user_id, 10, '루틴 인증 (완주 후 추가 인증)');
  ELSIF cnt >= cert_goal THEN
    UPDATE profiles SET nadaeum = nadaeum + (cnt * 10) WHERE id = NEW.user_id;
    INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (NEW.user_id, cnt * 10, '루틴 완주 기준 달성 (인증 ' || cnt || '회 적립분 일괄 지급)');
    UPDATE routine_participants SET nadaeum_paid = true WHERE routine_id = NEW.routine_id AND user_id = NEW.user_id;
    PERFORM notify_push(
      NEW.user_id,
      '🎉 완주 기준 달성!',
      '"' || coalesce(r_title, '루틴') || '"에서 나다움 ' || (cnt * 10) || 'N이 지급됐어요. 상점에서 리워드로 교환해보세요!'
    );
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- =====================================================
-- [마이그레이션 2026-07-14f] 탈퇴 익명 로그 + 운영진 알림
-- delete-account가 개인정보 포함 완전 삭제하는 방침은 유지하되,
-- "몇 명이 언제 탈퇴했는지"만 남기는 익명 로그(역할+시각, 이름/연락처 없음)와
-- 관리자 푸시 알림을 추가. insert는 Edge Function(service role)만 수행.
-- =====================================================
CREATE TABLE IF NOT EXISTS withdrawal_log (
  id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  role       text,
  withdrew_at timestamptz DEFAULT now()
);
ALTER TABLE withdrawal_log ENABLE ROW LEVEL SECURITY;
CREATE POLICY "wl_admin_select" ON withdrawal_log FOR SELECT USING (is_admin());
-- INSERT 정책 없음: service role(Edge Function)만 기록 가능

-- 관리자 전원에게 푸시 (탈퇴 등 운영 알림용)
CREATE OR REPLACE FUNCTION notify_admins(push_title text, push_body text)
RETURNS void AS $$
DECLARE a RECORD;
BEGIN
  FOR a IN SELECT id FROM auth.users WHERE email IN ('dev@youthvoice.or.kr','yv@youthvoice.or.kr') LOOP
    PERFORM notify_push(a.id, push_title, push_body);
  END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- =====================================================
-- [마이그레이션 2026-07-15] 카카오 로그인 대응 — 소셜 가입 시 동의 시점 보정
-- 이메일 가입은 폼에서 동의 체크 후 가입하므로 가입 시각 = 동의 시각이지만,
-- 카카오 OAuth 가입은 동의 전에 계정이 먼저 생기므로 privacy_agreed_at을
-- NULL로 뒀다가 추가 정보 입력 화면(동의 체크 포함)에서 클라이언트가 채움.
-- birth_date 메타 존재 여부로 이메일 가입(폼 경유)인지 구분.
-- =====================================================
CREATE OR REPLACE FUNCTION handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO profiles (id, name, role, real_name, birth_date, phone, region_sido, region_sigugun, school_status, kkutjjang_status, privacy_agreed_at, marketing_agreed)
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data->>'name', NEW.raw_user_meta_data->>'full_name', '익명'),
    COALESCE(NEW.raw_user_meta_data->>'role', 'youth'),
    NEW.raw_user_meta_data->>'real_name',
    NULLIF(NEW.raw_user_meta_data->>'birth_date','')::date,
    NEW.raw_user_meta_data->>'phone',
    NEW.raw_user_meta_data->>'region_sido',
    NEW.raw_user_meta_data->>'region_sigugun',
    NEW.raw_user_meta_data->>'school_status',
    CASE
      WHEN COALESCE(NEW.raw_user_meta_data->>'role','youth') <> 'kkutjjang' THEN 'none'
      WHEN NEW.email IN ('dev@youthvoice.or.kr','yv@youthvoice.or.kr') THEN 'approved'
      ELSE 'pending'
    END,
    CASE WHEN NULLIF(NEW.raw_user_meta_data->>'birth_date','') IS NOT NULL THEN now() ELSE NULL END,
    COALESCE((NEW.raw_user_meta_data->>'marketing_agreed')::boolean, false)
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- =====================================================
-- [마이그레이션 2026-07-17] 홈 화면 배너 (루틴 홍보/공지/외부 링크)
-- 관리자가 등록·활성화/비활성화·삭제. 홈 화면엔 active=true인 것 중
-- sort_order가 가장 작은(우선순위 높은) 배너 1개만 노출.
-- =====================================================
CREATE TABLE IF NOT EXISTS banners (
  id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  title       text NOT NULL,
  body        text,
  image_url   text,
  link_url    text,
  active      boolean NOT NULL DEFAULT true,
  sort_order  integer NOT NULL DEFAULT 0,
  created_by  uuid REFERENCES auth.users(id),
  created_at  timestamptz DEFAULT now()
);
ALTER TABLE banners ENABLE ROW LEVEL SECURITY;
CREATE POLICY "banners_select" ON banners FOR SELECT USING (active = true OR is_admin());
CREATE POLICY "banners_admin_insert" ON banners FOR INSERT WITH CHECK (is_admin());
CREATE POLICY "banners_admin_update" ON banners FOR UPDATE USING (is_admin());
CREATE POLICY "banners_admin_delete" ON banners FOR DELETE USING (is_admin());

-- =====================================================
-- [마이그레이션 2026-07-17b] 배너 이미지 업로드 버킷
-- =====================================================
INSERT INTO storage.buckets (id, name, public)
VALUES ('banner-images', 'banner-images', true)
ON CONFLICT (id) DO NOTHING;

DROP POLICY IF EXISTS "banner_images_insert_admin" ON storage.objects;
CREATE POLICY "banner_images_insert_admin" ON storage.objects FOR INSERT WITH CHECK (
  bucket_id = 'banner-images' AND is_admin()
);
DROP POLICY IF EXISTS "banner_images_select_all" ON storage.objects;
CREATE POLICY "banner_images_select_all" ON storage.objects FOR SELECT USING (
  bucket_id = 'banner-images'
);
DROP POLICY IF EXISTS "banner_images_delete_admin" ON storage.objects;
CREATE POLICY "banner_images_delete_admin" ON storage.objects FOR DELETE USING (
  bucket_id = 'banner-images' AND is_admin()
);

-- =====================================================
-- [마이그레이션 2026-07-21] 서류 승인·끗짱 가입 승인 알림
-- 루틴 참여 승인은 이미 알림이 가고 있음(on_participant_status_change).
-- 학교밖청소년 서류 승인, 끗짱 가입 승인은 알림이 없어서 추가.
-- guard 트리거(BEFORE UPDATE)와는 분리된 별도 AFTER UPDATE 트리거.
-- =====================================================
CREATE OR REPLACE FUNCTION on_verify_status_notify()
RETURNS TRIGGER AS $$
BEGIN
  IF NEW.verify_status IS DISTINCT FROM OLD.verify_status AND NEW.verify_status = 'approved' THEN
    PERFORM notify_push(NEW.id, '학교밖청소년 인증 완료! ✅', '서류 심사가 승인됐어요. 학교밖청소년 전용 루틴에도 참여할 수 있어요.');
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_verify_status_notify ON profiles;
CREATE TRIGGER trg_verify_status_notify AFTER UPDATE ON profiles
  FOR EACH ROW EXECUTE FUNCTION on_verify_status_notify();

CREATE OR REPLACE FUNCTION on_kkutjjang_status_notify()
RETURNS TRIGGER AS $$
BEGIN
  IF NEW.kkutjjang_status IS DISTINCT FROM OLD.kkutjjang_status AND NEW.kkutjjang_status = 'approved' THEN
    PERFORM notify_push(NEW.id, '끗짱 가입이 승인됐어요! 🎉', '이제 루틴을 배정받아 활동할 수 있어요.');
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_kkutjjang_status_notify ON profiles;
CREATE TRIGGER trg_kkutjjang_status_notify AFTER UPDATE ON profiles
  FOR EACH ROW EXECUTE FUNCTION on_kkutjjang_status_notify();

-- =====================================================
-- [마이그레이션 2026-07-22] 커뮤니티 게시글 댓글
-- cert_comments와 동일한 패턴 (댓글 좋아요는 없음, 삭제는 본인/관리자만).
-- 게시글 작성자에게 댓글 알림도 cert_comment_push와 동일하게 추가.
-- =====================================================
CREATE TABLE IF NOT EXISTS post_comments (
  id          bigint PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  post_id     bigint REFERENCES posts(id) ON DELETE CASCADE,
  user_id     uuid   REFERENCES auth.users ON DELETE CASCADE,
  content     text   NOT NULL,
  created_at  timestamptz DEFAULT now()
);
ALTER TABLE post_comments ENABLE ROW LEVEL SECURITY;
CREATE POLICY "pc_select" ON post_comments FOR SELECT USING (true);
CREATE POLICY "pc_insert" ON post_comments FOR INSERT WITH CHECK (auth.uid() = user_id);
CREATE POLICY "pc_delete" ON post_comments FOR DELETE USING (auth.uid() = user_id OR is_admin());

CREATE OR REPLACE FUNCTION on_post_comment_push()
RETURNS TRIGGER AS $$
DECLARE
  post_owner uuid;
  commenter_name text;
BEGIN
  SELECT author_id INTO post_owner FROM posts WHERE id = NEW.post_id;
  IF post_owner IS NULL OR post_owner = NEW.user_id THEN RETURN NEW; END IF;
  SELECT name INTO commenter_name FROM profiles WHERE id = NEW.user_id;
  PERFORM notify_push(
    post_owner,
    '💬 내 글에 댓글이 달렸어요',
    coalesce(commenter_name,'누군가') || ': ' || left(coalesce(NEW.content,''), 40) || CASE WHEN length(coalesce(NEW.content,'')) > 40 THEN '…' ELSE '' END
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trg_post_comment_push ON post_comments;
CREATE TRIGGER trg_post_comment_push
  AFTER INSERT ON post_comments
  FOR EACH ROW EXECUTE FUNCTION on_post_comment_push();

-- =====================================================
-- [마이그레이션 2026-07-22b] 끗짱 "콕 찌르기" (미인증 청소년 응원)
-- 담당 끗짱이 자기 루틴의 미인증 참여자에게 응원 푸시를 보냄.
-- (routine_id, to_user, poke_date) unique로 하루 한 명당 한 번만 허용
-- — 클라이언트는 unique_violation(23505)을 잡아서 안내 메시지만 보여줌.
-- =====================================================
CREATE TABLE IF NOT EXISTS pokes (
  id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  routine_id  bigint REFERENCES routines(id) ON DELETE CASCADE,
  from_user   uuid   REFERENCES auth.users ON DELETE CASCADE,
  to_user     uuid   REFERENCES auth.users ON DELETE CASCADE,
  poke_date   date   NOT NULL DEFAULT current_date,
  created_at  timestamptz DEFAULT now(),
  UNIQUE (routine_id, to_user, poke_date)
);
ALTER TABLE pokes ENABLE ROW LEVEL SECURITY;
CREATE POLICY "pokes_select" ON pokes FOR SELECT USING (
  auth.uid() = from_user OR auth.uid() = to_user OR is_admin()
);
CREATE POLICY "pokes_insert" ON pokes FOR INSERT WITH CHECK (
  auth.uid() = from_user AND
  EXISTS (SELECT 1 FROM routines r WHERE r.id = routine_id AND (r.led_by = auth.uid() OR is_admin()))
);

CREATE OR REPLACE FUNCTION on_poke_push()
RETURNS TRIGGER AS $$
DECLARE
  poker_name text;
  r_title text;
BEGIN
  SELECT name INTO poker_name FROM profiles WHERE id = NEW.from_user;
  SELECT title INTO r_title FROM routines WHERE id = NEW.routine_id;
  PERFORM notify_push(
    NEW.to_user,
    '👋 콕! 응원이 왔어요',
    coalesce(poker_name,'끗짱') || '님이 "' || coalesce(r_title,'루틴') || '"에서 응원을 보냈어요. 오늘 한 끗 남겨볼까요?'
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trg_poke_push ON pokes;
CREATE TRIGGER trg_poke_push
  AFTER INSERT ON pokes
  FOR EACH ROW EXECUTE FUNCTION on_poke_push();

-- =====================================================
-- [마이그레이션 2026-07-22c] 인앱 알림 내역함
-- 홈 화면 알림벨이 "알림 설정"만 열던 문제 — 실제 알림 목록이 없어서였음.
-- notify_push()를 거치는 모든 알림(승인/거절/좋아요/댓글/폐강/완주지급/
-- 콕찌르기/탈퇴 등)이 자동으로 여기 쌓이도록 notify_push() 자체에서 기록.
-- 기존 호출부(트리거 10여 곳)는 하나도 안 건드림.
-- =====================================================
CREATE TABLE IF NOT EXISTS notifications (
  id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id     uuid   REFERENCES auth.users ON DELETE CASCADE,
  title       text,
  body        text,
  read        boolean NOT NULL DEFAULT false,
  created_at  timestamptz DEFAULT now()
);
ALTER TABLE notifications ENABLE ROW LEVEL SECURITY;
CREATE POLICY "notif_select_own" ON notifications FOR SELECT USING (auth.uid() = user_id);
CREATE POLICY "notif_update_own" ON notifications FOR UPDATE USING (auth.uid() = user_id);

CREATE OR REPLACE FUNCTION notify_push(target_user uuid, push_title text, push_body text)
RETURNS void AS $$
DECLARE
  sr_key text;
BEGIN
  INSERT INTO notifications(user_id, title, body) VALUES (target_user, push_title, push_body);
  SELECT decrypted_secret INTO sr_key FROM vault.decrypted_secrets WHERE name = 'sr_key_for_push';
  IF sr_key IS NULL THEN RETURN; END IF;  -- 키 미설정 시 푸시만 조용히 스킵 (인앱 내역은 이미 기록됨)
  PERFORM net.http_post(
    url := 'https://ynqvhsffoesjzefitafv.supabase.co/functions/v1/send-push',
    headers := jsonb_build_object('Content-Type', 'application/json', 'Authorization', 'Bearer ' || sr_key),
    body := jsonb_build_object('user_id', target_user, 'title', push_title, 'body', push_body, 'url', '/youthit-routine/')
  );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 루틴 참여 승인 시 알림이 안 온다는 QA 리포트 확인 — 코드 리뷰 결과 트리거 자체엔
-- 결함을 못 찾았음(로직 정확). 혹시 운영 DB에 트리거가 누락/드리프트됐을 가능성에
-- 대비해 동일 정의로 안전하게 재실행(멱등, DROP 후 재생성이라 부작용 없음).
CREATE OR REPLACE FUNCTION on_participant_status_change()
RETURNS TRIGGER AS $$
DECLARE r_title text;
BEGIN
  IF NEW.status IS NOT DISTINCT FROM OLD.status OR NEW.status NOT IN ('approved','rejected') THEN
    RETURN NEW;
  END IF;
  SELECT title INTO r_title FROM routines WHERE id = NEW.routine_id;
  IF NEW.status = 'approved' THEN
    PERFORM notify_push(NEW.user_id, '루틴 참여가 승인됐어요! 🎉', '"' || coalesce(r_title,'루틴') || '" 이제 함께 시작해요!');
  ELSE
    PERFORM notify_push(NEW.user_id, '루틴 참여 안내', '"' || coalesce(r_title,'루틴') || '" 참여가 이번엔 어려워요. 다른 루틴도 둘러봐요.');
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_participant_status_push ON routine_participants;
CREATE TRIGGER trg_participant_status_push
  AFTER UPDATE ON routine_participants
  FOR EACH ROW EXECUTE FUNCTION on_participant_status_change();

-- =====================================================
-- [마이그레이션 2026-07-22d] nadaeum/role 직접 변조 보안 구멍 수정
-- 코드 리뷰로 발견: profiles_update RLS 정책이 auth.uid()=id만 체크해서
-- 로그인 사용자가 REST API로 자기 nadaeum(포인트)이나 role을 직접 아무 값으로나
-- 바꿀 수 있었음(verify_status/kkutjjang_status는 이미 가드 트리거로 보호됨).
-- 특히 댓글/후기 나다움은 클라이언트가 profiles.nadaeum을 직접 update()하는
-- 구조였어서, 실제 댓글/후기 없이도 포인트를 무한정 올릴 수 있는 취약점이었음.
--
-- 수정 방향: 인증(cert) 지급과 동일하게 댓글/후기 나다움도 서버 트리거가
-- 실제 insert(cert_comments/post_comments/posts) 건수를 기준으로 지급하도록
-- 옮기고, profiles.nadaeum/role은 "신뢰된 서버 경로"에서만 바뀌도록 가드.
-- =====================================================

-- 1) 트랜잭션 로컬 플래그로 "신뢰된 나다움 변경"임을 표시하는 헬퍼
--    (기존 지급/차감 함수들이 이 함수를 호출한 뒤에만 profiles.nadaeum을 바꾸도록)
CREATE OR REPLACE FUNCTION _mark_nadaeum_trusted() RETURNS void AS $$
  SELECT set_config('app.nadaeum_trusted', 'true', true);
$$ LANGUAGE sql;

-- 2) 본인이 nadaeum/role을 직접 바꾸지 못하게 가드
--    - nadaeum: 관리자이거나, 신뢰된 서버 함수(트리거)를 거친 변경만 허용
--    - role: 관리자이거나, 최초 가입 완료 이전(실명/생년월일/휴대폰이 아직 비어있는
--            소셜 로그인 추가정보 입력 단계, doCompleteProfile())에서 한 번만 허용
CREATE OR REPLACE FUNCTION guard_nadaeum_role() RETURNS TRIGGER AS $$
BEGIN
  IF NEW.nadaeum IS DISTINCT FROM OLD.nadaeum THEN
    IF NOT is_admin() AND current_setting('app.nadaeum_trusted', true) IS DISTINCT FROM 'true' THEN
      RAISE EXCEPTION '나다움 포인트는 실제 활동을 통해서만 적립/차감돼요';
    END IF;
  END IF;
  IF NEW.role IS DISTINCT FROM OLD.role THEN
    IF NOT is_admin() AND NOT (OLD.real_name IS NULL AND OLD.birth_date IS NULL AND OLD.phone IS NULL) THEN
      RAISE EXCEPTION '역할은 최초 가입 완료 시점 이후에는 변경할 수 없어요';
    END IF;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_guard_nadaeum_role ON profiles;
CREATE TRIGGER trg_guard_nadaeum_role BEFORE UPDATE ON profiles
  FOR EACH ROW EXECUTE FUNCTION guard_nadaeum_role();

-- 3) 기존 지급/차감 함수들이 신뢰 플래그를 세우도록 재정의 (로직 자체는 동일)
CREATE OR REPLACE FUNCTION on_cert_nadaeum_payout()
RETURNS TRIGGER AS $$
DECLARE
  cnt int;
  r_start date;
  r_end date;
  r_title text;
  day_count int;
  cert_goal int;
  paid boolean;
BEGIN
  SELECT count(*) INTO cnt FROM certifications WHERE routine_id = NEW.routine_id AND user_id = NEW.user_id;
  SELECT start_date, end_date, title INTO r_start, r_end, r_title FROM routines WHERE id = NEW.routine_id;
  day_count := GREATEST(1, COALESCE((r_end - r_start), 20) + 1);
  cert_goal := GREATEST(1, FLOOR(day_count * 2.0 / 3)::int);

  SELECT nadaeum_paid INTO paid FROM routine_participants WHERE routine_id = NEW.routine_id AND user_id = NEW.user_id;

  IF paid THEN
    PERFORM _mark_nadaeum_trusted();
    UPDATE profiles SET nadaeum = nadaeum + 10 WHERE id = NEW.user_id;
    INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (NEW.user_id, 10, '루틴 인증 (완주 후 추가 인증)');
  ELSIF cnt >= cert_goal THEN
    PERFORM _mark_nadaeum_trusted();
    UPDATE profiles SET nadaeum = nadaeum + (cnt * 10) WHERE id = NEW.user_id;
    INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (NEW.user_id, cnt * 10, '루틴 완주 기준 달성 (인증 ' || cnt || '회 적립분 일괄 지급)');
    UPDATE routine_participants SET nadaeum_paid = true WHERE routine_id = NEW.routine_id AND user_id = NEW.user_id;
    PERFORM notify_push(
      NEW.user_id,
      '🎉 완주 기준 달성!',
      '"' || coalesce(r_title, '루틴') || '"에서 나다움 ' || (cnt * 10) || 'N이 지급됐어요. 상점에서 리워드로 교환해보세요!'
    );
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE OR REPLACE FUNCTION guard_redemption()
RETURNS TRIGGER AS $$
DECLARE
  bal int;
  r_cost int;
  r_stock int;
  r_active boolean;
  r_title text;
BEGIN
  SELECT nadaeum INTO bal FROM profiles WHERE id = NEW.user_id;
  SELECT cost, stock, active, title INTO r_cost, r_stock, r_active, r_title FROM rewards WHERE id = NEW.reward_id;
  IF r_cost IS NULL THEN
    RAISE EXCEPTION '존재하지 않는 리워드예요';
  END IF;
  IF NOT r_active THEN
    RAISE EXCEPTION '지금은 교환할 수 없는 리워드예요';
  END IF;
  IF r_stock <= 0 THEN
    RAISE EXCEPTION '재고가 없어요';
  END IF;
  IF COALESCE(bal,0) < r_cost THEN
    RAISE EXCEPTION '나다움 포인트가 부족해요';
  END IF;
  PERFORM _mark_nadaeum_trusted();
  UPDATE profiles SET nadaeum = nadaeum - r_cost WHERE id = NEW.user_id;
  UPDATE rewards SET stock = stock - 1 WHERE id = NEW.reward_id;
  INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (NEW.user_id, -r_cost, '리워드 교환: ' || r_title);
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE OR REPLACE FUNCTION expire_nadaeum()
RETURNS void AS $$
DECLARE
  u RECORD;
  e_old int;
  spent int;
  exp int;
BEGIN
  FOR u IN SELECT id, nadaeum FROM profiles WHERE nadaeum > 0 LOOP
    SELECT COALESCE(SUM(amount),0) INTO e_old FROM nadaeum_log
     WHERE user_id = u.id AND amount > 0 AND created_at < now() - interval '3 months';
    SELECT COALESCE(-SUM(amount),0) INTO spent FROM nadaeum_log
     WHERE user_id = u.id AND amount < 0;
    exp := LEAST(u.nadaeum, GREATEST(0, e_old - spent));
    IF exp > 0 THEN
      PERFORM _mark_nadaeum_trusted();
      UPDATE profiles SET nadaeum = nadaeum - exp WHERE id = u.id;
      INSERT INTO nadaeum_log(user_id, amount, reason)
      VALUES (u.id, -exp, '포인트 소멸 (적립 후 3개월 경과)');
    END IF;
  END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 4) 댓글 나다움(+1, 하루 최대 5)을 실제 댓글 insert 기준으로 서버가 지급
--    (cert_comments·post_comments 공용 — 오늘 지급된 로그 건수로 상한 체크)
CREATE OR REPLACE FUNCTION award_comment_nadaeum() RETURNS TRIGGER AS $$
DECLARE today_count int;
BEGIN
  SELECT count(*) INTO today_count FROM nadaeum_log
   WHERE user_id = NEW.user_id AND reason = '댓글 작성' AND created_at >= date_trunc('day', now());
  IF today_count < 5 THEN
    PERFORM _mark_nadaeum_trusted();
    UPDATE profiles SET nadaeum = nadaeum + 1 WHERE id = NEW.user_id;
    INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (NEW.user_id, 1, '댓글 작성');
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_cert_comment_nadaeum ON cert_comments;
CREATE TRIGGER trg_cert_comment_nadaeum AFTER INSERT ON cert_comments
  FOR EACH ROW EXECUTE FUNCTION award_comment_nadaeum();
DROP TRIGGER IF EXISTS trg_post_comment_nadaeum ON post_comments;
CREATE TRIGGER trg_post_comment_nadaeum AFTER INSERT ON post_comments
  FOR EACH ROW EXECUTE FUNCTION award_comment_nadaeum();

-- 5) 후기 나다움(+30, 루틴당 1회)을 실제 게시글(posts, type='review') insert 기준으로 지급
--    ("이미 이 루틴을 리뷰한 적 있는지"를 클라이언트 로컬스토리지가 아니라 DB로 판단)
CREATE OR REPLACE FUNCTION award_review_nadaeum() RETURNS TRIGGER AS $$
DECLARE prior_count int;
BEGIN
  IF NEW.type <> 'review' OR NEW.routine_id IS NULL THEN RETURN NEW; END IF;
  SELECT count(*) INTO prior_count FROM posts
   WHERE type = 'review' AND routine_id = NEW.routine_id AND author_id = NEW.author_id AND id <> NEW.id;
  IF prior_count = 0 THEN
    PERFORM _mark_nadaeum_trusted();
    UPDATE profiles SET nadaeum = nadaeum + 30 WHERE id = NEW.author_id;
    INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (NEW.author_id, 30, '후기 작성');
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_award_review_nadaeum ON posts;
CREATE TRIGGER trg_award_review_nadaeum AFTER INSERT ON posts
  FOR EACH ROW EXECUTE FUNCTION award_review_nadaeum();

-- =====================================================
-- [마이그레이션 2026-07-22e] 배지/업적 컬렉션 (MVP 6종)
-- 첫 인증·첫 완주·루틴 3개 완주·연속 7일·연속 30일·인증 50회.
-- 나다움과 마찬가지로 클라이언트가 스스로 지급 조건을 판단하면 위조 가능하므로,
-- 실제 certifications/routine_participants 변화를 트리거가 감지해 서버에서만 지급.
-- =====================================================

CREATE TABLE IF NOT EXISTS user_badges (
  id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  user_id     uuid REFERENCES auth.users ON DELETE CASCADE,
  badge_key   text NOT NULL,
  earned_at   timestamptz DEFAULT now(),
  UNIQUE(user_id, badge_key)
);
ALTER TABLE user_badges ENABLE ROW LEVEL SECURITY;
CREATE POLICY "user_badges_select_own" ON user_badges FOR SELECT USING (auth.uid() = user_id);
-- INSERT 정책 없음: 트리거(SECURITY DEFINER)만 기록 가능

-- 배지 지급 + 최초 지급 시에만 축하 푸시 (ON CONFLICT DO NOTHING이라 중복 지급 안 됨)
CREATE OR REPLACE FUNCTION award_badge(p_user uuid, p_key text, p_title text) RETURNS void AS $$
BEGIN
  INSERT INTO user_badges(user_id, badge_key) VALUES (p_user, p_key)
  ON CONFLICT (user_id, badge_key) DO NOTHING;
  IF FOUND THEN
    PERFORM notify_push(p_user, '🏅 새 배지 획득!', p_title || ' 배지를 획득했어요! MY탭에서 확인해보세요.');
  END IF;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 오늘을 포함해 연속으로 인증한 일수 (gaps-and-islands: 날짜 그룹핑)
CREATE OR REPLACE FUNCTION _current_cert_streak(p_user uuid) RETURNS int AS $$
DECLARE result int;
BEGIN
  WITH days AS (
    SELECT DISTINCT DATE(created_at) AS d FROM certifications WHERE user_id = p_user
  ), ranked AS (
    SELECT d, d - (ROW_NUMBER() OVER (ORDER BY d))::int AS grp FROM days
  )
  SELECT count(*) INTO result FROM ranked
  WHERE grp = (SELECT grp FROM ranked WHERE d = CURRENT_DATE LIMIT 1);
  RETURN COALESCE(result, 0);
END;
$$ LANGUAGE plpgsql STABLE;

-- 인증 저장 시: 첫 인증 / 누적 50회 / 연속 7일·30일 배지 체크
CREATE OR REPLACE FUNCTION award_cert_badges() RETURNS TRIGGER AS $$
DECLARE total_certs int; streak int;
BEGIN
  SELECT count(*) INTO total_certs FROM certifications WHERE user_id = NEW.user_id;
  IF total_certs = 1 THEN PERFORM award_badge(NEW.user_id, 'first_cert', '📸 첫 인증'); END IF;
  IF total_certs = 50 THEN PERFORM award_badge(NEW.user_id, 'cert_50', '💯 인증 50회'); END IF;
  streak := _current_cert_streak(NEW.user_id);
  IF streak = 7 THEN PERFORM award_badge(NEW.user_id, 'streak_7', '🔥 연속 인증 7일'); END IF;
  IF streak = 30 THEN PERFORM award_badge(NEW.user_id, 'streak_30', '🔥 연속 인증 30일'); END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_award_cert_badges ON certifications;
CREATE TRIGGER trg_award_cert_badges AFTER INSERT ON certifications
  FOR EACH ROW EXECUTE FUNCTION award_cert_badges();

-- 완주(나다움 일괄지급 대상이 되는 순간 = 2/3 기준 최초 달성) 시: 첫 완주 / 3개 완주 배지 체크
-- on_cert_nadaeum_payout()이 이 순간 routine_participants.nadaeum_paid를 false→true로 바꾸므로 그 전환을 감지
CREATE OR REPLACE FUNCTION award_completion_badges() RETURNS TRIGGER AS $$
DECLARE done_count int;
BEGIN
  SELECT count(*) INTO done_count FROM routine_participants WHERE user_id = NEW.user_id AND nadaeum_paid = true;
  IF done_count = 1 THEN PERFORM award_badge(NEW.user_id, 'first_complete', '🌱 첫 완주'); END IF;
  IF done_count = 3 THEN PERFORM award_badge(NEW.user_id, 'complete_3', '🏆 루틴 3개 완주'); END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_award_completion_badges ON routine_participants;
CREATE TRIGGER trg_award_completion_badges AFTER UPDATE ON routine_participants
  FOR EACH ROW WHEN (NEW.nadaeum_paid IS DISTINCT FROM OLD.nadaeum_paid AND NEW.nadaeum_paid = true)
  EXECUTE FUNCTION award_completion_badges();

-- =====================================================
-- [마이그레이션 2026-07-22f] 루틴 참여 신청 자격을 서버에서도 검증
-- 지금까지는 "끗짱은 신청 UI 자체가 없음"·"학교밖 전용은 verify_status 승인 전엔
-- 신청 버튼이 막힘" 둘 다 클라이언트 쪽 방어뿐이었음(rp_insert RLS는
-- auth.uid()=user_id만 체크). REST API로 직접 routine_participants insert를
-- 호출하면 끗짱 계정도, 미승인 재학 청소년도 신청이 그대로 들어갈 수 있었던 구멍.
-- =====================================================
CREATE OR REPLACE FUNCTION guard_participant_apply() RETURNS TRIGGER AS $$
DECLARE u_role text; u_verify text; r_elig text;
BEGIN
  SELECT role, verify_status INTO u_role, u_verify FROM profiles WHERE id = NEW.user_id;
  IF u_role = 'kkutjjang' THEN
    RAISE EXCEPTION '끗짱은 루틴에 참여 신청할 수 없어요';
  END IF;
  SELECT eligibility INTO r_elig FROM routines WHERE id = NEW.routine_id;
  IF r_elig = 'out_of_school' AND COALESCE(u_verify,'none') <> 'approved' THEN
    RAISE EXCEPTION '학교밖청소년 확인서 승인 후 신청할 수 있어요';
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_guard_participant_apply ON routine_participants;
CREATE TRIGGER trg_guard_participant_apply BEFORE INSERT ON routine_participants
  FOR EACH ROW EXECUTE FUNCTION guard_participant_apply();

-- =====================================================
-- [마이그레이션 2026-07-23] 게시글(posts) 수정 기능 추가
-- QA 이슈트래커: 커뮤니티 게시글에 수정 기능이 없었음. UPDATE RLS 정책 자체가
-- 아예 없었어서(SELECT/INSERT/DELETE만 존재) 추가하고, 작성자/관리자 여부와
-- 무관하게 type·author_id·routine_id는 못 바꾸도록(제목/내용만 수정 가능) 가드.
-- =====================================================
CREATE POLICY "posts_update" ON posts FOR UPDATE USING (auth.uid() = author_id OR is_admin());

CREATE OR REPLACE FUNCTION guard_post_update() RETURNS TRIGGER AS $$
BEGIN
  IF NOT is_admin() AND (
    NEW.author_id IS DISTINCT FROM OLD.author_id
    OR NEW.type IS DISTINCT FROM OLD.type
    OR NEW.routine_id IS DISTINCT FROM OLD.routine_id
  ) THEN
    RAISE EXCEPTION '게시글의 작성자·종류·연결된 루틴은 수정할 수 없어요';
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_guard_post_update ON posts;
CREATE TRIGGER trg_guard_post_update BEFORE UPDATE ON posts
  FOR EACH ROW EXECUTE FUNCTION guard_post_update();

-- =====================================================
-- [마이그레이션 2026-07-24] 루틴 모집기간/진행기간 분리
-- 지금까지는 start_date 하나가 "모집 마감일"(모집중일 때 D-day 기준)과
-- "진행 시작일"(진행중일 때 D-day·기간 기준) 두 역할을 동시에 하고 있었음.
-- recruit_end_date를 별도로 둬서 모집 마감과 실제 시작일 사이에 간격을
-- 둘 수 있게 함(예: OT/준비 기간). 기존 루틴은 NULL로 남고, 클라이언트가
-- 화면 표시 시 NULL이면 start_date로 폴백해서 기존 동작 그대로 유지.
-- =====================================================
ALTER TABLE routines ADD COLUMN IF NOT EXISTS recruit_end_date date;

-- =====================================================
-- [마이그레이션 2026-07-24b] 알림 배너 클릭 시 MY탭으로 이동
-- QA: 알림(승인·거절·배지·나다움 등 대부분 MY탭에서 확인하는 내용) 클릭해도
-- 그냥 앱만 열리고 아무 데도 이동을 안 함 — notify_push()가 모든 알림에
-- 항상 같은 루트 URL만 써서 그랬음. MY탭으로 가는 쿼리를 붙임(클라이언트가
-- ?tab=my를 읽어서 로그인 후 자동으로 MY탭 전환, service-worker.js도 이미
-- 열려있는 창을 새 URL로 navigate하도록 같이 수정함).
-- =====================================================
CREATE OR REPLACE FUNCTION notify_push(target_user uuid, push_title text, push_body text)
RETURNS void AS $$
DECLARE
  sr_key text;
BEGIN
  INSERT INTO notifications(user_id, title, body) VALUES (target_user, push_title, push_body);
  SELECT decrypted_secret INTO sr_key FROM vault.decrypted_secrets WHERE name = 'sr_key_for_push';
  IF sr_key IS NULL THEN RETURN; END IF;
  PERFORM net.http_post(
    url := 'https://ynqvhsffoesjzefitafv.supabase.co/functions/v1/send-push',
    headers := jsonb_build_object('Content-Type', 'application/json', 'Authorization', 'Bearer ' || sr_key),
    body := jsonb_build_object('user_id', target_user, 'title', push_title, 'body', push_body, 'url', '/youthit-routine/?tab=my')
  );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- =====================================================
-- [마이그레이션 2026-07-24c] 모집 시작일 추가 + 모집 기간 신청 차단
-- 모집 마감일만 있고 모집 시작일이 없어서 "언제부터 신청받을지"가 없었음.
-- recruit_start_date 신설하고, 신청 자체를 모집 기간(시작일~마감일) 밖에서는
-- 서버에서 막음. 기존 루틴은 두 필드 다 NULL이라 이 검사를 건너뛰어(기존
-- 동작 그대로 유지) 새로 만드는 루틴부터만 실제로 적용됨(폼에서 두 필드를
-- 필수로 받기 시작했으므로).
-- =====================================================
ALTER TABLE routines ADD COLUMN IF NOT EXISTS recruit_start_date date;

CREATE OR REPLACE FUNCTION guard_participant_apply() RETURNS TRIGGER AS $$
DECLARE u_role text; u_verify text; r_elig text; r_start date; r_end date;
BEGIN
  SELECT role, verify_status INTO u_role, u_verify FROM profiles WHERE id = NEW.user_id;
  IF u_role = 'kkutjjang' THEN
    RAISE EXCEPTION '끗짱은 루틴에 참여 신청할 수 없어요';
  END IF;
  SELECT eligibility, recruit_start_date, recruit_end_date INTO r_elig, r_start, r_end FROM routines WHERE id = NEW.routine_id;
  IF r_elig = 'out_of_school' AND COALESCE(u_verify,'none') <> 'approved' THEN
    RAISE EXCEPTION '학교밖청소년 확인서 승인 후 신청할 수 있어요';
  END IF;
  IF r_start IS NOT NULL AND CURRENT_DATE < r_start THEN
    RAISE EXCEPTION '아직 모집 시작 전이에요';
  END IF;
  IF r_end IS NOT NULL AND CURRENT_DATE > r_end THEN
    RAISE EXCEPTION '모집이 마감됐어요';
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- =====================================================
-- [마이그레이션 2026-07-25] 자유루틴(상시 모집) + 루틴별 완주 인정 비율
-- 포인트 없이 누구나 상시로 참여할 수 있는 "자유루틴" 타입 추가(is_free).
-- 모집은 상시로 열려있지만 진행기간(start_date~end_date)은 여전히 고정
-- 캘린더 구간 — 첫 승인으로 status가 active로 바뀌어도 계속 신청받아야
-- 하므로, 신청 차단은 status(done/cancelled)와 진행 종료일 기준으로 재구성.
-- 완주 인정 비율(기존 전역 2/3 하드코딩)도 루틴마다 설정 가능하게 함
-- (completion_ratio_pct, 기본 67 = 기존 2/3와 동일 → 기존 루틴 동작 그대로).
-- 자유루틴은 이 비율을 아예 안 읽고 나다움 지급 자체를 스킵함.
-- =====================================================
ALTER TABLE routines ADD COLUMN IF NOT EXISTS is_free boolean NOT NULL DEFAULT false;
ALTER TABLE routines ADD COLUMN IF NOT EXISTS completion_ratio_pct int NOT NULL DEFAULT 67
  CHECK (completion_ratio_pct BETWEEN 1 AND 100);

CREATE OR REPLACE FUNCTION on_cert_nadaeum_payout()
RETURNS TRIGGER AS $$
DECLARE
  cnt int;
  r_start date;
  r_end date;
  r_title text;
  r_is_free boolean;
  r_ratio int;
  day_count int;
  cert_goal int;
  paid boolean;
BEGIN
  SELECT count(*) INTO cnt FROM certifications WHERE routine_id = NEW.routine_id AND user_id = NEW.user_id;
  SELECT start_date, end_date, title, is_free, completion_ratio_pct
    INTO r_start, r_end, r_title, r_is_free, r_ratio FROM routines WHERE id = NEW.routine_id;

  IF r_is_free THEN
    RETURN NEW; -- 자유루틴은 나다움 지급 대상이 아님
  END IF;

  day_count := GREATEST(1, COALESCE((r_end - r_start), 20) + 1);
  cert_goal := GREATEST(1, FLOOR(day_count * r_ratio / 100.0)::int);

  SELECT nadaeum_paid INTO paid FROM routine_participants WHERE routine_id = NEW.routine_id AND user_id = NEW.user_id;

  IF paid THEN
    PERFORM _mark_nadaeum_trusted();
    UPDATE profiles SET nadaeum = nadaeum + 10 WHERE id = NEW.user_id;
    INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (NEW.user_id, 10, '루틴 인증 (완주 후 추가 인증)');
  ELSIF cnt >= cert_goal THEN
    PERFORM _mark_nadaeum_trusted();
    UPDATE profiles SET nadaeum = nadaeum + (cnt * 10) WHERE id = NEW.user_id;
    INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (NEW.user_id, cnt * 10, '루틴 완주 기준 달성 (인증 ' || cnt || '회 적립분 일괄 지급)');
    UPDATE routine_participants SET nadaeum_paid = true WHERE routine_id = NEW.routine_id AND user_id = NEW.user_id;
    PERFORM notify_push(
      NEW.user_id,
      '🎉 완주 기준 달성!',
      '"' || coalesce(r_title, '루틴') || '"에서 나다움 ' || (cnt * 10) || 'N이 지급됐어요. 상점에서 리워드로 교환해보세요!'
    );
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE OR REPLACE FUNCTION guard_participant_apply() RETURNS TRIGGER AS $$
DECLARE
  u_role text; u_verify text; r_elig text; r_start date; r_end date;
  r_is_free boolean; r_status text; r_end_date date;
BEGIN
  SELECT role, verify_status INTO u_role, u_verify FROM profiles WHERE id = NEW.user_id;
  IF u_role = 'kkutjjang' THEN
    RAISE EXCEPTION '끗짱은 루틴에 참여 신청할 수 없어요';
  END IF;
  SELECT eligibility, recruit_start_date, recruit_end_date, is_free, status, end_date
    INTO r_elig, r_start, r_end, r_is_free, r_status, r_end_date FROM routines WHERE id = NEW.routine_id;
  IF r_elig = 'out_of_school' AND COALESCE(u_verify,'none') <> 'approved' THEN
    RAISE EXCEPTION '학교밖청소년 확인서 승인 후 신청할 수 있어요';
  END IF;
  IF r_is_free THEN
    IF r_status IN ('done','cancelled') THEN
      RAISE EXCEPTION '이 루틴은 더 이상 신청할 수 없어요';
    END IF;
    IF r_end_date IS NOT NULL AND CURRENT_DATE > r_end_date THEN
      RAISE EXCEPTION '모집이 마감됐어요';
    END IF;
  ELSE
    IF r_start IS NOT NULL AND CURRENT_DATE < r_start THEN
      RAISE EXCEPTION '아직 모집 시작 전이에요';
    END IF;
    IF r_end IS NOT NULL AND CURRENT_DATE > r_end THEN
      RAISE EXCEPTION '모집이 마감됐어요';
    END IF;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- =====================================================
-- [마이그레이션 2026-07-25b] 비로그인 전체 조회 차단 (보안 긴급 수정)
-- profiles/routines/routine_participants/certifications/cert_likes/cert_comments/
-- posts/post_likes/post_comments의 SELECT 정책이 전부 USING (true)라
-- 로그인 여부와 무관하게 anon key만으로 전체 조회가 가능했음 — profiles엔
-- real_name/birth_date/phone/region_sido·sigugun/verify_doc_url까지 있고
-- certifications/cert_comments 등엔 인증 사진·소감 같은 콘텐츠가 있어서
-- 미성년자 개인정보·활동기록이 사실상 공개돼있던 상태.
-- 로그인한 사용자(auth.uid() 존재)만 조회 가능하도록 최소 수정 — 앱은 항상
-- 로그인 후에만 이 테이블들을 조회하므로 기존 기능엔 영향 없음.
-- rewards(리워드 카탈로그)는 민감정보 없어서 그대로 공개 유지.
-- (후기 공개 노출 기능은 이 위에 "공개 허용된 후기만" 별도 정책을 얹어 처리 예정)
-- =====================================================
DROP POLICY IF EXISTS "profiles_select" ON profiles;
CREATE POLICY "profiles_select" ON profiles FOR SELECT USING (auth.uid() IS NOT NULL);

DROP POLICY IF EXISTS "routines_select" ON routines;
CREATE POLICY "routines_select" ON routines FOR SELECT USING (auth.uid() IS NOT NULL);

DROP POLICY IF EXISTS "rp_select" ON routine_participants;
CREATE POLICY "rp_select" ON routine_participants FOR SELECT USING (auth.uid() IS NOT NULL);

DROP POLICY IF EXISTS "cert_select" ON certifications;
CREATE POLICY "cert_select" ON certifications FOR SELECT USING (auth.uid() IS NOT NULL);

DROP POLICY IF EXISTS "cl_select" ON cert_likes;
CREATE POLICY "cl_select" ON cert_likes FOR SELECT USING (auth.uid() IS NOT NULL);

DROP POLICY IF EXISTS "cc_select" ON cert_comments;
CREATE POLICY "cc_select" ON cert_comments FOR SELECT USING (auth.uid() IS NOT NULL);

DROP POLICY IF EXISTS "posts_select" ON posts;
CREATE POLICY "posts_select" ON posts FOR SELECT USING (auth.uid() IS NOT NULL);

DROP POLICY IF EXISTS "pl_select" ON post_likes;
CREATE POLICY "pl_select" ON post_likes FOR SELECT USING (auth.uid() IS NOT NULL);

DROP POLICY IF EXISTS "pc_select" ON post_comments;
CREATE POLICY "pc_select" ON post_comments FOR SELECT USING (auth.uid() IS NOT NULL);

-- =====================================================
-- [마이그레이션 2026-07-25c] 루틴별 인증 지급 포인트 설정
-- 인증 1회당 지급되는 나다움(기존 전역 10 하드코딩)을 루틴마다 다르게
-- 설정 가능하게 함(cert_point_amount, 기본 10 = 기존과 동일 결과).
-- 댓글(+1)/후기(+30)는 특정 루틴에 안 묶이는 케이스가 있어(공지 댓글 등)
-- 이번 범위에서 제외, 전역 고정 유지. 자유루틴은 여전히 지급 대상 아님.
-- =====================================================
ALTER TABLE routines ADD COLUMN IF NOT EXISTS cert_point_amount int NOT NULL DEFAULT 10
  CHECK (cert_point_amount BETWEEN 1 AND 1000);

CREATE OR REPLACE FUNCTION on_cert_nadaeum_payout()
RETURNS TRIGGER AS $$
DECLARE
  cnt int;
  r_start date;
  r_end date;
  r_title text;
  r_is_free boolean;
  r_ratio int;
  r_point int;
  day_count int;
  cert_goal int;
  paid boolean;
BEGIN
  SELECT count(*) INTO cnt FROM certifications WHERE routine_id = NEW.routine_id AND user_id = NEW.user_id;
  SELECT start_date, end_date, title, is_free, completion_ratio_pct, cert_point_amount
    INTO r_start, r_end, r_title, r_is_free, r_ratio, r_point FROM routines WHERE id = NEW.routine_id;

  IF r_is_free THEN
    RETURN NEW; -- 자유루틴은 나다움 지급 대상이 아님
  END IF;

  day_count := GREATEST(1, COALESCE((r_end - r_start), 20) + 1);
  cert_goal := GREATEST(1, FLOOR(day_count * r_ratio / 100.0)::int);

  SELECT nadaeum_paid INTO paid FROM routine_participants WHERE routine_id = NEW.routine_id AND user_id = NEW.user_id;

  IF paid THEN
    PERFORM _mark_nadaeum_trusted();
    UPDATE profiles SET nadaeum = nadaeum + r_point WHERE id = NEW.user_id;
    INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (NEW.user_id, r_point, '루틴 인증 (완주 후 추가 인증)');
  ELSIF cnt >= cert_goal THEN
    PERFORM _mark_nadaeum_trusted();
    UPDATE profiles SET nadaeum = nadaeum + (cnt * r_point) WHERE id = NEW.user_id;
    INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (NEW.user_id, cnt * r_point, '루틴 완주 기준 달성 (인증 ' || cnt || '회 적립분 일괄 지급)');
    UPDATE routine_participants SET nadaeum_paid = true WHERE routine_id = NEW.routine_id AND user_id = NEW.user_id;
    PERFORM notify_push(
      NEW.user_id,
      '🎉 완주 기준 달성!',
      '"' || coalesce(r_title, '루틴') || '"에서 나다움 ' || (cnt * r_point) || 'N이 지급됐어요. 상점에서 리워드로 교환해보세요!'
    );
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- =====================================================
-- [마이그레이션 2026-07-25d] 후기 글 사진 첨부 (1장)
-- 후기 작성 시 사진 1장을 선택적으로 첨부할 수 있게 함. 인증글과 동일한
-- cert-photos 스토리지 버킷을 재사용(워터마크는 후기라 필요 없어 미적용).
-- =====================================================
ALTER TABLE posts ADD COLUMN IF NOT EXISTS photo_url text;

-- =====================================================
-- [마이그레이션 2026-07-25f] 자유루틴 개인별 참여기간(5/15/30/66/100일)
-- 자유루틴의 진행기간을 담당 끗짱이 정하는 공유 캘린더 구간에서, 참여자
-- 각자가 신청할 때 고르는 개인 기간으로 변경. routines.start_date/end_date는
-- 자유루틴에서 더 이상 안 씀(null로 저장) — 대신 참여자별 duration_days +
-- 승인 시점(approved_at)으로 개인 시작/종료일을 계산함.
-- =====================================================
ALTER TABLE routine_participants ADD COLUMN IF NOT EXISTS duration_days int
  CHECK (duration_days IS NULL OR duration_days IN (5,15,30,66,100));
ALTER TABLE routine_participants ADD COLUMN IF NOT EXISTS approved_at timestamptz;

CREATE OR REPLACE FUNCTION guard_participant_apply() RETURNS TRIGGER AS $$
DECLARE
  u_role text; u_verify text; r_elig text; r_start date; r_end date;
  r_is_free boolean; r_status text;
BEGIN
  SELECT role, verify_status INTO u_role, u_verify FROM profiles WHERE id = NEW.user_id;
  IF u_role = 'kkutjjang' THEN
    RAISE EXCEPTION '끗짱은 루틴에 참여 신청할 수 없어요';
  END IF;
  SELECT eligibility, recruit_start_date, recruit_end_date, is_free, status
    INTO r_elig, r_start, r_end, r_is_free, r_status FROM routines WHERE id = NEW.routine_id;
  IF r_elig = 'out_of_school' AND COALESCE(u_verify,'none') <> 'approved' THEN
    RAISE EXCEPTION '학교밖청소년 확인서 승인 후 신청할 수 있어요';
  END IF;
  IF r_is_free THEN
    IF r_status IN ('done','cancelled') THEN
      RAISE EXCEPTION '이 루틴은 더 이상 신청할 수 없어요';
    END IF;
    IF NEW.duration_days IS NULL OR NEW.duration_days NOT IN (5,15,30,66,100) THEN
      RAISE EXCEPTION '참여 기간을 선택해주세요';
    END IF;
  ELSE
    IF r_start IS NOT NULL AND CURRENT_DATE < r_start THEN
      RAISE EXCEPTION '아직 모집 시작 전이에요';
    END IF;
    IF r_end IS NOT NULL AND CURRENT_DATE > r_end THEN
      RAISE EXCEPTION '모집이 마감됐어요';
    END IF;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- =====================================================
-- [마이그레이션 2026-07-25g] 루틴 상단 고정
-- 특정 루틴을 청소년/끗짱 루틴탭 목록 맨 위에 항상 노출할 수 있게 함
-- (모집중/참여중 우선순위보다도 최우선으로 정렬). 담당 끗짱 또는 관리자가
-- 루틴 생성/수정 폼에서 토글 — 기존 routines_update 정책(created_by/led_by/admin)
-- 그대로 재사용, 별도 RLS 변경 불필요.
-- =====================================================
ALTER TABLE routines ADD COLUMN IF NOT EXISTS pinned boolean NOT NULL DEFAULT false;

-- =====================================================
-- [마이그레이션 2026-07-25h] 완주 축하화면 중복 노출 버그 수정 (DB 기반 플래그로 전환)
-- 기존엔 localStorage로만 "이미 축하함"을 기록해서, 브라우저 저장소가 지워지거나
-- 다른 기기/브라우저로 접속하면 같은 루틴에 대해 축하화면이 반복 노출되는 문제가
-- 있었음. routine_participants.celebrated_at으로 서버에 기록해 기기/브라우저와
-- 무관하게 한 번만 뜨도록 함. 본인 행이라 기존 rp_update 정책(auth.uid()=user_id)
-- 그대로 재사용, 별도 RLS 변경 불필요.
-- =====================================================
ALTER TABLE routine_participants ADD COLUMN IF NOT EXISTS celebrated_at timestamptz;

-- =====================================================
-- [마이그레이션 2026-07-25i] 프로필에 "소속" 필드 추가
-- 청소년(센터/학교 등)·끗짱(회사 등) 공용 자유텍스트 소속 필드. 선택 입력이라
-- 없으면 null로 저장, 편집 화면에서는 빈 칸에 "없음"을 placeholder로 안내.
-- 별도 RLS 변경 불필요 — 기존 profiles_update(auth.uid()=id) 그대로 적용됨.
-- =====================================================
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS affiliation text;

-- =====================================================
-- [마이그레이션 2026-07-25j] 루틴에 "인증 방법" 필드 추가
-- 루틴 소개(어떤 활동인지)와 별개로 "이렇게 인증해 주세요"를 명확히 안내하는
-- 선택 텍스트 필드. 상세화면에서 루틴 소개 바로 아래, 값이 있을 때만 노출.
-- 별도 RLS 변경 불필요 — 기존 routines_update(created_by/led_by/admin) 그대로 적용됨.
-- =====================================================
ALTER TABLE routines ADD COLUMN IF NOT EXISTS cert_guide text;

-- =====================================================
-- [마이그레이션 2026-07-25k] 인증글은 그 루틴 참여자만 볼 수 있도록 제한
-- 기존 cert_select 정책이 로그인 여부만 체크해서(auth.uid() IS NOT NULL),
-- 로그인한 사용자면 참여 안 한 루틴의 인증 사진·소감도 전부 볼 수 있었음.
-- 참여자 본인 + 그 루틴의 담당 끗짱/작성자(created_by)/관리자만 조회 가능하도록 축소.
-- =====================================================
DROP POLICY IF EXISTS "cert_select" ON certifications;
CREATE POLICY "cert_select" ON certifications FOR SELECT USING (
  auth.uid() = user_id
  OR auth.uid() IN (SELECT user_id FROM routine_participants WHERE routine_id = certifications.routine_id AND status = 'approved')
  OR auth.uid() IN (SELECT created_by FROM routines WHERE id = certifications.routine_id)
  OR auth.uid() IN (SELECT led_by FROM routines WHERE id = certifications.routine_id)
  OR is_admin()
);

-- =====================================================
-- [마이그레이션 2026-07-25l] 인증글 좋아요/댓글도 참여자만 볼 수 있도록 제한
-- cert_select와 같은 이유로, cert_likes/cert_comments도 로그인 여부만 체크하고
-- 있어서 비참여자가 REST로 직접 조회하면 댓글 내용이 새어나갈 수 있었음.
-- 해당 인증글(certifications)을 볼 수 있는 사람만 그 좋아요/댓글도 볼 수 있게 축소.
-- =====================================================
DROP POLICY IF EXISTS "cl_select" ON cert_likes;
CREATE POLICY "cl_select" ON cert_likes FOR SELECT USING (
  auth.uid() = user_id
  OR EXISTS (
    SELECT 1 FROM certifications c WHERE c.id = cert_likes.cert_id AND (
      c.user_id = auth.uid()
      OR auth.uid() IN (SELECT user_id FROM routine_participants WHERE routine_id = c.routine_id AND status = 'approved')
      OR auth.uid() IN (SELECT created_by FROM routines WHERE id = c.routine_id)
      OR auth.uid() IN (SELECT led_by FROM routines WHERE id = c.routine_id)
    )
  )
  OR is_admin()
);
DROP POLICY IF EXISTS "cc_select" ON cert_comments;
CREATE POLICY "cc_select" ON cert_comments FOR SELECT USING (
  auth.uid() = user_id
  OR EXISTS (
    SELECT 1 FROM certifications c WHERE c.id = cert_comments.cert_id AND (
      c.user_id = auth.uid()
      OR auth.uid() IN (SELECT user_id FROM routine_participants WHERE routine_id = c.routine_id AND status = 'approved')
      OR auth.uid() IN (SELECT created_by FROM routines WHERE id = c.routine_id)
      OR auth.uid() IN (SELECT led_by FROM routines WHERE id = c.routine_id)
    )
  )
  OR is_admin()
);

-- =====================================================
-- [마이그레이션 2026-07-25m] 루틴별 "실시간 촬영만 허용" 옵션
-- 인증 사진을 갤러리에서 고르지 못하고 그 자리에서 카메라로 찍은 사진만
-- 올릴 수 있게 강제하는 루틴 옵션. 기존 "지금 찍기"(촬영 시각 워터마크)
-- 기능을 그대로 재사용 — 이 옵션이 켜진 루틴은 갤러리 업로드 타일을 숨김.
-- 별도 RLS 변경 불필요 — 기존 routines_update(created_by/led_by/admin) 재사용.
-- =====================================================
ALTER TABLE routines ADD COLUMN IF NOT EXISTS camera_only boolean NOT NULL DEFAULT false;

-- =====================================================
-- [마이그레이션 2026-07-25n] 루틴별 완주 인정 비율 커스터마이징 기능 철회
-- 참가자들이 "완주 인정 비율 67%"라는 숫자를 직관적으로 이해하기 어렵다는
-- 피드백으로, 루틴마다 비율을 다르게 설정하던 기능을 철회하고 전체 67%로
-- 통일. 생성/수정 폼에서 입력칸 제거, 화면엔 %를 노출하지 않고 실제 기간
-- 기준 일수("총 N일 중 M일")로만 안내. 기존에 67%가 아니게 커스터마이징된
-- 루틴이 있었다면 이 마이그레이션으로 전부 67%로 되돌림.
-- =====================================================
UPDATE routines SET completion_ratio_pct = 67 WHERE completion_ratio_pct IS DISTINCT FROM 67;

-- =====================================================
-- [마이그레이션 2026-07-25o] 편지 받으면 담당 끗짱에게 푸시 알림
-- 편지 기능을 실제 DB에 연결(2026-07-25 세션)하면서도 수신 알림은 빠져있었음.
-- on_post_comment_push()와 동일한 패턴 — 편지가 insert되면 그 루틴의 담당
-- 끗짱(led_by, 없으면 created_by)에게 notify_push().
-- =====================================================
CREATE OR REPLACE FUNCTION on_letter_push()
RETURNS TRIGGER AS $$
DECLARE
  recipient uuid;
  sender_name text;
  routine_title text;
BEGIN
  SELECT COALESCE(led_by, created_by), title INTO recipient, routine_title FROM routines WHERE id = NEW.routine_id;
  IF recipient IS NULL OR recipient = NEW.from_user_id THEN RETURN NEW; END IF;
  SELECT name INTO sender_name FROM profiles WHERE id = NEW.from_user_id;
  PERFORM notify_push(
    recipient,
    '💌 편지가 도착했어요',
    coalesce(sender_name,'누군가') || '님이 "' || coalesce(routine_title,'루틴') || '"에서 편지를 보냈어요'
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trg_letter_push ON letters;
CREATE TRIGGER trg_letter_push
  AFTER INSERT ON letters
  FOR EACH ROW EXECUTE FUNCTION on_letter_push();

-- =====================================================
-- [마이그레이션 2026-07-25p] 루틴 수정·참여자 승인 권한을 관리자만으로 축소
-- 지금까지는 담당 끗짱(led_by)도 자기 루틴을 수정하고 신청자를 승인/거절/
-- 승인취소할 수 있었음. QA 피드백으로 이 권한을 관리자(유스보이스)에게만
-- 두고, 담당 끗짱(개인 계정)은 승인된 참여자 모니터링만 하도록 축소하기로
-- 결정 — routines_update/rp_update 정책에서 led_by 조건을 제거.
-- (created_by는 루틴 개설이 관리자 전용이라 실질적으로 is_admin()과 동일)
-- 관리자가 loginType='both'로 끗짱 화면을 미리볼 때는 is_admin()이 그대로
-- 통과하므로 기존처럼 전체 권한 유지됨.
-- =====================================================
DROP POLICY IF EXISTS "routines_update" ON routines;
CREATE POLICY "routines_update" ON routines FOR UPDATE USING (
  auth.uid() = created_by OR is_admin()
);

DROP POLICY IF EXISTS "rp_update" ON routine_participants;
CREATE POLICY "rp_update" ON routine_participants FOR UPDATE USING (
  auth.uid() = user_id
  OR auth.uid() IN (SELECT created_by FROM routines WHERE id = routine_id)
  OR is_admin()
);

-- =====================================================
-- [마이그레이션 2026-07-25q] 리워드 이미지 업로드 버킷
-- 리워드 등록 폼의 "이미지 URL" 직접 입력 필드를 배너/루틴과 동일한
-- 업로드 버튼 방식으로 교체 — banner-images 버킷과 동일한 패턴.
-- =====================================================
INSERT INTO storage.buckets (id, name, public)
VALUES ('reward-images', 'reward-images', true)
ON CONFLICT (id) DO NOTHING;

DROP POLICY IF EXISTS "reward_images_insert_admin" ON storage.objects;
CREATE POLICY "reward_images_insert_admin" ON storage.objects FOR INSERT WITH CHECK (
  bucket_id = 'reward-images' AND is_admin()
);
DROP POLICY IF EXISTS "reward_images_select_all" ON storage.objects;
CREATE POLICY "reward_images_select_all" ON storage.objects FOR SELECT USING (
  bucket_id = 'reward-images'
);
DROP POLICY IF EXISTS "reward_images_delete_admin" ON storage.objects;
CREATE POLICY "reward_images_delete_admin" ON storage.objects FOR DELETE USING (
  bucket_id = 'reward-images' AND is_admin()
);

-- =====================================================
-- [마이그레이션 2026-07-25r] notify_push() 직접 RPC 호출 차단
-- notify_push()는 SECURITY DEFINER라 트리거 안에서 PERFORM으로 호출될 땐 문제 없지만,
-- Supabase가 public 스키마 함수를 PostgREST RPC로 자동 노출하기 때문에 EXECUTE 권한을
-- 따로 제한하지 않으면 로그인한 사용자 누구나 브라우저에서
-- sb.rpc('notify_push', {target_user:'<임의 uuid>', ...})를 직접 호출해 다른 사용자에게
-- 가짜 알림(푸시 + 알림함 기록)을 보낼 수 있었음 — 2026-07-25 QA 세션 중 발견.
-- 클라이언트(index.html/admin.html) 어디서도 notify_push를 RPC로 직접 호출하지 않는
-- 것을 확인했고(전부 트리거 함수 내부의 PERFORM 호출), 트리거는 함수 소유자 권한으로
-- 실행되므로 아래처럼 authenticated/anon의 RPC 호출 권한만 제거해도 기존 알림 기능은
-- 전혀 영향받지 않음.
-- =====================================================
REVOKE EXECUTE ON FUNCTION notify_push(uuid, text, text) FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION notify_push(uuid, text, text) FROM authenticated;
REVOKE EXECUTE ON FUNCTION notify_push(uuid, text, text) FROM anon;

-- =====================================================
-- [마이그레이션 2026-07-29a] 지원사업 심사용 관리자 계정 추가
-- 심사위원에게 데모용 관리자 계정(ai@youthvoice.or.kr)을 발급하기 위해
-- is_admin()에도 이 이메일을 추가. index.html/admin.html의 ADMINS 배열에도
-- 동일하게 추가해둠(3곳 모두 동일하게 유지해야 화면 권한과 DB 쓰기 권한이 어긋나지 않음).
-- =====================================================
CREATE OR REPLACE FUNCTION is_admin() RETURNS boolean AS $$
  SELECT auth.email() IN ('dev@youthvoice.or.kr', 'yv@youthvoice.or.kr', 'ai@youthvoice.or.kr');
$$ LANGUAGE sql STABLE;

-- =====================================================
-- [마이그레이션 2026-07-29b] ai@ 계정을 관리자 → 일반 끗짱으로 되돌리고 데모 루틴 준비
-- 심사위원이 "관리자가 전체를 보는 화면"이 아니라 "끗짱 한 명이 자기 담당 루틴만
-- 보는 실제 화면"을 체험하도록, ai@youthvoice.or.kr을 관리자에서 제외하고
-- 데모용 루틴 하나를 이 계정 담당(led_by)으로 만들어둠. (ADMINS 배열도
-- index.html/admin.html에서 함께 되돌려둠 — 3곳 동일 유지)
-- =====================================================
CREATE OR REPLACE FUNCTION is_admin() RETURNS boolean AS $$
  SELECT auth.email() IN ('dev@youthvoice.or.kr', 'yv@youthvoice.or.kr');
$$ LANGUAGE sql STABLE;

INSERT INTO routines (
  title, emoji, description, cert_guide, eligibility, led_by, created_by,
  is_free, completion_ratio_pct, cert_point_amount,
  start_date, end_date, max_people, status
)
SELECT
  '☀️ 심사용 데모 루틴', '✨', '지원사업 심사위원 체험용 데모 루틴이에요. 매일 오늘 하루를 요약하는 사진과 짧은 소감을 인증해주세요.',
  '오늘 있었던 일을 나타내는 사진과 한 줄 소감을 남겨주세요.', 'all',
  (SELECT id FROM auth.users WHERE email = 'ai@youthvoice.or.kr'),
  (SELECT id FROM auth.users WHERE email = 'dev@youthvoice.or.kr'),
  false, 67, 10,
  '2026-07-25', '2026-08-10', 10, 'active';

-- =====================================================
-- [마이그레이션 2026-07-29c] 심사용 청소년 계정을 데모 루틴에 승인된 참여자로 등록
-- youthpd@youthvoice.or.kr이 신청→승인 대기 없이 바로 인증 체험을 할 수 있도록
-- "☀️ 심사용 데모 루틴"에 승인 상태로 바로 등록.
-- =====================================================
INSERT INTO routine_participants (routine_id, user_id, status)
SELECT r.id, u.id, 'approved'
FROM routines r, auth.users u
WHERE r.title = '☀️ 심사용 데모 루틴'
  AND u.email = 'youthpd@youthvoice.or.kr'
ON CONFLICT (routine_id, user_id) DO UPDATE SET status = 'approved';

-- =====================================================
-- [마이그레이션 2026-07-29d] posts DELETE 정책 누락 수정
-- 스키마 파일엔 posts_delete 정책이 기록돼 있었는데(과거 어느 시점 작성분),
-- 실제 DB에는 한 번도 생성된 적이 없었음 — pg_policies로 확인 결과 posts
-- 테이블엔 insert/update/select 정책만 있고 delete 정책이 없어서, RLS가 걸린
-- 테이블에 DELETE 정책이 아예 없으면 누구든(관리자 포함) 항상 0건 삭제로
-- 막힘. 글쓴이 본인 또는 관리자만 삭제 가능하도록 정책 추가.
-- =====================================================
DROP POLICY IF EXISTS "posts_delete" ON posts;
CREATE POLICY "posts_delete" ON posts FOR DELETE USING (auth.uid() = author_id OR is_admin());

-- =====================================================
-- [마이그레이션 2026-07-29e] 공지 수정 시 "상단 고정" 해제 가능하도록
-- 지금까지는 끗짱이 쓰는 글(type='notice')이 항상 커뮤니티 목록 맨 위에
-- 고정됐음. 나중에 고정을 풀고 싶은 공지도 있을 수 있어 pinned 컬럼 추가
-- (공지 타입은 그대로 유지, 정렬만 이 값으로 결정).
-- =====================================================
ALTER TABLE posts ADD COLUMN IF NOT EXISTS pinned boolean NOT NULL DEFAULT true;

-- =====================================================
-- [마이그레이션 2026-07-30a] 인증글 수정/삭제 정책 추가
-- certifications 테이블엔 select/insert 정책만 있고 update/delete 정책이 없어서,
-- 작성자 본인도 자기 인증글을 수정·삭제할 수 없었음(QA에서 발견). 본인 또는
-- 관리자만 수정/삭제 가능하도록 정책 추가. cert_likes/cert_comments는 이미
-- ON DELETE CASCADE라 인증글 삭제 시 같이 정리됨.
-- =====================================================
CREATE POLICY "cert_update" ON certifications FOR UPDATE USING (auth.uid() = user_id OR is_admin());
CREATE POLICY "cert_delete" ON certifications FOR DELETE USING (auth.uid() = user_id OR is_admin());

-- =====================================================
-- [마이그레이션 2026-07-30b] 홈 통계(인증수/소통수)가 계정마다 다르게 보이던 문제 수정
-- certifications/cert_comments의 SELECT 정책이 "그 루틴 참여자만 볼 수 있게" 제한돼
-- 있어서(2026-07-25 보안 수정), 클라이언트에서 count(*) 쿼리를 날리면 RLS 때문에
-- 로그인한 계정이 볼 수 있는 행만 세어짐 — 일반 계정은 자기 루틴 것만, 관리자는
-- is_admin()으로 전체가 세어져서 같은 통계가 계정마다 다르게 보였음(청소년 홈 상단
-- "지금까지 만든 한끗"). RLS를 우회해 항상 같은 진짜 전체 개수를 돌려주는
-- SECURITY DEFINER 함수를 추가 — 개별 인증글/댓글 내용은 노출하지 않고 집계 숫자만
-- 반환하므로 안전함.
-- =====================================================
CREATE OR REPLACE FUNCTION get_home_stats()
RETURNS TABLE(cert_count bigint, comm_count bigint)
SECURITY DEFINER
SET search_path = public, pg_temp
LANGUAGE sql STABLE AS $$
  SELECT
    (SELECT count(*) FROM certifications) AS cert_count,
    (SELECT count(*) FROM post_comments) + (SELECT count(*) FROM cert_comments) AS comm_count;
$$;

-- =====================================================
-- [마이그레이션 2026-07-30c] 커뮤니티 "공지"는 관리자만 등록 가능하도록 분리
-- 일반 끗짱이 커뮤니티에 글을 쓰면 전부 type='notice'(공지)로 등록돼서 상단
-- 고정/공지 배지가 붙던 문제(QA 발견). 공지는 관리자(유스보이스)만 쓸 수 있게
-- 하고, 일반 끗짱 글은 새 타입 'kpost'("소식")로 분리.
-- =====================================================
ALTER TABLE posts DROP CONSTRAINT IF EXISTS posts_type_check;
ALTER TABLE posts ADD CONSTRAINT posts_type_check CHECK (type IN ('notice', 'review', 'kpost'));

-- =====================================================
-- [마이그레이션 2026-07-31a] 리워드 교환 신청 회수 기능을 위한 삭제 정책 추가
-- 참여자가 리워드 교환을 잘못 신청했을 때 관리자가 신청을 회수(포인트/재고 환불 후
-- 삭제)할 수 있게 하려는데, reward_redemptions에 관리자용 DELETE 정책이 아예
-- 없었음(SELECT/INSERT/UPDATE만 있었음).
-- =====================================================
CREATE POLICY "redemptions_admin_delete" ON reward_redemptions FOR DELETE USING (is_admin());

-- =====================================================
-- [마이그레이션 2026-09-01a] 관리자 알림 예약 발송 기능
-- 관리자가 알림을 "지금"이 아니라 나중 시각(예: 주말)에 자동 발송되도록 예약할 수
-- 있게 함. notify_push()가 이미 net.http_post로 send-push 엣지함수를 호출하는
-- 패턴을 그대로 재사용 — pg_cron이 5분마다 발송 시각이 지난 예약을 찾아 발송.
-- =====================================================
CREATE TABLE scheduled_notifications (
  id          bigint PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  title       text NOT NULL,
  body        text,
  target      text NOT NULL CHECK (target IN ('all', 'routine')),
  routine_id  bigint REFERENCES routines(id) ON DELETE CASCADE,
  send_at     timestamptz NOT NULL,
  sent_at     timestamptz,
  created_by  uuid REFERENCES auth.users ON DELETE SET NULL,
  created_at  timestamptz DEFAULT now()
);
ALTER TABLE scheduled_notifications ENABLE ROW LEVEL SECURITY;
CREATE POLICY "scheduled_notifications_admin_all" ON scheduled_notifications
  FOR ALL USING (is_admin()) WITH CHECK (is_admin());

CREATE OR REPLACE FUNCTION send_scheduled_notifications()
RETURNS void AS $$
DECLARE
  n record;
  sr_key text;
BEGIN
  SELECT decrypted_secret INTO sr_key FROM vault.decrypted_secrets WHERE name = 'sr_key_for_push';
  IF sr_key IS NULL THEN RETURN; END IF;
  FOR n IN
    SELECT * FROM scheduled_notifications WHERE sent_at IS NULL AND send_at <= now()
  LOOP
    PERFORM net.http_post(
      url := 'https://ynqvhsffoesjzefitafv.supabase.co/functions/v1/send-push',
      headers := jsonb_build_object('Content-Type', 'application/json', 'Authorization', 'Bearer ' || sr_key),
      body := CASE WHEN n.target = 'all'
        THEN jsonb_build_object('title', n.title, 'body', n.body, 'target', 'all')
        ELSE jsonb_build_object('title', n.title, 'body', n.body, 'target', 'routine', 'routine_id', n.routine_id)
      END
    );
    UPDATE scheduled_notifications SET sent_at = now() WHERE id = n.id;
  END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

SELECT cron.unschedule('hankkut-scheduled-notif')
 WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'hankkut-scheduled-notif');
SELECT cron.schedule('hankkut-scheduled-notif', '*/5 * * * *', 'SELECT send_scheduled_notifications()');

-- =====================================================
-- [마이그레이션 2026-09-02a] 유스보이스 팝업 행사일 끗짱 가입 자동승인
-- 2026-09-21(한국시간) 하루 동안 팝업 부스에서 끗짱으로 가입하는 사람은 현장에서
-- 바로 앱을 체험할 수 있도록, 관리자 승인 대기 없이 즉시 승인 처리. 날짜를
-- 하드코딩해서 그날이 지나면 자동으로 원래(승인 대기) 방식으로 돌아옴 — 토글을
-- 껐다 켜는 걸 깜빡할 위험이 없음. 이메일/카카오 가입 모두 이 트리거를 거치므로
-- 둘 다 적용됨.
-- =====================================================
CREATE OR REPLACE FUNCTION handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
  INSERT INTO profiles (id, name, role, real_name, birth_date, phone, region_sido, region_sigugun, school_status, kkutjjang_status, privacy_agreed_at, marketing_agreed)
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data->>'name', NEW.raw_user_meta_data->>'full_name', '익명'),
    COALESCE(NEW.raw_user_meta_data->>'role', 'youth'),
    NEW.raw_user_meta_data->>'real_name',
    NULLIF(NEW.raw_user_meta_data->>'birth_date','')::date,
    NEW.raw_user_meta_data->>'phone',
    NEW.raw_user_meta_data->>'region_sido',
    NEW.raw_user_meta_data->>'region_sigugun',
    NEW.raw_user_meta_data->>'school_status',
    CASE
      WHEN COALESCE(NEW.raw_user_meta_data->>'role','youth') <> 'kkutjjang' THEN 'none'
      WHEN NEW.email IN ('dev@youthvoice.or.kr','yv@youthvoice.or.kr') THEN 'approved'
      WHEN (now() AT TIME ZONE 'Asia/Seoul')::date = DATE '2026-09-21' THEN 'approved'
      ELSE 'pending'
    END,
    CASE WHEN NULLIF(NEW.raw_user_meta_data->>'birth_date','') IS NOT NULL THEN now() ELSE NULL END,
    COALESCE((NEW.raw_user_meta_data->>'marketing_agreed')::boolean, false)
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- =====================================================
-- [마이그레이션 2026-09-02b] 카카오 가입 경로도 팝업 행사일 자동승인 적용
-- 카카오로 가입하면 이름만 받고 auth.users가 먼저 생성된 뒤, "추가정보 입력"
-- 화면(submitCompleteProfile)에서 role='kkutjjang'과 함께 profiles를 UPDATE함 —
-- INSERT 트리거(handle_new_user)가 아니라 UPDATE라서 위 마이그레이션의 날짜
-- 조건이 적용 안 됐고, guard_kkutjjang_status가 관리자 아니면 무조건 'pending'만
-- 허용하도록 막고 있어서 카카오 가입 끗짱은 행사일에도 계속 승인 대기로 남던 버그
-- (실기기 테스트 계정으로 재현 확인).
-- =====================================================
CREATE OR REPLACE FUNCTION guard_kkutjjang_status() RETURNS TRIGGER AS $$
BEGIN
  IF NEW.kkutjjang_status IS DISTINCT FROM OLD.kkutjjang_status THEN
    IF NOT is_admin()
       AND NEW.kkutjjang_status <> 'pending'
       AND NOT (NEW.kkutjjang_status = 'approved' AND (now() AT TIME ZONE 'Asia/Seoul')::date = DATE '2026-09-21') THEN
      RAISE EXCEPTION '끗짱 승인 상태는 관리자만 변경할 수 있어요';
    END IF;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- =====================================================
-- [마이그레이션 2026-09-08a] 알림 클릭 시 해당 화면으로 이동 (1차 — 빈도 높은 알림만)
-- QA: 알림을 눌러도 항상 MY탭으로만 가고 실제로 무슨 일이 있었는지(어떤 루틴/글/
-- 인증글) 화면에서 바로 확인할 수 없다는 피드백. notifications 테이블에도, 푸시
-- 페이로드에도 "무엇에 대한 알림인지"가 전혀 저장/전달되고 있지 않아서(제목/본문
-- 문구뿐) 생긴 문제 — notify_push()에 목적지 URL을 받는 4번째 인자를 추가하고,
-- 우선 빈도가 높은 4가지 알림(루틴 참여 승인/거절, 인증 좋아요, 인증 댓글, 게시글
-- 댓글)만 실제 대상으로 연결함. 나머지 알림 종류(편지/포키/배지/서류 등)는 당분간
-- 그대로 MY탭으로 감 — 같은 방식으로 나중에 확장 가능.
-- 기존 3-인자 notify_push()는 관리자 외 호출을 막아둔 보안 조치가 있었는데(2026-07-25r),
-- 그냥 새 4-인자 오버로드를 추가하면 그 잠금이 새 시그니처엔 안 걸려서 재현해야 함 —
-- 대신 기존 함수를 지우고 4번째 인자에 기본값(NULL)을 준 버전으로 교체해서, 기존
-- 3-인자 호출부(트리거 18곳)는 코드 수정 없이 그대로 동작하면서 잠금도 새 시그니처에
-- 그대로 다시 걸어둠.
-- =====================================================
ALTER TABLE notifications ADD COLUMN IF NOT EXISTS link text;

DROP FUNCTION IF EXISTS notify_push(uuid, text, text);
CREATE OR REPLACE FUNCTION notify_push(target_user uuid, push_title text, push_body text, push_url text DEFAULT NULL)
RETURNS void AS $$
DECLARE
  sr_key text;
BEGIN
  INSERT INTO notifications(user_id, title, body, link) VALUES (target_user, push_title, push_body, push_url);
  SELECT decrypted_secret INTO sr_key FROM vault.decrypted_secrets WHERE name = 'sr_key_for_push';
  IF sr_key IS NULL THEN RETURN; END IF;
  PERFORM net.http_post(
    url := 'https://ynqvhsffoesjzefitafv.supabase.co/functions/v1/send-push',
    headers := jsonb_build_object('Content-Type', 'application/json', 'Authorization', 'Bearer ' || sr_key),
    body := jsonb_build_object('user_id', target_user, 'title', push_title, 'body', push_body, 'url', coalesce(push_url, '/youthit-routine/?tab=my'))
  );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
REVOKE EXECUTE ON FUNCTION notify_push(uuid, text, text, text) FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION notify_push(uuid, text, text, text) FROM authenticated;
REVOKE EXECUTE ON FUNCTION notify_push(uuid, text, text, text) FROM anon;

-- 루틴 참여 승인/거절 → 그 루틴 상세로
CREATE OR REPLACE FUNCTION on_participant_status_change()
RETURNS TRIGGER AS $$
DECLARE r_title text;
BEGIN
  IF NEW.status IS NOT DISTINCT FROM OLD.status OR NEW.status NOT IN ('approved','rejected') THEN
    RETURN NEW;
  END IF;
  SELECT title INTO r_title FROM routines WHERE id = NEW.routine_id;
  IF NEW.status = 'approved' THEN
    PERFORM notify_push(NEW.user_id, '루틴 참여가 승인됐어요! 🎉', '"' || coalesce(r_title,'루틴') || '" 이제 함께 시작해요!', '/youthit-routine/?routine=' || NEW.routine_id);
  ELSE
    PERFORM notify_push(NEW.user_id, '루틴 참여 안내', '"' || coalesce(r_title,'루틴') || '" 참여가 이번엔 어려워요. 다른 루틴도 둘러봐요.', '/youthit-routine/?routine=' || NEW.routine_id);
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 인증 좋아요 → 그 인증글로
CREATE OR REPLACE FUNCTION on_cert_like_push()
RETURNS TRIGGER AS $$
DECLARE
  cert_owner uuid;
  liker_name text;
BEGIN
  SELECT user_id INTO cert_owner FROM certifications WHERE id = NEW.cert_id;
  IF cert_owner IS NULL OR cert_owner = NEW.user_id THEN RETURN NEW; END IF;
  SELECT name INTO liker_name FROM profiles WHERE id = NEW.user_id;
  PERFORM notify_push(cert_owner, '❤️ 응원이 도착했어요', coalesce(liker_name,'누군가') || '님이 내 인증을 응원해요!', '/youthit-routine/?cert=' || NEW.cert_id);
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 인증 댓글 → 그 인증글로
CREATE OR REPLACE FUNCTION on_cert_comment_push()
RETURNS TRIGGER AS $$
DECLARE
  cert_owner uuid;
  commenter_name text;
BEGIN
  SELECT user_id INTO cert_owner FROM certifications WHERE id = NEW.cert_id;
  IF cert_owner IS NULL OR cert_owner = NEW.user_id THEN RETURN NEW; END IF;
  SELECT name INTO commenter_name FROM profiles WHERE id = NEW.user_id;
  PERFORM notify_push(
    cert_owner,
    '💬 댓글이 달렸어요',
    coalesce(commenter_name,'누군가') || ': ' || left(coalesce(NEW.content,''), 40) || CASE WHEN length(coalesce(NEW.content,'')) > 40 THEN '…' ELSE '' END,
    '/youthit-routine/?cert=' || NEW.cert_id
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 게시글 댓글 → 그 게시글로
CREATE OR REPLACE FUNCTION on_post_comment_push()
RETURNS TRIGGER AS $$
DECLARE
  post_owner uuid;
  commenter_name text;
BEGIN
  SELECT author_id INTO post_owner FROM posts WHERE id = NEW.post_id;
  IF post_owner IS NULL OR post_owner = NEW.user_id THEN RETURN NEW; END IF;
  SELECT name INTO commenter_name FROM profiles WHERE id = NEW.user_id;
  PERFORM notify_push(
    post_owner,
    '💬 내 글에 댓글이 달렸어요',
    coalesce(commenter_name,'누군가') || ': ' || left(coalesce(NEW.content,''), 40) || CASE WHEN length(coalesce(NEW.content,'')) > 40 THEN '…' ELSE '' END,
    '/youthit-routine/?post=' || NEW.post_id
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- =====================================================
-- [마이그레이션 2026-09-08b] 알림 클릭 이동 2차 — 인증 리마인더/마일스톤 추가
-- QA: "오늘의 한끗 잊지 않으셨죠?" 리마인더를 눌러도 MY탭으로 감 — 이것도 매일
-- 오는 만큼 빈도 높은 알림이라 추가 연결. 리마인더는 특정 루틴을 안 짚어주므로
-- 인증 탭(?tab=cert)으로, 마일스톤은 그 루틴이 있으니 루틴 상세(?routine=ID)로.
-- 둘 다 기존에 이미 있는 tab/routine 처리 경로를 그대로 타서 클라이언트 코드
-- 변경은 필요 없음(notify_push 4번째 인자만 채워주면 됨).
-- =====================================================
CREATE OR REPLACE FUNCTION send_cert_reminders()
RETURNS void AS $$
DECLARE
  u record;
BEGIN
  FOR u IN
    SELECT p.id FROM profiles p
    WHERE p.reminder_hour = EXTRACT(hour FROM now() AT TIME ZONE 'Asia/Seoul')::int
      AND EXISTS (
        SELECT 1 FROM routine_participants rp
        JOIN routines r ON r.id = rp.routine_id
        WHERE rp.user_id = p.id AND rp.status = 'approved'
          AND r.status = 'active' AND coalesce(r.archived, false) = false
      )
      AND NOT EXISTS (
        SELECT 1 FROM certifications c
        WHERE c.user_id = p.id
          AND (c.created_at AT TIME ZONE 'Asia/Seoul')::date = (now() AT TIME ZONE 'Asia/Seoul')::date
      )
  LOOP
    PERFORM notify_push(u.id, '🔔 오늘의 한끗, 잊지 않으셨죠?', '아직 오늘 인증 전이에요. 지금 한 끗 남겨봐요!', '/youthit-routine/?tab=cert');
  END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- =====================================================
-- [마이그레이션 2026-09-08c] 댓글에 사진 첨부 + 답글(1단계) 기능
-- QA: 인증글 댓글에 사진을 올릴 수 있으면 좋겠다 / 댓글에 답글을 달 수 있으면
-- 좋겠다는 요청 — 인증글 댓글(cert_comments)뿐 아니라 커뮤니티 게시글 댓글
-- (post_comments)에도 동일하게 적용. 답글은 인스타그램처럼 1단계만(답글에 또
-- 답글을 달아도 같은 부모 밑에 나란히 쌓임 — 클라이언트에서 UI로만 제한하고
-- DB 제약으로 깊이를 강제하진 않음).
-- =====================================================
ALTER TABLE cert_comments ADD COLUMN IF NOT EXISTS photo_url text;
ALTER TABLE cert_comments ADD COLUMN IF NOT EXISTS parent_comment_id bigint REFERENCES cert_comments(id) ON DELETE CASCADE;
ALTER TABLE post_comments ADD COLUMN IF NOT EXISTS photo_url text;
ALTER TABLE post_comments ADD COLUMN IF NOT EXISTS parent_comment_id bigint REFERENCES post_comments(id) ON DELETE CASCADE;

-- 인증 댓글 알림 — 답글이면 부모 댓글 작성자에게, 아니면 기존처럼 인증 작성자에게
CREATE OR REPLACE FUNCTION on_cert_comment_push()
RETURNS TRIGGER AS $$
DECLARE
  cert_owner uuid;
  commenter_name text;
  parent_author uuid;
  msg text;
BEGIN
  SELECT name INTO commenter_name FROM profiles WHERE id = NEW.user_id;
  msg := coalesce(commenter_name,'누군가') || ': ' || left(coalesce(NEW.content,''), 40) || CASE WHEN length(coalesce(NEW.content,'')) > 40 THEN '…' ELSE '' END;

  IF NEW.parent_comment_id IS NOT NULL THEN
    SELECT user_id INTO parent_author FROM cert_comments WHERE id = NEW.parent_comment_id;
    IF parent_author IS NOT NULL AND parent_author <> NEW.user_id THEN
      PERFORM notify_push(parent_author, '💬 답글이 달렸어요', msg, '/youthit-routine/?cert=' || NEW.cert_id);
    END IF;
    RETURN NEW;
  END IF;

  SELECT user_id INTO cert_owner FROM certifications WHERE id = NEW.cert_id;
  IF cert_owner IS NULL OR cert_owner = NEW.user_id THEN RETURN NEW; END IF;
  PERFORM notify_push(cert_owner, '💬 댓글이 달렸어요', msg, '/youthit-routine/?cert=' || NEW.cert_id);
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 게시글 댓글 알림 — 답글이면 부모 댓글 작성자에게, 아니면 기존처럼 글 작성자에게
CREATE OR REPLACE FUNCTION on_post_comment_push()
RETURNS TRIGGER AS $$
DECLARE
  post_owner uuid;
  commenter_name text;
  parent_author uuid;
  msg text;
BEGIN
  SELECT name INTO commenter_name FROM profiles WHERE id = NEW.user_id;
  msg := coalesce(commenter_name,'누군가') || ': ' || left(coalesce(NEW.content,''), 40) || CASE WHEN length(coalesce(NEW.content,'')) > 40 THEN '…' ELSE '' END;

  IF NEW.parent_comment_id IS NOT NULL THEN
    SELECT user_id INTO parent_author FROM post_comments WHERE id = NEW.parent_comment_id;
    IF parent_author IS NOT NULL AND parent_author <> NEW.user_id THEN
      PERFORM notify_push(parent_author, '💬 답글이 달렸어요', msg, '/youthit-routine/?post=' || NEW.post_id);
    END IF;
    RETURN NEW;
  END IF;

  SELECT author_id INTO post_owner FROM posts WHERE id = NEW.post_id;
  IF post_owner IS NULL OR post_owner = NEW.user_id THEN RETURN NEW; END IF;
  PERFORM notify_push(post_owner, '💬 내 글에 댓글이 달렸어요', msg, '/youthit-routine/?post=' || NEW.post_id);
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE OR REPLACE FUNCTION on_cert_milestone()
RETURNS TRIGGER AS $$
DECLARE
  cnt int;
  r_title text;
BEGIN
  SELECT count(*) INTO cnt FROM certifications
   WHERE routine_id = NEW.routine_id AND user_id = NEW.user_id;
  IF cnt IN (5, 10, 15, 20) THEN
    SELECT title INTO r_title FROM routines WHERE id = NEW.routine_id;
    PERFORM notify_push(
      NEW.user_id,
      '🎉 ' || cnt || '번째 인증 달성!',
      '"' || coalesce(r_title, '루틴') || '" 꾸준함이 빛나고 있어요. 계속 가봐요!',
      '/youthit-routine/?routine=' || NEW.routine_id
    );
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- =====================================================
-- [마이그레이션 2026-09-09a] 댓글 좋아요(하트) 기능
-- QA: "댓글에 하트를 달수 있으면 좋을것 같아요" — 인증글/커뮤니티 게시글 댓글
-- (답글 포함) 모두에 적용. 기존 cert_likes/post_likes와 동일한
-- (대상 id, user_id) 조인 테이블 패턴, RLS도 그 최신 정책을 그대로 반영
-- =====================================================
CREATE TABLE IF NOT EXISTS cert_comment_likes (
  comment_id  bigint REFERENCES cert_comments(id) ON DELETE CASCADE,
  user_id     uuid   REFERENCES auth.users        ON DELETE CASCADE,
  PRIMARY KEY (comment_id, user_id)
);
ALTER TABLE cert_comment_likes ENABLE ROW LEVEL SECURITY;
-- cert_likes(2026-07-25l)와 동일 기준 — 그 인증글을 볼 수 있는 사람만 댓글 좋아요도 볼 수 있음
CREATE POLICY "ccl_select" ON cert_comment_likes FOR SELECT USING (
  auth.uid() = user_id
  OR EXISTS (
    SELECT 1 FROM cert_comments cm JOIN certifications c ON c.id = cm.cert_id
    WHERE cm.id = cert_comment_likes.comment_id AND (
      c.user_id = auth.uid()
      OR auth.uid() IN (SELECT user_id FROM routine_participants WHERE routine_id = c.routine_id AND status = 'approved')
      OR auth.uid() IN (SELECT created_by FROM routines WHERE id = c.routine_id)
      OR auth.uid() IN (SELECT led_by FROM routines WHERE id = c.routine_id)
    )
  )
  OR is_admin()
);
CREATE POLICY "ccl_insert" ON cert_comment_likes FOR INSERT WITH CHECK (auth.uid() = user_id);
CREATE POLICY "ccl_delete" ON cert_comment_likes FOR DELETE USING (auth.uid() = user_id);

CREATE TABLE IF NOT EXISTS post_comment_likes (
  comment_id  bigint REFERENCES post_comments(id) ON DELETE CASCADE,
  user_id     uuid   REFERENCES auth.users         ON DELETE CASCADE,
  PRIMARY KEY (comment_id, user_id)
);
ALTER TABLE post_comment_likes ENABLE ROW LEVEL SECURITY;
-- post_likes와 동일 기준 — 커뮤니티 게시글은 공개라 로그인한 사람이면 누구나 볼 수 있음
CREATE POLICY "pcl_select" ON post_comment_likes FOR SELECT USING (auth.uid() IS NOT NULL);
CREATE POLICY "pcl_insert" ON post_comment_likes FOR INSERT WITH CHECK (auth.uid() = user_id);
CREATE POLICY "pcl_delete" ON post_comment_likes FOR DELETE USING (auth.uid() = user_id);

-- =====================================================
-- [마이그레이션 2026-09-10a] 같은 루틴 참여자가 인증하면 다른 참여자들에게 알림
-- QA: "같은 루틴하는 사람들의 인증시 알림오면 좋겠음" — 일단 단순하게(참여자별 알림
-- 종류 on/off 설정은 아직 없어서, 켜져 있으면 인증할 때마다 그 루틴의 다른 승인된
-- 참여자 전원에게 바로 감) 시작하고, 참여자 많은 루틴에서 너무 잦다는 피드백이 오면
-- 그때 배치/제한을 추가하기로 함
-- =====================================================
CREATE OR REPLACE FUNCTION on_cert_notify_fellow_participants()
RETURNS TRIGGER AS $$
DECLARE
  certifier_name text;
  r_title text;
  participant_id uuid;
BEGIN
  SELECT name INTO certifier_name FROM profiles WHERE id = NEW.user_id;
  SELECT title INTO r_title FROM routines WHERE id = NEW.routine_id;
  FOR participant_id IN
    SELECT user_id FROM routine_participants
    WHERE routine_id = NEW.routine_id AND status = 'approved' AND user_id <> NEW.user_id
  LOOP
    PERFORM notify_push(
      participant_id,
      '📸 ' || coalesce(certifier_name, '누군가') || '님이 인증했어요',
      '"' || coalesce(r_title, '루틴') || '"에서 함께하는 친구가 오늘 한 끗을 남겼어요!',
      '/youthit-routine/?routine=' || NEW.routine_id
    );
  END LOOP;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS trg_cert_notify_fellow_push ON certifications;
CREATE TRIGGER trg_cert_notify_fellow_push
  AFTER INSERT ON certifications
  FOR EACH ROW EXECUTE FUNCTION on_cert_notify_fellow_participants();

-- =====================================================
-- [마이그레이션 2026-09-10b] 비로그인 둘러보기 (홈/커뮤니티만 공개)
-- QA(관리자): "로그인 하지 않아도 홈화면이 보이면 좋겠음. 커뮤니티는 콘텐츠까지."
-- 2026-07-25b에서 "비로그인 전체 조회 차단(보안 긴급 수정)"으로 routines/posts 등을
-- auth.uid() IS NOT NULL로 막았던 조치는 그대로 두고(제거하지 않음), 그 위에 새로운
-- 공개 정책을 추가하는 방식으로만 진행 — Postgres RLS는 같은 명령(SELECT)에 여러
-- permissive 정책이 있으면 OR로 합쳐지므로, 기존 정책을 안 건드리고도 비로그인 접근을
-- 열 수 있음. profiles 테이블 자체(실명/생년월일/전화번호/지역/서류 URL 등 미성년자
-- 개인정보 포함)는 절대 공개하지 않고, 화면 표시용 닉네임만 담은 별도 뷰로 우회.
-- routine_participants(신청 메모/거절 사유 등)도 원본은 그대로 잠그고, "참여 인원 수"
-- 집계만 별도 뷰로 공개. certifications(인증 사진/내용)는 이번 범위에서 전혀 안 건드림
-- — 참여자만 볼 수 있는 상태 그대로 유지
-- =====================================================
CREATE OR REPLACE VIEW profiles_public AS SELECT id, name FROM profiles;
GRANT SELECT ON profiles_public TO anon, authenticated;

CREATE OR REPLACE VIEW routine_people_count AS
  SELECT routine_id, count(*)::int AS people
  FROM routine_participants
  WHERE status = 'approved'
  GROUP BY routine_id;
GRANT SELECT ON routine_people_count TO anon, authenticated;

CREATE POLICY "routines_select_public" ON routines FOR SELECT USING (true);
CREATE POLICY "posts_select_public" ON posts FOR SELECT USING (true);
CREATE POLICY "pc_select_public" ON post_comments FOR SELECT USING (true);
CREATE POLICY "pl_select_public" ON post_likes FOR SELECT USING (true);

-- =====================================================
-- [마이그레이션 2026-09-16a] 끗짱에게 보내는 편지에 사진 첨부
-- QA: "끗짱님께 보내는 편지에 사진을 올릴수있었으면 좋겠어요!" — letters 테이블에
-- 사진 URL 컬럼만 추가(letters_select/insert/update 정책은 이미 content 컬럼과
-- 동일한 기준으로 걸려있어서 그대로 재사용 — 별도 정책 변경 불필요)
-- =====================================================
ALTER TABLE letters ADD COLUMN IF NOT EXISTS photo_url text;

-- =====================================================
-- [마이그레이션 2026-09-17a] 후기 나다움 중복 지급 방지
-- QA: "후기를 작성하고, 삭제 후에 다시 작성 했을 때 포인트가 또 지급되었다"
-- 원인: award_review_nadaeum()이 "이미 지급했는지"를 posts 테이블에 그 루틴의 리뷰
-- 글이 남아있는지로 판단하고 있었음 — 후기를 삭제하면 그 행이 사라지므로, 다시 작성하면
-- prior_count가 다시 0이 되어 나다움이 또 지급됨. 삭제해도 남는 지급 이력(nadaeum_log)을
-- 기준으로 판단하도록 바꾸고, 동시 요청(레이스 컨디션)에도 안전하도록 부분 유니크
-- 인덱스로 DB 레벨에서 "루틴당 1회"를 직접 강제(댓글 나다움처럼 nadaeum_log를
-- 근거로 삼는 방식과 통일 — 댓글은 하루 상한이라 유니크 제약까진 필요 없었음)
-- =====================================================
ALTER TABLE nadaeum_log ADD COLUMN IF NOT EXISTS routine_id bigint REFERENCES routines(id);

CREATE UNIQUE INDEX IF NOT EXISTS nadaeum_log_review_once_per_routine
  ON nadaeum_log (user_id, routine_id)
  WHERE reason = '후기 작성';

CREATE OR REPLACE FUNCTION award_review_nadaeum() RETURNS TRIGGER AS $$
DECLARE inserted_id bigint;
BEGIN
  IF NEW.type <> 'review' OR NEW.routine_id IS NULL THEN RETURN NEW; END IF;
  INSERT INTO nadaeum_log(user_id, amount, reason, routine_id)
  VALUES (NEW.author_id, 30, '후기 작성', NEW.routine_id)
  ON CONFLICT (user_id, routine_id) WHERE reason = '후기 작성' DO NOTHING
  RETURNING id INTO inserted_id;
  IF inserted_id IS NOT NULL THEN
    PERFORM _mark_nadaeum_trusted();
    UPDATE profiles SET nadaeum = nadaeum + 30 WHERE id = NEW.author_id;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- =====================================================
-- [마이그레이션 2026-09-17b] 다른 루틴 인증 사진 미리보기(썸네일만) 공개
-- QA: "다른 루틴게시글도 볼 수 있으면 좋겠다 - 단, 게시물 썸네일까지는 가능하지만,
-- 게시물 클릭하여 내용은 볼 수 없도록." — 인증 사진만 따로 공개하는 전용 뷰를 추가.
-- 소감(content)·좋아요·댓글은 이 뷰에 아예 담지 않아 노출되지 않고, certifications
-- 테이블 자체의 RLS(참여자·담당 끗짱·관리자만 전체 내용 조회 가능, 2026-07-25k)는
-- 그대로 유지 — 상세 화면(openCertFeedDetail 등)은 여전히 참여자만 실제로 열람 가능함.
-- 로그인 안 한 방문자에게까지 열 필요는 없다고 판단해 anon에는 권한을 안 줌
-- (profiles_public/routine_people_count와 달리 authenticated만 허용).
-- =====================================================
CREATE OR REPLACE VIEW certifications_public AS
  SELECT id, routine_id, user_id, photo_url, photo_urls, created_at
  FROM certifications;
GRANT SELECT ON certifications_public TO authenticated;

-- =====================================================
-- [마이그레이션 2026-09-21a] 프로필 사진 기능 신설
-- 요청: "유스보이스 프로필 사진을 변경했는데 반영이 안 되네" → 확인해보니 이 앱엔
-- 다른 사람에게 보이는 프로필 사진 기능 자체가 없었음(MY탭 아바타는 로컬 기기에만
-- 저장, 서버 미전송) — 청소년 포함 전체 계정에 실제로 동작하는 프로필 사진 기능을
-- 새로 만듦. 본인 또는 관리자만 변경 가능(기존 profiles_update/profiles_admin_update
-- 정책이 auth.uid()=id / is_admin()으로 이미 그렇게 되어 있어 정책 추가 불필요).
-- 비로그인 방문자에겐 안 보이게(청소년 얼굴 사진이 인터넷에 그대로 노출되는 것을
-- 막기 위해) profiles_public 뷰에는 avatar_url을 넣지 않음 — 로그인 사용자만 볼 수
-- 있는 profiles 테이블 select(auth.uid() IS NOT NULL)에서만 노출.
-- =====================================================
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS avatar_url text;

INSERT INTO storage.buckets (id, name, public)
VALUES ('avatars', 'avatars', true)
ON CONFLICT (id) DO NOTHING;

-- 본인 폴더(자기 uid 경로)에만 업로드 가능, 관리자는 다른 사람 폴더에도 업로드 가능
-- (admin.html에서 다른 계정 사진을 대신 바꿔줄 때 필요) — 조회는 공개 버킷이라 전체 허용
DROP POLICY IF EXISTS "avatars_insert" ON storage.objects;
CREATE POLICY "avatars_insert" ON storage.objects FOR INSERT WITH CHECK (
  bucket_id = 'avatars' AND (auth.uid()::text = (storage.foldername(name))[1] OR is_admin())
);
DROP POLICY IF EXISTS "avatars_select_all" ON storage.objects;
CREATE POLICY "avatars_select_all" ON storage.objects FOR SELECT USING (
  bucket_id = 'avatars'
);

-- =====================================================
-- [마이그레이션 2026-09-22a] 댓글 수정 기능
-- QA: "댓글도 수정할 수 있도록 해줘" — cert_comments/post_comments엔 지금까지
-- select/insert/delete 정책만 있고 update 정책이 아예 없어서, 클라이언트에서
-- update()를 호출해도 RLS에 막혀 조용히 0건 반영으로 끝났음. 삭제(cc_delete/pc_delete)는
-- 관리자도 가능하지만, 수정은 본인 글만 가능하도록 제한(다른 사람 말을 관리자가
-- 바꿔치기하면 오해 소지가 있어서 삭제와 다르게 둠)
-- =====================================================
CREATE POLICY "cc_update" ON cert_comments FOR UPDATE USING (auth.uid() = user_id);
CREATE POLICY "pc_update" ON post_comments FOR UPDATE USING (auth.uid() = user_id);

-- [마이그레이션 2026-09-23a] 배너 글씨 색상 선택 기능
-- QA: "배너 글씨 색상을 변경할 수 있도록 해줘" — 배너에 밝은 색 이미지를 넣으면
-- 지금까지는 항상 흰 글씨라 가독성이 떨어졌음. 관리자가 흰색/검정 중 고를 수 있게 함.
-- =====================================================
ALTER TABLE banners ADD COLUMN IF NOT EXISTS text_color text NOT NULL DEFAULT 'white'
  CHECK (text_color IN ('white', 'dark'));

-- [마이그레이션 2026-10-14a] 공지 숨기기
-- QA: "숨기기나 취소버튼이 있으면 좋겠어" — 공지를 지우지 않고 잠깐 내려둘 수 있게 함.
-- 숨긴 글은 작성자와 관리자에게만 보이고(일반 사용자·비로그인에겐 안 보임), 언제든 다시
-- 보이게 할 수 있음. 클라이언트에서 걸러내는 건 API를 직접 부르면 뚫리므로 SELECT 정책으로 막음.
-- 기존 SELECT 정책이 둘(posts_select: 로그인 사용자, posts_select_public: 비로그인 포함)
-- 있어서 둘 다 지우고 하나로 합침 — 둘 중 하나라도 남으면 OR로 합쳐져 숨김이 뚫림
-- =====================================================
ALTER TABLE posts ADD COLUMN IF NOT EXISTS hidden boolean NOT NULL DEFAULT false;

DROP POLICY IF EXISTS "posts_select" ON posts;
DROP POLICY IF EXISTS "posts_select_public" ON posts;
CREATE POLICY "posts_select" ON posts FOR SELECT
  USING (hidden = false OR auth.uid() = author_id OR is_admin());

-- [마이그레이션 2026-10-14b] 홈 공지(notices) 신설
-- QA: "한끗독서처럼 공지 내용을 작성할 수 있으면 좋겠어" — 배너(짧은 제목+링크)와 별개로,
-- 운영진이 제목·본문·보이는 기간을 적어 올리면 청소년과 끗짱의 홈 맨 위에 「📢 공지」 한 줄로 보이고
-- 누르면 본문이 열리는 공지. 커뮤니티의 「공지」 글(posts.type='notice')과는 별개로 둠.
--   · ends_at이 비어 있으면 내릴 때까지 계속 보임. 지난 공지는 일반 회원에게 안 보임
--   · 읽었는지는 각자 폰(localStorage)에만 적음 — 서버는 모름
--   · 푸시는 올릴 때 체크했을 때만 scheduled_notifications(target='all')에 넣음
-- 읽기: 로그인한 회원(지금 보이는 공지만) / 쓰기·고치기·내리기: 관리자만
-- =====================================================
CREATE TABLE IF NOT EXISTS notices (
  id         bigint PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  title      text NOT NULL CHECK (char_length(btrim(title)) BETWEEN 1 AND 80),
  body       text NOT NULL CHECK (char_length(btrim(body)) BETWEEN 1 AND 2000),
  starts_at  timestamptz NOT NULL DEFAULT now(),
  ends_at    timestamptz,
  created_by uuid REFERENCES auth.users ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS notices_active_idx ON notices (starts_at DESC);

ALTER TABLE notices ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS notices_read ON notices;
CREATE POLICY notices_read ON notices FOR SELECT TO authenticated
  USING (is_admin() OR (starts_at <= now() AND (ends_at IS NULL OR ends_at > now())));

DROP POLICY IF EXISTS notices_admin ON notices;
CREATE POLICY notices_admin ON notices FOR ALL TO authenticated
  USING (is_admin()) WITH CHECK (is_admin());

NOTIFY pgrst, 'reload schema';

-- [마이그레이션 2026-10-14c] 루틴 참여인원·완주율을 청소년만으로 셈
-- QA: "루틴 참여인원과 완주인원, 완주율에는 끗짱은 안 들어가면 좋겠어. 청소년으로만!"
-- 승인된 참여자에 끗짱(체험 참여 등)이 섞여 있으면 인원·완주율이 부풀거나 왜곡됐음.
--   · youth_ids: 앱이 "이 참여자가 청소년인가"만 알 수 있게 청소년 id만 내보내는 뷰(로그인 회원만).
--     profiles_public에 role을 붙이면 비로그인에게도 역할이 보여서 따로 둠
--   · routine_people_count: 비로그인 홈에서 쓰는 참여인원 "수" 뷰도 청소년만 세도록 교체
-- =====================================================
CREATE OR REPLACE VIEW youth_ids AS
  SELECT id FROM profiles WHERE role = 'youth';
GRANT SELECT ON youth_ids TO authenticated;

CREATE OR REPLACE VIEW routine_people_count AS
  SELECT rp.routine_id, count(*)::int AS people
  FROM routine_participants rp
  JOIN profiles p ON p.id = rp.user_id
  WHERE rp.status = 'approved' AND p.role = 'youth'
  GROUP BY rp.routine_id;
GRANT SELECT ON routine_people_count TO anon, authenticated;

-- [마이그레이션 2026-10-14d] 담당 끗짱은 자기 루틴 참여인원에서 제외
-- QA: 나다움 포착 루틴이 청소년 기준으로 세도 17명 — 담당 끗짱(YV 민지)의 계정 역할이 youth라
-- 역할로는 못 걸러짐. 각 루틴의 담당 끗짱(routines.led_by)은 그 루틴 인원에서 빼도록
-- 비로그인 홈이 쓰는 routine_people_count 뷰를 다시 교체(앱·관리자는 코드에서 같은 기준으로 계산)
-- =====================================================
CREATE OR REPLACE VIEW routine_people_count AS
  SELECT rp.routine_id, count(*)::int AS people
  FROM routine_participants rp
  JOIN profiles p ON p.id = rp.user_id
  JOIN routines r ON r.id = rp.routine_id
  WHERE rp.status = 'approved' AND p.role = 'youth'
    AND rp.user_id IS DISTINCT FROM r.led_by
  GROUP BY rp.routine_id;
GRANT SELECT ON routine_people_count TO anon, authenticated;

-- [마이그레이션 2026-10-14e] 통계 제외 계정 표시(profiles.exclude_from_stats)
-- QA: 담당 끗짱(YV 민지)이 청소년 시점으로 참여해 보는 별도 청소년 계정(33ba98df…)이 있어서
-- 역할(role)로도 담당자(led_by)로도 못 걸러져 나다움 포착 루틴이 17명(기대 16명)으로 나왔음.
-- 관리자가 청소년 탭에서 계정마다 켜고 끄는 "통계 제외" 표시를 두고, 표시된 계정은 앱·관리자의
-- 루틴 참여인원·완주 인원·완주율에서 빠짐(계정 자체는 그대로 청소년으로 참여·인증 가능).
--   · youth_ids / routine_people_count 뷰에 같은 조건을 넣어 앱(로그인·비로그인)도 일관되게 맞춤
--   · 본인이 임의로 켜고 끄지 못하도록 관리자만 변경 가능한 가드 트리거를 둠(가입 시 INSERT 포함)
-- =====================================================
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS exclude_from_stats boolean NOT NULL DEFAULT false;

CREATE OR REPLACE FUNCTION guard_exclude_from_stats() RETURNS TRIGGER AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.exclude_from_stats AND NOT is_admin() THEN
      RAISE EXCEPTION '통계 제외 표시는 관리자만 바꿀 수 있어요';
    END IF;
  ELSIF NEW.exclude_from_stats IS DISTINCT FROM OLD.exclude_from_stats AND NOT is_admin() THEN
    RAISE EXCEPTION '통계 제외 표시는 관리자만 바꿀 수 있어요';
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_guard_exclude_from_stats ON profiles;
CREATE TRIGGER trg_guard_exclude_from_stats BEFORE INSERT OR UPDATE ON profiles
  FOR EACH ROW EXECUTE FUNCTION guard_exclude_from_stats();

CREATE OR REPLACE VIEW youth_ids AS
  SELECT id FROM profiles WHERE role = 'youth' AND NOT exclude_from_stats;
GRANT SELECT ON youth_ids TO authenticated;

CREATE OR REPLACE VIEW routine_people_count AS
  SELECT rp.routine_id, count(*)::int AS people
  FROM routine_participants rp
  JOIN profiles p ON p.id = rp.user_id
  JOIN routines r ON r.id = rp.routine_id
  WHERE rp.status = 'approved' AND p.role = 'youth' AND NOT p.exclude_from_stats
    AND rp.user_id IS DISTINCT FROM r.led_by
  GROUP BY rp.routine_id;
GRANT SELECT ON routine_people_count TO anon, authenticated;


-- [마이그레이션 2026-10-15a] 참관(observer) 역할 신설
-- 요청: 학교밖센터와 협업할 때 센터 담당자가 참관으로 들어오는데 줄 역할이 없음 →
--   · 회원가입에서 '참관'을 고르면 관리자 승인 후 사용(끗짱과 같은 승인 절차 — 승인 상태 컬럼은
--     kkutjjang_status를 그대로 재사용, 참관에도 쓰이니 이름이 다소 어색하지만 가드·승인 UI 재사용 이득이 큼)
--   · 관리자가 계정마다 볼 수 있는 루틴을 지정(routine_observers) — 그 루틴의 인증 사진·소감·댓글·
--     좋아요만 읽고, 댓글·좋아요는 남길 수 있음. 인증·글쓰기·루틴 신청은 DB에서 막음
--   · 외부 기관 담당자가 들어오므로 다른 회원의 실명·휴대폰·생년월일(profiles), 신청 각오(routine_participants),
--     다른 루틴 인증 썸네일(certifications_public), 인증 사진 목록 조회(storage)도 참관자에겐 막음
-- =====================================================

-- 1) 역할 값 — 기존 role CHECK(이름 불명)를 찾아 지우고 observer 포함해서 다시 만듦
DO $$
DECLARE c text;
BEGIN
  FOR c IN SELECT conname FROM pg_constraint
           WHERE conrelid = 'public.profiles'::regclass AND contype = 'c'
             AND pg_get_constraintdef(oid) ILIKE '%role%youth%'
  LOOP
    EXECUTE format('ALTER TABLE public.profiles DROP CONSTRAINT %I', c);
  END LOOP;
END $$;
ALTER TABLE profiles ADD CONSTRAINT profiles_role_check CHECK (role IN ('youth', 'kkutjjang', 'observer'));

-- 2) 가입 트리거 — 역할 화이트리스트, 참관은 항상 승인 대기(자동승인 없음)
CREATE OR REPLACE FUNCTION handle_new_user()
RETURNS TRIGGER AS $$
DECLARE v_role text;
BEGIN
  v_role := CASE WHEN NEW.raw_user_meta_data->>'role' IN ('kkutjjang', 'observer')
                 THEN NEW.raw_user_meta_data->>'role' ELSE 'youth' END;
  INSERT INTO profiles (id, name, role, real_name, birth_date, phone, region_sido, region_sigugun, school_status, kkutjjang_status, privacy_agreed_at, marketing_agreed)
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data->>'name', NEW.raw_user_meta_data->>'full_name', '익명'),
    v_role,
    NEW.raw_user_meta_data->>'real_name',
    NULLIF(NEW.raw_user_meta_data->>'birth_date','')::date,
    NEW.raw_user_meta_data->>'phone',
    NEW.raw_user_meta_data->>'region_sido',
    NEW.raw_user_meta_data->>'region_sigugun',
    NEW.raw_user_meta_data->>'school_status',
    CASE
      WHEN v_role = 'youth' THEN 'none'
      WHEN v_role = 'observer' THEN 'pending'
      WHEN NEW.email IN ('dev@youthvoice.or.kr','yv@youthvoice.or.kr') THEN 'approved'
      WHEN (now() AT TIME ZONE 'Asia/Seoul')::date = DATE '2026-09-21' THEN 'approved'
      ELSE 'pending'
    END,
    CASE WHEN NULLIF(NEW.raw_user_meta_data->>'birth_date','') IS NOT NULL THEN now() ELSE NULL END,
    COALESCE((NEW.raw_user_meta_data->>'marketing_agreed')::boolean, false)
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 3) 참관자가 볼 수 있는 루틴(관리자만 지정)
CREATE TABLE IF NOT EXISTS routine_observers (
  routine_id bigint NOT NULL REFERENCES routines(id) ON DELETE CASCADE,
  user_id    uuid   NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (routine_id, user_id)
);
ALTER TABLE routine_observers ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "ro_select" ON routine_observers;
CREATE POLICY "ro_select" ON routine_observers FOR SELECT USING (auth.uid() = user_id OR is_admin());
DROP POLICY IF EXISTS "ro_admin_write" ON routine_observers;
CREATE POLICY "ro_admin_write" ON routine_observers FOR ALL USING (is_admin()) WITH CHECK (is_admin());

-- 4) 헬퍼 — RLS 안에서 쓰므로 SECURITY DEFINER(profiles RLS와 순환하지 않게)
CREATE OR REPLACE FUNCTION is_observer() RETURNS boolean AS $$
  SELECT EXISTS (SELECT 1 FROM profiles WHERE id = auth.uid() AND role = 'observer');
$$ LANGUAGE sql STABLE SECURITY DEFINER;

-- 승인된 참관자가, 지정받은 루틴에 한해 true
CREATE OR REPLACE FUNCTION can_observe(rid bigint) RETURNS boolean AS $$
  SELECT EXISTS (
    SELECT 1 FROM routine_observers ro JOIN profiles p ON p.id = ro.user_id
    WHERE ro.routine_id = rid AND ro.user_id = auth.uid()
      AND p.role = 'observer' AND p.kkutjjang_status = 'approved'
  );
$$ LANGUAGE sql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION can_observe_cert(cid bigint) RETURNS boolean AS $$
  SELECT can_observe((SELECT routine_id FROM certifications WHERE id = cid));
$$ LANGUAGE sql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION can_observe_cert_comment(cmid bigint) RETURNS boolean AS $$
  SELECT can_observe((SELECT c.routine_id FROM cert_comments cm JOIN certifications c ON c.id = cm.cert_id WHERE cm.id = cmid));
$$ LANGUAGE sql STABLE SECURITY DEFINER;

-- 5) 읽기 — 인증·좋아요·댓글·댓글좋아요에 "지정받은 참관자" 추가
DROP POLICY IF EXISTS "cert_select" ON certifications;
CREATE POLICY "cert_select" ON certifications FOR SELECT USING (
  auth.uid() = user_id
  OR auth.uid() IN (SELECT user_id FROM routine_participants WHERE routine_id = certifications.routine_id AND status = 'approved')
  OR auth.uid() IN (SELECT created_by FROM routines WHERE id = certifications.routine_id)
  OR auth.uid() IN (SELECT led_by FROM routines WHERE id = certifications.routine_id)
  OR can_observe(routine_id)
  OR is_admin()
);
DROP POLICY IF EXISTS "cl_select" ON cert_likes;
CREATE POLICY "cl_select" ON cert_likes FOR SELECT USING (
  auth.uid() = user_id
  OR EXISTS (
    SELECT 1 FROM certifications c WHERE c.id = cert_likes.cert_id AND (
      c.user_id = auth.uid()
      OR auth.uid() IN (SELECT user_id FROM routine_participants WHERE routine_id = c.routine_id AND status = 'approved')
      OR auth.uid() IN (SELECT created_by FROM routines WHERE id = c.routine_id)
      OR auth.uid() IN (SELECT led_by FROM routines WHERE id = c.routine_id)
      OR can_observe(c.routine_id)
    )
  )
  OR is_admin()
);
DROP POLICY IF EXISTS "cc_select" ON cert_comments;
CREATE POLICY "cc_select" ON cert_comments FOR SELECT USING (
  auth.uid() = user_id
  OR EXISTS (
    SELECT 1 FROM certifications c WHERE c.id = cert_comments.cert_id AND (
      c.user_id = auth.uid()
      OR auth.uid() IN (SELECT user_id FROM routine_participants WHERE routine_id = c.routine_id AND status = 'approved')
      OR auth.uid() IN (SELECT created_by FROM routines WHERE id = c.routine_id)
      OR auth.uid() IN (SELECT led_by FROM routines WHERE id = c.routine_id)
      OR can_observe(c.routine_id)
    )
  )
  OR is_admin()
);
DROP POLICY IF EXISTS "ccl_select" ON cert_comment_likes;
CREATE POLICY "ccl_select" ON cert_comment_likes FOR SELECT USING (
  auth.uid() = user_id
  OR EXISTS (
    SELECT 1 FROM cert_comments cm JOIN certifications c ON c.id = cm.cert_id
    WHERE cm.id = cert_comment_likes.comment_id AND (
      c.user_id = auth.uid()
      OR auth.uid() IN (SELECT user_id FROM routine_participants WHERE routine_id = c.routine_id AND status = 'approved')
      OR auth.uid() IN (SELECT created_by FROM routines WHERE id = c.routine_id)
      OR auth.uid() IN (SELECT led_by FROM routines WHERE id = c.routine_id)
      OR can_observe(c.routine_id)
    )
  )
  OR is_admin()
);

-- 6) 쓰기 — 인증글 좋아요·댓글·댓글좋아요는 참관자가 "지정받은 루틴"에만, 커뮤니티 글쓰기는 참관자 불가
--    (기존 insert 정책은 본인 id만 확인해서, 참관자가 REST로 아무 인증글에나 댓글을 달 수 있었을 것)
DROP POLICY IF EXISTS "cl_insert" ON cert_likes;
CREATE POLICY "cl_insert" ON cert_likes FOR INSERT WITH CHECK (
  auth.uid() = user_id AND (NOT is_observer() OR can_observe_cert(cert_id))
);
DROP POLICY IF EXISTS "cc_insert" ON cert_comments;
CREATE POLICY "cc_insert" ON cert_comments FOR INSERT WITH CHECK (
  auth.uid() = user_id AND (NOT is_observer() OR can_observe_cert(cert_id))
);
DROP POLICY IF EXISTS "ccl_insert" ON cert_comment_likes;
CREATE POLICY "ccl_insert" ON cert_comment_likes FOR INSERT WITH CHECK (
  auth.uid() = user_id AND (NOT is_observer() OR can_observe_cert_comment(comment_id))
);
DROP POLICY IF EXISTS "posts_insert" ON posts;
CREATE POLICY "posts_insert" ON posts FOR INSERT WITH CHECK (auth.uid() = author_id AND NOT is_observer());

-- 7) 개인정보 — 참관자는 본인 프로필만, 참여 신청 기록은 지정받은 루틴만 읽음
--    (이름은 profiles_public, 프로필 사진은 아래 profile_avatars 뷰로 계속 보임)
DROP POLICY IF EXISTS "profiles_select" ON profiles;
CREATE POLICY "profiles_select" ON profiles FOR SELECT
  USING (auth.uid() IS NOT NULL AND (NOT (SELECT is_observer()) OR id = auth.uid()));
DROP POLICY IF EXISTS "rp_select" ON routine_participants;
CREATE POLICY "rp_select" ON routine_participants FOR SELECT
  USING (auth.uid() IS NOT NULL AND (NOT (SELECT is_observer()) OR user_id = auth.uid() OR can_observe(routine_id)));

CREATE OR REPLACE VIEW profile_avatars AS
  SELECT id, avatar_url FROM profiles WHERE avatar_url IS NOT NULL;
GRANT SELECT ON profile_avatars TO authenticated;

-- 8) 다른 루틴 인증 썸네일 뷰와 인증 사진 파일 목록 조회 — 참관자는 지정받은 루틴만
--    (버킷은 공개라 URL을 알면 열리지만, URL은 읽을 수 있는 인증글에서만 얻을 수 있음)
CREATE OR REPLACE VIEW certifications_public AS
  SELECT id, routine_id, user_id, photo_url, photo_urls, created_at
  FROM certifications
  WHERE NOT is_observer() OR can_observe(routine_id);
GRANT SELECT ON certifications_public TO authenticated;
DROP POLICY IF EXISTS "cert_photos_select_all" ON storage.objects;
CREATE POLICY "cert_photos_select_all" ON storage.objects FOR SELECT USING (
  bucket_id = 'cert-photos' AND NOT public.is_observer()
);

-- 9) 루틴 참여 신청은 참관 계정도 못 함
CREATE OR REPLACE FUNCTION guard_participant_apply() RETURNS TRIGGER AS $$
DECLARE
  u_role text; u_verify text; r_elig text; r_start date; r_end date;
  r_is_free boolean; r_status text;
BEGIN
  SELECT role, verify_status INTO u_role, u_verify FROM profiles WHERE id = NEW.user_id;
  IF u_role IN ('kkutjjang', 'observer') THEN
    RAISE EXCEPTION '끗짱·참관 계정은 루틴에 참여 신청할 수 없어요';
  END IF;
  SELECT eligibility, recruit_start_date, recruit_end_date, is_free, status
    INTO r_elig, r_start, r_end, r_is_free, r_status FROM routines WHERE id = NEW.routine_id;
  IF r_elig = 'out_of_school' AND COALESCE(u_verify,'none') <> 'approved' THEN
    RAISE EXCEPTION '학교밖청소년 확인서 승인 후 신청할 수 있어요';
  END IF;
  IF r_is_free THEN
    IF r_status IN ('done','cancelled') THEN
      RAISE EXCEPTION '이 루틴은 더 이상 신청할 수 없어요';
    END IF;
    IF NEW.duration_days IS NULL OR NEW.duration_days NOT IN (5,15,30,66,100) THEN
      RAISE EXCEPTION '참여 기간을 선택해주세요';
    END IF;
  ELSE
    IF r_start IS NOT NULL AND CURRENT_DATE < r_start THEN
      RAISE EXCEPTION '아직 모집 시작 전이에요';
    END IF;
    IF r_end IS NOT NULL AND CURRENT_DATE > r_end THEN
      RAISE EXCEPTION '모집이 마감됐어요';
    END IF;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 10) 승인 알림 문구를 역할에 맞게
CREATE OR REPLACE FUNCTION on_kkutjjang_status_notify()
RETURNS TRIGGER AS $$
BEGIN
  IF NEW.kkutjjang_status IS DISTINCT FROM OLD.kkutjjang_status AND NEW.kkutjjang_status = 'approved' THEN
    IF NEW.role = 'observer' THEN
      PERFORM notify_push(NEW.id, '참관 가입이 승인됐어요! 🎉', '이제 초대된 루틴을 볼 수 있어요.');
    ELSE
      PERFORM notify_push(NEW.id, '끗짱 가입이 승인됐어요! 🎉', '이제 루틴을 배정받아 활동할 수 있어요.');
    END IF;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 11) 참관자는 댓글을 달아도 나다움(포인트)이 쌓이지 않음
CREATE OR REPLACE FUNCTION award_comment_nadaeum() RETURNS TRIGGER AS $$
DECLARE today_count int;
BEGIN
  IF EXISTS (SELECT 1 FROM profiles WHERE id = NEW.user_id AND role = 'observer') THEN
    RETURN NEW;
  END IF;
  SELECT count(*) INTO today_count FROM nadaeum_log
   WHERE user_id = NEW.user_id AND reason = '댓글 작성' AND created_at >= date_trunc('day', now());
  IF today_count < 5 THEN
    PERFORM _mark_nadaeum_trusted();
    UPDATE profiles SET nadaeum = nadaeum + 1 WHERE id = NEW.user_id;
    INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (NEW.user_id, 1, '댓글 작성');
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

NOTIFY pgrst, 'reload schema';

-- [마이그레이션 2026-10-17a] 관리자 계정도 인증·댓글·새 글·참여 신청 알림을 받음
-- 요청: "관리자계정은 루틴 인증글, 댓글 등 알림을 받으면 좋겠어서" — 지금까지 알림은 당사자(글 작성자·
-- 같은 루틴 참여자)에게만 갔고, 운영진은 앱을 열어봐야 새 활동을 알 수 있었음.
--   · 받는 사람: 관리자(is_admin()과 같은 이메일 2개) 전원. 본인이 한 행동은 제외하고, 이미 다른 알림을
--     받는 입장(글 주인·부모 댓글 작성자·같은 루틴 승인 참여자)이면 중복으로 보내지 않음
--   · 받는 일: 새 인증글 / 댓글·답글(인증글·커뮤니티 글) / 커뮤니티 새 글 / 루틴 참여 신청(승인 대기)
--   · 방식: notify_push() 그대로 — 알림함 기록 + 푸시(건마다). 관리자 기기에서 알림 설정이 켜져 있어야 푸시가 옴
--   · 알림 실패가 인증·댓글 등록을 막지 않도록 notify_admins 안에서 예외를 삼킴
--   · 관리자 이메일 목록은 is_admin()·앱 ADMINS와 같은 값이라 관리자를 추가할 땐 함께 고쳐야 함
-- =====================================================
CREATE OR REPLACE FUNCTION admin_user_ids() RETURNS SETOF uuid AS $$
  SELECT id FROM auth.users WHERE email IN ('dev@youthvoice.or.kr', 'yv@youthvoice.or.kr');
$$ LANGUAGE sql STABLE SECURITY DEFINER;
REVOKE EXECUTE ON FUNCTION admin_user_ids() FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION admin_user_ids() FROM authenticated;
REVOKE EXECUTE ON FUNCTION admin_user_ids() FROM anon;

CREATE OR REPLACE FUNCTION notify_admins(a_title text, a_body text, a_url text, skip_ids uuid[] DEFAULT '{}')
RETURNS void AS $$
DECLARE aid uuid;
BEGIN
  FOR aid IN SELECT admin_user_ids() LOOP
    IF NOT coalesce(aid = ANY(skip_ids), false) THEN
      BEGIN
        PERFORM notify_push(aid, a_title, a_body, a_url);
      EXCEPTION WHEN OTHERS THEN
        RAISE WARNING 'notify_admins 실패(무시): %', SQLERRM;
      END;
    END IF;
  END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
REVOKE EXECUTE ON FUNCTION notify_admins(text, text, text, uuid[]) FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION notify_admins(text, text, text, uuid[]) FROM authenticated;
REVOKE EXECUTE ON FUNCTION notify_admins(text, text, text, uuid[]) FROM anon;

-- 새 인증글 — 작성자 본인과, 이미 "함께하는 친구가 인증했어요"를 받는 승인 참여자는 제외
CREATE OR REPLACE FUNCTION on_cert_notify_admins() RETURNS TRIGGER AS $$
DECLARE who text; r_title text; skip uuid[];
BEGIN
  SELECT name INTO who FROM profiles WHERE id = NEW.user_id;
  SELECT title INTO r_title FROM routines WHERE id = NEW.routine_id;
  SELECT coalesce(array_agg(user_id), '{}') INTO skip
    FROM routine_participants WHERE routine_id = NEW.routine_id AND status = 'approved';
  PERFORM notify_admins(
    '📸 ' || coalesce(who, '누군가') || '님이 인증했어요',
    '"' || coalesce(r_title, '루틴') || '" · ' || left(coalesce(NEW.content, ''), 40),
    '/youthit-routine/?cert=' || NEW.id,
    skip || NEW.user_id
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_cert_notify_admins ON certifications;
CREATE TRIGGER trg_cert_notify_admins AFTER INSERT ON certifications
  FOR EACH ROW EXECUTE FUNCTION on_cert_notify_admins();

-- 인증글 댓글·답글 — 기존 알림을 받는 사람(답글이면 부모 댓글 작성자, 아니면 인증글 주인)은 제외
CREATE OR REPLACE FUNCTION on_cert_comment_notify_admins() RETURNS TRIGGER AS $$
DECLARE who text; cert_owner uuid; parent_author uuid; r_title text; skip uuid[];
BEGIN
  SELECT name INTO who FROM profiles WHERE id = NEW.user_id;
  SELECT c.user_id, r.title INTO cert_owner, r_title
    FROM certifications c LEFT JOIN routines r ON r.id = c.routine_id WHERE c.id = NEW.cert_id;
  IF NEW.parent_comment_id IS NOT NULL THEN
    SELECT user_id INTO parent_author FROM cert_comments WHERE id = NEW.parent_comment_id;
    skip := ARRAY[NEW.user_id, parent_author];
  ELSE
    skip := ARRAY[NEW.user_id, cert_owner];
  END IF;
  PERFORM notify_admins(
    CASE WHEN NEW.parent_comment_id IS NOT NULL THEN '💬 답글 · ' ELSE '💬 댓글 · ' END || coalesce(r_title, '루틴'),
    coalesce(who, '누군가') || ': ' || left(coalesce(NEW.content, ''), 40),
    '/youthit-routine/?cert=' || NEW.cert_id,
    skip
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_cert_comment_notify_admins ON cert_comments;
CREATE TRIGGER trg_cert_comment_notify_admins AFTER INSERT ON cert_comments
  FOR EACH ROW EXECUTE FUNCTION on_cert_comment_notify_admins();

-- 커뮤니티 글 댓글·답글 — 같은 기준
CREATE OR REPLACE FUNCTION on_post_comment_notify_admins() RETURNS TRIGGER AS $$
DECLARE who text; post_owner uuid; parent_author uuid; skip uuid[];
BEGIN
  SELECT name INTO who FROM profiles WHERE id = NEW.user_id;
  SELECT author_id INTO post_owner FROM posts WHERE id = NEW.post_id;
  IF NEW.parent_comment_id IS NOT NULL THEN
    SELECT user_id INTO parent_author FROM post_comments WHERE id = NEW.parent_comment_id;
    skip := ARRAY[NEW.user_id, parent_author];
  ELSE
    skip := ARRAY[NEW.user_id, post_owner];
  END IF;
  PERFORM notify_admins(
    CASE WHEN NEW.parent_comment_id IS NOT NULL THEN '💬 커뮤니티 답글' ELSE '💬 커뮤니티 댓글' END,
    coalesce(who, '누군가') || ': ' || left(coalesce(NEW.content, ''), 40),
    '/youthit-routine/?post=' || NEW.post_id,
    skip
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_post_comment_notify_admins ON post_comments;
CREATE TRIGGER trg_post_comment_notify_admins AFTER INSERT ON post_comments
  FOR EACH ROW EXECUTE FUNCTION on_post_comment_notify_admins();

-- 커뮤니티 새 글(공지·소식·후기) — 작성자 본인 제외
CREATE OR REPLACE FUNCTION on_post_notify_admins() RETURNS TRIGGER AS $$
DECLARE who text; label text; r_title text;
BEGIN
  SELECT name INTO who FROM profiles WHERE id = NEW.author_id;
  label := CASE NEW.type WHEN 'notice' THEN '공지' WHEN 'kpost' THEN '소식' ELSE '후기' END;
  SELECT title INTO r_title FROM routines WHERE id = NEW.routine_id;
  PERFORM notify_admins(
    '📝 새 ' || label || ' 글',
    coalesce(who, '누군가') || ': ' || left(coalesce(NEW.title, r_title, NEW.content, ''), 40),
    '/youthit-routine/?post=' || NEW.id,
    ARRAY[NEW.author_id]
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_post_notify_admins ON posts;
CREATE TRIGGER trg_post_notify_admins AFTER INSERT ON posts
  FOR EACH ROW EXECUTE FUNCTION on_post_notify_admins();

-- 루틴 참여 신청(승인 대기) — 신청자 본인 제외. 반려 후 다시 신청해 pending이 되는 경우도 포함
CREATE OR REPLACE FUNCTION on_participant_apply_notify_admins() RETURNS TRIGGER AS $$
DECLARE who text; r_title text;
BEGIN
  IF NEW.status <> 'pending' THEN RETURN NEW; END IF;
  -- INSERT에는 OLD가 없으므로 UPDATE일 때만 이전 상태를 봄(이미 pending이던 행의 다른 수정은 알리지 않음)
  IF TG_OP = 'UPDATE' THEN
    IF OLD.status IS NOT DISTINCT FROM 'pending' THEN RETURN NEW; END IF;
  END IF;
  SELECT name INTO who FROM profiles WHERE id = NEW.user_id;
  SELECT title INTO r_title FROM routines WHERE id = NEW.routine_id;
  PERFORM notify_admins(
    '🙋 루틴 참여 신청',
    coalesce(who, '누군가') || '님이 "' || coalesce(r_title, '루틴') || '"에 신청했어요 (승인 대기)',
    '/youthit-routine/?tab=routine',
    ARRAY[NEW.user_id]
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_participant_apply_notify_admins ON routine_participants;
CREATE TRIGGER trg_participant_apply_notify_admins AFTER INSERT OR UPDATE OF status ON routine_participants
  FOR EACH ROW EXECUTE FUNCTION on_participant_apply_notify_admins();


-- [마이그레이션 2026-10-17b] 루틴별 "나다움 지급" 켜기/끄기
-- 요청: "우리가 루틴 중에 별도로 지급하는 루틴도 있어서, 나다움이 안 쌓이는 루틴도 가능하게 해줘"
-- 지금까지는 인증당 포인트 크기만 정할 수 있고(1~1000N) 없앨 수는 없었음(자유루틴만 예외).
--   · routines.nadaeum_enabled(기본 true) — 끄면 그 루틴의 인증·후기·인증글 댓글로는 나다움이 안 쌓임
--   · 커뮤니티 글(루틴과 무관)의 댓글 +1N과 관리자 수동 지급은 그대로
--   · 이미 쌓인 포인트는 건드리지 않고 앞으로 쌓이는 것만 막음
--   · 껐다가 다시 켜면 그 뒤 인증부터 쌓이고, 완주 기준을 채우는 시점엔 그때까지의 인증 횟수로 계산됨
-- =====================================================
ALTER TABLE routines ADD COLUMN IF NOT EXISTS nadaeum_enabled boolean NOT NULL DEFAULT true;

CREATE OR REPLACE FUNCTION on_cert_nadaeum_payout()
RETURNS TRIGGER AS $$
DECLARE
  cnt int;
  r_start date;
  r_end date;
  r_title text;
  r_is_free boolean;
  r_enabled boolean;
  r_ratio int;
  r_point int;
  day_count int;
  cert_goal int;
  paid boolean;
BEGIN
  SELECT count(*) INTO cnt FROM certifications WHERE routine_id = NEW.routine_id AND user_id = NEW.user_id;
  SELECT start_date, end_date, title, is_free, completion_ratio_pct, cert_point_amount, nadaeum_enabled
    INTO r_start, r_end, r_title, r_is_free, r_ratio, r_point, r_enabled FROM routines WHERE id = NEW.routine_id;

  IF r_is_free OR NOT coalesce(r_enabled, true) THEN
    RETURN NEW; -- 자유루틴이거나 "나다움 지급"을 끈 루틴은 나다움 지급 대상이 아님
  END IF;

  day_count := GREATEST(1, COALESCE((r_end - r_start), 20) + 1);
  cert_goal := GREATEST(1, FLOOR(day_count * r_ratio / 100.0)::int);

  SELECT nadaeum_paid INTO paid FROM routine_participants WHERE routine_id = NEW.routine_id AND user_id = NEW.user_id;

  IF paid THEN
    PERFORM _mark_nadaeum_trusted();
    UPDATE profiles SET nadaeum = nadaeum + r_point WHERE id = NEW.user_id;
    INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (NEW.user_id, r_point, '루틴 인증 (완주 후 추가 인증)');
  ELSIF cnt >= cert_goal THEN
    PERFORM _mark_nadaeum_trusted();
    UPDATE profiles SET nadaeum = nadaeum + (cnt * r_point) WHERE id = NEW.user_id;
    INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (NEW.user_id, cnt * r_point, '루틴 완주 기준 달성 (인증 ' || cnt || '회 적립분 일괄 지급)');
    UPDATE routine_participants SET nadaeum_paid = true WHERE routine_id = NEW.routine_id AND user_id = NEW.user_id;
    PERFORM notify_push(
      NEW.user_id,
      '🎉 완주 기준 달성!',
      '"' || coalesce(r_title, '루틴') || '"에서 나다움 ' || (cnt * r_point) || 'N이 지급됐어요. 상점에서 리워드로 교환해보세요!'
    );
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE OR REPLACE FUNCTION award_review_nadaeum() RETURNS TRIGGER AS $$
DECLARE inserted_id bigint; r_enabled boolean;
BEGIN
  IF NEW.type <> 'review' OR NEW.routine_id IS NULL THEN RETURN NEW; END IF;
  SELECT nadaeum_enabled INTO r_enabled FROM routines WHERE id = NEW.routine_id;
  IF NOT coalesce(r_enabled, true) THEN RETURN NEW; END IF;
  INSERT INTO nadaeum_log(user_id, amount, reason, routine_id)
  VALUES (NEW.author_id, 30, '후기 작성', NEW.routine_id)
  ON CONFLICT (user_id, routine_id) WHERE reason = '후기 작성' DO NOTHING
  RETURNING id INTO inserted_id;
  IF inserted_id IS NOT NULL THEN
    PERFORM _mark_nadaeum_trusted();
    UPDATE profiles SET nadaeum = nadaeum + 30 WHERE id = NEW.author_id;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE OR REPLACE FUNCTION award_comment_nadaeum() RETURNS TRIGGER AS $$
DECLARE today_count int; r_enabled boolean;
BEGIN
  IF EXISTS (SELECT 1 FROM profiles WHERE id = NEW.user_id AND role = 'observer') THEN
    RETURN NEW;
  END IF;
  IF TG_TABLE_NAME = 'cert_comments' THEN
    SELECT r.nadaeum_enabled INTO r_enabled
      FROM certifications c JOIN routines r ON r.id = c.routine_id WHERE c.id = NEW.cert_id;
    IF NOT coalesce(r_enabled, true) THEN RETURN NEW; END IF;
  END IF;
  SELECT count(*) INTO today_count FROM nadaeum_log
   WHERE user_id = NEW.user_id AND reason = '댓글 작성' AND created_at >= date_trunc('day', now());
  IF today_count < 5 THEN
    PERFORM _mark_nadaeum_trusted();
    UPDATE profiles SET nadaeum = nadaeum + 1 WHERE id = NEW.user_id;
    INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (NEW.user_id, 1, '댓글 작성');
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;


-- =====================================================
-- [마이그레이션 2026-10-19a] 멘션(@) 기능 — 인증글 댓글·커뮤니티 글 댓글·커뮤니티 글
-- 정책(사용자 결정):
--   · 언급 대상은 "같은 루틴 참여자"만 (그 루틴의 담당 끗짱 포함). 관리자·참관 계정은 언급 대상에서 제외
--   · 끗짱(자기가 담당한 루틴)·관리자만 전체 언급(@전체 / @all) 가능 → 그 루틴 참여자 전원에게 알림
--   · 루틴이 없는 글(끗짱·관리자의 소식/공지)과 그 댓글은 "내가 같은 루틴에 속한 사람들"이 대상
--     (관리자는 모집·진행 중 루틴 참여자 전체)
--   · 알림은 푸시 + 알림함, 새로 등록할 때만(수정 시 재알림 없음)
--   · 이미 "댓글/답글이 달렸어요" 알림을 받는 사람(인증글·글 주인 / 답글이면 부모 댓글 작성자)은
--     언급 알림을 따로 받지 않음(중복 방지)
-- 클라이언트가 보낸 mentions를 서버가 다시 걸러서(풀 밖 사람·관리자·참관 제거) 저장하므로
-- 조작된 요청으로 아무에게나 알림을 보낼 수 없음
-- =====================================================
ALTER TABLE cert_comments ADD COLUMN IF NOT EXISTS mentions uuid[] NOT NULL DEFAULT '{}';
ALTER TABLE cert_comments ADD COLUMN IF NOT EXISTS mention_all boolean NOT NULL DEFAULT false;
ALTER TABLE post_comments ADD COLUMN IF NOT EXISTS mentions uuid[] NOT NULL DEFAULT '{}';
ALTER TABLE post_comments ADD COLUMN IF NOT EXISTS mention_all boolean NOT NULL DEFAULT false;
ALTER TABLE posts ADD COLUMN IF NOT EXISTS mentions uuid[] NOT NULL DEFAULT '{}';
ALTER TABLE posts ADD COLUMN IF NOT EXISTS mention_all boolean NOT NULL DEFAULT false;

-- author가 언급할 수 있는 사람 목록(관리자·참관·본인 제외)
CREATE OR REPLACE FUNCTION mention_pool(author uuid, r_id bigint) RETURNS uuid[] AS $$
DECLARE
  pool uuid[];
  is_adm boolean;
BEGIN
  is_adm := author IN (SELECT admin_user_ids());
  IF r_id IS NOT NULL THEN
    -- 그 루틴 사람(참여자·담당 끗짱·지정 참관·관리자)이 아니면 아무도 언급할 수 없음
    IF NOT (is_adm
         OR EXISTS (SELECT 1 FROM routine_participants WHERE routine_id = r_id AND user_id = author AND status = 'approved')
         OR EXISTS (SELECT 1 FROM routines WHERE id = r_id AND led_by = author)
         OR EXISTS (SELECT 1 FROM routine_observers WHERE routine_id = r_id AND user_id = author)) THEN
      RETURN '{}';
    END IF;
    SELECT coalesce(array_agg(DISTINCT u), '{}') INTO pool FROM (
      SELECT user_id AS u FROM routine_participants WHERE routine_id = r_id AND status = 'approved'
      UNION SELECT led_by FROM routines WHERE id = r_id AND led_by IS NOT NULL
    ) t;
  ELSE
    WITH mine AS (
      SELECT id FROM routines WHERE is_adm AND status IN ('recruit', 'active')
      UNION SELECT routine_id FROM routine_participants WHERE NOT is_adm AND user_id = author AND status = 'approved'
      UNION SELECT id FROM routines WHERE NOT is_adm AND led_by = author
    ), m AS (
      SELECT user_id AS u FROM routine_participants WHERE status = 'approved' AND routine_id IN (SELECT id FROM mine)
      UNION SELECT led_by FROM routines WHERE id IN (SELECT id FROM mine) AND led_by IS NOT NULL
    )
    SELECT coalesce(array_agg(DISTINCT u), '{}') INTO pool FROM m;
  END IF;
  SELECT coalesce(array_agg(u), '{}') INTO pool FROM unnest(pool) AS u
   WHERE u <> author
     AND u NOT IN (SELECT admin_user_ids())
     AND NOT EXISTS (SELECT 1 FROM profiles p WHERE p.id = u AND p.role = 'observer');
  RETURN pool;
END;
$$ LANGUAGE plpgsql STABLE SECURITY DEFINER;
REVOKE EXECUTE ON FUNCTION mention_pool(uuid, bigint) FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION mention_pool(uuid, bigint) FROM authenticated;
REVOKE EXECUTE ON FUNCTION mention_pool(uuid, bigint) FROM anon;

-- 저장 직전: 보낸 mentions를 풀과 교집합으로 걸러내고, 전체 언급 권한이 없으면 mention_all을 끔
CREATE OR REPLACE FUNCTION sanitize_mentions() RETURNS TRIGGER AS $$
DECLARE
  author uuid; r_id bigint; pool uuid[]; can_all boolean; a_role text;
BEGIN
  IF coalesce(array_length(NEW.mentions, 1), 0) = 0 AND NOT NEW.mention_all THEN
    NEW.mentions := '{}';
    RETURN NEW;
  END IF;
  IF TG_TABLE_NAME = 'cert_comments' THEN
    author := NEW.user_id;
    SELECT routine_id INTO r_id FROM certifications WHERE id = NEW.cert_id;
  ELSIF TG_TABLE_NAME = 'post_comments' THEN
    author := NEW.user_id;
    SELECT routine_id INTO r_id FROM posts WHERE id = NEW.post_id;
  ELSE
    author := NEW.author_id;
    r_id := NEW.routine_id;
  END IF;
  SELECT role INTO a_role FROM profiles WHERE id = author;
  can_all := author IN (SELECT admin_user_ids())
    OR (a_role = 'kkutjjang' AND (r_id IS NULL OR EXISTS (SELECT 1 FROM routines WHERE id = r_id AND led_by = author)));
  pool := mention_pool(author, r_id);
  NEW.mention_all := NEW.mention_all AND can_all;
  SELECT coalesce(array_agg(DISTINCT m), '{}') INTO NEW.mentions FROM unnest(NEW.mentions) AS m WHERE m = ANY(pool);
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
REVOKE EXECUTE ON FUNCTION sanitize_mentions() FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION sanitize_mentions() FROM authenticated;
REVOKE EXECUTE ON FUNCTION sanitize_mentions() FROM anon;

-- 등록 직후: 언급된 사람(전체 언급이면 풀 전원)에게 푸시 + 알림함
CREATE OR REPLACE FUNCTION notify_mentions() RETURNS TRIGGER AS $$
DECLARE
  author uuid; r_id bigint; who text; targets uuid[]; skip uuid[] := '{}';
  url text; snippet text; ttl text; t uuid; item_owner uuid; parent_author uuid;
BEGIN
  IF coalesce(array_length(NEW.mentions, 1), 0) = 0 AND NOT NEW.mention_all THEN RETURN NEW; END IF;
  IF TG_TABLE_NAME = 'cert_comments' THEN
    author := NEW.user_id;
    SELECT routine_id, user_id INTO r_id, item_owner FROM certifications WHERE id = NEW.cert_id;
    url := '/youthit-routine/?cert=' || NEW.cert_id;
    snippet := NEW.content;
    IF NEW.parent_comment_id IS NOT NULL THEN
      SELECT user_id INTO parent_author FROM cert_comments WHERE id = NEW.parent_comment_id;
      skip := ARRAY[parent_author];
    ELSE
      skip := ARRAY[item_owner];
    END IF;
  ELSIF TG_TABLE_NAME = 'post_comments' THEN
    author := NEW.user_id;
    SELECT routine_id, author_id INTO r_id, item_owner FROM posts WHERE id = NEW.post_id;
    url := '/youthit-routine/?post=' || NEW.post_id;
    snippet := NEW.content;
    IF NEW.parent_comment_id IS NOT NULL THEN
      SELECT user_id INTO parent_author FROM post_comments WHERE id = NEW.parent_comment_id;
      skip := ARRAY[parent_author];
    ELSE
      skip := ARRAY[item_owner];
    END IF;
  ELSE
    author := NEW.author_id;
    r_id := NEW.routine_id;
    url := '/youthit-routine/?post=' || NEW.id;
    snippet := coalesce(NEW.title || ' · ', '') || coalesce(NEW.content, '');
  END IF;
  SELECT name INTO who FROM profiles WHERE id = author;
  targets := NEW.mentions;
  IF NEW.mention_all THEN
    targets := targets || mention_pool(author, r_id);
  END IF;
  ttl := CASE WHEN NEW.mention_all THEN '📣 ' || coalesce(who, '누군가') || '님이 모두에게 알려요'
              ELSE '🔔 ' || coalesce(who, '누군가') || '님이 회원님을 언급했어요' END;
  snippet := left(coalesce(snippet, ''), 60) || CASE WHEN length(coalesce(snippet, '')) > 60 THEN '…' ELSE '' END;
  FOR t IN SELECT DISTINCT x FROM unnest(targets) AS x LOOP
    IF t <> author AND NOT coalesce(t = ANY(skip), false) THEN
      BEGIN
        PERFORM notify_push(t, ttl, snippet, url);
      EXCEPTION WHEN OTHERS THEN
        RAISE WARNING 'notify_mentions 실패(무시): %', SQLERRM;
      END;
    END IF;
  END LOOP;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
REVOKE EXECUTE ON FUNCTION notify_mentions() FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION notify_mentions() FROM authenticated;
REVOKE EXECUTE ON FUNCTION notify_mentions() FROM anon;

DROP TRIGGER IF EXISTS trg_cert_comments_sanitize_mentions ON cert_comments;
CREATE TRIGGER trg_cert_comments_sanitize_mentions BEFORE INSERT ON cert_comments
  FOR EACH ROW EXECUTE FUNCTION sanitize_mentions();
DROP TRIGGER IF EXISTS trg_cert_comments_notify_mentions ON cert_comments;
CREATE TRIGGER trg_cert_comments_notify_mentions AFTER INSERT ON cert_comments
  FOR EACH ROW EXECUTE FUNCTION notify_mentions();

DROP TRIGGER IF EXISTS trg_post_comments_sanitize_mentions ON post_comments;
CREATE TRIGGER trg_post_comments_sanitize_mentions BEFORE INSERT ON post_comments
  FOR EACH ROW EXECUTE FUNCTION sanitize_mentions();
DROP TRIGGER IF EXISTS trg_post_comments_notify_mentions ON post_comments;
CREATE TRIGGER trg_post_comments_notify_mentions AFTER INSERT ON post_comments
  FOR EACH ROW EXECUTE FUNCTION notify_mentions();

DROP TRIGGER IF EXISTS trg_posts_sanitize_mentions ON posts;
CREATE TRIGGER trg_posts_sanitize_mentions BEFORE INSERT ON posts
  FOR EACH ROW EXECUTE FUNCTION sanitize_mentions();
DROP TRIGGER IF EXISTS trg_posts_notify_mentions ON posts;
CREATE TRIGGER trg_posts_notify_mentions AFTER INSERT ON posts
  FOR EACH ROW EXECUTE FUNCTION notify_mentions();


-- =====================================================
-- [마이그레이션 2026-10-21a] 일일·주간 리포트를 Slack으로 (한끗독서 migration 143과 같은 방식)
-- 운영진이 아침마다 받는 「일일 리포트」와 일요일 저녁의 「주간 리포트」를 Slack으로 보냄.
--
-- 【숫자가 아니라 사람으로】 「어제 12건」보다 「민지가 사흘째 비었어요」가 아침에 필요한 정보.
--   일일(매일 오전 9시): 어제 청소년 인증(지난주 같은 요일 비교)·새 가입 · 루틴별 어제 인증 ·
--                       사흘 이상 인증이 없는 청소년 · 댓글 없이 지나간 어제 인증 · 곧 시작하는 루틴(신청 인원) ·
--                       처리할 것(루틴 신청·끗짱/참관 가입·학교밖 서류) · 오늘 OT/클로징 · 오늘·내일 끝나는 루틴
--   주간(일요일 저녁 7시): 이번 주 인증(지난주 비교) · 루틴별 인증률 · 완주 예상 · 이번 주 끝난 루틴 완주 결과 ·
--                         꾸준한 청소년 · 처리 대기 · 한 달 안에 끝나는 루틴
-- 【개인정보】 Slack에는 앱 닉네임(profiles.name)만 씀. 실명·연락처·학교는 넣지 않음.
-- 【집계 기준】 통계와 같음 — 청소년 계정만(끗짱·참관·관리자 제외, 「통계 제외」 표시한 계정 제외, 담당 끗짱 제외).
--   인증 날짜는 한국 시간(created_at → Asia/Seoul). 루틴이 진행 중인지는 status 칸이 아니라 날짜로 판단
--   (status는 화면을 열 때만 갱신되므로 늦을 수 있음). 자유루틴은 참여자 개인 기간(승인일~참여일수)으로 판단.
-- 【Slack 없이도 미리 볼 수 있음】 SELECT build_daily_report();  SELECT build_weekly_report();  (보내지 않고 글만 만듦)
-- 【보내려면 — 운영진이 직접】 ① Slack 「Incoming Webhook」 주소(https://hooks.slack.com/…) 준비
--   ② SQL Editor에서 한 번만:  SELECT vault.create_secret('복사한_주소', 'slack_webhook');
--   ③ 시험 발송:  SELECT send_slack_report('daily');  → 'sent'가 나오고 Slack에 글이 오면 됨
--   주소를 바꿀 땐 먼저 지우고 다시 넣기:  DELETE FROM vault.secrets WHERE name = 'slack_webhook';
-- 【항목 하나가 틀려도 리포트는 나감】 각 항목을 따로 감싸 둠. 못 만들면 그 줄에 「못 만들었어요」만 적힘.
-- 여러 번 실행해도 됨(함수는 덮어쓰고 시간표는 지웠다 다시 등록).
-- =====================================================

-- 닉네임(앱에 보이는 이름)
CREATE OR REPLACE FUNCTION report_nick(p_user uuid) RETURNS text AS $$
  SELECT COALESCE(NULLIF(btrim(name), ''), '이름 없음') FROM profiles WHERE id = p_user
$$ LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public;

-- 통계에 잡히는 청소년의 인증(한국 날짜 d 포함)
CREATE OR REPLACE FUNCTION report_youth_certs()
RETURNS TABLE(id bigint, routine_id bigint, user_id uuid, d date) AS $$
  SELECT c.id, c.routine_id, c.user_id, (c.created_at AT TIME ZONE 'Asia/Seoul')::date
    FROM certifications c JOIN profiles pr ON pr.id = c.user_id
   WHERE pr.role = 'youth' AND NOT pr.exclude_from_stats
     AND c.user_id NOT IN (SELECT admin_user_ids())
$$ LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public;

-- p_day 하루 동안 루틴 기간 안에 있던 승인된 청소년 참여자 (기획루틴=루틴 기간, 자유루틴=개인 기간)
CREATE OR REPLACE FUNCTION report_active_parts(p_day date)
RETURNS TABLE(routine_id bigint, title text, user_id uuid, start_d date, end_d date, since_d date) AS $$
  SELECT ro.id, ro.title, rp.user_id, d.s, d.e,
         GREATEST(d.s, (COALESCE(rp.approved_at, rp.joined_at) AT TIME ZONE 'Asia/Seoul')::date)
    FROM routine_participants rp
    JOIN routines ro ON ro.id = rp.routine_id
    JOIN profiles pr ON pr.id = rp.user_id
    CROSS JOIN LATERAL (
      SELECT CASE WHEN ro.is_free THEN (rp.approved_at AT TIME ZONE 'Asia/Seoul')::date ELSE ro.start_date END AS s,
             CASE WHEN ro.is_free THEN (rp.approved_at AT TIME ZONE 'Asia/Seoul')::date + COALESCE(rp.duration_days, 0) - 1 ELSE ro.end_date END AS e
    ) d
   WHERE rp.status = 'approved' AND ro.status <> 'cancelled'
     AND pr.role = 'youth' AND NOT pr.exclude_from_stats
     AND rp.user_id IS DISTINCT FROM ro.led_by
     AND rp.user_id NOT IN (SELECT admin_user_ids())
     AND d.s <= p_day AND d.e >= p_day
$$ LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public;

-- ── 일일 ────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION build_daily_report() RETURNS text AS $$
DECLARE
  v_today date := (now() AT TIME ZONE 'Asia/Seoul')::date;
  v_y     date := (now() AT TIME ZONE 'Asia/Seoul')::date - 1;
  v_dow   text := (ARRAY['일','월','화','수','목','금','토'])[extract(dow FROM (now() AT TIME ZONE 'Asia/Seoul')::date - 1)::int + 1];
  v_out   text;
  v_a int; v_b int; v_c int; v_x text; r record; n int;
BEGIN
  v_out := '*📋 한끗루틴 일일 리포트* · ' || to_char(v_y, 'MM/DD') || '(' || v_dow || ') 기준' || E'\n';

  -- 1. 어제 청소년 인증 · 새 가입 · 루틴별 어제 인증
  BEGIN
    SELECT count(*) INTO v_a FROM report_youth_certs() WHERE d = v_y;
    SELECT count(*) INTO v_b FROM report_youth_certs() WHERE d = v_y - 7;
    SELECT count(*) INTO v_c FROM profiles WHERE role = 'youth' AND (created_at AT TIME ZONE 'Asia/Seoul')::date = v_y;
    v_out := v_out || E'\n*어제 청소년 인증* ' || v_a || '건 (지난주 같은 요일 ' || v_b || '건) · 새로 가입한 청소년 ' || v_c || E'명\n';
    v_x := '';
    FOR r IN
      WITH yc AS (SELECT * FROM report_youth_certs() WHERE d = v_y),
           ap AS (SELECT * FROM report_active_parts(v_y))
      SELECT ap.title, count(DISTINCT ap.user_id) AS p,
             count(DISTINCT ap.user_id) FILTER (WHERE EXISTS (
               SELECT 1 FROM yc WHERE yc.user_id = ap.user_id AND yc.routine_id = ap.routine_id)) AS a
        FROM ap GROUP BY ap.routine_id, ap.title ORDER BY ap.title
    LOOP
      v_x := v_x || '• ' || r.title || ' — ' || r.a || '/' || r.p || E'명\n';
    END LOOP;
    v_out := v_out || COALESCE(NULLIF(v_x, ''), E'• 진행 중인 루틴이 없어요\n');
  EXCEPTION WHEN OTHERS THEN v_out := v_out || E'• (어제 인증을 못 만들었어요)\n';
  END;

  -- 2. 사흘 이상 인증이 없는 청소년 (진행 중 루틴의 참여자)
  BEGIN
    v_x := ''; n := 0;
    FOR r IN
      WITH yc AS (SELECT * FROM report_youth_certs()),
           ap AS (SELECT * FROM report_active_parts(v_y))
      SELECT report_nick(ap.user_id) AS nick, ap.title, lc.d AS last_d,
             (v_y - COALESCE(lc.d, ap.since_d - 1)) AS gap
        FROM ap
        LEFT JOIN LATERAL (SELECT max(yc.d) AS d FROM yc
                            WHERE yc.user_id = ap.user_id AND yc.routine_id = ap.routine_id) lc ON true
       WHERE ap.start_d <= v_y AND (v_y - COALESCE(lc.d, ap.since_d - 1)) >= 3
       ORDER BY gap DESC, nick
    LOOP
      n := n + 1;
      IF n <= 15 THEN
        v_x := v_x || '• ' || r.nick || ' — ' || r.title || ' · '
               || CASE WHEN r.last_d IS NULL THEN '아직 인증 없음' ELSE '마지막 ' || to_char(r.last_d, 'MM/DD') END
               || ' (' || r.gap || '일째)' || E'\n';
      END IF;
    END LOOP;
    v_out := v_out || E'\n*🔔 사흘 이상 인증이 없는 청소년* ' || n || '명' || E'\n'
             || CASE WHEN n = 0 THEN E'• 없어요 👍\n' ELSE v_x || CASE WHEN n > 15 THEN '• … 외 ' || (n - 15) || E'명\n' ELSE '' END END;
  EXCEPTION WHEN OTHERS THEN v_out := v_out || E'\n*🔔 사흘 이상 인증이 없는 청소년*\n• (못 만들었어요)\n';
  END;

  -- 3. 댓글 없이 지나간 어제 인증 (본인 댓글 말고 반응이 하나도 없는 것 — 끗짱이 못 챙긴 것)
  BEGIN
    v_x := ''; n := 0;
    FOR r IN
      WITH yc AS (SELECT * FROM report_youth_certs() WHERE d = v_y)
      SELECT ro.title, count(*) AS k
        FROM yc JOIN routines ro ON ro.id = yc.routine_id
       WHERE NOT EXISTS (SELECT 1 FROM cert_comments m WHERE m.cert_id = yc.id AND m.user_id <> yc.user_id)
       GROUP BY ro.title ORDER BY 2 DESC, 1
    LOOP
      n := n + r.k; v_x := v_x || '• ' || r.title || ' ' || r.k || E'건\n';
    END LOOP;
    v_out := v_out || E'\n*💬 댓글 없이 지나간 어제 인증* ' || n || '건' || E'\n' || CASE WHEN n = 0 THEN E'• 모두 반응이 있었어요 👍\n' ELSE v_x END;
  EXCEPTION WHEN OTHERS THEN v_out := v_out || E'\n*💬 댓글 없이 지나간 어제 인증*\n• (못 만들었어요)\n';
  END;

  -- 4. 곧 시작하는 루틴 (7일 안) — 인원이 적으면 홍보할지 폐강할지 일찍 정한다
  BEGIN
    v_x := '';
    FOR r IN
      SELECT ro.title, ro.start_date, ro.recruit_end_date, ro.max_people, ro.min_people,
             (SELECT count(*) FROM routine_participants rp JOIN profiles pr ON pr.id = rp.user_id AND pr.role = 'youth' AND NOT pr.exclude_from_stats
               WHERE rp.routine_id = ro.id AND rp.status = 'approved') AS ok,
             (SELECT count(*) FROM routine_participants rp JOIN profiles pr ON pr.id = rp.user_id AND pr.role = 'youth' AND NOT pr.exclude_from_stats
               WHERE rp.routine_id = ro.id AND rp.status = 'pending') AS wait
        FROM routines ro
       WHERE NOT ro.is_free AND ro.status <> 'cancelled'
         AND ro.start_date BETWEEN v_today AND v_today + 7
       ORDER BY ro.start_date, ro.title
    LOOP
      v_x := v_x || '• ' || r.title || ' — ' || CASE WHEN r.start_date = v_today THEN '오늘 시작' ELSE '시작 D-' || (r.start_date - v_today) END
             || ' (' || to_char(r.start_date, 'MM/DD') || ') · 승인 ' || r.ok || '/' || COALESCE(r.max_people::text, '—') || '명'
             || CASE WHEN r.wait > 0 THEN ' · 승인 대기 ' || r.wait || '명' ELSE '' END
             || CASE WHEN r.recruit_end_date IS NOT NULL AND r.recruit_end_date >= v_today THEN ' · 모집마감 ' || to_char(r.recruit_end_date, 'MM/DD') ELSE '' END
             || CASE WHEN r.ok < COALESCE(r.min_people, 3) THEN ' ⚠️ 최소 ' || COALESCE(r.min_people, 3) || '명 미달' ELSE '' END || E'\n';
    END LOOP;
    IF v_x <> '' THEN v_out := v_out || E'\n*🌱 곧 시작하는 루틴* (승인 인원이 최소 인원보다 적으면 ⚠️)\n' || v_x; END IF;
  EXCEPTION WHEN OTHERS THEN NULL;
  END;

  -- 5. 처리할 것
  BEGIN
    SELECT count(*), COALESCE(max(v_today - (rp.joined_at AT TIME ZONE 'Asia/Seoul')::date), 0) INTO n, v_a
      FROM routine_participants rp
      JOIN routines ro ON ro.id = rp.routine_id
      JOIN profiles pr ON pr.id = rp.user_id AND pr.role = 'youth'
     WHERE rp.status = 'pending' AND ro.status <> 'cancelled' AND (ro.is_free OR ro.end_date >= v_today);
    v_out := v_out || E'\n*🛎️ 처리할 것*' || E'\n'
      || '• 루틴 참여 신청 승인 대기 ' || n || '건' || CASE WHEN n > 0 THEN ' (가장 오래된 것 ' || v_a || '일 전)' ELSE '' END || E'\n'
      || '• 끗짱·참관 가입 승인 대기 ' || (SELECT count(*) FROM profiles WHERE role IN ('kkutjjang', 'observer') AND kkutjjang_status = 'pending') || E'건\n'
      || '• 학교밖청소년 서류 확인 대기 ' || (SELECT count(*) FROM profiles WHERE role = 'youth' AND verify_status = 'pending') || E'건\n';
  EXCEPTION WHEN OTHERS THEN v_out := v_out || E'\n*🛎️ 처리할 것*\n• (못 만들었어요)\n';
  END;

  -- 6. 오늘 OT·클로징
  BEGIN
    v_x := '';
    FOR r IN
      SELECT title, '🚀 OT' AS kind, kickoff_at AS ts FROM routines
       WHERE status <> 'cancelled' AND kickoff_at IS NOT NULL AND (kickoff_at AT TIME ZONE 'Asia/Seoul')::date = v_today
      UNION ALL
      SELECT title, '🎉 클로징', closing_at FROM routines
       WHERE status <> 'cancelled' AND closing_at IS NOT NULL AND (closing_at AT TIME ZONE 'Asia/Seoul')::date = v_today
      ORDER BY 3
    LOOP
      v_x := v_x || '• ' || r.kind || ' · ' || r.title || ' · ' || to_char(r.ts AT TIME ZONE 'Asia/Seoul', 'HH24:MI') || E'\n';
    END LOOP;
    IF v_x <> '' THEN v_out := v_out || E'\n*🤝 오늘 온라인 모임*\n' || v_x; END IF;
  EXCEPTION WHEN OTHERS THEN NULL;
  END;

  -- 7. 오늘·내일 끝나는 루틴 (마지막 날 안내·클로징 준비)
  BEGIN
    v_x := '';
    FOR r IN
      SELECT title, end_date FROM routines
       WHERE NOT is_free AND status <> 'cancelled' AND end_date BETWEEN v_today AND v_today + 1
       ORDER BY end_date, title
    LOOP
      v_x := v_x || '• ' || r.title || ' — ' || CASE WHEN r.end_date = v_today THEN '오늘 마지막 날' ELSE '내일 마지막 날' END || E'\n';
    END LOOP;
    IF v_x <> '' THEN v_out := v_out || E'\n*🏁 곧 끝나는 루틴*\n' || v_x; END IF;
  EXCEPTION WHEN OTHERS THEN NULL;
  END;

  RETURN v_out;
END;
$$ LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public;

-- ── 주간 ────────────────────────────────────────────────
CREATE OR REPLACE FUNCTION build_weekly_report() RETURNS text AS $$
DECLARE
  v_today date := (now() AT TIME ZONE 'Asia/Seoul')::date;
  v_from  date := (now() AT TIME ZONE 'Asia/Seoul')::date - 6;     -- 오늘을 포함한 7일
  v_out   text;
  v_a int; v_b int; v_u int; v_c int; v_x text; r record; n int;
BEGIN
  v_out := '*📊 한끗루틴 주간 리포트* · ' || to_char(v_from, 'MM/DD') || ' ~ ' || to_char(v_today, 'MM/DD') || E'\n';

  -- 1. 이번 주 인증 · 새 가입
  BEGIN
    SELECT count(*), count(DISTINCT user_id) INTO v_a, v_u FROM report_youth_certs() WHERE d BETWEEN v_from AND v_today;
    SELECT count(*) INTO v_b FROM report_youth_certs() WHERE d BETWEEN v_from - 7 AND v_today - 7;
    SELECT count(*) INTO v_c FROM profiles WHERE role = 'youth' AND (created_at AT TIME ZONE 'Asia/Seoul')::date BETWEEN v_from AND v_today;
    v_out := v_out || E'\n*이번 주 청소년 인증* ' || v_a || '건 (지난주 ' || v_b || '건) · 인증한 사람 ' || v_u || '명 · 새로 가입한 청소년 ' || v_c || E'명\n';
  EXCEPTION WHEN OTHERS THEN v_out := v_out || E'\n*이번 주 인증*\n• (못 만들었어요)\n';
  END;

  -- 2. 루틴별 이번 주 인증률 (청소년 참여자 × 그 주의 루틴 일수) · 남은 날
  BEGIN
    v_x := '';
    FOR r IN
      WITH yc AS (SELECT * FROM report_youth_certs() WHERE d BETWEEN v_from AND v_today)
      SELECT ro.title, ro.end_date,
             (SELECT count(*) FROM routine_participants rp JOIN profiles pr ON pr.id = rp.user_id AND pr.role = 'youth' AND NOT pr.exclude_from_stats
               WHERE rp.routine_id = ro.id AND rp.status = 'approved' AND rp.user_id IS DISTINCT FROM ro.led_by) AS p,
             (SELECT count(DISTINCT (yc.user_id, yc.d)) FROM yc WHERE yc.routine_id = ro.id) AS done,
             (LEAST(v_today, ro.end_date) - GREATEST(v_from, ro.start_date) + 1) AS dd
        FROM routines ro
       WHERE NOT ro.is_free AND ro.status <> 'cancelled' AND ro.start_date <= v_today AND ro.end_date >= v_from
       ORDER BY ro.start_date, ro.title
    LOOP
      v_x := v_x || '• ' || r.title || ' — '
             || CASE WHEN r.p * GREATEST(r.dd, 0) > 0 THEN round(r.done * 100.0 / (r.p * r.dd)) || '%' ELSE '—' END
             || ' · 참여 ' || r.p || '명 · ' || CASE WHEN r.end_date >= v_today THEN '종료까지 ' || (r.end_date - v_today) || '일' ELSE '이번 주 종료' END || E'\n';
    END LOOP;
    -- 자유루틴(상시모집)은 루틴 기간이 없어 인증 건수만
    SELECT count(*), count(DISTINCT yc.user_id) INTO v_a, v_u
      FROM report_youth_certs() yc JOIN routines ro ON ro.id = yc.routine_id
     WHERE ro.is_free AND yc.d BETWEEN v_from AND v_today;
    IF v_a > 0 THEN v_x := v_x || '• 자유루틴(상시모집) — 인증 ' || v_a || '건 · ' || v_u || E'명\n'; END IF;
    v_out := v_out || E'\n*루틴별 이번 주 인증률*\n' || COALESCE(NULLIF(v_x, ''), E'• 진행 중인 루틴이 없어요\n');
  EXCEPTION WHEN OTHERS THEN v_out := v_out || E'\n*루틴별 이번 주 인증률*\n• (못 만들었어요)\n';
  END;

  -- 3. 완주 예상 — 지금까지 인증한 날의 속도가 끝까지 이어지면 완주선을 넘을 사람 수 (앱·관리자 통계와 같은 기준:
  --    완주선 = 루틴 일수 × 완주 비율(기본 67%) 내림, 최소 1일). 기획루틴만
  BEGIN
    v_x := '';
    FOR r IN
      WITH rt AS (
        SELECT ro.id, ro.title,
               (ro.end_date - ro.start_date + 1) AS total,
               GREATEST(LEAST(v_today, ro.end_date) - ro.start_date + 1, 1) AS elapsed,
               GREATEST(1, floor((ro.end_date - ro.start_date + 1) * ro.completion_ratio_pct / 100.0))::int AS need
          FROM routines ro WHERE NOT ro.is_free AND ro.status <> 'cancelled' AND ro.start_date <= v_today AND ro.end_date >= v_today
      ), pp AS (
        SELECT rt.title, rt.total, rt.elapsed, rt.need,
               (SELECT count(DISTINCT yc.d) FROM report_youth_certs() yc WHERE yc.routine_id = rt.id AND yc.user_id = rp.user_id) AS d
          FROM rt JOIN routine_participants rp ON rp.routine_id = rt.id AND rp.status = 'approved'
          JOIN profiles pr ON pr.id = rp.user_id AND pr.role = 'youth' AND NOT pr.exclude_from_stats
          JOIN routines ro2 ON ro2.id = rt.id AND rp.user_id IS DISTINCT FROM ro2.led_by
      )
      SELECT title, count(*) AS p,
             count(*) FILTER (WHERE d >= need) AS got,
             count(*) FILTER (WHERE d < need AND d::numeric / elapsed * total >= need) AS likely
        FROM pp GROUP BY title ORDER BY title
    LOOP
      v_x := v_x || '• ' || r.title || ' — 이미 완주선 ' || r.got || '명 · 이 속도면 완주 ' || r.likely || '명 · 전체 ' || r.p || E'명\n';
    END LOOP;
    v_out := v_out || E'\n*🏅 완주 예상* (완주 = 루틴 일수의 67%(루틴마다 다를 수 있음) 이상 인증)\n' || COALESCE(NULLIF(v_x, ''), E'• 진행 중인 루틴이 없어요\n');
  EXCEPTION WHEN OTHERS THEN v_out := v_out || E'\n*🏅 완주 예상*\n• (못 만들었어요)\n';
  END;

  -- 4. 이번 주에 끝난 루틴의 완주 결과 (후원·성과 보고용)
  BEGIN
    v_x := '';
    FOR r IN
      WITH rt AS (
        SELECT ro.id, ro.title, ro.end_date, ro.led_by,
               GREATEST(1, floor((ro.end_date - ro.start_date + 1) * ro.completion_ratio_pct / 100.0))::int AS need
          FROM routines ro WHERE NOT ro.is_free AND ro.status <> 'cancelled' AND ro.end_date BETWEEN v_from AND v_today
      ), pp AS (
        SELECT rt.title, rt.end_date, rt.need,
               (SELECT count(DISTINCT yc.d) FROM report_youth_certs() yc WHERE yc.routine_id = rt.id AND yc.user_id = rp.user_id) AS d
          FROM rt JOIN routine_participants rp ON rp.routine_id = rt.id AND rp.status = 'approved'
          JOIN profiles pr ON pr.id = rp.user_id AND pr.role = 'youth' AND NOT pr.exclude_from_stats AND rp.user_id IS DISTINCT FROM rt.led_by
      )
      SELECT title, end_date, count(*) AS p, count(*) FILTER (WHERE d >= need) AS got
        FROM pp GROUP BY title, end_date ORDER BY end_date, title
    LOOP
      v_x := v_x || '• ' || r.title || ' (' || to_char(r.end_date, 'MM/DD') || ' 종료) — 완주 ' || r.got || '/' || r.p || '명'
             || CASE WHEN r.p > 0 THEN ' (' || round(r.got * 100.0 / r.p) || '%)' ELSE '' END || E'\n';
    END LOOP;
    IF v_x <> '' THEN v_out := v_out || E'\n*🎉 이번 주에 끝난 루틴*\n' || v_x; END IF;
  EXCEPTION WHEN OTHERS THEN v_out := v_out || E'\n*🎉 이번 주에 끝난 루틴*\n• (못 만들었어요)\n';
  END;

  -- 5. 이번 주 꾸준한 청소년 (인증한 날이 5일 이상) — 칭찬·응원 거리
  BEGIN
    v_x := ''; n := 0;
    FOR r IN
      SELECT report_nick(user_id) AS nick, count(DISTINCT d) AS days
        FROM report_youth_certs() WHERE d BETWEEN v_from AND v_today
       GROUP BY user_id HAVING count(DISTINCT d) >= 5
       ORDER BY 2 DESC, 1
    LOOP
      n := n + 1;
      IF n <= 10 THEN v_x := v_x || '• ' || r.nick || ' — ' || r.days || E'일\n'; END IF;
    END LOOP;
    v_out := v_out || E'\n*🌟 이번 주 꾸준한 청소년* (5일 이상 인증) ' || n || E'명\n'
             || CASE WHEN n = 0 THEN E'• 아직 없어요\n' ELSE v_x || CASE WHEN n > 10 THEN '• … 외 ' || (n - 10) || E'명\n' ELSE '' END END;
  EXCEPTION WHEN OTHERS THEN v_out := v_out || E'\n*🌟 이번 주 꾸준한 청소년*\n• (못 만들었어요)\n';
  END;

  -- 6. 처리 대기
  BEGIN
    SELECT count(*), COALESCE(max(v_today - (rp.joined_at AT TIME ZONE 'Asia/Seoul')::date), 0) INTO n, v_a
      FROM routine_participants rp
      JOIN routines ro ON ro.id = rp.routine_id
      JOIN profiles pr ON pr.id = rp.user_id AND pr.role = 'youth'
     WHERE rp.status = 'pending' AND ro.status <> 'cancelled' AND (ro.is_free OR ro.end_date >= v_today);
    v_out := v_out || E'\n*🛎️ 처리 대기*' || E'\n'
      || '• 루틴 참여 신청 승인 대기 ' || n || '건' || CASE WHEN n > 0 THEN ' (가장 오래된 것 ' || v_a || '일 전)' ELSE '' END || E'\n'
      || '• 끗짱·참관 가입 승인 대기 ' || (SELECT count(*) FROM profiles WHERE role IN ('kkutjjang', 'observer') AND kkutjjang_status = 'pending') || E'건\n'
      || '• 학교밖청소년 서류 확인 대기 ' || (SELECT count(*) FROM profiles WHERE role = 'youth' AND verify_status = 'pending') || E'건\n';
  EXCEPTION WHEN OTHERS THEN v_out := v_out || E'\n*🛎️ 처리 대기*\n• (못 만들었어요)\n';
  END;

  -- 7. 한 달 안에 끝나는 루틴
  BEGIN
    v_x := '';
    FOR r IN
      SELECT title, end_date FROM routines
       WHERE NOT is_free AND status <> 'cancelled' AND end_date BETWEEN v_today AND v_today + 30
       ORDER BY end_date, title
    LOOP
      v_x := v_x || '• ' || r.title || ' — ' || to_char(r.end_date, 'MM/DD') || ' 종료 (' || (r.end_date - v_today) || E'일 남음)\n';
    END LOOP;
    v_out := v_out || E'\n*🏁 한 달 안에 끝나는 루틴*\n' || COALESCE(NULLIF(v_x, ''), E'• 없어요\n');
  EXCEPTION WHEN OTHERS THEN v_out := v_out || E'\n*🏁 한 달 안에 끝나는 루틴*\n• (못 만들었어요)\n';
  END;

  RETURN v_out;
END;
$$ LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public;

-- ── Slack으로 보내기 ────────────────────────────────────
-- 주소가 금고에 없으면 아무것도 하지 않음(글만 만들고 끝). 결과 문구를 돌려줌
CREATE OR REPLACE FUNCTION send_slack_report(p_kind text) RETURNS text AS $$
DECLARE v_url text; v_txt text;
BEGIN
  SELECT decrypted_secret INTO v_url FROM vault.decrypted_secrets WHERE name = 'slack_webhook';
  IF v_url IS NULL OR btrim(v_url) = '' THEN RETURN 'no webhook'; END IF;
  v_txt := CASE p_kind WHEN 'weekly' THEN build_weekly_report() ELSE build_daily_report() END;
  PERFORM net.http_post(url := v_url,
                        headers := jsonb_build_object('Content-Type', 'application/json'),
                        body := jsonb_build_object('text', v_txt));
  RETURN 'sent';
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

REVOKE EXECUTE ON FUNCTION report_nick(uuid)            FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION report_youth_certs()         FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION report_active_parts(date)    FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION build_daily_report()         FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION build_weekly_report()        FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION send_slack_report(text)      FROM PUBLIC, anon, authenticated;

-- ── 시간표 (cron은 UTC) ─────────────────────────────────
-- 매일 오전 9시(한국) = 0시(UTC) · 일요일 저녁 7시(한국) = 10시(UTC)
SELECT cron.unschedule('hankkut-slack-daily')  WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'hankkut-slack-daily');
SELECT cron.unschedule('hankkut-slack-weekly') WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'hankkut-slack-weekly');
SELECT cron.schedule('hankkut-slack-daily',  '0 0 * * *',  $$SELECT send_slack_report('daily')$$);
SELECT cron.schedule('hankkut-slack-weekly', '0 10 * * 0', $$SELECT send_slack_report('weekly')$$);


-- =====================================================
-- [마이그레이션 2026-10-27a] 루틴별 공지 — 담당 끗짱·관리자가 공지를 올릴 수 있게
-- 정책(사용자 결정): 끗짱은 "자기가 담당한 루틴"의 공지만 올림(그 루틴 인증 화면 맨 위에 고정, 그 루틴 참여자에게만 보임).
--   관리자는 전체 공지(routine_id 없음)와 루틴별 공지를 모두 올림. 공지(type='notice') 수정·숨김·삭제는 작성자와 관리자.
-- 그동안 posts_insert 정책은 type을 따로 제한하지 않아서(앱 화면에서만 관리자 전용) 직접 요청을 보내면 누구나
-- 공지를 올릴 수 있었음 → 새 글이 공지면 관리자이거나 "담당 루틴의 끗짱"일 때만 통과시키는 트리거를 추가.
-- (SQL Editor·서비스 키처럼 로그인 정보가 없는 요청은 통과)
-- 공지를 수정할 때 종류·연결 루틴을 바꾸는 건 기존 guard_post_update가 관리자만 허용하므로 그대로 둠.
-- =====================================================
CREATE OR REPLACE FUNCTION guard_post_insert() RETURNS TRIGGER AS $$
DECLARE a_role text;
BEGIN
  IF auth.uid() IS NULL OR is_admin() THEN RETURN NEW; END IF;
  IF NEW.type = 'notice' THEN
    SELECT role INTO a_role FROM profiles WHERE id = auth.uid();
    IF a_role = 'kkutjjang' AND NEW.routine_id IS NOT NULL
       AND EXISTS (SELECT 1 FROM routines WHERE id = NEW.routine_id AND led_by = auth.uid()) THEN
      RETURN NEW;
    END IF;
    RAISE EXCEPTION '공지는 관리자 또는 담당 끗짱(담당 루틴)만 올릴 수 있어요';
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
REVOKE EXECUTE ON FUNCTION guard_post_insert() FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION guard_post_insert() FROM authenticated;
REVOKE EXECUTE ON FUNCTION guard_post_insert() FROM anon;
DROP TRIGGER IF EXISTS trg_guard_post_insert ON posts;
CREATE TRIGGER trg_guard_post_insert BEFORE INSERT ON posts
  FOR EACH ROW EXECUTE FUNCTION guard_post_insert();


-- =====================================================
-- [마이그레이션 2026-10-27b] 루틴별 신청 질문 — 관리자가 루틴을 만들 때 질문을 추가
-- 정책(사용자 결정): 신청 화면의 기존 「참여 각오 / 소감」 칸은 그대로 두고, 그 아래에 관리자가 정한 질문(여러 개,
--   단답형, 질문마다 필수 여부)을 추가로 묻는다. 답은 관리자(와 본인)만 볼 수 있다.
-- · routines.application_questions: [{"q":"질문","required":true}, …] (최대 5개는 화면에서 제한)
-- · 답은 routine_participants가 아니라 별도 테이블에 둔다 — routine_participants는 로그인한 사람이면 누구나 행을
--   읽을 수 있어서(참여 인원 계산용), 질문 답이 거기 섞이면 다른 청소년도 API로 볼 수 있게 됨.
--   새 테이블은 본인과 관리자만 읽음.
-- · 질문을 나중에 바꿔도 이미 받은 답이 헷갈리지 않게 답에는 질문 문구를 같이 저장: [{"q":"질문","a":"답"}, …]
-- =====================================================
ALTER TABLE routines ADD COLUMN IF NOT EXISTS application_questions jsonb NOT NULL DEFAULT '[]'::jsonb;

CREATE TABLE IF NOT EXISTS routine_application_answers (
  routine_id bigint NOT NULL REFERENCES routines(id) ON DELETE CASCADE,
  user_id    uuid   NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  answers    jsonb  NOT NULL DEFAULT '[]'::jsonb,
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (routine_id, user_id)
);
ALTER TABLE routine_application_answers ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "raa_select" ON routine_application_answers;
CREATE POLICY "raa_select" ON routine_application_answers FOR SELECT USING (user_id = auth.uid() OR is_admin());
DROP POLICY IF EXISTS "raa_insert" ON routine_application_answers;
CREATE POLICY "raa_insert" ON routine_application_answers FOR INSERT WITH CHECK (user_id = auth.uid());
DROP POLICY IF EXISTS "raa_update" ON routine_application_answers;
CREATE POLICY "raa_update" ON routine_application_answers FOR UPDATE USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());


-- =====================================================
-- [마이그레이션 2026-11-27a] 리워드 교환할 때 본인 확인 + 받을 번호
-- 정책(사용자 결정, 유스-잇 상점 연동 때문에 한끗루틴 상점에도 같이 적용):
--   · 교환 신청할 때 이름·생년월일을 한 번 더 입력받아 가입 정보(profiles.real_name/birth_date)와 같아야 교환된다.
--   · 상품권은 입력한 휴대폰번호로 보낸다. 가입 번호와 다르면 phone_differs=true (운영진 목록에 표시만 하고 막지는 않음).
--   · 입력한 이름·생년월일은 대조에만 쓰고 저장하지 않는다(트리거가 NULL로 지움).
-- 검증을 화면이 아니라 트리거(guard_redemption)에 둔 이유: 유스-잇 상점도 같은 reward_redemptions를 쓰기 때문에,
--   화면에서만 확인하면 다른 쪽 상점이 우회로가 된다.
-- 주의: 이 SQL을 실행한 직후부터는 옛 화면(캐시된 앱)에서 교환하면 "모두 입력해 주세요" 오류가 난다 → 새로고침하면 해결.
-- =====================================================
ALTER TABLE reward_redemptions ADD COLUMN IF NOT EXISTS ship_phone text;
ALTER TABLE reward_redemptions ADD COLUMN IF NOT EXISTS phone_differs boolean NOT NULL DEFAULT false;
ALTER TABLE reward_redemptions ADD COLUMN IF NOT EXISTS input_name text;
ALTER TABLE reward_redemptions ADD COLUMN IF NOT EXISTS input_birth date;

CREATE OR REPLACE FUNCTION guard_redemption()
RETURNS TRIGGER AS $$
DECLARE
  bal int;
  p_name text;
  p_birth date;
  p_phone text;
  r_cost int;
  r_stock int;
  r_active boolean;
  r_title text;
  in_phone text;
BEGIN
  SELECT nadaeum, real_name, birth_date, phone INTO bal, p_name, p_birth, p_phone FROM profiles WHERE id = NEW.user_id;
  SELECT cost, stock, active, title INTO r_cost, r_stock, r_active, r_title FROM rewards WHERE id = NEW.reward_id;
  IF r_cost IS NULL THEN
    RAISE EXCEPTION '존재하지 않는 리워드예요';
  END IF;
  IF NOT r_active THEN
    RAISE EXCEPTION '지금은 교환할 수 없는 리워드예요';
  END IF;
  IF r_stock <= 0 THEN
    RAISE EXCEPTION '재고가 없어요';
  END IF;
  IF COALESCE(bal,0) < r_cost THEN
    RAISE EXCEPTION '나다움 포인트가 부족해요';
  END IF;
  -- 본인 확인: 이름·생년월일 일치 (가입 정보가 비어 있는 항목은 비교하지 않음)
  IF NEW.input_name IS NULL OR NEW.input_birth IS NULL OR NEW.ship_phone IS NULL THEN
    RAISE EXCEPTION '이름, 생년월일, 받을 휴대폰번호를 모두 입력해 주세요';
  END IF;
  IF p_name IS NOT NULL AND regexp_replace(NEW.input_name, '\s', '', 'g') <> regexp_replace(p_name, '\s', '', 'g') THEN
    RAISE EXCEPTION '이름이나 생년월일이 가입할 때 적은 정보와 달라요';
  END IF;
  IF p_birth IS NOT NULL AND NEW.input_birth <> p_birth THEN
    RAISE EXCEPTION '이름이나 생년월일이 가입할 때 적은 정보와 달라요';
  END IF;
  in_phone := regexp_replace(NEW.ship_phone, '\D', '', 'g');
  IF length(in_phone) < 10 THEN
    RAISE EXCEPTION '휴대폰번호를 끝까지 입력해 주세요';
  END IF;
  NEW.ship_phone := in_phone;
  NEW.phone_differs := (in_phone <> COALESCE(regexp_replace(p_phone, '\D', '', 'g'), ''));
  NEW.input_name := NULL;
  NEW.input_birth := NULL;
  PERFORM _mark_nadaeum_trusted();
  UPDATE profiles SET nadaeum = nadaeum - r_cost WHERE id = NEW.user_id;
  UPDATE rewards SET stock = stock - 1 WHERE id = NEW.reward_id;
  INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (NEW.user_id, -r_cost, '리워드 교환: ' || r_title);
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- =====================================================
-- [마이그레이션 2026-12-02a] 루틴 인증 예시 사진 — 카드 썸네일(cover_image_url)과 따로 보관
-- =====================================================

-- 루틴 상세의 「이렇게 인증해 주세요」 아래에 보여줄 예시 사진 주소 (Storage는 기존 routine-covers 버킷 그대로 사용)
-- 기존 루틴은 NULL로 두면 예시 사진 칸이 안 보임
ALTER TABLE routines ADD COLUMN IF NOT EXISTS example_image_url text;

-- =====================================================
-- [마이그레이션 2026-12-02b] 관리자 푸시 알림 확대 — 회원가입·끗짱 승인 요청·서류 제출·루틴 신청(담당 끗짱 포함)
-- 요청: "한끗루틴, 한끗루틴관리자 홈화면 알림으로, 회원가입했거나 루틴 신청자 알림이 오면 좋겠어"
--   · 받는 사람: 관리자 2계정(한끗루틴 앱·관리자 앱 홈 화면 양쪽) + 루틴 신청은 그 루틴 담당 끗짱에게도
--   · 받는 일: ① 회원가입(이메일은 가입 즉시, 카카오는 추가 정보 입력을 마친 때) ② 끗짱 가입 승인 요청
--             ③ 학교밖 확인 서류 제출 ④ 루틴 참여 신청(이미 관리자에겐 갔고, 담당 끗짱에게 추가)
--   · 관리자 앱(admin.html)은 push_subscriptions.app = 'admin' 으로 구독 — 같은 알림이라도 눌렀을 때
--     열 주소를 따로 지정(admin_url). admin_url 이 없는 알림(인증글·댓글 등)은 관리자 앱으로는 보내지 않음
--   · send-push 함수도 다시 배포해야 이 구분이 적용됨(supabase functions deploy send-push)
-- =====================================================
ALTER TABLE push_subscriptions ADD COLUMN IF NOT EXISTS app text NOT NULL DEFAULT 'routine';

-- notify_push: 관리자 앱용 주소(push_admin_url) 추가 — 기존 호출(3~4개 인자)은 그대로 동작
DROP FUNCTION IF EXISTS notify_push(uuid, text, text, text);
CREATE OR REPLACE FUNCTION notify_push(target_user uuid, push_title text, push_body text, push_url text DEFAULT NULL, push_admin_url text DEFAULT NULL)
RETURNS void AS $$
DECLARE
  sr_key text;
BEGIN
  INSERT INTO notifications(user_id, title, body, link) VALUES (target_user, push_title, push_body, push_url);
  SELECT decrypted_secret INTO sr_key FROM vault.decrypted_secrets WHERE name = 'sr_key_for_push';
  IF sr_key IS NULL THEN RETURN; END IF;
  PERFORM net.http_post(
    url := 'https://ynqvhsffoesjzefitafv.supabase.co/functions/v1/send-push',
    headers := jsonb_build_object('Content-Type', 'application/json', 'Authorization', 'Bearer ' || sr_key),
    body := jsonb_build_object('user_id', target_user, 'title', push_title, 'body', push_body,
                               'url', coalesce(push_url, '/youthit-routine/?tab=my'),
                               'admin_url', push_admin_url)
  );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
REVOKE EXECUTE ON FUNCTION notify_push(uuid, text, text, text, text) FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION notify_push(uuid, text, text, text, text) FROM authenticated;
REVOKE EXECUTE ON FUNCTION notify_push(uuid, text, text, text, text) FROM anon;

-- notify_admins: 관리자 앱용 주소(a_admin_url) 추가
DROP FUNCTION IF EXISTS notify_admins(text, text, text, uuid[]);
CREATE OR REPLACE FUNCTION notify_admins(a_title text, a_body text, a_url text, skip_ids uuid[] DEFAULT '{}', a_admin_url text DEFAULT NULL)
RETURNS void AS $$
DECLARE aid uuid;
BEGIN
  FOR aid IN SELECT admin_user_ids() LOOP
    IF NOT coalesce(aid = ANY(skip_ids), false) THEN
      BEGIN
        PERFORM notify_push(aid, a_title, a_body, a_url, a_admin_url);
      EXCEPTION WHEN OTHERS THEN
        RAISE WARNING 'notify_admins 실패(무시): %', SQLERRM;
      END;
    END IF;
  END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
REVOKE EXECUTE ON FUNCTION notify_admins(text, text, text, uuid[], text) FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION notify_admins(text, text, text, uuid[], text) FROM authenticated;
REVOKE EXECUTE ON FUNCTION notify_admins(text, text, text, uuid[], text) FROM anon;

-- ① 회원가입 / ② 끗짱 가입 승인 요청 — 이메일 가입은 INSERT 때 이미 동의 시각이 있고,
--    카카오 가입은 추가 정보 입력(동의 체크 포함)을 마칠 때 privacy_agreed_at 이 채워짐 → 그 순간 한 번만 알림
CREATE OR REPLACE FUNCTION on_profile_signup_notify_admins() RETURNS TRIGGER AS $$
DECLARE role_label text;
BEGIN
  IF TG_OP = 'INSERT' THEN
    IF NEW.privacy_agreed_at IS NULL THEN RETURN NEW; END IF;
  ELSE
    IF OLD.privacy_agreed_at IS NOT NULL OR NEW.privacy_agreed_at IS NULL THEN RETURN NEW; END IF;
  END IF;
  role_label := CASE NEW.role WHEN 'kkutjjang' THEN '끗짱' WHEN 'observer' THEN '참관' ELSE '청소년' END;
  IF NEW.role = 'kkutjjang' AND NEW.kkutjjang_status = 'pending' THEN
    PERFORM notify_admins(
      '🙋 끗짱 가입 승인 요청',
      coalesce(NEW.name, '누군가') || '님이 끗짱으로 가입했어요 (승인 대기)',
      '/routine/', ARRAY[NEW.id], '/routine/admin.html?tab=kkutjjang'
    );
  ELSE
    PERFORM notify_admins(
      '🎉 새 회원이 가입했어요',
      coalesce(NEW.name, '누군가') || '님 (' || role_label || ')',
      '/routine/', ARRAY[NEW.id], '/routine/admin.html?tab=' || CASE NEW.role WHEN 'kkutjjang' THEN 'kkutjjang' WHEN 'observer' THEN 'observer' ELSE 'youth' END
    );
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_profile_signup_notify_admins ON profiles;
CREATE TRIGGER trg_profile_signup_notify_admins AFTER INSERT OR UPDATE OF privacy_agreed_at ON profiles
  FOR EACH ROW EXECUTE FUNCTION on_profile_signup_notify_admins();

-- ② 끗짱 승인 요청 — 반려된 뒤 다시 신청해 pending 이 되는 경우(처음 가입은 위 트리거가 알림)
CREATE OR REPLACE FUNCTION on_kkutjjang_reapply_notify_admins() RETURNS TRIGGER AS $$
BEGIN
  IF NEW.kkutjjang_status = 'pending' AND OLD.kkutjjang_status IS DISTINCT FROM 'pending' AND OLD.privacy_agreed_at IS NOT NULL THEN
    PERFORM notify_admins(
      '🙋 끗짱 가입 승인 요청',
      coalesce(NEW.name, '누군가') || '님이 끗짱 승인을 다시 요청했어요',
      '/routine/', ARRAY[NEW.id], '/routine/admin.html?tab=kkutjjang'
    );
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_kkutjjang_reapply_notify_admins ON profiles;
CREATE TRIGGER trg_kkutjjang_reapply_notify_admins AFTER UPDATE OF kkutjjang_status ON profiles
  FOR EACH ROW EXECUTE FUNCTION on_kkutjjang_reapply_notify_admins();

-- ③ 학교밖 확인 서류 제출(심사 대기) — 반려 후 다시 올린 경우 포함
CREATE OR REPLACE FUNCTION on_verify_doc_notify_admins() RETURNS TRIGGER AS $$
BEGIN
  IF NEW.verify_status = 'pending' AND OLD.verify_status IS DISTINCT FROM 'pending' THEN
    PERFORM notify_admins(
      '📄 학교밖 확인 서류가 올라왔어요',
      coalesce(NEW.name, '누군가') || '님이 서류를 제출했어요 (심사 대기)',
      '/routine/', ARRAY[NEW.id], '/routine/admin.html?tab=youth'
    );
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_verify_doc_notify_admins ON profiles;
CREATE TRIGGER trg_verify_doc_notify_admins AFTER UPDATE OF verify_status ON profiles
  FOR EACH ROW EXECUTE FUNCTION on_verify_doc_notify_admins();

-- ④ 루틴 참여 신청 — 관리자(앱·관리자 앱 모두) + 그 루틴 담당 끗짱(led_by, 없으면 created_by)
--    담당 끗짱이 관리자이면 관리자 알림으로 이미 받으므로 따로 보내지 않음
CREATE OR REPLACE FUNCTION on_participant_apply_notify_admins() RETURNS TRIGGER AS $$
DECLARE who text; r_title text; leader uuid;
BEGIN
  IF NEW.status <> 'pending' THEN RETURN NEW; END IF;
  IF TG_OP = 'UPDATE' THEN
    IF OLD.status IS NOT DISTINCT FROM 'pending' THEN RETURN NEW; END IF;
  END IF;
  SELECT name INTO who FROM profiles WHERE id = NEW.user_id;
  SELECT title, coalesce(led_by, created_by) INTO r_title, leader FROM routines WHERE id = NEW.routine_id;
  PERFORM notify_admins(
    '🙋 루틴 참여 신청',
    coalesce(who, '누군가') || '님이 "' || coalesce(r_title, '루틴') || '"에 신청했어요 (승인 대기)',
    '/youthit-routine/?tab=routine',
    ARRAY[NEW.user_id],
    '/routine/admin.html?tab=routine'
  );
  IF leader IS NOT NULL AND leader <> NEW.user_id AND NOT EXISTS (SELECT 1 FROM admin_user_ids() a WHERE a = leader) THEN
    BEGIN
      PERFORM notify_push(
        leader,
        '🙋 새 신청자가 있어요',
        coalesce(who, '누군가') || '님이 "' || coalesce(r_title, '루틴') || '"에 신청했어요 (승인 대기)',
        '/routine/?routine=' || NEW.routine_id
      );
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING '담당 끗짱 알림 실패(무시): %', SQLERRM;
    END;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

NOTIFY pgrst, 'reload schema';

-- =====================================================
-- [마이그레이션 2026-12-02c] 파트너 로고 — 이미지(없으면 색을 고른 하트)
-- =====================================================

-- partner_logo_url: 파트너 로고 이미지 주소(Storage는 기존 routine-covers 버킷 그대로)
-- partner_logo_color: 로고가 없을 때 하트 색(#RRGGBB). 둘 다 NULL이면 기본 분홍 하트, 파트너가 없으면 유스보이스 로고
ALTER TABLE routines ADD COLUMN IF NOT EXISTS partner_logo_url text;
ALTER TABLE routines ADD COLUMN IF NOT EXISTS partner_logo_color text;

-- =====================================================
-- [마이그레이션 2026-12-03a] 카카오 알림톡 — 루틴 참여 승인 · 학교밖청소년 서류 승인
-- Edge Function send-alimtalk(솔라피)를 호출. 기존 푸시 알림 트리거와는 별개로 추가(푸시는 그대로 감).
-- 함수·비밀값이 준비되기 전에 켜져 있어도 send-alimtalk가 "설정 안 됨"으로 건너뛰니 안전함.
-- =====================================================

-- 발송 기록(중복 발송 방지 + 문제 추적). 전화번호는 뒤 4자리만 저장. 정책이 없어 앱에서는 못 읽고, 관리자는 SQL로 확인
CREATE TABLE IF NOT EXISTS alimtalk_log (
  id         bigserial PRIMARY KEY,
  user_id    uuid,
  kind       text NOT NULL,
  key        text NOT NULL DEFAULT '',
  status     text NOT NULL,
  detail     text,
  to_tail    text,
  created_at timestamptz DEFAULT now()
);
ALTER TABLE alimtalk_log ENABLE ROW LEVEL SECURITY;
CREATE INDEX IF NOT EXISTS alimtalk_log_dedupe_idx ON alimtalk_log (user_id, kind, key, status);

DROP FUNCTION IF EXISTS notify_alimtalk(uuid, text, bigint);
CREATE OR REPLACE FUNCTION notify_alimtalk(target_user uuid, alim_kind text, alim_routine_id bigint DEFAULT NULL, alim_meeting text DEFAULT NULL)
RETURNS void AS $$
DECLARE sr_key text;
BEGIN
  SELECT decrypted_secret INTO sr_key FROM vault.decrypted_secrets WHERE name = 'sr_key_for_push';
  IF sr_key IS NULL THEN RETURN; END IF;
  PERFORM net.http_post(
    url := 'https://ynqvhsffoesjzefitafv.supabase.co/functions/v1/send-alimtalk',
    headers := jsonb_build_object('Content-Type', 'application/json', 'Authorization', 'Bearer ' || sr_key),
    body := jsonb_build_object('user_id', target_user, 'kind', alim_kind, 'routine_id', alim_routine_id, 'meeting', alim_meeting)
  );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
REVOKE EXECUTE ON FUNCTION notify_alimtalk(uuid, text, bigint, text) FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION notify_alimtalk(uuid, text, bigint, text) FROM authenticated;
REVOKE EXECUTE ON FUNCTION notify_alimtalk(uuid, text, bigint, text) FROM anon;

-- 루틴 참여 승인 (신청 → 승인으로 바뀔 때만)
CREATE OR REPLACE FUNCTION on_participant_approved_alimtalk()
RETURNS TRIGGER AS $$
BEGIN
  IF NEW.status = 'approved' AND NEW.status IS DISTINCT FROM OLD.status THEN
    PERFORM notify_alimtalk(NEW.user_id, 'participation_approved', NEW.routine_id);
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_participant_approved_alimtalk ON routine_participants;
CREATE TRIGGER trg_participant_approved_alimtalk AFTER UPDATE OF status ON routine_participants
  FOR EACH ROW EXECUTE FUNCTION on_participant_approved_alimtalk();

-- 학교밖청소년 서류 승인
CREATE OR REPLACE FUNCTION on_verify_approved_alimtalk()
RETURNS TRIGGER AS $$
BEGIN
  IF NEW.verify_status = 'approved' AND NEW.verify_status IS DISTINCT FROM OLD.verify_status THEN
    PERFORM notify_alimtalk(NEW.id, 'verify_approved', NULL);
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_verify_approved_alimtalk ON profiles;
CREATE TRIGGER trg_verify_approved_alimtalk AFTER UPDATE OF verify_status ON profiles
  FOR EACH ROW EXECUTE FUNCTION on_verify_approved_alimtalk();

-- =====================================================
-- [마이그레이션 2026-12-03b] OT·공유회 당일 오전 9시(한국 시간) 알림톡 — 줌 링크가 입력된 루틴만
-- 매일 UTC 00:00(= 한국 09:00)에 실행. 오늘이 OT(kickoff_at)·공유회(closing_at)인 루틴의 승인된 참여자(담당 끗짱 제외)에게
-- 알림톡(meeting_day), 담당 끗짱에게는 앱 푸시. 같은 루틴·같은 모임은 send-alimtalk가 한 번만 보냄.
-- 버튼은 앱의 루틴 화면으로 연결(앱이 모임 24시간 전부터 「줌 열기」를 보여줌). 저녁 리마인드를 켜려면 두 번째 cron을 추가
-- =====================================================
CREATE OR REPLACE FUNCTION send_meeting_day_notices()
RETURNS void AS $$
DECLARE
  r record;
  m record;
  today date := (now() AT TIME ZONE 'Asia/Seoul')::date;
  mtype text;
  at_ts timestamptz;
  label text;
BEGIN
  FOR r IN
    SELECT id, title, led_by, kickoff_at, closing_at
    FROM routines
    WHERE coalesce(archived, false) = false
      AND status IN ('recruit', 'active')
      AND coalesce(meeting_link, '') <> ''
      AND ((kickoff_at AT TIME ZONE 'Asia/Seoul')::date = today OR (closing_at AT TIME ZONE 'Asia/Seoul')::date = today)
  LOOP
    FOREACH mtype IN ARRAY ARRAY['kickoff', 'closing'] LOOP
      at_ts := CASE mtype WHEN 'kickoff' THEN r.kickoff_at ELSE r.closing_at END;
      CONTINUE WHEN at_ts IS NULL OR (at_ts AT TIME ZONE 'Asia/Seoul')::date <> today;
      label := CASE mtype WHEN 'kickoff' THEN '오리엔테이션' ELSE '공유회' END;
      FOR m IN
        SELECT user_id FROM routine_participants
        WHERE routine_id = r.id AND status = 'approved' AND user_id IS DISTINCT FROM r.led_by
      LOOP
        PERFORM notify_alimtalk(m.user_id, 'meeting_day', r.id, mtype);
      END LOOP;
      IF r.led_by IS NOT NULL THEN
        PERFORM notify_push(r.led_by, '오늘 ' || label || '이 있어요',
          '"' || r.title || '" ' || to_char(at_ts AT TIME ZONE 'Asia/Seoul', 'HH24:MI') || ' — 참여자에게 알림톡을 보냈어요.',
          '/routine/?routine=' || r.id);
      END IF;
    END LOOP;
  END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
REVOKE EXECUTE ON FUNCTION send_meeting_day_notices() FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION send_meeting_day_notices() FROM authenticated;
REVOKE EXECUTE ON FUNCTION send_meeting_day_notices() FROM anon;

SELECT cron.unschedule('hankkut-meeting-day')
 WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'hankkut-meeting-day');
SELECT cron.schedule('hankkut-meeting-day', '0 0 * * *', 'SELECT send_meeting_day_notices()');

-- =====================================================
-- [마이그레이션 2026-12-04a] 청소년 인증서류 필수 — 이 날짜 이후 가입한 청소년부터, 루틴 신청 전에 서류 승인 필요
-- · profiles.verify_required: 기존 가입자는 false(면제), 이후 새 가입자는 기본값 true. 본인은 못 바꿈(관리자만)
-- · 루틴 신청(INSERT) 가드: verify_required 인 청소년이 서류 승인(approved) 전이면 신청 거부 — 앱 화면과 별개로 서버에서도 막음
-- · 서류 승인 푸시·관리자 알림 문구를 재학생도 포함하도록 일반화 (알림톡은 send-alimtalk가 재학 상태로 템플릿을 고름)
-- =====================================================
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS verify_required boolean NOT NULL DEFAULT false;
ALTER TABLE profiles ALTER COLUMN verify_required SET DEFAULT true;

CREATE OR REPLACE FUNCTION guard_verify_required() RETURNS TRIGGER AS $$
BEGIN
  IF NEW.verify_required IS DISTINCT FROM OLD.verify_required AND NOT is_admin() THEN
    NEW.verify_required := OLD.verify_required;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_guard_verify_required ON profiles;
CREATE TRIGGER trg_guard_verify_required BEFORE UPDATE ON profiles
  FOR EACH ROW EXECUTE FUNCTION guard_verify_required();

CREATE OR REPLACE FUNCTION guard_participant_apply() RETURNS TRIGGER AS $$
DECLARE
  u_role text; u_verify text; u_required boolean; r_elig text; r_start date; r_end date;
  r_is_free boolean; r_status text;
BEGIN
  SELECT role, verify_status, verify_required INTO u_role, u_verify, u_required FROM profiles WHERE id = NEW.user_id;
  IF u_role IN ('kkutjjang', 'observer') THEN
    RAISE EXCEPTION '끗짱·참관 계정은 루틴에 참여 신청할 수 없어요';
  END IF;
  IF u_role = 'youth' AND COALESCE(u_required, false) AND COALESCE(u_verify, 'none') <> 'approved' AND NOT is_admin() THEN
    RAISE EXCEPTION '청소년 인증서류가 승인된 뒤에 신청할 수 있어요';
  END IF;
  SELECT eligibility, recruit_start_date, recruit_end_date, is_free, status
    INTO r_elig, r_start, r_end, r_is_free, r_status FROM routines WHERE id = NEW.routine_id;
  IF r_elig = 'out_of_school' AND COALESCE(u_verify,'none') <> 'approved' THEN
    RAISE EXCEPTION '학교밖청소년 확인서 승인 후 신청할 수 있어요';
  END IF;
  IF r_is_free THEN
    IF r_status IN ('done','cancelled') THEN
      RAISE EXCEPTION '이 루틴은 더 이상 신청할 수 없어요';
    END IF;
    IF NEW.duration_days IS NULL OR NEW.duration_days NOT IN (5,15,30,66,100) THEN
      RAISE EXCEPTION '참여 기간을 선택해주세요';
    END IF;
  ELSE
    IF r_start IS NOT NULL AND CURRENT_DATE < r_start THEN
      RAISE EXCEPTION '아직 모집 시작 전이에요';
    END IF;
    IF r_end IS NOT NULL AND CURRENT_DATE > r_end THEN
      RAISE EXCEPTION '모집이 마감됐어요';
    END IF;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE OR REPLACE FUNCTION on_verify_status_notify()
RETURNS TRIGGER AS $$
BEGIN
  IF NEW.verify_status IS DISTINCT FROM OLD.verify_status AND NEW.verify_status = 'approved' THEN
    IF NEW.school_status = 'enrolled' THEN
      PERFORM notify_push(NEW.id, '청소년 인증 완료! ✅', '서류 심사가 승인됐어요. 이제 루틴을 신청할 수 있어요.');
    ELSE
      PERFORM notify_push(NEW.id, '학교밖청소년 인증 완료! ✅', '서류 심사가 승인됐어요. 학교밖청소년 전용 루틴에도 참여할 수 있어요.');
    END IF;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE OR REPLACE FUNCTION on_verify_doc_notify_admins() RETURNS TRIGGER AS $$
BEGIN
  IF NEW.verify_status = 'pending' AND OLD.verify_status IS DISTINCT FROM 'pending' THEN
    PERFORM notify_admins(
      '📄 청소년 확인 서류가 올라왔어요',
      coalesce(NEW.name, '누군가') || '님(' || CASE NEW.school_status WHEN 'enrolled' THEN '재학생' WHEN 'alternative' THEN '대안학교' WHEN 'out_of_school' THEN '학교밖' ELSE '재학상태 미입력' END || ')이 서류를 제출했어요 (심사 대기)',
      '/routine/', ARRAY[NEW.id], '/routine/admin.html?tab=youth'
    );
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- [마이그레이션 2026-12-07a] 관리자 계정도 루틴 참여 신청 가능
-- · 신청(INSERT) 가드 guard_participant_apply 에서 「끗짱·참관 계정은 신청 불가」 규칙을 관리자(is_admin)에게는 적용하지 않음
-- · 관리자 계정이 가입 유형상 끗짱이어서 "끗짱·참관 계정은 루틴에 참여 신청할 수 없어요" 오류가 나던 문제 해결 (알림톡 등 실제 흐름 테스트용)
-- · 그 밖의 규칙(모집 기간, 학교밖 전용 루틴의 서류 승인, 참여 기간 선택)은 그대로
-- =====================================================
CREATE OR REPLACE FUNCTION guard_participant_apply() RETURNS TRIGGER AS $$
DECLARE
  u_role text; u_verify text; u_required boolean; r_elig text; r_start date; r_end date;
  r_is_free boolean; r_status text;
BEGIN
  SELECT role, verify_status, verify_required INTO u_role, u_verify, u_required FROM profiles WHERE id = NEW.user_id;
  IF u_role IN ('kkutjjang', 'observer') AND NOT is_admin() THEN
    RAISE EXCEPTION '끗짱·참관 계정은 루틴에 참여 신청할 수 없어요';
  END IF;
  IF u_role = 'youth' AND COALESCE(u_required, false) AND COALESCE(u_verify, 'none') <> 'approved' AND NOT is_admin() THEN
    RAISE EXCEPTION '청소년 인증서류가 승인된 뒤에 신청할 수 있어요';
  END IF;
  SELECT eligibility, recruit_start_date, recruit_end_date, is_free, status
    INTO r_elig, r_start, r_end, r_is_free, r_status FROM routines WHERE id = NEW.routine_id;
  IF r_elig = 'out_of_school' AND COALESCE(u_verify,'none') <> 'approved' THEN
    RAISE EXCEPTION '학교밖청소년 확인서 승인 후 신청할 수 있어요';
  END IF;
  IF r_is_free THEN
    IF r_status IN ('done','cancelled') THEN
      RAISE EXCEPTION '이 루틴은 더 이상 신청할 수 없어요';
    END IF;
    IF NEW.duration_days IS NULL OR NEW.duration_days NOT IN (5,15,30,66,100) THEN
      RAISE EXCEPTION '참여 기간을 선택해주세요';
    END IF;
  ELSE
    IF r_start IS NOT NULL AND CURRENT_DATE < r_start THEN
      RAISE EXCEPTION '아직 모집 시작 전이에요';
    END IF;
    IF r_end IS NOT NULL AND CURRENT_DATE > r_end THEN
      RAISE EXCEPTION '모집이 마감됐어요';
    END IF;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- [마이그레이션 2026-12-07b] 루틴 시작일 오전 9시(한국 시간) 앱 푸시 「오늘부터 루틴이 시작돼요」
-- · 매일 UTC 00:00(= 한국 09:00)에 실행. 오늘이 시작일인 기획루틴(상시 모집 제외)의 승인된 참여자(담당 끗짱 제외)에게 앱 알림
-- · 시작일 당일에 OT가 있는 루틴은 건너뜀 — OT 당일 안내(send_meeting_day_notices)가 대신 나가고, OT에서 루틴을 시작함
-- · 같은 사람·같은 루틴은 하루에 한 번만(수동 재실행해도 중복 안 감). 알림톡은 템플릿 승인 후 별도 추가 예정
-- =====================================================
CREATE OR REPLACE FUNCTION send_routine_start_notices()
RETURNS void AS $$
DECLARE
  r record;
  m record;
  today date := (now() AT TIME ZONE 'Asia/Seoul')::date;
  ttl text := '🚀 오늘부터 루틴 시작!';
BEGIN
  FOR r IN
    SELECT id, title, led_by, kickoff_at
    FROM routines
    WHERE coalesce(archived, false) = false
      AND coalesce(is_free, false) = false
      AND status IN ('recruit', 'active')
      AND start_date = today
      AND NOT (kickoff_at IS NOT NULL AND (kickoff_at AT TIME ZONE 'Asia/Seoul')::date = today)
  LOOP
    FOR m IN
      SELECT user_id FROM routine_participants
      WHERE routine_id = r.id AND status = 'approved' AND user_id IS DISTINCT FROM r.led_by
    LOOP
      CONTINUE WHEN EXISTS (
        SELECT 1 FROM notifications
        WHERE user_id = m.user_id AND title = ttl AND link = '/routine/?routine=' || r.id
          AND (created_at AT TIME ZONE 'Asia/Seoul')::date = today
      );
      PERFORM notify_push(m.user_id, ttl, '"' || r.title || '" 루틴이 오늘 시작돼요. 첫 인증을 남겨 보세요!', '/routine/?routine=' || r.id);
    END LOOP;
  END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
REVOKE EXECUTE ON FUNCTION send_routine_start_notices() FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION send_routine_start_notices() FROM authenticated;
REVOKE EXECUTE ON FUNCTION send_routine_start_notices() FROM anon;

SELECT cron.unschedule('hankkut-routine-start')
 WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'hankkut-routine-start');
SELECT cron.schedule('hankkut-routine-start', '0 0 * * *', 'SELECT send_routine_start_notices()');

-- [마이그레이션 2026-12-07c] OT·공유회 줌 링크 따로 저장 + 당일 안내를 모임별 링크 기준으로
-- · routines.kickoff_link(OT 줌 링크), closing_link(공유회 줌 링크) 추가. 기존 meeting_link 는 예전 앱 호환용으로 남겨 둠(저장 때 OT 링크 우선으로 같이 채움)
-- · 이미 만든 루틴: 일시가 있는 모임에 기존 meeting_link 를 복사
-- · send_meeting_day_notices: 줌 링크가 있는 모임만 알림(OT는 kickoff_link, 공유회는 closing_link, 없으면 예전 meeting_link)
-- =====================================================
ALTER TABLE routines ADD COLUMN IF NOT EXISTS kickoff_link text;
ALTER TABLE routines ADD COLUMN IF NOT EXISTS closing_link text;
UPDATE routines SET kickoff_link = meeting_link
  WHERE kickoff_link IS NULL AND kickoff_at IS NOT NULL AND coalesce(meeting_link, '') <> '';
UPDATE routines SET closing_link = meeting_link
  WHERE closing_link IS NULL AND closing_at IS NOT NULL AND coalesce(meeting_link, '') <> '';

CREATE OR REPLACE FUNCTION send_meeting_day_notices()
RETURNS void AS $$
DECLARE
  r record;
  m record;
  today date := (now() AT TIME ZONE 'Asia/Seoul')::date;
  mtype text;
  at_ts timestamptz;
  link text;
  label text;
BEGIN
  FOR r IN
    SELECT id, title, led_by, kickoff_at, closing_at, kickoff_link, closing_link, meeting_link
    FROM routines
    WHERE coalesce(archived, false) = false
      AND status IN ('recruit', 'active')
      AND ((kickoff_at AT TIME ZONE 'Asia/Seoul')::date = today OR (closing_at AT TIME ZONE 'Asia/Seoul')::date = today)
  LOOP
    FOREACH mtype IN ARRAY ARRAY['kickoff', 'closing'] LOOP
      at_ts := CASE mtype WHEN 'kickoff' THEN r.kickoff_at ELSE r.closing_at END;
      link := coalesce(nullif(CASE mtype WHEN 'kickoff' THEN r.kickoff_link ELSE r.closing_link END, ''), nullif(r.meeting_link, ''));
      CONTINUE WHEN at_ts IS NULL OR (at_ts AT TIME ZONE 'Asia/Seoul')::date <> today OR link IS NULL;
      label := CASE mtype WHEN 'kickoff' THEN '오리엔테이션' ELSE '공유회' END;
      FOR m IN
        SELECT user_id FROM routine_participants
        WHERE routine_id = r.id AND status = 'approved' AND user_id IS DISTINCT FROM r.led_by
      LOOP
        PERFORM notify_alimtalk(m.user_id, 'meeting_day', r.id, mtype);
      END LOOP;
      IF r.led_by IS NOT NULL THEN
        PERFORM notify_push(r.led_by, '오늘 ' || label || '이 있어요',
          '"' || r.title || '" ' || to_char(at_ts AT TIME ZONE 'Asia/Seoul', 'HH24:MI') || ' — 참여자에게 알림톡을 보냈어요.',
          '/routine/?routine=' || r.id);
      END IF;
    END LOOP;
  END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
REVOKE EXECUTE ON FUNCTION send_meeting_day_notices() FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION send_meeting_day_notices() FROM authenticated;
REVOKE EXECUTE ON FUNCTION send_meeting_day_notices() FROM anon;

-- [마이그레이션 2026-12-07d] 루틴 시작일 오전 9시 — 앱 푸시에 더해 알림톡(routine_start)도 발송
-- · send_routine_start_notices(): 승인된 참여자마다 notify_alimtalk(…'routine_start'…) 호출 추가. 대상 규칙은 그대로
--   (오늘이 시작일인 기획루틴, 시작일에 OT가 있으면 제외, 상시 루틴·담당 끗짱 제외)
-- · 템플릿 ID(SOLAPI_TPL_START)가 없으면 send-alimtalk가 건너뛰고 기록만 남김. 같은 사람·루틴은 한 번만 발송
-- =====================================================
CREATE OR REPLACE FUNCTION send_routine_start_notices()
RETURNS void AS $$
DECLARE
  r record;
  m record;
  today date := (now() AT TIME ZONE 'Asia/Seoul')::date;
  ttl text := '🚀 오늘부터 루틴 시작!';
BEGIN
  FOR r IN
    SELECT id, title, led_by, kickoff_at
    FROM routines
    WHERE coalesce(archived, false) = false
      AND coalesce(is_free, false) = false
      AND status IN ('recruit', 'active')
      AND start_date = today
      AND NOT (kickoff_at IS NOT NULL AND (kickoff_at AT TIME ZONE 'Asia/Seoul')::date = today)
  LOOP
    FOR m IN
      SELECT user_id FROM routine_participants
      WHERE routine_id = r.id AND status = 'approved' AND user_id IS DISTINCT FROM r.led_by
    LOOP
      PERFORM notify_alimtalk(m.user_id, 'routine_start', r.id);
      CONTINUE WHEN EXISTS (
        SELECT 1 FROM notifications
        WHERE user_id = m.user_id AND title = ttl AND link = '/routine/?routine=' || r.id
          AND (created_at AT TIME ZONE 'Asia/Seoul')::date = today
      );
      PERFORM notify_push(m.user_id, ttl, '"' || r.title || '" 루틴이 오늘 시작돼요. 첫 인증을 남겨 보세요!', '/routine/?routine=' || r.id);
    END LOOP;
  END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
REVOKE EXECUTE ON FUNCTION send_routine_start_notices() FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION send_routine_start_notices() FROM authenticated;
REVOKE EXECUTE ON FUNCTION send_routine_start_notices() FROM anon;

-- [마이그레이션 2026-12-07e] 학교밖청소년 전용 루틴은 재학 상태가 「학교 밖 청소년」 또는 「대안학교」인 승인자만 신청
-- · 이전엔 서류 승인(verify_status=approved)만 확인해서, 재학 중으로 승인된 청소년도 학교밖 전용 루틴에 신청할 수 있었음
-- · 관리자 승인 화면에서 재학 상태를 확정하도록 바꾼 것(2026-12-07)과 짝. 관리자 계정은 예외(테스트용)
-- · 기존 참여자는 건드리지 않음(신규 신청만 막음). 전체 대상 루틴(eligibility='all')은 변화 없음
CREATE OR REPLACE FUNCTION guard_participant_apply() RETURNS TRIGGER AS $$
DECLARE
  u_role text; u_verify text; u_required boolean; u_school text; r_elig text; r_start date; r_end date;
  r_is_free boolean; r_status text;
BEGIN
  SELECT role, verify_status, verify_required, school_status INTO u_role, u_verify, u_required, u_school FROM profiles WHERE id = NEW.user_id;
  IF u_role IN ('kkutjjang', 'observer') AND NOT is_admin() THEN
    RAISE EXCEPTION '끗짱·참관 계정은 루틴에 참여 신청할 수 없어요';
  END IF;
  IF u_role = 'youth' AND COALESCE(u_required, false) AND COALESCE(u_verify, 'none') <> 'approved' AND NOT is_admin() THEN
    RAISE EXCEPTION '청소년 인증서류가 승인된 뒤에 신청할 수 있어요';
  END IF;
  SELECT eligibility, recruit_start_date, recruit_end_date, is_free, status
    INTO r_elig, r_start, r_end, r_is_free, r_status FROM routines WHERE id = NEW.routine_id;
  IF r_elig = 'out_of_school' AND COALESCE(u_verify,'none') <> 'approved' THEN
    RAISE EXCEPTION '학교밖청소년 확인서 승인 후 신청할 수 있어요';
  END IF;
  IF r_elig = 'out_of_school' AND COALESCE(u_school,'') NOT IN ('out_of_school','alternative') AND NOT is_admin() THEN
    RAISE EXCEPTION '학교밖청소년 전용 루틴이에요. 재학 중인 청소년은 신청할 수 없어요';
  END IF;
  IF r_is_free THEN
    IF r_status IN ('done','cancelled') THEN
      RAISE EXCEPTION '이 루틴은 더 이상 신청할 수 없어요';
    END IF;
    IF NEW.duration_days IS NULL OR NEW.duration_days NOT IN (5,15,30,66,100) THEN
      RAISE EXCEPTION '참여 기간을 선택해주세요';
    END IF;
  ELSE
    IF r_start IS NOT NULL AND CURRENT_DATE < r_start THEN
      RAISE EXCEPTION '아직 모집 시작 전이에요';
    END IF;
    IF r_end IS NOT NULL AND CURRENT_DATE > r_end THEN
      RAISE EXCEPTION '모집이 마감됐어요';
    END IF;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- [마이그레이션 2026-12-07f] 관리자 계정 삭제 기록(admin_delete_log)
-- · 관리자가 admin.html에서 계정을 삭제할 때마다(Edge Function admin-delete-user) 한 줄 남김
-- · 이름·연락처 등 개인정보는 저장하지 않음 — 삭제한 관리자 이메일, 삭제된 계정의 역할, 함께 지워진 기록 건수만
-- · RLS를 켜고 정책을 만들지 않음 → 앱/관리자 화면에서는 읽을 수 없고 service role(Edge Function)과 SQL Editor에서만 접근
CREATE TABLE IF NOT EXISTS admin_delete_log (
  id           bigint PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  deleted_at   timestamptz NOT NULL DEFAULT now(),
  admin_email  text,
  target_role  text,
  participants int NOT NULL DEFAULT 0,
  certs        int NOT NULL DEFAULT 0,
  comments     int NOT NULL DEFAULT 0,
  posts        int NOT NULL DEFAULT 0,
  forced       boolean NOT NULL DEFAULT false
);
ALTER TABLE admin_delete_log ENABLE ROW LEVEL SECURITY;

-- ============================================================
-- 마이그레이션 2026-12-07g: 후원 기관(이름+로고) 추가 — 카드 위쪽은 후원 기관, 비우면 유스보이스 로고
--   파트너 기관(partner_org)은 로고 없이 글자만(끗짱 아래 💗). partner_logo_*는 더 이상 화면에 안 쓰지만 데이터는 그대로 둠
-- ============================================================
ALTER TABLE routines ADD COLUMN IF NOT EXISTS sponsor_org text;
ALTER TABLE routines ADD COLUMN IF NOT EXISTS sponsor_logo_url text;
ALTER TABLE routines ADD COLUMN IF NOT EXISTS sponsor_logo_color text;

-- ============================================================
-- 마이그레이션 2026-12-08a: Slack 일일 리포트를 「공통 → 루틴별」 구조로 개편 (build_daily_report 다시 등록)
--   공통: 새로 가입한 인원(학교 밖·대안학교·재학·끗짱·참관) · 어제 청소년 인증 · 처리할 것 · 오늘 일정
--   루틴별: 진행 중인 루틴과 7일 안에 시작하는 루틴마다 인원·일정·어제 인증·사흘 이상 인증 없는 청소년·댓글 없는 인증
--   - 새 가입 인원 = 어제(한국 시간) 가입한 계정. 청소년은 통계 제외 계정·관리자 제외, 재학 구분을 아직 안 고른 계정은 「구분 미선택」(있을 때만 줄 표시)
--   - 닉네임만 씀(실명·연락처·학교 이름 없음). 항목 하나가 실패해도 리포트는 나감
--   - 미리보기(Slack으로 안 보냄): SELECT build_daily_report();   주간 리포트는 그대로
-- ============================================================
CREATE OR REPLACE FUNCTION build_daily_report() RETURNS text AS $$
DECLARE
  v_today date := (now() AT TIME ZONE 'Asia/Seoul')::date;
  v_y     date := (now() AT TIME ZONE 'Asia/Seoul')::date - 1;
  v_dow   text := (ARRAY['일','월','화','수','목','금','토'])[extract(dow FROM (now() AT TIME ZONE 'Asia/Seoul')::date - 1)::int + 1];
  v_out   text;
  v_all   text;
  v_blk   text;
  v_t     text;
  v_a int; v_b int; v_c int; v_d int; v_e int; n int;
  r record; q record;
BEGIN
  v_out := '*📋 한끗루틴 일일 리포트* · ' || to_char(v_y, 'MM/DD') || '(' || v_dow || ') 기준' || E'\n';

  -- ━━ 공통 ━━
  v_out := v_out || E'\n*━━ 공통 ━━*\n';

  -- 1. 새로 가입한 인원 (어제 가입)
  BEGIN
    SELECT count(*) FILTER (WHERE role = 'youth' AND school_status = 'out_of_school'),
           count(*) FILTER (WHERE role = 'youth' AND school_status = 'alternative'),
           count(*) FILTER (WHERE role = 'youth' AND school_status = 'enrolled'),
           count(*) FILTER (WHERE role = 'youth' AND school_status IS NULL),
           count(*) FILTER (WHERE role IN ('kkutjjang', 'observer'))
      INTO v_a, v_b, v_c, v_e, v_d
      FROM profiles
     WHERE (created_at AT TIME ZONE 'Asia/Seoul')::date = v_y
       AND id NOT IN (SELECT admin_user_ids())
       AND NOT (role = 'youth' AND exclude_from_stats);
    v_out := v_out || E'\n*🆕 새로 가입한 인원 ' || (v_a + v_b + v_c + v_d + v_e) || E'명*\n'
      || '• 학교 밖 ' || v_a || E'명\n'
      || '• 대안학교 ' || v_b || E'명\n'
      || '• 재학 ' || v_c || E'명\n'
      || '• 끗짱·참관 ' || v_d || E'명\n'
      || CASE WHEN v_e > 0 THEN '• 구분 미선택 ' || v_e || E'명\n' ELSE '' END;
  EXCEPTION WHEN OTHERS THEN v_out := v_out || E'\n*🆕 새로 가입한 인원*\n• (못 만들었어요)\n';
  END;

  -- 2. 어제 청소년 인증 (지난주 같은 요일 비교)
  BEGIN
    SELECT count(*) INTO v_a FROM report_youth_certs() WHERE d = v_y;
    SELECT count(*) INTO v_b FROM report_youth_certs() WHERE d = v_y - 7;
    v_out := v_out || E'\n*📊 어제 청소년 인증* ' || v_a || '건 (지난주 같은 요일 ' || v_b || E'건)\n';
  EXCEPTION WHEN OTHERS THEN v_out := v_out || E'\n*📊 어제 청소년 인증*\n• (못 만들었어요)\n';
  END;

  -- 3. 처리할 것
  BEGIN
    SELECT count(*), COALESCE(max(v_today - (rp.joined_at AT TIME ZONE 'Asia/Seoul')::date), 0) INTO n, v_a
      FROM routine_participants rp
      JOIN routines ro ON ro.id = rp.routine_id
      JOIN profiles pr ON pr.id = rp.user_id AND pr.role = 'youth'
     WHERE rp.status = 'pending' AND ro.status <> 'cancelled' AND (ro.is_free OR ro.end_date >= v_today);
    v_out := v_out || E'\n*🛎️ 처리할 것*' || E'\n'
      || '• 루틴 참여 신청 승인 대기 ' || n || '건' || CASE WHEN n > 0 THEN ' (가장 오래된 것 ' || v_a || '일 전)' ELSE '' END || E'\n'
      || '• 끗짱·참관 가입 승인 대기 ' || (SELECT count(*) FROM profiles WHERE role IN ('kkutjjang', 'observer') AND kkutjjang_status = 'pending') || E'건\n'
      || '• 학교밖청소년 서류 확인 대기 ' || (SELECT count(*) FROM profiles WHERE role = 'youth' AND verify_status = 'pending') || E'건\n';
  EXCEPTION WHEN OTHERS THEN v_out := v_out || E'\n*🛎️ 처리할 것*\n• (못 만들었어요)\n';
  END;

  -- 4. 오늘 일정 (OT·클로징, 오늘·내일 마지막 날)
  BEGIN
    v_t := '';
    FOR r IN
      SELECT title, '🚀 OT' AS kind, kickoff_at AS ts FROM routines
       WHERE status <> 'cancelled' AND kickoff_at IS NOT NULL AND (kickoff_at AT TIME ZONE 'Asia/Seoul')::date = v_today
      UNION ALL
      SELECT title, '🎉 클로징', closing_at FROM routines
       WHERE status <> 'cancelled' AND closing_at IS NOT NULL AND (closing_at AT TIME ZONE 'Asia/Seoul')::date = v_today
      ORDER BY 3
    LOOP
      v_t := v_t || '• ' || r.kind || ' · ' || r.title || ' · ' || to_char(r.ts AT TIME ZONE 'Asia/Seoul', 'HH24:MI') || E'\n';
    END LOOP;
    FOR r IN
      SELECT title, end_date FROM routines
       WHERE NOT is_free AND status <> 'cancelled' AND end_date BETWEEN v_today AND v_today + 1
       ORDER BY end_date, title
    LOOP
      v_t := v_t || '• 🏁 ' || r.title || ' — ' || CASE WHEN r.end_date = v_today THEN '오늘 마지막 날' ELSE '내일 마지막 날' END || E'\n';
    END LOOP;
    IF v_t <> '' THEN v_out := v_out || E'\n*🤝 오늘 일정*\n' || v_t; END IF;
  EXCEPTION WHEN OTHERS THEN NULL;
  END;

  -- ━━ 루틴별 ━━ (진행 중 → 곧 시작(7일 안), 취소된 루틴·이미 끝난 루틴 제외)
  v_out := v_out || E'\n*━━ 루틴별 ━━*\n';
  v_all := '';
  FOR r IN
    SELECT * FROM (
      SELECT ro.id, ro.title, ro.is_free, ro.start_date, ro.end_date, ro.recruit_end_date,
             ro.max_people, ro.min_people, ro.kickoff_at, ro.closing_at, ro.led_by,
             CASE WHEN NOT ro.is_free AND ro.start_date <= v_y AND ro.end_date >= v_y THEN 1
                  WHEN ro.is_free AND EXISTS (SELECT 1 FROM report_active_parts(v_y) a WHERE a.routine_id = ro.id) THEN 1
                  WHEN NOT ro.is_free AND ro.start_date BETWEEN v_today AND v_today + 7 THEN 2
                  ELSE 3 END AS grp
        FROM routines ro
       WHERE ro.status <> 'cancelled'
    ) t
     WHERE grp < 3
     ORDER BY grp, start_date NULLS LAST, title
  LOOP
    BEGIN
      -- 제목줄
      v_blk := CASE WHEN r.grp = 1 THEN '🏃 ' ELSE '🌱 ' END || '*' || r.title || '*';
      IF r.is_free THEN
        v_blk := v_blk || ' · 상시 루틴';
      ELSIF r.grp = 1 THEN
        v_blk := v_blk || ' · ' || CASE WHEN r.end_date = v_y THEN '어제 종료'
                                        WHEN r.end_date = v_today THEN '오늘 마지막 날'
                                        ELSE (v_today - r.start_date + 1) || '일차 / ' || (r.end_date - r.start_date + 1) || '일' END
                         || ' (' || to_char(r.start_date, 'MM/DD') || '~' || to_char(r.end_date, 'MM/DD') || ')';
      ELSE
        v_blk := v_blk || ' · ' || CASE WHEN r.start_date = v_today THEN '오늘 시작' ELSE '시작 D-' || (r.start_date - v_today) END
                         || ' (' || to_char(r.start_date, 'MM/DD') || ')';
      END IF;
      IF r.led_by IS NOT NULL THEN v_blk := v_blk || ' · 담당 ' || COALESCE(report_nick(r.led_by), '-') || ' 끗짱'; END IF;
      v_blk := v_blk || E'\n';

      -- 인원
      SELECT count(*) FILTER (WHERE rp.status = 'approved'), count(*) FILTER (WHERE rp.status = 'pending')
        INTO v_a, v_b
        FROM routine_participants rp
        JOIN profiles pr ON pr.id = rp.user_id AND pr.role = 'youth' AND NOT pr.exclude_from_stats
       WHERE rp.routine_id = r.id;
      v_blk := v_blk || '• 인원 승인 ' || v_a || '/' || COALESCE(r.max_people::text, '—') || '명'
               || CASE WHEN v_b > 0 THEN ' · 승인 대기 ' || v_b || '명' ELSE '' END
               || CASE WHEN r.recruit_end_date IS NOT NULL AND r.recruit_end_date >= v_today THEN ' · 모집마감 ' || to_char(r.recruit_end_date, 'MM/DD') ELSE '' END
               || CASE WHEN r.grp = 2 AND v_a < COALESCE(r.min_people, 3) THEN ' ⚠️ 최소 ' || COALESCE(r.min_people, 3) || '명 미달' ELSE '' END
               || E'\n';

      -- 앞으로 남은 OT·공유회 일정
      v_t := '';
      IF r.kickoff_at IS NOT NULL AND (r.kickoff_at AT TIME ZONE 'Asia/Seoul')::date >= v_today THEN
        v_t := v_t || '🚀 OT ' || to_char(r.kickoff_at AT TIME ZONE 'Asia/Seoul', 'MM/DD HH24:MI');
      END IF;
      IF r.closing_at IS NOT NULL AND (r.closing_at AT TIME ZONE 'Asia/Seoul')::date >= v_today THEN
        v_t := v_t || CASE WHEN v_t <> '' THEN ' · ' ELSE '' END || '🎉 공유회 ' || to_char(r.closing_at AT TIME ZONE 'Asia/Seoul', 'MM/DD HH24:MI');
      END IF;
      IF v_t <> '' THEN v_blk := v_blk || '• 일정 ' || v_t || E'\n'; END IF;

      IF r.grp = 1 THEN
        -- 어제 인증한 사람 수
        WITH ap AS (SELECT * FROM report_active_parts(v_y) WHERE routine_id = r.id),
             yc AS (SELECT * FROM report_youth_certs() WHERE d = v_y AND routine_id = r.id)
        SELECT count(DISTINCT ap.user_id),
               count(DISTINCT ap.user_id) FILTER (WHERE EXISTS (SELECT 1 FROM yc WHERE yc.user_id = ap.user_id))
          INTO v_b, v_c
          FROM ap;
        v_blk := v_blk || '• 어제 인증 ' || v_c || '/' || v_b || E'명\n';

        -- 사흘 이상 인증이 없는 청소년
        v_t := ''; n := 0;
        FOR q IN
          WITH yc AS (SELECT * FROM report_youth_certs() WHERE routine_id = r.id),
               ap AS (SELECT * FROM report_active_parts(v_y) WHERE routine_id = r.id)
          SELECT report_nick(ap.user_id) AS nick,
                 (v_y - COALESCE(lc.d, ap.since_d - 1)) AS gap
            FROM ap
            LEFT JOIN LATERAL (SELECT max(yc.d) AS d FROM yc WHERE yc.user_id = ap.user_id) lc ON true
           WHERE ap.start_d <= v_y AND (v_y - COALESCE(lc.d, ap.since_d - 1)) >= 3
           ORDER BY gap DESC, nick
        LOOP
          n := n + 1;
          IF n <= 8 THEN v_t := v_t || q.nick || '(' || q.gap || '일째), '; END IF;
        END LOOP;
        v_blk := v_blk || CASE WHEN n = 0 THEN E'• 🔔 사흘 이상 인증 없음 0명 👍\n'
                    ELSE '• 🔔 사흘 이상 인증 없음 ' || n || '명: ' || rtrim(v_t, ', ')
                         || CASE WHEN n > 8 THEN ' 외 ' || (n - 8) || '명' ELSE '' END || E'\n' END;

        -- 댓글 없이 지나간 어제 인증
        SELECT count(*) INTO v_c
          FROM report_youth_certs() yc
         WHERE yc.d = v_y AND yc.routine_id = r.id
           AND NOT EXISTS (SELECT 1 FROM cert_comments m WHERE m.cert_id = yc.id AND m.user_id <> yc.user_id);
        v_blk := v_blk || '• 💬 댓글 없이 지나간 어제 인증 ' || v_c || '건' || CASE WHEN v_c = 0 THEN ' 👍' ELSE '' END || E'\n';
      END IF;

      v_all := v_all || E'\n' || v_blk;
    EXCEPTION WHEN OTHERS THEN
      v_all := v_all || E'\n• (' || r.title || ' 정보를 못 만들었어요)\n';
    END;
  END LOOP;
  v_out := v_out || COALESCE(NULLIF(v_all, ''), E'\n• 진행 중이거나 곧 시작하는 루틴이 없어요\n');

  RETURN v_out;
END;
$$ LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public;


-- =====================================================
-- [마이그레이션 2026-12-08b] 주간 리포트 개편 — 성과(누적·이번 주) · 후기 · 후원 기관별 → 루틴별 → 운영
-- 정책(사용자 결정): 누적은 서비스 시작부터 전부(관리자·테스트·통계 제외 청소년만 뺌). 후기는 매주 1~2개만(없는 주는 구역 생략),
--   Slack에는 닉네임+앞부분 발췌(내부 공유). 카드뉴스 이미지에는 관리자가 직접 골라 넣음(닉네임 없이, 본인 동의는 따로 확인).
-- · report_impact_stats(from,to,후원기관): 성과 숫자를 한곳에서 계산 — Slack 주간 리포트와 관리자 「성과 카드」가 같은 숫자를 씀.
--   후원 기관을 주면 그 기관 루틴만(비어 있는 후원 기관은 '유스보이스'로 묶음). 가입자 수는 전체일 때만.
-- · report_review_picks(from,to,개수): 기간 안 후기 후보(숨김·20자 미만 제외, 공감 많은 순→긴 순)
-- · admin_impact_stats / admin_review_candidates: 관리자 화면용(is_admin 확인 후 위 함수 호출). 일반 사용자는 실행 불가
-- · build_weekly_report() 전체 교체 — 성과 → 후원 기관별 → 루틴별(인증률·완주 예상·끝난 루틴) → 운영(꾸준한 청소년·처리 대기·한 달 안)
-- 여러 번 실행해도 됨. 미리보기: SELECT build_weekly_report();
-- =====================================================
CREATE OR REPLACE FUNCTION report_impact_stats(p_from date, p_to date, p_sponsor text DEFAULT NULL)
RETURNS jsonb AS $$
  WITH ro AS (
    SELECT id, is_free, led_by, start_date, end_date,
           GREATEST(1, floor((end_date - start_date + 1) * completion_ratio_pct / 100.0))::int AS need
      FROM routines
     WHERE status <> 'cancelled'
       AND (p_sponsor IS NULL OR COALESCE(NULLIF(btrim(sponsor_org), ''), '유스보이스') = p_sponsor)
       AND (is_free OR start_date <= p_to)
  ), pt AS (
    SELECT rp.routine_id, rp.user_id
      FROM routine_participants rp
      JOIN ro ON ro.id = rp.routine_id
      JOIN profiles pr ON pr.id = rp.user_id AND pr.role = 'youth' AND NOT pr.exclude_from_stats
     WHERE rp.status = 'approved' AND rp.user_id IS DISTINCT FROM ro.led_by
       AND rp.user_id NOT IN (SELECT admin_user_ids())
       AND (COALESCE(rp.approved_at, rp.joined_at) AT TIME ZONE 'Asia/Seoul')::date <= p_to
  ), yc AS (
    SELECT y.routine_id, y.user_id, y.d
      FROM report_youth_certs() y JOIN ro ON ro.id = y.routine_id
     WHERE y.d <= p_to
  ), dd AS (
    SELECT pt.user_id, pt.routine_id, ro.end_date, ro.need, ro.is_free,
           (SELECT count(DISTINCT yc.d) FROM yc WHERE yc.routine_id = pt.routine_id AND yc.user_id = pt.user_id) AS days
      FROM pt JOIN ro ON ro.id = pt.routine_id
  ), fin AS (
    SELECT * FROM dd WHERE NOT is_free AND end_date <= p_to
  ), done AS (
    SELECT * FROM fin WHERE days >= need
  )
  SELECT jsonb_build_object(
    'from', p_from, 'to', p_to, 'sponsor', p_sponsor,
    'total', jsonb_build_object(
      'signups', CASE WHEN p_sponsor IS NULL THEN
         (SELECT count(*) FROM profiles pr WHERE pr.role = 'youth' AND NOT pr.exclude_from_stats
             AND pr.id NOT IN (SELECT admin_user_ids()) AND (pr.created_at AT TIME ZONE 'Asia/Seoul')::date <= p_to) END,
      'signups_out', CASE WHEN p_sponsor IS NULL THEN
         (SELECT count(*) FROM profiles pr WHERE pr.role = 'youth' AND NOT pr.exclude_from_stats AND pr.school_status = 'out_of_school'
             AND pr.id NOT IN (SELECT admin_user_ids()) AND (pr.created_at AT TIME ZONE 'Asia/Seoul')::date <= p_to) END,
      'joined',          (SELECT count(DISTINCT user_id) FROM pt),
      'certs',           (SELECT count(*) FROM yc),
      'cert_people',     (SELECT count(DISTINCT user_id) FROM yc),
      'completed_users', (SELECT count(DISTINCT user_id) FROM done),
      'completed_pairs', (SELECT count(*) FROM done),
      'ended_pairs',     (SELECT count(*) FROM fin),
      'routines',        (SELECT count(*) FROM ro),
      'kkutjjang',       (SELECT count(DISTINCT led_by) FROM ro WHERE led_by IS NOT NULL)
    ),
    'period', jsonb_build_object(
      'signups', CASE WHEN p_sponsor IS NULL THEN
         (SELECT count(*) FROM profiles pr WHERE pr.role = 'youth' AND NOT pr.exclude_from_stats
             AND pr.id NOT IN (SELECT admin_user_ids())
             AND (pr.created_at AT TIME ZONE 'Asia/Seoul')::date BETWEEN p_from AND p_to) END,
      'certs',           (SELECT count(*) FROM yc WHERE d >= p_from),
      'cert_people',     (SELECT count(DISTINCT user_id) FROM yc WHERE d >= p_from),
      'completed_pairs', (SELECT count(*) FROM done WHERE end_date >= p_from),
      'ended_routines',  (SELECT count(DISTINCT routine_id) FROM fin WHERE end_date >= p_from)
    )
  )
$$ LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public;

-- 기간 안 후기 후보(청소년 후기, 숨김 제외, 20자 이상) — 공감 많은 순 → 긴 순 → 최신 순
CREATE OR REPLACE FUNCTION report_review_picks(p_from date, p_to date, p_limit int DEFAULT 2)
RETURNS TABLE(post_id bigint, routine_title text, nick text, body text, likes bigint, created_at timestamptz) AS $$
  SELECT p.id, ro.title, report_nick(p.author_id), x.body,
         (SELECT count(*) FROM post_likes l WHERE l.post_id = p.id), p.created_at
    FROM posts p
    JOIN profiles pr ON pr.id = p.author_id AND pr.role = 'youth' AND NOT pr.exclude_from_stats
    LEFT JOIN routines ro ON ro.id = p.routine_id
    CROSS JOIN LATERAL (SELECT btrim(COALESCE(NULLIF(btrim(p.content), ''), p.title, '')) AS body) x
   WHERE p.type = 'review' AND NOT p.hidden
     AND p.author_id NOT IN (SELECT admin_user_ids())
     AND (p.created_at AT TIME ZONE 'Asia/Seoul')::date BETWEEN p_from AND p_to
     AND char_length(x.body) >= 20
   ORDER BY 5 DESC, char_length(x.body) DESC, p.created_at DESC
   LIMIT p_limit
$$ LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public;

-- 관리자 화면용 — 관리자가 아니면 거부
CREATE OR REPLACE FUNCTION admin_impact_stats(p_from date, p_to date, p_sponsor text DEFAULT NULL) RETURNS jsonb AS $$
BEGIN
  IF NOT is_admin() THEN RAISE EXCEPTION '관리자만 볼 수 있어요'; END IF;
  RETURN report_impact_stats(p_from, p_to, p_sponsor);
END;
$$ LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION admin_review_candidates(p_from date, p_to date)
RETURNS TABLE(post_id bigint, routine_title text, nick text, body text, likes bigint, created_at timestamptz) AS $$
BEGIN
  IF NOT is_admin() THEN RAISE EXCEPTION '관리자만 볼 수 있어요'; END IF;
  RETURN QUERY SELECT * FROM report_review_picks(p_from, p_to, 30);
END;
$$ LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public;

REVOKE EXECUTE ON FUNCTION report_impact_stats(date, date, text)   FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION report_review_picks(date, date, int)    FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION admin_impact_stats(date, date, text)    FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION admin_review_candidates(date, date)     FROM PUBLIC, anon;
GRANT  EXECUTE ON FUNCTION admin_impact_stats(date, date, text)    TO authenticated;
GRANT  EXECUTE ON FUNCTION admin_review_candidates(date, date)     TO authenticated;

-- ── 주간 리포트 (개편) ───────────────────────────────────
CREATE OR REPLACE FUNCTION build_weekly_report() RETURNS text AS $$
DECLARE
  v_today date := (now() AT TIME ZONE 'Asia/Seoul')::date;
  v_from  date := (now() AT TIME ZONE 'Asia/Seoul')::date - 6;     -- 오늘을 포함한 7일
  v_out   text;
  v_a int; v_b int; v_u int; v_c int; v_x text; r record; n int;
  s jsonb; s0 jsonb; t jsonb; p jsonb; sp record;
BEGIN
  v_out := '*📊 한끗루틴 주간 리포트* · ' || to_char(v_from, 'MM/DD') || ' ~ ' || to_char(v_today, 'MM/DD') || E'\n';

  -- ━━ 성과 (카드뉴스용) ━━
  v_out := v_out || E'\n*━━ 🌟 성과 (카드뉴스용) ━━*\n';

  -- 1. 누적 · 이번 주
  BEGIN
    s  := report_impact_stats(v_from, v_today);
    s0 := report_impact_stats(v_from - 7, v_today - 7);
    t := s->'total'; p := s->'period';
    v_out := v_out || E'\n*누적* (서비스 시작부터)\n'
      || '• 가입한 청소년 ' || (t->>'signups') || '명 (학교 밖 청소년 ' || (t->>'signups_out') || E'명)\n'
      || '• 루틴에 참여한 청소년 ' || (t->>'joined') || E'명\n'
      || '• 인증 ' || (t->>'certs') || '건 (인증한 청소년 ' || (t->>'cert_people') || E'명)\n'
      || '• 완주 ' || (t->>'completed_users') || '명'
         || CASE WHEN (t->>'ended_pairs')::int > 0
                 THEN ' · 끝난 루틴 기준 완주율 ' || round((t->>'completed_pairs')::numeric * 100 / (t->>'ended_pairs')::int) || '%'
                 ELSE '' END || E'\n'
      || '• 운영한 루틴 ' || (t->>'routines') || '개 · 함께한 끗짱 ' || (t->>'kkutjjang') || E'명\n'
      || E'\n*이번 주*\n'
      || '• 새로 가입한 청소년 +' || (p->>'signups') || E'명\n'
      || '• 인증 +' || (p->>'certs') || '건 (지난주 ' || (s0->'period'->>'certs') || '건) · 인증한 청소년 ' || (p->>'cert_people') || E'명\n'
      || '• 완주 +' || (p->>'completed_pairs') || '명' || CASE WHEN (p->>'ended_routines')::int > 0 THEN ' (이번 주에 끝난 루틴 ' || (p->>'ended_routines') || '개)' ELSE '' END || E'\n';
  EXCEPTION WHEN OTHERS THEN v_out := v_out || E'\n*누적 · 이번 주*\n• (못 만들었어요)\n';
  END;

  -- 2. 이번 주 후기 (1~2개, 없으면 생략) — Slack엔 닉네임과 앞부분만
  BEGIN
    v_x := '';
    FOR r IN SELECT * FROM report_review_picks(v_from, v_today, 2) LOOP
      v_x := v_x || '• “' || left(regexp_replace(r.body, '\s+', ' ', 'g'), 70)
             || CASE WHEN char_length(regexp_replace(r.body, '\s+', ' ', 'g')) > 70 THEN '…' ELSE '' END || '” — '
             || r.nick || COALESCE(' · ' || r.routine_title, '') || CASE WHEN r.likes > 0 THEN ' (공감 ' || r.likes || ')' ELSE '' END || E'\n';
    END LOOP;
    IF v_x <> '' THEN v_out := v_out || E'\n*💬 이번 주 후기* (카드뉴스에 쓸 땐 본인 동의를 먼저 확인해 주세요)\n' || v_x; END IF;
  EXCEPTION WHEN OTHERS THEN NULL;
  END;

  -- 3. 후원 기관별 (후원 기관이 비어 있는 루틴은 유스보이스)
  BEGIN
    v_x := '';
    FOR sp IN
      SELECT DISTINCT COALESCE(NULLIF(btrim(sponsor_org), ''), '유스보이스') AS name
        FROM routines WHERE status <> 'cancelled' AND (is_free OR start_date <= v_today)
       ORDER BY 1
    LOOP
      s := report_impact_stats(v_from, v_today, sp.name);
      t := s->'total'; p := s->'period';
      v_x := v_x || '• ' || sp.name || ' — 루틴 ' || (t->>'routines') || '개 · 참여 ' || (t->>'joined') || '명 · 인증 ' || (t->>'certs')
             || '건 (이번 주 +' || (p->>'certs') || '건)'
             || CASE WHEN (t->>'ended_pairs')::int > 0
                     THEN ' · 완주 ' || (t->>'completed_pairs') || '/' || (t->>'ended_pairs') || '명 (' || round((t->>'completed_pairs')::numeric * 100 / (t->>'ended_pairs')::int) || '%)'
                     ELSE ' · 진행 중' END || E'\n';
    END LOOP;
    IF v_x <> '' THEN v_out := v_out || E'\n*━━ 💗 후원 기관별 ━━*\n' || v_x; END IF;
  EXCEPTION WHEN OTHERS THEN v_out := v_out || E'\n*━━ 💗 후원 기관별 ━━*\n• (못 만들었어요)\n';
  END;

  -- ━━ 루틴별 ━━
  v_out := v_out || E'\n*━━ 루틴별 ━━*\n';

  -- 2. 루틴별 이번 주 인증률 (청소년 참여자 × 그 주의 루틴 일수) · 남은 날
  BEGIN
    v_x := '';
    FOR r IN
      WITH yc AS (SELECT * FROM report_youth_certs() WHERE d BETWEEN v_from AND v_today)
      SELECT ro.title, ro.end_date,
             (SELECT count(*) FROM routine_participants rp JOIN profiles pr ON pr.id = rp.user_id AND pr.role = 'youth' AND NOT pr.exclude_from_stats
               WHERE rp.routine_id = ro.id AND rp.status = 'approved' AND rp.user_id IS DISTINCT FROM ro.led_by) AS p,
             (SELECT count(DISTINCT (yc.user_id, yc.d)) FROM yc WHERE yc.routine_id = ro.id) AS done,
             (LEAST(v_today, ro.end_date) - GREATEST(v_from, ro.start_date) + 1) AS dd
        FROM routines ro
       WHERE NOT ro.is_free AND ro.status <> 'cancelled' AND ro.start_date <= v_today AND ro.end_date >= v_from
       ORDER BY ro.start_date, ro.title
    LOOP
      v_x := v_x || '• ' || r.title || ' — '
             || CASE WHEN r.p * GREATEST(r.dd, 0) > 0 THEN round(r.done * 100.0 / (r.p * r.dd)) || '%' ELSE '—' END
             || ' · 참여 ' || r.p || '명 · ' || CASE WHEN r.end_date >= v_today THEN '종료까지 ' || (r.end_date - v_today) || '일' ELSE '이번 주 종료' END || E'\n';
    END LOOP;
    -- 자유루틴(상시모집)은 루틴 기간이 없어 인증 건수만
    SELECT count(*), count(DISTINCT yc.user_id) INTO v_a, v_u
      FROM report_youth_certs() yc JOIN routines ro ON ro.id = yc.routine_id
     WHERE ro.is_free AND yc.d BETWEEN v_from AND v_today;
    IF v_a > 0 THEN v_x := v_x || '• 자유루틴(상시모집) — 인증 ' || v_a || '건 · ' || v_u || E'명\n'; END IF;
    v_out := v_out || E'\n*루틴별 이번 주 인증률*\n' || COALESCE(NULLIF(v_x, ''), E'• 진행 중인 루틴이 없어요\n');
  EXCEPTION WHEN OTHERS THEN v_out := v_out || E'\n*루틴별 이번 주 인증률*\n• (못 만들었어요)\n';
  END;

  -- 3. 완주 예상 — 지금까지 인증한 날의 속도가 끝까지 이어지면 완주선을 넘을 사람 수 (앱·관리자 통계와 같은 기준:
  --    완주선 = 루틴 일수 × 완주 비율(기본 67%) 내림, 최소 1일). 기획루틴만
  BEGIN
    v_x := '';
    FOR r IN
      WITH rt AS (
        SELECT ro.id, ro.title,
               (ro.end_date - ro.start_date + 1) AS total,
               GREATEST(LEAST(v_today, ro.end_date) - ro.start_date + 1, 1) AS elapsed,
               GREATEST(1, floor((ro.end_date - ro.start_date + 1) * ro.completion_ratio_pct / 100.0))::int AS need
          FROM routines ro WHERE NOT ro.is_free AND ro.status <> 'cancelled' AND ro.start_date <= v_today AND ro.end_date >= v_today
      ), pp AS (
        SELECT rt.title, rt.total, rt.elapsed, rt.need,
               (SELECT count(DISTINCT yc.d) FROM report_youth_certs() yc WHERE yc.routine_id = rt.id AND yc.user_id = rp.user_id) AS d
          FROM rt JOIN routine_participants rp ON rp.routine_id = rt.id AND rp.status = 'approved'
          JOIN profiles pr ON pr.id = rp.user_id AND pr.role = 'youth' AND NOT pr.exclude_from_stats
          JOIN routines ro2 ON ro2.id = rt.id AND rp.user_id IS DISTINCT FROM ro2.led_by
      )
      SELECT title, count(*) AS p,
             count(*) FILTER (WHERE d >= need) AS got,
             count(*) FILTER (WHERE d < need AND d::numeric / elapsed * total >= need) AS likely
        FROM pp GROUP BY title ORDER BY title
    LOOP
      v_x := v_x || '• ' || r.title || ' — 이미 완주선 ' || r.got || '명 · 이 속도면 완주 ' || r.likely || '명 · 전체 ' || r.p || E'명\n';
    END LOOP;
    v_out := v_out || E'\n*🏅 완주 예상* (완주 = 루틴 일수의 67%(루틴마다 다를 수 있음) 이상 인증)\n' || COALESCE(NULLIF(v_x, ''), E'• 진행 중인 루틴이 없어요\n');
  EXCEPTION WHEN OTHERS THEN v_out := v_out || E'\n*🏅 완주 예상*\n• (못 만들었어요)\n';
  END;

  -- 4. 이번 주에 끝난 루틴의 완주 결과 (후원·성과 보고용)
  BEGIN
    v_x := '';
    FOR r IN
      WITH rt AS (
        SELECT ro.id, ro.title, ro.end_date, ro.led_by,
               GREATEST(1, floor((ro.end_date - ro.start_date + 1) * ro.completion_ratio_pct / 100.0))::int AS need
          FROM routines ro WHERE NOT ro.is_free AND ro.status <> 'cancelled' AND ro.end_date BETWEEN v_from AND v_today
      ), pp AS (
        SELECT rt.title, rt.end_date, rt.need,
               (SELECT count(DISTINCT yc.d) FROM report_youth_certs() yc WHERE yc.routine_id = rt.id AND yc.user_id = rp.user_id) AS d
          FROM rt JOIN routine_participants rp ON rp.routine_id = rt.id AND rp.status = 'approved'
          JOIN profiles pr ON pr.id = rp.user_id AND pr.role = 'youth' AND NOT pr.exclude_from_stats AND rp.user_id IS DISTINCT FROM rt.led_by
      )
      SELECT title, end_date, count(*) AS p, count(*) FILTER (WHERE d >= need) AS got
        FROM pp GROUP BY title, end_date ORDER BY end_date, title
    LOOP
      v_x := v_x || '• ' || r.title || ' (' || to_char(r.end_date, 'MM/DD') || ' 종료) — 완주 ' || r.got || '/' || r.p || '명'
             || CASE WHEN r.p > 0 THEN ' (' || round(r.got * 100.0 / r.p) || '%)' ELSE '' END || E'\n';
    END LOOP;
    IF v_x <> '' THEN v_out := v_out || E'\n*🎉 이번 주에 끝난 루틴*\n' || v_x; END IF;
  EXCEPTION WHEN OTHERS THEN v_out := v_out || E'\n*🎉 이번 주에 끝난 루틴*\n• (못 만들었어요)\n';
  END;

  -- ━━ 운영 ━━
  v_out := v_out || E'\n*━━ 운영 ━━*\n';

  -- 5. 이번 주 꾸준한 청소년 (인증한 날이 5일 이상) — 칭찬·응원 거리
  BEGIN
    v_x := ''; n := 0;
    FOR r IN
      SELECT report_nick(user_id) AS nick, count(DISTINCT d) AS days
        FROM report_youth_certs() WHERE d BETWEEN v_from AND v_today
       GROUP BY user_id HAVING count(DISTINCT d) >= 5
       ORDER BY 2 DESC, 1
    LOOP
      n := n + 1;
      IF n <= 10 THEN v_x := v_x || '• ' || r.nick || ' — ' || r.days || E'일\n'; END IF;
    END LOOP;
    v_out := v_out || E'\n*🌟 이번 주 꾸준한 청소년* (5일 이상 인증) ' || n || E'명\n'
             || CASE WHEN n = 0 THEN E'• 아직 없어요\n' ELSE v_x || CASE WHEN n > 10 THEN '• … 외 ' || (n - 10) || E'명\n' ELSE '' END END;
  EXCEPTION WHEN OTHERS THEN v_out := v_out || E'\n*🌟 이번 주 꾸준한 청소년*\n• (못 만들었어요)\n';
  END;

  -- 6. 처리 대기
  BEGIN
    SELECT count(*), COALESCE(max(v_today - (rp.joined_at AT TIME ZONE 'Asia/Seoul')::date), 0) INTO n, v_a
      FROM routine_participants rp
      JOIN routines ro ON ro.id = rp.routine_id
      JOIN profiles pr ON pr.id = rp.user_id AND pr.role = 'youth'
     WHERE rp.status = 'pending' AND ro.status <> 'cancelled' AND (ro.is_free OR ro.end_date >= v_today);
    v_out := v_out || E'\n*🛎️ 처리 대기*' || E'\n'
      || '• 루틴 참여 신청 승인 대기 ' || n || '건' || CASE WHEN n > 0 THEN ' (가장 오래된 것 ' || v_a || '일 전)' ELSE '' END || E'\n'
      || '• 끗짱·참관 가입 승인 대기 ' || (SELECT count(*) FROM profiles WHERE role IN ('kkutjjang', 'observer') AND kkutjjang_status = 'pending') || E'건\n'
      || '• 학교밖청소년 서류 확인 대기 ' || (SELECT count(*) FROM profiles WHERE role = 'youth' AND verify_status = 'pending') || E'건\n';
  EXCEPTION WHEN OTHERS THEN v_out := v_out || E'\n*🛎️ 처리 대기*\n• (못 만들었어요)\n';
  END;

  -- 7. 한 달 안에 끝나는 루틴
  BEGIN
    v_x := '';
    FOR r IN
      SELECT title, end_date FROM routines
       WHERE NOT is_free AND status <> 'cancelled' AND end_date BETWEEN v_today AND v_today + 30
       ORDER BY end_date, title
    LOOP
      v_x := v_x || '• ' || r.title || ' — ' || to_char(r.end_date, 'MM/DD') || ' 종료 (' || (r.end_date - v_today) || E'일 남음)\n';
    END LOOP;
    v_out := v_out || E'\n*🏁 한 달 안에 끝나는 루틴*\n' || COALESCE(NULLIF(v_x, ''), E'• 없어요\n');
  EXCEPTION WHEN OTHERS THEN v_out := v_out || E'\n*🏁 한 달 안에 끝나는 루틴*\n• (못 만들었어요)\n';
  END;

  RETURN v_out;
END;
$$ LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public;

REVOKE EXECUTE ON FUNCTION build_weekly_report() FROM PUBLIC, anon, authenticated;

-- =====================================================
-- [마이그레이션 2026-12-09a] 커뮤니티 읽은 시각을 서버에 저장
-- 카카오톡 앱 안 브라우저처럼 브라우저 저장(localStorage)이 매번 비워지는 곳에서 열면 읽은 글도
-- 새 글로 계산돼 커뮤니티 빨간 배지(9+)가 계속 떴음. 읽은 시각을 프로필에 저장해 어디서 열어도 따라오게 함.
-- 기본값 now() → 이미 있는 계정은 이 SQL을 실행한 시각 이전 글은 모두 읽은 것으로 시작(배지가 한꺼번에 뜨지 않음).
-- 별도 RLS 변경 불필요 — 기존 profiles_update(auth.uid()=id)가 그대로 적용됨(본인만 자기 값 변경).
-- 앱은 이 칸이 없으면 예전처럼 브라우저 저장만 쓰므로, SQL 실행 전에 코드를 먼저 올려도 안전함.
-- =====================================================
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS comm_last_seen_at timestamptz DEFAULT now();

-- =====================================================
-- [마이그레이션 2026-12-09b] OT·공유회 1시간 전 알림톡(meeting_soon)
-- · send_meeting_soon_notices(): 시작까지 50~70분 남은 OT·공유회(줌 링크가 있는 모임)의 승인된 참여자에게 알림톡 `meeting_soon`,
--   담당 끗짱에게는 앱 푸시. pg_cron `hankkut-meeting-soon`이 10분마다 확인(한국 시간과 무관하게 "지금 + 50~70분"으로 계산)
-- · 같은 사람·같은 모임은 send-alimtalk가 `meeting_soon:<루틴번호>:<모임>`으로 한 번만 보냄(아침 9시 `meeting_day`와는 별개)
-- · 템플릿 「모임1시간전안내」 승인 후 비밀값 SOLAPI_TPL_MEETING_SOON을 등록해야 실제 발송됨. 없으면 send-alimtalk가 건너뛰고 기록만 남김
--   (창이 20분이라 건너뜀 기록이 모임·참여자당 최대 2번 쌓일 수 있음)
-- · 담당 끗짱에게도 알림톡(같은 템플릿)과 앱 푸시를 모두 보냄(2026-12-09c에서 알림톡 추가)
-- · 끗짱 푸시는 같은 모임에 한 번만(알림 내역으로 중복 확인). 문구는 알림톡 발송 여부와 무관하게 사실만 적음
-- =====================================================
CREATE OR REPLACE FUNCTION send_meeting_soon_notices()
RETURNS void AS $$
DECLARE
  r record;
  m record;
  mtype text;
  at_ts timestamptz;
  link text;
  label text;
  ttl text;
BEGIN
  FOR r IN
    SELECT id, title, led_by, kickoff_at, closing_at, kickoff_link, closing_link, meeting_link
    FROM routines
    WHERE coalesce(archived, false) = false
      AND status IN ('recruit', 'active')
      AND ((kickoff_at BETWEEN now() + interval '50 minutes' AND now() + interval '70 minutes')
        OR (closing_at BETWEEN now() + interval '50 minutes' AND now() + interval '70 minutes'))
  LOOP
    FOREACH mtype IN ARRAY ARRAY['kickoff', 'closing'] LOOP
      at_ts := CASE mtype WHEN 'kickoff' THEN r.kickoff_at ELSE r.closing_at END;
      link := coalesce(nullif(CASE mtype WHEN 'kickoff' THEN r.kickoff_link ELSE r.closing_link END, ''), nullif(r.meeting_link, ''));
      CONTINUE WHEN at_ts IS NULL OR link IS NULL
        OR at_ts NOT BETWEEN now() + interval '50 minutes' AND now() + interval '70 minutes';
      label := CASE mtype WHEN 'kickoff' THEN '오리엔테이션' ELSE '공유회' END;
      FOR m IN
        SELECT user_id FROM routine_participants
        WHERE routine_id = r.id AND status = 'approved' AND user_id IS DISTINCT FROM r.led_by
      LOOP
        PERFORM notify_alimtalk(m.user_id, 'meeting_soon', r.id, mtype);
      END LOOP;
      IF r.led_by IS NOT NULL THEN
        PERFORM notify_alimtalk(r.led_by, 'meeting_soon', r.id, mtype); -- 담당 끗짱도 알림톡(2026-12-09c)
        ttl := '⏰ 1시간 뒤 ' || label || '이 시작돼요';
        IF NOT EXISTS (
          SELECT 1 FROM notifications
          WHERE user_id = r.led_by AND title = ttl AND link = '/routine/?routine=' || r.id
            AND created_at > now() - interval '3 hours'
        ) THEN
          PERFORM notify_push(r.led_by, ttl,
            '"' || r.title || '" ' || to_char(at_ts AT TIME ZONE 'Asia/Seoul', 'HH24:MI') || ' — 줌 링크를 확인해 주세요.',
            '/routine/?routine=' || r.id);
        END IF;
      END IF;
    END LOOP;
  END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
REVOKE EXECUTE ON FUNCTION send_meeting_soon_notices() FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION send_meeting_soon_notices() FROM authenticated;
REVOKE EXECUTE ON FUNCTION send_meeting_soon_notices() FROM anon;

SELECT cron.unschedule('hankkut-meeting-soon')
 WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'hankkut-meeting-soon');
SELECT cron.schedule('hankkut-meeting-soon', '*/10 * * * *', 'SELECT send_meeting_soon_notices()');

-- =====================================================
-- [마이그레이션 2026-12-09c] 담당 끗짱에게도 OT·공유회 알림톡
-- · send_meeting_day_notices(): 당일 오전 9시 안내에 담당 끗짱 알림톡(meeting_day) 추가. 앱 푸시는 그대로
-- · send_meeting_soon_notices()(2026-12-09b)도 같은 방식(아직 실행 전이라 제자리 수정함)
-- · 같은 템플릿 사용(끗짱 전용 문구 없음). 전화번호가 없거나 형식이 틀린 끗짱은 send-alimtalk가 건너뛰고 기록만 남김
-- · 같은 사람·같은 모임은 send-alimtalk가 한 번만 발송
-- =====================================================
CREATE OR REPLACE FUNCTION send_meeting_day_notices()
RETURNS void AS $$
DECLARE
  r record;
  m record;
  today date := (now() AT TIME ZONE 'Asia/Seoul')::date;
  mtype text;
  at_ts timestamptz;
  link text;
  label text;
BEGIN
  FOR r IN
    SELECT id, title, led_by, kickoff_at, closing_at, kickoff_link, closing_link, meeting_link
    FROM routines
    WHERE coalesce(archived, false) = false
      AND status IN ('recruit', 'active')
      AND ((kickoff_at AT TIME ZONE 'Asia/Seoul')::date = today OR (closing_at AT TIME ZONE 'Asia/Seoul')::date = today)
  LOOP
    FOREACH mtype IN ARRAY ARRAY['kickoff', 'closing'] LOOP
      at_ts := CASE mtype WHEN 'kickoff' THEN r.kickoff_at ELSE r.closing_at END;
      link := coalesce(nullif(CASE mtype WHEN 'kickoff' THEN r.kickoff_link ELSE r.closing_link END, ''), nullif(r.meeting_link, ''));
      CONTINUE WHEN at_ts IS NULL OR (at_ts AT TIME ZONE 'Asia/Seoul')::date <> today OR link IS NULL;
      label := CASE mtype WHEN 'kickoff' THEN '오리엔테이션' ELSE '공유회' END;
      FOR m IN
        SELECT user_id FROM routine_participants
        WHERE routine_id = r.id AND status = 'approved' AND user_id IS DISTINCT FROM r.led_by
      LOOP
        PERFORM notify_alimtalk(m.user_id, 'meeting_day', r.id, mtype);
      END LOOP;
      IF r.led_by IS NOT NULL THEN
        PERFORM notify_alimtalk(r.led_by, 'meeting_day', r.id, mtype);
        PERFORM notify_push(r.led_by, '오늘 ' || label || '이 있어요',
          '"' || r.title || '" ' || to_char(at_ts AT TIME ZONE 'Asia/Seoul', 'HH24:MI') || ' — 참여자에게 알림톡을 보냈어요.',
          '/routine/?routine=' || r.id);
      END IF;
    END LOOP;
  END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- =====================================================
-- [마이그레이션 2026-12-09d] 신청 동기·신청 질문 답변은 관리자·담당 끗짱·본인만 읽게
-- · 문제: 신청 동기(application_note)가 routine_participants에 있어서, 로그인한 사람이면 누구나(다른 끗짱·청소년 포함) API로 읽을 수 있었음
--   (화면에는 관리자만 보이게 막혀 있었지만 서버에서는 열려 있었음). 질문 답변(routine_application_answers)은 본인·관리자만 읽었음
-- · 해결: 신청 동기를 routine_application_answers.note로 옮기고, routine_participants.application_note는 비움.
--   그 표의 읽기 권한을 「본인·관리자·그 루틴의 담당 끗짱」으로 넓힘(담당 끗짱이 신청 동기·답변을 볼 수 있게)
-- · 예전 앱 화면(캐시)이 application_note로 저장해도 트리거가 note로 옮기고 비워서 다시 새지 않음
-- · 앱은 note 칸이 없으면 예전처럼 동작하므로 SQL 실행 전에 코드를 먼저 올려도 안전함
-- =====================================================
ALTER TABLE routine_application_answers ADD COLUMN IF NOT EXISTS note text;

-- 1) 읽기 권한: 본인 + 관리자 + 그 루틴의 담당 끗짱
DROP POLICY IF EXISTS "raa_select" ON routine_application_answers;
CREATE POLICY "raa_select" ON routine_application_answers FOR SELECT USING (
  user_id = auth.uid() OR is_admin()
  OR EXISTS (SELECT 1 FROM routines r WHERE r.id = routine_application_answers.routine_id AND r.led_by = auth.uid())
);

-- 2) 저장될 때 신청 동기를 note로 옮기고 routine_participants에는 남기지 않음
CREATE OR REPLACE FUNCTION move_application_note() RETURNS trigger AS $$
BEGIN
  IF NEW.application_note IS NOT NULL THEN
    IF NEW.application_note <> '' THEN
      INSERT INTO routine_application_answers (routine_id, user_id, answers, note)
        VALUES (NEW.routine_id, NEW.user_id, '[]'::jsonb, NEW.application_note)
        ON CONFLICT (routine_id, user_id) DO UPDATE SET note = EXCLUDED.note, updated_at = now();
    END IF;
    NEW.application_note := NULL;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
REVOKE EXECUTE ON FUNCTION move_application_note() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS trg_move_application_note ON routine_participants;
CREATE TRIGGER trg_move_application_note BEFORE INSERT OR UPDATE OF application_note ON routine_participants
  FOR EACH ROW EXECUTE FUNCTION move_application_note();

-- 3) 이미 쌓인 신청 동기 옮기기(트리거가 처리하도록 같은 값으로 갱신 → note로 이동 + 원래 칸 비움)
UPDATE routine_participants SET application_note = application_note WHERE application_note IS NOT NULL;

-- =====================================================
-- [마이그레이션 2026-12-09e] 같은 인증이 연달아 두 번 저장되는 것 막기
-- · 문제: 인증 저장이 1.6초 간격으로 2번 일어나 참여자 전원에게 「님이 인증했어요」 알림이 2번씩 감(2026-12-09 롱롱님 인증).
--   서버에 중복 인증을 막는 장치가 없었음
-- · 해결: 같은 사람이 같은 루틴에 2분 안에 같은 글(글이 비어 있으면 같은 첫 사진)로 또 저장하면 거절(duplicate_cert, 코드 23505).
--   거절되면 알림 트리거도 돌지 않아 알림이 중복으로 가지 않음. 앱은 이 거절을 「이미 저장됨」으로 보고 오류창 없이 성공 처리
-- · 글이 다르거나 사진만 다른 정상 인증은 막지 않음(글이 비어 있을 땐 사진이 같을 때만 중복으로 봄)
-- · 앱 코드는 SQL 실행 전에도 안전함(거절이 없으면 예전처럼 동작)
-- =====================================================
CREATE OR REPLACE FUNCTION guard_duplicate_cert() RETURNS trigger AS $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM certifications c
    WHERE c.user_id = NEW.user_id AND c.routine_id = NEW.routine_id
      AND c.created_at > now() - interval '2 minutes'
      AND (
        (btrim(coalesce(NEW.content, '')) <> '' AND btrim(coalesce(c.content, '')) = btrim(NEW.content))
        OR (btrim(coalesce(NEW.content, '')) = '' AND btrim(coalesce(c.content, '')) = '' AND NEW.photo_url IS NOT NULL AND c.photo_url = NEW.photo_url)
      )
  ) THEN
    RAISE EXCEPTION 'duplicate_cert' USING ERRCODE = '23505';
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
REVOKE EXECUTE ON FUNCTION guard_duplicate_cert() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS trg_guard_duplicate_cert ON certifications;
CREATE TRIGGER trg_guard_duplicate_cert BEFORE INSERT ON certifications
  FOR EACH ROW EXECUTE FUNCTION guard_duplicate_cert();

-- =====================================================
-- [마이그레이션 2026-12-09f] OT·공유회 출석체크 (담당 끗짱·관리자가 체크, 기록만 남김)
-- · meeting_attendance: 루틴·참여자·모임(kickoff=OT, closing=공유회)별로 한 줄. 체크하면 생기고 취소하면 지워짐
-- · 읽기: 본인 + 관리자 + 그 루틴의 담당 끗짱. 체크·취소: 관리자 + 그 루틴의 담당 끗짱(승인된 참여자에게만)
-- · 서버 규칙: 일정이 있는 모임만, 모임 날짜가 되기 전에는 체크 불가(날짜 이후에는 언제든 가능)
-- · 포인트 지급은 아직 없음 — 나중에 이 기록을 기준으로 추가. 앱은 표가 없으면 출석 칩이 눌러도 오류 안내만 뜸(SQL 실행 전에 코드를 먼저 올려도 안전)
-- =====================================================
CREATE TABLE IF NOT EXISTS meeting_attendance (
  routine_id bigint NOT NULL REFERENCES routines(id) ON DELETE CASCADE,
  user_id    uuid   NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  meeting    text   NOT NULL CHECK (meeting IN ('kickoff', 'closing')),
  checked_by uuid   REFERENCES auth.users(id) ON DELETE SET NULL,
  checked_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (routine_id, user_id, meeting)
);
ALTER TABLE meeting_attendance ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "ma_select" ON meeting_attendance;
CREATE POLICY "ma_select" ON meeting_attendance FOR SELECT USING (
  user_id = auth.uid() OR is_admin()
  OR EXISTS (SELECT 1 FROM routines r WHERE r.id = meeting_attendance.routine_id AND r.led_by = auth.uid())
);
DROP POLICY IF EXISTS "ma_insert" ON meeting_attendance;
CREATE POLICY "ma_insert" ON meeting_attendance FOR INSERT WITH CHECK (
  checked_by = auth.uid()
  AND (is_admin() OR EXISTS (SELECT 1 FROM routines r WHERE r.id = meeting_attendance.routine_id AND r.led_by = auth.uid()))
  AND EXISTS (SELECT 1 FROM routine_participants p
              WHERE p.routine_id = meeting_attendance.routine_id AND p.user_id = meeting_attendance.user_id AND p.status = 'approved')
);
DROP POLICY IF EXISTS "ma_delete" ON meeting_attendance;
CREATE POLICY "ma_delete" ON meeting_attendance FOR DELETE USING (
  is_admin() OR EXISTS (SELECT 1 FROM routines r WHERE r.id = meeting_attendance.routine_id AND r.led_by = auth.uid())
);

CREATE OR REPLACE FUNCTION guard_meeting_attendance() RETURNS trigger AS $$
DECLARE at_ts timestamptz;
BEGIN
  SELECT CASE NEW.meeting WHEN 'kickoff' THEN kickoff_at ELSE closing_at END INTO at_ts FROM routines WHERE id = NEW.routine_id;
  IF at_ts IS NULL THEN RAISE EXCEPTION '이 루틴에는 해당 모임 일정이 없어요'; END IF;
  IF (at_ts AT TIME ZONE 'Asia/Seoul')::date > (now() AT TIME ZONE 'Asia/Seoul')::date THEN
    RAISE EXCEPTION '모임 날짜가 되기 전에는 출석을 체크할 수 없어요';
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
REVOKE EXECUTE ON FUNCTION guard_meeting_attendance() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS trg_guard_meeting_attendance ON meeting_attendance;
CREATE TRIGGER trg_guard_meeting_attendance BEFORE INSERT ON meeting_attendance
  FOR EACH ROW EXECUTE FUNCTION guard_meeting_attendance();


-- =====================================================
-- [마이그레이션 2026-12-10a] 담당 끗짱에게도 참가자 인증·참여 신청 알림
-- 요청: "담당 끗짱에게는 참가자 인증 알림과 참여 신청 알림 가도록 해줘"
-- 지금까지 「님이 인증했어요」는 같은 루틴의 승인된 참가자에게만, 「참여 신청」은 관리자에게만
-- 가서 담당 끗짱(routines.led_by)은 앱을 열어야 현황을 알 수 있었음.
--   · 인증: 같은 루틴 참가자가 인증하면 담당 끗짱에게도 푸시(앱 알림 목록에도 쌓임)
--   · 참여 신청: 승인 대기 신청이 들어오면(반려 뒤 재신청 포함) 담당 끗짱에게도 푸시
--   · 중복 방지: 담당 끗짱이 관리자이면 관리자 알림으로 이미 받으므로 보내지 않음,
--     담당 끗짱이 그 루틴의 승인 참가자이면(참가자 알림으로 받음) 보내지 않음, 본인이 한 건 제외
--   · 끗짱 알림이 실패해도 인증·신청 저장은 막지 않음
-- =====================================================
CREATE OR REPLACE FUNCTION on_cert_notify_fellow_participants()
RETURNS TRIGGER AS $$
DECLARE
  certifier_name text;
  r_title text;
  r_leader uuid;
  participant_id uuid;
BEGIN
  SELECT name INTO certifier_name FROM profiles WHERE id = NEW.user_id;
  SELECT title, led_by INTO r_title, r_leader FROM routines WHERE id = NEW.routine_id;
  FOR participant_id IN
    SELECT user_id FROM routine_participants
    WHERE routine_id = NEW.routine_id AND status = 'approved' AND user_id <> NEW.user_id
  LOOP
    PERFORM notify_push(
      participant_id,
      '📸 ' || coalesce(certifier_name, '누군가') || '님이 인증했어요',
      '"' || coalesce(r_title, '루틴') || '"에서 함께하는 친구가 오늘 한 끗을 남겼어요!',
      '/youthit-routine/?routine=' || NEW.routine_id
    );
  END LOOP;

  -- 담당 끗짱(참가자도 관리자도 아니고 본인 인증도 아닐 때만)
  IF r_leader IS NOT NULL AND r_leader <> NEW.user_id
     AND NOT EXISTS (SELECT 1 FROM routine_participants
                     WHERE routine_id = NEW.routine_id AND user_id = r_leader AND status = 'approved')
     AND r_leader NOT IN (SELECT admin_user_ids()) THEN
    BEGIN
      PERFORM notify_push(
        r_leader,
        '📸 ' || coalesce(certifier_name, '누군가') || '님이 인증했어요',
        '"' || coalesce(r_title, '루틴') || '" · ' || left(coalesce(NEW.content, ''), 40),
        '/youthit-routine/?cert=' || NEW.id
      );
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING '담당 끗짱 인증 알림 실패(무시): %', SQLERRM;
    END;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE OR REPLACE FUNCTION on_participant_apply_notify_admins() RETURNS TRIGGER AS $$
DECLARE who text; r_title text; r_leader uuid;
BEGIN
  IF NEW.status <> 'pending' THEN RETURN NEW; END IF;
  -- INSERT에는 OLD가 없으므로 UPDATE일 때만 이전 상태를 봄(이미 pending이던 행의 다른 수정은 알리지 않음)
  IF TG_OP = 'UPDATE' THEN
    IF OLD.status IS NOT DISTINCT FROM 'pending' THEN RETURN NEW; END IF;
  END IF;
  SELECT name INTO who FROM profiles WHERE id = NEW.user_id;
  SELECT title, led_by INTO r_title, r_leader FROM routines WHERE id = NEW.routine_id;
  PERFORM notify_admins(
    '🙋 루틴 참여 신청',
    coalesce(who, '누군가') || '님이 "' || coalesce(r_title, '루틴') || '"에 신청했어요 (승인 대기)',
    '/youthit-routine/?tab=routine',
    ARRAY[NEW.user_id]
  );

  -- 담당 끗짱(관리자이면 위 관리자 알림으로 이미 받음, 본인 신청은 제외)
  IF r_leader IS NOT NULL AND r_leader <> NEW.user_id
     AND r_leader NOT IN (SELECT admin_user_ids()) THEN
    BEGIN
      PERFORM notify_push(
        r_leader,
        '🙋 루틴 참여 신청',
        coalesce(who, '누군가') || '님이 "' || coalesce(r_title, '루틴') || '"에 신청했어요 (승인 대기)',
        '/youthit-routine/?routine=' || NEW.routine_id
      );
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING '담당 끗짱 신청 알림 실패(무시): %', SQLERRM;
    END;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;


-- =====================================================
-- [마이그레이션 2026-12-10b] 오류 자동 기록(client_errors)
-- 요청: "오류 자동 기록부터 해줘" — 참가자가 말해주지 않아도 사진·업로드·인증 저장 실패와 앱의
-- 예상 못 한 오류를 서버에 남겨 관리자 화면(🐞 오류 탭)에서 원인을 봄.
--   · 남기는 것: 회원 번호(로그인 전이면 비움), 오류 종류·내용, 화면 주소, 기기·브라우저, 사진 형식·크기
--     (글 내용·사진·파일 이름은 앱이 보내지 않음)
--   · 쓰기: 누구나(로그인 전 화면의 오류도 받기 위해) — 단, 회원 번호는 본인 것만. 읽기·지우기: 관리자만
--   · 넘침 방지: 같은 사람 10분에 30건, 로그인 전 전체 10분에 300건을 넘으면 조용히 버림
--   · 보관: 90일 지나면 매일 새벽 자동 삭제(pg_cron `hankkut-client-errors-cleanup`)
-- =====================================================
CREATE TABLE IF NOT EXISTS client_errors (
  id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  created_at  timestamptz NOT NULL DEFAULT now(),
  user_id     uuid REFERENCES auth.users ON DELETE SET NULL,
  app         text NOT NULL DEFAULT 'app' CHECK (app IN ('app', 'admin')),
  kind        text NOT NULL CHECK (char_length(kind) <= 40),
  message     text CHECK (char_length(message) <= 500),
  detail      jsonb CHECK (detail IS NULL OR octet_length(detail::text) <= 4000),
  page        text CHECK (char_length(page) <= 200),
  browser     text CHECK (char_length(browser) <= 60),
  user_agent  text CHECK (char_length(user_agent) <= 400)
);
CREATE INDEX IF NOT EXISTS client_errors_created_idx ON client_errors (created_at DESC);
CREATE INDEX IF NOT EXISTS client_errors_user_idx ON client_errors (user_id, created_at DESC);
GRANT INSERT ON client_errors TO anon, authenticated;
GRANT SELECT, DELETE ON client_errors TO authenticated;
ALTER TABLE client_errors ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "ce_insert" ON client_errors;
CREATE POLICY "ce_insert" ON client_errors FOR INSERT TO anon, authenticated
  WITH CHECK (user_id IS NULL OR user_id = auth.uid());
DROP POLICY IF EXISTS "ce_select" ON client_errors;
CREATE POLICY "ce_select" ON client_errors FOR SELECT USING (is_admin());
DROP POLICY IF EXISTS "ce_delete" ON client_errors;
CREATE POLICY "ce_delete" ON client_errors FOR DELETE USING (is_admin());

CREATE OR REPLACE FUNCTION guard_client_error_flood() RETURNS TRIGGER AS $$
BEGIN
  IF NEW.user_id IS NOT NULL THEN
    IF (SELECT count(*) FROM client_errors
        WHERE user_id = NEW.user_id AND created_at > now() - interval '10 minutes') >= 30 THEN
      RETURN NULL; -- 오류 없이 버림(앱에는 영향 없음)
    END IF;
  ELSE
    IF (SELECT count(*) FROM client_errors
        WHERE user_id IS NULL AND created_at > now() - interval '10 minutes') >= 300 THEN
      RETURN NULL;
    END IF;
  END IF;
  NEW.created_at := now();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
REVOKE EXECUTE ON FUNCTION guard_client_error_flood() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS trg_guard_client_error_flood ON client_errors;
CREATE TRIGGER trg_guard_client_error_flood BEFORE INSERT ON client_errors
  FOR EACH ROW EXECUTE FUNCTION guard_client_error_flood();

SELECT cron.unschedule('hankkut-client-errors-cleanup')
 WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'hankkut-client-errors-cleanup');
SELECT cron.schedule('hankkut-client-errors-cleanup', '30 18 * * *',
  $$DELETE FROM client_errors WHERE created_at < now() - interval '90 days'$$);

-- =====================================================
-- 마이그레이션 2026-12-10c: 유스잇(youthit.youthvoice.or.kr)에 공개할 루틴
-- - routines.show_on_youthit: 관리자가 「유스잇에 공개」를 체크한 루틴만 유스잇 프로그램 목록에 나옴
-- - routines_public 뷰: 로그인 없이 볼 수 있는 안전한 칸만(줌 링크·신청 질문·담당자 id 제외)
--   학교 밖 청소년 대상(out_of_school)이고 보관되지 않은 루틴만
-- =====================================================
ALTER TABLE routines ADD COLUMN IF NOT EXISTS show_on_youthit boolean NOT NULL DEFAULT false;

CREATE OR REPLACE VIEW routines_public AS
  SELECT r.id, r.title, r.emoji, r.description, r.tag, r.partner_org, r.sponsor_org,
         r.cover_image_url, r.status, r.is_free,
         r.recruit_start_date, r.recruit_end_date, r.start_date, r.end_date,
         r.max_people, r.min_people, r.cert_point_amount, r.nadaeum_enabled,
         r.kickoff_at, r.closing_at, r.pinned, r.created_at,
         coalesce(pc.people, 0) AS people
    FROM routines r
    LEFT JOIN routine_people_count pc ON pc.routine_id = r.id
   WHERE r.show_on_youthit
     AND r.eligibility = 'out_of_school'
     AND NOT coalesce(r.archived, false);
GRANT SELECT ON routines_public TO anon, authenticated;

-- =====================================================
-- 마이그레이션 2026-12-10d: 유스잇 공개를 「기본 켜짐」으로 (숨길 루틴만 관리자가 끔)
-- =====================================================
ALTER TABLE routines ALTER COLUMN show_on_youthit SET DEFAULT true;
UPDATE routines SET show_on_youthit = true WHERE show_on_youthit = false;

-- =====================================================
-- 마이그레이션 2026-12-10e: 로그인 안 한 사람(anon)은 루틴 소개까지만 — 줌 링크 3칸 숨김
-- 2026-09-10b의 routines_select_public(USING true) 때문에 비로그인도 meeting_link·kickoff_link·
-- closing_link를 읽을 수 있었음. 행 공개는 그대로 두고, anon의 칸 권한만 소개용 칸으로 좁힘.
-- (index.html은 비로그인일 때 ROUTINE_PUBLIC_COLS만 요청함 — 새 칸을 비로그인에 보이려면 둘 다 추가)
-- =====================================================
REVOKE SELECT ON routines FROM anon;
GRANT SELECT (id, title, emoji, description, tag, start_date, end_date, max_people, status,
  created_by, created_at, partner_org, eligibility, kickoff_at, closing_at, led_by, archived,
  cover_image_url, min_people, recruit_end_date, recruit_start_date, is_free, completion_ratio_pct,
  cert_point_amount, pinned, cert_guide, camera_only, nadaeum_enabled, application_questions,
  example_image_url, partner_logo_url, partner_logo_color, sponsor_org, sponsor_logo_url,
  sponsor_logo_color, show_on_youthit) ON routines TO anon;

-- =====================================================
-- 마이그레이션 2026-12-10f: 유스잇 카드를 한끗루틴 카드처럼 — 후원 로고·색, 담당 끗짱 닉네임 추가
-- (CREATE OR REPLACE VIEW는 칸을 끝에 붙이는 것만 허용 → 기존 칸 순서 그대로 두고 뒤에 추가)
-- 끗짱 닉네임은 이미 공개 중인 profiles_public(id, name)과 같은 정보
-- =====================================================
CREATE OR REPLACE VIEW routines_public AS
  SELECT r.id, r.title, r.emoji, r.description, r.tag, r.partner_org, r.sponsor_org,
         r.cover_image_url, r.status, r.is_free,
         r.recruit_start_date, r.recruit_end_date, r.start_date, r.end_date,
         r.max_people, r.min_people, r.cert_point_amount, r.nadaeum_enabled,
         r.kickoff_at, r.closing_at, r.pinned, r.created_at,
         coalesce(pc.people, 0) AS people,
         r.sponsor_logo_url, r.sponsor_logo_color, lp.name AS leader_name
    FROM routines r
    LEFT JOIN routine_people_count pc ON pc.routine_id = r.id
    LEFT JOIN profiles lp ON lp.id = r.led_by
   WHERE r.show_on_youthit
     AND r.eligibility = 'out_of_school'
     AND NOT coalesce(r.archived, false);
GRANT SELECT ON routines_public TO anon, authenticated;

-- ════════ 2026-12-14a: 관리자용 알림은 루틴 관리자 앱으로만 ════════
-- 관리자 알림(가입·신청·인증·댓글 등)이 한끗루틴 앱으로도 같이 가고 아이콘 숫자·🔔 알림함에도 쌓여
-- 관리자 앱만 쓰면 한끗루틴 아이콘 숫자가 계속 크게 남았음 → for_admin 표시를 붙여 관리자 앱으로만 보내고,
-- 한끗루틴 아이콘 숫자·알림함에서는 뺌(send-push 가 admin_only 를 보고 관리자 앱 구독에만 보냄)
ALTER TABLE notifications ADD COLUMN IF NOT EXISTS for_admin boolean NOT NULL DEFAULT false;

CREATE OR REPLACE FUNCTION notify_admin_push(target_user uuid, push_title text, push_body text, push_admin_url text)
RETURNS void AS $$
DECLARE
  sr_key text;
BEGIN
  INSERT INTO notifications(user_id, title, body, link, for_admin) VALUES (target_user, push_title, push_body, push_admin_url, true);
  SELECT decrypted_secret INTO sr_key FROM vault.decrypted_secrets WHERE name = 'sr_key_for_push';
  IF sr_key IS NULL THEN RETURN; END IF;
  PERFORM net.http_post(
    url := 'https://ynqvhsffoesjzefitafv.supabase.co/functions/v1/send-push',
    headers := jsonb_build_object('Content-Type', 'application/json', 'Authorization', 'Bearer ' || sr_key),
    body := jsonb_build_object('user_id', target_user, 'title', push_title, 'body', push_body,
                               'url', '/routine/admin.html', 'admin_url', push_admin_url, 'admin_only', true)
  );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
REVOKE EXECUTE ON FUNCTION notify_admin_push(uuid, text, text, text) FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION notify_admin_push(uuid, text, text, text) FROM authenticated;
REVOKE EXECUTE ON FUNCTION notify_admin_push(uuid, text, text, text) FROM anon;

CREATE OR REPLACE FUNCTION notify_admins(a_title text, a_body text, a_url text, skip_ids uuid[] DEFAULT '{}', a_admin_url text DEFAULT NULL)
RETURNS void AS $$
DECLARE aid uuid;
BEGIN
  FOR aid IN SELECT admin_user_ids() LOOP
    IF NOT coalesce(aid = ANY(skip_ids), false) THEN
      BEGIN
        PERFORM notify_admin_push(aid, a_title, a_body, coalesce(a_admin_url, '/routine/admin.html'));
      EXCEPTION WHEN OTHERS THEN
        RAISE WARNING 'notify_admins 실패(무시): %', SQLERRM;
      END;
    END IF;
  END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
REVOKE EXECUTE ON FUNCTION notify_admins(text, text, text, uuid[], text) FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION notify_admins(text, text, text, uuid[], text) FROM authenticated;
REVOKE EXECUTE ON FUNCTION notify_admins(text, text, text, uuid[], text) FROM anon;

-- ════════ 2026-12-14b: 활동 알림(인증·댓글·새 글)은 예전처럼 한끗루틴 앱으로 ════════
-- 2026-12-14a 뒤로 관리자 앱으로만 가던 알림 중 인증·인증 댓글·커뮤니티 댓글·새 글은 관리자 주소 없이 보내던
-- 「활동」 알림이라 예전처럼 한끗루틴 앱으로(요청). 관리자 주소가 붙은 신청·가입·끗짱 승인·서류 알림만 관리자 앱으로.
-- 참여 신청 알림은 12/10 무렵 다시 만들면서 관리자 주소가 빠져 있어 다시 붙임
CREATE OR REPLACE FUNCTION notify_admins(a_title text, a_body text, a_url text, skip_ids uuid[] DEFAULT '{}', a_admin_url text DEFAULT NULL)
RETURNS void AS $$
DECLARE aid uuid;
BEGIN
  FOR aid IN SELECT admin_user_ids() LOOP
    IF NOT coalesce(aid = ANY(skip_ids), false) THEN
      BEGIN
        IF a_admin_url IS NULL THEN
          PERFORM notify_push(aid, a_title, a_body, a_url);          -- 활동 알림 → 한끗루틴 앱
        ELSE
          PERFORM notify_admin_push(aid, a_title, a_body, a_admin_url); -- 관리 알림 → 관리자 앱만
        END IF;
      EXCEPTION WHEN OTHERS THEN
        RAISE WARNING 'notify_admins 실패(무시): %', SQLERRM;
      END;
    END IF;
  END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
REVOKE EXECUTE ON FUNCTION notify_admins(text, text, text, uuid[], text) FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION notify_admins(text, text, text, uuid[], text) FROM authenticated;
REVOKE EXECUTE ON FUNCTION notify_admins(text, text, text, uuid[], text) FROM anon;

CREATE OR REPLACE FUNCTION on_participant_apply_notify_admins() RETURNS TRIGGER AS $$
DECLARE who text; r_title text; r_leader uuid;
BEGIN
  IF NEW.status <> 'pending' THEN RETURN NEW; END IF;
  -- INSERT에는 OLD가 없으므로 UPDATE일 때만 이전 상태를 봄(이미 pending이던 행의 다른 수정은 알리지 않음)
  IF TG_OP = 'UPDATE' THEN
    IF OLD.status IS NOT DISTINCT FROM 'pending' THEN RETURN NEW; END IF;
  END IF;
  SELECT name INTO who FROM profiles WHERE id = NEW.user_id;
  SELECT title, led_by INTO r_title, r_leader FROM routines WHERE id = NEW.routine_id;
  PERFORM notify_admins(
    '🙋 루틴 참여 신청',
    coalesce(who, '누군가') || '님이 "' || coalesce(r_title, '루틴') || '"에 신청했어요 (승인 대기)',
    '/youthit-routine/?tab=routine',
    ARRAY[NEW.user_id],
    '/routine/admin.html?tab=routine'
  );

  -- 담당 끗짱(관리자이면 위 관리자 알림으로 이미 받음, 본인 신청은 제외)
  IF r_leader IS NOT NULL AND r_leader <> NEW.user_id
     AND r_leader NOT IN (SELECT admin_user_ids()) THEN
    BEGIN
      PERFORM notify_push(
        r_leader,
        '🙋 루틴 참여 신청',
        coalesce(who, '누군가') || '님이 "' || coalesce(r_title, '루틴') || '"에 신청했어요 (승인 대기)',
        '/youthit-routine/?routine=' || NEW.routine_id
      );
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING '담당 끗짱 신청 알림 실패(무시): %', SQLERRM;
    END;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ════════ 2026-12-15a: 유스잇 소모임(3-1) — 모임·회차·신청·출석 ════════
-- 운영진(관리자 앱)이 모임을 만들고 모임장(승인된 끗짱=청년·대학생)을 임명. 청소년은 유스잇에서 신청(학교 밖 확인 승인 필요),
-- 모임장·운영진이 승인과 회차별 출석 입력. 출석하면 그 모임의 출석 포인트(기본 30p)가 나다움 포인트로 쌓임(출석 취소 시 회수)
CREATE TABLE IF NOT EXISTS gatherings (
  id                 bigint PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  title              text NOT NULL,
  emoji              text DEFAULT '🎲',
  description        text,
  cover_image_url    text,
  place              text,
  start_date         date,
  end_date           date,
  recruit_start_date date,
  recruit_end_date   date,
  max_people         int  NOT NULL DEFAULT 10,
  attend_points      int  NOT NULL DEFAULT 30 CHECK (attend_points >= 0),
  status             text NOT NULL DEFAULT 'recruit' CHECK (status IN ('recruit','active','done')),
  show_on_youthit    boolean NOT NULL DEFAULT true,
  archived           boolean NOT NULL DEFAULT false,
  leader_id          uuid REFERENCES profiles(id) ON DELETE SET NULL,
  created_by         uuid REFERENCES auth.users ON DELETE SET NULL,
  created_at         timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS gathering_sessions (
  id            bigint PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  gathering_id  bigint NOT NULL REFERENCES gatherings(id) ON DELETE CASCADE,
  session_at    timestamptz NOT NULL,
  memo          text,
  created_at    timestamptz NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS gathering_members (
  id            bigint PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  gathering_id  bigint NOT NULL REFERENCES gatherings(id) ON DELETE CASCADE,
  user_id       uuid   NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  status        text   NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','approved','rejected')),
  note          text,
  reject_reason text,
  created_at    timestamptz NOT NULL DEFAULT now(),
  UNIQUE (gathering_id, user_id)
);
CREATE TABLE IF NOT EXISTS gathering_attendance (
  id          bigint PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  session_id  bigint NOT NULL REFERENCES gathering_sessions(id) ON DELETE CASCADE,
  user_id     uuid   NOT NULL REFERENCES profiles(id) ON DELETE CASCADE,
  checked_by  uuid,
  points      int    NOT NULL DEFAULT 0,  -- 이 출석으로 준 포인트(회차가 지워져도 정확히 회수하려고 기록)
  created_at  timestamptz NOT NULL DEFAULT now(),
  UNIQUE (session_id, user_id)
);

-- 이 모임의 모임장인지
CREATE OR REPLACE FUNCTION is_gathering_leader(gid bigint) RETURNS boolean AS $$
  SELECT EXISTS (SELECT 1 FROM gatherings WHERE id = gid AND leader_id = auth.uid());
$$ LANGUAGE sql STABLE SECURITY DEFINER;

ALTER TABLE gatherings           ENABLE ROW LEVEL SECURITY;
ALTER TABLE gathering_sessions   ENABLE ROW LEVEL SECURITY;
ALTER TABLE gathering_members    ENABLE ROW LEVEL SECURITY;
ALTER TABLE gathering_attendance ENABLE ROW LEVEL SECURITY;

-- 모임·회차: 누구나 읽기(비로그인 포함), 쓰기는 운영진. 회차는 모임장도 추가·수정 가능
DROP POLICY IF EXISTS g_select ON gatherings;
CREATE POLICY g_select ON gatherings FOR SELECT USING (true);
DROP POLICY IF EXISTS g_admin ON gatherings;
CREATE POLICY g_admin ON gatherings FOR ALL USING (is_admin()) WITH CHECK (is_admin());
DROP POLICY IF EXISTS gs_select ON gathering_sessions;
CREATE POLICY gs_select ON gathering_sessions FOR SELECT USING (true);
DROP POLICY IF EXISTS gs_write ON gathering_sessions;
CREATE POLICY gs_write ON gathering_sessions FOR ALL
  USING (is_admin() OR is_gathering_leader(gathering_id)) WITH CHECK (is_admin() OR is_gathering_leader(gathering_id));

-- 신청: 본인 것·모임장·운영진만 읽기. 본인은 「대기」로만 신청·대기 중 취소. 승인/거절은 모임장·운영진
DROP POLICY IF EXISTS gm_select ON gathering_members;
CREATE POLICY gm_select ON gathering_members FOR SELECT
  USING (user_id = auth.uid() OR is_admin() OR is_gathering_leader(gathering_id));
DROP POLICY IF EXISTS gm_insert ON gathering_members;
CREATE POLICY gm_insert ON gathering_members FOR INSERT
  WITH CHECK ((user_id = auth.uid() AND status = 'pending') OR is_admin());
DROP POLICY IF EXISTS gm_update ON gathering_members;
CREATE POLICY gm_update ON gathering_members FOR UPDATE
  USING (is_admin() OR is_gathering_leader(gathering_id)) WITH CHECK (is_admin() OR is_gathering_leader(gathering_id));
DROP POLICY IF EXISTS gm_delete ON gathering_members;
CREATE POLICY gm_delete ON gathering_members FOR DELETE
  USING ((user_id = auth.uid() AND status = 'pending') OR is_admin());

-- 출석: 본인·모임장·운영진 읽기, 입력·취소는 모임장·운영진
DROP POLICY IF EXISTS ga_select ON gathering_attendance;
CREATE POLICY ga_select ON gathering_attendance FOR SELECT
  USING (user_id = auth.uid() OR is_admin()
         OR is_gathering_leader((SELECT gathering_id FROM gathering_sessions s WHERE s.id = session_id)));
DROP POLICY IF EXISTS ga_write ON gathering_attendance;
CREATE POLICY ga_write ON gathering_attendance FOR ALL
  USING (is_admin() OR is_gathering_leader((SELECT gathering_id FROM gathering_sessions s WHERE s.id = session_id)))
  WITH CHECK (is_admin() OR is_gathering_leader((SELECT gathering_id FROM gathering_sessions s WHERE s.id = session_id)));

-- 신청 조건(서버에서도 막음): 청소년 + 학교 밖(또는 대안학교) + 확인 서류 승인, 모집 중인 모임
CREATE OR REPLACE FUNCTION guard_gathering_apply() RETURNS TRIGGER AS $$
DECLARE u_role text; u_verify text; u_school text; g_status text; g_rs date; g_re date;
BEGIN
  IF is_admin() THEN RETURN NEW; END IF;
  SELECT role, verify_status, school_status INTO u_role, u_verify, u_school FROM profiles WHERE id = NEW.user_id;
  IF coalesce(u_role, '') <> 'youth' THEN RAISE EXCEPTION '소모임은 청소년 회원만 신청할 수 있어요'; END IF;
  IF coalesce(u_school, '') NOT IN ('out_of_school', 'alternative') THEN RAISE EXCEPTION '학교 밖 청소년만 신청할 수 있어요'; END IF;
  IF coalesce(u_verify, 'none') <> 'approved' THEN RAISE EXCEPTION '학교 밖 확인 서류가 승인된 뒤에 신청할 수 있어요'; END IF;
  SELECT status, recruit_start_date, recruit_end_date INTO g_status, g_rs, g_re FROM gatherings WHERE id = NEW.gathering_id AND NOT archived;
  IF g_status IS NULL OR g_status <> 'recruit' THEN RAISE EXCEPTION '지금은 신청할 수 없는 모임이에요'; END IF;
  IF (g_rs IS NOT NULL AND (now() AT TIME ZONE 'Asia/Seoul')::date < g_rs)
     OR (g_re IS NOT NULL AND (now() AT TIME ZONE 'Asia/Seoul')::date > g_re) THEN
    RAISE EXCEPTION '모집 기간이 아니에요';
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_guard_gathering_apply ON gathering_members;
CREATE TRIGGER trg_guard_gathering_apply BEFORE INSERT ON gathering_members
  FOR EACH ROW EXECUTE FUNCTION guard_gathering_apply();

-- 승인할 때 정원 확인
CREATE OR REPLACE FUNCTION guard_gathering_approve() RETURNS TRIGGER AS $$
DECLARE cap int; cnt int;
BEGIN
  IF NEW.status = 'approved' AND OLD.status IS DISTINCT FROM 'approved' THEN
    SELECT max_people INTO cap FROM gatherings WHERE id = NEW.gathering_id;
    SELECT count(*) INTO cnt FROM gathering_members WHERE gathering_id = NEW.gathering_id AND status = 'approved';
    IF cap IS NOT NULL AND cnt >= cap THEN RAISE EXCEPTION '정원(%명)이 다 찼어요', cap; END IF;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_guard_gathering_approve ON gathering_members;
CREATE TRIGGER trg_guard_gathering_approve BEFORE UPDATE ON gathering_members
  FOR EACH ROW EXECUTE FUNCTION guard_gathering_approve();

-- 출석 = 승인된 참여자만, 출석하면 포인트 지급 / 취소하면 회수
CREATE OR REPLACE FUNCTION on_gathering_attendance() RETURNS TRIGGER AS $$
DECLARE gid bigint; pts int; g_title text;
BEGIN
  IF TG_OP = 'INSERT' THEN
    SELECT s.gathering_id, g.attend_points, g.title INTO gid, pts, g_title
      FROM gathering_sessions s JOIN gatherings g ON g.id = s.gathering_id WHERE s.id = NEW.session_id;
    IF NOT EXISTS (SELECT 1 FROM gathering_members WHERE gathering_id = gid AND user_id = NEW.user_id AND status = 'approved') THEN
      RAISE EXCEPTION '승인된 참여자만 출석 체크할 수 있어요';
    END IF;
    NEW.checked_by := auth.uid();
    NEW.points := coalesce(pts, 0);
    IF coalesce(pts, 0) > 0 THEN
      PERFORM _mark_nadaeum_trusted();
      UPDATE profiles SET nadaeum = nadaeum + pts WHERE id = NEW.user_id;
      INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (NEW.user_id, pts, '소모임 출석 · ' || coalesce(g_title, ''));
    END IF;
    RETURN NEW;
  ELSE
    pts := OLD.points;
    SELECT g.title INTO g_title
      FROM gathering_sessions s JOIN gatherings g ON g.id = s.gathering_id WHERE s.id = OLD.session_id;
    IF coalesce(pts, 0) > 0 THEN
      PERFORM _mark_nadaeum_trusted();
      UPDATE profiles SET nadaeum = greatest(0, nadaeum - pts) WHERE id = OLD.user_id;
      INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (OLD.user_id, -pts, '소모임 출석 취소 · ' || coalesce(g_title, ''));
    END IF;
    RETURN OLD;
  END IF;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_gathering_attendance_ins ON gathering_attendance;
CREATE TRIGGER trg_gathering_attendance_ins BEFORE INSERT ON gathering_attendance
  FOR EACH ROW EXECUTE FUNCTION on_gathering_attendance();
DROP TRIGGER IF EXISTS trg_gathering_attendance_del ON gathering_attendance;
CREATE TRIGGER trg_gathering_attendance_del AFTER DELETE ON gathering_attendance
  FOR EACH ROW EXECUTE FUNCTION on_gathering_attendance();

-- 유스잇 공개 목록용(비로그인 포함): 모임장 닉네임·승인 인원·회차 수·다음 모임 날짜
CREATE OR REPLACE VIEW gatherings_public AS
SELECT g.id, g.title, g.emoji, g.description, g.cover_image_url, g.place,
       g.start_date, g.end_date, g.recruit_start_date, g.recruit_end_date,
       g.max_people, g.attend_points, g.status, g.created_at,
       lp.name AS leader_name,
       (SELECT count(*) FROM gathering_members m WHERE m.gathering_id = g.id AND m.status = 'approved')::int AS people,
       (SELECT count(*) FROM gathering_sessions s WHERE s.gathering_id = g.id)::int AS session_count,
       (SELECT min(s.session_at) FROM gathering_sessions s WHERE s.gathering_id = g.id AND s.session_at >= now()) AS next_session_at
  FROM gatherings g
  LEFT JOIN profiles lp ON lp.id = g.leader_id
 WHERE g.show_on_youthit AND NOT g.archived;
GRANT SELECT ON gatherings_public TO anon, authenticated;

-- ════════ 2026-12-15b: 소모임 승인·거절 알림 → 신청한 친구에게(한끗루틴 앱으로)
CREATE OR REPLACE FUNCTION on_gathering_member_decided() RETURNS TRIGGER AS $$
DECLARE g_title text;
BEGIN
  IF NEW.status IS NOT DISTINCT FROM OLD.status OR NEW.status NOT IN ('approved', 'rejected') THEN RETURN NEW; END IF;
  SELECT title INTO g_title FROM gatherings WHERE id = NEW.gathering_id;
  BEGIN
    IF NEW.status = 'approved' THEN
      PERFORM notify_push(NEW.user_id, '🎉 소모임 참여 확정',
        coalesce(g_title, '소모임') || ' 참여가 확정됐어요! 모임 날짜를 확인해 주세요.',
        '/#program-g' || NEW.gathering_id, NULL);
    ELSE
      PERFORM notify_push(NEW.user_id, '소모임 신청 결과',
        coalesce(g_title, '소모임') || '에는 이번에 함께하지 못하게 됐어요.' || coalesce(' (' || nullif(NEW.reject_reason, '') || ')', ''),
        '/#program-g' || NEW.gathering_id, NULL);
    END IF;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'on_gathering_member_decided 알림 실패(무시): %', SQLERRM;
  END;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_gathering_member_decided ON gathering_members;
CREATE TRIGGER trg_gathering_member_decided AFTER UPDATE ON gathering_members
  FOR EACH ROW EXECUTE FUNCTION on_gathering_member_decided();

-- ════════ 2026-12-16a: 루틴 만족도 조사 (+10N, 끗짱에게 한마디 → 받은 편지)
-- · 대상: 그 루틴의 승인된 참여자 전원(중간에 멈춘 사람 포함). 루틴 하나에 한 번
-- · 기간: 루틴 마지막 날부터 7일(한국시간). 자유루틴은 개인 종료일(승인일 + 기간 - 1, 앱 _personalPeriod와 같은 계산)
-- · 문항: 만족도(1~5) · 흥미(1~5, 5=매우 흥미로웠다) · 재참여(1~5) · 느낀 점(필수) · 건의(선택) · 끗짱에게 한마디(15자 이상)
-- · 답은 본인·관리자만 읽음(끗짱 X). 끗짱에게 한마디만 letters로 옮겨 기존 「받은 편지」·편지 알림을 그대로 씀
-- · 포인트 +10N은 루틴의 나다움 지급 꺼짐과 상관없이 줌. 참관 계정은 대상 아님
-- · 알림: 마지막 날 20시, 3일 뒤 20시(아직 안 낸 사람만)
CREATE TABLE IF NOT EXISTS routine_surveys (
  id            bigint PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  routine_id    bigint NOT NULL REFERENCES routines(id) ON DELETE CASCADE,
  user_id       uuid   NOT NULL REFERENCES auth.users ON DELETE CASCADE,
  satisfaction  int    NOT NULL CHECK (satisfaction BETWEEN 1 AND 5),
  interest      int    NOT NULL CHECK (interest BETWEEN 1 AND 5),
  rejoin        int    NOT NULL CHECK (rejoin BETWEEN 1 AND 5),
  feeling       text   NOT NULL CHECK (length(btrim(feeling)) >= 1),
  suggestion    text,
  letter        text   NOT NULL CHECK (char_length(btrim(letter)) >= 15),
  created_at    timestamptz NOT NULL DEFAULT now(),
  UNIQUE (routine_id, user_id)
);
ALTER TABLE routine_surveys ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS rs_select ON routine_surveys;
CREATE POLICY rs_select ON routine_surveys FOR SELECT USING (auth.uid() = user_id OR is_admin());
DROP POLICY IF EXISTS rs_insert ON routine_surveys;
CREATE POLICY rs_insert ON routine_surveys FOR INSERT WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS rs_admin_delete ON routine_surveys;
CREATE POLICY rs_admin_delete ON routine_surveys FOR DELETE USING (is_admin());

-- 설문 기간(종료일 ~ +6일)
CREATE OR REPLACE FUNCTION survey_end_date(p_routine bigint, p_user uuid) RETURNS date AS $$
  SELECT CASE WHEN coalesce(r.is_free, false)
              THEN (rp.approved_at AT TIME ZONE 'UTC')::date + coalesce(rp.duration_days, 1) - 1
              ELSE r.end_date END
    FROM routines r JOIN routine_participants rp ON rp.routine_id = r.id AND rp.user_id = p_user
   WHERE r.id = p_routine;
$$ LANGUAGE sql STABLE SECURITY DEFINER;

CREATE OR REPLACE FUNCTION guard_routine_survey() RETURNS TRIGGER AS $$
DECLARE e date; today date := (now() AT TIME ZONE 'Asia/Seoul')::date;
BEGIN
  IF is_admin() THEN RETURN NEW; END IF;
  IF NOT EXISTS (SELECT 1 FROM routine_participants WHERE routine_id = NEW.routine_id AND user_id = NEW.user_id AND status = 'approved') THEN
    RAISE EXCEPTION '이 루틴에 참여한 사람만 설문을 낼 수 있어요';
  END IF;
  IF EXISTS (SELECT 1 FROM profiles WHERE id = NEW.user_id AND role = 'observer') THEN
    RAISE EXCEPTION '참관 계정은 설문 대상이 아니에요';
  END IF;
  e := survey_end_date(NEW.routine_id, NEW.user_id);
  IF e IS NULL OR today < e OR today > e + 6 THEN
    RAISE EXCEPTION '설문은 루틴 마지막 날부터 7일 동안 낼 수 있어요';
  END IF;
  NEW.created_at := now();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_guard_routine_survey ON routine_surveys;
CREATE TRIGGER trg_guard_routine_survey BEFORE INSERT ON routine_surveys
  FOR EACH ROW EXECUTE FUNCTION guard_routine_survey();

CREATE UNIQUE INDEX IF NOT EXISTS nadaeum_log_survey_once_per_routine
  ON nadaeum_log (user_id, routine_id) WHERE reason = '만족도 조사';

CREATE OR REPLACE FUNCTION on_routine_survey() RETURNS TRIGGER AS $$
DECLARE inserted_id bigint;
BEGIN
  -- 끗짱에게 한마디 → 편지(기존 편지 알림 trg_letter_push가 끗짱에게 알림)
  INSERT INTO letters(from_user_id, routine_id, content) VALUES (NEW.user_id, NEW.routine_id, btrim(NEW.letter));
  -- +10N (루틴 하나에 한 번)
  INSERT INTO nadaeum_log(user_id, amount, reason, routine_id)
  VALUES (NEW.user_id, 10, '만족도 조사', NEW.routine_id)
  ON CONFLICT DO NOTHING
  RETURNING id INTO inserted_id;
  IF inserted_id IS NOT NULL THEN
    PERFORM _mark_nadaeum_trusted();
    UPDATE profiles SET nadaeum = nadaeum + 10 WHERE id = NEW.user_id;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_on_routine_survey ON routine_surveys;
CREATE TRIGGER trg_on_routine_survey AFTER INSERT ON routine_surveys
  FOR EACH ROW EXECUTE FUNCTION on_routine_survey();

-- 알림: 종료일 당일 / 3일 뒤(아직 안 낸 사람만), 같은 날 같은 알림은 한 번만
CREATE OR REPLACE FUNCTION send_survey_notices() RETURNS void AS $$
DECLARE
  m record;
  today date := (now() AT TIME ZONE 'Asia/Seoul')::date;
BEGIN
  FOR m IN
    SELECT rp.routine_id, rp.user_id, r.title, survey_end_date(rp.routine_id, rp.user_id) AS e
      FROM routine_participants rp JOIN routines r ON r.id = rp.routine_id
      JOIN profiles p ON p.id = rp.user_id
     WHERE rp.status = 'approved' AND coalesce(r.archived, false) = false
       AND p.role = 'youth'
       AND rp.user_id IS DISTINCT FROM r.led_by
       AND NOT EXISTS (SELECT 1 FROM routine_surveys s WHERE s.routine_id = rp.routine_id AND s.user_id = rp.user_id)
  LOOP
    CONTINUE WHEN m.e IS NULL OR (today <> m.e AND today <> m.e + 3);
    CONTINUE WHEN EXISTS (
      SELECT 1 FROM notifications
       WHERE user_id = m.user_id AND link = '/routine/?survey=' || m.routine_id
         AND (created_at AT TIME ZONE 'Asia/Seoul')::date = today);
    BEGIN
      PERFORM notify_push(m.user_id,
        CASE WHEN today = m.e THEN '📋 만족도 조사 +10N' ELSE '📋 만족도 조사, 4일 남았어요' END,
        '"' || coalesce(m.title, '루틴') || '" 어땠는지 들려주세요. 설문을 내면 나다움 10N을 드려요!',
        '/routine/?survey=' || m.routine_id);
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING 'send_survey_notices 실패(무시): %', SQLERRM;
    END;
  END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
REVOKE EXECUTE ON FUNCTION send_survey_notices() FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION send_survey_notices() FROM authenticated;
REVOKE EXECUTE ON FUNCTION send_survey_notices() FROM anon;
SELECT cron.unschedule('hankkut-survey-notices') WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'hankkut-survey-notices');
SELECT cron.schedule('hankkut-survey-notices', '0 11 * * *', 'SELECT send_survey_notices()');

-- ════════ 2026-12-16b: 후기 포인트 30N → 20N, 나다움 지급을 끈 루틴도 지급(설문과 같게)
-- · 루틴 하나에 한 번은 그대로(nadaeum_log_review_once_per_routine). 이미 받은 30N은 그대로 둠
CREATE OR REPLACE FUNCTION award_review_nadaeum() RETURNS TRIGGER AS $$
DECLARE inserted_id bigint;
BEGIN
  IF NEW.type <> 'review' OR NEW.routine_id IS NULL THEN RETURN NEW; END IF;
  INSERT INTO nadaeum_log(user_id, amount, reason, routine_id)
  VALUES (NEW.author_id, 20, '후기 작성', NEW.routine_id)
  ON CONFLICT (user_id, routine_id) WHERE reason = '후기 작성' DO NOTHING
  RETURNING id INTO inserted_id;
  IF inserted_id IS NOT NULL THEN
    PERFORM _mark_nadaeum_trusted();
    UPDATE profiles SET nadaeum = nadaeum + 20 WHERE id = NEW.author_id;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ════════ 2026-12-16c: 루틴 중간(절반) 동기부여 알림 — 매일 19시(한국시간)
-- · 대상: 승인된 참여자(담당 끗짱·참관 제외), 6일 이상 루틴만. 자유루틴은 개인 기간(승인일부터 duration_days일)
-- · 중간 날 = 시작일 + (전체일수 올림/2 - 1). 예: 14일 루틴 → 7일째, 15일 → 8일째
-- · 완주 기준 = floor(전체일수 × completion_ratio_pct / 100) (on_cert_nadaeum_payout과 같음)
--   ① 이미 채움 → 앱 푸시(축하)  ② 남은 날을 다 하면 채울 수 있음 → 알림톡 + 앱 푸시  ③ 채우기 어려움 → 앱 푸시(응원)
-- · 알림톡은 send-alimtalk kind='routine_midway'(SOLAPI_TPL_MIDWAY 설정 전에는 기록만 남기고 안 보냄)
CREATE OR REPLACE FUNCTION send_midway_notices() RETURNS void AS $$
DECLARE
  m record;
  today date := (now() AT TIME ZONE 'Asia/Seoul')::date;
  days int; goal int; cnt int; left_days int; need int; mid date; lnk text;
BEGIN
  FOR m IN
    SELECT rp.routine_id, rp.user_id, r.title, coalesce(r.completion_ratio_pct, 67) AS ratio,
           CASE WHEN coalesce(r.is_free, false) THEN (rp.approved_at AT TIME ZONE 'UTC')::date ELSE r.start_date END AS s,
           CASE WHEN coalesce(r.is_free, false) THEN rp.duration_days ELSE (r.end_date - r.start_date + 1) END AS d
      FROM routine_participants rp JOIN routines r ON r.id = rp.routine_id
      JOIN profiles p ON p.id = rp.user_id
     WHERE rp.status = 'approved' AND coalesce(r.archived, false) = false
       AND p.role = 'youth' AND rp.user_id IS DISTINCT FROM r.led_by
  LOOP
    CONTINUE WHEN m.s IS NULL OR m.d IS NULL OR m.d < 6;
    days := m.d;
    mid := m.s + ((days + 1) / 2 - 1);
    CONTINUE WHEN today <> mid;
    lnk := '/routine/?routine=' || m.routine_id;
    CONTINUE WHEN EXISTS (SELECT 1 FROM notifications WHERE user_id = m.user_id AND link = lnk AND title LIKE '%절반%');
    goal := GREATEST(1, floor(days * m.ratio / 100.0)::int);
    SELECT count(*) INTO cnt FROM certifications WHERE routine_id = m.routine_id AND user_id = m.user_id;
    left_days := (m.s + days - 1) - today + 1;   -- 오늘 포함 남은 날
    need := goal - cnt;
    BEGIN
      IF need <= 0 THEN
        PERFORM notify_push(m.user_id, '🎉 벌써 절반, 완주 기준도 달성!',
          '"' || m.title || '" ' || cnt || '일 인증으로 완주 기준을 채웠어요. 남은 기간도 한끗씩 이어가 봐요!', lnk);
      ELSIF need <= left_days THEN
        PERFORM notify_alimtalk(m.user_id, 'routine_midway', m.routine_id);
        PERFORM notify_push(m.user_id, '💪 루틴 절반 왔어요!',
          '"' || m.title || '" 지금까지 ' || cnt || '일 인증! 완주 기준까지 ' || need || '번 남았어요.', lnk);
      ELSE
        PERFORM notify_push(m.user_id, '🌱 루틴 절반 왔어요',
          '"' || m.title || '" 남은 ' || left_days || '일도 함께해요. 오늘 한끗부터 다시 시작해 볼까요?', lnk);
      END IF;
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING 'send_midway_notices 실패(무시): %', SQLERRM;
    END;
  END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
REVOKE EXECUTE ON FUNCTION send_midway_notices() FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION send_midway_notices() FROM authenticated;
REVOKE EXECUTE ON FUNCTION send_midway_notices() FROM anon;
SELECT cron.unschedule('hankkut-midway') WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'hankkut-midway');
SELECT cron.schedule('hankkut-midway', '0 10 * * *', 'SELECT send_midway_notices()');

-- ════════ 2026-12-16d: 배너 하나로 — 보일 곳(한끗루틴 / 유스-잇 / 둘 다)
-- · 기존 배너는 'routine'(지금처럼 한끗루틴에만). 유스-잇 홈 슬라이드는 youthit·both 배너를 먼저, 그 뒤에 프로그램 소개 3장
-- · 읽기 권한은 기존 banners_select(active = true) 그대로 — 유스-잇은 비로그인(anon)으로 읽음
ALTER TABLE banners ADD COLUMN IF NOT EXISTS show_on text NOT NULL DEFAULT 'routine'
  CHECK (show_on IN ('routine', 'youthit', 'both'));

-- ════════ 2026-12-16e: 배너 오른쪽 그림(side_image) — 투명 PNG 주소 또는 이모지 1개. 비우면 글씨만
-- · 한끗루틴 홈 배너는 글씨 왼쪽·그림 오른쪽으로 바뀜, 유스-잇 슬라이드는 오른쪽 동그라미 자리에 그림
ALTER TABLE banners ADD COLUMN IF NOT EXISTS side_image text;

-- ════════ 2026-12-17a: 리워드 교환 — 새 신청 관리자 알림 + 발송 메모
-- · 교환 신청이 들어오면 관리자에게 푸시(관리자 앱은 「🎁 리워드」 탭으로 열림)
-- · admin_note: 발송완료 처리할 때 운영진이 남기는 메모(보낸 상품권·발송일 등). 청소년에게는 보이지 않음
ALTER TABLE reward_redemptions ADD COLUMN IF NOT EXISTS admin_note text;

CREATE OR REPLACE FUNCTION on_redemption_notify_admins() RETURNS TRIGGER AS $$
DECLARE nm text; ttl text; cst int;
BEGIN
  SELECT name INTO nm FROM profiles WHERE id = NEW.user_id;
  SELECT title, cost INTO ttl, cst FROM rewards WHERE id = NEW.reward_id;
  PERFORM notify_admins(
    '🎁 리워드 교환 신청',
    coalesce(nm, '누군가') || '님 · ' || coalesce(ttl, '리워드') || coalesce(' (' || cst || 'N)', ''),
    '/routine/', ARRAY[NEW.user_id], '/routine/admin.html?tab=reward'
  );
  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'on_redemption_notify_admins 실패(무시): %', SQLERRM;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_redemption_notify_admins ON reward_redemptions;
CREATE TRIGGER trg_redemption_notify_admins AFTER INSERT ON reward_redemptions
  FOR EACH ROW EXECUTE FUNCTION on_redemption_notify_admins();

-- ════════ 2026-12-18a: 만족도 조사 6번(선택) 「앞으로 한끗루틴에서 진행했으면 하는 루틴」
ALTER TABLE routine_surveys ADD COLUMN IF NOT EXISTS wish_routine text;

-- ════════ 2026-12-18b: 청소년 신규 가입 이벤트 +50N (2027-01-31까지, 한국 시간)
-- · 지급 시점: 가입 완료 순간 = 회원가입 관리자 알림과 같은 기준(이메일은 INSERT 때, 카카오는 추가 정보 입력을 마쳐 privacy_agreed_at이 채워질 때)
-- · 청소년(role='youth')만. 끗짱·참관 제외. 한 사람에 한 번(유니크 인덱스)
-- · 기간이 지나면 트리거는 그대로 두어도 지급되지 않음
CREATE UNIQUE INDEX IF NOT EXISTS nadaeum_log_signup_event_once
  ON nadaeum_log (user_id) WHERE reason = '신규 가입 이벤트';

CREATE OR REPLACE FUNCTION on_profile_signup_event_nadaeum() RETURNS TRIGGER AS $$
DECLARE inserted_id bigint;
BEGIN
  IF (now() AT TIME ZONE 'Asia/Seoul')::date > DATE '2027-01-31' THEN RETURN NEW; END IF;
  IF coalesce(NEW.role, '') <> 'youth' THEN RETURN NEW; END IF;
  IF TG_OP = 'INSERT' THEN
    IF NEW.privacy_agreed_at IS NULL THEN RETURN NEW; END IF;
  ELSE
    IF OLD.privacy_agreed_at IS NOT NULL OR NEW.privacy_agreed_at IS NULL THEN RETURN NEW; END IF;
  END IF;
  INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (NEW.id, 50, '신규 가입 이벤트')
  ON CONFLICT (user_id) WHERE reason = '신규 가입 이벤트' DO NOTHING
  RETURNING id INTO inserted_id;
  IF inserted_id IS NOT NULL THEN
    PERFORM _mark_nadaeum_trusted();
    UPDATE profiles SET nadaeum = coalesce(nadaeum, 0) + 50 WHERE id = NEW.id;
    BEGIN
      PERFORM notify_push(NEW.id, '🎉 가입 축하 +50N',
        '한끗루틴에 온 걸 환영해요! 나다움 포인트 50N을 드렸어요. 모은 포인트는 상점에서 상품으로 바꿀 수 있어요.', '/routine/');
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING '가입 축하 알림 실패(무시): %', SQLERRM;
    END;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_profile_signup_event_nadaeum ON profiles;
CREATE TRIGGER trg_profile_signup_event_nadaeum AFTER INSERT OR UPDATE OF privacy_agreed_at ON profiles
  FOR EACH ROW EXECUTE FUNCTION on_profile_signup_event_nadaeum();

-- ============================================================
-- 2026-12-18c  카카오 가입자 연락 이메일
-- 카카오 로그인은 이메일을 받지 않아서, 추가 정보 화면에서 받은 이메일을 profiles.contact_email 에 저장
-- (이메일로 가입한 사람은 로그인 이메일이 따로 있으니 비워 둠)
-- ============================================================
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS contact_email text;

-- ============================================================
-- 2026-12-18d  관리자 앱 사람 목록에 이메일
-- 로그인 이메일은 auth.users 에만 있어서 관리자 전용 함수로 읽음(관리자가 아니면 빈 목록)
-- ============================================================
CREATE OR REPLACE FUNCTION admin_user_emails()
RETURNS TABLE(id uuid, email text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public, auth AS $$
  SELECT u.id, u.email::text FROM auth.users u WHERE is_admin();
$$;
REVOKE ALL ON FUNCTION admin_user_emails() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION admin_user_emails() TO authenticated;

-- ============================================================
-- 2026-12-18e  청소년 확인 서류 보관기한(심사 후 30일)
-- · verify_reviewed_at: 승인·반려된 시각(다시 대기로 바뀌면 비움) — 트리거가 채움
-- · 관리자가 verify-docs 파일을 지울 수 있게(관리자 앱이 열릴 때 30일 지난 서류를 지움)
-- · 이미 심사가 끝난 서류는 오늘을 심사일로 보고 30일 뒤부터 지움
-- ============================================================
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS verify_reviewed_at timestamptz;

CREATE OR REPLACE FUNCTION set_verify_reviewed_at() RETURNS TRIGGER AS $$
BEGIN
  IF NEW.verify_status IS DISTINCT FROM OLD.verify_status THEN
    IF NEW.verify_status IN ('approved','rejected') THEN NEW.verify_reviewed_at := now();
    ELSE NEW.verify_reviewed_at := NULL; END IF;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;
DROP TRIGGER IF EXISTS trg_set_verify_reviewed_at ON profiles;
CREATE TRIGGER trg_set_verify_reviewed_at BEFORE UPDATE OF verify_status ON profiles
  FOR EACH ROW EXECUTE FUNCTION set_verify_reviewed_at();

UPDATE profiles SET verify_reviewed_at = now()
  WHERE verify_status IN ('approved','rejected') AND verify_reviewed_at IS NULL;

DROP POLICY IF EXISTS "verify_docs_delete_own" ON storage.objects;
CREATE POLICY "verify_docs_delete_own" ON storage.objects FOR DELETE USING (
  bucket_id = 'verify-docs' AND ((storage.foldername(name))[1] = auth.uid()::text OR is_admin())
);

-- ============================================================
-- 2026-12-18f  가입 이벤트 +50N 조건 보강 (2026-12-18 실행 완료)
-- 이메일 가입인데 privacy_agreed_at이 비어 들어온 청소년(조윤서)이 못 받음 → 동의 시각이 채워질 때 또는
-- 청소년 가입 정보(실명·생년월일·휴대폰·지역)가 다 채워질 때 지급. 이벤트 시작(12/18 13:30) 뒤 못 받은 1명 소급 지급.
-- ============================================================
CREATE OR REPLACE FUNCTION on_profile_signup_event_nadaeum() RETURNS TRIGGER AS $$
DECLARE inserted_id bigint; done_new boolean; done_old boolean;
BEGIN
  IF (now() AT TIME ZONE 'Asia/Seoul')::date > DATE '2027-01-31' THEN RETURN NEW; END IF;
  IF coalesce(NEW.role, '') <> 'youth' THEN RETURN NEW; END IF;
  done_new := NEW.real_name IS NOT NULL AND NEW.birth_date IS NOT NULL AND NEW.phone IS NOT NULL AND NEW.region_sido IS NOT NULL;
  IF TG_OP = 'INSERT' THEN
    IF NEW.privacy_agreed_at IS NULL AND NOT done_new THEN RETURN NEW; END IF;
  ELSE
    done_old := OLD.real_name IS NOT NULL AND OLD.birth_date IS NOT NULL AND OLD.phone IS NOT NULL AND OLD.region_sido IS NOT NULL;
    IF NOT ((OLD.privacy_agreed_at IS NULL AND NEW.privacy_agreed_at IS NOT NULL) OR (NOT done_old AND done_new)) THEN RETURN NEW; END IF;
  END IF;
  INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (NEW.id, 50, '신규 가입 이벤트')
  ON CONFLICT (user_id) WHERE reason = '신규 가입 이벤트' DO NOTHING
  RETURNING id INTO inserted_id;
  IF inserted_id IS NOT NULL THEN
    PERFORM _mark_nadaeum_trusted();
    UPDATE profiles SET nadaeum = coalesce(nadaeum, 0) + 50 WHERE id = NEW.id;
    BEGIN
      PERFORM notify_push(NEW.id, '🎉 가입 축하 +50N',
        '한끗루틴에 온 걸 환영해요! 나다움 포인트 50N을 드렸어요. 모은 포인트는 상점에서 상품으로 바꿀 수 있어요.', '/routine/');
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING '가입 축하 알림 실패(무시): %', SQLERRM;
    END;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_profile_signup_event_nadaeum ON profiles;
CREATE TRIGGER trg_profile_signup_event_nadaeum
  AFTER INSERT OR UPDATE OF privacy_agreed_at, real_name, birth_date, phone, region_sido ON profiles
  FOR EACH ROW EXECUTE FUNCTION on_profile_signup_event_nadaeum();

-- ============================================================
-- 2026-12-18g  가입 트리거 복구 + 빈 동의 시각 채우기 (2026-12-18 실행 완료)
-- 원인: 서버에 on_auth_user_created(auth.users) 트리거가 없어 이메일 가입자 프로필을 앱 폴백이 만들며 privacy_agreed_at·marketing_agreed를 빠뜨림
-- 결과: 트리거 1, 빈 동의(이메일 가입) 0, 전체 빈 동의 2(추가 정보 미완료 카카오 계정)
-- ============================================================
-- 1) 가입 트리거 함수: 이메일 가입(실명이 메타데이터에 있음)이면 동의 시각 기록 — 끗짱 이메일 가입도 포함
CREATE OR REPLACE FUNCTION handle_new_user()
RETURNS TRIGGER AS $$
DECLARE v_role text;
BEGIN
  v_role := CASE WHEN NEW.raw_user_meta_data->>'role' IN ('kkutjjang', 'observer')
                 THEN NEW.raw_user_meta_data->>'role' ELSE 'youth' END;
  INSERT INTO profiles (id, name, role, real_name, birth_date, phone, region_sido, region_sigugun, school_status, kkutjjang_status, privacy_agreed_at, marketing_agreed)
  VALUES (
    NEW.id,
    COALESCE(NEW.raw_user_meta_data->>'name', NEW.raw_user_meta_data->>'full_name', '익명'),
    v_role,
    NEW.raw_user_meta_data->>'real_name',
    NULLIF(NEW.raw_user_meta_data->>'birth_date','')::date,
    NEW.raw_user_meta_data->>'phone',
    NEW.raw_user_meta_data->>'region_sido',
    NEW.raw_user_meta_data->>'region_sigugun',
    NEW.raw_user_meta_data->>'school_status',
    CASE
      WHEN v_role = 'youth' THEN 'none'
      WHEN v_role = 'observer' THEN 'pending'
      WHEN NEW.email IN ('dev@youthvoice.or.kr','yv@youthvoice.or.kr') THEN 'approved'
      WHEN (now() AT TIME ZONE 'Asia/Seoul')::date = DATE '2026-09-21' THEN 'approved'
      ELSE 'pending'
    END,
    CASE WHEN NULLIF(NEW.raw_user_meta_data->>'real_name','') IS NOT NULL THEN now() ELSE NULL END,
    COALESCE((NEW.raw_user_meta_data->>'marketing_agreed')::boolean, false)
  )
  ON CONFLICT (id) DO NOTHING;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- 2) 트리거 다시 걸기
DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION handle_new_user();

-- 3) 비어 있는 동의 시각 채우기 — 가입 화면(필수 동의)을 거친 이메일 가입자만, 가입 시각으로.
--    관리자 「새 가입」 알림·가입 이벤트 지급이 다시 울리지 않게 이 작업 동안만 두 트리거를 끔
ALTER TABLE profiles DISABLE TRIGGER trg_profile_signup_notify_admins;
ALTER TABLE profiles DISABLE TRIGGER trg_profile_signup_event_nadaeum;
UPDATE profiles p SET privacy_agreed_at = p.created_at,
       marketing_agreed = COALESCE((u.raw_user_meta_data->>'marketing_agreed')::boolean, p.marketing_agreed, false)
FROM auth.users u
WHERE u.id = p.id AND p.privacy_agreed_at IS NULL
  AND NULLIF(u.raw_user_meta_data->>'real_name','') IS NOT NULL;
ALTER TABLE profiles ENABLE TRIGGER trg_profile_signup_notify_admins;
ALTER TABLE profiles ENABLE TRIGGER trg_profile_signup_event_nadaeum;

-- 4) 확인
SELECT (SELECT count(*) FROM pg_trigger WHERE tgname = 'on_auth_user_created') AS 가입트리거,
       (SELECT count(*) FROM profiles p JOIN auth.users u ON u.id = p.id
         WHERE p.privacy_agreed_at IS NULL AND NULLIF(u.raw_user_meta_data->>'real_name','') IS NOT NULL) AS 남은_빈동의_이메일가입,
       (SELECT count(*) FROM profiles WHERE privacy_agreed_at IS NULL) AS 전체_빈동의;

-- ============================================================
-- 2026-12-18h  결과보고서 제출용 개인정보 제3자 제공 동의(루틴 신청 때)
-- 루틴마다 받는 기관(후원·파트너)이 달라 신청 기록에 동의 시각과 그때 안내한 기관 이름을 남김
-- ============================================================
ALTER TABLE routine_participants ADD COLUMN IF NOT EXISTS third_party_agreed_at timestamptz;
ALTER TABLE routine_participants ADD COLUMN IF NOT EXISTS third_party_orgs text;

-- ============================================================
-- 2026-12-18i  인증 사진 비공개 — cert-photos 버킷(인증·후기·댓글·편지·끗짱 글 사진)을 로그인한 사람만 보게
-- 앱은 저장된 공개 주소를 화면에 그릴 때 1시간짜리 서명 주소로 바꿔 보여 줌(_cpFix). 로그인 전에는 자물쇠 그림
-- ============================================================
UPDATE storage.buckets SET public = false WHERE id = 'cert-photos';
DROP POLICY IF EXISTS "cert_photos_select_all" ON storage.objects;
CREATE POLICY "cert_photos_select_all" ON storage.objects FOR SELECT USING (
  bucket_id = 'cert-photos' AND auth.uid() IS NOT NULL
);

-- ════════ 2026-12-20a: 신고·차단(앱스토어 가이드라인 1.2 — 사용자 글이 있는 앱은 신고·차단 필수) ════════
-- · content_reports: 인증글·게시글·댓글 신고. 신고 순간의 글·사진을 서버가 복사해 둠(나중에 지워져도 관리자가 확인 가능)
--   신고자는 자기 신고만 보고, 관리자는 전부 보고 처리(숨김·삭제·문제없음). 같은 글을 두 번 신고하면 무시
-- · user_blocks: 차단 — 차단한 사람 글·댓글이 내 화면에서 안 보임(앱에서 걸러냄). 본인만 보고 지움
-- · 신고가 들어오면 관리자 앱으로 알림(?tab=reports)
CREATE TABLE IF NOT EXISTS content_reports (
  id           bigint PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  reporter_id  uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users ON DELETE CASCADE,
  target_type  text NOT NULL CHECK (target_type IN ('cert','post','cert_comment','post_comment')),
  target_id    bigint NOT NULL,
  target_user  uuid REFERENCES auth.users ON DELETE SET NULL,
  target_text  text,
  target_photo text,
  reason       text NOT NULL,
  status       text NOT NULL DEFAULT 'open' CHECK (status IN ('open','removed','dismissed')),
  handled_at   timestamptz,
  created_at   timestamptz NOT NULL DEFAULT now(),
  UNIQUE (reporter_id, target_type, target_id)
);
ALTER TABLE content_reports ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "reports_insert_own" ON content_reports;
CREATE POLICY "reports_insert_own" ON content_reports FOR INSERT TO authenticated WITH CHECK (reporter_id = auth.uid());
DROP POLICY IF EXISTS "reports_select" ON content_reports;
CREATE POLICY "reports_select" ON content_reports FOR SELECT TO authenticated USING (reporter_id = auth.uid() OR is_admin());
DROP POLICY IF EXISTS "reports_update_admin" ON content_reports;
CREATE POLICY "reports_update_admin" ON content_reports FOR UPDATE TO authenticated USING (is_admin());

-- 신고 대상의 작성자·글·사진을 서버가 채움(앱이 보낸 값은 믿지 않음). 없는 글이면 거절
CREATE OR REPLACE FUNCTION content_report_fill() RETURNS trigger AS $$
BEGIN
  NEW.status := 'open'; NEW.handled_at := NULL;
  IF NEW.target_type = 'cert' THEN
    SELECT user_id, content, coalesce(photo_urls[1], photo_url) INTO NEW.target_user, NEW.target_text, NEW.target_photo FROM certifications WHERE id = NEW.target_id;
  ELSIF NEW.target_type = 'post' THEN
    SELECT author_id, concat_ws(E'\n', title, content), photo_url INTO NEW.target_user, NEW.target_text, NEW.target_photo FROM posts WHERE id = NEW.target_id;
  ELSIF NEW.target_type = 'cert_comment' THEN
    SELECT user_id, content, photo_url INTO NEW.target_user, NEW.target_text, NEW.target_photo FROM cert_comments WHERE id = NEW.target_id;
  ELSE
    SELECT user_id, content, photo_url INTO NEW.target_user, NEW.target_text, NEW.target_photo FROM post_comments WHERE id = NEW.target_id;
  END IF;
  IF NEW.target_user IS NULL AND NEW.target_text IS NULL AND NEW.target_photo IS NULL THEN
    RAISE EXCEPTION '신고할 글을 찾지 못했어요';
  END IF;
  NEW.reason := left(coalesce(NEW.reason, ''), 300);
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
DROP TRIGGER IF EXISTS trg_content_report_fill ON content_reports;
CREATE TRIGGER trg_content_report_fill BEFORE INSERT ON content_reports FOR EACH ROW EXECUTE FUNCTION content_report_fill();

CREATE OR REPLACE FUNCTION content_report_notify() RETURNS trigger AS $$
BEGIN
  PERFORM notify_admins('🚨 신고가 들어왔어요',
    (CASE NEW.target_type WHEN 'cert' THEN '인증글' WHEN 'post' THEN '게시글' ELSE '댓글' END) || ' · ' || NEW.reason,
    '/routine/admin.html?tab=reports', '{}', '/routine/admin.html?tab=reports');
  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  RAISE WARNING '신고 알림 실패(무시): %', SQLERRM; RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
DROP TRIGGER IF EXISTS trg_content_report_notify ON content_reports;
CREATE TRIGGER trg_content_report_notify AFTER INSERT ON content_reports FOR EACH ROW EXECUTE FUNCTION content_report_notify();

CREATE TABLE IF NOT EXISTS user_blocks (
  blocker_id uuid NOT NULL DEFAULT auth.uid() REFERENCES auth.users ON DELETE CASCADE,
  blocked_id uuid NOT NULL REFERENCES auth.users ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (blocker_id, blocked_id),
  CHECK (blocker_id <> blocked_id)
);
ALTER TABLE user_blocks ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "blocks_own" ON user_blocks;
CREATE POLICY "blocks_own" ON user_blocks FOR ALL TO authenticated USING (blocker_id = auth.uid()) WITH CHECK (blocker_id = auth.uid());

-- ════════ 2026-12-20b: 인증글 이모지 반응(❤️ 외에 👏 🔥 😂 🥹 💪) ════════
-- ❤️는 지금처럼 cert_likes(통계·알림 그대로), 나머지 5개는 cert_reactions. 한 사람이 한 글에 여러 반응 가능.
-- 볼 수 있는 사람은 cert_likes와 같음(그 인증글을 볼 수 있는 사람). 알림은 그 사람이 이 글에 처음 반응했을 때만(여러 개 눌러도 1번)
CREATE TABLE IF NOT EXISTS cert_reactions (
  cert_id    bigint NOT NULL REFERENCES certifications(id) ON DELETE CASCADE,
  user_id    uuid   NOT NULL DEFAULT auth.uid() REFERENCES auth.users ON DELETE CASCADE,
  emoji      text   NOT NULL CHECK (emoji IN ('👏','🔥','😂','🥹','💪')),
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (cert_id, user_id, emoji)
);
ALTER TABLE cert_reactions ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "cr_select" ON cert_reactions;
CREATE POLICY "cr_select" ON cert_reactions FOR SELECT USING (
  auth.uid() = user_id
  OR EXISTS (
    SELECT 1 FROM certifications c WHERE c.id = cert_reactions.cert_id AND (
      c.user_id = auth.uid()
      OR auth.uid() IN (SELECT user_id FROM routine_participants WHERE routine_id = c.routine_id AND status = 'approved')
      OR auth.uid() IN (SELECT created_by FROM routines WHERE id = c.routine_id)
      OR auth.uid() IN (SELECT led_by FROM routines WHERE id = c.routine_id)
      OR can_observe(c.routine_id)
    )
  )
  OR is_admin()
);
DROP POLICY IF EXISTS "cr_insert" ON cert_reactions;
CREATE POLICY "cr_insert" ON cert_reactions FOR INSERT TO authenticated WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS "cr_delete" ON cert_reactions;
CREATE POLICY "cr_delete" ON cert_reactions FOR DELETE TO authenticated USING (auth.uid() = user_id);

CREATE OR REPLACE FUNCTION on_cert_reaction_push() RETURNS trigger AS $$
DECLARE cert_owner uuid; who text;
BEGIN
  SELECT user_id INTO cert_owner FROM certifications WHERE id = NEW.cert_id;
  IF cert_owner IS NULL OR cert_owner = NEW.user_id THEN RETURN NEW; END IF;
  -- 이미 ❤️나 다른 반응을 남긴 적이 있으면 또 알리지 않음
  IF EXISTS (SELECT 1 FROM cert_likes WHERE cert_id = NEW.cert_id AND user_id = NEW.user_id)
     OR EXISTS (SELECT 1 FROM cert_reactions WHERE cert_id = NEW.cert_id AND user_id = NEW.user_id AND emoji <> NEW.emoji) THEN
    RETURN NEW;
  END IF;
  SELECT name INTO who FROM profiles WHERE id = NEW.user_id;
  PERFORM notify_push(cert_owner, NEW.emoji || ' 응원이 도착했어요', coalesce(who,'누군가') || '님이 내 인증에 ' || NEW.emoji || ' 반응을 남겼어요!', '/youthit-routine/?cert=' || NEW.cert_id);
  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  RAISE WARNING '반응 알림 실패(무시): %', SQLERRM; RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
DROP TRIGGER IF EXISTS trg_cert_reaction_push ON cert_reactions;
CREATE TRIGGER trg_cert_reaction_push AFTER INSERT ON cert_reactions FOR EACH ROW EXECUTE FUNCTION on_cert_reaction_push();

-- ════════ 2026-12-21a: 공지가 올라오면 푸시 알림 ════════
-- 전체 공지(routine_id 없음) → 모든 회원 / 루틴 공지 → 그 루틴 승인된 참여자·담당 끗짱·지정 참관
-- 관리자는 기존 trg_post_notify_admins 로 이미 받으므로 빼고, 작성자·@언급된 사람(언급 알림을 따로 받음)도 뺌.
-- 푸시 구독이 없는 사람은 알림함(🔔)에만 넣어 불필요한 발송 호출을 줄임. 알림 실패가 글 등록을 막지 않음.
CREATE OR REPLACE FUNCTION on_notice_push() RETURNS trigger AS $$
DECLARE
  uid uuid; ttl text; body text; url text; r_title text;
BEGIN
  IF NEW.type <> 'notice' OR coalesce(NEW.hidden, false) THEN RETURN NEW; END IF;
  -- 루틴 공지에서 @전체 언급을 했으면 언급 알림이 이미 같은 사람들에게 가므로 생략
  IF NEW.routine_id IS NOT NULL AND NEW.mention_all THEN RETURN NEW; END IF;

  IF NEW.routine_id IS NOT NULL THEN
    SELECT title INTO r_title FROM routines WHERE id = NEW.routine_id;
    ttl := '📢 ' || left(coalesce(r_title, '루틴'), 20) || ' 새 공지';
  ELSE
    ttl := '📢 한끗루틴 새 공지';
  END IF;
  body := left(coalesce(NULLIF(NEW.title, ''), NEW.content, ''), 60);
  url := '/youthit-routine/?post=' || NEW.id;

  FOR uid IN
    SELECT DISTINCT x FROM (
      SELECT p.id AS x FROM profiles p WHERE NEW.routine_id IS NULL
      UNION SELECT rp.user_id FROM routine_participants rp WHERE NEW.routine_id IS NOT NULL AND rp.routine_id = NEW.routine_id AND rp.status = 'approved'
      UNION SELECT r.led_by FROM routines r WHERE NEW.routine_id IS NOT NULL AND r.id = NEW.routine_id
      UNION SELECT ro.user_id FROM routine_observers ro WHERE NEW.routine_id IS NOT NULL AND ro.routine_id = NEW.routine_id
    ) t
    WHERE x IS NOT NULL
      AND x IS DISTINCT FROM NEW.author_id
      AND x NOT IN (SELECT admin_user_ids())
      AND NOT (x = ANY(coalesce(NEW.mentions, '{}')))
  LOOP
    BEGIN
      IF EXISTS (SELECT 1 FROM push_subscriptions WHERE user_id = uid) THEN
        PERFORM notify_push(uid, ttl, body, url);
      ELSE
        INSERT INTO notifications(user_id, title, body, link) VALUES (uid, ttl, body, url);
      END IF;
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING '공지 알림 실패(무시): %', SQLERRM;
    END;
  END LOOP;
  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  RAISE WARNING '공지 알림 전체 실패(무시): %', SQLERRM; RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
REVOKE EXECUTE ON FUNCTION on_notice_push() FROM PUBLIC;
DROP TRIGGER IF EXISTS trg_notice_push ON posts;
CREATE TRIGGER trg_notice_push AFTER INSERT ON posts FOR EACH ROW EXECUTE FUNCTION on_notice_push();

-- ════════ 2026-12-22a: 모집 시작일 오픈 알림(푸시) ════════
-- 매일 한국 09:00, 오늘이 모집 시작일(recruit_start_date)인 기획 루틴을 청소년 회원에게 알림.
-- 학교밖 전용 루틴은 학교밖·대안학교로 가입한 청소년에게만. 이미 신청한 사람·같은 날 받은 사람은 뺌.
-- 푸시 구독이 없으면 알림함에만. 알림톡은 안 함.
CREATE OR REPLACE FUNCTION send_recruit_open_notices()
RETURNS void AS $$
DECLARE
  r record; uid uuid;
  today date := (now() AT TIME ZONE 'Asia/Seoul')::date;
  ttl text := '🌱 새 루틴 모집 시작!';
  body text; url text;
BEGIN
  FOR r IN
    SELECT id, title, eligibility FROM routines
    WHERE coalesce(archived, false) = false
      AND coalesce(is_free, false) = false
      AND status = 'recruit'
      AND recruit_start_date = today
  LOOP
    body := '"' || r.title || '" 루틴 모집이 오늘 열렸어요. 자리가 차기 전에 신청해 보세요!';
    url := '/routine/?routine=' || r.id;
    FOR uid IN
      SELECT p.id FROM profiles p
      WHERE p.role = 'youth'
        AND (r.eligibility IS DISTINCT FROM 'out_of_school' OR p.school_status IN ('out_of_school', 'alternative'))
        AND NOT EXISTS (SELECT 1 FROM routine_participants rp WHERE rp.routine_id = r.id AND rp.user_id = p.id)
        AND NOT EXISTS (SELECT 1 FROM notifications n WHERE n.user_id = p.id AND n.title = ttl AND n.link = url)
    LOOP
      BEGIN
        IF EXISTS (SELECT 1 FROM push_subscriptions WHERE user_id = uid) THEN
          PERFORM notify_push(uid, ttl, body, url);
        ELSE
          INSERT INTO notifications(user_id, title, body, link) VALUES (uid, ttl, body, url);
        END IF;
      EXCEPTION WHEN OTHERS THEN
        RAISE WARNING '모집 오픈 알림 실패(무시): %', SQLERRM;
      END;
    END LOOP;
  END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
REVOKE EXECUTE ON FUNCTION send_recruit_open_notices() FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION send_recruit_open_notices() FROM authenticated;
REVOKE EXECUTE ON FUNCTION send_recruit_open_notices() FROM anon;

SELECT cron.unschedule('hankkut-recruit-open')
 WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'hankkut-recruit-open');
SELECT cron.schedule('hankkut-recruit-open', '0 0 * * *', 'SELECT send_recruit_open_notices()');

-- ════════ 2026-12-22b: 루틴 댓글왕(선택) — 끝난 다음 날 09시 자동 지급 ════════
-- 루틴 만들 때 켜면, 그 루틴 인증글에 댓글·답글을 가장 많이 단 참여자(공동 1등 모두)에게
-- 정한 나다움 포인트를 줌. 담당 끗짱·관리자는 제외, 댓글 0개면 아무도 안 받음. 한 루틴에 한 번만.
ALTER TABLE routines ADD COLUMN IF NOT EXISTS comment_king_enabled boolean NOT NULL DEFAULT false;
ALTER TABLE routines ADD COLUMN IF NOT EXISTS comment_king_points  int     NOT NULL DEFAULT 30 CHECK (comment_king_points >= 0);
ALTER TABLE routines ADD COLUMN IF NOT EXISTS comment_king_awarded_at timestamptz;

CREATE OR REPLACE FUNCTION award_comment_kings()
RETURNS void AS $$
DECLARE
  r record; k record; top int;
  today date := (now() AT TIME ZONE 'Asia/Seoul')::date;
BEGIN
  FOR r IN
    SELECT id, title, led_by, comment_king_points AS pts FROM routines
    WHERE comment_king_enabled AND comment_king_awarded_at IS NULL
      AND coalesce(is_free, false) = false
      AND status IS DISTINCT FROM 'cancelled'
      AND end_date IS NOT NULL AND end_date < today
    FOR UPDATE SKIP LOCKED
  LOOP
    CREATE TEMP TABLE IF NOT EXISTS _ck(user_id uuid, n int) ON COMMIT DROP;
    TRUNCATE _ck;
    INSERT INTO _ck
      SELECT cc.user_id, count(*)::int FROM cert_comments cc
        JOIN certifications c ON c.id = cc.cert_id
       WHERE c.routine_id = r.id
         AND EXISTS (SELECT 1 FROM routine_participants rp WHERE rp.routine_id = r.id AND rp.user_id = cc.user_id AND rp.status = 'approved')
         AND cc.user_id IS DISTINCT FROM r.led_by
         AND cc.user_id NOT IN (SELECT admin_user_ids())
       GROUP BY cc.user_id;
    SELECT max(n) INTO top FROM _ck;
    IF coalesce(top, 0) > 0 AND r.pts > 0 THEN
      FOR k IN SELECT user_id FROM _ck WHERE n = top LOOP
        PERFORM _mark_nadaeum_trusted();
        UPDATE profiles SET nadaeum = nadaeum + r.pts WHERE id = k.user_id;
        INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (k.user_id, r.pts, '댓글왕 · ' || r.title);
        BEGIN
          PERFORM notify_push(k.user_id, '👑 댓글왕이 됐어요!',
            '"' || r.title || '" 루틴에서 댓글 ' || top || '개로 댓글왕! 나다움 ' || r.pts || 'N을 드렸어요.',
            '/routine/?routine=' || r.id);
        EXCEPTION WHEN OTHERS THEN
          RAISE WARNING '댓글왕 알림 실패(무시): %', SQLERRM;
        END;
      END LOOP;
    END IF;
    UPDATE routines SET comment_king_awarded_at = now() WHERE id = r.id;
  END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
REVOKE EXECUTE ON FUNCTION award_comment_kings() FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION award_comment_kings() FROM authenticated;
REVOKE EXECUTE ON FUNCTION award_comment_kings() FROM anon;

SELECT cron.unschedule('hankkut-comment-king')
 WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'hankkut-comment-king');
SELECT cron.schedule('hankkut-comment-king', '0 0 * * *', 'SELECT award_comment_kings()');

-- ════════ 2026-12-22c: 댓글왕 기록 + 앱 축하 화면 ════════
-- 누가 어느 루틴에서 몇 개로 댓글왕이 됐는지 남기고, 본인이 앱에서 축하 화면을 봤는지(seen_at) 기록.
CREATE TABLE IF NOT EXISTS comment_kings (
  id            bigint PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  routine_id    bigint NOT NULL REFERENCES routines(id) ON DELETE CASCADE,
  user_id       uuid   NOT NULL REFERENCES auth.users ON DELETE CASCADE,
  comment_count int    NOT NULL,
  points        int    NOT NULL,
  seen_at       timestamptz,
  created_at    timestamptz NOT NULL DEFAULT now(),
  UNIQUE (routine_id, user_id)
);
ALTER TABLE comment_kings ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "ck_select" ON comment_kings;
CREATE POLICY "ck_select" ON comment_kings FOR SELECT USING (auth.uid() = user_id OR is_admin());
-- 쓰기는 서버 함수만(직접 INSERT/UPDATE 정책 없음)

-- 본인이 축하 화면을 봤다고 표시
CREATE OR REPLACE FUNCTION mark_comment_king_seen(p_id bigint)
RETURNS void AS $$
  UPDATE comment_kings SET seen_at = now() WHERE id = p_id AND user_id = auth.uid() AND seen_at IS NULL;
$$ LANGUAGE sql SECURITY DEFINER SET search_path = public;
REVOKE EXECUTE ON FUNCTION mark_comment_king_seen(bigint) FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION mark_comment_king_seen(bigint) FROM anon;
GRANT EXECUTE ON FUNCTION mark_comment_king_seen(bigint) TO authenticated;

-- 지급 함수: 댓글왕 기록도 남기도록 다시 정의(나머지는 2026-12-22b와 같음)
CREATE OR REPLACE FUNCTION award_comment_kings()
RETURNS void AS $$
DECLARE
  r record; k record; top int;
  today date := (now() AT TIME ZONE 'Asia/Seoul')::date;
BEGIN
  FOR r IN
    SELECT id, title, led_by, comment_king_points AS pts FROM routines
    WHERE comment_king_enabled AND comment_king_awarded_at IS NULL
      AND coalesce(is_free, false) = false
      AND status IS DISTINCT FROM 'cancelled'
      AND end_date IS NOT NULL AND end_date < today
    FOR UPDATE SKIP LOCKED
  LOOP
    CREATE TEMP TABLE IF NOT EXISTS _ck(user_id uuid, n int) ON COMMIT DROP;
    TRUNCATE _ck;
    INSERT INTO _ck
      SELECT cc.user_id, count(*)::int FROM cert_comments cc
        JOIN certifications c ON c.id = cc.cert_id
       WHERE c.routine_id = r.id
         AND EXISTS (SELECT 1 FROM routine_participants rp WHERE rp.routine_id = r.id AND rp.user_id = cc.user_id AND rp.status = 'approved')
         AND cc.user_id IS DISTINCT FROM r.led_by
         AND cc.user_id NOT IN (SELECT admin_user_ids())
       GROUP BY cc.user_id;
    SELECT max(n) INTO top FROM _ck;
    IF coalesce(top, 0) > 0 AND r.pts > 0 THEN
      FOR k IN SELECT user_id FROM _ck WHERE n = top LOOP
        INSERT INTO comment_kings(routine_id, user_id, comment_count, points)
          VALUES (r.id, k.user_id, top, r.pts) ON CONFLICT (routine_id, user_id) DO NOTHING;
        IF NOT FOUND THEN CONTINUE; END IF;
        PERFORM _mark_nadaeum_trusted();
        UPDATE profiles SET nadaeum = nadaeum + r.pts WHERE id = k.user_id;
        INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (k.user_id, r.pts, '댓글왕 · ' || r.title);
        BEGIN
          PERFORM notify_push(k.user_id, '👑 댓글왕이 됐어요!',
            '"' || r.title || '" 루틴에서 댓글 ' || top || '개로 댓글왕! 나다움 ' || r.pts || 'N을 드렸어요.',
            '/routine/?routine=' || r.id);
        EXCEPTION WHEN OTHERS THEN
          RAISE WARNING '댓글왕 알림 실패(무시): %', SQLERRM;
        END;
      END LOOP;
    END IF;
    UPDATE routines SET comment_king_awarded_at = now() WHERE id = r.id;
  END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
REVOKE EXECUTE ON FUNCTION award_comment_kings() FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION award_comment_kings() FROM authenticated;
REVOKE EXECUTE ON FUNCTION award_comment_kings() FROM anon;

-- ════════ 2026-12-23a: 완주 횟수(프로필 테두리용) ════════
-- 사람마다 완주한 루틴 수. 끝난(done) 기간제 루틴에서
--   ① 승인된 참여자로 완주 기준 인증 수(기간 일수 × 완주 비율, 기본 67%) 이상 인증했거나
--   ② 그 루틴의 담당 끗짱이었으면 1번으로 셈(같은 루틴은 한 번만). 자유루틴·취소·보관 루틴은 빼요.
-- 숫자만 돌려주고(누가 어느 루틴을 했는지는 안 줌) 로그인한 사람만 부를 수 있음.
CREATE OR REPLACE FUNCTION completion_counts()
RETURNS TABLE(user_id uuid, n int) AS $$
  WITH rt AS (
    SELECT id, led_by,
           greatest(1, floor(
             (CASE WHEN start_date IS NOT NULL AND end_date IS NOT NULL AND end_date >= start_date
                   THEN (end_date - start_date + 1) ELSE 21 END)
             * coalesce(completion_ratio_pct, 67) / 100.0))::int AS goal
      FROM routines
     WHERE status = 'done' AND coalesce(is_free, false) = false AND coalesce(archived, false) = false
  ),
  done_youth AS (
    SELECT rp.user_id, rt.id AS routine_id
      FROM rt JOIN routine_participants rp ON rp.routine_id = rt.id AND rp.status = 'approved'
     WHERE (SELECT count(*) FROM certifications c WHERE c.routine_id = rt.id AND c.user_id = rp.user_id) >= rt.goal
  ),
  done_leader AS (
    SELECT led_by AS user_id, id AS routine_id FROM rt WHERE led_by IS NOT NULL
  )
  SELECT user_id, count(DISTINCT routine_id)::int AS n
    FROM (SELECT * FROM done_youth UNION SELECT * FROM done_leader) x
   GROUP BY user_id;
$$ LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public;
REVOKE EXECUTE ON FUNCTION completion_counts() FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION completion_counts() FROM anon;
GRANT EXECUTE ON FUNCTION completion_counts() TO authenticated;

-- ════════ 2026-12-23b: 완주 횟수 — 종료일 기준으로도 셈 ════════
-- 루틴 상태(status)는 관리자가 앱을 열 때 'done'으로 바뀌어서, 그 전에는 끝난 루틴이 안 세지던 문제.
-- 종료일이 지났으면(KST) 끝난 것으로 봄. 취소 루틴은 계속 제외.
CREATE OR REPLACE FUNCTION completion_counts()
RETURNS TABLE(user_id uuid, n int) AS $$
  WITH rt AS (
    SELECT id, led_by,
           greatest(1, floor(
             (CASE WHEN start_date IS NOT NULL AND end_date IS NOT NULL AND end_date >= start_date
                   THEN (end_date - start_date + 1) ELSE 21 END)
             * coalesce(completion_ratio_pct, 67) / 100.0))::int AS goal
      FROM routines
     WHERE (status = 'done' OR (status = 'active' AND end_date < (now() AT TIME ZONE 'Asia/Seoul')::date))
       AND coalesce(is_free, false) = false AND coalesce(archived, false) = false
  ),
  done_youth AS (
    SELECT rp.user_id, rt.id AS routine_id
      FROM rt JOIN routine_participants rp ON rp.routine_id = rt.id AND rp.status = 'approved'
     WHERE (SELECT count(*) FROM certifications c WHERE c.routine_id = rt.id AND c.user_id = rp.user_id) >= rt.goal
  ),
  done_leader AS (
    SELECT led_by AS user_id, id AS routine_id FROM rt WHERE led_by IS NOT NULL
  )
  SELECT user_id, count(DISTINCT routine_id)::int AS n
    FROM (SELECT * FROM done_youth UNION SELECT * FROM done_leader) x
   GROUP BY user_id;
$$ LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public;
REVOKE EXECUTE ON FUNCTION completion_counts() FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION completion_counts() FROM anon;
GRANT EXECUTE ON FUNCTION completion_counts() TO authenticated;

-- ════════ 2026-12-23c: 나다움 새 지급 기준(2027년 1월 이후 시작하는 루틴부터) ════════
-- · 인증: 완주 기준을 기다리지 않고 인증할 때마다 바로 cert_point_amount(기본 10N). 같은 날(KST) 두 번째 인증부터는 없음
-- · OT·공유회 참석: 출석 체크하면 50N, 체크 취소하면 50N 회수(meeting_attendance.points에 준 만큼 기록)
-- · 2026년에 시작한 루틴은 예전 방식(완주 기준 달성 시 일괄 지급) 그대로. 자유루틴·나다움 지급을 끈 루틴은 지급 없음
CREATE OR REPLACE FUNCTION on_cert_nadaeum_payout()
RETURNS TRIGGER AS $$
DECLARE
  cnt int;
  r_start date;
  r_end date;
  r_title text;
  r_is_free boolean;
  r_enabled boolean;
  r_ratio int;
  r_point int;
  day_count int;
  cert_goal int;
  paid boolean;
BEGIN
  SELECT count(*) INTO cnt FROM certifications WHERE routine_id = NEW.routine_id AND user_id = NEW.user_id;
  SELECT start_date, end_date, title, is_free, completion_ratio_pct, cert_point_amount, nadaeum_enabled
    INTO r_start, r_end, r_title, r_is_free, r_ratio, r_point, r_enabled FROM routines WHERE id = NEW.routine_id;

  IF r_is_free OR NOT coalesce(r_enabled, true) THEN
    RETURN NEW;
  END IF;

  -- 새 기준(2027-01-01 이후 시작): 인증할 때마다 바로, 하루 1번만
  IF r_start IS NOT NULL AND r_start >= DATE '2027-01-01' THEN
    IF EXISTS (SELECT 1 FROM certifications c
                WHERE c.routine_id = NEW.routine_id AND c.user_id = NEW.user_id AND c.id <> NEW.id
                  AND (c.created_at AT TIME ZONE 'Asia/Seoul')::date = (NEW.created_at AT TIME ZONE 'Asia/Seoul')::date) THEN
      RETURN NEW;
    END IF;
    PERFORM _mark_nadaeum_trusted();
    UPDATE profiles SET nadaeum = nadaeum + coalesce(r_point, 10) WHERE id = NEW.user_id;
    INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (NEW.user_id, coalesce(r_point, 10), '루틴 인증 · ' || coalesce(r_title, ''));
    RETURN NEW;
  END IF;

  -- 예전 기준: 완주 기준 달성 시 일괄 지급, 이후 인증마다
  day_count := GREATEST(1, COALESCE((r_end - r_start), 20) + 1);
  cert_goal := GREATEST(1, FLOOR(day_count * r_ratio / 100.0)::int);

  SELECT nadaeum_paid INTO paid FROM routine_participants WHERE routine_id = NEW.routine_id AND user_id = NEW.user_id;

  IF paid THEN
    PERFORM _mark_nadaeum_trusted();
    UPDATE profiles SET nadaeum = nadaeum + r_point WHERE id = NEW.user_id;
    INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (NEW.user_id, r_point, '루틴 인증 (완주 후 추가 인증)');
  ELSIF cnt >= cert_goal THEN
    PERFORM _mark_nadaeum_trusted();
    UPDATE profiles SET nadaeum = nadaeum + (cnt * r_point) WHERE id = NEW.user_id;
    INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (NEW.user_id, cnt * r_point, '루틴 완주 기준 달성 (인증 ' || cnt || '회 적립분 일괄 지급)');
    UPDATE routine_participants SET nadaeum_paid = true WHERE routine_id = NEW.routine_id AND user_id = NEW.user_id;
    PERFORM notify_push(
      NEW.user_id,
      '🎉 완주 기준 달성!',
      '"' || coalesce(r_title, '루틴') || '"에서 나다움 ' || (cnt * r_point) || 'N이 지급됐어요. 상점에서 리워드로 교환해보세요!'
    );
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- OT·공유회 참석 포인트
ALTER TABLE meeting_attendance ADD COLUMN IF NOT EXISTS points int NOT NULL DEFAULT 0;

CREATE OR REPLACE FUNCTION on_meeting_attendance_points() RETURNS trigger AS $$
DECLARE r record; lbl text;
BEGIN
  IF TG_OP = 'INSERT' THEN
    SELECT title, start_date, is_free, nadaeum_enabled INTO r FROM routines WHERE id = NEW.routine_id;
    IF r.start_date IS NOT NULL AND r.start_date >= DATE '2027-01-01'
       AND NOT coalesce(r.is_free, false) AND coalesce(r.nadaeum_enabled, true) THEN
      NEW.points := 50;
      lbl := CASE NEW.meeting WHEN 'kickoff' THEN 'OT 참석' ELSE '공유회 참석' END;
      PERFORM _mark_nadaeum_trusted();
      UPDATE profiles SET nadaeum = nadaeum + 50 WHERE id = NEW.user_id;
      INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (NEW.user_id, 50, lbl || ' · ' || coalesce(r.title, ''));
    ELSE
      NEW.points := 0;
    END IF;
    RETURN NEW;
  ELSE
    IF coalesce(OLD.points, 0) > 0 THEN
      SELECT title INTO r FROM routines WHERE id = OLD.routine_id;
      lbl := CASE OLD.meeting WHEN 'kickoff' THEN 'OT 참석 취소' ELSE '공유회 참석 취소' END;
      PERFORM _mark_nadaeum_trusted();
      UPDATE profiles SET nadaeum = greatest(0, nadaeum - OLD.points) WHERE id = OLD.user_id;
      INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (OLD.user_id, -OLD.points, lbl || ' · ' || coalesce(r.title, ''));
    END IF;
    RETURN OLD;
  END IF;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
REVOKE EXECUTE ON FUNCTION on_meeting_attendance_points() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS trg_meeting_attendance_points_ins ON meeting_attendance;
CREATE TRIGGER trg_meeting_attendance_points_ins BEFORE INSERT ON meeting_attendance
  FOR EACH ROW EXECUTE FUNCTION on_meeting_attendance_points();
DROP TRIGGER IF EXISTS trg_meeting_attendance_points_del ON meeting_attendance;
CREATE TRIGGER trg_meeting_attendance_points_del AFTER DELETE ON meeting_attendance
  FOR EACH ROW EXECUTE FUNCTION on_meeting_attendance_points();

-- ════════ 2026-12-23d: 모집 오픈 알림 신청(관심) ════════
-- · routine_interests: 모집 시작 전 루틴에 「🔔 오픈 알림 받기」를 누른 사람. 본인만 넣고·빼고·보기, 관리자는 전부 보기
-- · routine_interest_counts(): 루틴별 신청 수(누구나 볼 수 있는 숫자만)
-- · send_interest_open_notices(): 매일 한국 00:00, 오늘 모집이 열린 루틴의 신청자에게 바로 푸시(신청했거나 이미 받은 사람 빼고)
-- · send_recruit_open_notices()(09:00 전체 알림)는 알림 신청자를 빼서 두 번 안 받게
CREATE TABLE IF NOT EXISTS routine_interests (
  routine_id bigint NOT NULL REFERENCES routines(id) ON DELETE CASCADE,
  user_id    uuid   NOT NULL DEFAULT auth.uid() REFERENCES auth.users(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (routine_id, user_id)
);
ALTER TABLE routine_interests ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "ri_select" ON routine_interests;
CREATE POLICY "ri_select" ON routine_interests FOR SELECT USING (user_id = auth.uid() OR is_admin());
DROP POLICY IF EXISTS "ri_insert" ON routine_interests;
CREATE POLICY "ri_insert" ON routine_interests FOR INSERT WITH CHECK (
  user_id = auth.uid()
  AND EXISTS (SELECT 1 FROM routines r WHERE r.id = routine_interests.routine_id
              AND r.status = 'recruit' AND r.recruit_start_date > (now() AT TIME ZONE 'Asia/Seoul')::date)
);
DROP POLICY IF EXISTS "ri_delete" ON routine_interests;
CREATE POLICY "ri_delete" ON routine_interests FOR DELETE USING (user_id = auth.uid());

CREATE OR REPLACE FUNCTION routine_interest_counts()
RETURNS TABLE(routine_id bigint, n int) AS $$
  SELECT routine_id, count(*)::int FROM routine_interests GROUP BY routine_id;
$$ LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public;
GRANT EXECUTE ON FUNCTION routine_interest_counts() TO anon, authenticated;

CREATE OR REPLACE FUNCTION send_interest_open_notices()
RETURNS void AS $$
DECLARE
  r record; uid uuid;
  today date := (now() AT TIME ZONE 'Asia/Seoul')::date;
  ttl text := '🔔 기다리던 루틴 모집이 열렸어요!';
  body text; url text;
BEGIN
  FOR r IN
    SELECT id, title FROM routines
    WHERE coalesce(archived, false) = false AND coalesce(is_free, false) = false
      AND status = 'recruit' AND recruit_start_date = today
  LOOP
    body := '"' || r.title || '" 지금 신청할 수 있어요. 자리가 차기 전에 서둘러요!';
    url := '/routine/?routine=' || r.id;
    FOR uid IN
      SELECT i.user_id FROM routine_interests i
      WHERE i.routine_id = r.id
        AND NOT EXISTS (SELECT 1 FROM routine_participants rp WHERE rp.routine_id = r.id AND rp.user_id = i.user_id)
        AND NOT EXISTS (SELECT 1 FROM notifications n WHERE n.user_id = i.user_id AND n.title = ttl AND n.link = url)
    LOOP
      BEGIN
        IF EXISTS (SELECT 1 FROM push_subscriptions WHERE user_id = uid) THEN
          PERFORM notify_push(uid, ttl, body, url);
        ELSE
          INSERT INTO notifications(user_id, title, body, link) VALUES (uid, ttl, body, url);
        END IF;
      EXCEPTION WHEN OTHERS THEN
        RAISE WARNING '오픈 알림(신청자) 실패(무시): %', SQLERRM;
      END;
    END LOOP;
  END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
REVOKE EXECUTE ON FUNCTION send_interest_open_notices() FROM PUBLIC, anon, authenticated;
SELECT cron.unschedule('hankkut-interest-open') WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'hankkut-interest-open');
SELECT cron.schedule('hankkut-interest-open', '0 15 * * *', 'SELECT send_interest_open_notices()');

CREATE OR REPLACE FUNCTION send_recruit_open_notices()
RETURNS void AS $$
DECLARE
  r record; uid uuid;
  today date := (now() AT TIME ZONE 'Asia/Seoul')::date;
  ttl text := '🌱 새 루틴 모집 시작!';
  body text; url text;
BEGIN
  FOR r IN
    SELECT id, title, eligibility FROM routines
    WHERE coalesce(archived, false) = false
      AND coalesce(is_free, false) = false
      AND status = 'recruit'
      AND recruit_start_date = today
  LOOP
    body := '"' || r.title || '" 루틴 모집이 오늘 열렸어요. 자리가 차기 전에 신청해 보세요!';
    url := '/routine/?routine=' || r.id;
    FOR uid IN
      SELECT p.id FROM profiles p
      WHERE p.role = 'youth'
        AND (r.eligibility IS DISTINCT FROM 'out_of_school' OR p.school_status IN ('out_of_school', 'alternative'))
        AND NOT EXISTS (SELECT 1 FROM routine_participants rp WHERE rp.routine_id = r.id AND rp.user_id = p.id)
        AND NOT EXISTS (SELECT 1 FROM routine_interests ri WHERE ri.routine_id = r.id AND ri.user_id = p.id)
        AND NOT EXISTS (SELECT 1 FROM notifications n WHERE n.user_id = p.id AND n.title = ttl AND n.link = url)
    LOOP
      BEGIN
        IF EXISTS (SELECT 1 FROM push_subscriptions WHERE user_id = uid) THEN
          PERFORM notify_push(uid, ttl, body, url);
        ELSE
          INSERT INTO notifications(user_id, title, body, link) VALUES (uid, ttl, body, url);
        END IF;
      EXCEPTION WHEN OTHERS THEN
        RAISE WARNING '모집 오픈 알림 실패(무시): %', SQLERRM;
      END;
    END LOOP;
  END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;


-- =====================================================
-- [마이그레이션 2026-12-23e] OT·공유회 1시간 전 알림톡이 안 가던 오류 수정
-- · send_meeting_soon_notices() 안의 변수 이름 link가 notifications 표의 link 칸과 겹쳐서
--   모임 1시간 전이 되는 순간 "column reference link is ambiguous" 오류로 통째로 실패(알림톡·푸시 모두 취소됨)
-- · 변수 이름을 v_link로 바꾸고 표 칸은 notifications.link로 명확히 씀. 예약 작업(10분마다)은 그대로
-- =====================================================
CREATE OR REPLACE FUNCTION send_meeting_soon_notices()
RETURNS void AS $$
DECLARE
  r record;
  m record;
  mtype text;
  at_ts timestamptz;
  v_link text;
  label text;
  ttl text;
BEGIN
  FOR r IN
    SELECT id, title, led_by, kickoff_at, closing_at, kickoff_link, closing_link, meeting_link
    FROM routines
    WHERE coalesce(archived, false) = false
      AND status IN ('recruit', 'active')
      AND ((kickoff_at BETWEEN now() + interval '50 minutes' AND now() + interval '70 minutes')
        OR (closing_at BETWEEN now() + interval '50 minutes' AND now() + interval '70 minutes'))
  LOOP
    FOREACH mtype IN ARRAY ARRAY['kickoff', 'closing'] LOOP
      at_ts := CASE mtype WHEN 'kickoff' THEN r.kickoff_at ELSE r.closing_at END;
      v_link := coalesce(nullif(CASE mtype WHEN 'kickoff' THEN r.kickoff_link ELSE r.closing_link END, ''), nullif(r.meeting_link, ''));
      CONTINUE WHEN at_ts IS NULL OR v_link IS NULL
        OR at_ts NOT BETWEEN now() + interval '50 minutes' AND now() + interval '70 minutes';
      label := CASE mtype WHEN 'kickoff' THEN '오리엔테이션' ELSE '공유회' END;
      FOR m IN
        SELECT user_id FROM routine_participants
        WHERE routine_id = r.id AND status = 'approved' AND user_id IS DISTINCT FROM r.led_by
      LOOP
        PERFORM notify_alimtalk(m.user_id, 'meeting_soon', r.id, mtype);
      END LOOP;
      IF r.led_by IS NOT NULL THEN
        PERFORM notify_alimtalk(r.led_by, 'meeting_soon', r.id, mtype); -- 담당 끗짱도 알림톡(2026-12-09c)
        ttl := '⏰ 1시간 뒤 ' || label || '이 시작돼요';
        IF NOT EXISTS (
          SELECT 1 FROM notifications
          WHERE user_id = r.led_by AND title = ttl AND notifications.link = '/routine/?routine=' || r.id
            AND created_at > now() - interval '3 hours'
        ) THEN
          PERFORM notify_push(r.led_by, ttl,
            '"' || r.title || '" ' || to_char(at_ts AT TIME ZONE 'Asia/Seoul', 'HH24:MI') || ' — 줌 링크를 확인해 주세요.',
            '/routine/?routine=' || r.id);
        END IF;
      END IF;
    END LOOP;
  END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ════════ 2026-12-24: 후기도 만족도와 같은 기간(루틴 마지막 날 ~ +6일)에만 새로 쓸 수 있게
-- · 이미 쓴 후기 수정은 그대로 가능(INSERT만 막음). 관리자는 예외. 루틴 참여자가 아니면(기간 계산 불가) 기존대로 둠
CREATE OR REPLACE FUNCTION guard_review_window() RETURNS TRIGGER AS $$
DECLARE e date; today date := (now() AT TIME ZONE 'Asia/Seoul')::date;
BEGIN
  IF NEW.type <> 'review' OR NEW.routine_id IS NULL OR is_admin() THEN RETURN NEW; END IF;
  e := survey_end_date(NEW.routine_id, NEW.author_id);
  IF e IS NOT NULL AND today > e + 6 THEN
    RAISE EXCEPTION '후기는 루틴 마지막 날부터 7일 동안 쓸 수 있어요';
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_guard_review_window ON posts;
CREATE TRIGGER trg_guard_review_window BEFORE INSERT ON posts
  FOR EACH ROW EXECUTE FUNCTION guard_review_window();

-- ════════ 2026-12-24b: 커뮤니티 「고민」(worry, 익명 선택) · 끗짱 후기(담당 루틴, 포인트 없음)
ALTER TABLE posts ADD COLUMN IF NOT EXISTS is_anonymous boolean NOT NULL DEFAULT false;
ALTER TABLE posts DROP CONSTRAINT IF EXISTS posts_type_check;
ALTER TABLE posts ADD CONSTRAINT posts_type_check CHECK (type IN ('notice', 'review', 'kpost', 'worry'));

-- 고민은 청소년만(관리자 예외), 익명은 고민 글에서만
CREATE OR REPLACE FUNCTION guard_post_insert() RETURNS TRIGGER AS $$
DECLARE a_role text;
BEGIN
  IF NEW.type <> 'worry' THEN NEW.is_anonymous := false; END IF;
  IF auth.uid() IS NULL OR is_admin() THEN RETURN NEW; END IF;
  SELECT role INTO a_role FROM profiles WHERE id = auth.uid();
  IF NEW.type = 'notice' THEN
    IF a_role = 'kkutjjang' AND NEW.routine_id IS NOT NULL
       AND EXISTS (SELECT 1 FROM routines WHERE id = NEW.routine_id AND led_by = auth.uid()) THEN
      RETURN NEW;
    END IF;
    RAISE EXCEPTION '공지는 관리자 또는 담당 끗짱(담당 루틴)만 올릴 수 있어요';
  END IF;
  IF NEW.type = 'worry' AND coalesce(a_role, '') <> 'youth' THEN
    RAISE EXCEPTION '고민은 청소년 참가자만 올릴 수 있어요';
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 후기 7일: 담당 끗짱은 루틴 종료일 기준
CREATE OR REPLACE FUNCTION guard_review_window() RETURNS TRIGGER AS $$
DECLARE e date; today date := (now() AT TIME ZONE 'Asia/Seoul')::date;
BEGIN
  IF NEW.type <> 'review' OR NEW.routine_id IS NULL OR is_admin() THEN RETURN NEW; END IF;
  e := survey_end_date(NEW.routine_id, NEW.author_id);
  IF e IS NULL THEN
    SELECT end_date INTO e FROM routines WHERE id = NEW.routine_id AND led_by = NEW.author_id;
  END IF;
  IF e IS NOT NULL AND today > e + 6 THEN
    RAISE EXCEPTION '후기는 루틴 마지막 날부터 7일 동안 쓸 수 있어요';
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 후기 +20N: 담당 끗짱 후기는 포인트 없음
CREATE OR REPLACE FUNCTION award_review_nadaeum() RETURNS TRIGGER AS $$
DECLARE inserted_id bigint;
BEGIN
  IF NEW.type <> 'review' OR NEW.routine_id IS NULL THEN RETURN NEW; END IF;
  IF EXISTS (SELECT 1 FROM routines WHERE id = NEW.routine_id AND led_by = NEW.author_id) THEN RETURN NEW; END IF;
  INSERT INTO nadaeum_log(user_id, amount, reason, routine_id)
  VALUES (NEW.author_id, 20, '후기 작성', NEW.routine_id)
  ON CONFLICT (user_id, routine_id) WHERE reason = '후기 작성' DO NOTHING
  RETURNING id INTO inserted_id;
  IF inserted_id IS NOT NULL THEN
    PERFORM _mark_nadaeum_trusted();
    UPDATE profiles SET nadaeum = nadaeum + 20 WHERE id = NEW.author_id;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 관리자 새 글 알림에 「고민」 이름
CREATE OR REPLACE FUNCTION on_post_notify_admins() RETURNS TRIGGER AS $$
DECLARE who text; label text; r_title text;
BEGIN
  SELECT name INTO who FROM profiles WHERE id = NEW.author_id;
  label := CASE NEW.type WHEN 'notice' THEN '공지' WHEN 'kpost' THEN '소식' WHEN 'worry' THEN '고민' ELSE '후기' END;
  SELECT title INTO r_title FROM routines WHERE id = NEW.routine_id;
  PERFORM notify_admins(
    '📝 새 ' || label || ' 글',
    coalesce(who, '누군가') || CASE WHEN NEW.is_anonymous THEN '(익명)' ELSE '' END || ': ' || left(coalesce(NEW.title, r_title, NEW.content, ''), 40),
    '/youthit-routine/?post=' || NEW.id,
    ARRAY[NEW.author_id]
  );
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ════════ 2026-12-24c: 청소년 닉네임은 나다움 100N으로만 변경(관리자·끗짱·첫 가입 정보 입력은 그대로)
CREATE OR REPLACE FUNCTION change_nickname(p_name text) RETURNS int AS $$
DECLARE uid uuid := auth.uid(); nm text := btrim(coalesce(p_name, '')); bal int; cur text; rl text;
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION '로그인이 필요해요'; END IF;
  IF length(nm) < 1 OR length(nm) > 10 THEN RAISE EXCEPTION '닉네임은 1~10자로 적어 주세요'; END IF;
  SELECT nadaeum, name, role INTO bal, cur, rl FROM profiles WHERE id = uid FOR UPDATE;
  IF nm = cur THEN RETURN bal; END IF;
  IF rl IS DISTINCT FROM 'youth' THEN
    UPDATE profiles SET name = nm WHERE id = uid;
    RETURN bal;
  END IF;
  IF coalesce(bal, 0) < 100 THEN RAISE EXCEPTION '나다움이 부족해요 (닉네임 변경 100N)'; END IF;
  PERFORM _mark_nadaeum_trusted();
  PERFORM set_config('app.nick_paid', 'true', true);
  UPDATE profiles SET name = nm, nadaeum = nadaeum - 100 WHERE id = uid;
  PERFORM set_config('app.nick_paid', 'false', true);
  INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (uid, -100, '닉네임 변경');
  RETURN bal - 100;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
REVOKE EXECUTE ON FUNCTION change_nickname(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION change_nickname(text) TO authenticated;

-- 청소년이 profiles.name을 직접 바꾸는 것은 막음(첫 가입 정보 입력 단계는 허용)
CREATE OR REPLACE FUNCTION guard_nickname_change() RETURNS TRIGGER AS $$
BEGIN
  IF NEW.name IS NOT DISTINCT FROM OLD.name THEN RETURN NEW; END IF;
  IF auth.uid() IS NULL OR is_admin() THEN RETURN NEW; END IF;
  IF OLD.role IS DISTINCT FROM 'youth' THEN RETURN NEW; END IF;
  IF OLD.name IS NULL OR OLD.real_name IS NULL THEN RETURN NEW; END IF;
  IF current_setting('app.nick_paid', true) = 'true' THEN RETURN NEW; END IF;
  RAISE EXCEPTION '닉네임은 나다움 100N으로 바꿀 수 있어요';
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_guard_nickname_change ON profiles;
CREATE TRIGGER trg_guard_nickname_change BEFORE UPDATE ON profiles
  FOR EACH ROW EXECUTE FUNCTION guard_nickname_change();

-- ════════ 2026-12-24d: 마음 체크(사전·사후 임팩트 측정) + 만족도 조사 3문항으로 축소
-- · 10문항(1~5점) 순서: 생활 규칙성(1,2) · 자기개념 명료성(3,4) · 사회적 연결감(5,6) · 자기효능감(7,8) · 정서적 안정(9,10)
-- · 사전(pre): 사람당 한 번, 청소년이 직접 INSERT → +5N
-- · 사후(post): 만족도 조사(routine_surveys.impact)를 낼 때 트리거가 같이 저장(루틴마다 한 번)
-- · 정서적 안정 두 문항(9,10)이 모두 1점이면 운영진에게 알림
-- · 만족도 조사는 만족도·재참여·끗짱에게 한마디만 받음 → interest·feeling NULL 허용(지난 응답은 그대로)
CREATE TABLE IF NOT EXISTS impact_checks (
  id          bigint PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  user_id     uuid   NOT NULL REFERENCES auth.users ON DELETE CASCADE,
  routine_id  bigint REFERENCES routines(id) ON DELETE CASCADE,
  kind        text   NOT NULL CHECK (kind IN ('pre', 'post')),
  answers     smallint[] NOT NULL CHECK (array_length(answers, 1) = 10 AND 1 <= ALL(answers) AND 5 >= ALL(answers)),
  created_at  timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX IF NOT EXISTS impact_checks_pre_once ON impact_checks (user_id) WHERE kind = 'pre';
CREATE UNIQUE INDEX IF NOT EXISTS impact_checks_post_once ON impact_checks (user_id, routine_id) WHERE kind = 'post';
ALTER TABLE impact_checks ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS ic_select ON impact_checks;
CREATE POLICY ic_select ON impact_checks FOR SELECT USING (auth.uid() = user_id OR is_admin());
DROP POLICY IF EXISTS ic_insert ON impact_checks;
CREATE POLICY ic_insert ON impact_checks FOR INSERT WITH CHECK (auth.uid() = user_id AND kind = 'pre');
DROP POLICY IF EXISTS ic_admin_delete ON impact_checks;
CREATE POLICY ic_admin_delete ON impact_checks FOR DELETE USING (is_admin());

CREATE UNIQUE INDEX IF NOT EXISTS nadaeum_log_impact_pre_once
  ON nadaeum_log (user_id) WHERE reason = '시작 전 마음 체크';

CREATE OR REPLACE FUNCTION guard_impact_check() RETURNS TRIGGER AS $$
BEGIN
  NEW.created_at := now();
  IF NEW.kind = 'pre' THEN
    NEW.routine_id := NULL;
    IF NOT is_admin() AND NOT EXISTS (SELECT 1 FROM profiles WHERE id = NEW.user_id AND role = 'youth') THEN
      RAISE EXCEPTION '마음 체크는 청소년만 할 수 있어요';
    END IF;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_guard_impact_check ON impact_checks;
CREATE TRIGGER trg_guard_impact_check BEFORE INSERT ON impact_checks
  FOR EACH ROW EXECUTE FUNCTION guard_impact_check();

CREATE OR REPLACE FUNCTION on_impact_check() RETURNS TRIGGER AS $$
DECLARE inserted_id bigint; nm text;
BEGIN
  IF NEW.kind = 'pre' THEN
    INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (NEW.user_id, 5, '시작 전 마음 체크')
    ON CONFLICT DO NOTHING RETURNING id INTO inserted_id;
    IF inserted_id IS NOT NULL THEN
      PERFORM _mark_nadaeum_trusted();
      UPDATE profiles SET nadaeum = nadaeum + 5 WHERE id = NEW.user_id;
    END IF;
  END IF;
  IF NEW.answers[9] = 1 AND NEW.answers[10] = 1 THEN
    BEGIN
      SELECT name INTO nm FROM profiles WHERE id = NEW.user_id;
      PERFORM notify_admins('⚠️ 마음 체크 확인 필요',
        coalesce(nm, '누군가') || '님의 정서적 안정 점수가 가장 낮게 나왔어요(' || CASE WHEN NEW.kind = 'pre' THEN '시작 전' ELSE '루틴 후' END || ')',
        '/routine/', ARRAY[NEW.user_id], '/routine/admin.html?tab=survey');
    EXCEPTION WHEN OTHERS THEN RAISE WARNING 'impact 알림 실패(무시): %', SQLERRM;
    END;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_on_impact_check ON impact_checks;
CREATE TRIGGER trg_on_impact_check AFTER INSERT ON impact_checks
  FOR EACH ROW EXECUTE FUNCTION on_impact_check();

ALTER TABLE routine_surveys ALTER COLUMN interest DROP NOT NULL;
ALTER TABLE routine_surveys ALTER COLUMN feeling DROP NOT NULL;
ALTER TABLE routine_surveys ADD COLUMN IF NOT EXISTS impact smallint[];

CREATE OR REPLACE FUNCTION on_routine_survey() RETURNS TRIGGER AS $$
DECLARE inserted_id bigint;
BEGIN
  -- 끗짱에게 한마디 → 편지(기존 편지 알림 trg_letter_push가 끗짱에게 알림)
  INSERT INTO letters(from_user_id, routine_id, content) VALUES (NEW.user_id, NEW.routine_id, btrim(NEW.letter));
  -- 사후 마음 체크(2026-12-24d)
  IF NEW.impact IS NOT NULL THEN
    INSERT INTO impact_checks(user_id, routine_id, kind, answers) VALUES (NEW.user_id, NEW.routine_id, 'post', NEW.impact)
    ON CONFLICT DO NOTHING;
  END IF;
  -- +10N (루틴 하나에 한 번)
  INSERT INTO nadaeum_log(user_id, amount, reason, routine_id)
  VALUES (NEW.user_id, 10, '만족도 조사', NEW.routine_id)
  ON CONFLICT DO NOTHING
  RETURNING id INTO inserted_id;
  IF inserted_id IS NOT NULL THEN
    PERFORM _mark_nadaeum_trusted();
    UPDATE profiles SET nadaeum = nadaeum + 10 WHERE id = NEW.user_id;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 2026-12-24d(계속): 시작 전 마음 체크를 해야 루틴 신청 가능 — 청소년 본인이 신청(pending)할 때만 검사
-- (관리자·끗짱이 대신 넣거나 승인·거절으로 상태를 바꾸는 건 막지 않음)
CREATE OR REPLACE FUNCTION guard_apply_needs_impact() RETURNS TRIGGER AS $$
BEGIN
  IF NEW.status = 'pending' AND NEW.user_id = auth.uid() AND NOT is_admin()
     AND (TG_OP = 'INSERT' OR OLD.status IS DISTINCT FROM 'pending')
     AND EXISTS (SELECT 1 FROM profiles WHERE id = NEW.user_id AND role = 'youth')
     AND NOT EXISTS (SELECT 1 FROM impact_checks WHERE user_id = NEW.user_id AND kind = 'pre') THEN
    RAISE EXCEPTION '루틴을 신청하려면 먼저 시작 전 마음 체크를 해 주세요';
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
DROP TRIGGER IF EXISTS trg_guard_apply_needs_impact ON routine_participants;
CREATE TRIGGER trg_guard_apply_needs_impact BEFORE INSERT OR UPDATE OF status ON routine_participants
  FOR EACH ROW EXECUTE FUNCTION guard_apply_needs_impact();

-- ════════ 2026-12-24e: 마음 체크 사전 — 기존 참여자(베이크 포함)는 회고형으로
-- · is_retro: 「한끗루틴을 처음 시작하기 전의 나」를 떠올리며 답한 사전(회고적 사전 검사)
-- · prior_count: 이전 참여 횟수(베이크 포함, 본인 응답) '1' | '2-3' | '4+'
ALTER TABLE impact_checks ADD COLUMN IF NOT EXISTS is_retro boolean NOT NULL DEFAULT false;
ALTER TABLE impact_checks ADD COLUMN IF NOT EXISTS prior_count text CHECK (prior_count IN ('1', '2-3', '4+'));

-- ════════ 2026-12-24f: 시작 전 마음 체크 보상 +5N → +10N (on_impact_check 금액만 변경)
CREATE OR REPLACE FUNCTION on_impact_check() RETURNS TRIGGER AS $$
DECLARE inserted_id bigint; nm text;
BEGIN
  IF NEW.kind = 'pre' THEN
    INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (NEW.user_id, 10, '시작 전 마음 체크')
    ON CONFLICT DO NOTHING RETURNING id INTO inserted_id;
    IF inserted_id IS NOT NULL THEN
      PERFORM _mark_nadaeum_trusted();
      UPDATE profiles SET nadaeum = nadaeum + 10 WHERE id = NEW.user_id;
    END IF;
  END IF;
  IF NEW.answers[9] = 1 AND NEW.answers[10] = 1 THEN
    BEGIN
      SELECT name INTO nm FROM profiles WHERE id = NEW.user_id;
      PERFORM notify_admins('⚠️ 마음 체크 확인 필요',
        coalesce(nm, '누군가') || '님의 정서적 안정 점수가 가장 낮게 나왔어요(' || CASE WHEN NEW.kind = 'pre' THEN '시작 전' ELSE '루틴 후' END || ')',
        '/routine/', ARRAY[NEW.user_id], '/routine/admin.html?tab=survey');
    EXCEPTION WHEN OTHERS THEN RAISE WARNING 'impact 알림 실패(무시): %', SQLERRM;
    END;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
-- ════════ 2026-12-24g: 루틴 포인트 「적립 예정」 → 만족도 조사를 내면 한 번에 지급
-- · 대상: 청소년이 2027-01-01 이후 시작한 기간제 루틴(자유 루틴 X, 포인트 꺼진 루틴 X)에서 받는 포인트
--   = 인증, 그 루틴 인증글 댓글, OT·공유회 참석, 댓글왕
-- · 만족도 조사를 내면: 적립 예정 전부 + 만족도 +10N 지급
-- · 설문 기간(마지막 날부터 7일)이 지나도록 안 내면 적립 예정은 전부 소멸. 마지막 날 20시에 알림
-- · 끗짱·관리자·참관·자유 루틴·예전 루틴은 지금처럼 바로 지급
CREATE TABLE IF NOT EXISTS nadaeum_pending (
  id          bigint PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  user_id     uuid   NOT NULL REFERENCES auth.users ON DELETE CASCADE,
  routine_id  bigint NOT NULL REFERENCES routines(id) ON DELETE CASCADE,
  amount      int    NOT NULL,
  reason      text   NOT NULL,
  status      text   NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'released', 'expired')),
  created_at  timestamptz NOT NULL DEFAULT now(),
  settled_at  timestamptz
);
CREATE INDEX IF NOT EXISTS nadaeum_pending_user_routine ON nadaeum_pending (user_id, routine_id);
ALTER TABLE nadaeum_pending ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS np_select ON nadaeum_pending;
CREATE POLICY np_select ON nadaeum_pending FOR SELECT USING (auth.uid() = user_id OR is_admin());

-- 루틴 포인트 주기: 적립 예정으로 둘지, 바로 줄지 여기서 정함
CREATE OR REPLACE FUNCTION _routine_points(p_user uuid, p_routine bigint, p_amount int, p_reason text) RETURNS text AS $$
DECLARE r record; e date; today date := (now() AT TIME ZONE 'Asia/Seoul')::date;
BEGIN
  IF coalesce(p_amount, 0) = 0 THEN RETURN 'none'; END IF;
  SELECT start_date, is_free INTO r FROM routines WHERE id = p_routine;
  IF r.start_date IS NOT NULL AND r.start_date >= DATE '2027-01-01' AND NOT coalesce(r.is_free, false)
     AND EXISTS (SELECT 1 FROM profiles WHERE id = p_user AND role = 'youth')
     AND EXISTS (SELECT 1 FROM routine_participants WHERE routine_id = p_routine AND user_id = p_user AND status = 'approved')
     AND NOT EXISTS (SELECT 1 FROM routine_surveys WHERE routine_id = p_routine AND user_id = p_user) THEN
    e := survey_end_date(p_routine, p_user);
    IF e IS NOT NULL AND today > e + 6 THEN
      INSERT INTO nadaeum_pending(user_id, routine_id, amount, reason, status, settled_at) VALUES (p_user, p_routine, p_amount, p_reason, 'expired', now());
      RETURN 'expired';
    END IF;
    INSERT INTO nadaeum_pending(user_id, routine_id, amount, reason) VALUES (p_user, p_routine, p_amount, p_reason);
    RETURN 'pending';
  END IF;
  PERFORM _mark_nadaeum_trusted();
  UPDATE profiles SET nadaeum = nadaeum + p_amount WHERE id = p_user;
  INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (p_user, p_amount, p_reason);
  RETURN 'paid';
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
REVOKE EXECUTE ON FUNCTION _routine_points(uuid, bigint, int, text) FROM PUBLIC, anon, authenticated;

-- ① 인증
CREATE OR REPLACE FUNCTION on_cert_nadaeum_payout()
RETURNS TRIGGER AS $$
DECLARE
  cnt int; r_start date; r_end date; r_title text; r_is_free boolean; r_enabled boolean;
  r_ratio int; r_point int; day_count int; cert_goal int; paid boolean;
BEGIN
  SELECT count(*) INTO cnt FROM certifications WHERE routine_id = NEW.routine_id AND user_id = NEW.user_id;
  SELECT start_date, end_date, title, is_free, completion_ratio_pct, cert_point_amount, nadaeum_enabled
    INTO r_start, r_end, r_title, r_is_free, r_ratio, r_point, r_enabled FROM routines WHERE id = NEW.routine_id;
  IF r_is_free OR NOT coalesce(r_enabled, true) THEN RETURN NEW; END IF;
  -- 새 기준(2027-01-01 이후 시작): 인증할 때마다, 하루 1번만 → 청소년은 적립 예정
  IF r_start IS NOT NULL AND r_start >= DATE '2027-01-01' THEN
    IF EXISTS (SELECT 1 FROM certifications c
                WHERE c.routine_id = NEW.routine_id AND c.user_id = NEW.user_id AND c.id <> NEW.id
                  AND (c.created_at AT TIME ZONE 'Asia/Seoul')::date = (NEW.created_at AT TIME ZONE 'Asia/Seoul')::date) THEN
      RETURN NEW;
    END IF;
    PERFORM _routine_points(NEW.user_id, NEW.routine_id, coalesce(r_point, 10), '루틴 인증 · ' || coalesce(r_title, ''));
    RETURN NEW;
  END IF;
  -- 예전 기준(그대로): 완주 기준 달성 시 일괄 지급, 이후 인증마다
  day_count := GREATEST(1, COALESCE((r_end - r_start), 20) + 1);
  cert_goal := GREATEST(1, FLOOR(day_count * r_ratio / 100.0)::int);
  SELECT nadaeum_paid INTO paid FROM routine_participants WHERE routine_id = NEW.routine_id AND user_id = NEW.user_id;
  IF paid THEN
    PERFORM _mark_nadaeum_trusted();
    UPDATE profiles SET nadaeum = nadaeum + r_point WHERE id = NEW.user_id;
    INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (NEW.user_id, r_point, '루틴 인증 (완주 후 추가 인증)');
  ELSIF cnt >= cert_goal THEN
    PERFORM _mark_nadaeum_trusted();
    UPDATE profiles SET nadaeum = nadaeum + (cnt * r_point) WHERE id = NEW.user_id;
    INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (NEW.user_id, cnt * r_point, '루틴 완주 기준 달성 (인증 ' || cnt || '회 적립분 일괄 지급)');
    UPDATE routine_participants SET nadaeum_paid = true WHERE routine_id = NEW.routine_id AND user_id = NEW.user_id;
    PERFORM notify_push(NEW.user_id, '🎉 완주 기준 달성!',
      '"' || coalesce(r_title, '루틴') || '"에서 나다움 ' || (cnt * r_point) || 'N이 지급됐어요. 상점에서 리워드로 교환해보세요!');
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ② 댓글(+1N, 하루 5개 — 바로 받은 것 + 적립 예정 합쳐서 셈)
CREATE OR REPLACE FUNCTION award_comment_nadaeum() RETURNS TRIGGER AS $$
DECLARE today_count int; r_enabled boolean; rid bigint;
BEGIN
  IF EXISTS (SELECT 1 FROM profiles WHERE id = NEW.user_id AND role = 'observer') THEN RETURN NEW; END IF;
  IF TG_TABLE_NAME = 'cert_comments' THEN
    SELECT r.nadaeum_enabled, r.id INTO r_enabled, rid
      FROM certifications c JOIN routines r ON r.id = c.routine_id WHERE c.id = NEW.cert_id;
    IF NOT coalesce(r_enabled, true) THEN RETURN NEW; END IF;
  END IF;
  SELECT (SELECT count(*) FROM nadaeum_log WHERE user_id = NEW.user_id AND reason = '댓글 작성' AND created_at >= date_trunc('day', now()))
       + (SELECT count(*) FROM nadaeum_pending WHERE user_id = NEW.user_id AND reason = '댓글 작성' AND created_at >= date_trunc('day', now()))
    INTO today_count;
  IF today_count < 5 THEN
    IF rid IS NOT NULL THEN
      PERFORM _routine_points(NEW.user_id, rid, 1, '댓글 작성');
    ELSE
      PERFORM _mark_nadaeum_trusted();
      UPDATE profiles SET nadaeum = nadaeum + 1 WHERE id = NEW.user_id;
      INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (NEW.user_id, 1, '댓글 작성');
    END IF;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ③ OT·공유회 참석(+50N). 취소하면 적립 예정이었으면 그걸 지우고, 이미 받았으면 차감
CREATE OR REPLACE FUNCTION on_meeting_attendance_points() RETURNS trigger AS $$
DECLARE r record; lbl text; pid bigint;
BEGIN
  IF TG_OP = 'INSERT' THEN
    SELECT title, start_date, is_free, nadaeum_enabled INTO r FROM routines WHERE id = NEW.routine_id;
    IF r.start_date IS NOT NULL AND r.start_date >= DATE '2027-01-01'
       AND NOT coalesce(r.is_free, false) AND coalesce(r.nadaeum_enabled, true) THEN
      NEW.points := 50;
      lbl := CASE NEW.meeting WHEN 'kickoff' THEN 'OT 참석' ELSE '공유회 참석' END;
      PERFORM _routine_points(NEW.user_id, NEW.routine_id, 50, lbl || ' · ' || coalesce(r.title, ''));
    ELSE
      NEW.points := 0;
    END IF;
    RETURN NEW;
  ELSE
    IF coalesce(OLD.points, 0) > 0 THEN
      SELECT title INTO r FROM routines WHERE id = OLD.routine_id;
      lbl := CASE OLD.meeting WHEN 'kickoff' THEN 'OT 참석' ELSE '공유회 참석' END;
      SELECT id INTO pid FROM nadaeum_pending
       WHERE user_id = OLD.user_id AND routine_id = OLD.routine_id AND reason = lbl || ' · ' || coalesce(r.title, '') AND status = 'pending'
       ORDER BY id DESC LIMIT 1;
      IF pid IS NOT NULL THEN
        DELETE FROM nadaeum_pending WHERE id = pid;
      ELSE
        PERFORM _mark_nadaeum_trusted();
        UPDATE profiles SET nadaeum = greatest(0, nadaeum - OLD.points) WHERE id = OLD.user_id;
        INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (OLD.user_id, -OLD.points, lbl || ' 취소 · ' || coalesce(r.title, ''));
      END IF;
    END IF;
    RETURN OLD;
  END IF;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- ④ 댓글왕(루틴 끝난 다음 날)
CREATE OR REPLACE FUNCTION award_comment_kings()
RETURNS void AS $$
DECLARE
  r record; k record; top int; st text;
  today date := (now() AT TIME ZONE 'Asia/Seoul')::date;
BEGIN
  FOR r IN
    SELECT id, title, led_by, comment_king_points AS pts FROM routines
    WHERE comment_king_enabled AND comment_king_awarded_at IS NULL
      AND coalesce(is_free, false) = false
      AND status IS DISTINCT FROM 'cancelled'
      AND end_date IS NOT NULL AND end_date < today
    FOR UPDATE SKIP LOCKED
  LOOP
    CREATE TEMP TABLE IF NOT EXISTS _ck(user_id uuid, n int) ON COMMIT DROP;
    TRUNCATE _ck;
    INSERT INTO _ck
      SELECT cc.user_id, count(*)::int FROM cert_comments cc
        JOIN certifications c ON c.id = cc.cert_id
       WHERE c.routine_id = r.id
         AND EXISTS (SELECT 1 FROM routine_participants rp WHERE rp.routine_id = r.id AND rp.user_id = cc.user_id AND rp.status = 'approved')
         AND cc.user_id IS DISTINCT FROM r.led_by
         AND cc.user_id NOT IN (SELECT admin_user_ids())
       GROUP BY cc.user_id;
    SELECT max(n) INTO top FROM _ck;
    IF coalesce(top, 0) > 0 AND r.pts > 0 THEN
      FOR k IN SELECT user_id FROM _ck WHERE n = top LOOP
        INSERT INTO comment_kings(routine_id, user_id, comment_count, points)
          VALUES (r.id, k.user_id, top, r.pts) ON CONFLICT (routine_id, user_id) DO NOTHING;
        IF NOT FOUND THEN CONTINUE; END IF;
        st := _routine_points(k.user_id, r.id, r.pts, '댓글왕 · ' || r.title);
        BEGIN
          PERFORM notify_push(k.user_id, '👑 댓글왕이 됐어요!',
            '"' || r.title || '" 루틴에서 댓글 ' || top || '개로 댓글왕! 나다움 ' || r.pts || 'N' ||
            CASE WHEN st = 'pending' THEN '이 적립 예정에 쌓였어요. 만족도 조사를 내면 한 번에 받아요.' ELSE '을 드렸어요.' END,
            '/routine/?routine=' || r.id);
        EXCEPTION WHEN OTHERS THEN
          RAISE WARNING '댓글왕 알림 실패(무시): %', SQLERRM;
        END;
      END LOOP;
    END IF;
    UPDATE routines SET comment_king_awarded_at = now() WHERE id = r.id;
  END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
REVOKE EXECUTE ON FUNCTION award_comment_kings() FROM PUBLIC, anon, authenticated;

-- ⑤ 만족도 조사 → 적립 예정 전부 + 10N 지급
CREATE OR REPLACE FUNCTION on_routine_survey() RETURNS TRIGGER AS $$
DECLARE inserted_id bigint; tot int; ttl text;
BEGIN
  INSERT INTO letters(from_user_id, routine_id, content) VALUES (NEW.user_id, NEW.routine_id, btrim(NEW.letter));
  IF NEW.impact IS NOT NULL THEN
    INSERT INTO impact_checks(user_id, routine_id, kind, answers) VALUES (NEW.user_id, NEW.routine_id, 'post', NEW.impact)
    ON CONFLICT DO NOTHING;
  END IF;
  -- 적립 예정 지급
  SELECT coalesce(sum(amount), 0) INTO tot FROM nadaeum_pending
   WHERE user_id = NEW.user_id AND routine_id = NEW.routine_id AND status = 'pending';
  IF tot > 0 THEN
    SELECT title INTO ttl FROM routines WHERE id = NEW.routine_id;
    UPDATE nadaeum_pending SET status = 'released', settled_at = now()
     WHERE user_id = NEW.user_id AND routine_id = NEW.routine_id AND status = 'pending';
    PERFORM _mark_nadaeum_trusted();
    UPDATE profiles SET nadaeum = nadaeum + tot WHERE id = NEW.user_id;
    INSERT INTO nadaeum_log(user_id, amount, reason, routine_id) VALUES (NEW.user_id, tot, '루틴 적립 지급 · ' || coalesce(ttl, ''), NEW.routine_id);
  END IF;
  -- +10N (루틴 하나에 한 번)
  INSERT INTO nadaeum_log(user_id, amount, reason, routine_id)
  VALUES (NEW.user_id, 10, '만족도 조사', NEW.routine_id)
  ON CONFLICT DO NOTHING
  RETURNING id INTO inserted_id;
  IF inserted_id IS NOT NULL THEN
    PERFORM _mark_nadaeum_trusted();
    UPDATE profiles SET nadaeum = nadaeum + 10 WHERE id = NEW.user_id;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ⑥ 매일 20시(한국): 오늘이 설문 마지막 날이면 알림, 기간이 지난 적립 예정은 소멸
CREATE OR REPLACE FUNCTION settle_routine_pending() RETURNS void AS $$
DECLARE m record; today date := (now() AT TIME ZONE 'Asia/Seoul')::date;
BEGIN
  FOR m IN
    SELECT p.user_id, p.routine_id, sum(p.amount)::int AS tot, survey_end_date(p.routine_id, p.user_id) AS e
      FROM nadaeum_pending p WHERE p.status = 'pending'
     GROUP BY p.user_id, p.routine_id
  LOOP
    IF m.e IS NULL THEN CONTINUE; END IF;
    IF today > m.e + 6 THEN
      UPDATE nadaeum_pending SET status = 'expired', settled_at = now()
       WHERE user_id = m.user_id AND routine_id = m.routine_id AND status = 'pending';
    ELSIF today = m.e + 6 THEN
      BEGIN
        PERFORM notify_push(m.user_id, '⏰ 오늘이 마지막이에요!',
          '만족도 조사를 오늘 안에 내면 적립 예정 ' || m.tot || 'N + 10N을 받아요. 내일이면 사라져요.',
          '/routine/?survey=' || m.routine_id);
      EXCEPTION WHEN OTHERS THEN RAISE WARNING '적립 예정 알림 실패(무시): %', SQLERRM;
      END;
    END IF;
  END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
REVOKE EXECUTE ON FUNCTION settle_routine_pending() FROM PUBLIC, anon, authenticated;
SELECT cron.unschedule('hankkut-pending-settle') WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'hankkut-pending-settle');
SELECT cron.schedule('hankkut-pending-settle', '5 11 * * *', 'SELECT settle_routine_pending()');

-- ════════ 2026-12-24h: 모집 기간에 시간(정시 단위) ════════
-- · recruit_start_hour(0~23, 기본 0) = 그 날짜 몇 시에 열지, recruit_end_hour(1~24, 기본 24) = 마감 날짜 몇 시까지 받을지(24 = 그날 끝까지)
-- · 신청 검사·오픈 알림 신청(관심)·오픈 알림을 한국 시간 기준 「날짜 + 시간」으로. 이미 있는 루틴은 0시~그날 끝 그대로
-- · 오픈 알림은 매시 정각에 확인: 「🔔 알림 신청자」는 열리는 시각에, 「🌱 전체 청소년」은 열리는 시각(9시 전이면 9시)에
ALTER TABLE routines ADD COLUMN IF NOT EXISTS recruit_start_hour smallint NOT NULL DEFAULT 0 CHECK (recruit_start_hour BETWEEN 0 AND 23);
ALTER TABLE routines ADD COLUMN IF NOT EXISTS recruit_end_hour   smallint NOT NULL DEFAULT 24 CHECK (recruit_end_hour BETWEEN 1 AND 24);

CREATE OR REPLACE FUNCTION recruit_open_at(d date, h smallint) RETURNS timestamptz AS $$
  SELECT CASE WHEN d IS NULL THEN NULL ELSE ((d + make_interval(hours => coalesce(h, 0)))::timestamp AT TIME ZONE 'Asia/Seoul') END;
$$ LANGUAGE sql IMMUTABLE;
CREATE OR REPLACE FUNCTION recruit_close_at(d date, h smallint) RETURNS timestamptz AS $$
  SELECT CASE WHEN d IS NULL THEN NULL ELSE ((d + make_interval(hours => coalesce(h, 24)))::timestamp AT TIME ZONE 'Asia/Seoul') END;
$$ LANGUAGE sql IMMUTABLE;

CREATE OR REPLACE FUNCTION guard_participant_apply() RETURNS TRIGGER AS $$
DECLARE
  u_role text; u_verify text; u_required boolean; u_school text; r_elig text; r_start date; r_end date;
  r_is_free boolean; r_status text; r_sh smallint; r_eh smallint;
BEGIN
  SELECT role, verify_status, verify_required, school_status INTO u_role, u_verify, u_required, u_school FROM profiles WHERE id = NEW.user_id;
  IF u_role IN ('kkutjjang', 'observer') AND NOT is_admin() THEN
    RAISE EXCEPTION '끗짱·참관 계정은 루틴에 참여 신청할 수 없어요';
  END IF;
  IF u_role = 'youth' AND COALESCE(u_required, false) AND COALESCE(u_verify, 'none') <> 'approved' AND NOT is_admin() THEN
    RAISE EXCEPTION '청소년 인증서류가 승인된 뒤에 신청할 수 있어요';
  END IF;
  SELECT eligibility, recruit_start_date, recruit_end_date, is_free, status, recruit_start_hour, recruit_end_hour
    INTO r_elig, r_start, r_end, r_is_free, r_status, r_sh, r_eh FROM routines WHERE id = NEW.routine_id;
  IF r_elig = 'out_of_school' AND COALESCE(u_verify,'none') <> 'approved' THEN
    RAISE EXCEPTION '학교밖청소년 확인서 승인 후 신청할 수 있어요';
  END IF;
  IF r_elig = 'out_of_school' AND COALESCE(u_school,'') NOT IN ('out_of_school','alternative') AND NOT is_admin() THEN
    RAISE EXCEPTION '학교밖청소년 전용 루틴이에요. 재학 중인 청소년은 신청할 수 없어요';
  END IF;
  IF r_is_free THEN
    IF r_status IN ('done','cancelled') THEN
      RAISE EXCEPTION '이 루틴은 더 이상 신청할 수 없어요';
    END IF;
    IF NEW.duration_days IS NULL OR NEW.duration_days NOT IN (5,15,30,66,100) THEN
      RAISE EXCEPTION '참여 기간을 선택해주세요';
    END IF;
  ELSE
    IF r_start IS NOT NULL AND now() < recruit_open_at(r_start, r_sh) THEN
      RAISE EXCEPTION '아직 모집 시작 전이에요';
    END IF;
    IF r_end IS NOT NULL AND now() >= recruit_close_at(r_end, r_eh) THEN
      RAISE EXCEPTION '모집이 마감됐어요';
    END IF;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP POLICY IF EXISTS "ri_insert" ON routine_interests;
CREATE POLICY "ri_insert" ON routine_interests FOR INSERT WITH CHECK (
  user_id = auth.uid()
  AND EXISTS (SELECT 1 FROM routines r WHERE r.id = routine_interests.routine_id
              AND r.status = 'recruit' AND recruit_open_at(r.recruit_start_date, r.recruit_start_hour) > now())
);

CREATE OR REPLACE FUNCTION send_interest_open_notices()
RETURNS void AS $$
DECLARE
  r record; uid uuid;
  ttl text := '🔔 기다리던 루틴 모집이 열렸어요!';
  body text; url text;
BEGIN
  FOR r IN
    SELECT id, title FROM routines
    WHERE coalesce(archived, false) = false AND coalesce(is_free, false) = false AND status = 'recruit'
      AND recruit_open_at(recruit_start_date, recruit_start_hour) <= now()
      AND recruit_open_at(recruit_start_date, recruit_start_hour) > now() - interval '1 hour'
  LOOP
    body := '"' || r.title || '" 지금 신청할 수 있어요. 자리가 차기 전에 서둘러요!';
    url := '/routine/?routine=' || r.id;
    FOR uid IN
      SELECT i.user_id FROM routine_interests i
      WHERE i.routine_id = r.id
        AND NOT EXISTS (SELECT 1 FROM routine_participants rp WHERE rp.routine_id = r.id AND rp.user_id = i.user_id)
        AND NOT EXISTS (SELECT 1 FROM notifications n WHERE n.user_id = i.user_id AND n.title = ttl AND n.link = url)
    LOOP
      BEGIN
        IF EXISTS (SELECT 1 FROM push_subscriptions WHERE user_id = uid) THEN
          PERFORM notify_push(uid, ttl, body, url);
        ELSE
          INSERT INTO notifications(user_id, title, body, link) VALUES (uid, ttl, body, url);
        END IF;
      EXCEPTION WHEN OTHERS THEN
        RAISE WARNING '오픈 알림(신청자) 실패(무시): %', SQLERRM;
      END;
    END LOOP;
  END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
REVOKE EXECUTE ON FUNCTION send_interest_open_notices() FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION send_recruit_open_notices()
RETURNS void AS $$
DECLARE
  r record; uid uuid;
  ttl text := '🌱 새 루틴 모집 시작!';
  body text; url text;
BEGIN
  FOR r IN
    SELECT id, title, eligibility FROM (
      SELECT id, title, eligibility, archived, is_free, status,
             CASE WHEN recruit_start_hour < 9 THEN recruit_open_at(recruit_start_date, 9::smallint)
                  ELSE recruit_open_at(recruit_start_date, recruit_start_hour) END AS send_at
        FROM routines) x
    WHERE coalesce(archived, false) = false AND coalesce(is_free, false) = false AND status = 'recruit'
      AND send_at <= now() AND send_at > now() - interval '1 hour'
  LOOP
    body := '"' || r.title || '" 루틴 모집이 열렸어요. 자리가 차기 전에 신청해 보세요!';
    url := '/routine/?routine=' || r.id;
    FOR uid IN
      SELECT p.id FROM profiles p
      WHERE p.role = 'youth'
        AND (r.eligibility IS DISTINCT FROM 'out_of_school' OR p.school_status IN ('out_of_school', 'alternative'))
        AND NOT EXISTS (SELECT 1 FROM routine_participants rp WHERE rp.routine_id = r.id AND rp.user_id = p.id)
        AND NOT EXISTS (SELECT 1 FROM routine_interests ri WHERE ri.routine_id = r.id AND ri.user_id = p.id)
        AND NOT EXISTS (SELECT 1 FROM notifications n WHERE n.user_id = p.id AND n.title = ttl AND n.link = url)
    LOOP
      BEGIN
        IF EXISTS (SELECT 1 FROM push_subscriptions WHERE user_id = uid) THEN
          PERFORM notify_push(uid, ttl, body, url);
        ELSE
          INSERT INTO notifications(user_id, title, body, link) VALUES (uid, ttl, body, url);
        END IF;
      EXCEPTION WHEN OTHERS THEN
        RAISE WARNING '모집 오픈 알림 실패(무시): %', SQLERRM;
      END;
    END LOOP;
  END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
REVOKE EXECUTE ON FUNCTION send_recruit_open_notices() FROM PUBLIC, anon, authenticated;

SELECT cron.unschedule('hankkut-interest-open') WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'hankkut-interest-open');
SELECT cron.schedule('hankkut-interest-open', '0 * * * *', 'SELECT send_interest_open_notices()');
SELECT cron.unschedule('hankkut-recruit-open') WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'hankkut-recruit-open');
SELECT cron.schedule('hankkut-recruit-open', '0 * * * *', 'SELECT send_recruit_open_notices()');

CREATE OR REPLACE VIEW routines_public AS
  SELECT r.id, r.title, r.emoji, r.description, r.tag, r.partner_org, r.sponsor_org,
         r.cover_image_url, r.status, r.is_free,
         r.recruit_start_date, r.recruit_end_date, r.start_date, r.end_date,
         r.max_people, r.min_people, r.cert_point_amount, r.nadaeum_enabled,
         r.kickoff_at, r.closing_at, r.pinned, r.created_at,
         coalesce(pc.people, 0) AS people,
         r.sponsor_logo_url, r.sponsor_logo_color, lp.name AS leader_name,
         r.recruit_start_hour, r.recruit_end_hour
    FROM routines r
    LEFT JOIN routine_people_count pc ON pc.routine_id = r.id
    LEFT JOIN profiles lp ON lp.id = r.led_by
   WHERE r.show_on_youthit
     AND r.eligibility = 'out_of_school'
     AND NOT coalesce(r.archived, false);
GRANT SELECT ON routines_public TO anon, authenticated;
GRANT SELECT (recruit_start_hour, recruit_end_hour) ON routines TO anon;

-- ════════ 2026-12-27a: 만족도 조사 알림 문구 — 필수 + 적립 예정 나다움 안내
-- 적립 예정(nadaeum_pending)이 있으면 「설문을 내야 ○N을 받을 수 있어요」, 없으면(예전 루틴) 기존처럼 10N 안내.
CREATE OR REPLACE FUNCTION send_survey_notices() RETURNS void AS $$
DECLARE
  m record;
  today date := (now() AT TIME ZONE 'Asia/Seoul')::date;
  pend int;
  ttl text;
  body text;
BEGIN
  FOR m IN
    SELECT rp.routine_id, rp.user_id, r.title, survey_end_date(rp.routine_id, rp.user_id) AS e
      FROM routine_participants rp JOIN routines r ON r.id = rp.routine_id
      JOIN profiles p ON p.id = rp.user_id
     WHERE rp.status = 'approved' AND coalesce(r.archived, false) = false
       AND p.role = 'youth'
       AND rp.user_id IS DISTINCT FROM r.led_by
       AND NOT EXISTS (SELECT 1 FROM routine_surveys s WHERE s.routine_id = rp.routine_id AND s.user_id = rp.user_id)
  LOOP
    CONTINUE WHEN m.e IS NULL OR (today <> m.e AND today <> m.e + 3);
    CONTINUE WHEN EXISTS (
      SELECT 1 FROM notifications
       WHERE user_id = m.user_id AND link = '/routine/?survey=' || m.routine_id
         AND (created_at AT TIME ZONE 'Asia/Seoul')::date = today);
    SELECT coalesce(sum(amount), 0) INTO pend FROM nadaeum_pending
     WHERE user_id = m.user_id AND routine_id = m.routine_id AND status = 'pending';
    ttl := CASE WHEN today = m.e THEN '📋 만족도 조사(필수)를 해 주세요'
                ELSE '📋 만족도 조사(필수), 4일 남았어요' END;
    IF pend > 0 THEN
      body := '"' || coalesce(m.title, '루틴') || '" 만족도 조사를 내야 적립된 나다움 ' || pend
           || 'N + 10N을 받을 수 있어요. ' || to_char(m.e + 6, 'FMMM/FMDD') || '까지 안 내면 사라져요!';
    ELSE
      body := '"' || coalesce(m.title, '루틴') || '" 어땠는지 들려주세요. 설문을 내면 나다움 10N을 드려요! ('
           || to_char(m.e + 6, 'FMMM/FMDD') || '까지)';
    END IF;
    BEGIN
      PERFORM notify_push(m.user_id, ttl, body, '/routine/?survey=' || m.routine_id);
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING 'send_survey_notices 실패(무시): %', SQLERRM;
    END;
  END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
REVOKE EXECUTE ON FUNCTION send_survey_notices() FROM PUBLIC, anon, authenticated;

-- ════════ 2026-12-28a: 모집 응원 알림 — 지금 나다움 + 이번 루틴 최대 나다움으로 문화상품권 동기 부여
-- 모집 시작 다음 날, 모집 마감 2일 전 오전 11시(KST)에 아직 신청 안 한 청소년에게 앱 알림 1번.
-- 같은 날 모집 중인 루틴이 여러 개면 한 사람당 하루 1번만(가장 많이 받을 수 있는 루틴 기준).
-- 나다움은 지금 쓸 수 있는 것(profiles.nadaeum)만 셈. 상점에서 가장 싼 활성 상품 기준.
CREATE OR REPLACE FUNCTION send_recruit_nudge_notices() RETURNS void AS $$
DECLARE
  today date := (now() AT TIME ZONE 'Asia/Seoul')::date;
  rw record; u record;
  ttl text; body text; url text; need int;
BEGIN
  SELECT title, cost INTO rw FROM rewards WHERE active = true ORDER BY cost ASC LIMIT 1;
  IF rw IS NULL THEN RETURN; END IF;

  FOR u IN
    WITH rt AS (
      SELECT r.id, r.title, r.eligibility, r.recruit_end_date,
             ((r.end_date - r.start_date + 1) * (r.cert_point_amount + 5)
               + CASE WHEN r.kickoff_at IS NOT NULL THEN 50 ELSE 0 END
               + CASE WHEN r.closing_at IS NOT NULL THEN 50 ELSE 0 END + 20 + 10) AS max_n
        FROM routines r
       WHERE coalesce(r.archived, false) = false AND coalesce(r.is_free, false) = false
         AND r.status = 'recruit' AND r.nadaeum_enabled IS DISTINCT FROM false
         AND r.start_date >= DATE '2027-01-01' AND r.end_date >= r.start_date
         AND (today = r.recruit_start_date + 1 OR today = r.recruit_end_date - 2)
    ), pick AS (
      SELECT DISTINCT ON (p.id) p.id AS user_id, p.nadaeum AS cur,
             rt.id, rt.title, rt.recruit_end_date, rt.max_n,
             count(*) OVER (PARTITION BY p.id) AS n_rt
        FROM rt JOIN profiles p ON p.role = 'youth'
         AND (rt.eligibility IS DISTINCT FROM 'out_of_school' OR p.school_status IN ('out_of_school', 'alternative'))
       WHERE NOT EXISTS (SELECT 1 FROM routine_participants rp WHERE rp.routine_id = rt.id AND rp.user_id = p.id)
         -- 다른 모집 중 루틴에 이미 신청한 사람은 빼지 않음(루틴마다 따로 판단)
       ORDER BY p.id, rt.max_n DESC, rt.recruit_end_date ASC
    )
    SELECT * FROM pick
  LOOP
    -- 하루 1번
    CONTINUE WHEN EXISTS (SELECT 1 FROM notifications n WHERE n.user_id = u.user_id
                           AND n.title LIKE '🎁 %' AND n.link LIKE '/routine/%'
                           AND (n.created_at AT TIME ZONE 'Asia/Seoul')::date = today);
    url := CASE WHEN u.n_rt > 1 THEN '/routine/' ELSE '/routine/?routine=' || u.id END;
    need := rw.cost - coalesce(u.cur, 0);
    IF need <= 0 THEN
      ttl := '🎁 ' || u.cur || 'N 모았어요! 상점에서 ' || rw.title || '으로 바꿀 수 있어요';
      body := '"' || u.title || '" 루틴을 하면 최대 ' || u.max_n || 'N을 더 모을 수 있어요. 모집은 '
           || to_char(u.recruit_end_date, 'FMMM/FMDD') || '에 마감돼요.';
    ELSIF coalesce(u.cur, 0) > 0 AND u.max_n >= need THEN
      ttl := '🎁 지금 ' || u.cur || 'N! ' || need || 'N만 더 모으면 ' || rw.title;
      body := '"' || u.title || '" 루틴을 하면 최대 ' || u.max_n || 'N을 받을 수 있어요. 모집은 '
           || to_char(u.recruit_end_date, 'FMMM/FMDD') || '에 마감돼요.';
    ELSIF coalesce(u.cur, 0) = 0 AND u.max_n >= rw.cost THEN
      ttl := '🎁 루틴 하나로 ' || rw.title || ' 받기';
      body := '"' || u.title || '" 루틴에서 최대 ' || u.max_n || 'N을 받을 수 있어요(상품권 ' || rw.cost
           || 'N). 모집은 ' || to_char(u.recruit_end_date, 'FMMM/FMDD') || '에 마감돼요.';
    ELSE
      ttl := '🎁 이번 루틴으로 나다움 최대 ' || u.max_n || 'N';
      body := '"' || u.title || '" 루틴을 하면 ' || rw.title || '(' || rw.cost || 'N)에 한 걸음 가까워져요. 모집은 '
           || to_char(u.recruit_end_date, 'FMMM/FMDD') || '에 마감돼요.';
    END IF;
    IF u.n_rt > 1 THEN body := body || ' (모집 중인 루틴 ' || u.n_rt || '개)'; END IF;
    BEGIN
      PERFORM notify_push(u.user_id, ttl, body, url);  -- 🔔 알림 + 앱·웹 푸시
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING '모집 응원 알림 실패(무시): %', SQLERRM;
    END;
  END LOOP;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
REVOKE EXECUTE ON FUNCTION send_recruit_nudge_notices() FROM PUBLIC, anon, authenticated;

-- 매일 오전 11시(KST) = 02:00 UTC
SELECT cron.unschedule('hankkut-recruit-nudge') WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'hankkut-recruit-nudge');
SELECT cron.schedule('hankkut-recruit-nudge', '0 2 * * *', 'SELECT send_recruit_nudge_notices()');

-- ════════ 2026-12-28b: Apple로 로그인 토큰 보관 — 탈퇴 때 Apple 연결 끊기(애플 심사 5.1.1(v))
-- apple-token 함수가 로그인 직후 refresh_token을 넣고, delete-account 함수가 탈퇴 때 읽어서 Apple에 revoke.
-- 정책 없음 = 앱(로그인한 사용자)에서는 못 읽고 못 씀. 서버 함수(service role)만 접근.
CREATE TABLE IF NOT EXISTS apple_tokens (
  user_id       uuid PRIMARY KEY REFERENCES auth.users ON DELETE CASCADE,
  refresh_token text NOT NULL,
  updated_at    timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE apple_tokens ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON apple_tokens FROM anon, authenticated;

-- ============================================================
-- [마이그레이션 2026-12-28c] 루틴 타입 3가지: 정기(regular)·상시(always)·이벤트(event)
-- - routine_type: 기존 is_free=true → always, 나머지 → regular
-- - end_hour: 이벤트 루틴 마감 시각(종료일 이 시각까지, 24=그날 끝까지)
-- - is_free는 옛 코드(끗짱 화면·트리거들)가 계속 쓰므로 routine_type과 자동으로 맞춤
-- ============================================================
ALTER TABLE routines ADD COLUMN IF NOT EXISTS routine_type text NOT NULL DEFAULT 'regular';
ALTER TABLE routines DROP CONSTRAINT IF EXISTS routines_routine_type_check;
ALTER TABLE routines ADD CONSTRAINT routines_routine_type_check CHECK (routine_type IN ('regular','always','event'));
ALTER TABLE routines ADD COLUMN IF NOT EXISTS end_hour smallint NOT NULL DEFAULT 24;
ALTER TABLE routines DROP CONSTRAINT IF EXISTS routines_end_hour_check;
ALTER TABLE routines ADD CONSTRAINT routines_end_hour_check CHECK (end_hour BETWEEN 1 AND 24);

UPDATE routines SET routine_type = CASE WHEN is_free THEN 'always' ELSE 'regular' END
 WHERE routine_type IS DISTINCT FROM (CASE WHEN is_free THEN 'always' ELSE 'regular' END);

CREATE OR REPLACE FUNCTION sync_routine_type()
RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF TG_OP = 'INSERT' THEN
    -- 옛 화면은 routine_type 없이 is_free만 보냄
    IF NEW.is_free AND NEW.routine_type = 'regular' THEN NEW.routine_type := 'always'; END IF;
  ELSIF NEW.is_free IS DISTINCT FROM OLD.is_free AND NEW.routine_type = OLD.routine_type THEN
    NEW.routine_type := CASE WHEN NEW.is_free THEN 'always'
                             WHEN OLD.routine_type = 'always' THEN 'regular'
                             ELSE OLD.routine_type END;
  END IF;
  NEW.is_free := (NEW.routine_type = 'always');
  RETURN NEW;
END $$;
DROP TRIGGER IF EXISTS trg_sync_routine_type ON routines;
CREATE TRIGGER trg_sync_routine_type BEFORE INSERT OR UPDATE ON routines
  FOR EACH ROW EXECUTE FUNCTION sync_routine_type();
GRANT SELECT (routine_type, end_hour) ON routines TO anon;  -- 비로그인 홈(ROUTINE_PUBLIC_COLS)에서 읽게

-- =====================================================
-- [마이그레이션 2026-12-29a] 청소년 → 끗짱 「졸업」
-- 요청: 일반 청소년은 20살(연 나이), 학교밖·대안은 25살(24살까지 청소년)이 되는 해에 끗짱으로 졸업.
--   · 1월 1일(2027-01-01)부터 매일 00:10 자동 확인. 참여 중·대기 중 루틴이 있으면 그 루틴 끝 +7일(후기·만족도 기간) 뒤 졸업
--   · 통계 제외 계정(운영진 체험용)은 자동 졸업 안 함
--   · 졸업 = 역할 끗짱(승인), graduated_at 기록, 앱 알림. 관리자는 「끗짱으로 졸업」으로 직접도 가능
--   · 통계: 졸업 전에 참여한 루틴은 계속 청소년으로 셈(참여 인원·완주율·리포트·결과보고서)
--   · 상점: 졸업 후 3개월까지만 교환 가능
--   · 졸업 나이가 되는 해에 시작하는 루틴은 청소년으로 신청 못 함
-- =====================================================
ALTER TABLE profiles ADD COLUMN IF NOT EXISTS graduated_at date;

-- 졸업하는 해(연 나이): 일반 출생년도+19(=20살), 학교밖·대안 +24(=25살)
CREATE OR REPLACE FUNCTION youth_grad_year(p_birth date, p_school text) RETURNS int AS $$
  SELECT CASE WHEN p_birth IS NULL THEN NULL
         ELSE extract(year FROM p_birth)::int + CASE WHEN p_school IN ('out_of_school','alternative') THEN 24 ELSE 19 END END
$$ LANGUAGE sql IMMUTABLE;

-- 역할·끗짱 승인·졸업일은 관리자 또는 졸업 처리 함수만 바꿈
CREATE OR REPLACE FUNCTION guard_nadaeum_role() RETURNS TRIGGER AS $$
BEGIN
  IF NEW.nadaeum IS DISTINCT FROM OLD.nadaeum THEN
    IF NOT is_admin() AND current_setting('app.nadaeum_trusted', true) IS DISTINCT FROM 'true' THEN
      RAISE EXCEPTION '나다움 포인트는 실제 활동을 통해서만 적립/차감돼요';
    END IF;
  END IF;
  IF NEW.role IS DISTINCT FROM OLD.role THEN
    IF NOT is_admin() AND current_setting('app.graduation_trusted', true) IS DISTINCT FROM 'true'
       AND NOT (OLD.real_name IS NULL AND OLD.birth_date IS NULL AND OLD.phone IS NULL) THEN
      RAISE EXCEPTION '역할은 최초 가입 완료 시점 이후에는 변경할 수 없어요';
    END IF;
  END IF;
  IF NEW.graduated_at IS DISTINCT FROM OLD.graduated_at
     AND NOT is_admin() AND current_setting('app.graduation_trusted', true) IS DISTINCT FROM 'true' THEN
    RAISE EXCEPTION '졸업일은 관리자만 바꿀 수 있어요';
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

CREATE OR REPLACE FUNCTION guard_kkutjjang_status() RETURNS TRIGGER AS $$
BEGIN
  IF NEW.kkutjjang_status IS DISTINCT FROM OLD.kkutjjang_status THEN
    IF NOT is_admin()
       AND current_setting('app.graduation_trusted', true) IS DISTINCT FROM 'true'
       AND NEW.kkutjjang_status <> 'pending'
       AND NOT (NEW.kkutjjang_status = 'approved' AND (now() AT TIME ZONE 'Asia/Seoul')::date = DATE '2026-09-21') THEN
      RAISE EXCEPTION '끗짱 승인 상태는 관리자만 변경할 수 있어요';
    END IF;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 졸업으로 승인될 땐 「끗짱 가입 승인」 알림 대신 졸업 알림만(아래 _graduate_youth에서 보냄)
CREATE OR REPLACE FUNCTION on_kkutjjang_status_notify()
RETURNS TRIGGER AS $$
BEGIN
  IF NEW.kkutjjang_status IS DISTINCT FROM OLD.kkutjjang_status AND NEW.kkutjjang_status = 'approved'
     AND NOT (NEW.graduated_at IS NOT NULL AND OLD.graduated_at IS NULL) THEN
    IF NEW.role = 'observer' THEN
      PERFORM notify_push(NEW.id, '참관 가입이 승인됐어요! 🎉', '이제 초대된 루틴을 볼 수 있어요.');
    ELSE
      PERFORM notify_push(NEW.id, '끗짱 가입이 승인됐어요! 🎉', '이제 루틴을 배정받아 활동할 수 있어요.');
    END IF;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 참여(승인·대기) 중인 루틴이 끝나고 후기·만족도 기간(7일)이 지나는 날. 없으면 NULL
CREATE OR REPLACE FUNCTION _youth_busy_until(p_user uuid) RETURNS date AS $$
  SELECT max(CASE WHEN ro.is_free
                  THEN (COALESCE(rp.approved_at, rp.joined_at) AT TIME ZONE 'Asia/Seoul')::date + COALESCE(rp.duration_days, 0) - 1
                  ELSE ro.end_date END) + 7
    FROM routine_participants rp JOIN routines ro ON ro.id = rp.routine_id
   WHERE rp.user_id = p_user AND rp.status IN ('approved', 'pending') AND ro.status <> 'cancelled'
$$ LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION _graduate_youth(p_user uuid) RETURNS boolean AS $$
DECLARE v_today date := (now() AT TIME ZONE 'Asia/Seoul')::date; ok boolean;
BEGIN
  PERFORM set_config('app.graduation_trusted', 'true', true);
  UPDATE profiles SET role = 'kkutjjang', kkutjjang_status = 'approved', kkutjjang_reject_reason = NULL, graduated_at = v_today
   WHERE id = p_user AND role = 'youth';
  ok := FOUND;
  PERFORM set_config('app.graduation_trusted', 'false', true);
  IF ok THEN
    BEGIN
      PERFORM notify_push(p_user, '🎓 끗짱으로 졸업했어요!',
        '그동안 한끗루틴과 함께해 줘서 고마워요. 이제 끗짱으로 친구들의 루틴을 응원해 주세요. 남은 나다움은 3개월 동안 상점에서 쓸 수 있어요.', '/routine/');
    EXCEPTION WHEN OTHERS THEN RAISE WARNING '졸업 알림 실패(무시): %', SQLERRM;
    END;
  END IF;
  RETURN ok;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
REVOKE EXECUTE ON FUNCTION _graduate_youth(uuid) FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION _youth_busy_until(uuid) FROM PUBLIC, anon, authenticated;

-- 관리자 「끗짱으로 졸업」 버튼
CREATE OR REPLACE FUNCTION admin_graduate_youth(p_user uuid) RETURNS boolean AS $$
BEGIN
  IF NOT is_admin() THEN RAISE EXCEPTION '관리자만 할 수 있어요'; END IF;
  RETURN _graduate_youth(p_user);
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
REVOKE EXECUTE ON FUNCTION admin_graduate_youth(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION admin_graduate_youth(uuid) TO authenticated;

-- 매일 자동 졸업(2027-01-01부터)
CREATE OR REPLACE FUNCTION run_youth_graduation() RETURNS int AS $$
DECLARE v_today date := (now() AT TIME ZONE 'Asia/Seoul')::date; r record; n int := 0;
BEGIN
  IF v_today < DATE '2027-01-01' THEN RETURN 0; END IF;
  FOR r IN SELECT id FROM profiles
            WHERE role = 'youth' AND NOT exclude_from_stats AND birth_date IS NOT NULL
              AND youth_grad_year(birth_date, school_status) <= extract(year FROM v_today)::int
              AND COALESCE(_youth_busy_until(id), DATE '1900-01-01') < v_today
  LOOP
    IF _graduate_youth(r.id) THEN n := n + 1; END IF;
  END LOOP;
  RETURN n;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
REVOKE EXECUTE ON FUNCTION run_youth_graduation() FROM PUBLIC, anon, authenticated;
SELECT cron.unschedule('hankkut-youth-graduation') WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'hankkut-youth-graduation');
SELECT cron.schedule('hankkut-youth-graduation', '10 15 * * *', 'SELECT run_youth_graduation()');

-- 상점: 졸업한 끗짱은 졸업 후 3개월까지만 교환
CREATE OR REPLACE FUNCTION guard_redemption_graduate() RETURNS TRIGGER AS $$
DECLARE g date; rl text;
BEGIN
  SELECT graduated_at, role INTO g, rl FROM profiles WHERE id = NEW.user_id;
  IF g IS NOT NULL AND rl <> 'youth' AND NOT is_admin()
     AND (now() AT TIME ZONE 'Asia/Seoul')::date > (g + interval '3 months')::date THEN
    RAISE EXCEPTION '상점은 졸업 후 3개월까지 쓸 수 있어요';
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
DROP TRIGGER IF EXISTS trg_guard_redemption_graduate ON reward_redemptions;
CREATE TRIGGER trg_guard_redemption_graduate BEFORE INSERT ON reward_redemptions
  FOR EACH ROW EXECUTE FUNCTION guard_redemption_graduate();

-- 졸업 나이가 되는 해에 시작하는 루틴은 청소년으로 신청 못 함
CREATE OR REPLACE FUNCTION guard_participant_apply() RETURNS TRIGGER AS $$
DECLARE
  u_role text; u_verify text; u_required boolean; u_school text; r_elig text; r_start date; r_end date;
  r_is_free boolean; r_status text; r_sh smallint; r_eh smallint;
  u_birth date; r_begin date; u_grad int;
BEGIN
  SELECT role, verify_status, verify_required, school_status INTO u_role, u_verify, u_required, u_school FROM profiles WHERE id = NEW.user_id;
  IF u_role IN ('kkutjjang', 'observer') AND NOT is_admin() THEN
    RAISE EXCEPTION '끗짱·참관 계정은 루틴에 참여 신청할 수 없어요';
  END IF;
  IF u_role = 'youth' AND COALESCE(u_required, false) AND COALESCE(u_verify, 'none') <> 'approved' AND NOT is_admin() THEN
    RAISE EXCEPTION '청소년 인증서류가 승인된 뒤에 신청할 수 있어요';
  END IF;
  SELECT eligibility, recruit_start_date, recruit_end_date, is_free, status, recruit_start_hour, recruit_end_hour
    INTO r_elig, r_start, r_end, r_is_free, r_status, r_sh, r_eh FROM routines WHERE id = NEW.routine_id;
  -- 끗짱 졸업 나이(연 나이: 일반 20살, 학교밖·대안 25살)가 되는 해에 시작하는 루틴은 청소년으로 신청 못 함(2026-12-29)
  SELECT birth_date INTO u_birth FROM profiles WHERE id = NEW.user_id;
  SELECT start_date INTO r_begin FROM routines WHERE id = NEW.routine_id;
  u_grad := youth_grad_year(u_birth, u_school);
  IF u_role = 'youth' AND u_grad IS NOT NULL AND NOT is_admin()
     AND NOT COALESCE((SELECT exclude_from_stats FROM profiles WHERE id = NEW.user_id), false)
     AND extract(year FROM CASE WHEN r_is_free OR r_begin IS NULL THEN (now() AT TIME ZONE 'Asia/Seoul')::date ELSE r_begin END)::int >= u_grad THEN
    RAISE EXCEPTION '끗짱으로 졸업하는 나이가 돼서 이 루틴은 청소년으로 신청할 수 없어요';
  END IF;
  IF r_elig = 'out_of_school' AND COALESCE(u_verify,'none') <> 'approved' THEN
    RAISE EXCEPTION '학교밖청소년 확인서 승인 후 신청할 수 있어요';
  END IF;
  IF r_elig = 'out_of_school' AND COALESCE(u_school,'') NOT IN ('out_of_school','alternative') AND NOT is_admin() THEN
    RAISE EXCEPTION '학교밖청소년 전용 루틴이에요. 재학 중인 청소년은 신청할 수 없어요';
  END IF;
  IF r_is_free THEN
    IF r_status IN ('done','cancelled') THEN
      RAISE EXCEPTION '이 루틴은 더 이상 신청할 수 없어요';
    END IF;
    IF NEW.duration_days IS NULL OR NEW.duration_days NOT IN (5,15,30,66,100) THEN
      RAISE EXCEPTION '참여 기간을 선택해주세요';
    END IF;
  ELSE
    IF r_start IS NOT NULL AND now() < recruit_open_at(r_start, r_sh) THEN
      RAISE EXCEPTION '아직 모집 시작 전이에요';
    END IF;
    IF r_end IS NOT NULL AND now() >= recruit_close_at(r_end, r_eh) THEN
      RAISE EXCEPTION '모집이 마감됐어요';
    END IF;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 통계: 졸업한 끗짱도 졸업 전 참여분은 청소년으로 셈 (role = 'youth' → 청소년이었던 사람)
CREATE OR REPLACE VIEW youth_ids AS
  SELECT id FROM profiles WHERE (role = 'youth' OR graduated_at IS NOT NULL) AND NOT exclude_from_stats;

CREATE OR REPLACE VIEW routine_people_count AS
  SELECT rp.routine_id, count(*)::int AS people
  FROM routine_participants rp
  JOIN profiles p ON p.id = rp.user_id
  JOIN routines r ON r.id = rp.routine_id
  WHERE rp.status = 'approved' AND (p.role = 'youth' OR p.graduated_at IS NOT NULL) AND NOT p.exclude_from_stats
    AND rp.user_id IS DISTINCT FROM r.led_by
  GROUP BY rp.routine_id;

CREATE OR REPLACE FUNCTION report_youth_certs()
RETURNS TABLE(id bigint, routine_id bigint, user_id uuid, d date) AS $$
  SELECT c.id, c.routine_id, c.user_id, (c.created_at AT TIME ZONE 'Asia/Seoul')::date
    FROM certifications c JOIN profiles pr ON pr.id = c.user_id
   WHERE (pr.role = 'youth' OR (c.created_at AT TIME ZONE 'Asia/Seoul')::date < pr.graduated_at) AND NOT pr.exclude_from_stats
     AND c.user_id NOT IN (SELECT admin_user_ids())
$$ LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION report_active_parts(p_day date)
RETURNS TABLE(routine_id bigint, title text, user_id uuid, start_d date, end_d date, since_d date) AS $$
  SELECT ro.id, ro.title, rp.user_id, d.s, d.e,
         GREATEST(d.s, (COALESCE(rp.approved_at, rp.joined_at) AT TIME ZONE 'Asia/Seoul')::date)
    FROM routine_participants rp
    JOIN routines ro ON ro.id = rp.routine_id
    JOIN profiles pr ON pr.id = rp.user_id
    CROSS JOIN LATERAL (
      SELECT CASE WHEN ro.is_free THEN (rp.approved_at AT TIME ZONE 'Asia/Seoul')::date ELSE ro.start_date END AS s,
             CASE WHEN ro.is_free THEN (rp.approved_at AT TIME ZONE 'Asia/Seoul')::date + COALESCE(rp.duration_days, 0) - 1 ELSE ro.end_date END AS e
    ) d
   WHERE rp.status = 'approved' AND ro.status <> 'cancelled'
     AND (pr.role = 'youth' OR pr.graduated_at IS NOT NULL) AND NOT pr.exclude_from_stats
     AND rp.user_id IS DISTINCT FROM ro.led_by
     AND rp.user_id NOT IN (SELECT admin_user_ids())
     AND d.s <= p_day AND d.e >= p_day
$$ LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION report_impact_stats(p_from date, p_to date, p_sponsor text DEFAULT NULL)
RETURNS jsonb AS $$
  WITH ro AS (
    SELECT id, is_free, led_by, start_date, end_date,
           GREATEST(1, floor((end_date - start_date + 1) * completion_ratio_pct / 100.0))::int AS need
      FROM routines
     WHERE status <> 'cancelled'
       AND (p_sponsor IS NULL OR COALESCE(NULLIF(btrim(sponsor_org), ''), '유스보이스') = p_sponsor)
       AND (is_free OR start_date <= p_to)
  ), pt AS (
    SELECT rp.routine_id, rp.user_id
      FROM routine_participants rp
      JOIN ro ON ro.id = rp.routine_id
      JOIN profiles pr ON pr.id = rp.user_id AND (pr.role = 'youth' OR pr.graduated_at IS NOT NULL) AND NOT pr.exclude_from_stats
     WHERE rp.status = 'approved' AND rp.user_id IS DISTINCT FROM ro.led_by
       AND rp.user_id NOT IN (SELECT admin_user_ids())
       AND (COALESCE(rp.approved_at, rp.joined_at) AT TIME ZONE 'Asia/Seoul')::date <= p_to
  ), yc AS (
    SELECT y.routine_id, y.user_id, y.d
      FROM report_youth_certs() y JOIN ro ON ro.id = y.routine_id
     WHERE y.d <= p_to
  ), dd AS (
    SELECT pt.user_id, pt.routine_id, ro.end_date, ro.need, ro.is_free,
           (SELECT count(DISTINCT yc.d) FROM yc WHERE yc.routine_id = pt.routine_id AND yc.user_id = pt.user_id) AS days
      FROM pt JOIN ro ON ro.id = pt.routine_id
  ), fin AS (
    SELECT * FROM dd WHERE NOT is_free AND end_date <= p_to
  ), done AS (
    SELECT * FROM fin WHERE days >= need
  )
  SELECT jsonb_build_object(
    'from', p_from, 'to', p_to, 'sponsor', p_sponsor,
    'total', jsonb_build_object(
      'signups', CASE WHEN p_sponsor IS NULL THEN
         (SELECT count(*) FROM profiles pr WHERE (pr.role = 'youth' OR pr.graduated_at IS NOT NULL) AND NOT pr.exclude_from_stats
             AND pr.id NOT IN (SELECT admin_user_ids()) AND (pr.created_at AT TIME ZONE 'Asia/Seoul')::date <= p_to) END,
      'signups_out', CASE WHEN p_sponsor IS NULL THEN
         (SELECT count(*) FROM profiles pr WHERE (pr.role = 'youth' OR pr.graduated_at IS NOT NULL) AND NOT pr.exclude_from_stats AND pr.school_status = 'out_of_school'
             AND pr.id NOT IN (SELECT admin_user_ids()) AND (pr.created_at AT TIME ZONE 'Asia/Seoul')::date <= p_to) END,
      'joined',          (SELECT count(DISTINCT user_id) FROM pt),
      'certs',           (SELECT count(*) FROM yc),
      'cert_people',     (SELECT count(DISTINCT user_id) FROM yc),
      'completed_users', (SELECT count(DISTINCT user_id) FROM done),
      'completed_pairs', (SELECT count(*) FROM done),
      'ended_pairs',     (SELECT count(*) FROM fin),
      'routines',        (SELECT count(*) FROM ro),
      'kkutjjang',       (SELECT count(DISTINCT led_by) FROM ro WHERE led_by IS NOT NULL)
    ),
    'period', jsonb_build_object(
      'signups', CASE WHEN p_sponsor IS NULL THEN
         (SELECT count(*) FROM profiles pr WHERE (pr.role = 'youth' OR pr.graduated_at IS NOT NULL) AND NOT pr.exclude_from_stats
             AND pr.id NOT IN (SELECT admin_user_ids())
             AND (pr.created_at AT TIME ZONE 'Asia/Seoul')::date BETWEEN p_from AND p_to) END,
      'certs',           (SELECT count(*) FROM yc WHERE d >= p_from),
      'cert_people',     (SELECT count(DISTINCT user_id) FROM yc WHERE d >= p_from),
      'completed_pairs', (SELECT count(*) FROM done WHERE end_date >= p_from),
      'ended_routines',  (SELECT count(DISTINCT routine_id) FROM fin WHERE end_date >= p_from)
    )
  )
$$ LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION report_review_picks(p_from date, p_to date, p_limit int DEFAULT 2)
RETURNS TABLE(post_id bigint, routine_title text, nick text, body text, likes bigint, created_at timestamptz) AS $$
  SELECT p.id, ro.title, report_nick(p.author_id), x.body,
         (SELECT count(*) FROM post_likes l WHERE l.post_id = p.id), p.created_at
    FROM posts p
    JOIN profiles pr ON pr.id = p.author_id AND (pr.role = 'youth' OR pr.graduated_at IS NOT NULL) AND NOT pr.exclude_from_stats
    LEFT JOIN routines ro ON ro.id = p.routine_id
    CROSS JOIN LATERAL (SELECT btrim(COALESCE(NULLIF(btrim(p.content), ''), p.title, '')) AS body) x
   WHERE p.type = 'review' AND NOT p.hidden
     AND p.author_id NOT IN (SELECT admin_user_ids())
     AND (p.created_at AT TIME ZONE 'Asia/Seoul')::date BETWEEN p_from AND p_to
     AND char_length(x.body) >= 20
   ORDER BY 5 DESC, char_length(x.body) DESC, p.created_at DESC
   LIMIT p_limit
$$ LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION build_daily_report() RETURNS text AS $$
DECLARE
  v_today date := (now() AT TIME ZONE 'Asia/Seoul')::date;
  v_y     date := (now() AT TIME ZONE 'Asia/Seoul')::date - 1;
  v_dow   text := (ARRAY['일','월','화','수','목','금','토'])[extract(dow FROM (now() AT TIME ZONE 'Asia/Seoul')::date - 1)::int + 1];
  v_out   text;
  v_all   text;
  v_blk   text;
  v_t     text;
  v_a int; v_b int; v_c int; v_d int; v_e int; n int;
  r record; q record;
BEGIN
  v_out := '*📋 한끗루틴 일일 리포트* · ' || to_char(v_y, 'MM/DD') || '(' || v_dow || ') 기준' || E'\n';

  -- ━━ 공통 ━━
  v_out := v_out || E'\n*━━ 공통 ━━*\n';

  -- 1. 새로 가입한 인원 (어제 가입)
  BEGIN
    SELECT count(*) FILTER (WHERE role = 'youth' AND school_status = 'out_of_school'),
           count(*) FILTER (WHERE role = 'youth' AND school_status = 'alternative'),
           count(*) FILTER (WHERE role = 'youth' AND school_status = 'enrolled'),
           count(*) FILTER (WHERE role = 'youth' AND school_status IS NULL),
           count(*) FILTER (WHERE role IN ('kkutjjang', 'observer'))
      INTO v_a, v_b, v_c, v_e, v_d
      FROM profiles
     WHERE (created_at AT TIME ZONE 'Asia/Seoul')::date = v_y
       AND id NOT IN (SELECT admin_user_ids())
       AND NOT (role = 'youth' AND exclude_from_stats);
    v_out := v_out || E'\n*🆕 새로 가입한 인원 ' || (v_a + v_b + v_c + v_d + v_e) || E'명*\n'
      || '• 학교 밖 ' || v_a || E'명\n'
      || '• 대안학교 ' || v_b || E'명\n'
      || '• 재학 ' || v_c || E'명\n'
      || '• 끗짱·참관 ' || v_d || E'명\n'
      || CASE WHEN v_e > 0 THEN '• 구분 미선택 ' || v_e || E'명\n' ELSE '' END;
  EXCEPTION WHEN OTHERS THEN v_out := v_out || E'\n*🆕 새로 가입한 인원*\n• (못 만들었어요)\n';
  END;

  -- 2. 어제 청소년 인증 (지난주 같은 요일 비교)
  BEGIN
    SELECT count(*) INTO v_a FROM report_youth_certs() WHERE d = v_y;
    SELECT count(*) INTO v_b FROM report_youth_certs() WHERE d = v_y - 7;
    v_out := v_out || E'\n*📊 어제 청소년 인증* ' || v_a || '건 (지난주 같은 요일 ' || v_b || E'건)\n';
  EXCEPTION WHEN OTHERS THEN v_out := v_out || E'\n*📊 어제 청소년 인증*\n• (못 만들었어요)\n';
  END;

  -- 3. 처리할 것
  BEGIN
    SELECT count(*), COALESCE(max(v_today - (rp.joined_at AT TIME ZONE 'Asia/Seoul')::date), 0) INTO n, v_a
      FROM routine_participants rp
      JOIN routines ro ON ro.id = rp.routine_id
      JOIN profiles pr ON pr.id = rp.user_id AND (pr.role = 'youth' OR pr.graduated_at IS NOT NULL)
     WHERE rp.status = 'pending' AND ro.status <> 'cancelled' AND (ro.is_free OR ro.end_date >= v_today);
    v_out := v_out || E'\n*🛎️ 처리할 것*' || E'\n'
      || '• 루틴 참여 신청 승인 대기 ' || n || '건' || CASE WHEN n > 0 THEN ' (가장 오래된 것 ' || v_a || '일 전)' ELSE '' END || E'\n'
      || '• 끗짱·참관 가입 승인 대기 ' || (SELECT count(*) FROM profiles WHERE role IN ('kkutjjang', 'observer') AND kkutjjang_status = 'pending') || E'건\n'
      || '• 학교밖청소년 서류 확인 대기 ' || (SELECT count(*) FROM profiles WHERE role = 'youth' AND verify_status = 'pending') || E'건\n';
  EXCEPTION WHEN OTHERS THEN v_out := v_out || E'\n*🛎️ 처리할 것*\n• (못 만들었어요)\n';
  END;

  -- 4. 오늘 일정 (OT·클로징, 오늘·내일 마지막 날)
  BEGIN
    v_t := '';
    FOR r IN
      SELECT title, '🚀 OT' AS kind, kickoff_at AS ts FROM routines
       WHERE status <> 'cancelled' AND kickoff_at IS NOT NULL AND (kickoff_at AT TIME ZONE 'Asia/Seoul')::date = v_today
      UNION ALL
      SELECT title, '🎉 클로징', closing_at FROM routines
       WHERE status <> 'cancelled' AND closing_at IS NOT NULL AND (closing_at AT TIME ZONE 'Asia/Seoul')::date = v_today
      ORDER BY 3
    LOOP
      v_t := v_t || '• ' || r.kind || ' · ' || r.title || ' · ' || to_char(r.ts AT TIME ZONE 'Asia/Seoul', 'HH24:MI') || E'\n';
    END LOOP;
    FOR r IN
      SELECT title, end_date FROM routines
       WHERE NOT is_free AND status <> 'cancelled' AND end_date BETWEEN v_today AND v_today + 1
       ORDER BY end_date, title
    LOOP
      v_t := v_t || '• 🏁 ' || r.title || ' — ' || CASE WHEN r.end_date = v_today THEN '오늘 마지막 날' ELSE '내일 마지막 날' END || E'\n';
    END LOOP;
    IF v_t <> '' THEN v_out := v_out || E'\n*🤝 오늘 일정*\n' || v_t; END IF;
  EXCEPTION WHEN OTHERS THEN NULL;
  END;

  -- ━━ 루틴별 ━━ (진행 중 → 곧 시작(7일 안), 취소된 루틴·이미 끝난 루틴 제외)
  v_out := v_out || E'\n*━━ 루틴별 ━━*\n';
  v_all := '';
  FOR r IN
    SELECT * FROM (
      SELECT ro.id, ro.title, ro.is_free, ro.start_date, ro.end_date, ro.recruit_end_date,
             ro.max_people, ro.min_people, ro.kickoff_at, ro.closing_at, ro.led_by,
             CASE WHEN NOT ro.is_free AND ro.start_date <= v_y AND ro.end_date >= v_y THEN 1
                  WHEN ro.is_free AND EXISTS (SELECT 1 FROM report_active_parts(v_y) a WHERE a.routine_id = ro.id) THEN 1
                  WHEN NOT ro.is_free AND ro.start_date BETWEEN v_today AND v_today + 7 THEN 2
                  ELSE 3 END AS grp
        FROM routines ro
       WHERE ro.status <> 'cancelled'
    ) t
     WHERE grp < 3
     ORDER BY grp, start_date NULLS LAST, title
  LOOP
    BEGIN
      -- 제목줄
      v_blk := CASE WHEN r.grp = 1 THEN '🏃 ' ELSE '🌱 ' END || '*' || r.title || '*';
      IF r.is_free THEN
        v_blk := v_blk || ' · 상시 루틴';
      ELSIF r.grp = 1 THEN
        v_blk := v_blk || ' · ' || CASE WHEN r.end_date = v_y THEN '어제 종료'
                                        WHEN r.end_date = v_today THEN '오늘 마지막 날'
                                        ELSE (v_today - r.start_date + 1) || '일차 / ' || (r.end_date - r.start_date + 1) || '일' END
                         || ' (' || to_char(r.start_date, 'MM/DD') || '~' || to_char(r.end_date, 'MM/DD') || ')';
      ELSE
        v_blk := v_blk || ' · ' || CASE WHEN r.start_date = v_today THEN '오늘 시작' ELSE '시작 D-' || (r.start_date - v_today) END
                         || ' (' || to_char(r.start_date, 'MM/DD') || ')';
      END IF;
      IF r.led_by IS NOT NULL THEN v_blk := v_blk || ' · 담당 ' || COALESCE(report_nick(r.led_by), '-') || ' 끗짱'; END IF;
      v_blk := v_blk || E'\n';

      -- 인원
      SELECT count(*) FILTER (WHERE rp.status = 'approved'), count(*) FILTER (WHERE rp.status = 'pending')
        INTO v_a, v_b
        FROM routine_participants rp
        JOIN profiles pr ON pr.id = rp.user_id AND (pr.role = 'youth' OR pr.graduated_at IS NOT NULL) AND NOT pr.exclude_from_stats
       WHERE rp.routine_id = r.id;
      v_blk := v_blk || '• 인원 승인 ' || v_a || '/' || COALESCE(r.max_people::text, '—') || '명'
               || CASE WHEN v_b > 0 THEN ' · 승인 대기 ' || v_b || '명' ELSE '' END
               || CASE WHEN r.recruit_end_date IS NOT NULL AND r.recruit_end_date >= v_today THEN ' · 모집마감 ' || to_char(r.recruit_end_date, 'MM/DD') ELSE '' END
               || CASE WHEN r.grp = 2 AND v_a < COALESCE(r.min_people, 3) THEN ' ⚠️ 최소 ' || COALESCE(r.min_people, 3) || '명 미달' ELSE '' END
               || E'\n';

      -- 앞으로 남은 OT·공유회 일정
      v_t := '';
      IF r.kickoff_at IS NOT NULL AND (r.kickoff_at AT TIME ZONE 'Asia/Seoul')::date >= v_today THEN
        v_t := v_t || '🚀 OT ' || to_char(r.kickoff_at AT TIME ZONE 'Asia/Seoul', 'MM/DD HH24:MI');
      END IF;
      IF r.closing_at IS NOT NULL AND (r.closing_at AT TIME ZONE 'Asia/Seoul')::date >= v_today THEN
        v_t := v_t || CASE WHEN v_t <> '' THEN ' · ' ELSE '' END || '🎉 공유회 ' || to_char(r.closing_at AT TIME ZONE 'Asia/Seoul', 'MM/DD HH24:MI');
      END IF;
      IF v_t <> '' THEN v_blk := v_blk || '• 일정 ' || v_t || E'\n'; END IF;

      IF r.grp = 1 THEN
        -- 어제 인증한 사람 수
        WITH ap AS (SELECT * FROM report_active_parts(v_y) WHERE routine_id = r.id),
             yc AS (SELECT * FROM report_youth_certs() WHERE d = v_y AND routine_id = r.id)
        SELECT count(DISTINCT ap.user_id),
               count(DISTINCT ap.user_id) FILTER (WHERE EXISTS (SELECT 1 FROM yc WHERE yc.user_id = ap.user_id))
          INTO v_b, v_c
          FROM ap;
        v_blk := v_blk || '• 어제 인증 ' || v_c || '/' || v_b || E'명\n';

        -- 사흘 이상 인증이 없는 청소년
        v_t := ''; n := 0;
        FOR q IN
          WITH yc AS (SELECT * FROM report_youth_certs() WHERE routine_id = r.id),
               ap AS (SELECT * FROM report_active_parts(v_y) WHERE routine_id = r.id)
          SELECT report_nick(ap.user_id) AS nick,
                 (v_y - COALESCE(lc.d, ap.since_d - 1)) AS gap
            FROM ap
            LEFT JOIN LATERAL (SELECT max(yc.d) AS d FROM yc WHERE yc.user_id = ap.user_id) lc ON true
           WHERE ap.start_d <= v_y AND (v_y - COALESCE(lc.d, ap.since_d - 1)) >= 3
           ORDER BY gap DESC, nick
        LOOP
          n := n + 1;
          IF n <= 8 THEN v_t := v_t || q.nick || '(' || q.gap || '일째), '; END IF;
        END LOOP;
        v_blk := v_blk || CASE WHEN n = 0 THEN E'• 🔔 사흘 이상 인증 없음 0명 👍\n'
                    ELSE '• 🔔 사흘 이상 인증 없음 ' || n || '명: ' || rtrim(v_t, ', ')
                         || CASE WHEN n > 8 THEN ' 외 ' || (n - 8) || '명' ELSE '' END || E'\n' END;

        -- 댓글 없이 지나간 어제 인증
        SELECT count(*) INTO v_c
          FROM report_youth_certs() yc
         WHERE yc.d = v_y AND yc.routine_id = r.id
           AND NOT EXISTS (SELECT 1 FROM cert_comments m WHERE m.cert_id = yc.id AND m.user_id <> yc.user_id);
        v_blk := v_blk || '• 💬 댓글 없이 지나간 어제 인증 ' || v_c || '건' || CASE WHEN v_c = 0 THEN ' 👍' ELSE '' END || E'\n';
      END IF;

      v_all := v_all || E'\n' || v_blk;
    EXCEPTION WHEN OTHERS THEN
      v_all := v_all || E'\n• (' || r.title || ' 정보를 못 만들었어요)\n';
    END;
  END LOOP;
  v_out := v_out || COALESCE(NULLIF(v_all, ''), E'\n• 진행 중이거나 곧 시작하는 루틴이 없어요\n');

  RETURN v_out;
END;
$$ LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public;

CREATE OR REPLACE FUNCTION build_weekly_report() RETURNS text AS $$
DECLARE
  v_today date := (now() AT TIME ZONE 'Asia/Seoul')::date;
  v_from  date := (now() AT TIME ZONE 'Asia/Seoul')::date - 6;     -- 오늘을 포함한 7일
  v_out   text;
  v_a int; v_b int; v_u int; v_c int; v_x text; r record; n int;
  s jsonb; s0 jsonb; t jsonb; p jsonb; sp record;
BEGIN
  v_out := '*📊 한끗루틴 주간 리포트* · ' || to_char(v_from, 'MM/DD') || ' ~ ' || to_char(v_today, 'MM/DD') || E'\n';

  -- ━━ 성과 (카드뉴스용) ━━
  v_out := v_out || E'\n*━━ 🌟 성과 (카드뉴스용) ━━*\n';

  -- 1. 누적 · 이번 주
  BEGIN
    s  := report_impact_stats(v_from, v_today);
    s0 := report_impact_stats(v_from - 7, v_today - 7);
    t := s->'total'; p := s->'period';
    v_out := v_out || E'\n*누적* (서비스 시작부터)\n'
      || '• 가입한 청소년 ' || (t->>'signups') || '명 (학교 밖 청소년 ' || (t->>'signups_out') || E'명)\n'
      || '• 루틴에 참여한 청소년 ' || (t->>'joined') || E'명\n'
      || '• 인증 ' || (t->>'certs') || '건 (인증한 청소년 ' || (t->>'cert_people') || E'명)\n'
      || '• 완주 ' || (t->>'completed_users') || '명'
         || CASE WHEN (t->>'ended_pairs')::int > 0
                 THEN ' · 끝난 루틴 기준 완주율 ' || round((t->>'completed_pairs')::numeric * 100 / (t->>'ended_pairs')::int) || '%'
                 ELSE '' END || E'\n'
      || '• 운영한 루틴 ' || (t->>'routines') || '개 · 함께한 끗짱 ' || (t->>'kkutjjang') || E'명\n'
      || E'\n*이번 주*\n'
      || '• 새로 가입한 청소년 +' || (p->>'signups') || E'명\n'
      || '• 인증 +' || (p->>'certs') || '건 (지난주 ' || (s0->'period'->>'certs') || '건) · 인증한 청소년 ' || (p->>'cert_people') || E'명\n'
      || '• 완주 +' || (p->>'completed_pairs') || '명' || CASE WHEN (p->>'ended_routines')::int > 0 THEN ' (이번 주에 끝난 루틴 ' || (p->>'ended_routines') || '개)' ELSE '' END || E'\n';
  EXCEPTION WHEN OTHERS THEN v_out := v_out || E'\n*누적 · 이번 주*\n• (못 만들었어요)\n';
  END;

  -- 2. 이번 주 후기 (1~2개, 없으면 생략) — Slack엔 닉네임과 앞부분만
  BEGIN
    v_x := '';
    FOR r IN SELECT * FROM report_review_picks(v_from, v_today, 2) LOOP
      v_x := v_x || '• “' || left(regexp_replace(r.body, '\s+', ' ', 'g'), 70)
             || CASE WHEN char_length(regexp_replace(r.body, '\s+', ' ', 'g')) > 70 THEN '…' ELSE '' END || '” — '
             || r.nick || COALESCE(' · ' || r.routine_title, '') || CASE WHEN r.likes > 0 THEN ' (공감 ' || r.likes || ')' ELSE '' END || E'\n';
    END LOOP;
    IF v_x <> '' THEN v_out := v_out || E'\n*💬 이번 주 후기* (카드뉴스에 쓸 땐 본인 동의를 먼저 확인해 주세요)\n' || v_x; END IF;
  EXCEPTION WHEN OTHERS THEN NULL;
  END;

  -- 3. 후원 기관별 (후원 기관이 비어 있는 루틴은 유스보이스)
  BEGIN
    v_x := '';
    FOR sp IN
      SELECT DISTINCT COALESCE(NULLIF(btrim(sponsor_org), ''), '유스보이스') AS name
        FROM routines WHERE status <> 'cancelled' AND (is_free OR start_date <= v_today)
       ORDER BY 1
    LOOP
      s := report_impact_stats(v_from, v_today, sp.name);
      t := s->'total'; p := s->'period';
      v_x := v_x || '• ' || sp.name || ' — 루틴 ' || (t->>'routines') || '개 · 참여 ' || (t->>'joined') || '명 · 인증 ' || (t->>'certs')
             || '건 (이번 주 +' || (p->>'certs') || '건)'
             || CASE WHEN (t->>'ended_pairs')::int > 0
                     THEN ' · 완주 ' || (t->>'completed_pairs') || '/' || (t->>'ended_pairs') || '명 (' || round((t->>'completed_pairs')::numeric * 100 / (t->>'ended_pairs')::int) || '%)'
                     ELSE ' · 진행 중' END || E'\n';
    END LOOP;
    IF v_x <> '' THEN v_out := v_out || E'\n*━━ 💗 후원 기관별 ━━*\n' || v_x; END IF;
  EXCEPTION WHEN OTHERS THEN v_out := v_out || E'\n*━━ 💗 후원 기관별 ━━*\n• (못 만들었어요)\n';
  END;

  -- ━━ 루틴별 ━━
  v_out := v_out || E'\n*━━ 루틴별 ━━*\n';

  -- 2. 루틴별 이번 주 인증률 (청소년 참여자 × 그 주의 루틴 일수) · 남은 날
  BEGIN
    v_x := '';
    FOR r IN
      WITH yc AS (SELECT * FROM report_youth_certs() WHERE d BETWEEN v_from AND v_today)
      SELECT ro.title, ro.end_date,
             (SELECT count(*) FROM routine_participants rp JOIN profiles pr ON pr.id = rp.user_id AND (pr.role = 'youth' OR pr.graduated_at IS NOT NULL) AND NOT pr.exclude_from_stats
               WHERE rp.routine_id = ro.id AND rp.status = 'approved' AND rp.user_id IS DISTINCT FROM ro.led_by) AS p,
             (SELECT count(DISTINCT (yc.user_id, yc.d)) FROM yc WHERE yc.routine_id = ro.id) AS done,
             (LEAST(v_today, ro.end_date) - GREATEST(v_from, ro.start_date) + 1) AS dd
        FROM routines ro
       WHERE NOT ro.is_free AND ro.status <> 'cancelled' AND ro.start_date <= v_today AND ro.end_date >= v_from
       ORDER BY ro.start_date, ro.title
    LOOP
      v_x := v_x || '• ' || r.title || ' — '
             || CASE WHEN r.p * GREATEST(r.dd, 0) > 0 THEN round(r.done * 100.0 / (r.p * r.dd)) || '%' ELSE '—' END
             || ' · 참여 ' || r.p || '명 · ' || CASE WHEN r.end_date >= v_today THEN '종료까지 ' || (r.end_date - v_today) || '일' ELSE '이번 주 종료' END || E'\n';
    END LOOP;
    -- 자유루틴(상시모집)은 루틴 기간이 없어 인증 건수만
    SELECT count(*), count(DISTINCT yc.user_id) INTO v_a, v_u
      FROM report_youth_certs() yc JOIN routines ro ON ro.id = yc.routine_id
     WHERE ro.is_free AND yc.d BETWEEN v_from AND v_today;
    IF v_a > 0 THEN v_x := v_x || '• 자유루틴(상시모집) — 인증 ' || v_a || '건 · ' || v_u || E'명\n'; END IF;
    v_out := v_out || E'\n*루틴별 이번 주 인증률*\n' || COALESCE(NULLIF(v_x, ''), E'• 진행 중인 루틴이 없어요\n');
  EXCEPTION WHEN OTHERS THEN v_out := v_out || E'\n*루틴별 이번 주 인증률*\n• (못 만들었어요)\n';
  END;

  -- 3. 완주 예상 — 지금까지 인증한 날의 속도가 끝까지 이어지면 완주선을 넘을 사람 수 (앱·관리자 통계와 같은 기준:
  --    완주선 = 루틴 일수 × 완주 비율(기본 67%) 내림, 최소 1일). 기획루틴만
  BEGIN
    v_x := '';
    FOR r IN
      WITH rt AS (
        SELECT ro.id, ro.title,
               (ro.end_date - ro.start_date + 1) AS total,
               GREATEST(LEAST(v_today, ro.end_date) - ro.start_date + 1, 1) AS elapsed,
               GREATEST(1, floor((ro.end_date - ro.start_date + 1) * ro.completion_ratio_pct / 100.0))::int AS need
          FROM routines ro WHERE NOT ro.is_free AND ro.status <> 'cancelled' AND ro.start_date <= v_today AND ro.end_date >= v_today
      ), pp AS (
        SELECT rt.title, rt.total, rt.elapsed, rt.need,
               (SELECT count(DISTINCT yc.d) FROM report_youth_certs() yc WHERE yc.routine_id = rt.id AND yc.user_id = rp.user_id) AS d
          FROM rt JOIN routine_participants rp ON rp.routine_id = rt.id AND rp.status = 'approved'
          JOIN profiles pr ON pr.id = rp.user_id AND (pr.role = 'youth' OR pr.graduated_at IS NOT NULL) AND NOT pr.exclude_from_stats
          JOIN routines ro2 ON ro2.id = rt.id AND rp.user_id IS DISTINCT FROM ro2.led_by
      )
      SELECT title, count(*) AS p,
             count(*) FILTER (WHERE d >= need) AS got,
             count(*) FILTER (WHERE d < need AND d::numeric / elapsed * total >= need) AS likely
        FROM pp GROUP BY title ORDER BY title
    LOOP
      v_x := v_x || '• ' || r.title || ' — 이미 완주선 ' || r.got || '명 · 이 속도면 완주 ' || r.likely || '명 · 전체 ' || r.p || E'명\n';
    END LOOP;
    v_out := v_out || E'\n*🏅 완주 예상* (완주 = 루틴 일수의 67%(루틴마다 다를 수 있음) 이상 인증)\n' || COALESCE(NULLIF(v_x, ''), E'• 진행 중인 루틴이 없어요\n');
  EXCEPTION WHEN OTHERS THEN v_out := v_out || E'\n*🏅 완주 예상*\n• (못 만들었어요)\n';
  END;

  -- 4. 이번 주에 끝난 루틴의 완주 결과 (후원·성과 보고용)
  BEGIN
    v_x := '';
    FOR r IN
      WITH rt AS (
        SELECT ro.id, ro.title, ro.end_date, ro.led_by,
               GREATEST(1, floor((ro.end_date - ro.start_date + 1) * ro.completion_ratio_pct / 100.0))::int AS need
          FROM routines ro WHERE NOT ro.is_free AND ro.status <> 'cancelled' AND ro.end_date BETWEEN v_from AND v_today
      ), pp AS (
        SELECT rt.title, rt.end_date, rt.need,
               (SELECT count(DISTINCT yc.d) FROM report_youth_certs() yc WHERE yc.routine_id = rt.id AND yc.user_id = rp.user_id) AS d
          FROM rt JOIN routine_participants rp ON rp.routine_id = rt.id AND rp.status = 'approved'
          JOIN profiles pr ON pr.id = rp.user_id AND (pr.role = 'youth' OR pr.graduated_at IS NOT NULL) AND NOT pr.exclude_from_stats AND rp.user_id IS DISTINCT FROM rt.led_by
      )
      SELECT title, end_date, count(*) AS p, count(*) FILTER (WHERE d >= need) AS got
        FROM pp GROUP BY title, end_date ORDER BY end_date, title
    LOOP
      v_x := v_x || '• ' || r.title || ' (' || to_char(r.end_date, 'MM/DD') || ' 종료) — 완주 ' || r.got || '/' || r.p || '명'
             || CASE WHEN r.p > 0 THEN ' (' || round(r.got * 100.0 / r.p) || '%)' ELSE '' END || E'\n';
    END LOOP;
    IF v_x <> '' THEN v_out := v_out || E'\n*🎉 이번 주에 끝난 루틴*\n' || v_x; END IF;
  EXCEPTION WHEN OTHERS THEN v_out := v_out || E'\n*🎉 이번 주에 끝난 루틴*\n• (못 만들었어요)\n';
  END;

  -- ━━ 운영 ━━
  v_out := v_out || E'\n*━━ 운영 ━━*\n';

  -- 5. 이번 주 꾸준한 청소년 (인증한 날이 5일 이상) — 칭찬·응원 거리
  BEGIN
    v_x := ''; n := 0;
    FOR r IN
      SELECT report_nick(user_id) AS nick, count(DISTINCT d) AS days
        FROM report_youth_certs() WHERE d BETWEEN v_from AND v_today
       GROUP BY user_id HAVING count(DISTINCT d) >= 5
       ORDER BY 2 DESC, 1
    LOOP
      n := n + 1;
      IF n <= 10 THEN v_x := v_x || '• ' || r.nick || ' — ' || r.days || E'일\n'; END IF;
    END LOOP;
    v_out := v_out || E'\n*🌟 이번 주 꾸준한 청소년* (5일 이상 인증) ' || n || E'명\n'
             || CASE WHEN n = 0 THEN E'• 아직 없어요\n' ELSE v_x || CASE WHEN n > 10 THEN '• … 외 ' || (n - 10) || E'명\n' ELSE '' END END;
  EXCEPTION WHEN OTHERS THEN v_out := v_out || E'\n*🌟 이번 주 꾸준한 청소년*\n• (못 만들었어요)\n';
  END;

  -- 6. 처리 대기
  BEGIN
    SELECT count(*), COALESCE(max(v_today - (rp.joined_at AT TIME ZONE 'Asia/Seoul')::date), 0) INTO n, v_a
      FROM routine_participants rp
      JOIN routines ro ON ro.id = rp.routine_id
      JOIN profiles pr ON pr.id = rp.user_id AND (pr.role = 'youth' OR pr.graduated_at IS NOT NULL)
     WHERE rp.status = 'pending' AND ro.status <> 'cancelled' AND (ro.is_free OR ro.end_date >= v_today);
    v_out := v_out || E'\n*🛎️ 처리 대기*' || E'\n'
      || '• 루틴 참여 신청 승인 대기 ' || n || '건' || CASE WHEN n > 0 THEN ' (가장 오래된 것 ' || v_a || '일 전)' ELSE '' END || E'\n'
      || '• 끗짱·참관 가입 승인 대기 ' || (SELECT count(*) FROM profiles WHERE role IN ('kkutjjang', 'observer') AND kkutjjang_status = 'pending') || E'건\n'
      || '• 학교밖청소년 서류 확인 대기 ' || (SELECT count(*) FROM profiles WHERE role = 'youth' AND verify_status = 'pending') || E'건\n';
  EXCEPTION WHEN OTHERS THEN v_out := v_out || E'\n*🛎️ 처리 대기*\n• (못 만들었어요)\n';
  END;

  -- 7. 한 달 안에 끝나는 루틴
  BEGIN
    v_x := '';
    FOR r IN
      SELECT title, end_date FROM routines
       WHERE NOT is_free AND status <> 'cancelled' AND end_date BETWEEN v_today AND v_today + 30
       ORDER BY end_date, title
    LOOP
      v_x := v_x || '• ' || r.title || ' — ' || to_char(r.end_date, 'MM/DD') || ' 종료 (' || (r.end_date - v_today) || E'일 남음)\n';
    END LOOP;
    v_out := v_out || E'\n*🏁 한 달 안에 끝나는 루틴*\n' || COALESCE(NULLIF(v_x, ''), E'• 없어요\n');
  EXCEPTION WHEN OTHERS THEN v_out := v_out || E'\n*🏁 한 달 안에 끝나는 루틴*\n• (못 만들었어요)\n';
  END;

  RETURN v_out;
END;
$$ LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public;

-- ════════ 2026-12-29b: 인증 서류 승인 청소년(재학·학교밖 모두)은 루틴 신청 즉시 자동 승인 ════════
-- 조건: 본인이 신청(끗짱이 「승인 취소」로 대기로 돌린 건 제외), 청소년, 인증 서류 승인(verify_status approved, 재학 포함),
--       정원 안(승인 인원 < max_people, 정원 없으면 무제한). 정원이 찼으면 지금처럼 대기.
-- 대기로 저장된 뒤 바로 승인으로 바꾸므로 승인 알림·알림톡·배지 등 기존 승인 흐름이 그대로 실행됨.

CREATE OR REPLACE FUNCTION _participant_auto_approve_ok(p_routine bigint, p_user uuid)
RETURNS boolean AS $$
DECLARE u_role text; u_verify text; r_max int; r_status text; n_ok int;
BEGIN
  IF p_user IS NULL OR p_user IS DISTINCT FROM auth.uid() THEN RETURN false; END IF;
  SELECT role, verify_status INTO u_role, u_verify FROM profiles WHERE id = p_user;
  IF u_role IS DISTINCT FROM 'youth' OR COALESCE(u_verify, 'none') <> 'approved' THEN RETURN false; END IF;
  SELECT max_people, status INTO r_max, r_status FROM routines WHERE id = p_routine;
  IF r_status IN ('done', 'cancelled') THEN RETURN false; END IF;
  IF r_max IS NOT NULL THEN
    SELECT count(*) INTO n_ok FROM routine_participants
     WHERE routine_id = p_routine AND status = 'approved' AND user_id <> p_user;
    IF n_ok >= r_max THEN RETURN false; END IF;
  END IF;
  RETURN true;
END;
$$ LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public;
REVOKE EXECUTE ON FUNCTION _participant_auto_approve_ok(bigint, uuid) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION on_participant_auto_approve() RETURNS TRIGGER AS $$
BEGIN
  IF NEW.status <> 'pending' THEN RETURN NEW; END IF;
  IF TG_OP = 'UPDATE' AND OLD.status IS NOT DISTINCT FROM 'pending' THEN RETURN NEW; END IF;
  IF NOT _participant_auto_approve_ok(NEW.routine_id, NEW.user_id) THEN RETURN NEW; END IF;
  UPDATE routine_participants
     SET status = 'approved', reject_reason = NULL, approved_at = now()
   WHERE routine_id = NEW.routine_id AND user_id = NEW.user_id AND status = 'pending';
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
DROP TRIGGER IF EXISTS trg_zz_participant_auto_approve ON routine_participants;
CREATE TRIGGER trg_zz_participant_auto_approve AFTER INSERT OR UPDATE OF status ON routine_participants
  FOR EACH ROW EXECUTE FUNCTION on_participant_auto_approve();

-- 끗짱·관리자 신청 알림: 자동 승인될 신청은 「(자동 승인)」으로 안내
CREATE OR REPLACE FUNCTION on_participant_apply_notify_admins() RETURNS TRIGGER AS $$
DECLARE who text; r_title text; r_leader uuid; tail text;
BEGIN
  IF NEW.status <> 'pending' THEN RETURN NEW; END IF;
  -- INSERT에는 OLD가 없으므로 UPDATE일 때만 이전 상태를 봄(이미 pending이던 행의 다른 수정은 알리지 않음)
  IF TG_OP = 'UPDATE' THEN
    IF OLD.status IS NOT DISTINCT FROM 'pending' THEN RETURN NEW; END IF;
  END IF;
  tail := CASE WHEN _participant_auto_approve_ok(NEW.routine_id, NEW.user_id)
               THEN ' (인증 확인 · 자동 승인)' ELSE ' (승인 대기)' END;
  SELECT name INTO who FROM profiles WHERE id = NEW.user_id;
  SELECT title, led_by INTO r_title, r_leader FROM routines WHERE id = NEW.routine_id;
  PERFORM notify_admins(
    '🙋 루틴 참여 신청',
    coalesce(who, '누군가') || '님이 "' || coalesce(r_title, '루틴') || '"에 신청했어요' || tail,
    '/youthit-routine/?tab=routine',
    ARRAY[NEW.user_id],
    '/routine/admin.html?tab=routine'
  );

  -- 담당 끗짱(관리자이면 위 관리자 알림으로 이미 받음, 본인 신청은 제외)
  IF r_leader IS NOT NULL AND r_leader <> NEW.user_id
     AND r_leader NOT IN (SELECT admin_user_ids()) THEN
    BEGIN
      PERFORM notify_push(
        r_leader,
        '🙋 루틴 참여 신청',
        coalesce(who, '누군가') || '님이 "' || coalesce(r_title, '루틴') || '"에 신청했어요' || tail,
        '/youthit-routine/?routine=' || NEW.routine_id
      );
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING '담당 끗짱 신청 알림 실패(무시): %', SQLERRM;
    END;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ════════ 2026-12-29d: 예전 가입자 인증 면제 해제 — 모든 청소년은 서류 승인 후 루틴 신청 (실행 완료) ════════
-- 서류 승인됨 → 신청 가능(정원 안이면 자동 승인, 2026-12-29b). 미제출·반려·심사 중 → 앱이 서류 제출 안내(openVerifyGuide)
UPDATE profiles
   SET verify_required = true
 WHERE role = 'youth' AND verify_required = false
RETURNING name, real_name, verify_status, exclude_from_stats;

-- ════════ 2026-12-29e: 루틴 참여 취소(본인·관리자) — 취소한 루틴은 다시 신청 불가 ════════
-- · 상태 'cancelled' 추가 + cancelled_at·cancelled_by('self'|'admin')
-- · 본인 취소: cancel_my_participation(routine) — 대기 중이거나, 승인됐고 시작일 전(상시 루틴은 승인=시작이라 대기만)
-- · 취소한 루틴은 본인이 다시 신청(대기로 변경) 못 함. 관리자는 다시 승인 가능
-- · 기존 「관리자가 참여를 취소했어요」 거절 건은 관리자 취소로 옮김
DO $$ DECLARE c text; BEGIN
  FOR c IN SELECT conname FROM pg_constraint
            WHERE conrelid = 'routine_participants'::regclass AND contype = 'c' AND pg_get_constraintdef(oid) ILIKE '%status%'
  LOOP EXECUTE format('ALTER TABLE routine_participants DROP CONSTRAINT %I', c); END LOOP;
END $$;
ALTER TABLE routine_participants ADD CONSTRAINT routine_participants_status_check
  CHECK (status IN ('pending', 'approved', 'rejected', 'cancelled'));
ALTER TABLE routine_participants ADD COLUMN IF NOT EXISTS cancelled_at timestamptz;
ALTER TABLE routine_participants ADD COLUMN IF NOT EXISTS cancelled_by text CHECK (cancelled_by IN ('self', 'admin'));

UPDATE routine_participants
   SET status = 'cancelled', cancelled_by = 'admin', cancelled_at = COALESCE(cancelled_at, now())
 WHERE status = 'rejected' AND reject_reason = '관리자가 참여를 취소했어요';

-- 취소한 루틴 재신청 막기(관리자 제외)
CREATE OR REPLACE FUNCTION guard_no_reapply_cancelled() RETURNS TRIGGER AS $$
BEGIN
  IF OLD.status = 'cancelled' AND NEW.status IS DISTINCT FROM 'cancelled' AND NOT is_admin() THEN
    RAISE EXCEPTION '취소한 루틴은 다시 신청할 수 없어요';
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
DROP TRIGGER IF EXISTS trg_guard_no_reapply_cancelled ON routine_participants;
CREATE TRIGGER trg_guard_no_reapply_cancelled BEFORE UPDATE OF status ON routine_participants
  FOR EACH ROW EXECUTE FUNCTION guard_no_reapply_cancelled();

-- 본인 취소
CREATE OR REPLACE FUNCTION cancel_my_participation(p_routine bigint) RETURNS boolean AS $$
DECLARE uid uuid := auth.uid(); st text; r_free boolean; r_start date; r_status text; r_title text; r_leader uuid; who text;
  today date := (now() AT TIME ZONE 'Asia/Seoul')::date;
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION '로그인이 필요해요'; END IF;
  SELECT status INTO st FROM routine_participants WHERE routine_id = p_routine AND user_id = uid;
  IF st IS NULL OR st NOT IN ('pending', 'approved') THEN RAISE EXCEPTION '취소할 수 있는 신청이 없어요'; END IF;
  SELECT is_free, start_date, status, title, led_by INTO r_free, r_start, r_status, r_title, r_leader FROM routines WHERE id = p_routine;
  IF r_status IN ('done', 'cancelled') THEN RAISE EXCEPTION '끝났거나 폐강된 루틴이에요'; END IF;
  IF st = 'approved' AND (COALESCE(r_free, false) OR r_start IS NULL OR r_start <= today) THEN
    RAISE EXCEPTION '이미 시작한 루틴은 운영진에게 연락해 주세요';
  END IF;
  UPDATE routine_participants SET status = 'cancelled', cancelled_by = 'self', cancelled_at = now()
   WHERE routine_id = p_routine AND user_id = uid;
  SELECT name INTO who FROM profiles WHERE id = uid;
  BEGIN
    PERFORM notify_admins('🙅 루틴 참여 취소',
      coalesce(who, '누군가') || '님이 "' || coalesce(r_title, '루틴') || '" 참여를 취소했어요',
      '/youthit-routine/?tab=routine', ARRAY[uid], '/routine/admin.html?tab=routine');
    IF r_leader IS NOT NULL AND r_leader <> uid AND r_leader NOT IN (SELECT admin_user_ids()) THEN
      PERFORM notify_push(r_leader, '🙅 루틴 참여 취소',
        coalesce(who, '누군가') || '님이 "' || coalesce(r_title, '루틴') || '" 참여를 취소했어요',
        '/youthit-routine/?routine=' || p_routine);
    END IF;
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING '참여 취소 알림 실패(무시): %', SQLERRM;
  END;
  RETURN true;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
REVOKE EXECUTE ON FUNCTION cancel_my_participation(bigint) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION cancel_my_participation(bigint) TO authenticated;

-- 관리자가 취소하면 본인에게 알림
CREATE OR REPLACE FUNCTION on_participant_admin_cancel_notify() RETURNS TRIGGER AS $$
DECLARE r_title text;
BEGIN
  IF NEW.status = 'cancelled' AND OLD.status IS DISTINCT FROM 'cancelled' AND NEW.cancelled_by = 'admin' THEN
    SELECT title INTO r_title FROM routines WHERE id = NEW.routine_id;
    BEGIN
      PERFORM notify_push(NEW.user_id, '루틴 참여 안내',
        '"' || coalesce(r_title, '루틴') || '" 참여가 운영진에 의해 취소됐어요. 궁금한 점은 운영진에게 물어봐 주세요.',
        '/youthit-routine/?routine=' || NEW.routine_id);
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING '관리자 취소 알림 실패(무시): %', SQLERRM;
    END;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
DROP TRIGGER IF EXISTS trg_participant_admin_cancel_notify ON routine_participants;
CREATE TRIGGER trg_participant_admin_cancel_notify AFTER UPDATE OF status ON routine_participants
  FOR EACH ROW EXECUTE FUNCTION on_participant_admin_cancel_notify();

-- ════════ 2026-12-29f: 정기 루틴은 기간이 겹치면 동시에 신청 불가(다른 타입끼리는 가능) ════════
-- 본인이 신청(대기로 넣거나 바꿀 때)할 때, 이미 대기·승인된 다른 정기 루틴과 기간이 하루라도 겹치면 거부. 관리자 제외.
-- 이미 들어와 있는 신청은 그대로 둠
CREATE OR REPLACE FUNCTION guard_regular_overlap() RETURNS TRIGGER AS $$
DECLARE r_type text; r_start date; r_end date; clash text;
BEGIN
  IF NEW.status <> 'pending' OR is_admin() THEN RETURN NEW; END IF;
  IF TG_OP = 'UPDATE' AND OLD.status IS NOT DISTINCT FROM 'pending' THEN RETURN NEW; END IF;
  SELECT routine_type, start_date, end_date INTO r_type, r_start, r_end FROM routines WHERE id = NEW.routine_id;
  IF r_type IS DISTINCT FROM 'regular' OR r_start IS NULL OR r_end IS NULL THEN RETURN NEW; END IF;
  SELECT ro.title INTO clash
    FROM routine_participants rp JOIN routines ro ON ro.id = rp.routine_id
   WHERE rp.user_id = NEW.user_id AND rp.routine_id <> NEW.routine_id
     AND rp.status IN ('pending', 'approved')
     AND ro.routine_type = 'regular' AND ro.status <> 'cancelled'
     AND ro.start_date IS NOT NULL AND ro.end_date IS NOT NULL
     AND ro.start_date <= r_end AND ro.end_date >= r_start
   LIMIT 1;
  IF clash IS NOT NULL THEN
    RAISE EXCEPTION '같은 기간에 이미 「%」 루틴에 참여하고 있어요. 정기 루틴은 기간이 겹치면 하나만 할 수 있어요', clash;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
DROP TRIGGER IF EXISTS trg_guard_regular_overlap ON routine_participants;
CREATE TRIGGER trg_guard_regular_overlap BEFORE INSERT OR UPDATE OF status ON routine_participants
  FOR EACH ROW EXECUTE FUNCTION guard_regular_overlap();

-- ════════ 2026-12-29g: 청소년 확인 서류 AI 미리 판독(운영진 심사 보조) ════════
-- · 결과는 verify_ai_checks 표에만(관리자만 읽음, 쓰기는 서버만). 승인·반려는 운영진이 직접
-- · 서류가 새로 올라오면(verify_doc_url 바뀜 + 심사 대기) 트리거가 Edge Function ai-verify-doc 호출
-- · Edge Function은 개인정보 처리방침 시행일(2027-01-06) 전에는 판독하지 않고 건너뜀
CREATE TABLE IF NOT EXISTS verify_ai_checks (
  user_id    uuid PRIMARY KEY REFERENCES profiles(id) ON DELETE CASCADE,
  doc_path   text,
  result     jsonb NOT NULL DEFAULT '{}'::jsonb,
  model      text,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE verify_ai_checks ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "vac_admin_select" ON verify_ai_checks;
CREATE POLICY "vac_admin_select" ON verify_ai_checks FOR SELECT USING (is_admin());
REVOKE ALL ON verify_ai_checks FROM anon;
REVOKE INSERT, UPDATE, DELETE ON verify_ai_checks FROM authenticated;
GRANT SELECT ON verify_ai_checks TO authenticated;

CREATE OR REPLACE FUNCTION on_verify_doc_ai_check() RETURNS TRIGGER AS $$
DECLARE sr_key text;
BEGIN
  IF NEW.verify_doc_url IS NULL OR NEW.verify_doc_url IS NOT DISTINCT FROM OLD.verify_doc_url
     OR NEW.verify_status IS DISTINCT FROM 'pending' THEN
    RETURN NEW;
  END IF;
  DELETE FROM verify_ai_checks WHERE user_id = NEW.id;   -- 예전 서류의 판독 결과는 지움
  SELECT decrypted_secret INTO sr_key FROM vault.decrypted_secrets WHERE name = 'sr_key_for_push';
  IF sr_key IS NULL THEN RETURN NEW; END IF;
  BEGIN
    PERFORM net.http_post(
      url := 'https://ynqvhsffoesjzefitafv.supabase.co/functions/v1/ai-verify-doc',
      headers := jsonb_build_object('Content-Type', 'application/json', 'Authorization', 'Bearer ' || sr_key),
      body := jsonb_build_object('user_id', NEW.id),
      timeout_milliseconds := 60000
    );
  EXCEPTION WHEN OTHERS THEN
    RAISE WARNING 'AI 서류 판독 호출 실패(무시): %', SQLERRM;
  END;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
DROP TRIGGER IF EXISTS trg_verify_doc_ai_check ON profiles;
CREATE TRIGGER trg_verify_doc_ai_check AFTER UPDATE OF verify_doc_url, verify_status ON profiles
  FOR EACH ROW EXECUTE FUNCTION on_verify_doc_ai_check();

-- ════════ 2026-12-29h: profiles는 본인 행과 관리자만 읽기 (실행 완료) ════════
-- 로그인한 누구나 모든 칸(실명·연락처·생년월일·서류 경로)을 읽을 수 있던 문제. 다른 사람 이름·사진은
-- 공개 뷰 profiles_public(id,name)·profile_avatars·youth_ids로만(뷰는 소유자 권한이라 그대로 동작)
DROP POLICY IF EXISTS "profiles_select" ON profiles;
CREATE POLICY "profiles_select" ON profiles FOR SELECT
  USING (id = auth.uid() OR is_admin());

-- ════════ 2026-12-29i: 가입 미완료 계정 30일 뒤 자동 삭제(서류만 미제출은 대상 아님) ════════
-- · 매일 오전 10시(KST): 가입 23일째 미완료 계정에 안내 알림(알림을 켠 사람만 받음) → Edge Function cleanup-incomplete 호출
-- · 삭제는 Edge Function이(처리방침 시행일 2027-01-06 전에는 지우지 않음). 활동 기록·담당 루틴 있으면 건너뜀
CREATE OR REPLACE FUNCTION run_incomplete_cleanup() RETURNS void AS $$
DECLARE u record; sr_key text;
BEGIN
  FOR u IN
    SELECT id, created_at FROM profiles
    WHERE ((role = 'youth' AND NOT (coalesce(real_name,'') <> '' AND birth_date IS NOT NULL AND coalesce(phone,'') <> '' AND coalesce(region_sido,'') <> ''))
        OR (role = 'kkutjjang' AND NOT (coalesce(real_name,'') <> '' AND coalesce(phone,'') <> '')))
      AND (created_at AT TIME ZONE 'Asia/Seoul')::date = (now() AT TIME ZONE 'Asia/Seoul')::date - 23
  LOOP
    BEGIN
      PERFORM notify_push(u.id, '가입을 마무리해 주세요',
        '추가 정보를 입력하지 않으면 7일 뒤 계정이 자동으로 삭제돼요.', '/youthit-routine/');
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING '가입 미완료 안내 실패(무시): %', SQLERRM;
    END;
  END LOOP;

  SELECT decrypted_secret INTO sr_key FROM vault.decrypted_secrets WHERE name = 'sr_key_for_push';
  IF sr_key IS NULL THEN RETURN; END IF;
  PERFORM net.http_post(
    url := 'https://ynqvhsffoesjzefitafv.supabase.co/functions/v1/cleanup-incomplete',
    headers := jsonb_build_object('Content-Type', 'application/json', 'Authorization', 'Bearer ' || sr_key),
    body := '{}'::jsonb,
    timeout_milliseconds := 120000
  );
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
REVOKE EXECUTE ON FUNCTION run_incomplete_cleanup() FROM PUBLIC, anon, authenticated;
SELECT cron.unschedule('hankkut-incomplete-cleanup') WHERE EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'hankkut-incomplete-cleanup');
SELECT cron.schedule('hankkut-incomplete-cleanup', '0 1 * * *', 'SELECT run_incomplete_cleanup()');

-- ════════ 2026-12-29j·k: 유스-잇 공개 목록에 참여 대상 「전체」 루틴도 보이기 + eligibility 칸 (실행 완료) ════════
CREATE OR REPLACE VIEW routines_public AS
  SELECT r.id, r.title, r.emoji, r.description, r.tag, r.partner_org, r.sponsor_org,
         r.cover_image_url, r.status, r.is_free,
         r.recruit_start_date, r.recruit_end_date, r.start_date, r.end_date,
         r.max_people, r.min_people, r.cert_point_amount, r.nadaeum_enabled,
         r.kickoff_at, r.closing_at, r.pinned, r.created_at,
         coalesce(pc.people, 0) AS people,
         r.sponsor_logo_url, r.sponsor_logo_color, lp.name AS leader_name,
         r.recruit_start_hour, r.recruit_end_hour,
         r.eligibility
    FROM routines r
    LEFT JOIN routine_people_count pc ON pc.routine_id = r.id
    LEFT JOIN profiles lp ON lp.id = r.led_by
   WHERE r.show_on_youthit
     AND NOT coalesce(r.archived, false);
GRANT SELECT ON routines_public TO anon, authenticated;

-- =====================================================
-- [마이그레이션 2026-12-30a] 결과보고서 서버 저장 — 관리자가 고친 내용·사진을 저장해 다른 관리자도 같은 내용을 보게
CREATE TABLE IF NOT EXISTS result_reports (
  routine_id       bigint PRIMARY KEY REFERENCES routines(id) ON DELETE CASCADE,
  html             text NOT NULL,
  updated_at       timestamptz NOT NULL DEFAULT now(),
  updated_by       uuid REFERENCES auth.users(id) ON DELETE SET NULL,
  updated_by_email text
);
ALTER TABLE result_reports ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "result_reports_admin" ON result_reports;
CREATE POLICY "result_reports_admin" ON result_reports FOR ALL USING (is_admin()) WITH CHECK (is_admin());

-- 보고서 사진: 비공개 버킷, 관리자만 올리기·보기·지우기
INSERT INTO storage.buckets (id, name, public)
VALUES ('report-photos', 'report-photos', false)
ON CONFLICT (id) DO NOTHING;
DROP POLICY IF EXISTS "report_photos_admin" ON storage.objects;
CREATE POLICY "report_photos_admin" ON storage.objects FOR ALL
  USING (bucket_id = 'report-photos' AND is_admin())
  WITH CHECK (bucket_id = 'report-photos' AND is_admin());

-- =====================================================
-- [마이그레이션 2026-12-30b] 커뮤니티 후기 사진은 로그인 없이도 보기 — 숨김 아닌 후기 글(posts.type='review')에 붙은 사진만. 인증·댓글 등 다른 사진은 그대로 로그인한 사람만
DROP POLICY IF EXISTS "cert_photos_select_review" ON storage.objects;
CREATE POLICY "cert_photos_select_review" ON storage.objects FOR SELECT USING (
  bucket_id = 'cert-photos' AND EXISTS (
    SELECT 1 FROM posts p
    WHERE p.type = 'review' AND p.hidden = false
      AND p.photo_url = 'https://ynqvhsffoesjzefitafv.supabase.co/storage/v1/object/public/cert-photos/' || storage.objects.name
  )
);

-- =====================================================
-- [마이그레이션 2026-12-30c] 함께하는 청소년 센터 — 관리자 등록 + 루틴 파트너·후원 기관 중 센터 자동 등록 + 함께한 루틴 수
CREATE TABLE IF NOT EXISTS youth_centers (
  id          bigint PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  name        text NOT NULL UNIQUE,
  link_url    text,
  sort_order  int NOT NULL DEFAULT 0,
  visible     boolean NOT NULL DEFAULT true,
  auto_added  boolean NOT NULL DEFAULT false,
  created_at  timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE youth_centers ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "youth_centers_admin" ON youth_centers;
CREATE POLICY "youth_centers_admin" ON youth_centers FOR ALL USING (is_admin()) WITH CHECK (is_admin());

-- 루틴의 파트너·후원 기관 칸을 기관 이름 목록으로 쪼갬(쉼표·슬래시·가운뎃점으로 여러 곳 적은 경우)
CREATE OR REPLACE FUNCTION routine_org_names(p_partner text, p_sponsor text) RETURNS SETOF text AS $$
  SELECT DISTINCT btrim(x) FROM regexp_split_to_table(coalesce(p_partner, '') || ',' || coalesce(p_sponsor, ''), '[,/·]') x
  WHERE btrim(x) <> '';
$$ LANGUAGE sql IMMUTABLE;

-- 누구나 보는 목록: 보이기 켠 센터 + 함께한 루틴 수(보관·취소 루틴 제외)
CREATE OR REPLACE VIEW youth_centers_public AS
  SELECT c.id, c.name, c.link_url, c.sort_order,
    (SELECT count(*) FROM routines r
      WHERE NOT coalesce(r.archived, false) AND r.status <> 'cancelled'
        AND c.name IN (SELECT routine_org_names(r.partner_org, r.sponsor_org)))::int AS routine_count
  FROM youth_centers c
  WHERE c.visible;
GRANT SELECT ON youth_centers_public TO anon, authenticated;

-- 자동 등록: 루틴을 만들거나 파트너·후원 기관을 바꿀 때, 이름에 「센터」나 「청소년」이 들어간 기관을 센터 목록에 추가(이미 있으면 그대로 — 숨긴 센터도 다시 켜지지 않음)
CREATE OR REPLACE FUNCTION auto_add_youth_centers() RETURNS trigger AS $$
BEGIN
  INSERT INTO youth_centers (name, auto_added)
  SELECT n, true FROM routine_org_names(NEW.partner_org, NEW.sponsor_org) n
  WHERE n ~ '(센터|청소년)'
  ON CONFLICT (name) DO NOTHING;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
DROP TRIGGER IF EXISTS trg_auto_add_youth_centers ON routines;
CREATE TRIGGER trg_auto_add_youth_centers AFTER INSERT OR UPDATE OF partner_org, sponsor_org ON routines
  FOR EACH ROW EXECUTE FUNCTION auto_add_youth_centers();

-- 지금 있는 루틴에서 한 번 채우기
INSERT INTO youth_centers (name, auto_added)
SELECT DISTINCT n, true FROM routines r, routine_org_names(r.partner_org, r.sponsor_org) n
WHERE NOT coalesce(r.archived, false) AND n ~ '(센터|청소년)'
ON CONFLICT (name) DO NOTHING;

-- =====================================================
-- [마이그레이션 2026-12-30d] 센터 「앱 이전 횟수」 — 화면 숫자 = 앱 이전 횟수 + 앱 루틴 수. 센터 5곳 추가
ALTER TABLE youth_centers ADD COLUMN IF NOT EXISTS extra_count int NOT NULL DEFAULT 0;

CREATE OR REPLACE VIEW youth_centers_public AS
  SELECT c.id, c.name, c.link_url, c.sort_order,
    (c.extra_count + (SELECT count(*) FROM routines r
      WHERE NOT coalesce(r.archived, false) AND r.status <> 'cancelled'
        AND c.name IN (SELECT routine_org_names(r.partner_org, r.sponsor_org))))::int AS routine_count
  FROM youth_centers c
  WHERE c.visible;
GRANT SELECT ON youth_centers_public TO anon, authenticated;

INSERT INTO youth_centers (name, extra_count) VALUES
  ('송파구학교밖청소년지원센터', 6),
  ('성북구학교밖청소년지원센터', 2),
  ('해운대구학교밖청소년지원센터', 1),
  ('이화정청소년창작센터', 1),
  ('광주동구학교밖청소년지원센터', 3)
ON CONFLICT (name) DO UPDATE SET extra_count = EXCLUDED.extra_count;

-- =====================================================
-- [마이그레이션 2026-12-30e] 센터 청소년 참여 연인원 — 앱 이전 청소년 수(관리자 입력) + 앱에서 센 청소년 수(자동)
-- 자동: 그 센터가 파트너·후원인 루틴(보관·취소 제외)에 참여 승인된 청소년. 끗짱(담당)·참관·통계 제외 계정은 빼고,
--       졸업한 사람은 졸업 전에 참여한 것만 청소년으로 셈. 같은 청소년이 여러 루틴에 참여하면 그만큼 셈(연인원)
ALTER TABLE youth_centers ADD COLUMN IF NOT EXISTS extra_youth int NOT NULL DEFAULT 0;

CREATE OR REPLACE VIEW youth_centers_public AS
  SELECT c.id, c.name, c.link_url, c.sort_order,
    (c.extra_count + (SELECT count(*) FROM routines r
      WHERE NOT coalesce(r.archived, false) AND r.status <> 'cancelled'
        AND c.name IN (SELECT routine_org_names(r.partner_org, r.sponsor_org))))::int AS routine_count,
    (c.extra_youth + (SELECT count(*) FROM routine_participants p
      JOIN routines r ON r.id = p.routine_id
      JOIN profiles pr ON pr.id = p.user_id
      WHERE p.status = 'approved'
        AND NOT coalesce(r.archived, false) AND r.status <> 'cancelled'
        AND p.user_id IS DISTINCT FROM r.led_by
        AND NOT coalesce(pr.exclude_from_stats, false)
        AND (pr.role = 'youth' OR (pr.graduated_at IS NOT NULL AND coalesce(p.approved_at::date, r.start_date) < pr.graduated_at))
        AND c.name IN (SELECT routine_org_names(r.partner_org, r.sponsor_org))))::int AS youth_count
  FROM youth_centers c
  WHERE c.visible;
GRANT SELECT ON youth_centers_public TO anon, authenticated;

-- =====================================================
-- [마이그레이션 2026-12-30f] 센터 협업 문의 + 공개 효과 숫자
-- ① 협업 문의: 누구나(로그인 없이) 보낼 수 있고, 관리자만 보고 고침. 들어오면 관리자에게 앱 알림
CREATE TABLE IF NOT EXISTS partner_inquiries (
  id            bigint PRIMARY KEY GENERATED ALWAYS AS IDENTITY,
  center_name   text NOT NULL CHECK (char_length(btrim(center_name)) BETWEEN 2 AND 100),
  contact_name  text NOT NULL CHECK (char_length(btrim(contact_name)) BETWEEN 1 AND 50),
  phone         text NOT NULL CHECK (char_length(btrim(phone)) BETWEEN 8 AND 30),
  email         text CHECK (email IS NULL OR char_length(email) <= 120),
  start_week    text NOT NULL CHECK (char_length(btrim(start_week)) BETWEEN 2 AND 60),
  headcount     int  NOT NULL CHECK (headcount BETWEEN 5 AND 10),
  routine_times text NOT NULL CHECK (char_length(routine_times) <= 30),
  recruit_by    text NOT NULL CHECK (recruit_by IN ('center', 'youthvoice')),
  topic         text CHECK (topic IS NULL OR char_length(topic) <= 300),
  topic_consult boolean NOT NULL DEFAULT false,
  budget        text CHECK (budget IS NULL OR char_length(budget) <= 60),
  message       text CHECK (message IS NULL OR char_length(message) <= 2000),
  status        text NOT NULL DEFAULT 'new' CHECK (status IN ('new', 'talking', 'confirmed', 'hold')),
  admin_memo    text,
  created_at    timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE partner_inquiries ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS pi_insert ON partner_inquiries;
CREATE POLICY pi_insert ON partner_inquiries FOR INSERT TO anon, authenticated
  WITH CHECK (status = 'new' AND admin_memo IS NULL);
DROP POLICY IF EXISTS pi_admin ON partner_inquiries;
CREATE POLICY pi_admin ON partner_inquiries FOR ALL USING (is_admin()) WITH CHECK (is_admin());
GRANT INSERT ON partner_inquiries TO anon, authenticated;

CREATE OR REPLACE FUNCTION notify_partner_inquiry() RETURNS trigger AS $$
BEGIN
  PERFORM notify_admins('📮 새 협업 문의', NEW.center_name || ' · ' || NEW.headcount || '명 · ' || NEW.start_week, '/routine/admin.html');
  RETURN NEW;
EXCEPTION WHEN OTHERS THEN RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
DROP TRIGGER IF EXISTS trg_notify_partner_inquiry ON partner_inquiries;
CREATE TRIGGER trg_notify_partner_inquiry AFTER INSERT ON partner_inquiries
  FOR EACH ROW EXECUTE FUNCTION notify_partner_inquiry();

-- ② 이전(베이크) 수치 — 관리자가 직접 입력하는 한 줄
CREATE TABLE IF NOT EXISTS impact_baseline (
  id             int PRIMARY KEY DEFAULT 1 CHECK (id = 1),
  people         int     NOT NULL DEFAULT 0,   -- 이전 참여 인원(연인원)
  satisfaction   numeric NOT NULL DEFAULT 0,   -- 만족도 평균(5점 만점)
  completion_pct numeric NOT NULL DEFAULT 0,   -- 완주율(%)
  rejoin_pct     numeric NOT NULL DEFAULT 0,   -- 재참여 희망(%)
  talk_avg       numeric NOT NULL DEFAULT 0,   -- 1인 평균 소통 횟수
  updated_at     timestamptz NOT NULL DEFAULT now()
);
INSERT INTO impact_baseline (id) VALUES (1) ON CONFLICT DO NOTHING;
ALTER TABLE impact_baseline ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS ib_admin ON impact_baseline;
CREATE POLICY ib_admin ON impact_baseline FOR ALL USING (is_admin()) WITH CHECK (is_admin());

-- ③ 공개 효과 숫자 — 개인 정보 없이 합계만. 앱 수치와 베이크 수치를 인원으로 가중 평균
--   만족도·재참여: 청소년 만족도 조사(4·5점 = 재참여 희망)
--   완주율: 끝난 루틴(상시 제외)의 참여 청소년 중 완주 기준을 넘긴 비율
--   1인 평균 소통: 끝난 루틴 인증에 달린 좋아요+댓글 ÷ 참여 청소년 수
CREATE OR REPLACE FUNCTION public_impact_summary() RETURNS jsonb AS $$
DECLARE
  b impact_baseline;
  st jsonb := report_impact_stats('2020-01-01', (now() AT TIME ZONE 'Asia/Seoul')::date)->'total';
  sv_n int; sv_sat numeric; sv_rej numeric;
  fin_n int := (st->>'ended_pairs')::int;
  done_n int := (st->>'completed_pairs')::int;
  tk_n int; tk_sum bigint;
BEGIN
  SELECT * INTO b FROM impact_baseline WHERE id = 1;
  SELECT count(*), avg(s.satisfaction), avg((s.rejoin >= 4)::int) * 100
    INTO sv_n, sv_sat, sv_rej
    FROM routine_surveys s JOIN profiles pr ON pr.id = s.user_id
   WHERE (pr.role = 'youth' OR pr.graduated_at IS NOT NULL) AND NOT pr.exclude_from_stats
     AND s.user_id NOT IN (SELECT admin_user_ids());
  WITH ended AS (
    SELECT id, led_by FROM routines
     WHERE status <> 'cancelled' AND NOT coalesce(is_free, false)
       AND end_date <= (now() AT TIME ZONE 'Asia/Seoul')::date
  ), pairs AS (
    SELECT rp.routine_id FROM routine_participants rp
      JOIN ended e ON e.id = rp.routine_id
      JOIN profiles pr ON pr.id = rp.user_id AND (pr.role = 'youth' OR pr.graduated_at IS NOT NULL) AND NOT pr.exclude_from_stats
     WHERE rp.status = 'approved' AND rp.user_id IS DISTINCT FROM e.led_by
       AND rp.user_id NOT IN (SELECT admin_user_ids())
  )
  SELECT (SELECT count(*) FROM pairs),
         (SELECT count(*) FROM cert_likes l JOIN certifications c ON c.id = l.cert_id WHERE c.routine_id IN (SELECT id FROM ended))
       + (SELECT count(*) FROM cert_comments m JOIN certifications c ON c.id = m.cert_id WHERE c.routine_id IN (SELECT id FROM ended))
    INTO tk_n, tk_sum;
  RETURN jsonb_build_object(
    'satisfaction', round(((coalesce(sv_sat, 0) * sv_n + b.satisfaction * b.people) / NULLIF(sv_n + b.people, 0))::numeric, 1),
    'rejoin_pct',   round(((coalesce(sv_rej, 0) * sv_n + b.rejoin_pct * b.people) / NULLIF(sv_n + b.people, 0))::numeric),
    'completion_pct', round(((done_n * 100.0 + b.completion_pct * b.people) / NULLIF(fin_n + b.people, 0))::numeric),
    'talk_avg',     round(((tk_sum + b.talk_avg * b.people) / NULLIF(tk_n + b.people, 0))::numeric, 1),
    'app', jsonb_build_object('survey_n', sv_n, 'satisfaction', round(sv_sat, 1), 'rejoin_pct', round(sv_rej),
                              'ended_pairs', fin_n, 'completed_pairs', done_n, 'talk_people', tk_n, 'talk_sum', tk_sum)
  );
END;
$$ LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public;
GRANT EXECUTE ON FUNCTION public_impact_summary() TO anon, authenticated;

-- =====================================================
-- [마이그레이션 2026-12-31a] 홈 팝업(관리자 「📣 팝업」 탭)
-- 이미지 한 장 방식(image) / 사진+글 방식(card). 하나만 띄움(노출순서 작은 것부터)
-- =====================================================
CREATE TABLE IF NOT EXISTS home_popups (
  id          bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  mode        text NOT NULL DEFAULT 'card' CHECK (mode IN ('image','card')),
  image_url   text,
  badge       text,
  title       text,
  body        text,
  btn_text    text,
  link_url    text,
  audience    text NOT NULL DEFAULT 'all' CHECK (audience IN ('all','guest','member','youth','kkutjjang')),
  start_date  date,
  end_date    date,
  active      boolean NOT NULL DEFAULT true,
  sort_order  integer NOT NULL DEFAULT 0,
  created_at  timestamptz DEFAULT now()
);
ALTER TABLE home_popups ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "home_popups_select" ON home_popups;
CREATE POLICY "home_popups_select" ON home_popups FOR SELECT USING (active = true OR is_admin());
DROP POLICY IF EXISTS "home_popups_admin_insert" ON home_popups;
CREATE POLICY "home_popups_admin_insert" ON home_popups FOR INSERT WITH CHECK (is_admin());
DROP POLICY IF EXISTS "home_popups_admin_update" ON home_popups;
CREATE POLICY "home_popups_admin_update" ON home_popups FOR UPDATE USING (is_admin());
DROP POLICY IF EXISTS "home_popups_admin_delete" ON home_popups;
CREATE POLICY "home_popups_admin_delete" ON home_popups FOR DELETE USING (is_admin());
GRANT SELECT ON home_popups TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON home_popups TO authenticated;

-- (2026-12-31 실행 완료 — 실행 때 겹치는 닉네임 3개·6명, 그대로 둠. 시험 SQL 6개 항목 통과)
-- ════════ 2026-12-31b: 닉네임 중복 막기
-- · 비교 기준: 띄어쓰기·영문 대소문자 무시(nick_key), 자기 자신은 뺌
-- · 추가 정보를 아직 안 낸 계정(real_name 비어 있음 = 카카오·애플·구글 첫 로그인 직후)은 "사용 중"으로 안 침, 그 계정 자체도 검사 안 함
-- · 이미 겹쳐 있는 닉네임은 그대로 둠: 닉네임(비교 기준)이 바뀌거나 추가 정보를 처음 낼 때만 검사 → 다른 정보만 저장하면 안 막힘
-- · 동시에 같은 닉네임으로 저장해도 잠금(pg_advisory_xact_lock)으로 한 명만 됨
CREATE OR REPLACE FUNCTION nick_key(t text) RETURNS text
LANGUAGE sql IMMUTABLE AS $$ SELECT lower(regexp_replace(coalesce(t, ''), '\s', '', 'g')) $$;

CREATE INDEX IF NOT EXISTS profiles_nick_key_idx ON profiles (nick_key(name)) WHERE real_name IS NOT NULL;

-- 가입 전 확인: "사용 가능(true) / 사용 중(false)"만 돌려줌. 다른 회원 정보는 안 내보냄
CREATE OR REPLACE FUNCTION nickname_available(p_name text) RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT nick_key(p_name) <> '' AND NOT EXISTS (
    SELECT 1 FROM profiles
    WHERE real_name IS NOT NULL AND nick_key(name) = nick_key(p_name) AND id IS DISTINCT FROM auth.uid())
$$;
REVOKE EXECUTE ON FUNCTION nickname_available(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION nickname_available(text) TO anon, authenticated;

-- 서버에서 막기: 가입(INSERT)·추가 정보 입력·닉네임 변경 모두 여기를 지남
CREATE OR REPLACE FUNCTION guard_nickname_unique() RETURNS TRIGGER
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE k text;
BEGIN
  IF NEW.real_name IS NULL THEN RETURN NEW; END IF;
  k := nick_key(NEW.name);
  IF TG_OP = 'UPDATE' AND OLD.real_name IS NOT NULL AND k = nick_key(OLD.name) THEN RETURN NEW; END IF;
  IF k = '' OR char_length(btrim(NEW.name)) > 10 THEN RAISE EXCEPTION '닉네임은 1~10자로 적어 주세요'; END IF;
  PERFORM pg_advisory_xact_lock(hashtext('nick:' || k));
  IF EXISTS (SELECT 1 FROM profiles WHERE id <> NEW.id AND real_name IS NOT NULL AND nick_key(name) = k) THEN
    RAISE EXCEPTION '이미 다른 사람이 쓰고 있는 닉네임이에요. 다른 닉네임을 적어 주세요.' USING ERRCODE = '23505';
  END IF;
  RETURN NEW;
END;
$$;
DROP TRIGGER IF EXISTS trg_guard_nickname_unique ON profiles;
CREATE TRIGGER trg_guard_nickname_unique BEFORE INSERT OR UPDATE OF name, real_name ON profiles
  FOR EACH ROW EXECUTE FUNCTION guard_nickname_unique();

-- 청소년 닉네임 변경: 겹치는지 먼저 확인하고, 겹치면 100N 차감 없이 멈춤
CREATE OR REPLACE FUNCTION change_nickname(p_name text) RETURNS int AS $$
DECLARE uid uuid := auth.uid(); nm text := btrim(coalesce(p_name, '')); bal int; cur text; rl text;
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION '로그인이 필요해요'; END IF;
  IF length(nm) < 1 OR length(nm) > 10 THEN RAISE EXCEPTION '닉네임은 1~10자로 적어 주세요'; END IF;
  SELECT nadaeum, name, role INTO bal, cur, rl FROM profiles WHERE id = uid FOR UPDATE;
  IF nm = cur THEN RETURN bal; END IF;
  IF nick_key(nm) <> nick_key(cur) AND NOT nickname_available(nm) THEN
    RAISE EXCEPTION '이미 다른 사람이 쓰고 있는 닉네임이에요. 다른 닉네임을 적어 주세요.' USING ERRCODE = '23505';
  END IF;
  IF rl IS DISTINCT FROM 'youth' THEN
    UPDATE profiles SET name = nm WHERE id = uid;
    RETURN bal;
  END IF;
  IF coalesce(bal, 0) < 100 THEN RAISE EXCEPTION '나다움이 부족해요 (닉네임 변경 100N)'; END IF;
  PERFORM _mark_nadaeum_trusted();
  PERFORM set_config('app.nick_paid', 'true', true);
  UPDATE profiles SET name = nm, nadaeum = nadaeum - 100 WHERE id = uid;
  PERFORM set_config('app.nick_paid', 'false', true);
  INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (uid, -100, '닉네임 변경');
  RETURN bal - 100;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
REVOKE EXECUTE ON FUNCTION change_nickname(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION change_nickname(text) TO authenticated;

-- 확인: 지금 겹치는 닉네임(추가 정보를 낸 계정 기준)
SELECT count(*) AS 겹치는_닉네임_수, coalesce(sum(n), 0) AS 겹치는_사람_수
FROM (SELECT nick_key(name), count(*) AS n FROM profiles WHERE real_name IS NOT NULL GROUP BY 1 HAVING count(*) > 1) d;

-- (실행 완료 2027-01-01)
-- ════════ 2027-01-01a: 루틴 타입 청소년 화면용 서버 규칙 (이벤트·상시) ════════
-- ① 비로그인 홈이 루틴 타입·이벤트 마감 시각·상시 기간을 읽게
-- ② 상시 루틴 기간은 만드는 사람이 정함(routines.always_days, 10~100일). 신청할 때 그 값으로 저장
-- ③ 상시 루틴: 인증한 날이 10일이 되면 10N을 한 번 바로 줌(루틴마다 따로, 다시 하면 새로 셈)
-- ④ 상시 루틴은 하던 게 끝나야 새 상시 루틴 신청 가능
-- ⑤ 이벤트: 신청 없이 join_event()로 바로 참여 → 사진 인증 1번 → 포인트 바로 지급
--    사진 필수, 1인 1번, 이벤트 시간 안에만, 같은 날짜에 겹치는 이벤트는 하나만
--    인증해도 다른 참여자에게 「님이 인증했어요」 알림 안 보냄, 만족도 조사 없음

-- ① 비로그인 읽기
ALTER TABLE routines ADD COLUMN IF NOT EXISTS always_days smallint;
ALTER TABLE routines DROP CONSTRAINT IF EXISTS routines_always_days_check;
ALTER TABLE routines ADD CONSTRAINT routines_always_days_check CHECK (always_days IS NULL OR always_days BETWEEN 10 AND 100);
GRANT SELECT (routine_type, end_hour, always_days) ON routines TO anon;

-- ② 참여 기간 칸: 정해진 5개 값만 받던 제한 → 1~366일
DO $$
DECLARE c text;
BEGIN
  FOR c IN SELECT conname FROM pg_constraint
            WHERE conrelid = 'routine_participants'::regclass AND contype = 'c'
              AND pg_get_constraintdef(oid) ILIKE '%duration_days%'
  LOOP
    EXECUTE format('ALTER TABLE routine_participants DROP CONSTRAINT %I', c);
  END LOOP;
END $$;
ALTER TABLE routine_participants ADD CONSTRAINT routine_participants_duration_days_check
  CHECK (duration_days IS NULL OR duration_days BETWEEN 1 AND 366);
ALTER TABLE routine_participants ADD COLUMN IF NOT EXISTS always_reward_at timestamptz;  -- 상시 10일 보상 받은 때

-- 신청 검사(2026-12-29 버전 + 상시 기간 자동 · 이벤트는 신청 대신 join_event)
CREATE OR REPLACE FUNCTION guard_participant_apply() RETURNS TRIGGER AS $$
DECLARE
  u_role text; u_verify text; u_required boolean; u_school text; r_elig text; r_start date; r_end date;
  r_is_free boolean; r_status text; r_sh smallint; r_eh smallint;
  u_birth date; r_begin date; u_grad int; r_type text; r_days smallint;
BEGIN
  SELECT role, verify_status, verify_required, school_status INTO u_role, u_verify, u_required, u_school FROM profiles WHERE id = NEW.user_id;
  IF u_role IN ('kkutjjang', 'observer') AND NOT is_admin() THEN
    RAISE EXCEPTION '끗짱·참관 계정은 루틴에 참여 신청할 수 없어요';
  END IF;
  IF u_role = 'youth' AND COALESCE(u_required, false) AND COALESCE(u_verify, 'none') <> 'approved' AND NOT is_admin() THEN
    RAISE EXCEPTION '청소년 인증서류가 승인된 뒤에 신청할 수 있어요';
  END IF;
  SELECT eligibility, recruit_start_date, recruit_end_date, is_free, status, recruit_start_hour, recruit_end_hour, routine_type, always_days
    INTO r_elig, r_start, r_end, r_is_free, r_status, r_sh, r_eh, r_type, r_days FROM routines WHERE id = NEW.routine_id;
  SELECT birth_date INTO u_birth FROM profiles WHERE id = NEW.user_id;
  SELECT start_date INTO r_begin FROM routines WHERE id = NEW.routine_id;
  u_grad := youth_grad_year(u_birth, u_school);
  IF u_role = 'youth' AND u_grad IS NOT NULL AND NOT is_admin()
     AND NOT COALESCE((SELECT exclude_from_stats FROM profiles WHERE id = NEW.user_id), false)
     AND extract(year FROM CASE WHEN r_is_free OR r_begin IS NULL THEN (now() AT TIME ZONE 'Asia/Seoul')::date ELSE r_begin END)::int >= u_grad THEN
    RAISE EXCEPTION '끗짱으로 졸업하는 나이가 돼서 이 루틴은 청소년으로 신청할 수 없어요';
  END IF;
  IF r_elig = 'out_of_school' AND COALESCE(u_verify,'none') <> 'approved' THEN
    RAISE EXCEPTION '학교밖청소년 확인서 승인 후 신청할 수 있어요';
  END IF;
  IF r_elig = 'out_of_school' AND COALESCE(u_school,'') NOT IN ('out_of_school','alternative') AND NOT is_admin() THEN
    RAISE EXCEPTION '학교밖청소년 전용 루틴이에요. 재학 중인 청소년은 신청할 수 없어요';
  END IF;
  IF r_is_free THEN
    IF r_status IN ('done','cancelled') THEN
      RAISE EXCEPTION '이 루틴은 더 이상 신청할 수 없어요';
    END IF;
    IF r_days IS NOT NULL THEN
      NEW.duration_days := r_days;   -- 만든 사람이 정한 기간
    ELSIF NEW.duration_days IS NULL OR NEW.duration_days NOT IN (5,15,30,66,100) THEN
      RAISE EXCEPTION '참여 기간을 선택해주세요';
    END IF;
  ELSIF r_type = 'event' THEN
    IF NEW.status IS DISTINCT FROM 'approved' AND NOT is_admin() THEN
      RAISE EXCEPTION '이벤트는 신청 없이 사진을 올리면 바로 참여돼요';
    END IF;
  ELSE
    IF r_start IS NOT NULL AND now() < recruit_open_at(r_start, r_sh) THEN
      RAISE EXCEPTION '아직 모집 시작 전이에요';
    END IF;
    IF r_end IS NOT NULL AND now() >= recruit_close_at(r_end, r_eh) THEN
      RAISE EXCEPTION '모집이 마감됐어요';
    END IF;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- ④ 겹침 검사: 정기(기간 겹침, 그대로) + 상시(하던 상시가 안 끝났으면 거부)
CREATE OR REPLACE FUNCTION guard_regular_overlap() RETURNS TRIGGER AS $$
DECLARE r_type text; r_start date; r_end date; clash text; today date := (now() AT TIME ZONE 'Asia/Seoul')::date;
BEGIN
  IF NEW.status <> 'pending' OR is_admin() THEN RETURN NEW; END IF;
  IF TG_OP = 'UPDATE' AND OLD.status IS NOT DISTINCT FROM 'pending' THEN RETURN NEW; END IF;
  SELECT routine_type, start_date, end_date INTO r_type, r_start, r_end FROM routines WHERE id = NEW.routine_id;
  IF r_type = 'always' THEN
    SELECT ro.title INTO clash
      FROM routine_participants rp JOIN routines ro ON ro.id = rp.routine_id
     WHERE rp.user_id = NEW.user_id AND rp.routine_id <> NEW.routine_id
       AND ro.routine_type = 'always' AND ro.status <> 'cancelled'
       AND (rp.status = 'pending'
            OR (rp.status = 'approved' AND rp.approved_at IS NOT NULL
                AND (rp.approved_at AT TIME ZONE 'Asia/Seoul')::date + coalesce(rp.duration_days, 1) - 1 >= today))
     LIMIT 1;
    IF clash IS NOT NULL THEN
      RAISE EXCEPTION '지금 「%」 상시 루틴을 하고 있어요. 상시 루틴은 하던 게 끝나야 새로 시작할 수 있어요', clash;
    END IF;
    RETURN NEW;
  END IF;
  IF r_type IS DISTINCT FROM 'regular' OR r_start IS NULL OR r_end IS NULL THEN RETURN NEW; END IF;
  SELECT ro.title INTO clash
    FROM routine_participants rp JOIN routines ro ON ro.id = rp.routine_id
   WHERE rp.user_id = NEW.user_id AND rp.routine_id <> NEW.routine_id
     AND rp.status IN ('pending', 'approved')
     AND ro.routine_type = 'regular' AND ro.status <> 'cancelled'
     AND ro.start_date IS NOT NULL AND ro.end_date IS NOT NULL
     AND ro.start_date <= r_end AND ro.end_date >= r_start
   LIMIT 1;
  IF clash IS NOT NULL THEN
    RAISE EXCEPTION '같은 기간에 이미 「%」 루틴에 참여하고 있어요. 정기 루틴은 기간이 겹치면 하나만 할 수 있어요', clash;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;

-- ⑤ 이벤트 참여(신청 없이 바로 승인). 앱은 사진 인증 저장 직전에 부름. 이미 참여 중이면 그냥 통과
CREATE OR REPLACE FUNCTION join_event(p_routine bigint) RETURNS void AS $$
DECLARE uid uuid := auth.uid(); r record; st text; clash text;
BEGIN
  IF uid IS NULL THEN RAISE EXCEPTION '로그인이 필요해요'; END IF;
  SELECT routine_type, status, start_date, end_date, end_hour, coalesce(archived, false) AS archived
    INTO r FROM routines WHERE id = p_routine;
  IF r.routine_type IS DISTINCT FROM 'event' THEN RAISE EXCEPTION '이벤트가 아니에요'; END IF;
  IF r.status = 'cancelled' OR r.archived THEN RAISE EXCEPTION '지금은 참여할 수 없는 이벤트예요'; END IF;
  IF now() < recruit_open_at(r.start_date, 0::smallint) THEN RAISE EXCEPTION '아직 시작 전인 이벤트예요'; END IF;
  IF now() >= recruit_close_at(r.end_date, r.end_hour) THEN RAISE EXCEPTION '이벤트가 끝났어요'; END IF;
  SELECT status INTO st FROM routine_participants WHERE routine_id = p_routine AND user_id = uid;
  IF st = 'approved' THEN RETURN; END IF;
  IF st IS NOT NULL THEN RAISE EXCEPTION '이 이벤트에는 참여할 수 없어요'; END IF;
  IF NOT is_admin() THEN
    SELECT ro.title INTO clash
      FROM routine_participants rp JOIN routines ro ON ro.id = rp.routine_id
     WHERE rp.user_id = uid AND rp.routine_id <> p_routine AND rp.status = 'approved'
       AND ro.routine_type = 'event' AND ro.status <> 'cancelled'
       AND ro.start_date <= r.end_date AND ro.end_date >= r.start_date
     LIMIT 1;
    IF clash IS NOT NULL THEN
      RAISE EXCEPTION '같은 때 열린 「%」 이벤트에 이미 참여했어요. 이벤트는 같은 때 하나만 할 수 있어요', clash;
    END IF;
  END IF;
  -- 역할·서류 승인·졸업 나이·참여 대상 검사는 guard_participant_apply가 함
  INSERT INTO routine_participants(routine_id, user_id, status, approved_at) VALUES (p_routine, uid, 'approved', now());
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
REVOKE EXECUTE ON FUNCTION join_event(bigint) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION join_event(bigint) TO authenticated;

-- 이벤트 인증 검사: 사진 필수 · 1인 1번 · 이벤트 시간 안에만
CREATE OR REPLACE FUNCTION guard_event_cert() RETURNS TRIGGER AS $$
DECLARE r record;
BEGIN
  SELECT routine_type, start_date, end_date, end_hour INTO r FROM routines WHERE id = NEW.routine_id;
  IF r.routine_type IS DISTINCT FROM 'event' THEN RETURN NEW; END IF;
  IF NEW.photo_url IS NULL THEN RAISE EXCEPTION '이벤트는 사진을 꼭 올려야 해요'; END IF;
  IF EXISTS (SELECT 1 FROM certifications WHERE routine_id = NEW.routine_id AND user_id = NEW.user_id) THEN
    RAISE EXCEPTION '이벤트는 한 번만 참여할 수 있어요';
  END IF;
  IF NOT is_admin() AND (now() < recruit_open_at(r.start_date, 0::smallint) OR now() >= recruit_close_at(r.end_date, r.end_hour)) THEN
    RAISE EXCEPTION '이벤트 참여 시간이 아니에요';
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
REVOKE EXECUTE ON FUNCTION guard_event_cert() FROM PUBLIC, anon, authenticated;
DROP TRIGGER IF EXISTS trg_guard_event_cert ON certifications;
CREATE TRIGGER trg_guard_event_cert BEFORE INSERT ON certifications
  FOR EACH ROW EXECUTE FUNCTION guard_event_cert();

-- ③·⑤ 인증 포인트: 이벤트 = 첫 인증에 바로 지급, 상시 = 인증한 날 10일째에 10N 바로 지급, 정기 = 그대로
CREATE OR REPLACE FUNCTION on_cert_nadaeum_payout()
RETURNS TRIGGER AS $$
DECLARE
  cnt int; r_start date; r_end date; r_title text; r_is_free boolean; r_enabled boolean;
  r_ratio int; r_point int; day_count int; cert_goal int; paid boolean; r_type text;
  is_youth boolean; p record; n_days int;
BEGIN
  SELECT count(*) INTO cnt FROM certifications WHERE routine_id = NEW.routine_id AND user_id = NEW.user_id;
  SELECT start_date, end_date, title, is_free, completion_ratio_pct, cert_point_amount, nadaeum_enabled, routine_type
    INTO r_start, r_end, r_title, r_is_free, r_ratio, r_point, r_enabled, r_type FROM routines WHERE id = NEW.routine_id;
  IF NOT coalesce(r_enabled, true) THEN RETURN NEW; END IF;
  is_youth := EXISTS (SELECT 1 FROM profiles WHERE id = NEW.user_id AND role = 'youth');

  -- 이벤트: 첫 인증 1번에 바로 지급(청소년만)
  IF r_type = 'event' THEN
    IF NOT is_youth OR cnt > 1 OR coalesce(r_point, 0) <= 0 THEN RETURN NEW; END IF;
    PERFORM _mark_nadaeum_trusted();
    UPDATE profiles SET nadaeum = nadaeum + r_point WHERE id = NEW.user_id;
    INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (NEW.user_id, r_point, '이벤트 참여 · ' || coalesce(r_title, ''));
    RETURN NEW;
  END IF;

  -- 상시: 내 기간 안에서 인증한 날이 10일이 되면 10N 한 번(청소년만)
  IF r_type = 'always' OR r_is_free THEN
    IF NOT is_youth THEN RETURN NEW; END IF;
    SELECT approved_at, duration_days, always_reward_at INTO p
      FROM routine_participants WHERE routine_id = NEW.routine_id AND user_id = NEW.user_id AND status = 'approved';
    IF p.approved_at IS NULL OR (p.always_reward_at IS NOT NULL AND p.always_reward_at >= p.approved_at) THEN RETURN NEW; END IF;
    SELECT count(DISTINCT (c.created_at AT TIME ZONE 'Asia/Seoul')::date) INTO n_days
      FROM certifications c
     WHERE c.routine_id = NEW.routine_id AND c.user_id = NEW.user_id
       AND (c.created_at AT TIME ZONE 'Asia/Seoul')::date
           BETWEEN (p.approved_at AT TIME ZONE 'Asia/Seoul')::date
               AND (p.approved_at AT TIME ZONE 'Asia/Seoul')::date + coalesce(p.duration_days, 366) - 1;
    IF n_days >= 10 THEN
      UPDATE routine_participants SET always_reward_at = now() WHERE routine_id = NEW.routine_id AND user_id = NEW.user_id;
      PERFORM _mark_nadaeum_trusted();
      UPDATE profiles SET nadaeum = nadaeum + 10 WHERE id = NEW.user_id;
      INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (NEW.user_id, 10, '상시 루틴 10일 달성 · ' || coalesce(r_title, ''));
      BEGIN
        PERFORM notify_push(NEW.user_id, '🎉 10일 달성!', '"' || coalesce(r_title, '루틴') || '" 10일을 채워서 나다움 10N을 받았어요!');
      EXCEPTION WHEN OTHERS THEN
        RAISE WARNING '상시 10일 알림 실패(무시): %', SQLERRM;
      END;
    END IF;
    RETURN NEW;
  END IF;

  -- 정기: 새 기준(2027-01-01 이후 시작): 인증할 때마다, 하루 1번만 → 청소년은 적립 예정
  IF r_start IS NOT NULL AND r_start >= DATE '2027-01-01' THEN
    IF EXISTS (SELECT 1 FROM certifications c
                WHERE c.routine_id = NEW.routine_id AND c.user_id = NEW.user_id AND c.id <> NEW.id
                  AND (c.created_at AT TIME ZONE 'Asia/Seoul')::date = (NEW.created_at AT TIME ZONE 'Asia/Seoul')::date) THEN
      RETURN NEW;
    END IF;
    PERFORM _routine_points(NEW.user_id, NEW.routine_id, coalesce(r_point, 10), '루틴 인증 · ' || coalesce(r_title, ''));
    RETURN NEW;
  END IF;
  -- 예전 기준(그대로): 완주 기준 달성 시 일괄 지급, 이후 인증마다
  day_count := GREATEST(1, COALESCE((r_end - r_start), 20) + 1);
  cert_goal := GREATEST(1, FLOOR(day_count * r_ratio / 100.0)::int);
  SELECT nadaeum_paid INTO paid FROM routine_participants WHERE routine_id = NEW.routine_id AND user_id = NEW.user_id;
  IF paid THEN
    PERFORM _mark_nadaeum_trusted();
    UPDATE profiles SET nadaeum = nadaeum + r_point WHERE id = NEW.user_id;
    INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (NEW.user_id, r_point, '루틴 인증 (완주 후 추가 인증)');
  ELSIF cnt >= cert_goal THEN
    PERFORM _mark_nadaeum_trusted();
    UPDATE profiles SET nadaeum = nadaeum + (cnt * r_point) WHERE id = NEW.user_id;
    INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (NEW.user_id, cnt * r_point, '루틴 완주 기준 달성 (인증 ' || cnt || '회 적립분 일괄 지급)');
    UPDATE routine_participants SET nadaeum_paid = true WHERE routine_id = NEW.routine_id AND user_id = NEW.user_id;
    PERFORM notify_push(NEW.user_id, '🎉 완주 기준 달성!',
      '"' || coalesce(r_title, '루틴') || '"에서 나다움 ' || (cnt * r_point) || 'N이 지급됐어요. 상점에서 리워드로 교환해보세요!');
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 이벤트 인증은 다른 참여자·끗짱에게 「님이 인증했어요」 알림을 보내지 않음
CREATE OR REPLACE FUNCTION on_cert_notify_fellow_participants()
RETURNS TRIGGER AS $$
DECLARE
  certifier_name text;
  r_title text;
  r_leader uuid;
  r_type text;
  participant_id uuid;
BEGIN
  SELECT title, led_by, routine_type INTO r_title, r_leader, r_type FROM routines WHERE id = NEW.routine_id;
  IF r_type = 'event' THEN RETURN NEW; END IF;
  SELECT name INTO certifier_name FROM profiles WHERE id = NEW.user_id;
  FOR participant_id IN
    SELECT user_id FROM routine_participants
    WHERE routine_id = NEW.routine_id AND status = 'approved' AND user_id <> NEW.user_id
  LOOP
    PERFORM notify_push(
      participant_id,
      '📸 ' || coalesce(certifier_name, '누군가') || '님이 인증했어요',
      '"' || coalesce(r_title, '루틴') || '"에서 함께하는 친구가 오늘 한 끗을 남겼어요!',
      '/youthit-routine/?routine=' || NEW.routine_id
    );
  END LOOP;

  -- 담당 끗짱(참가자도 관리자도 아니고 본인 인증도 아닐 때만)
  IF r_leader IS NOT NULL AND r_leader <> NEW.user_id
     AND NOT EXISTS (SELECT 1 FROM routine_participants
                     WHERE routine_id = NEW.routine_id AND user_id = r_leader AND status = 'approved')
     AND r_leader NOT IN (SELECT admin_user_ids()) THEN
    BEGIN
      PERFORM notify_push(
        r_leader,
        '📸 ' || coalesce(certifier_name, '누군가') || '님이 인증했어요',
        '"' || coalesce(r_title, '루틴') || '" · ' || left(coalesce(NEW.content, ''), 40),
        '/youthit-routine/?cert=' || NEW.id
      );
    EXCEPTION WHEN OTHERS THEN
      RAISE WARNING '담당 끗짱 인증 알림 실패(무시): %', SQLERRM;
    END;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 이벤트는 만족도 조사 없음(설문 알림·설문 제출 모두 대상 아님)
CREATE OR REPLACE FUNCTION survey_end_date(p_routine bigint, p_user uuid) RETURNS date AS $$
  SELECT CASE WHEN r.routine_type = 'event' THEN NULL
              WHEN coalesce(r.is_free, false)
              THEN (rp.approved_at AT TIME ZONE 'UTC')::date + coalesce(rp.duration_days, 1) - 1
              ELSE r.end_date END
    FROM routines r JOIN routine_participants rp ON rp.routine_id = r.id AND rp.user_id = p_user
   WHERE r.id = p_routine;
$$ LANGUAGE sql STABLE SECURITY DEFINER;

-- 이벤트에는 만족도 조사가 없어서 「적립 예정」이 풀리지 않음 → 이벤트에서는 댓글 등 루틴 포인트를 주지 않음
CREATE OR REPLACE FUNCTION _routine_points(p_user uuid, p_routine bigint, p_amount int, p_reason text) RETURNS text AS $$
DECLARE r record; e date; today date := (now() AT TIME ZONE 'Asia/Seoul')::date;
BEGIN
  IF coalesce(p_amount, 0) = 0 THEN RETURN 'none'; END IF;
  SELECT start_date, is_free, routine_type INTO r FROM routines WHERE id = p_routine;
  IF r.routine_type = 'event' THEN RETURN 'none'; END IF;
  IF r.start_date IS NOT NULL AND r.start_date >= DATE '2027-01-01' AND NOT coalesce(r.is_free, false)
     AND EXISTS (SELECT 1 FROM profiles WHERE id = p_user AND role = 'youth')
     AND EXISTS (SELECT 1 FROM routine_participants WHERE routine_id = p_routine AND user_id = p_user AND status = 'approved')
     AND NOT EXISTS (SELECT 1 FROM routine_surveys WHERE routine_id = p_routine AND user_id = p_user) THEN
    e := survey_end_date(p_routine, p_user);
    IF e IS NOT NULL AND today > e + 6 THEN
      INSERT INTO nadaeum_pending(user_id, routine_id, amount, reason, status, settled_at) VALUES (p_user, p_routine, p_amount, p_reason, 'expired', now());
      RETURN 'expired';
    END IF;
    INSERT INTO nadaeum_pending(user_id, routine_id, amount, reason) VALUES (p_user, p_routine, p_amount, p_reason);
    RETURN 'pending';
  END IF;
  PERFORM _mark_nadaeum_trusted();
  UPDATE profiles SET nadaeum = nadaeum + p_amount WHERE id = p_user;
  INSERT INTO nadaeum_log(user_id, amount, reason) VALUES (p_user, p_amount, p_reason);
  RETURN 'paid';
END;
$$ LANGUAGE plpgsql SECURITY DEFINER SET search_path = public;
REVOKE EXECUTE ON FUNCTION _routine_points(uuid, bigint, int, text) FROM PUBLIC, anon, authenticated;

-- (실행 완료 2027-01-01)
-- ════════ 2027-01-01b: 상시·이벤트 루틴은 후기 없음 ════════
-- 새 후기 글(posts.type='review')을 상시·이벤트 루틴에 쓰면 거절(관리자 포함). 이미 있는 후기는 그대로
CREATE OR REPLACE FUNCTION guard_review_window() RETURNS TRIGGER AS $$
DECLARE e date; today date := (now() AT TIME ZONE 'Asia/Seoul')::date; r_type text;
BEGIN
  IF NEW.type <> 'review' OR NEW.routine_id IS NULL THEN RETURN NEW; END IF;
  SELECT routine_type INTO r_type FROM routines WHERE id = NEW.routine_id;
  IF r_type IN ('always', 'event') THEN
    RAISE EXCEPTION '상시·이벤트 루틴은 후기를 쓰지 않아요';
  END IF;
  IF is_admin() THEN RETURN NEW; END IF;
  e := survey_end_date(NEW.routine_id, NEW.author_id);
  IF e IS NULL THEN
    SELECT end_date INTO e FROM routines WHERE id = NEW.routine_id AND led_by = NEW.author_id;
  END IF;
  IF e IS NOT NULL AND today > e + 6 THEN
    RAISE EXCEPTION '후기는 루틴 마지막 날부터 7일 동안 쓸 수 있어요';
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;
