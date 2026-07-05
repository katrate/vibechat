/// App-wide constants for Vibe Space.
library;

/// Available sticker names — shown in the sticker drawer panel.
const kVibeStickers = [
  'Skibidi', 'Rizz', 'Rizzler', 'Gyatt', 'Sigma', 'Fanum Tax', 'Aura', 'Ohio', 
  'Mog', 'Glaze', 'Dog Water', 'Ate', 'Slay', 'Sheesh', "Bussin'", 'Amped', 
  'Flex', 'Drip', 'Bop', 'GOAT', 'Hits Different', 'Delulu', 'Cap', 'No Cap', 
  'Yapping', 'Sus', 'L', 'Ick', 'Cringe', 'Simp', 'Ghosting', 'Salty', 
  'Pookie', 'Twin', "It's Giving", 'Aesthetic', 'Bae', 'Vibe Check', 'Tea', 
  'Main Character Energy', 'Savage', 'Mood', 'Bet', 'Yeet', 'Stan', 'Read', 
  'W', 'Receipts', 'Shook', 'Serving', 'Lowkey', 'Highkey', 'Spilling',
  'Clock it'
];

/// Available avatar emojis for quick-select in profile settings.
const kAvatarOptions = [
  '👾', '🦋', '🍄', '🐉', '🪐', '🔥', '🎧', '🦄',
  '👑', '🎮', '💅', '✨', '🌟', '⚡', '🔮', '👽',
  '😼', '🦖', '🍟', '🍒',
];

/// Default avatar when no avatar is set.
const kDefaultAvatar = '👾';

/// Default bio for new users.
const kDefaultBio = 'A new resident of Vibe Space! ⚡ fr fr.';

/// Placeholder contact name shown when a user has no friends yet.
const kPlaceholderContactName = 'No Friends Yet 🪐';

/// Polling interval for Supabase sync (matches Android 2000ms).
const kSyncIntervalMs = 2000;

/// Max voice recording duration in seconds.
const kMaxRecordDurationSec = 120;

/// Supabase table names.
const kTableUsers = 'vibe_users';
const kTableFriends = 'vibe_friends';
const kTableMessages = 'vibe_messages';
const kTableChatGroups = 'vibe_chat_groups';
const kTableGroupMembers = 'vibe_group_members';
const kTableGroupMessageStatus = 'vibe_group_message_status';
const kTableStatuses = 'vibe_statuses';
const kTableStatusViews = 'vibe_status_views';
const kTableMessageReactions = 'vibe_message_reactions';

