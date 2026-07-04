import { serve } from 'https://deno.land/std@0.177.0/http/server.ts'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.39.0'

const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? ''
const supabaseServiceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''

interface NotifyPayload {
  mentioned_uids: string[]
  sender_name: string
}

serve(async (req) => {
  if (req.method !== 'POST') {
    return new Response(JSON.stringify({ error: 'Method not allowed' }), { status: 405 })
  }

  try {
    const payload: NotifyPayload = await req.json()
    const supabase = createClient(supabaseUrl, supabaseServiceKey)

    // For now, insert notification messages into vibe_messages
    // as system DM-like notifications. A full push notification
    // system (FCM/APNs) would be added later.
    for (const uid of payload.mentioned_uids) {
      await supabase.from('vibe_messages').insert({
        sender_uid: 'system',
        sender_name: 'Vibe Space',
        receiver_uid: uid,
        type: 'TEXT',
        text: `${payload.sender_name} mentioned you in their status! 📸`,
        status: 'delivered',
      })
    }

    return new Response(JSON.stringify({ success: true }), {
      status: 200,
      headers: { 'Content-Type': 'application/json' },
    })
  } catch (err) {
    console.error('Status notify error:', err)
    return new Response(JSON.stringify({ error: 'Internal server error' }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    })
  }
})
