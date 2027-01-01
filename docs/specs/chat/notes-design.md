# Messenger-Style Notes Design (`chat-service` & `MobileApp`)

## 1. Overview
**Notes (Ghi chú)** lets signed-in users post a lightweight 24-hour status bubble (up to **60 Unicode characters** of text/emoji and/or an animated **GIF** from LocCoc's local Preset GIF Library, with **no music/audio**) displayed in a horizontal bar at the top of `ChatInboxScreen`. Friends interact exclusively via **Reply-to-DM**, sending a 1-1 direct message containing an immutable quote snapshot of the note.

## 2. Database Schema (`chat` PostgreSQL DB)
Migration `1795950000000-CreateNotesAndNoteAttachment.ts`:
- Table `notes`:
  - `id uuid PRIMARY KEY`
  - `user_id uuid NOT NULL UNIQUE` — enforces at most **1 active note per user**; posting a new note overwrites via `ON CONFLICT (user_id) DO UPDATE`.
  - `content varchar(60) NULL` — trimmed Unicode text (`1..60` code points when present).
  - `gif_url varchar(500) NULL` — canonical local preset path `/chat/gifs/<id>.gif`.
  - `CHECK (content IS NOT NULL OR gif_url IS NOT NULL)`
  - `created_at timestamptz NOT NULL`
  - `expires_at timestamptz NOT NULL` (`created_at + interval '24 hours'`)
  - Index `idx_notes_expires_created ON notes (expires_at DESC, created_at DESC)`
- Table `messages`:
  - `ALTER TABLE messages ADD COLUMN note_attachment jsonb NULL` — stores `{ noteId, authorId, content, gifUrl, createdAt }` at reply time so quoted context survives note expiration or overwrite.

## 3. Preset GIF Library (`chat-service/public/gifs/`)
- Stored locally inside `chat-service/public/gifs/` (`catalog.json` + 18 animated `.gif` files, zero third-party API keys or external requests).
- Each item exposes `{ id, title, url, tags }` with both Vietnamese (accented & unaccented matching) and English keywords.
- Static asset endpoint `GET /chat/gifs/:file` serves allowlisted `.gif` files (`image/gif`, `Cache-Control: public, max-age=86400`, `X-Content-Type-Options: nosniff`) publicly through both API Gateways so Flutter `Image.network` renders animated GIFs across mobile and desktop.

## 4. Backend Endpoints (`chat-service`)
- `PUT /chat/notes/me`: Upserts caller's note (`content <= 60` Unicode code points and/or allowlisted preset `gifUrl`), sets `expires_at = created_at + 24h`, and emits `note:updated` over Socket.IO `/chat` to online friends.
- `GET /chat/notes`: Resolves caller + active unblocked friends via `GET /users/me/feed-audience`, queries `notes WHERE user_id = ANY($1) AND expires_at > now() ORDER BY created_at DESC`, and returns `{ myNote, items }`.
- `DELETE /chat/notes/me`: Deletes caller's note (`204 No Content`) and emits `note:deleted` to online friends.
- `GET /chat/notes/gifs?q=`: Filters the local Preset GIF Library by `title` and `tags` (accent-insensitive Vietnamese + English).
- `POST /chat/notes/:id/replies`: Verifies target note exists, `expires_at > now()`, belongs to a friend (`ChatPolicy.profile`), enforces message rate limits and `(sender_id, client_message_id)` idempotency, opens/reuses the 1-1 conversation (`openDirect`), inserts the reply message with `note_attachment`, and broadcasts `message:new` + `conversation:updated`.

## 5. Mobile & Desktop Responsive UI (`MobileApp`)
- **Notes Bar (`notes_bar.dart`)**: Placed at the top of `ChatInboxScreen` (`ListView.horizontal` with touch + mouse drag support). Item 0 is always the current user's avatar (`"Ghi chú của bạn"` + `+` badge or active bubble); subsequent items show friends' avatars topped with Messenger-style thought bubbles (text/emoji +/or animated GIF thumbnail).
- **Composer Modal (`note_modals.dart`)**: Live bubble preview, `0/60` character counter, quick Emoji bar, searchable Preset GIF grid (filtering locally by `title` & `tags` as well as via `GET /chat/notes/gifs`), **Đăng** button, and **Xóa ghi chú** button.
- **View & Reply Modal (`note_modals.dart`) + Quoted Chat Bubble (`chat_screens.dart`)**: Displays full note text/GIF + remaining hours and a quick DM composer that dispatches `POST /chat/notes/:id/replies` and renders quoted note cards inside `ChatDetailScreen`.
