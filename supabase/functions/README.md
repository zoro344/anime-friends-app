# Supabase Edge Functions

## AniList profile verification

Anime Friends currently supports linking an AniList account through a
temporary verification line placed in the user's public AniList profile bio.

Active functions:

- `provider-link-anilist-challenge`
  - Requires a valid Supabase user session.
  - Generates a cryptographically random, short-lived challenge.
  - Stores only the SHA-256 hash of the challenge.
  - Challenge expiry is 15 minutes.

- `provider-link-anilist-verify`
  - Requires a valid Supabase user session.
  - Looks up the public AniList profile through the AniList GraphQL API.
  - Requires the exact challenge line in the profile bio.
  - Calls the service-role-only database function to atomically link the
    verified identity and consume the challenge.

Required Edge Function environment:

- `SUPABASE_URL`
- `SUPABASE_ANON_KEY`
- `SUPABASE_SERVICE_ROLE_KEY`

The service-role key must remain server-side. Never add it to Flutter,
Android build variables, the repository, or the APK.

## Deployment status

These files are source code only. The Edge Functions have not been confirmed
as deployed, and the local migrations have not been confirmed as applied
to Supabase. Apply the migrations and deploy the two active functions before
relying on profile linking in the live app.

MyAnimeList and Simkl linking are not implemented yet.
