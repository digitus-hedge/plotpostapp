# Design step 6: Home screen, version A

This step builds the version you picked on the mockup canvas. It changes
the app only; there are no server changes. The zip has every design change
since you sent your lib folder (steps 1 to 6). Extract it over your
frontend folder as before.

## What changed

### 1. Top bar (`screens/browse_screen.dart`)
- **Logo:** your PlotPost logo sits in the middle. It uses the files you
  already have: `assets/plotpost_logo_light.png` in dark mode and
  `assets/plotpost_logo_dark.png` in light mode, the same as the splash and
  login screens. If a file can't be loaded, the word "PlotPost" shows
  instead.
- **Right side:** messages and the bell (with the unread count) stay where
  they were.
- **Location:** the location button is gone from the top bar. The area pills
  choose the area, and their **More** pill still opens the full area list.

### 2. Home header (same file)
- **Type chips:** removed from Home. The type filter is still in Filters,
  opened from Explore.
- **Area pills:** a little bigger. The chosen area is a solid pill: white in
  dark mode, near-black in light mode.
- **The switch:** keeps its name, **Nearby | Following**. The mockup said
  "For you", but that was my mistake, not a change.

### 3. Post card (`widgets/property_post_card.dart`)
- **Card:** rounder corners (20), and it lines up with the header (16 px
  from the screen edges).
- **Seller row:** the initials sit on an orange tint. The line under the
  name says where the post came from and when: "From Instagram · 2h", "On
  PlotPost · 5h" or "From a link".
- **On the photo:**
  - **Top left:** the property type, plus an orange **New** label for posts
    from the last 24 hours. Sold, Rented and Expired labels show here
    instead when they apply.
  - **Top right:** the **Save** button. It stays a bookmark, not a heart,
    so it isn't mixed up with Like. The bookmark turns gold when saved.
  - **Bottom:** a soft dark shade with the **price** in large white type,
    and the size and place under it ("10 cents · Chevayur, Kozhikode").
  - **Bottom right:** the photo count ("1 / 6") when there's more than one
    photo.
- **Under the photo:**
  - The title, then small chips: sale or rent, bedrooms and bathrooms.
  - WhatsApp and Call, Log in to contact, or Enquire, the same as before.
  - Like, comment and share, with the number only when there is one. Then
    **Original post ↗** on the right for posts that came from Instagram,
    Facebook or YouTube; it opens the post in its own app.
- **Unchanged:** tap the photo to open the post (videos open in their app),
  double-tap to like, and the ⋯ menu.

### 4. Supporting changes
- **Saved tab and Following tab** use the same card, so they get the new
  look too.
- **Loading placeholders** (`widgets/loading_placeholders.dart`) match the
  new card shape.
- **Post model** (`models/property_post.dart`) now keeps the posted time
  (`createdAt`), for the New label.

## Not included
- **Follow button on cards:** left out, as discussed. Adding it needs a
  small server change so the feed says whether you already follow each
  seller. Say the word and I'll add it.

## To check
1. Run `flutter analyze` and send me anything it reports. I can't run
   Flutter here; brackets check out on every changed file.
2. Open Home in dark and light mode. The logo should switch between your
   two logo files and sit in the middle.
3. Tap the Save button on a photo, then check that it shows up in Saved.
4. Try WhatsApp and Call on a post with a phone number. As a guest, you
   should see "Log in to contact".
5. Tap the photo of a video post: it should open in Instagram, YouTube or
   Facebook. On a post from a link, tap "Original post".
6. Post something new: it should show the New label.
