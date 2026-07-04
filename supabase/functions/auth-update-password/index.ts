import { serve } from 'https://deno.land/std@0.177.0/http/server.ts'
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2.39.0'
import { handleCors, corsResponse } from '../_cors.ts'

const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? ''
const supabaseServiceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? ''

const PASSWORD_MIN_LENGTH = 8
const PASSWORD_MAX_LENGTH = 128

interface UpdatePasswordPayload {
  uid: string
  newPassword: string
  nonce: string
  timestamp: number
}

function validatePayload(payload: UpdatePasswordPayload): string | null {
  const { uid, newPassword, nonce, timestamp } = payload

  if (!uid || !newPassword || !nonce || !timestamp) {
    return 'Missing required fields'
  }

  const now = Date.now()
  if (Math.abs(now - timestamp) > 300000) {
    return 'Request expired. Please try again.'
  }

  if (typeof nonce !== 'string' || nonce.length < 16 || nonce.length > 64) {
    return 'Invalid nonce'
  }

  if (typeof uid !== 'string' || uid.length > 128) {
    return 'Invalid user ID'
  }

  if (newPassword.length < PASSWORD_MIN_LENGTH || newPassword.length > PASSWORD_MAX_LENGTH) {
    return `Password must be between ${PASSWORD_MIN_LENGTH} and ${PASSWORD_MAX_LENGTH} characters`
  }

  if (!/[A-Za-z]/.test(newPassword) || !/[0-9]/.test(newPassword)) {
    return 'Password must contain at least one letter and one number'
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

  const authHeader = req.headers.get('Authorization')
  if (!authHeader || !authHeader.startsWith('Bearer ')) {
    return corsResponse(JSON.stringify({ error: 'Missing or invalid authorization' }), {
      status: 401,
      headers: { 'Content-Type': 'application/json' },
    }, origin)
  }

  try {
    const payload: UpdatePasswordPayload = await req.json()

    const validationError = validatePayload(payload)
    if (validationError) {
      return corsResponse(JSON.stringify({ error: validationError }), {
        status: 400,
        headers: { 'Content-Type': 'application/json' },
      }, origin)
    }

    const supabase = createClient(supabaseUrl, supabaseServiceKey)

    const { data: userData, error: userError } = await supabase.auth.admin.getUserById(
      payload.uid,
    )

    if (userError || !userData.user) {
      return corsResponse(JSON.stringify({ error: 'User not found' }), {
        status: 404,
        headers: { 'Content-Type': 'application/json' },
      }, origin)
    }

    const { error: updateError } = await supabase.auth.admin.updateUserById(
      payload.uid,
      { password: payload.newPassword },
    )

    if (updateError) {
      return corsResponse(JSON.stringify({ error: updateError.message }), {
        status: 400,
        headers: { 'Content-Type': 'application/json' },
      }, origin)
    }

    return corsResponse(
      JSON.stringify({ success: true, message: 'Password updated successfully' }),
      {
        status: 200,
        headers: { 'Content-Type': 'application/json' },
      },
      origin,
    )
  } catch (err) {
    console.error('Update password error:', err)
    return corsResponse(JSON.stringify({ error: 'Internal server error' }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    }, origin)
  }
})
