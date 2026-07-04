import { serve } from 'https://deno.land/std@0.177.0/http/server.ts'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.39.0'
import { handleCors, corsResponse } from '../_cors.ts'

const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? ''
const supabaseServiceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''

const PASSWORD_MIN_LENGTH = 8
const PASSWORD_MAX_LENGTH = 128
const USERNAME_MIN_LENGTH = 2
const USERNAME_MAX_LENGTH = 24
const TAG_REGEX = /^\d{4}$/
const EMAIL_REGEX = /^[^\s@]+@[^\s@]+\.[^\s@]+$/

interface SignUpPayload {
  email: string
  password: string
  username: string
  tag?: string
  nonce: string
  timestamp: number
}

function validatePayload(payload: SignUpPayload): string | null {
  const { email, password, username, tag, nonce, timestamp } = payload

  if (!email || !password || !username || !nonce || !timestamp) {
    return 'Missing required fields'
  }

  const now = Date.now()
  if (Math.abs(now - timestamp) > 300000) {
    return 'Request expired. Please try again.'
  }

  if (typeof nonce !== 'string' || nonce.length < 16 || nonce.length > 64) {
    return 'Invalid nonce'
  }

  if (!EMAIL_REGEX.test(email)) {
    return 'Invalid email format'
  }

  if (password.length < PASSWORD_MIN_LENGTH || password.length > PASSWORD_MAX_LENGTH) {
    return `Password must be between ${PASSWORD_MIN_LENGTH} and ${PASSWORD_MAX_LENGTH} characters`
  }

  if (!/[A-Za-z]/.test(password) || !/[0-9]/.test(password)) {
    return 'Password must contain at least one letter and one number'
  }

  if (username.length < USERNAME_MIN_LENGTH || username.length > USERNAME_MAX_LENGTH) {
    return `Username must be between ${USERNAME_MIN_LENGTH} and ${USERNAME_MAX_LENGTH} characters`
  }

  if (!/^[a-zA-Z0-9_]+$/.test(username)) {
    return 'Username can only contain letters, numbers, and underscores'
  }

  if (tag && !TAG_REGEX.test(tag)) {
    return 'Invalid tag format'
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
    const payload: SignUpPayload = await req.json()

    const validationError = validatePayload(payload)
    if (validationError) {
      return corsResponse(JSON.stringify({ error: validationError }), {
        status: 400,
        headers: { 'Content-Type': 'application/json' },
      }, origin)
    }

    const supabase = createClient(supabaseUrl, supabaseServiceKey, {
      auth: {
        autoRefreshToken: false,
        persistSession: false,
      },
    })

    const { data: existingUser } = await supabase
      .from('vibe_users')
      .select('uid')
      .eq('email', payload.email)
      .limit(1)
      .single()

    if (existingUser) {
      return corsResponse(JSON.stringify({ error: 'Email already registered' }), {
        status: 409,
        headers: { 'Content-Type': 'application/json' },
      }, origin)
    }

    const { data: authData, error: signUpError } = await supabase.auth.admin.createUser({
      email: payload.email,
      password: payload.password,
      email_confirm: true,
      user_metadata: {
        username: payload.username,
        tag: payload.tag || generateTag(),
        avatar: pickDefaultAvatar(),
        bio: 'A new resident of Vibe Space! ⚡ fr fr.',
      },
    })

    if (signUpError) {
      return corsResponse(JSON.stringify({ error: signUpError.message }), {
        status: 400,
        headers: { 'Content-Type': 'application/json' },
      }, origin)
    }

    if (!authData.user) {
      return corsResponse(JSON.stringify({ error: 'Failed to create user' }), {
        status: 500,
        headers: { 'Content-Type': 'application/json' },
      }, origin)
    }

    const meta = authData.user.user_metadata
    const user = {
      uid: authData.user.id,
      username: meta?.['username'] ?? payload.username,
      tag: meta?.['tag'] ?? payload.tag ?? '0000',
      email: payload.email,
      avatar: meta?.['avatar'] ?? '👾',
      bio: meta?.['bio'] ?? 'A new resident of Vibe Space! ⚡ fr fr.',
    }

    const { error: upsertError } = await supabase
      .from('vibe_users')
      .upsert({
        uid: user.uid,
        username: user.username,
        tag: user.tag,
        email: user.email,
        avatar: user.avatar,
        bio: user.bio,
      })

    if (upsertError) {
      console.error('Failed to upsert user profile:', upsertError)
    }

    const { data: sessionData, error: sessionError } = await supabase.auth.admin.generateLink({
      type: 'signup',
      email: payload.email,
      password: payload.password,
    })

    const { data: signInData, error: signInError } = await supabase.auth.signInWithPassword({
      email: payload.email,
      password: payload.password,
    })

    if (signInError || !signInData.session) {
      return corsResponse(JSON.stringify({ error: 'Account created. Please sign in.' }), {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ user, session: null, requiresSignIn: true }),
      }, origin)
    }

    return corsResponse(
      JSON.stringify({
        user,
        session: {
          access_token: signInData.session.access_token,
          refresh_token: signInData.session.refresh_token,
          expires_at: signInData.session.expires_at,
        },
      }),
      {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      },
      origin,
    )
  } catch (err) {
    console.error('Auth signup error:', err)
    return corsResponse(JSON.stringify({ error: 'Internal server error' }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    }, origin)
  }
})

function generateTag(): string {
  const chars = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ'
  let result = ''
  for (let i = 0; i < 4; i++) {
    result += chars[Math.floor(Math.random() * chars.length)]
  }
  return result
}

function pickDefaultAvatar(): string {
  const options = ['👾', '🦋', '🍄', '🐉', '🪐', '🔥', '🎧', '🦄']
  return options[Math.floor(Math.random() * options.length)]
}
