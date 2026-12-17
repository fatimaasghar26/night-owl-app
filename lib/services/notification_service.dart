import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../models/app_notification.dart';
import '../screens/notification_router.dart';
import '../utils/constants.dart';
import '../utils/theme.dart';
import 'db.dart';
import 'user_service.dart';

/// Push notifications (FCM) plus local notifications for the in-app inbox.
///
/// Every alert is written to users/{uid}/notifications. While the app is
/// running, this service listens to that inbox and shows a local notification;
/// when the app is closed, the Cloud Function in /functions delivers it via FCM.
class NotificationService with WidgetsBindingObserver {
  NotificationService._();
  static final instance = NotificationService._();

  static const _channel = AndroidNotificationChannel(
    'night_owl_alerts',
    'Night Owl alerts',
    description: 'Matches, messages and safety alerts',
    importance: Importance.max,
  );

  final navigatorKey = GlobalKey<NavigatorState>();
  final _local = FlutterLocalNotificationsPlugin();

  /// Chat currently on screen; its messages don't raise a notification.
  String? activeChatSessionId;

  bool _foreground = true;
  String? _uid;
  String? _token;
  StreamSubscription? _inboxSub;
  StreamSubscription? _tokenSub;
  Map<String, dynamic>? _pendingOpen;
  int _nextId = 0;

  Future<void> init() async {
    WidgetsBinding.instance.addObserver(this);

    await _local.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(),
      ),
      onDidReceiveNotificationResponse: (r) => _openPayload(r.payload),
    );
    final android =
        _local.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await android?.createNotificationChannel(_channel);
    await android?.requestNotificationsPermission();

    final launch = await _local.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp ?? false) {
      _openPayload(launch!.notificationResponse?.payload);
    }

    try {
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission();
      FirebaseMessaging.onMessageOpenedApp.listen((m) => open(m.data));
      final initial = await messaging.getInitialMessage();
      if (initial != null) open(initial.data);
    } catch (e) {
      debugPrint('FCM unavailable: $e');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
  }

  /// Called once the signed-in user's profile is ready.
  Future<void> attach(String uid) async {
    if (_uid == uid) return;
    await detach();
    _uid = uid;

    try {
      _token = await FirebaseMessaging.instance.getToken();
      if (_token != null) await UserService.instance.addFcmToken(uid, _token!);
      _tokenSub = FirebaseMessaging.instance.onTokenRefresh.listen((t) {
        _token = t;
        UserService.instance.addFcmToken(uid, t);
      });
    } catch (e) {
      debugPrint('Could not register FCM token: $e');
    }

    _inboxSub = Db.notifications(uid)
        .where('createdAt', isGreaterThan: Timestamp.now())
        .snapshots()
        .listen((snap) {
      for (final change in snap.docChanges) {
        if (change.type == DocumentChangeType.added) {
          _maybeShow(AppNotification.fromDoc(change.doc));
        }
      }
    }, onError: (Object e) => debugPrint('Inbox listener error: $e'));

    if (_pendingOpen != null) {
      final data = _pendingOpen!;
      _pendingOpen = null;
      WidgetsBinding.instance.addPostFrameCallback((_) => open(data));
    }
  }

  Future<void> detach() async {
    await _inboxSub?.cancel();
    await _tokenSub?.cancel();
    _inboxSub = null;
    _tokenSub = null;
    if (_uid != null && _token != null) {
      try {
        await UserService.instance.removeFcmToken(_uid!, _token!);
      } catch (_) {}
    }
    _uid = null;
    _token = null;
  }

  void _maybeShow(AppNotification n) {
    // With Cloud Functions deployed, FCM already shows background notifications.
    if (!_foreground && AppConfig.cloudFunctionsDeployed) return;
    if (n.type == NotificationType.message && n.sessionId == activeChatSessionId) return;
    final safety = NotificationType.isSafety(n.type);
    _local.show(
      id: _nextId++,
      title: n.title,
      body: n.body,
      payload: jsonEncode(n.toPayload()),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _channel.id,
          _channel.name,
          channelDescription: _channel.description,
          importance: Importance.max,
          priority: Priority.high,
          category: safety ? AndroidNotificationCategory.alarm : AndroidNotificationCategory.message,
          color: safety ? AppColors.danger : AppColors.primary,
          styleInformation: BigTextStyleInformation(n.body),
        ),
        iOS: DarwinNotificationDetails(
          interruptionLevel:
              safety ? InterruptionLevel.timeSensitive : InterruptionLevel.active,
        ),
      ),
    );
  }

  void _openPayload(String? payload) {
    if (payload == null || payload.isEmpty) return;
    try {
      open(Map<String, dynamic>.from(jsonDecode(payload) as Map));
    } catch (_) {}
  }

  /// Navigates to the screen a notification refers to.
  void open(Map<String, dynamic> data) {
    final nav = navigatorKey.currentState;
    if (nav == null || _uid == null) {
      _pendingOpen = data;
      return;
    }
    openNotificationTarget(nav, data);
  }
}
