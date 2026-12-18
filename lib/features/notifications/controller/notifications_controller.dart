import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../services/sources/zynk_backend_service.dart';
import '../../auth/controller/auth_controller.dart';

class ZynkNotification {
  const ZynkNotification({
    required this.id,
    required this.type,
    required this.actorName,
    required this.title,
    required this.body,
    required this.isRead,
    required this.createdAt,
    this.actorId,
    this.actorPhotoUrl,
    this.targetRoute,
  });

  final String id;
  final String type;
  final String? actorId;
  final String actorName;
  final String? actorPhotoUrl;
  final String title;
  final String body;
  final String? targetRoute;
  final bool isRead;
  final DateTime createdAt;

  ZynkNotification copyWith({bool? isRead}) => ZynkNotification(
        id: id,
        type: type,
        actorId: actorId,
        actorName: actorName,
        actorPhotoUrl: actorPhotoUrl,
        title: title,
        body: body,
        targetRoute: targetRoute,
        isRead: isRead ?? this.isRead,
        createdAt: createdAt,
      );

  factory ZynkNotification.fromMap(Map<String, dynamic> map) {
    final rawDate = (map['createdAt'] as String?) ?? '';
    return ZynkNotification(
      id: (map['id'] ?? '').toString(),
      type: (map['type'] as String?) ?? 'info',
      actorId: map['actorId'] as String?,
      actorName: (map['actorName'] as String?) ?? 'Zynk Music',
      actorPhotoUrl: map['actorPhotoUrl'] as String?,
      title: (map['title'] as String?) ?? 'Notificação',
      body: (map['body'] as String?) ?? '',
      targetRoute: map['targetRoute'] as String?,
      isRead: map['isRead'] == true,
      createdAt: DateTime.tryParse(rawDate)?.toLocal() ?? DateTime.now(),
    );
  }
}

class NotificationsState {
  const NotificationsState({
    this.items = const [],
    this.unreadCount = 0,
    this.isLoading = false,
  });

  final List<ZynkNotification> items;
  final int unreadCount;
  final bool isLoading;

  NotificationsState copyWith({
    List<ZynkNotification>? items,
    int? unreadCount,
    bool? isLoading,
  }) =>
      NotificationsState(
        items: items ?? this.items,
        unreadCount: unreadCount ?? this.unreadCount,
        isLoading: isLoading ?? this.isLoading,
      );
}

class NotificationsController extends Notifier<NotificationsState> {
  @override
  NotificationsState build() {
    ref.watch(authControllerProvider.select((s) => s.user?.id));
    Future.microtask(refresh);
    return const NotificationsState();
  }

  String? get _currentUserId {
    final user = ref.read(authControllerProvider).user;
    if (user == null || !user.canSyncCloud || user.id.isEmpty) return null;
    return user.id;
  }

  Future<void> refresh({bool silent = true}) async {
    final uid = _currentUserId;
    if (uid == null) {
      state = const NotificationsState();
      return;
    }
    if (!silent) {
      state = state.copyWith(isLoading: true);
    }
    try {
      final baseUrl = ref.read(backendUrlProvider);
      final resp = await http
          .get(
            Uri.parse(
              '$baseUrl/api/notifications?userId=${Uri.encodeQueryComponent(uid)}',
            ),
          )
          .timeout(const Duration(seconds: 10));
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        final rawList = (data['notifications'] as List<dynamic>?) ?? const [];
        final items = rawList
            .whereType<Map<String, dynamic>>()
            .map(ZynkNotification.fromMap)
            .toList();
        final unread = (data['unreadCount'] as num?)?.toInt() ??
            items.where((n) => !n.isRead).length;
        state = NotificationsState(
          items: items,
          unreadCount: unread,
          isLoading: false,
        );
        return;
      }
    } catch (_) {}
    if (!silent) {
      state = state.copyWith(isLoading: false);
    }
  }

  Future<void> markAsRead(String id) async {
    final uid = _currentUserId;
    if (uid == null || id.isEmpty) return;
    final updated = state.items
        .map((n) => n.id == id ? n.copyWith(isRead: true) : n)
        .toList();
    state = state.copyWith(
      items: updated,
      unreadCount: updated.where((n) => !n.isRead).length,
    );
    try {
      final baseUrl = ref.read(backendUrlProvider);
      await http
          .post(
            Uri.parse('$baseUrl/api/notifications/read'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'userId': uid, 'id': id}),
          )
          .timeout(const Duration(seconds: 8));
    } catch (_) {}
  }

  Future<void> markAllAsRead() async {
    final uid = _currentUserId;
    if (uid == null) return;
    final updated = state.items.map((n) => n.copyWith(isRead: true)).toList();
    state = state.copyWith(items: updated, unreadCount: 0);
    try {
      final baseUrl = ref.read(backendUrlProvider);
      await http
          .post(
            Uri.parse('$baseUrl/api/notifications/read'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'userId': uid}),
          )
          .timeout(const Duration(seconds: 8));
    } catch (_) {}
  }

  Future<void> deleteNotification(String id) async {
    final uid = _currentUserId;
    if (uid == null || id.isEmpty) return;
    final updated = state.items.where((n) => n.id != id).toList();
    state = state.copyWith(
      items: updated,
      unreadCount: updated.where((n) => !n.isRead).length,
    );
    try {
      final baseUrl = ref.read(backendUrlProvider);
      await http
          .delete(
            Uri.parse(
              '$baseUrl/api/notifications?userId=${Uri.encodeQueryComponent(uid)}&id=${Uri.encodeQueryComponent(id)}',
            ),
          )
          .timeout(const Duration(seconds: 8));
    } catch (_) {}
  }

  Future<void> clearAll() async {
    final uid = _currentUserId;
    if (uid == null) return;
    state = const NotificationsState();
    try {
      final baseUrl = ref.read(backendUrlProvider);
      await http
          .delete(
            Uri.parse(
              '$baseUrl/api/notifications?userId=${Uri.encodeQueryComponent(uid)}',
            ),
          )
          .timeout(const Duration(seconds: 8));
    } catch (_) {}
  }
}

final notificationsProvider =
    NotifierProvider<NotificationsController, NotificationsState>(
  NotificationsController.new,
);
