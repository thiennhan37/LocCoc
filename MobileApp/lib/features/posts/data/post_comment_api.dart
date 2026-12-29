import '../../users/data/user_api_client.dart';

class PostComment {
  const PostComment({
    required this.id,
    required this.authorName,
    required this.body,
    required this.createdAt,
    required this.replyCount,
    required this.canEdit,
    required this.canHide,
    this.editedAt,
  });

  factory PostComment.fromJson(Map<String, dynamic> json) => PostComment(
    id: json['id'] as String,
    authorName: json['authorName'] as String,
    body: json['body'] as String,
    createdAt: DateTime.parse(json['createdAt'] as String),
    editedAt: DateTime.tryParse(json['editedAt'] as String? ?? ''),
    replyCount: json['replyCount'] as int,
    canEdit: json['canEdit'] as bool,
    canHide: json['canHide'] as bool,
  );

  final String id;
  final String authorName;
  final String body;
  final DateTime createdAt;
  final DateTime? editedAt;
  final int replyCount;
  final bool canEdit;
  final bool canHide;
}

typedef PostCommentPage = ({List<PostComment> items, String? nextCursor});

abstract interface class PostCommentsRepository {
  Future<PostCommentPage> list(
    String postId, {
    String? parentId,
    String? cursor,
  });
  Future<PostComment> create(
    String postId,
    String requestId,
    String body, {
    String? parentId,
  });
  Future<PostComment> edit(String postId, String commentId, String body);
  Future<void> delete(String postId, String commentId);
  Future<void> hide(String postId, String commentId);
}

class PostCommentApi implements PostCommentsRepository {
  PostCommentApi(this.users);

  final UserApiClient users;

  String _path(String postId, [String? commentId]) {
    final base = '${Uri.encodeComponent(postId)}/comments';
    return commentId == null ? base : '$base/${Uri.encodeComponent(commentId)}';
  }

  @override
  Future<PostCommentPage> list(
    String postId, {
    String? parentId,
    String? cursor,
  }) async {
    final query = Uri(
      queryParameters: {
        'parentId': ?parentId,
        'cursor': ?cursor,
      },
    ).query;
    final data = await users.request(
      'GET',
      '${_path(postId)}${query.isEmpty ? '' : '?$query'}',
      area: 'posts',
    );
    return (
      items: (data['items'] as List<dynamic>)
          .map((item) => PostComment.fromJson(item as Map<String, dynamic>))
          .toList(),
      nextCursor: data['nextCursor'] as String?,
    );
  }

  @override
  Future<PostComment> create(
    String postId,
    String requestId,
    String body, {
    String? parentId,
  }) async {
    final data = await users.request(
      'POST',
      _path(postId),
      area: 'posts',
      body: {
        'requestId': requestId,
        'body': body,
        'parentId': ?parentId,
      },
    );
    return PostComment.fromJson(data);
  }

  @override
  Future<PostComment> edit(String postId, String commentId, String body) async {
    final data = await users.request(
      'PATCH',
      _path(postId, commentId),
      area: 'posts',
      body: {'body': body},
    );
    return PostComment.fromJson(data);
  }

  @override
  Future<void> delete(String postId, String commentId) async {
    await users.request('DELETE', _path(postId, commentId), area: 'posts');
  }

  @override
  Future<void> hide(String postId, String commentId) async {
    await users.request(
      'PUT',
      '${_path(postId, commentId)}/hidden',
      area: 'posts',
    );
  }
}
