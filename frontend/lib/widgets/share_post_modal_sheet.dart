import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/property_post.dart';
import '../services/api_service.dart';
import '../theme/property_icon_helper.dart';
import 'property_image.dart';

void showSharePostModalSheet(BuildContext context, PropertyPost post) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) => SharePostModalSheet(post: post),
  );
}

class SharePostModalSheet extends StatefulWidget {
  const SharePostModalSheet({super.key, required this.post});
  final PropertyPost post;

  @override
  State<SharePostModalSheet> createState() => _SharePostModalSheetState();
}

class _SharePostModalSheetState extends State<SharePostModalSheet> {
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _sentChatIds = {};
  final Set<String> _sendingChatIds = {};

  List<Map<String, dynamic>> _chats = [];
  bool _isLoadingChats = true;

  @override
  void initState() {
    super.initState();
    _loadChats();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadChats() async {
    try {
      final res = await ApiService.getChats();
      if (res['success'] == true && res['chats'] is List) {
        if (mounted) {
          setState(() {
            _chats = List<Map<String, dynamic>>.from(res['chats']);
            _isLoadingChats = false;
          });
        }
        return;
      }
    } catch (_) {}
    if (mounted) {
      setState(() => _isLoadingChats = false);
    }
  }

  String _buildShareText() {
    final post = widget.post;
    final title = post.title.isNotEmpty ? post.title : 'Property Listing';
    final price = post.price.isNotEmpty ? 'Price: ${post.price}' : '';
    final location = post.location.isNotEmpty ? 'Location: ${post.location}' : '';
    final link = post.socialUrl.isNotEmpty
        ? post.socialUrl
        : 'https://plotpost.hedge-group.com/';

    final details = [title, price, location, link]
        .where((s) => s.isNotEmpty)
        .join('\n');

    return 'Check out this property on PlotPost:\n\n$details';
  }

  Future<void> _sendToChat(Map<String, dynamic> chat) async {
    final chatId = (chat['_id'] ?? chat['id'])?.toString();
    if (chatId == null || _sentChatIds.contains(chatId) || _sendingChatIds.contains(chatId)) return;

    setState(() => _sendingChatIds.add(chatId));

    final other = chat['other'] is Map<String, dynamic> ? chat['other'] as Map<String, dynamic> : {};
    final recipientName = other['name']?.toString() ?? 'User';

    try {
      final res = await ApiService.sendChatMessage(
        chatId,
        _buildShareText(),
        postId: widget.post.id,
      );

      if (res['success'] == true) {
        if (mounted) {
          setState(() {
            _sendingChatIds.remove(chatId);
            _sentChatIds.add(chatId);
          });
        }

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Row(
                children: [
                  const Icon(Icons.send_rounded, color: Colors.white, size: 18),
                  const SizedBox(width: 8),
                  Text('Listing sent to $recipientName in Chat.'),
                ],
              ),
              backgroundColor: const Color(0xFF1E40AF),
              duration: const Duration(seconds: 2),
            ),
          );
        }
        return;
      }
    } catch (_) {}

    if (mounted) {
      setState(() => _sendingChatIds.remove(chatId));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not send to $recipientName. Please try again.'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  void _copyLink() {
    final text = _buildShareText();
    Clipboard.setData(ClipboardData(text: text));
    Navigator.pop(context);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Row(
          children: [
            Icon(Icons.link_rounded, color: Colors.white, size: 18),
            SizedBox(width: 8),
            Text('Property details & link copied to clipboard.'),
          ],
        ),
        backgroundColor: Color(0xFF1E40AF),
      ),
    );
  }

  void _shareNative() {
    Navigator.pop(context);
    final text = _buildShareText();
    Share.share(text, subject: widget.post.title);
  }

  Future<void> _shareWhatsApp() async {
    Navigator.pop(context);
    final text = _buildShareText();
    final url = Uri.parse('https://wa.me/?text=${Uri.encodeComponent(text)}');
    try {
      final success = await launchUrl(url, mode: LaunchMode.externalApplication);
      if (!success) {
        Share.share(text, subject: widget.post.title);
      }
    } catch (_) {
      Share.share(text, subject: widget.post.title);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final query = _searchController.text.trim().toLowerCase();
    final filteredChats = _chats.where((chat) {
      final other = chat['other'] is Map<String, dynamic> ? chat['other'] as Map<String, dynamic> : {};
      final name = (other['name'] ?? '').toString().toLowerCase();
      return query.isEmpty || name.contains(query);
    }).toList();

    return Container(
      height: MediaQuery.of(context).size.height * 0.65,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1A1A1A) : theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 12),
            Container(
              width: 38,
              height: 4.5,
              decoration: BoxDecoration(
                color: isDark
                    ? const Color(0xFF383E4C)
                    : const Color(0xFFD0D7DE),
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            const SizedBox(height: 14),

            // Search Receiver Bar
            TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Search in-app chat contacts...',
                hintStyle: TextStyle(
                  fontSize: 13,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  size: 20,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                filled: true,
                fillColor: isDark
                    ? const Color(0xFF222630)
                    : const Color(0xFFF6F8FA),
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),

            const SizedBox(height: 16),

            // Horizontal Recent Quick Send Avatars
            if (_isLoadingChats)
              const SizedBox(
                height: 78,
                child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
              )
            else if (_chats.isEmpty)
              Container(
                height: 78,
                alignment: Alignment.center,
                child: Text(
                  'No in-app chats yet. Share via WhatsApp or system share!',
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              SizedBox(
                height: 78,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: filteredChats.map((chat) {
                    final chatId = (chat['_id'] ?? chat['id'])?.toString() ?? '';
                    final other = chat['other'] is Map<String, dynamic> ? chat['other'] as Map<String, dynamic> : {};
                    final name = (other['name'] ?? 'User').toString();
                    final photo = (other['profileImage'] ?? '').toString();
                    final isSent = _sentChatIds.contains(chatId);
                    final isSending = _sendingChatIds.contains(chatId);

                    return GestureDetector(
                      onTap: () => _sendToChat(chat),
                      child: Container(
                        margin: const EdgeInsets.only(right: 14),
                        width: 62,
                        child: Column(
                          children: [
                            Stack(
                              children: [
                                CircleAvatar(
                                  radius: 22,
                                  backgroundColor: theme.colorScheme.primaryContainer,
                                  child: photo.isNotEmpty
                                      ? ClipOval(child: PropertyImage(path: photo, width: 44, height: 44))
                                      : Text(
                                          name.isNotEmpty ? name[0].toUpperCase() : 'U',
                                          style: TextStyle(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w800,
                                            color: theme.colorScheme.onPrimaryContainer,
                                          ),
                                        ),
                                ),
                                if (isSent)
                                  Positioned(
                                    right: 0,
                                    bottom: 0,
                                    child: Container(
                                      padding: const EdgeInsets.all(2),
                                      decoration: const BoxDecoration(
                                        color: Color(0xFF1E40AF),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.check_rounded,
                                        size: 10,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            Text(
                              name.split(' ').first,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),

            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 12),

            // Contact List for Direct Send
            Expanded(
              child: _isLoadingChats
                  ? const Center(child: CircularProgressIndicator())
                  : filteredChats.isEmpty
                      ? Center(
                          child: Text(
                            'No matching chat contacts found.',
                            style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
                          ),
                        )
                      : ListView.builder(
                          itemCount: filteredChats.length,
                          itemBuilder: (context, index) {
                            final chat = filteredChats[index];
                            final chatId = (chat['_id'] ?? chat['id'])?.toString() ?? '';
                            final other = chat['other'] is Map<String, dynamic> ? chat['other'] as Map<String, dynamic> : {};
                            final name = (other['name'] ?? 'PlotPost User').toString();
                            final photo = (other['profileImage'] ?? '').toString();
                            final isSent = _sentChatIds.contains(chatId);
                            final isSending = _sendingChatIds.contains(chatId);

                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: CircleAvatar(
                                radius: 20,
                                backgroundColor: theme.colorScheme.secondaryContainer,
                                child: photo.isNotEmpty
                                    ? ClipOval(child: PropertyImage(path: photo, width: 40, height: 40))
                                    : Text(
                                        name.isNotEmpty ? name[0].toUpperCase() : 'U',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w800,
                                          color: theme.colorScheme.onSecondaryContainer,
                                        ),
                                      ),
                              ),
                              title: Text(
                                name,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: theme.colorScheme.onSurface,
                                ),
                              ),
                              trailing: SizedBox(
                                height: 32,
                                width: 72,
                                child: FilledButton(
                                  style: FilledButton.styleFrom(
                                    padding: EdgeInsets.zero,
                                    minimumSize: const Size(0, 32),
                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                    backgroundColor: isSent
                                        ? isDark
                                            ? const Color(0xFF2E3834)
                                            : const Color(0xFFE0EAE5)
                                        : theme.colorScheme.primary,
                                    foregroundColor: isSent
                                        ? theme.colorScheme.onSurfaceVariant
                                        : theme.colorScheme.onPrimary,
                                  ),
                                  onPressed: isSending ? null : () => _sendToChat(chat),
                                  child: isSending
                                      ? const SizedBox(
                                          width: 14,
                                          height: 14,
                                          child: CircularProgressIndicator(strokeWidth: 2),
                                        )
                                      : Text(
                                          isSent ? 'Sent' : 'Send',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                ),
                              ),
                            );
                          },
                        ),
            ),

            const Divider(height: 1),
            const SizedBox(height: 10),

            // Quick Actions: Copy Link, WhatsApp Share, System Share
            Row(
              children: [
                OutlinedButton.icon(
                  onPressed: _copyLink,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: PropertyIconHelper.copyImageAsset(
                    size: 18,
                    color: theme.colorScheme.onSurface,
                  ),
                  label: const Text('Copy'),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _shareWhatsApp,
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(
                        0xFF25D366,
                      ).withValues(alpha: 0.12),
                      foregroundColor: const Color(0xFF128C3E),
                      elevation: 0,
                      minimumSize: const Size(0, 44),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      textStyle: const TextStyle(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    icon: PropertyIconHelper.whatsappImageAsset(size: 20),
                    label: const Text('WhatsApp'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _shareNative,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(0, 44),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: PropertyIconHelper.shareImageAsset(
                      size: 18,
                      color: Colors.white,
                    ),
                    label: const Text('Share'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
          ],
        ),
      ),
    );
  }
}
