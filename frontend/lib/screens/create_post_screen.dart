import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import '../data/kerala_locations.dart';
import '../models/property_post.dart';
import '../services/api_service.dart';
import '../services/post_video.dart';
import '../theme/app_colors.dart';
import '../utils/image_urls.dart' show directVideoUrl;
import '../utils/listing_format.dart';
import '../widgets/email_verification.dart';
import '../widgets/plotpost_gradient_button.dart';
import '../widgets/property_image.dart';

enum PostMode { directPost, directLink }

/// New post: photos or a link, then the details. Labels sit above their
/// fields; the one Share button at the bottom turns on when the post is
/// ready, and says what's still missing.
///
/// With [existing], the same form edits that post: it starts filled in,
/// keeps the photos already online, and the button saves the changes.
class CreatePostScreen extends StatefulWidget {
  const CreatePostScreen({super.key, required this.onPublish, this.existing});
  final PostPublisher onPublish;
  final PropertyPost? existing;

  @override
  State<CreatePostScreen> createState() => _CreatePostScreenState();
}

class _CreatePostScreenState extends State<CreatePostScreen> {
  final _formKey = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _seller = TextEditingController();
  final _priceAmount = TextEditingController();
  final _otherArea = TextEditingController();
  final _description = TextEditingController();
  final _socialUrl = TextEditingController();
  final _phone = TextEditingController();
  final _areaAmount = TextEditingController();
  final _bedrooms = TextEditingController();
  final _bathrooms = TextEditingController();

  // The photos as shown (paths or web addresses), and for each one the
  // picked file, or null for a photo that's already online (editing).
  final List<String> _images = [];
  final List<XFile?> _photoFiles = [];

  // The post's one video (picked and uploading, uploaded, or the one an
  // edited post already has). Null = no video.
  PostVideo? _video;

  static const _types = ['Plot', 'House', 'Villa', 'Flat', 'Commercial'];
  static const _otherAreaChoice = 'Other area';

  PostMode _postMode = PostMode.directPost;
  String _type = 'Plot', _deal = 'For sale';
  // Used only when the link isn't from Instagram, Facebook or YouTube.
  String _platformChoice = 'Other';
  String _priceUnit = 'L'; // 'L' (lakh) or 'Cr', for sale prices
  String _areaUnit = 'cents';
  String _district = defaultDistrict;
  String? _locality;
  bool _isPicking = false, _isPublishing = false;

  // Editing: a price or size the fields can't show (a range like
  // "40-50 L", or words). It's saved again unless a new one is typed.
  String? _oldPrice, _oldSize;

  bool get _editing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing != null) {
      _fillFrom(existing);
    } else {
      _prefillFromAccount();
    }
    for (final c in [
      _title,
      _priceAmount,
      _otherArea,
      _socialUrl,
      _phone,
      _areaAmount,
    ]) {
      c.addListener(_changed);
    }
  }

  /// Editing: the form starts with the post as it is now.
  void _fillFrom(PropertyPost post) {
    if (post.videoPublicId.isNotEmpty) {
      _video = PostVideo.existing(
        publicId: post.videoPublicId,
        posterUrl: post.videoPoster.isEmpty ? null : post.videoPoster,
        seconds: post.videoDuration,
      )..addListener(_changed);
    }
    _title.text = post.title;
    _seller.text = post.seller;
    _description.text = post.description;
    _phone.text = post.sellerPhone;
    _bedrooms.text = post.bedrooms;
    _bathrooms.text = post.bathrooms;
    if (_types.contains(post.type)) _type = post.type;
    _deal = isRental(post.deal) ? 'For rent' : 'For sale';

    if (post.socialUrl.trim().isNotEmpty) {
      _postMode = PostMode.directLink;
      _socialUrl.text = post.socialUrl.trim();
      if (const [
        'Instagram',
        'Facebook',
        'YouTube',
        'Other',
      ].contains(post.platform)) {
        _platformChoice = post.platform;
      }
    } else {
      for (final path in post.imagePaths.take(8)) {
        _images.add(path);
        _photoFiles.add(null);
      }
    }

    _fillPrice(post.price.trim());
    _fillSize(post.area.trim());
    _fillLocation(post.location);
  }

  /// "₹38 L" -> 38 + Lakh, "₹1.2 Cr" -> 1.2 + Crore, "₹25,000/month" -> 25000.
  /// Anything that wouldn't come back exactly the same is kept as it was.
  void _fillPrice(String price) {
    if (price.isEmpty) return;
    final isRange = RegExp(
      r'\d\s*(?:-|–|to)\s*\d',
      caseSensitive: false,
    ).hasMatch(price);
    final rupees = isRange ? null : parsePriceRupees(price);
    if (rupees == null) {
      _oldPrice = price;
      return;
    }
    if (_isRent) {
      _priceAmount.text = '$rupees';
      return;
    }
    final unit = rupees >= 10000000 ? 'Cr' : 'L';
    final scale = unit == 'Cr' ? 1e7 : 1e5;
    final amount = _plain(rupees / scale);
    if (((double.tryParse(amount) ?? 0) * scale).round() != rupees) {
      _oldPrice = price;
      return;
    }
    _priceUnit = unit;
    _priceAmount.text = amount;
  }

  /// "10 cents" -> 10 + cents, "1,850 sq ft" -> 1850 + sq ft, "1 acre" ->
  /// 1 + acres. Anything else is kept as it was.
  void _fillSize(String area) {
    if (area.isEmpty) return;
    final match = RegExp(
      r'^(\d+(?:\.\d+)?)\s*(cents?|sq\.?\s?ft\.?|sqft|acres?)$',
      caseSensitive: false,
    ).firstMatch(area.replaceAll(',', ''));
    if (match == null) {
      _oldSize = area;
      return;
    }
    final unit = match.group(2)!.toLowerCase();
    _areaAmount.text = match.group(1)!;
    _areaUnit = unit.startsWith('cent')
        ? 'cents'
        : (unit.startsWith('acre') ? 'acres' : 'sq ft');
  }

  /// "Chevayur, Kozhikode" -> Kozhikode + Chevayur; "Kakkanad, Kochi" ->
  /// Ernakulam + Kakkanad. A place that isn't in the list goes in "Other
  /// area", in its district when the post names one.
  void _fillLocation(String location) {
    final parts = location
        .split(',')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return;

    // The district: the last part, when it's a district name.
    String? district;
    if (keralaLocalities.containsKey(titleCasePlace(parts.last))) {
      district = titleCasePlace(parts.removeLast());
      if (parts.isEmpty) {
        _district = district; // only the district: the area is chosen again
        return;
      }
    }

    // A known area among the other parts.
    for (final part in parts) {
      for (final entry in keralaLocalities.entries) {
        if (district != null && entry.key != district) continue;
        for (final area in entry.value) {
          if (area.toLowerCase() == part.toLowerCase()) {
            _district = entry.key;
            _locality = area;
            return;
          }
        }
      }
    }

    _district = district ?? defaultDistrict;
    _locality = _otherAreaChoice;
    _otherArea.text = parts.join(', ');
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  /// Your name and phone from your account, so you don't type them again.
  Future<void> _prefillFromAccount() async {
    final user = await ApiService.getUser();
    if (user == null || !mounted) return;
    final name = (user['name'] ?? '').toString().trim();
    final phone = (user['phone'] ?? '').toString().trim();
    setState(() {
      if (_seller.text.trim().isEmpty) _seller.text = name;
      if (_phone.text.trim().isEmpty) _phone.text = phone;
    });
  }

  @override
  void dispose() {
    for (final c in [
      _title,
      _seller,
      _priceAmount,
      _otherArea,
      _description,
      _socialUrl,
      _phone,
      _areaAmount,
      _bedrooms,
      _bathrooms,
    ]) {
      c.dispose();
    }
    _video?.removeListener(_changed);
    _video?.dispose();
    super.dispose();
  }

  Future<void> _pickImages() async {
    if (_isPicking) return;
    setState(() => _isPicking = true);
    try {
      var picked = await ImagePicker().pickMultiImage(
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 70,
      );
      if (picked.isEmpty) {
        final single = await ImagePicker().pickImage(
          source: ImageSource.gallery,
          maxWidth: 1024,
          maxHeight: 1024,
          imageQuality: 70,
        );
        if (single != null) picked = [single];
      }
      if (picked.isNotEmpty && mounted) _addPhotos(picked);
    } catch (error) {
      try {
        final single = await ImagePicker().pickImage(
          source: ImageSource.gallery,
          maxWidth: 1024,
          maxHeight: 1024,
          imageQuality: 70,
        );
        if (single != null && mounted) _addPhotos([single]);
      } catch (_) {
        if (mounted) {
          _message('Could not open gallery. Please try again.');
        }
      }
    } finally {
      if (mounted) setState(() => _isPicking = false);
    }
  }

  static const int _maxPhotos = 8;

  /// Adds picked photos up to the limit and says how many didn't fit.
  void _addPhotos(List<XFile> picked) {
    final room = (_maxPhotos - _images.length).clamp(0, picked.length);
    final skipped = picked.length - room;
    setState(() {
      for (final image in picked.take(room)) {
        _images.add(image.path);
        _photoFiles.add(image);
      }
    });
    if (skipped > 0) {
      _message('Only $_maxPhotos photos allowed — $skipped skipped');
    }
  }

  String? _resolveLinkThumbnail(String url) {
    final trimmed = url.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null) return null;

    final pathLower = uri.path.toLowerCase();
    if (pathLower.endsWith('.jpg') ||
        pathLower.endsWith('.jpeg') ||
        pathLower.endsWith('.png') ||
        pathLower.endsWith('.webp') ||
        pathLower.endsWith('.gif') ||
        trimmed.startsWith('data:image/')) {
      return trimmed;
    }

    if (uri.host.contains('youtube.com') || uri.host.contains('youtu.be')) {
      String? videoId;
      if (uri.host.contains('youtu.be')) {
        if (uri.pathSegments.isNotEmpty) videoId = uri.pathSegments.first;
      } else if (uri.pathSegments.contains('shorts') &&
          uri.pathSegments.length >= 2) {
        videoId = uri.pathSegments[uri.pathSegments.indexOf('shorts') + 1];
      } else {
        videoId = uri.queryParameters['v'];
      }
      if (videoId != null && videoId.isNotEmpty) {
        return 'https://img.youtube.com/vi/$videoId/hqdefault.jpg';
      }
    }
    return null;
  }

  bool _isUrlVideo(String url) {
    // Video files, Google Drive, Dropbox videos: PlotPost plays them itself.
    if (directVideoUrl(url) != null) return true;
    final lower = url.trim().toLowerCase();
    return lower.contains('youtube.com') ||
        lower.contains('youtu.be') ||
        lower.contains('/reel/') ||
        lower.contains('/reels/') ||
        lower.contains('/shorts/') ||
        lower.contains('/watch');
  }

  /// Instagram, Facebook or YouTube from the link, or null.
  String? _detectedPlatform(String url) {
    final lower = url.trim().toLowerCase();
    if (lower.contains('youtube.com') || lower.contains('youtu.be'))
      return 'YouTube';
    if (lower.contains('instagram.com')) return 'Instagram';
    if (lower.contains('facebook.com') || lower.contains('fb.watch'))
      return 'Facebook';
    return null;
  }

  bool get _linkLooksValid {
    final uri = Uri.tryParse(_socialUrl.text.trim());
    return uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        uri.host.isNotEmpty;
  }

  bool get _isRent => isRental(_deal);

  double? get _amount {
    final text = _priceAmount.text.trim().replaceAll(',', '');
    if (text.isEmpty) return null;
    return double.tryParse(text);
  }

  /// Why the price can't be used, or null (empty is fine: "Price on request").
  String? get _priceProblem {
    if (_priceAmount.text.trim().isEmpty) return null;
    final amount = _amount;
    if (amount == null || amount <= 0) return 'Enter a number, like 38 or 1.2';
    if (_isRent) return amount > 10000000 ? 'That rent looks too high' : null;
    if (_priceUnit == 'L' && amount >= 10000)
      return 'Enter lakhs, like 38 or 38.5 (not rupees)';
    if (_priceUnit == 'Cr' && amount >= 1000) return 'Enter crores, like 1.2';
    return null;
  }

  // 38 -> "38", 38.50 -> "38.5"
  String _plain(double value) =>
      value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');

  /// The price as saved: "₹38 L", "₹1.2 Cr", "₹25,000/month", or "".
  String get _priceText {
    final amount = _amount;
    if (_priceAmount.text.trim().isEmpty && _oldPrice != null)
      return _oldPrice!;
    if (amount == null || _priceProblem != null) return '';
    if (_isRent) return '₹${groupIndian(amount.round())}/month';
    return '₹${_plain(amount)} ${_priceUnit == 'L' ? 'L' : 'Cr'}';
  }

  String get _areaText {
    final text = _areaAmount.text.trim();
    if (text.isEmpty) return _oldSize ?? '';
    // "1 acre", "1 cent", "10 cents"
    final unit = double.tryParse(text) == 1
        ? (const {'cents': 'cent', 'acres': 'acre'}[_areaUnit] ?? _areaUnit)
        : _areaUnit;
    return '$text $unit';
  }

  String get _locationText {
    final locality = _locality;
    if (locality == null) return '';
    if (locality == _otherAreaChoice) {
      final typed = titleCasePlace(_otherArea.text);
      return typed.isEmpty ? '' : '$typed, $_district';
    }
    return '$locality, $_district';
  }

  bool get _phoneOk {
    final value = _phone.text.trim();
    if (value.isEmpty) return true;
    final digits = value.replaceAll(RegExp(r'[^0-9]'), '');
    return digits.length >= 10 && digits.length <= 13;
  }

  /// What's still needed before sharing (empty = ready).
  List<String> get _missing => [
    if (_postMode == PostMode.directPost && _images.isEmpty && _video == null)
      'a photo or video',
    if (_postMode == PostMode.directLink && !_linkLooksValid) 'the link',
    if (_title.text.trim().isEmpty) 'a title',
    if (_locationText.isEmpty) 'the area',
    if (_priceProblem != null) 'a valid price',
    if (!_phoneOk) 'a valid phone number',
  ];

  /// Why the button waits even though nothing is missing: the video is still
  /// uploading, or it failed (try again or remove it).
  String? get _videoBlocker {
    final video = _video;
    if (video == null || video.isReady) return null;
    if (video.isBusy) return 'Wait for the video to finish uploading';
    return 'Try the video again or remove it';
  }

  Future<void> _publish() async {
    if (_isPublishing || _missing.isNotEmpty || _videoBlocker != null) return;
    if (!_formKey.currentState!.validate()) return;

    // Listings come from confirmed accounts (an edited post already does).
    if (!_editing && (!await ensureEmailVerified(context) || !mounted)) return;

    setState(() => _isPublishing = true);
    try {
      final isLink = _postMode == PostMode.directLink;
      final urlText = _socialUrl.text.trim();
      final linkThumb = isLink ? _resolveLinkThumbnail(urlText) : null;
      final isVideo = isLink && _isUrlVideo(urlText);

      // Editing a link post without changing the link keeps its picture.
      final existing = widget.existing;
      final oldPicture =
          existing != null && existing.socialUrl.trim() == urlText
          ? existing.imagePaths
          : const <String>[];
      final postImages = isLink
          ? (linkThumb != null ? [linkThumb] : List<String>.from(oldPicture))
          : List<String>.unmodifiable(_images);

      final post = PropertyPost(
        id: existing?.id,
        platform: isLink
            ? (_detectedPlatform(urlText) ?? _platformChoice)
            : 'PlotPost',
        seller: _seller.text.trim(),
        age: existing?.age ?? 'Just now',
        title: _title.text.trim(),
        type: _type,
        deal: _deal,
        video: isVideo || (_video?.isReady ?? false),
        price: _priceText,
        location: _locationText,
        description: _description.text.trim(),
        socialUrl: isLink ? urlText : '',
        imagePaths: postImages,
        isUserPost: true,
        sellerPhone: _phone.text.trim(),
        area: _areaText,
        bedrooms: _type == 'Plot' ? '' : _bedrooms.text.trim(),
        bathrooms: _type == 'Plot' ? '' : _bathrooms.text.trim(),
        // "" = no video (on an edited post, that removes the old one).
        videoPublicId: _video?.publicId ?? '',
      );

      final savedPost = await widget.onPublish(
        post,
        isLink
            ? const <XFile>[]
            : List<XFile>.unmodifiable(_photoFiles.whereType<XFile>()),
      );
      if (mounted) Navigator.pop(context, savedPost);
    } catch (error) {
      if (mounted) {
        final message = error.toString().replaceFirst('Exception: ', '');
        _message(
          '${_editing ? 'Could not save changes' : 'Could not publish post'}: $message',
        );
      }
    } finally {
      if (mounted) setState(() => _isPublishing = false);
    }
  }

  void _message(String value) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(value)));

  // ------------------------------------------------------------- pieces

  bool get _dark => Theme.of(context).brightness == Brightness.dark;
  Color get _hairline =>
      _dark ? const Color(0x14FFFFFF) : Theme.of(context).colorScheme.outline;

  /// Editing: a price or size kept as the seller wrote it, with a way to
  /// remove it.
  Widget _keptAsWritten(
    String text,
    String removeLabel,
    VoidCallback onRemove,
  ) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 12.5, color: colors.onSurfaceVariant),
            ),
          ),
          TextButton(
            onPressed: onRemove,
            style: TextButton.styleFrom(minimumSize: const Size(44, 40)),
            child: Text(
              removeLabel,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: plotPostTextAccent(context, colors.primary),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// A label above its field, with "Optional" or a note on the right.
  Widget _label(String text, {String? note, double top = 20}) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(top: top, bottom: 8),
      child: Row(
        children: [
          Text(
            text,
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w600,
              color: colors.onSurface,
            ),
          ),
          const Spacer(),
          if (note != null)
            Text(
              note,
              style: TextStyle(fontSize: 12.5, color: colors.onSurfaceVariant),
            ),
        ],
      ),
    );
  }

  Widget _section(String text) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 30, bottom: 2),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
          color: colors.onSurfaceVariant,
        ),
      ),
    );
  }

  /// Side-by-side options where exactly one is picked.
  Widget _segmented<T>(
    List<(String, T)> options,
    T value,
    ValueChanged<T> onChanged, {
    double height = 40,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: _dark ? const Color(0xFF1A1A1A) : const Color(0xFFEFEAE3),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: _dark ? const Color(0x14FFFFFF) : Colors.transparent,
        ),
      ),
      child: Row(
        children: [
          for (final (label, option) in options)
            Expanded(
              child: Semantics(
                button: true,
                selected: value == option,
                label: label,
                onTap: () => onChanged(option),
                excludeSemantics: true,
                child: GestureDetector(
                  onTap: () => onChanged(option),
                  child: Container(
                    height: height,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: value == option
                          ? (_dark ? const Color(0xFF2A2A2A) : colors.surface)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: value == option
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: value == option
                            ? colors.onSurface
                            : colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// A pill that's orange when picked.
  Widget _choice(String label, bool selected, VoidCallback onTap) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          decoration: BoxDecoration(
            color: selected
                ? colors.primary.withValues(alpha: _dark ? 0.16 : 0.12)
                : (_dark ? const Color(0xFF1A1A1A) : colors.surface),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: selected ? colors.primary : _hairline),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected
                  ? plotPostTextAccent(context, colors.primary)
                  : colors.onSurface.withValues(alpha: 0.85),
            ),
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------- video

  /// Record a video or choose one, then check and upload it straight away
  /// (the rest of the form can be filled in meanwhile).
  Future<void> _addVideo() async {
    if (_isPicking || _isPublishing) return;
    // Like posting: only confirmed accounts upload videos.
    if (!_editing && (!await ensureEmailVerified(context) || !mounted)) return;

    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.videocam_outlined),
              title: const Text('Record a video'),
              subtitle: const Text('Stops at 60 seconds'),
              onTap: () => Navigator.pop(sheet, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.video_library_outlined),
              title: const Text('Choose from your phone'),
              subtitle: const Text('Up to 60 seconds and 100 MB'),
              onTap: () => Navigator.pop(sheet, ImageSource.gallery),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;

    setState(() => _isPicking = true);
    XFile? picked;
    try {
      picked = await ImagePicker().pickVideo(
        source: source,
        maxDuration: const Duration(seconds: PostVideo.maxSeconds),
      );
    } catch (_) {
      if (mounted) {
        _message(
          source == ImageSource.camera
              ? 'Could not open the camera. Please try again.'
              : 'Could not open your videos. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => _isPicking = false);
    }
    if (picked == null || !mounted) return;

    // A new video replaces the old one (an upload in progress is stopped).
    final video = PostVideo.local(picked)..addListener(_changed);
    final old = _video;
    setState(() => _video = video);
    if (old != null) {
      old.removeListener(_changed);
      old.dispose();
    }
    video.start();
  }

  void _removeVideo() {
    final video = _video;
    if (video == null) return;
    video.removeListener(_changed);
    video.dispose();
    setState(() => _video = null);
  }

  /// "Add a video", or the video with its first frame, length and upload
  /// progress, and Try again / Replace / Remove.
  Widget _videoSection(ColorScheme colors) {
    final video = _video;
    final accent = plotPostTextAccent(context, colors.primary);
    final boxColor = _dark ? const Color(0xFF1A1A1A) : colors.surface;

    if (video == null) {
      return InkWell(
        onTap: _isPublishing ? null : _addVideo,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 76,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: boxColor,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _hairline),
          ),
          child: Row(
            children: [
              Icon(Icons.videocam_outlined, size: 28, color: accent),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _isPicking ? 'Opening…' : 'Add a video',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Record one or choose from your phone',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.add_rounded, color: colors.onSurfaceVariant),
            ],
          ),
        ),
      );
    }

    final preview = video.preview;
    final seconds = video.seconds;
    final uploading = video.status == PostVideoStatus.uploading;
    final String status;
    var statusColor = colors.onSurfaceVariant;
    switch (video.status) {
      case PostVideoStatus.checking:
        status = 'Checking the video…';
      case PostVideoStatus.uploading:
        final size = video.bytes == null
            ? ''
            : ' of ${PostVideo.megabytes(video.bytes!)}';
        status = 'Uploading… ${(video.progress * 100).floor()}%$size';
      case PostVideoStatus.ready:
        status = video.file == null
            ? 'On this post'
            : 'Uploaded. It will play in the feed.';
        statusColor = accent;
      case PostVideoStatus.failed:
        status = video.error ?? "The video couldn't be uploaded.";
        statusColor = colors.error;
    }

    final Widget thumb;
    if (preview != null && preview.value.isInitialized) {
      thumb = FittedBox(
        fit: BoxFit.cover,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(
          width: preview.value.size.width,
          height: preview.value.size.height,
          child: VideoPlayer(preview),
        ),
      );
    } else if ((video.posterUrl ?? '').isNotEmpty) {
      thumb = PropertyImage(path: video.posterUrl!, fit: BoxFit.cover);
    } else {
      thumb = const ColoredBox(
        color: Colors.black,
        child: Icon(Icons.movie_outlined, color: Colors.white70, size: 28),
      );
    }

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: boxColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: video.failed ? colors.error : _hairline),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 84,
              height: 112,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  thumb,
                  if (video.isBusy)
                    ColoredBox(
                      color: Colors.black45,
                      child: Center(
                        child: SizedBox(
                          width: 34,
                          height: 34,
                          child: CircularProgressIndicator(
                            value: uploading
                                ? (video.progress < 0.02
                                      ? 0.02
                                      : video.progress)
                                : null,
                            strokeWidth: 3,
                            color: Colors.white,
                            backgroundColor: Colors.white24,
                          ),
                        ),
                      ),
                    ),
                  if (seconds != null)
                    Positioned(
                      left: 6,
                      bottom: 6,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          PostVideo.clock(seconds),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  if (video.isReady)
                    const Positioned(
                      right: 6,
                      top: 6,
                      child: Icon(
                        Icons.check_circle_rounded,
                        color: Color(0xFFFFB000),
                        size: 20,
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  video.failed ? 'Video not added' : 'Video',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    status,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.35,
                      color: statusColor,
                    ),
                  ),
                ),
                if (uploading)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: LinearProgressIndicator(
                      value: video.progress,
                      minHeight: 4,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 2,
                  children: [
                    if (video.canRetry && video.file != null)
                      TextButton(
                        onPressed: video.start,
                        child: const Text('Try again'),
                      ),
                    TextButton(
                      onPressed: _isPublishing ? null : _addVideo,
                      child: const Text('Replace'),
                    ),
                    TextButton(
                      onPressed: _isPublishing ? null : _removeVideo,
                      style: TextButton.styleFrom(
                        foregroundColor: colors.onSurfaceVariant,
                      ),
                      child: const Text('Remove'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _photos(ColorScheme colors) {
    return InkWell(
      onTap: _isPublishing ? null : _pickImages,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        constraints: const BoxConstraints(minHeight: 120),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _dark ? const Color(0xFF1A1A1A) : colors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _hairline),
        ),
        child: _images.isEmpty
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.add_photo_alternate_outlined,
                      size: 30,
                      color: plotPostTextAccent(context, colors.primary),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _isPicking
                          ? 'Opening your photos…'
                          : 'Add photos of the property',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'The first one is the cover',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              )
            : Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (index, path) in _images.indexed)
                    Stack(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: PropertyImage(
                            path: path,
                            width: 84,
                            height: 105,
                            fit: BoxFit.cover,
                          ),
                        ),
                        if (index == 0)
                          Positioned(
                            left: 4,
                            bottom: 4,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.6),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: const Text(
                                'Cover',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                        Positioned(
                          top: 0,
                          right: 0,
                          child: IconButton(
                            tooltip: 'Remove photo',
                            onPressed: () => setState(() {
                              _images.removeAt(index);
                              _photoFiles.removeAt(index);
                            }),
                            style: IconButton.styleFrom(
                              minimumSize: const Size(36, 36),
                            ),
                            icon: Container(
                              padding: const EdgeInsets.all(3),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.7),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.close_rounded,
                                size: 14,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  if (_images.length < 8)
                    Semantics(
                      button: true,
                      label: 'Add more photos',
                      child: InkWell(
                        onTap: _pickImages,
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          width: 84,
                          height: 105,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: _hairline),
                          ),
                          child: Icon(
                            Icons.add_rounded,
                            color: plotPostTextAccent(context, colors.primary),
                            size: 28,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final missing = _missing;
    final detected = _detectedPlatform(_socialUrl.text);
    final preview = _priceText.isEmpty ? null : priceLabel(_priceText, _deal);
    final areas = [...keralaLocalities[_district]!, _otherAreaChoice];

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.scaffoldBackgroundColor,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleSpacing: 0,
        leading: IconButton(
          tooltip: 'Close',
          icon: Icon(Icons.close_rounded, color: colors.onSurface),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          _editing ? 'Edit post' : 'New post',
          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
        ),
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            _segmented<PostMode>(
              const [
                ('Photos & video', PostMode.directPost),
                ('Share a link', PostMode.directLink),
              ],
              _postMode,
              (mode) => setState(() => _postMode = mode),
              height: 42,
            ),

            if (_postMode == PostMode.directLink) ...[
              _label('Link to your post or video'),
              TextFormField(
                controller: _socialUrl,
                keyboardType: TextInputType.url,
                autocorrect: false,
                decoration: const InputDecoration(
                  hintText: 'Paste an Instagram, Facebook or YouTube link',
                  prefixIcon: Icon(Icons.link_rounded, size: 20),
                ),
                validator: (_) => _linkLooksValid
                    ? null
                    : 'Paste a link that starts with https://',
              ),
              if (_linkLooksValid) ...[
                const SizedBox(height: 10),
                if (detected != null)
                  Row(
                    children: [
                      Icon(
                        Icons.check_circle_rounded,
                        size: 18,
                        color: plotPostTextAccent(context, colors.primary),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'From $detected',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: colors.onSurface,
                        ),
                      ),
                    ],
                  )
                else ...[
                  Text(
                    'Where is this link from?',
                    style: TextStyle(
                      fontSize: 13.5,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final platform in const [
                        'Instagram',
                        'Facebook',
                        'YouTube',
                        'Other',
                      ])
                        _choice(
                          platform,
                          _platformChoice == platform,
                          () => setState(() => _platformChoice = platform),
                        ),
                    ],
                  ),
                ],
              ],
              _label('Your copy of the video', note: 'Optional'),
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  "Have the video on your phone? Add it here too and it plays right in PlotPost's feed. Up to 60 seconds.",
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.4,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
              _videoSection(colors),
            ] else ...[
              _label('Photos', note: '${_images.length} of 8'),
              _photos(colors),
              _label('Video', note: 'Optional · up to 60 seconds'),
              _videoSection(colors),
            ],

            _label('Title'),
            TextFormField(
              controller: _title,
              textCapitalization: TextCapitalization.sentences,
              maxLength: 120,
              decoration: const InputDecoration(
                hintText: 'e.g. 10 cent plot near Chevayur, road on two sides',
                counterText: '',
              ),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Add a title' : null,
            ),

            _label('Property type'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final type in _types)
                  _choice(
                    type,
                    _type == type,
                    () => setState(() => _type = type),
                  ),
              ],
            ),

            _label('Sale or rent'),
            _segmented<String>(
              const [('For sale', 'For sale'), ('For rent', 'For rent')],
              _deal,
              (deal) => setState(() => _deal = deal),
            ),

            _label(
              'Price',
              note: preview == null ? 'Optional' : 'Shows as $preview',
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _priceAmount,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      hintText: _isRent
                          ? 'Rent per month, e.g. 25000'
                          : (_priceUnit == 'L' ? 'e.g. 38' : 'e.g. 1.2'),
                      prefixText: '₹ ',
                      suffixText: _isRent ? '/month' : null,
                      errorText: _priceProblem,
                      helperText:
                          _priceAmount.text.trim().isEmpty && _oldPrice == null
                          ? 'Leave empty for "Price on request"'
                          : null,
                    ),
                  ),
                ),
                if (!_isRent) ...[
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 132,
                    child: _segmented<String>(
                      const [('Lakh', 'L'), ('Crore', 'Cr')],
                      _priceUnit,
                      (unit) => setState(() => _priceUnit = unit),
                    ),
                  ),
                ],
              ],
            ),
            if (_oldPrice != null && _priceAmount.text.trim().isEmpty)
              _keptAsWritten(
                'Now "$_oldPrice". Type a new price to replace it.',
                'Remove price',
                () => setState(() => _oldPrice = null),
              ),

            _label('District'),
            DropdownButtonFormField<String>(
              value: _district,
              isExpanded: true,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.map_outlined, size: 20),
              ),
              items: [
                for (final district in keralaLocalities.keys)
                  DropdownMenuItem(value: district, child: Text(district)),
              ],
              onChanged: (value) {
                if (value == null || value == _district) return;
                setState(() {
                  _district = value;
                  _locality = null;
                });
              },
            ),

            _label('Area'),
            DropdownButtonFormField<String>(
              key: ValueKey('area-$_district'),
              value: _locality,
              isExpanded: true,
              hint: const Text('Choose the area'),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.location_on_outlined, size: 20),
              ),
              items: [
                for (final area in areas)
                  DropdownMenuItem(value: area, child: Text(area)),
              ],
              onChanged: (value) => setState(() => _locality = value),
              validator: (value) => value == null ? 'Choose the area' : null,
            ),
            if (_locality == _otherAreaChoice) ...[
              const SizedBox(height: 10),
              TextFormField(
                controller: _otherArea,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  hintText: 'Area name in $_district',
                ),
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? 'Type the area name' : null,
              ),
            ],

            _label('Description', note: 'Optional'),
            TextFormField(
              controller: _description,
              minLines: 3,
              maxLines: 6,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'Road access, nearby places, documents, anything a buyer should know',
              ),
            ),

            _section('Details'),
            _label('Size', note: 'Optional', top: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _areaAmount,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: InputDecoration(
                      hintText: _areaUnit == 'sq ft' ? 'e.g. 1850' : 'e.g. 10',
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                SizedBox(
                  width: 132,
                  child: DropdownButtonFormField<String>(
                    value: _areaUnit,
                    isExpanded: true,
                    items: const [
                      DropdownMenuItem(value: 'cents', child: Text('cents')),
                      DropdownMenuItem(value: 'sq ft', child: Text('sq ft')),
                      DropdownMenuItem(value: 'acres', child: Text('acres')),
                    ],
                    onChanged: (unit) =>
                        setState(() => _areaUnit = unit ?? _areaUnit),
                  ),
                ),
              ],
            ),
            if (_oldSize != null && _areaAmount.text.trim().isEmpty)
              _keptAsWritten(
                'Now "$_oldSize". Type a new size to replace it.',
                'Remove size',
                () => setState(() => _oldSize = null),
              ),
            if (_type != 'Plot')
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _label('Bedrooms', note: 'Optional'),
                        TextFormField(
                          controller: _bedrooms,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            hintText: 'e.g. 3',
                            prefixIcon: Icon(Icons.bed_outlined, size: 20),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _label('Bathrooms', note: 'Optional'),
                        TextFormField(
                          controller: _bathrooms,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            hintText: 'e.g. 2',
                            prefixIcon: Icon(Icons.bathtub_outlined, size: 20),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

            _section('Your contact'),
            _label('Name shown on the post', top: 12),
            TextFormField(
              controller: _seller,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                hintText: 'Your name or agency',
                prefixIcon: Icon(Icons.person_outline_rounded, size: 20),
              ),
            ),
            _label('Phone number', note: 'Buyers call or WhatsApp this'),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                hintText: 'e.g. +91 98950 00000',
                prefixIcon: Icon(Icons.phone_outlined, size: 20),
              ),
              validator: (_) => _phoneOk ? null : 'Enter a valid phone number',
            ),
          ],
        ),
      ),
      // The one Share button, always in reach.
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 10),
          decoration: BoxDecoration(
            color: theme.scaffoldBackgroundColor,
            border: Border(top: BorderSide(color: _hairline)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if ((missing.isNotEmpty || _videoBlocker != null) &&
                  !_isPublishing)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    missing.isNotEmpty
                        ? 'Add ${_joinMissing(missing)} to ${_editing ? 'save' : 'share'}'
                        : _videoBlocker!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              PlotPostGradientButton(
                height: 50,
                borderRadius: 12,
                isLoading: _isPublishing,
                onPressed: missing.isEmpty && _videoBlocker == null
                    ? _publish
                    : null,
                child: Text(_editing ? 'Save changes' : 'Share post'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ["a photo", "a title", "the area"] -> "a photo, a title and the area"
  String _joinMissing(List<String> items) {
    if (items.length == 1) return items.first;
    return '${items.sublist(0, items.length - 1).join(', ')} and ${items.last}';
  }
}
