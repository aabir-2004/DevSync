-- PART 2: Run this second — ALL RLS Policies (idempotent)
-- ============================================================

-- Bookmarks policies
DROP POLICY IF EXISTS "Allow read own bookmarks" ON public.bookmarks;
CREATE POLICY "Allow read own bookmarks" ON public.bookmarks FOR SELECT USING (auth.uid() = user_id);

DROP POLICY IF EXISTS "Allow insert own bookmarks" ON public.bookmarks;
CREATE POLICY "Allow insert own bookmarks" ON public.bookmarks FOR INSERT WITH CHECK (auth.uid() = user_id);

DROP POLICY IF EXISTS "Allow delete own bookmarks" ON public.bookmarks;
CREATE POLICY "Allow delete own bookmarks" ON public.bookmarks FOR DELETE USING (auth.uid() = user_id);

-- Blog comments policies
DROP POLICY IF EXISTS "Allow public read blog comments" ON public.blog_comments;
CREATE POLICY "Allow public read blog comments" ON public.blog_comments FOR SELECT USING (true);

DROP POLICY IF EXISTS "Allow auth insert blog comments" ON public.blog_comments;
CREATE POLICY "Allow auth insert blog comments" ON public.blog_comments FOR INSERT WITH CHECK (auth.uid() = author_id);

DROP POLICY IF EXISTS "Allow update own blog comments or staff" ON public.blog_comments;
CREATE POLICY "Allow update own blog comments or staff" ON public.blog_comments FOR UPDATE USING (auth.uid() = author_id OR public.is_staff(auth.uid()));

DROP POLICY IF EXISTS "Allow delete own blog comments or staff" ON public.blog_comments;
CREATE POLICY "Allow delete own blog comments or staff" ON public.blog_comments FOR DELETE USING (auth.uid() = author_id OR public.is_staff(auth.uid()));

-- Avatar storage policies
DROP POLICY IF EXISTS "Allow public read of avatars" ON storage.objects;
CREATE POLICY "Allow public read of avatars" ON storage.objects FOR SELECT USING (bucket_id = 'avatars');

DROP POLICY IF EXISTS "Allow auth users to upload avatars" ON storage.objects;
CREATE POLICY "Allow auth users to upload avatars" ON storage.objects FOR INSERT TO authenticated WITH CHECK (bucket_id = 'avatars');

DROP POLICY IF EXISTS "Allow users to update own avatars" ON storage.objects;
CREATE POLICY "Allow users to update own avatars" ON storage.objects FOR UPDATE TO authenticated USING (bucket_id = 'avatars');

DROP POLICY IF EXISTS "Allow users to delete own avatars" ON storage.objects;
CREATE POLICY "Allow users to delete own avatars" ON storage.objects FOR DELETE TO authenticated USING (bucket_id = 'avatars');
