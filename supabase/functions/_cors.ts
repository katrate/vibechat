/// Dynamically allows any localhost origin (any port) plus known production origins.
const PRODUCTION_ORIGINS = [
  // Add your production domain here once deployed, e.g.:
  // 'https://your-app.vercel.app',
]

export function getCorsHeaders(origin: string | null): Record<string, string> {
  let allowedOrigin = origin ?? ''

  // For development, reflect any localhost origin back
  if (
    origin &&
    (origin.startsWith('http://localhost') ||
     origin.startsWith('https://localhost') ||
     origin.startsWith('http://127.0.0.1') ||
     PRODUCTION_ORIGINS.includes(origin))
  ) {
    allowedOrigin = origin
  } else {
    // Fall back to the first production origin or empty string
    allowedOrigin = PRODUCTION_ORIGINS[0] ?? ''
  }

  return {
    'Access-Control-Allow-Origin': allowedOrigin,
    'Access-Control-Allow-Methods': 'POST, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type, Authorization, x-client-info, apikey',
    'Access-Control-Max-Age': '86400',
  }
}

export function handleCors(req: Request): Response | null {
  if (req.method === 'OPTIONS') {
    const corsHeaders = getCorsHeaders(req.headers.get('Origin'))
    return new Response(null, {
      status: 204,
      headers: corsHeaders,
    })
  }
  return null
}

export function corsResponse(
  body: string,
  init: ResponseInit,
  origin: string | null,
): Response {
  return new Response(body, {
    ...init,
    headers: {
      ...init.headers,
      ...getCorsHeaders(origin),
    },
  })
}
