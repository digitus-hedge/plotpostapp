import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../services/api_client.dart';
import '../utils/image_urls.dart';

Widget _fadeIn(
  BuildContext context,
  Widget child,
  int? frame,
  bool wasSynchronouslyLoaded,
) {
  if (wasSynchronouslyLoaded) return child;
  return AnimatedOpacity(
    opacity: frame == null ? 0 : 1,
    duration: const Duration(milliseconds: 220),
    curve: Curves.easeOut,
    child: child,
  );
}

class PropertyImage extends StatelessWidget {
  const PropertyImage({
    super.key,
    required this.path,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.cacheWidth,
    this.errorBuilder,
  });

  final String path;
  final BoxFit fit;
  final double? width;
  final double? height;
  final int? cacheWidth;
  final ImageErrorWidgetBuilder? errorBuilder;

  @override
  Widget build(BuildContext context) {
    String trimmed = path.trim();
    if (trimmed.isEmpty) {
      return errorBuilder?.call(context, 'Empty path', StackTrace.current) ??
          Container(
            color: Colors.grey.shade300,
            child: const Icon(Icons.apartment_rounded, color: Colors.grey),
          );
    }

    // Convert local development or relative image paths
    if (trimmed.startsWith('/')) {
      final host = ApiClient.baseUrl.replaceFirst(RegExp(r'/api/?$'), '');
      trimmed = '$host$trimmed';
    } else if (trimmed.contains('localhost:') || trimmed.contains('10.0.2.2:') || trimmed.contains('127.0.0.1:')) {
      trimmed = trimmed.replaceFirst(
        RegExp(r'http://(localhost|10\.0\.2\.2|127\.0\.0\.1):\d+'),
        'https://plotpost.hedge-group.com',
      );
    }

    if (trimmed.startsWith('data:image/')) {
      final separator = trimmed.indexOf(',');
      if (separator > 0) {
        try {
          final bytes = base64Decode(trimmed.substring(separator + 1));
          return Image.memory(
            bytes,
            fit: fit,
            width: width,
            height: height,
            cacheWidth: cacheWidth,
            errorBuilder: errorBuilder,
          );
        } catch (e, stack) {
          return errorBuilder?.call(context, e, stack) ??
              Container(
                color: Colors.grey.shade300,
                child: const Icon(
                  Icons.broken_image_outlined,
                  color: Colors.grey,
                ),
              );
        }
      }
    }

    if (trimmed.startsWith('assets/')) {
      return Image.asset(
        trimmed,
        fit: fit,
        width: width,
        height: height,
        cacheWidth: cacheWidth,
        errorBuilder: errorBuilder,
      );
    }

    final uri = Uri.tryParse(trimmed);
    if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
      // With a known display width, Cloudinary sends a smaller copy.
      final url = cacheWidth != null
          ? cloudinarySized(trimmed, cacheWidth!)
          : trimmed;
      final dark = Theme.of(context).brightness == Brightness.dark;
      return ColoredBox(
        // Shown until the photo arrives, then the photo fades in over it.
        color: dark ? const Color(0xFF1F1F1F) : const Color(0xFFECE7E0),
        child: Image.network(
          url,
          fit: fit,
          width: width,
          height: height,
          cacheWidth: cacheWidth,
          errorBuilder: errorBuilder,
          frameBuilder: _fadeIn,
        ),
      );
    }

    if (kIsWeb) {
      return Image.network(
        trimmed,
        fit: fit,
        width: width,
        height: height,
        cacheWidth: cacheWidth,
        errorBuilder: errorBuilder,
      );
    }

    return Image.file(
      File(trimmed),
      fit: fit,
      width: width,
      height: height,
      cacheWidth: cacheWidth,
      errorBuilder: (context, error, stackTrace) {
        if (errorBuilder != null) {
          return errorBuilder!(context, error, stackTrace);
        }
        return Container(
          color: Colors.grey.shade300,
          child: const Icon(Icons.broken_image_outlined, color: Colors.grey),
        );
      },
    );
  }
}
