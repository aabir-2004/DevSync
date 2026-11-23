-- PART 1: Run this first — Tables, columns, and indexes only
-- ============================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- Add columns
ALTER TABLE public.users ADD COLUMN IF NOT EXISTS alert_ignore_date TIMESTAMPTZ;
ALTER TABLE public.forum_threads ADD COLUMN IF NOT EXISTS blog_id UUID REFERENCES public.blog_posts(id) ON DELETE CASCADE;

-- Migrate resource categories
UPDATE public.resources SET category = 'pdf' WHERE category NOT IN ('pdf', 'code_file', 'sheet', 'dsa_link', 'link');
ALTER TABLE public.resources DROP CONSTRAINT IF EXISTS resources_category_check;
ALTER TABLE public.resources ADD CONSTRAINT resources_category_check 
  CHECK (category IN ('pdf', 'code_file', 'sheet', 'dsa_link', 'link'));

-- Bookmarks table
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

-- Blog comments table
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

-- Avatars bucket
INSERT INTO storage.buckets (id, name, public) VALUES ('avatars', 'avatars', true) ON CONFLICT (id) DO NOTHING;
