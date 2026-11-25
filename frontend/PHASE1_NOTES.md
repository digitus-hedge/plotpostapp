# PlotPost Phase 1: screens connected to the backend

Date: 23 Nov 2026. Flutter only. **No backend changes** (the report endpoint already existed).

## 1. How to install

1. Commit or back up your Flutter project first.
2. Copy the zip's `lib/` folder and `pubspec.yaml` over `plotpost/frontend` (same paths).
   Two files are new: `lib/services/saved_posts_store.dart` and `lib/widgets/login_prompt.dart`.
3. Run `flutter pub get`, then `flutter analyze`. Send me everything it reports.
4. Backend: nothing to change. Start it as usual (`npm run dev`).
5. Run the app on your phone:
   `flutter run --dart-define=API_BASE_URL=http://<your-PC-IP>:5000/api`

## 2. What changed

| File | Change |
|---|---|
| `services/api_service.dart` | `getPosts(page, filters)` returns posts + hasMore + total. New: `getPost`, `getPostsByIds`, comments, report, like, saved posts, notifications, chats, enquiries. Screens no longer call ApiClient directly. |
| `services/saved_posts_store.dart` (new) | Saved posts in one place. Logged in: `/users/saved`. Guests: kept on the phone. After login, phone saves are imported once, and the phone copy is cleared only if that worked. |
| `widgets/login_prompt.dart` (new) | The "Log in to contact the seller" sheet. It opens your login or sign-up screen and comes back afterwards. |
| `models/property_post.dart` | Reads `_id` or `id`, and short post summaries (`image`). Also reads `video` and `sellerName`. Missing fields never crash. |
| `models/enquiry.dart` | Now the server's enquiry. The "Stored in memory for now" comment is gone. |
| `screens/notifications_screen.dart` | Loaded from GET `/notifications`, 20 at a time as you scroll. Tapping one opens the post. Follow back and Reply work. After loading, the list is marked seen. Spinner, empty state, and errors with Retry. |
| `screens/messages_screen.dart` | Loaded from GET `/chats`: name, last message ("You: …"), time and unread number. Refreshes every 15 s. **The fake people tray (Ravi K., Prime P.…) is removed.** |
| `screens/chat_screen.dart` | Fixed message parsing (`fromMe`/`sentAt`). Chats open with `{userId, postId}`. Marked read when opened. New messages are checked every 4 s. A failed send keeps your text and shows the error. "Active 2h ago" is removed. |
| `screens/inquiries_screen.dart` | A Received / Sent switch. Received uses `/enquiries/received`, with the filters on the server, paging and the real total. Sent uses `/enquiries/my`. Opening one, Call, Reply or Copy marks it read. The property bar fetches the full post. Reply (chat) shows only when the buyer has an account. |
| `screens/browse_screen.dart` | The feed loads 10 at a time from the server, with a small loader at the bottom, and stops when there's no more. Platform tabs, locality chips, the location sheet, the Filter screen and Search (0.4 s after typing) all go to the server and start again at page 1. Pull to refresh is real. Saves go through the store. The in-memory `_enquiries` is gone. |
| `screens/filter_screen.dart` | Remembers price, video and bedrooms. The price slider's ends mean "no limit", and the default is the full range. |
| `screens/saved_screen.dart` | Real pull to refresh, plus an error with Retry. |
| `screens/show_interest_screen.dart` | Login first, then the form, filled in from your account. Real errors from POST `/enquiries`. Success shows only when it worked. The preview note is removed. The message is still copied into Messages after success. |
| `screens/auth_form_screen.dart` | New `returnOnSuccess` mode, used by the login prompt. |
| `screens/property_details_screen.dart` | New helpers `openPostDetails` and `openPostById`, so the full post opens from any list with the real Save button. |
| `widgets/report_post_modal.dart` | Login first. Sends `{reason, details}` to POST `/posts/:id/report`. Shows "Thanks, we'll review this listing", or the error inside the sheet. |
| `widgets/comments_modal_sheet.dart` | Uses GET `/comments` and POST `/comment` only, with no fallbacks. Login is needed to post. A comment appears only after the server saved it. |
| `widgets/property_post_card.dart` | Likes go through ApiService, need login, and go back if the server says no. |
| `pubspec.yaml` | Adds `http_parser` (already imported by `api_client.dart`). |

## 3. Small decisions

- **Show Interest** needs login (as in your task list). The backend still accepts guests, so nothing changed there.
- **Locality** starts as "All Kozhikode". Tap a chip to filter, and tap it again to clear. The location sheet has an "All Kozhikode" choice.
- **Price filter** applies to sale prices only. Rents are per month, so lakhs don't fit.
- **Notifications:** the backend has no "mark one as read". Opening the list marks everything up to now as seen, and new rows stay highlighted while the screen is open.

## 4. Test with two accounts

Use two phones, or an emulator and a phone. A = seller, B = buyer.

1. **A:** log in and post a listing.
2. **B, as a guest:** scroll the home feed past 10 posts. You should see a small loader, then more posts. (You need more than 10 posts in the database.)
3. **B, as a guest:** save A's post. The Saved tab shows it.
4. **B:** tap Show interest. The "Log in to contact the seller" sheet appears. Log in. The form opens with your details filled in. Send it and you should see the success screen. Open the Saved tab: the post is still there, now saved on the account.
5. **B:** like A's post, comment on it, and report it. You should see "Thanks, we'll review this listing". On the PC, `node scripts/listReports.js` lists the report.
6. **A:** the bell shows the like, the comment and the inquiry. Tapping one opens the post. Reply opens Buyer Inquiries, where the new one has a NEW label. Tap Call or Reply and the label goes away.
7. **A:** Messages shows B with an unread number. Open the chat and reply. **B** sees the reply within about 4 s.
8. **Filters:** Filter → Villa → Apply. The results come from the server. Pull to refresh. Tap a locality chip, then tap it again.
9. **Errors:** stop the backend, then pull to refresh or open Notifications. You should see the error and a Retry button. Start the backend again and tap Retry.

## 5. Still missing, or left for later

- **Not in the backend:** a per-notification read, and online or last-seen status in chat.
- **Called by this Flutter copy but not in the backend** (outside Phase 1):
  - `/auth/verify-email` and `/auth/resend-verification` don't exist.
  - PATCH `/users/settings`: the backend expects `settings` inside PUT `/users/profile`.
  - DELETE `/users/account`: the backend route is DELETE `/users/me`.
  - The profile field `designation`: the backend calls it `profession`.
  - **Effect:** the Settings switches, Delete Account and Role don't save.
- `/auth/refresh` and `/auth/logout` are also missing, but they do no harm now. New logins get no refresh token, so the app just logs out on a 401. (This corrects my plan: a login that ended on another device *is* noticed.)
- **Fake bits still in the app:**
  - hard-coded followed sellers on the Following tab
  - the red dot on the bell is always on
  - "Use current GPS location" just picks Nadakkavu
  - comment hearts are counted only on the phone
  - the Help Center support chat stays on the phone
  - `services/post_service.dart` is unused
- **Backend:** `app.js` is a leftover without `/api/notifications`. `server.js` is what runs. I didn't touch either.

## 6. What I could check here

I can't download Flutter here, so the code hasn't been compiled. I checked:
- bracket balance on every changed file
- that every ApiService and saved-store method called exists
- every route, body and field name against the backend's routes, validators and controllers

`flutter analyze` on your PC is the real check.
