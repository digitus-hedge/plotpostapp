import 'package:flutter/material.dart';

import '../models/property_post.dart';
import '../services/api_service.dart';
import 'create_post_screen.dart';

/// Edit a listing: the New Post form, filled in with the post as it is now.
/// Saving sends the changes to the server and closes with the saved post.
class EditPostScreen extends StatelessWidget {
  const EditPostScreen({
    super.key,
    required this.post,
    required this.onPublish,
  });

  final PropertyPost post;
  final PostPublisher onPublish;

  @override
  Widget build(BuildContext context) {
    return CreatePostScreen(existing: post, onPublish: onPublish);
  }
}
