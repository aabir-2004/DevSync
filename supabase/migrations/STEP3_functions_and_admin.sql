-- PART 3: Run this last — Functions and Admin Seed
-- ============================================================

-- Blog comment tree function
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

-- Admin creation function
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

-- Upvote blog comment function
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

-- Seed main admin (AABIR) — idempotent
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

-- Ensure admin role on the public.users row
UPDATE public.users SET role = 'admin', batch = 'Admin', reputation = 1000
WHERE id = 'aab1aab1-aab1-aab1-aab1-aab1aab1aab1'::uuid;
