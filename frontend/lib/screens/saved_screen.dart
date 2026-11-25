import 'package:flutter/material.dart';

import '../widgets/empty_state.dart';

import '../models/property_post.dart';
import '../widgets/property_post_card.dart';

class SavedScreen extends StatefulWidget {
  const SavedScreen({
    super.key,
    required this.posts,
    required this.onOpen,
    required this.onRemove,
    this.isLoading = false,
    this.error,
    this.onRefresh,
    this.onBrowse,
  });

  final List<PropertyPost> posts;
  final ValueChanged<PropertyPost> onOpen;
  final ValueChanged<PropertyPost> onRemove;
  final bool isLoading;

  /// Shown with a Retry button when the saved list couldn't be loaded.
  final String? error;

  /// Reloads the saved list (pull to refresh and Retry).
  final Future<void> Function()? onRefresh;

  /// "Browse nearby" on the empty screen goes back to Home.
  final VoidCallback? onBrowse;

  @override
  State<SavedScreen> createState() => _SavedScreenState();
}

class _SavedScreenState extends State<SavedScreen> {
  String _activeCategory = 'All';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final categories = ['All', 'Plot', 'House', 'Villa', 'Flat', 'Commercial'];

    final filteredPosts = widget.posts.where((post) {
      if (_activeCategory == 'All') return true;
      return post.type == _activeCategory;
    }).toList();

    return RefreshIndicator(
      color: theme.colorScheme.primary,
      onRefresh: widget.onRefresh ?? () async {},
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          // Instagram Saved Header Bar
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'Saved',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF262626)
                              : const Color(0xFFEFEFEF),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${widget.posts.length} ${widget.posts.length == 1 ? 'item' : 'items'}',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Category Filter Chips
                  if (widget.posts.isNotEmpty)
                    SizedBox(
                      height: 34,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: categories.map((category) {
                          final isSelected = _activeCategory == category;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(category),
                              selected: isSelected,
                              selectedColor: theme.colorScheme.primary
                                  .withValues(alpha: 0.18),
                              backgroundColor: isDark
                                  ? const Color(0xFF262626)
                                  : const Color(0xFFEFEFEF),
                              labelStyle: TextStyle(
                                fontSize: 12,
                                fontWeight: isSelected
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                                color: isSelected
                                    ? theme.colorScheme.primary
                                    : theme.colorScheme.onSurface,
                              ),
                              side: BorderSide(
                                color: isSelected
                                    ? theme.colorScheme.primary.withValues(
                                        alpha: 0.4,
                                      )
                                    : (isDark
                                          ? const Color(0xFF363636)
                                          : const Color(0xFFDBDBDB)),
                                width: 0.8,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              onSelected: (_) {
                                setState(() => _activeCategory = category);
                              },
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),

          // Loading State
          if (widget.isLoading)
            const SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
              ),
            )
          // Could not load
          else if (widget.error != null && widget.posts.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(32),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.cloud_off_rounded,
                        size: 46,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Could not load saved posts',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        widget.error!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      if (widget.onRefresh != null) ...[
                        const SizedBox(height: 14),
                        FilledButton.icon(
                          onPressed: widget.onRefresh,
                          icon: const Icon(Icons.refresh_rounded, size: 18),
                          label: const Text('Retry'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            )
          // Nothing saved yet
          else if (widget.posts.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: EmptyState(
                  icon: Icons.bookmark_border_rounded,
                  title: 'Nothing saved yet',
                  message: 'Tap the bookmark on any listing to keep it here. Only you can see what you save.',
                  actionLabel: widget.onBrowse == null ? null : 'Browse nearby',
                  onAction: widget.onBrowse,
                ),
              ),
            )
          // Filtered Empty State
          else if (filteredPosts.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.bookmark_remove_outlined,
                      size: 42,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'No saved $_activeCategory posts',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            )
          // Bookmarked Property Posts List
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(0, 0, 0, 24),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate((context, index) {
                  final post = filteredPosts[index];
                  return PropertyPostCard(
                    key: ValueKey(post.storageKey),
                    post: post,
                    isSaved: true,
                    onTap: () => widget.onOpen(post),
                    onToggleSaved: () => widget.onRemove(post),
                  );
                }, childCount: filteredPosts.length),
              ),
            ),
        ],
      ),
    );
  }
}
