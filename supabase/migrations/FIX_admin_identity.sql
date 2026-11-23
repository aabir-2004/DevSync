-- FIX: Create missing auth.identities record for admin account
-- Run this in Supabase SQL Editor
-- ============================================================

-- Step 1: Ensure the auth.users row exists
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM auth.users WHERE email = 'aabir@devsync-admin.local') THEN
    INSERT INTO auth.users (
      id, instance_id, email, encrypted_password, email_confirmed_at,
      raw_app_meta_data, raw_user_meta_data, aud, role, created_at, updated_at
    ) VALUES (
      'aab1aab1-aab1-aab1-aab1-aab1aab1aab1'::uuid,
      '00000000-0000-0000-0000-000000000000'::uuid,
      'aabir@devsync-admin.local',
      crypt('CHANGE_ME_BEFORE_RUNNING', gen_salt('bf')),
      now(),
      '{"provider":"email","providers":["email"]}'::jsonb,
      '{"name":"AABIR","batch":"Admin"}'::jsonb,
      'authenticated',
      'authenticated',
      now(),
      now()
    );
  END IF;
END $$;

-- Step 2: Create the auth.identities record (THIS IS THE MISSING PIECE)
-- Supabase's signInWithPassword requires an identity row to verify credentials.
INSERT INTO auth.identities (
  id,
  user_id,
  identity_data,
  provider,
  provider_id,
  last_sign_in_at,
  created_at,
  updated_at
) VALUES (
  'aab1aab1-aab1-aab1-aab1-aab1aab1aab1',
  'aab1aab1-aab1-aab1-aab1-aab1aab1aab1'::uuid,
  jsonb_build_object(
    'sub', 'aab1aab1-aab1-aab1-aab1-aab1aab1aab1',
    'email', 'aabir@devsync-admin.local',
    'email_verified', true,
    'phone_verified', false
  ),
  'email',
  'aab1aab1-aab1-aab1-aab1-aab1aab1aab1',
  now(),
  now(),
  now()
)
ON CONFLICT (provider, provider_id) DO NOTHING;

-- Step 3: Ensure the public.users row has admin role
UPDATE public.users
SET role = 'admin', batch = 'Admin', reputation = 1000
WHERE id = 'aab1aab1-aab1-aab1-aab1-aab1aab1aab1'::uuid;
