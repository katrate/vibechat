import { serve } from 'https://deno.land/std@0.177.0/http/server.ts'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.39.0'
import { handleCors, corsResponse } from '../_cors.ts'

const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? ''
const supabaseServiceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''

interface SignInPayload {
  email: string
  password: string
  nonce: string
  timestamp: number
}

function validatePayload(payload: SignInPayload): string | null {
  const { email, password, nonce, timestamp } = payload

  if (!email || !password || !nonce || !timestamp) {
    return 'Missing required fields'
  }

  const now = Date.now()
  if (Math.abs(now - timestamp) > 300000) {
    return 'Request expired. Please try again.'
  }

  if (typeof nonce !== 'string' || nonce.length < 16 || nonce.length > 64) {
    return 'Invalid nonce'
  }

  if (typeof email !== 'string' || email.length > 254) {
    return 'Invalid email'
  }

  if (typeof password !== 'string' || password.length > 1024) {
    return 'Invalid password'
  }

  return null
}

serve(async (req) => {
  const origin = req.headers.get('Origin')

  const corsCheck = handleCors(req)
  if (corsCheck) return corsCheck

  if (req.method !== 'POST') {
    return corsResponse(JSON.stringify({ error: 'Method not allowed' }), {
      status: 405,
      headers: { 'Content-Type': 'application/json' },
    }, origin)
  }

  try {
    const payload: SignInPayload = await req.json()

    const validationError = validatePayload(payload)
    if (validationError) {
      return corsResponse(JSON.stringify({ error: validationError }), {
        status: 400,
        headers: { 'Content-Type': 'application/json' },
      }, origin)
    }

    const supabase = createClient(supabaseUrl, supabaseServiceKey)

    const { data, error } = await supabase.auth.signInWithPassword({
      email: payload.email,
      password: payload.password,
    })

    if (error) {
      return corsResponse(JSON.stringify({ error: 'Invalid email or password' }), {
        status: 401,
        headers: { 'Content-Type': 'application/json' },
      }, origin)
    }

    if (!data.user || !data.session) {
      return corsResponse(JSON.stringify({ error: 'Authentication failed' }), {
        status: 401,
        headers: { 'Content-Type': 'application/json' },
      }, origin)
    }

    // Prefer existing profile from vibe_users table (has latest bio/avatar/username)
    // over auth.user_metadata, so that in-app profile updates persist across sessions.
    const { data: existingProfile } = await supabase
      .from('vibe_users')
      .select('*')
      .eq('uid', data.user.id)
      .maybeSingle()

    const meta = data.user.userMetadata
    const user = {
      uid: data.user.id,
      username: existingProfile?.username ?? (meta?.['username'] as string) ?? payload.email.split('@').first,
      tag: existingProfile?.tag ?? (meta?.['tag'] as string) ?? '0000',
      email: existingProfile?.email ?? payload.email,
      avatar: existingProfile?.avatar ?? (meta?.['avatar'] as string) ?? '👾',
      bio: existingProfile?.bio ?? (meta?.['bio'] as string) ?? 'Active Vibing! ⚡ fr fr.',
    }

    // Only sync to vibe_users table for first-time sign-ins (no existing profile).
    // Existing profiles are updated exclusively via the Flutter profile settings screen.
    if (!existingProfile) {
      const { error: insertError } = await supabase
        .from('vibe_users')
        .insert({
          uid: user.uid,
          username: user.username,
          tag: user.tag,
          email: user.email,
          avatar: user.avatar,
          bio: user.bio,
        })

      if (insertError) {
        console.error('Failed to insert user profile on signin:', insertError)
      }
    }

    return corsResponse(
      JSON.stringify({
        user,
        session: {
          access_token: data.session.access_token,
          refresh_token: data.session.refresh_token,
          expires_at: data.session.expires_at,
        },
      }),
      {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      },
      origin,
    )
  } catch (err) {
    console.error('Auth signin error:', err)
    return corsResponse(JSON.stringify({ error: 'Internal server error' }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    }, origin)
  }
})
