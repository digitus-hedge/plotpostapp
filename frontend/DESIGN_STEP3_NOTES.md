# Design step 3: filter sheet and New Post

Built on design steps 1 and 2. The zip holds **every file changed since the `lib` folder you sent**, so steps 1 and 2 are included too. There are no new packages and nothing changes on the server.

## Filters (`screens/filter_screen.dart`)

- **Labels above every section:** Property type, Sale or rent, District, Area, Price, Bedrooms, Videos only, and Where it was posted.
- **Property type:** pick one or more.
- **Sale or rent:** a three-way switch (Any, For sale, For rent).
- **District:** a dropdown.
- **Area:** that district's areas as chips, with "All areas" first.
- **Price:** the slider now starts at **₹0** and ends at **₹3 Cr+**, so a ₹2 L plot is no longer left out. The current range shows on the right, for example "₹20 L – ₹1.5 Cr".
  - For rent, the slider is hidden and a note explains that rent is per month.
- **Bedrooms:** Any, 1+, 2+, 3+, 4+. The feed already supported this filter, but it had no control.
- **Where it was posted:** Anywhere, Instagram, Facebook, YouTube, Other.
- **One "Show properties" button** stays at the bottom, so it's always in reach.

### Fixed along the way

- **Picking a whole district didn't work.** Picking "All Ernakulam" searched for the words "All Ernakulam", so nothing was found. It now shows the whole district, and the top of Home says "Ernakulam".
- **"Others" didn't match anything.** The server calls that platform "Other", so the filter found nothing. It's now "Other".

## New Post (`screens/create_post_screen.dart`)

- **Photos or link:** "Post photos | Share a link" at the top.
- **Link mode:** the platform is **worked out from the link** ("✓ From Instagram"). You're only asked when the link isn't from Instagram, Facebook or YouTube.
- **Photo mode:** larger previews, the first photo marked "Cover", bigger remove buttons, and a count ("3 of 8").
- **Labels above every field.** There are no more floating labels cut off by the border.
- **Property type and sale/rent** are tap-to-pick chips and a switch, instead of dropdowns.
- **Price:**
  - **for sale:** type a number and pick **Lakh / Crore**.
  - **for rent:** rupees per month.
  - **A live preview** next to the label shows how it will look on the card, for example "Shows as ₹1.2 Cr" or "Shows as ₹25,000/month".
  - It catches common slips, like typing rupees while Lakh is picked.
  - Leave it empty for "Price on request".
- **District and Area dropdowns,** using the same list as Filters, so places are always spelled the same way, for example "Chevayur, Kozhikode". "Other area" lets you type one that isn't listed.
- **Size:** a number plus **cents / sq ft / acres**.
- **Your name and phone are filled in from your account,** instead of "You".
- **One Share button at the bottom.** The top-right Share is gone.
  - The button stays off until the post is ready.
  - Above it, a line says what's missing, for example "Add a photo, a title and the area to share".

### Two bugs fixed

- **The seller name was never sent.** Whatever was typed in "Seller / Agency Name", the server only ever got the account name. It's sent now. If it's the same as your account name, it's left empty, so renaming your account later updates your posts too.
- **The video flag was never sent.** Video links now count as videos on the server, so **Filters → Videos only** finds them.

## Files

| File | |
|---|---|
| `lib/data/kerala_locations.dart` | **New:** districts and areas, shared by Filters and New Post |
| `lib/screens/filter_screen.dart` | Redesigned |
| `lib/screens/create_post_screen.dart` | Redesigned |
| `lib/screens/browse_screen.dart` | Price from ₹0; "All <district>" fix |
| `lib/services/api_service.dart` | Sends `sellerName` and `video` |

Also in the zip, from steps 1 and 2: theme, post card, Explore tile, placeholders, photo sizes, formatting helpers and the neutral colours.

**Edit Post** still uses the old layout. It can get the same form in step 4 if you'd like.

## Install and check

1. Extract `plotpost_design_step3_flutter.zip` into `frontend` and overwrite.
2. Run `flutter analyze` and send me what it reports. I can't run Flutter here.
3. Run `flutter run` and check:
   - **Filters:**
     - Price starts at ₹0, and the right end reads ₹3 Cr+.
     - Pick Ernakulam with "All areas": the feed shows Ernakulam listings, and the top bar says Ernakulam.
     - Pick For rent: the price slider is hidden.
   - **New Post, photos:** the Share button stays off and says what's missing. Add a photo, a title and an area, and it turns on.
   - **New Post, price:** type 38 with Lakh, and the preview says "Shows as ₹38 L". Switch to For rent and type 25000: "Shows as ₹25,000/month".
   - **New Post, link:** paste an Instagram link and it shows "From Instagram". Paste another site's link and it asks where it's from.
   - **After publishing:** the post shows the name from "Name shown on the post".
