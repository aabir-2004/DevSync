-- DIAGNOSTIC: Run this in Supabase SQL Editor to check the state
-- Copy the output and share it with me
-- ============================================================

-- 1. Check if admin exists in auth.users
SELECT id, email, role, created_at 
FROM auth.users 
WHERE email = 'aabir@devsync-admin.local';

-- 2. Check if identity exists
SELECT id, user_id, provider, provider_id, created_at 
FROM auth.identities 
WHERE provider_id = 'aab1aab1-aab1-aab1-aab1-aab1aab1aab1'
   OR user_id = 'aab1aab1-aab1-aab1-aab1-aab1aab1aab1'::uuid;

-- 3. Check if public.users row exists
SELECT id, email, name, role, batch 
FROM public.users 
WHERE id = 'aab1aab1-aab1-aab1-aab1-aab1aab1aab1'::uuid;

-- 4. Check if required functions exist
SELECT routine_name, routine_schema 
FROM information_schema.routines 
WHERE routine_schema = 'public' 
  AND routine_name IN ('is_staff', 'is_admin', 'handle_new_user', 'get_blog_comment_tree', 'create_admin_account', 'upvote_blog_comment');

-- 5. Check all tables in public schema
SELECT tablename FROM pg_tables WHERE schemaname = 'public' ORDER BY tablename;

-- 6. Reload PostgREST schema cache (this often fixes "Database error querying schema")
NOTIFY pgrst, 'reload schema';
