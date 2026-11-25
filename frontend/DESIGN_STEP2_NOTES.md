# Design step 2: Explore, loading and lighter photos

Built on design step 1. The zip holds **every file changed since the `lib` folder you sent**, so it includes step 1 too, and it doesn't matter whether you installed step 1 yet. There are no new packages and nothing changes on the server.

## What you'll see

### Explore (`screens/browse_screen.dart`, `widgets/explore_tile.dart`)
- **A two-column grid** of small listings: the photo (4:5) with a "For rent", Sold, Rented or Expired badge and a play mark for videos, the **price**, and **"Plot · Chevayur"**.
  - Tap a tile to open the listing.
  - The bookmark on the photo saves it, with a 44px tap area.
- **A Grid / List switch.** List shows the full cards from step 1.
- **Filters as removable chips** under the search bar, for example "For sale", "Plot", "Chevayur", "₹20 L – ₹1 Cr", "2+ BHK", "Videos only", "Instagram".
  - Tap ✕ to remove one, or tap the chip to open Filters.
  - **Clear all** appears when two or more are on.
- **A Filters button** next to the search bar, with a badge showing how many filters are on.
- **A result count:** "1 property" or "24 properties".
- **An empty result** says "Try another word, or remove a filter", with a Clear button.

### Loading (`widgets/loading_placeholders.dart`)
- **While the first page loads,** Home shows two grey post-card shapes and Explore shows six grid shapes, with a soft light passing over them. They replace the spinner.
- **If the phone is set to reduce motion,** the light stays still.
- **Photos fade in** over a grey block instead of popping in.

### Lighter photos (`widgets/property_image.dart`, `utils/image_urls.dart`)
- **Cloudinary sends a smaller copy.** When the app knows how wide a photo will be shown, it asks Cloudinary for a copy at that size, as a compressed WebP:
  - feed cards and the listing page: up to 1200 px wide
  - Explore tiles: up to 600 px
  - My Listings: up to 400 px

  A typical photo drops from a few MB to roughly 100–200 KB, so the feed loads much faster on mobile data.
- **Full-screen photos** (tap a photo in a listing) still load the original.
- **What's stored doesn't change,** so the photo clean-up script works as before.
- **On cost:** Cloudinary makes each size once and then reuses it. It does count those sizes as transformations, and the free plan includes a monthly allowance. If you ever get close to the limit, Cloudinary → Usage shows it.

### Bottom bar and colours
- **The bottom bar is in the new style:**
  - labels (Home, Explore, Saved, Profile) under the icons
  - the selected item in the main text colour, not orange
  - the **New post** button as the one orange element, with a dark plus
  - screen-reader labels on every item
  - "Search" is now called **Explore**
- **The last blue-tinted dark colours** on the comment, share, report and help sheets, Inquiries and My Listings are now neutral.

## Files

New:
- `lib/widgets/explore_tile.dart`
- `lib/widgets/loading_placeholders.dart`
- `lib/utils/image_urls.dart`

Changed in this step:
- `lib/screens/browse_screen.dart`: Explore, placeholders, bottom bar
- `lib/widgets/property_image.dart`: Cloudinary sizes and fade-in
- `lib/widgets/property_post_card.dart`: uses the shared photo helpers; larger photo size
- `lib/widgets/comments_modal_sheet.dart`, `share_post_modal_sheet.dart`, `report_post_modal.dart`, `lib/screens/help_center_screen.dart`, `inquiries_screen.dart`, `my_listings_screen.dart`: neutral dark colours

Also in the zip, from step 1:
- `lib/theme/app_colors.dart`
- `lib/widgets/plotpost_gradient_button.dart`
- `lib/utils/listing_format.dart`
- `lib/services/api_service.dart`
- `lib/screens/filter_screen.dart`, `edit_post_screen.dart`

## Install and check

1. Extract `plotpost_design_step2_flutter.zip` into `frontend` and overwrite.
2. Run `flutter analyze`. I can't run Flutter here, so please send me anything it reports. That includes step 1, if you haven't run it yet.
3. Run `flutter run` and check:
   - **Explore:**
     - The grid shows two columns, and the switch changes between grid and list.
     - Open Filters, pick For sale, Plot and a price, and apply: the chips appear. Remove one with ✕ and the results update.
     - With two or more filters on, Clear all removes them all.
   - **Loading:** pull to refresh, or open the app on a slow connection. Grey shapes show instead of a spinner, and photos fade in.
   - **Photo size:** in Chrome DevTools (web) or Android Studio's Network Inspector, feed photo addresses now contain `f_webp,q_auto,c_limit,w_1200`.
   - **Bottom bar:** check it in light and dark mode.

Next is design step 3: the filter sheet and New Post form (District/Locality dropdowns, a Lakh/Cr toggle with preview, area units, the real seller name, labels above fields, one sticky Share button, platform detected from the link).
