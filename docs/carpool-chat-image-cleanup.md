# Carpool chat image cleanup

Hosted Supabase does not delete files when rows are removed from `storage.objects`. The Drop API deletes orphan objects in the private `carpool-chat-images` bucket through the Storage API.

Schedule a daily POST (Render Cron Job, or any scheduler):

```bash
curl -X POST "https://<drop-server>/internal/carpool-chat-images/cleanup" \
  -H "Authorization: Bearer $CARPOOL_CHAT_IMAGE_CRON_SECRET"
```

Placeholders only. Never commit a real secret.

Required env on the web service (`render.yaml`, `sync: false`):

- `SUPABASE_URL`
- `SUPABASE_SERVICE_ROLE_KEY`
- `CARPOOL_CHAT_IMAGE_CRON_SECRET`

If `CARPOOL_CHAT_IMAGE_CRON_SECRET` is empty, the route returns 503. A few calls per minute are allowed; extra calls return 429.

Apply `supabase/migrations/20261215120000_carpool_chat_images.sql` before deploying carpool-web (the client maps `carpool_chat_closed` / `carpool_chat_image_cap` from that migration).
