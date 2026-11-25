# Design step 7: Full-bleed post cards

This builds card idea 1 from the canvas. It changes the app only; there are
no server changes. The zip has every design change since you sent your lib
folder (steps 1 to 7). Extract it over your frontend folder as before.

## What changed

### The post card (`widgets/property_post_card.dart`)

1. **Edge to edge.** The card has no frame, border or side margins any
   more, so the photo is the full width of the screen (4:5). Posts are
   separated by a thin line.

2. **The seller sits on the photo.** At the top, on a soft dark shade:
   - the initials in an orange ring, the name, and where and when it was
     posted ("From Instagram · 2h")
   - Save (a bookmark; gold when saved) and the ⋯ menu, as round buttons on
     the right

   The ⋯ menu keeps Report and Block, which the Play Store needs. Only the
   name and initials open the seller's profile; the rest of the photo still
   opens the post.

3. **The price sits on the photo.** At the bottom, on a darker shade:
   - labels for the type, "For rent" (rentals only) and "New" (posted in
     the last 24 hours). Sold, Rented and Expired labels show here instead
     when they apply.
   - the price in large white type, with "/month" smaller for rentals
   - one line with bedrooms, size and place, such as "3 BHK · 10 cents ·
     Chevayur, Kozhikode". This replaces the small chips.

4. **Swipe through the photos.** Before, only the first photo showed in the
   feed. Now you can swipe left and right through up to 8 photos, and the
   dots under the price show which one you're on.
   - The shades and text on the photo don't block touches, so you can swipe
     anywhere on it.
   - Photos load one at a time as you swipe, at the screen's size.
   - Screen readers hear "Photo 2 of 5. Swipe for more."
   - Video posts show one picture with the play button, and tapping opens
     the video in its own app, as before.
   - Tap opens the post and double-tap likes, as before.

5. **Under the photo:**
   - The title, up to two lines.
   - **WhatsApp** and **Call**, side by side and the same size. Call used
     to be a small icon. "Log in to contact", "Enquire" and "No longer
     available" work as before.
   - Like, comment and share, with numbers only when there are some, and
     "Original post ↗" for posts from Instagram, Facebook or YouTube.

### Also changed
- **Saved and Following tabs:** they use the same card, so they get the
  new look too. The Explore grid is unchanged.
- **Loading placeholders** (`widgets/loading_placeholders.dart`): now the
  same shape as the new card.
- **Home** (`screens/browse_screen.dart`): a little more space between the
  area pills and the first post.

## To check
1. Run `flutter analyze` and send me anything it reports. I can't run
   Flutter here; brackets check out on every changed file.
2. On a post with several photos: swipe left and right and watch the dots,
   then scroll the feed up and down to make sure it scrolls smoothly.
3. Tap a photo to open the post, and double-tap to like it.
4. Tap Save on the photo, then check that the post is in the Saved tab.
5. Tap ⋯ and make sure Report and Block still open.
6. On a post with a phone number, try WhatsApp and Call. As a guest, you
   should see "Log in to contact".
7. Tap the photo of a video post: it should open in its app.
8. Switch to light mode: the text on photos stays white, and the rest
   follows the light theme.
