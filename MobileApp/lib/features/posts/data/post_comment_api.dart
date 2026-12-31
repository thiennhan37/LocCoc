import '../../users/data/user_api_client.dart';

enum CommentView {
  standard('DEFAULT'),
  expanded('EXPANDED'),
  all('ALL');

  const CommentView(this.apiValue);
  final String apiValue;

  String get query => this == standard ? '' : '?view=$apiValue';
}

enum CommentAuthorAction {
  confirm('CONFIRM'),
  requestReview('REQUEST_REVIEW'),
  retry('RETRY');

  const CommentAuthorAction(this.apiValue);
  final String apiValue;
}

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
    this.moderationStatus = 'APPROVED',
    this.displayLevel,
    this.contentVersion = 1,
    this.moderationAction,
    this.canRequestReview = false,
    this.reviewRequested = false,
  });

  factory PostComment.fromJson(Map<String, dynamic> json) => PostComment(
    id: json['id'] as String,
    authorName: json['authorName'] as String,
    body: json['body'] as String,
    createdAt: DateTime.parse(json['createdAt'] as String),
    editedAt: DateTime.tryParse(json['editedAt'] as String? ?? ''),
    replyCount: json['replyCount'] as int,
    canEdit: json['canEdit'] as bool,
    moderationStatus: json['moderationStatus'] as String? ?? 'APPROVED',
    canHide: json['canHide'] as bool,
    displayLevel: json['displayLevel'] as String?,
    contentVersion: json['contentVersion'] as int? ?? 1,
    moderationAction: json['moderationAction'] as String?,
    canRequestReview: json['canRequestReview'] as bool? ?? false,
    reviewRequested: json['reviewRequested'] as bool? ?? false,
  );

  final String id;
  final String authorName;
  final String body;
  final String moderationStatus;
  final String? displayLevel;
  final int contentVersion;
  final String? moderationAction;
  final bool canRequestReview;
  final bool reviewRequested;
  final DateTime createdAt;
  final DateTime? editedAt;
  final int replyCount;
  final bool canEdit;
  final bool canHide;
}

typedef PostCommentPage = ({
  List<PostComment> items,
  String? nextCursor,
  bool canViewAll,
  int? commentCount,
});

abstract interface class PostCommentsRepository {
  Future<PostCommentPage> list(
    String postId, {
    String? parentId,
    String? cursor,
    CommentView view = CommentView.standard,
    int? limit,
  });
  Future<PostComment> create(
    String postId,
    String requestId,
    String body, {
    String? parentId,
    CommentView view = CommentView.standard,
  });
  Future<PostComment> edit(
    String postId,
    String commentId,
    String body, {
    CommentView view = CommentView.standard,
  });
  Future<PostComment> moderate(
    String postId,
    PostComment comment,
    CommentAuthorAction action, {
    CommentView view = CommentView.standard,
  });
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
    CommentView view = CommentView.standard,
    int? limit,
  }) async {
    final query = Uri(
      queryParameters: {
        'parentId': ?parentId,
        'cursor': ?cursor,
        if (limit != null) 'limit': '$limit',
        if (view != CommentView.standard) 'view': view.apiValue,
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
      canViewAll: data['canViewAll'] as bool? ?? false,
      commentCount: data['commentCount'] as int?,
    );
  }

  @override
  Future<PostComment> create(
    String postId,
    String requestId,
    String body, {
    String? parentId,
    CommentView view = CommentView.standard,
  }) async {
    final data = await users.request(
      'POST',
      '${_path(postId)}${view.query}',
      area: 'posts',
      body: {'requestId': requestId, 'body': body, 'parentId': ?parentId},
    );
    return PostComment.fromJson(data);
  }

  @override
  Future<PostComment> edit(
    String postId,
    String commentId,
    String body, {
    CommentView view = CommentView.standard,
  }) async {
    final data = await users.request(
      'PATCH',
      '${_path(postId, commentId)}${view.query}',
      area: 'posts',
      body: {'body': body},
    );
    return PostComment.fromJson(data);
  }

  @override
  Future<PostComment> moderate(
    String postId,
    PostComment comment,
    CommentAuthorAction action, {
    CommentView view = CommentView.standard,
  }) async {
    final data = await users.request(
      'PUT',
      '${_path(postId, comment.id)}/moderation${view.query}',
      area: 'posts',
      body: {
        'contentVersion': comment.contentVersion,
        'action': action.apiValue,
      },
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
