-- ═══════════════════════════════════════════════════════════════════════════
-- CLEANUP: Remove vibe_group_message_status table (tick system)
-- Run this in your Supabase SQL Editor (Dashboard → SQL Editor)
-- ═══════════════════════════════════════════════════════════════════════════

-- 1. Drop RLS policies for vibe_group_message_status
DROP POLICY IF EXISTS "Group members can view message status" ON vibe_group_message_status;
DROP POLICY IF EXISTS "Users can upsert their own read status" ON vibe_group_message_status;
DROP POLICY IF EXISTS "Users can update their own read status" ON vibe_group_message_status;

-- 2. Drop indexes
DROP INDEX IF EXISTS idx_group_message_status_message_id;

-- 3. Drop the table itself (this also removes all its data)
DROP TABLE IF EXISTS vibe_group_message_status CASCADE;

-- (Optional) Remove the Realtime publication if you added it via dashboard.
-- If you added 'vibe_group_message_status' to the supabase_realtime publication
-- in the Dashboard → Database → Replication page, you can remove it there manually.
-- There's no SQL command to remove a single table from the publication easily.
