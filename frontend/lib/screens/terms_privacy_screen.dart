import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

class TermsPrivacyScreen extends StatefulWidget {
  const TermsPrivacyScreen({super.key, this.initialIndex = 0});
  final int initialIndex;

  @override
  State<TermsPrivacyScreen> createState() => _TermsPrivacyScreenState();
}

class _TermsPrivacyScreenState extends State<TermsPrivacyScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialIndex,
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        titleSpacing: 0,
        leading: IconButton(
          tooltip: 'Back',
          icon: Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 20,
            color: theme.colorScheme.onSurface,
          ),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Privacy & Terms',
          style: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w800,
            color: theme.colorScheme.onSurface,
          ),
        ),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: theme.colorScheme.primary,
          labelColor: theme.colorScheme.onSurface,
          unselectedLabelColor: theme.colorScheme.onSurfaceVariant,
          labelStyle: const TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 13.5,
          ),
          tabs: const [
            Tab(text: 'Privacy Policy'),
            Tab(text: 'Terms of Service'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildDocumentView(
            title: 'PlotPost Privacy Policy',
            lastUpdated: 'Last updated: 24 November 2026',
            // Same words as the website's /privacy page; change both together.
            sections: const [
              (
                'About this policy',
                "PlotPost helps people find and share property listings in Kerala. This policy explains what information PlotPost collects, why, who can see it, how long we keep it and how you can delete it. \"We\" means the PlotPost team.",
              ),
              (
                "1. Information we collect",
                "• Your account: your name, your email address and your password, which we store only in a scrambled (hashed) form that we can't read. If you continue with Google, Google gives us your name, email address, profile photo and a Google account ID.\n• Your profile, if you fill it in: phone number, profile photo, bio, agency, role (for example \"Owner\" or \"Real estate agent\") and place.\n• Your listings: the property details, price, photos, the locality you pick, how buyers should contact you and the link to your original Instagram, Facebook or YouTube post.\n• What you do in PlotPost: listings you save or like, your comments, people you follow or block, reports you send, chat messages, and inquiries you send to sellers (the name, phone number, email and message you enter).\n• Phone alerts: if you allow notifications, a token from Firebase that lets us send alerts to your phone.\n• Listing statistics: when someone opens a listing or taps Call, Open link or Share, we note it once a day so the seller can see how many people looked. For logged-in people the note uses their account ID; for visitors who aren't logged in, it uses a one-way scrambled (hashed) version of their internet address. These notes are deleted after 2 days; only the totals stay.\n• Technical information: our server records internet (IP) addresses, what was requested and the type of device or browser, to keep PlotPost working and secure.\n\nWe don't collect your precise location, your contacts or your advertising ID, and PlotPost shows no ads. The app keeps your login, a few settings and (if you aren't logged in) the listings you save on your phone.",
              ),
              (
                "2. How we use it",
                "• To create your account, log you in and confirm your email with a 6-digit code.\n• To show listings, profiles and comments, and to pass inquiries and chat messages between buyers and sellers.\n• To send the alerts and emails you've asked for: new inquiries, messages, comments and followers, reminders before a listing expires, and codes.\n• To keep PlotPost safe: blocking offensive words, handling reports within 24 hours, limiting repeated login and code attempts, and removing content or accounts that break the Terms.\n\nWe don't sell your information, and we don't use it for advertising.",
              ),
              (
                "3. Who can see your information",
                "• Anyone, including visitors who aren't logged in: your listings (details, photos and locality), your public profile (name, photo, bio, agency, role and place) and your comments.\n• Logged-in users: also the phone number on your listings and profile. Phone numbers typed into listing text are hidden from visitors who aren't logged in.\n• The seller you contact: your inquiry, with the details you entered. If the seller has turned on inquiry emails, they also get a copy by email.\n• The people in a chat: that chat's messages.\n• The PlotPost team: account details, listings, comments and reports, so we can handle reports and run the service.",
              ),
              (
                "4. Services that help run PlotPost",
                "These companies store or process information only to provide their service to us:\n\n• MongoDB Atlas: our database.\n• Railway: runs our server.\n• Cloudinary: stores and shows photos.\n• Google Firebase Cloud Messaging: delivers phone alerts.\n• Google Sign-In: if you choose Continue with Google.\n• An email delivery service such as Brevo: sends codes and inquiry emails.\n\nSome of them keep information on servers outside India. We may also share information when the law requires it, or to protect people from fraud or harm.",
              ),
              (
                "5. How long we keep it",
                "• Your account, profile and activity: until you delete your account.\n• Listings: until you or the PlotPost team delete them. After 90 days a listing expires and is hidden from others until you renew it.\n• Codes sent by email: they stop working after 15 minutes.\n• Daily listing statistics: 2 days.\n• Reports, and records of actions the PlotPost team took (such as removing a listing): 12 months after the report is closed or the action is taken.\n• Server logs and backup copies: up to 30 days.",
              ),
              (
                "6. Deleting your account",
                "You can delete your account at any time:\n\n• In the app: Profile → Settings (gear icon) → Delete Account.\n• On the web, without the app: the Delete account page on the PlotPost website. We email you a code to confirm it's you.\n\nDeleting removes your account and profile, your listings and their photos, inquiries you sent or received, your chats (for both people in them), your comments, likes, follows, saved listings, notifications and phone-alert registrations. It happens straight away and can't be undone. Reports, the team's records, server logs and backups are kept for the times in section 5, then deleted.",
              ),
              (
                "7. Your choices",
                "• Edit your profile, and edit or delete your listings, at any time.\n• Turn phone alerts and inquiry emails on or off in Settings, or turn off notifications in your phone's settings.\n• Block anyone you don't want to hear from.\n• Ask us for a copy of your information, or to correct it, using the contact details below.",
              ),
              (
                "8. Security",
                "PlotPost uses HTTPS between the app and our server, stores passwords and email codes only in hashed form, and limits repeated login and code attempts. No system is perfectly secure, so please use a strong password and never share your codes.",
              ),
              (
                "9. Children",
                "PlotPost is meant for adults (18 and over). If you think a child has an account, contact us and we'll delete it.",
              ),
              (
                "10. Changes to this policy",
                "If we change this policy, we'll update the date at the top. If a change is important, we'll also let you know in the app or by email.",
              ),
              (
                "11. Contact",
                "For questions or requests about your information, contact PlotPost support on WhatsApp or phone: +91 81296 62030. You can also use the Help Center in the app.",
              ),
            ],
            theme: theme,
            isDark: isDark,
          ),
          _buildDocumentView(
            title: 'PlotPost Terms of Service',
            lastUpdated: 'Last updated: November 2026',
            sections: const [
              (
                '1. Acceptance of Terms',
                'By downloading, accessing, or using the PlotPost application, you agree to comply with and be bound by these Terms of Service.',
              ),
              (
                '2. Property Listing Rules',
                'Users posting properties must provide accurate pricing, true photos, and clear property descriptions. Fake listings, misleading information, or unauthorized property postings are strictly prohibited.',
              ),
              (
                '3. Buyer & Seller Code of Conduct',
                'Users agree to communicate respectfully. Harassment, spam, fraudulent advance fee requests, or illegal activities will result in immediate account suspension.',
              ),
              (
                '4. Disclaimer of Liability',
                'PlotPost acts as an exploratory platform for real estate listings. Buyers and sellers are strongly advised to perform legal title checks and property verification prior to financial transactions.',
              ),
              (
                '5. Zero Tolerance for Objectionable Content',
                'PlotPost has zero tolerance for objectionable content and abusive users. You must not post or send anything that is abusive, hateful, threatening, sexual, discriminatory (including about religion, caste or gender), harassing, spam or a scam, in listings, photos, comments, chat messages, inquiries or your profile. Offensive words are blocked automatically.',
              ),
              (
                '6. Reporting, Blocking and Moderation',
                'You can report any listing, comment or person from inside the app, and block anyone so you no longer see their posts, comments or messages. PlotPost reviews reports within 24 hours and removes content that breaks these terms. Accounts that break them may be suspended or permanently banned without notice.',
              ),
              (
                '7. Contact',
                'For help, or to report something urgent, contact PlotPost support on WhatsApp or phone: +91 81296 62030 (also in Help Center).',
              ),
            ],
            theme: theme,
            isDark: isDark,
          ),
        ],
      ),
    );
  }

  Widget _buildDocumentView({
    required String title,
    required String lastUpdated,
    required List<(String, String)> sections,
    required ThemeData theme,
    required bool isDark,
  }) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: theme.colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            lastUpdated,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: plotPostTextAccent(context, theme.colorScheme.primary),
            ),
          ),
          const SizedBox(height: 16),
          const Divider(height: 1),
          const SizedBox(height: 16),
          ...sections.map(
            (sec) => Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    sec.$1,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    sec.$2,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.5,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
