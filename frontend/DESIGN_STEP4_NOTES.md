# Design step 4: profiles, empty screens, Following and labels

Built on design steps 1–3. The zip holds **every file changed since the `lib` folder you sent**, so all four steps are included. There are no new packages and nothing changes on the server.

## My Profile (`screens/profile_screen.dart`)

- **No more fake numbers.** The made-up **4.9 rating** is gone, and so is the "PlotPost User" name shown before your account loaded.
- **The same stats as your public profile:** **Live listings · Sold / rented · Followers**. Buyers see these too, and the two profile types now match. The follower count comes from the server.
- **Inquiries** moved to its own row, "Inquiries from buyers · 3 ›", one tap away.
- **Your listings show as a two-column grid** (photo, price, type · area). The full card is one tap away.
- **With no listings yet:** "No listings yet" and a **Post your first property** button, instead of a blank tab.
- **Your role:** the profile now reads "profession", the name the server actually uses. It was reading "designation", which the server never sends.

## Seller profiles (`screens/seller_profile_screen.dart`)

- **Listings show as a two-column grid,** the same tiles as Explore. Live and Sold/Rented tabs as before, and you can still save from the tile.
- **Verified agent badge:** not added yet. It needs RERA agent verification (Phase 2 Step 3), which isn't built.

## Empty screens (`widgets/empty_state.dart`, new)

One shared style: an icon, a short title, one line saying what to do, and the button that does it.
- **Saved:** "Nothing saved yet" with a **Browse nearby** button, which goes back to Home.
- **My Listings:** "No listings yet" with **Post your first property**. A status with nothing in it says "Nothing here" instead.
- **Following:** "Nothing from sellers you follow yet", or "Log in to follow sellers" when you're logged out.

## Following is real now (`screens/browse_screen.dart`, `services/api_service.dart`)

- **The old Following tab was made up.** It started with three invented sellers already followed ("Ravi Kumar", "Prime Plots Kerala", "Calicut Homes") and showed those as suggestions when there were none. It also showed **every** post, because every post from the server is marked as "yours" in the app.
- **It now asks the server** for posts from the sellers you actually follow, plus your own. The server already had this (`feed=following`).
  - It loads the first time you open the tab, and again when you pull down, follow or unfollow someone, block someone, or log in.
- **"Sellers to follow"** only shows real suggestions, with a bigger follow button.

## Screen-reader labels

Every icon-only button in the app now has a label that screen readers read out: Back on 10 screens, Send message, Close, Clear search, and the new buttons from steps 1–4. Settings no longer shows "PlotPost User" when the name is empty either.

## Files

New: `lib/widgets/empty_state.dart`

Changed in this step:
- `lib/screens/profile_screen.dart`, `seller_profile_screen.dart`, `saved_screen.dart`, `my_listings_screen.dart`: as above
- `lib/screens/browse_screen.dart`: the real Following feed, and Browse nearby
- `lib/services/api_service.dart`: `FeedFilters(feed: 'following')`
- `lib/screens/account_settings_screen.dart`, `chat_screen.dart`, `edit_post_screen.dart`, `edit_profile_screen.dart`, `help_center_screen.dart`, `inquiries_screen.dart`, `messages_screen.dart`, `notifications_screen.dart`, `terms_privacy_screen.dart`, `lib/widgets/comments_modal_sheet.dart`: button labels

## Install and check

1. Extract `plotpost_design_step4_flutter.zip` into `frontend` and overwrite.
2. Run `flutter analyze` and send me what it reports. I still can't run Flutter here, so this is the first real compile of steps 1–4.
3. Run `flutter run` and check:
   - **My Profile:** no rating; Live / Sold-rented / Followers show; listings are a grid. On a new account, "Post your first property" opens New Post.
   - **Saved** with nothing saved: Browse nearby goes back to Home.
   - **Following:**
     - Logged out, it asks you to log in.
     - Logged in with no follows, it says so.
     - Follow a seller from their profile, come back and pull down: their posts appear.
   - **A seller's profile:** listings are a grid.
   - **Screen reader:** with TalkBack (Android) on, the back buttons say "Back".

## Still open

- **Edit Post** still has the old form. It can get the New Post layout from step 3.
- **The verified agent badge** waits for RERA verification.
- **The area filter in cents/sq ft, and a result count on "Show properties",** need small server changes.
