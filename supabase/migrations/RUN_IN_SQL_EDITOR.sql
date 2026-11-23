-- ============================================================
-- DevSync Phase 2: CONSOLIDATED IDEMPOTENT MIGRATION
-- ============================================================
-- Paste this ENTIRE script into your Supabase SQL Editor and run it.
-- It is safe to re-run — every statement is idempotent.
-- ============================================================

-- Enable pgcrypto extension for password hashing
CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- ==========================================
-- PART A: UPGRADES (bookmarks, categories, avatars)
-- ==========================================

-- 1. Add settings column to users
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS alert_ignore_date TIMESTAMPTZ;

-- 2. Migrate resource categories
UPDATE public.resources SET category = 'pdf' WHERE category NOT IN ('pdf', 'code_file', 'sheet', 'dsa_link', 'link');
ALTER TABLE public.resources DROP CONSTRAINT IF EXISTS resources_category_check;
ALTER TABLE public.resources ADD CONSTRAINT resources_category_check 
  CHECK (category IN ('pdf', 'code_file', 'sheet', 'dsa_link', 'link'));

-- 3. Bookmarks table
CREATE TABLE IF NOT EXISTS public.bookmarks (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.users(id) ON DELETE CASCADE,
    target_id UUID NOT NULL,
    target_type VARCHAR NOT NULL CHECK (target_type IN ('resource', 'dsa')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT unique_user_target_bookmark UNIQUE (user_id, target_id, target_type)
);
CREATE INDEX IF NOT EXISTS bookmarks_user_idx ON public.bookmarks (user_id);
ALTER TABLE public.bookmarks ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "Allow read own bookmarks" ON public.bookmarks;
CREATE POLICY "Allow read own bookmarks" ON public.bookmarks FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Allow insert own bookmarks" ON public.bookmarks;
CREATE POLICY "Allow insert own bookmarks" ON public.bookmarks FOR INSERT WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Allow delete own bookmarks" ON public.bookmarks;
CREATE POLICY "Allow delete own bookmarks" ON public.bookmarks FOR DELETE USING (auth.uid() = user_id);

-- 4. Avatars storage bucket
INSERT INTO storage.buckets (id, name, public) VALUES ('avatars', 'avatars', true) ON CONFLICT (id) DO NOTHING;

DROP POLICY IF EXISTS "Allow public read of avatars" ON storage.objects;
CREATE POLICY "Allow public read of avatars" ON storage.objects FOR SELECT USING (bucket_id = 'avatars');

DROP POLICY IF EXISTS "Allow auth users to upload avatars" ON storage.objects;
CREATE POLICY "Allow auth users to upload avatars" ON storage.objects FOR INSERT TO authenticated WITH CHECK (bucket_id = 'avatars');

DROP POLICY IF EXISTS "Allow users to update own avatars" ON storage.objects;
CREATE POLICY "Allow users to update own avatars" ON storage.objects FOR UPDATE TO authenticated USING (bucket_id = 'avatars');

DROP POLICY IF EXISTS "Allow users to delete own avatars" ON storage.objects;
CREATE POLICY "Allow users to delete own avatars" ON storage.objects FOR DELETE TO authenticated USING (bucket_id = 'avatars');


-- ==========================================
-- PART B: BLOG COMMENTS & PULL-TO-DISCUSS
-- ==========================================

-- 1. Forum threads → blog link
ALTER TABLE public.forum_threads ADD COLUMN IF NOT EXISTS blog_id UUID REFERENCES public.blog_posts(id) ON DELETE CASCADE;

-- 2. Blog comments table
CREATE TABLE IF NOT EXISTS public.blog_comments (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    blog_id UUID NOT NULL REFERENCES public.blog_posts(id) ON DELETE CASCADE,
    parent_id UUID REFERENCES public.blog_comments(id) ON DELETE CASCADE,
    author_id UUID REFERENCES public.users(id) ON DELETE SET NULL,
    content TEXT NOT NULL,
    upvotes INTEGER NOT NULL DEFAULT 0,
    is_deleted BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
ALTER TABLE public.blog_comments ENABLE ROW LEVEL SECURITY;
CREATE INDEX IF NOT EXISTS blog_comments_blog_idx ON public.blog_comments (blog_id);
CREATE INDEX IF NOT EXISTS blog_comments_parent_idx ON public.blog_comments (parent_id);

DROP POLICY IF EXISTS "Allow public read blog comments" ON public.blog_comments;
CREATE POLICY "Allow public read blog comments" ON public.blog_comments FOR SELECT USING (true);

DROP POLICY IF EXISTS "Allow auth insert blog comments" ON public.blog_comments;
CREATE POLICY "Allow auth insert blog comments" ON public.blog_comments FOR INSERT WITH CHECK (auth.uid() = author_id);

DROP POLICY IF EXISTS "Allow update own blog comments or staff" ON public.blog_comments;
CREATE POLICY "Allow update own blog comments or staff" ON public.blog_comments FOR UPDATE USING (auth.uid() = author_id OR public.is_staff(auth.uid()));

DROP POLICY IF EXISTS "Allow delete own blog comments or staff" ON public.blog_comments;
CREATE POLICY "Allow delete own blog comments or staff" ON public.blog_comments FOR DELETE USING (auth.uid() = author_id OR public.is_staff(auth.uid()));

-- 3. Blog comment tree function
CREATE OR REPLACE FUNCTION public.get_blog_comment_tree(blog_id_param UUID)
RETURNS TABLE (
    id UUID, blog_id UUID, parent_id UUID, author_id UUID,
    content TEXT, upvotes INTEGER, is_deleted BOOLEAN, created_at TIMESTAMPTZ,
    depth INTEGER, author_name VARCHAR, author_avatar TEXT
) AS $$
BEGIN
  RETURN QUERY
  WITH RECURSIVE comment_tree AS (
    SELECT c.id, c.blog_id, c.parent_id, c.author_id, c.content, c.upvotes, c.is_deleted, c.created_at, 0 AS depth
    FROM public.blog_comments c WHERE c.blog_id = blog_id_param AND c.parent_id IS NULL
    UNION ALL
    SELECT c.id, c.blog_id, c.parent_id, c.author_id, c.content, c.upvotes, c.is_deleted, c.created_at, ct.depth + 1 AS depth
    FROM public.blog_comments c JOIN comment_tree ct ON c.parent_id = ct.id WHERE ct.depth < 1
  )
  SELECT ct.id, ct.blog_id, ct.parent_id, ct.author_id, ct.content, ct.upvotes, ct.is_deleted, ct.created_at, ct.depth,
    COALESCE(u.name, 'Deleted User')::VARCHAR AS author_name, u.avatar_url AS author_avatar
  FROM comment_tree ct LEFT JOIN public.users u ON ct.author_id = u.id
  ORDER BY ct.depth ASC, ct.created_at ASC;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 4. Admin creation function
CREATE OR REPLACE FUNCTION public.create_admin_account(new_admin_id TEXT, new_password TEXT)
RETURNS BOOLEAN AS $$
DECLARE
  new_user_id UUID := gen_random_uuid();
  mock_email TEXT := lower(trim(new_admin_id)) || '@devsync-admin.local';
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.users WHERE id = auth.uid() AND role = 'admin') THEN
    RAISE EXCEPTION 'Unauthorized: Only admins can register new admin accounts.';
  END IF;
  IF EXISTS (SELECT 1 FROM auth.users WHERE email = mock_email) THEN
    RAISE EXCEPTION 'Admin ID already exists.';
  END IF;
  INSERT INTO auth.users (id, instance_id, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, aud, role, created_at, updated_at)
  VALUES (new_user_id, '00000000-0000-0000-0000-000000000000'::uuid, mock_email,
    crypt(new_password, gen_salt('bf')), now(),
    '{"provider":"email","providers":["email"]}'::jsonb,
    json_build_object('name', upper(trim(new_admin_id)), 'batch', 'Admin')::jsonb,
    'authenticated', 'authenticated', now(), now());
  UPDATE public.users SET role = 'admin', batch = 'Admin', reputation = 1000 WHERE id = new_user_id;
  RETURN TRUE;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

REVOKE ALL ON FUNCTION public.create_admin_account(TEXT, TEXT) FROM public;
GRANT EXECUTE ON FUNCTION public.create_admin_account(TEXT, TEXT) TO authenticated;

-- 5. Seed main admin account (idempotent)
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM auth.users WHERE email = 'aabir@devsync-admin.local') THEN
    INSERT INTO auth.users (id, instance_id, email, encrypted_password, email_confirmed_at, raw_app_meta_data, raw_user_meta_data, aud, role, created_at, updated_at)
    VALUES ('aab1aab1-aab1-aab1-aab1-aab1aab1aab1'::uuid, '00000000-0000-0000-0000-000000000000'::uuid,
      'aabir@devsync-admin.local', crypt('CHANGE_ME_BEFORE_RUNNING', gen_salt('bf')), now(),
      '{"provider":"email","providers":["email"]}'::jsonb, '{"name":"AABIR","batch":"Admin"}'::jsonb,
      'authenticated', 'authenticated', now(), now());
  END IF;
END $$;

UPDATE public.users SET role = 'admin', batch = 'Admin', reputation = 1000
WHERE id = 'aab1aab1-aab1-aab1-aab1-aab1aab1aab1'::uuid;

-- 6. Upvote blog comment function
CREATE OR REPLACE FUNCTION public.upvote_blog_comment(comment_id_param UUID, score_offset INTEGER)
RETURNS INTEGER AS $$
DECLARE new_score INTEGER;
BEGIN
  UPDATE public.blog_comments SET upvotes = upvotes + score_offset WHERE id = comment_id_param RETURNING upvotes INTO new_score;
  RETURN new_score;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

REVOKE ALL ON FUNCTION public.upvote_blog_comment(UUID, INTEGER) FROM public;
GRANT EXECUTE ON FUNCTION public.upvote_blog_comment(UUID, INTEGER) TO authenticated;

-- ============================================================
-- DONE! All Phase 2 schema changes applied.
-- ============================================================
