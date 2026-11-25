import 'property_post.dart';

/// An enquiry from the Show Interest screen, as the server returns it:
/// one a buyer sent you (Buyer Inquiries) or one you sent.
class Enquiry {
  const Enquiry({
    required this.id,
    required this.postTitle,
    required this.seller,
    required this.name,
    required this.phone,
    required this.message,
    required this.contactMethod,
    this.email = '',
    this.wantsVisit = false,
    this.status = 'Pending',
    this.isUnread = false,
    this.sentAt,
    this.post,
    this.buyerUserId,
  });

  final String id;
  final String postTitle, seller, name, phone, email, message, contactMethod;
  final bool wantsVisit;
  final String status;
  final bool isUnread;
  final DateTime? sentAt;

  /// A short copy of the property (title, price, location, photo). Null when
  /// the post was deleted. Fetch the full post before opening its page.
  final PropertyPost? post;

  /// The buyer's account, or null when they sent it without one.
  final String? buyerUserId;

  String? get postId => post?.id;

  factory Enquiry.fromJson(Map<String, dynamic> json) {
    String text(String key, [String fallback = '']) {
      final value = json[key]?.toString() ?? '';
      return value.isEmpty ? fallback : value;
    }

    final postJson = json['post'] is Map<String, dynamic>
        ? json['post'] as Map<String, dynamic>
        : null;
    final postTitle = text('postTitle', postJson?['title']?.toString() ?? '');
    final buyer = json['buyerUserId']?.toString() ?? '';

    return Enquiry(
      id: PropertyPost.idOf(json) ?? '',
      postTitle: postTitle,
      seller: text('seller'),
      name: text('name', 'Buyer'),
      phone: text('phone'),
      email: text('email'),
      message: text('message'),
      contactMethod: text('contactMethod', 'Phone call'),
      wantsVisit: json['wantsVisit'] == true,
      status: text('status', 'Pending'),
      isUnread: json['isUnread'] == true,
      sentAt: DateTime.tryParse(text('sentAt', text('createdAt'))),
      post: postJson == null
          ? null
          : PropertyPost.fromJson({
              ...postJson,
              'title': postJson['title'] ?? postTitle,
              'seller': text('seller'),
            }),
      buyerUserId: buyer.isEmpty ? null : buyer,
    );
  }
}
