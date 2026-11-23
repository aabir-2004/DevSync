-- CLEANUP: Remove broken manually-created admin from auth tables
-- Run this FIRST in Supabase SQL Editor
-- ============================================================

-- Delete identity records
DELETE FROM auth.identities 
WHERE user_id = 'aab1aab1-aab1-aab1-aab1-aab1aab1aab1'::uuid;

-- Delete the auth.users record  
DELETE FROM auth.users 
WHERE id = 'aab1aab1-aab1-aab1-aab1-aab1aab1aab1'::uuid;

-- Delete the public.users record (will be recreated properly)
DELETE FROM public.users 
WHERE id = 'aab1aab1-aab1-aab1-aab1-aab1aab1aab1'::uuid;

-- Verify cleanup
SELECT 'auth.users' as tbl, count(*) FROM auth.users WHERE email = 'aabir@devsync-admin.local'
UNION ALL
SELECT 'auth.identities', count(*) FROM auth.identities WHERE user_id = 'aab1aab1-aab1-aab1-aab1-aab1aab1aab1'::uuid
UNION ALL
SELECT 'public.users', count(*) FROM public.users WHERE id = 'aab1aab1-aab1-aab1-aab1-aab1aab1aab1'::uuid;

-- Reload schema cache
NOTIFY pgrst, 'reload schema';
