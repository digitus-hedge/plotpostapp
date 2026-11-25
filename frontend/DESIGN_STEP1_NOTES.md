# Design step 1: overall look, post card and top of Home

This builds the approved mockup ("PlotPost redesign: post card and Home") on **your latest code**, the `lib` folder you sent. The zip holds **only the files that changed**. Extract it into `frontend` and overwrite. There are no new packages and nothing changes on the server.

## What you'll see

### Overall look (`theme/app_colors.dart`)
- **Dark mode surfaces:** three neutral shades.
  - `#0E0E0E` for the screen
  - `#1A1A1A` for cards, sheets and bars
  - `#242424` for fields and chips
  - Borders are white at 8%.

  The warm brown-blacks are gone, so the orange stands out more.
- **One font everywhere: Inter.** Buttons, fields, chips, dialogs and the bottom bar used Plus Jakarta Sans before.
- **Corner radius:** cards 16; buttons and fields 12; chips are fully round pills.
- **Text on orange is now near-black, not white.**
  - On your gold-to-orange gradient, white text is too faint to read easily: about 2–3 to 1, where the usual rule is 4.5 to 1.
  - This applies to `PlotPostGradientButton` and every filled orange button.
- **Orange text in light mode is a deeper orange (`#C2410C`).** The bright orange on white was too faint for small text. Dark mode is unchanged.
- **The slate-blue chips are now dark grey,** on the filter sheet, Inquiries, Edit post and My Listings.

### The post card (`widgets/property_post_card.dart`)
- **Seller line:** a plain avatar (no orange ring), the name, and **"Chevayur · 2h"**. Place names show in capitals ("Thrissur"), and the time sits next to the place.
- **Photo:** cropped to 4:5.
  - **"For rent"** badge for rentals; Sold, Rented and Expired badges as before.
  - A **"1/6"** photo count when a listing has more than one photo.
- **Price:** the biggest text on the card, in one style for every post:
  - `1.2cr` → **₹1.2 Cr**
  - `200000` → **₹2 L**
  - `25000` for rent → **₹25,000/month**
  - a range like "40-50 lakh" is shown as the seller wrote it
  - no clear price → the seller's text, or "Price on request"
- **Details:** chips for type, sale/rent, area and BHK, then the title and the full place.
- **One main button,** depending on what the seller gave:
  - a phone number: **WhatsApp seller**, plus a **Call** button next to it
  - a guest viewing a listing with a hidden number: **Log in to contact**
  - no phone: **Enquire**, which opens Show Interest
  - sold, rented or expired: "No longer available"
  - your own listings: no button
- **Contact taps are now counted** in the seller's listing statistics: calls, WhatsApp, video opens and shares. The server already had this; the app never sent them.
- **Like, comment and share** move to a quieter row below the button, with **44px tap targets** and screen-reader labels.
  - The like count reads **"1 like" / "12 likes"**.
  - The separate "21H AGO" line is gone.
- **Space between posts:** each post is its own rounded card, with a 12px gap.

### Top of Home (`screens/browse_screen.dart`)
- **The top bar** shows **"Kozhikode ▾"** (or the chosen area; tap it to change), Messages and the bell.
  - It slides away when you scroll down and comes back when you scroll up.
  - The logo has moved off this bar.
- **The bell** shows the **real unread count** and is now easy to tap. Before, it showed a red dot that was always on, and its tap area was tiny.
- **Nearby | Following** is now a two-way switch.
- **Property type chips:** All, Plot, House, Villa, Flat, Commercial. You can pick several.
- **The platform icons are gone from Home.** Instagram, Facebook, YouTube and Others are now in **Filters**, under "Social Platform Source".
- **Area chips:** All areas, Nadakkavu, Eranhipalam, West Hill, Chevayur, Mavoor Road, and **More** for every area. They replace the initials bubbles.
- **The end of the feed** says "You're all caught up".

## One change of yours I undid

Tapping a video showed "Playing video inline..." with a spinner that never finished, because the app has no video player. Tapping a video now opens it in its own app (Instagram, YouTube or Facebook) again, as before. A real inline player would need a video package; it can come in a later step.

## Files

| File | |
|---|---|
| `lib/theme/app_colors.dart` | Surfaces, Inter everywhere, radii, readable orange |
| `lib/widgets/plotpost_gradient_button.dart` | Near-black text and spinner |
| `lib/widgets/property_post_card.dart` | The new card |
| `lib/utils/listing_format.dart` | **New:** price, place, time and BHK formatting |
| `lib/services/api_service.dart` | `recordContact` (counts contact taps) |
| `lib/screens/browse_screen.dart` | New top of Home, bell count, end of feed |
| `lib/screens/filter_screen.dart` | "Others" platform; grey chips |
| `lib/screens/inquiries_screen.dart`, `edit_post_screen.dart`, `my_listings_screen.dart` | Grey instead of slate-blue |

## Install and check

1. Extract `plotpost_design_step1_flutter.zip` into `frontend` and overwrite.
2. Run `flutter analyze`. I can't run Flutter here, so please send me anything it reports.
3. Run `flutter run`, and check:
   - **Home:** scroll down and the top bar hides; scroll up and it comes back.
   - **Filtering:** tap Plot, then House (both stay on), then All. Tap an area chip, then More.
   - **The bell:** it shows a number if you have unread notifications. Open it, go back, and the number is gone.
   - **Cards:**
     - prices look like ₹38 L, ₹1.2 Cr, ₹25,000/month, and rentals have the "For rent" badge
     - **WhatsApp seller** opens WhatsApp with a message ready, and **Call** opens the dialer
     - logged out, the button says "Log in to contact"
     - your own listings have no contact button
   - **Light and dark mode:** check both (Profile → Settings, theme choice).

Next is design step 2 (Explore grid, active filter chips, loading placeholders, smaller photos), after you've checked this one.
