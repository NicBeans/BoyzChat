import 'dart:async';
import 'dart:convert';
import 'package:emoji_picker_flutter/emoji_picker_flutter.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'chat/models.dart';

bool fcmAvailable = false;

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await initializeFirebaseMessaging(registerBackgroundHandler: false);
}

Future<void> initializeFirebaseMessaging(
    {bool registerBackgroundHandler = true}) async {
  try {
    await Firebase.initializeApp();
    if (registerBackgroundHandler) {
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
    }
    fcmAvailable = true;
  } catch (error) {
    fcmAvailable = false;
    debugPrint('FCM unavailable: $error');
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeFirebaseMessaging();
  runApp(const BoyzChatApp());
}

const _themeKey = 'theme_choice';
const _customThemeColorsKey = 'custom_theme_colors';

final appThemeChoice = ValueNotifier<BoyzChatThemeChoice>(
  BoyzChatThemeChoice.classic,
);

enum BoyzChatThemeChoice { classic, ocean, midnight, sunset, blood, custom }

class BoyzChatPalette {
  const BoyzChatPalette({
    required this.choice,
    required this.name,
    required this.description,
    required this.brightness,
    required this.seed,
    required this.appBar,
    required this.brand,
    required this.authTop,
    required this.authMiddle,
    required this.authBottom,
    required this.chatStart,
    required this.chatEnd,
    required this.chatGradientColors,
    required this.myBubble,
    required this.otherBubble,
    required this.composerBar,
    required this.inputFill,
    required this.statusConnected,
    required this.statusDisconnected,
    required this.senderName,
  });

  final BoyzChatThemeChoice choice;
  final String name;
  final String description;
  final Brightness brightness;
  final Color seed;
  final Color appBar;
  final Color brand;
  final Color authTop;
  final Color authMiddle;
  final Color authBottom;
  final Color chatStart;
  final Color chatEnd;
  final List<Color> chatGradientColors;
  final Color myBubble;
  final Color otherBubble;
  final Color composerBar;
  final Color inputFill;
  final Color statusConnected;
  final Color statusDisconnected;
  final Color senderName;

  bool get isDark => brightness == Brightness.dark;

  static BoyzChatPalette of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_BoyzChatTheme>()!.palette;
}

class _BoyzChatTheme extends InheritedWidget {
  const _BoyzChatTheme({required this.palette, required super.child});

  final BoyzChatPalette palette;

  @override
  bool updateShouldNotify(_BoyzChatTheme oldWidget) =>
      oldWidget.palette != palette;
}

class CustomThemeColors {
  const CustomThemeColors({
    required this.brand,
    required this.backgroundStart,
    required this.backgroundEnd,
    required this.myBubble,
    required this.otherBubble,
  });

  final Color brand;
  final Color backgroundStart;
  final Color backgroundEnd;
  final Color myBubble;
  final Color otherBubble;

  CustomThemeColors copyWith({
    Color? brand,
    Color? backgroundStart,
    Color? backgroundEnd,
    Color? myBubble,
    Color? otherBubble,
  }) {
    return CustomThemeColors(
      brand: brand ?? this.brand,
      backgroundStart: backgroundStart ?? this.backgroundStart,
      backgroundEnd: backgroundEnd ?? this.backgroundEnd,
      myBubble: myBubble ?? this.myBubble,
      otherBubble: otherBubble ?? this.otherBubble,
    );
  }

  Map<String, String> toJson() => {
        'brand': colorToHex(brand),
        'backgroundStart': colorToHex(backgroundStart),
        'backgroundEnd': colorToHex(backgroundEnd),
        'myBubble': colorToHex(myBubble),
        'otherBubble': colorToHex(otherBubble),
      };

  static CustomThemeColors fromJson(Map<String, dynamic> json) {
    return CustomThemeColors(
      brand: parseColor(json['brand']) ?? defaults.brand,
      backgroundStart:
          parseColor(json['backgroundStart']) ?? defaults.backgroundStart,
      backgroundEnd:
          parseColor(json['backgroundEnd']) ?? defaults.backgroundEnd,
      myBubble: parseColor(json['myBubble']) ?? defaults.myBubble,
      otherBubble: parseColor(json['otherBubble']) ?? defaults.otherBubble,
    );
  }

  static const defaults = CustomThemeColors(
    brand: Color(0xFF8A0303),
    backgroundStart: Color(0xFF050505),
    backgroundEnd: Color(0xFF260000),
    myBubble: Color(0xFF5A0000),
    otherBubble: Color(0xFF171717),
  );
}

String colorToHex(Color color) =>
    '#${color.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}';

Color? parseColor(dynamic raw) {
  if (raw == null) return null;
  var value = raw.toString().trim().toUpperCase();
  if (value.isEmpty) return null;
  value = value.replaceFirst('#', '').replaceFirst('0X', '');
  if (value.length == 6) value = 'FF$value';
  if (value.length != 8) return null;
  final parsed = int.tryParse(value, radix: 16);
  return parsed == null ? null : Color(parsed);
}

Color blendColors(Color start, Color end, double amount) =>
    Color.lerp(start, end, amount)!;

Brightness brightnessForBackground(Color start, Color end) {
  final luminance = (start.computeLuminance() + end.computeLuminance()) / 2;
  return luminance < 0.42 ? Brightness.dark : Brightness.light;
}

BoyzChatPalette customPaletteFor(CustomThemeColors colors) {
  final brightness = brightnessForBackground(
    colors.backgroundStart,
    colors.backgroundEnd,
  );
  final isDark = brightness == Brightness.dark;
  return BoyzChatPalette(
    choice: BoyzChatThemeChoice.custom,
    name: 'Custom',
    description: 'Your own core colors, applied across the app.',
    brightness: brightness,
    seed: colors.brand,
    appBar: isDark
        ? blendColors(colors.backgroundStart, colors.brand, 0.28)
        : colors.brand,
    brand: colors.brand,
    authTop: isDark
        ? colors.backgroundStart
        : blendColors(colors.brand, Colors.black, 0.18),
    authMiddle: colors.brand,
    authBottom: colors.backgroundEnd,
    chatStart: colors.backgroundStart,
    chatEnd: colors.backgroundEnd,
    chatGradientColors: [
      colors.backgroundStart,
      blendColors(colors.backgroundStart, colors.brand, isDark ? 0.18 : 0.08),
      blendColors(colors.backgroundEnd, colors.brand, isDark ? 0.22 : 0.12),
      colors.backgroundEnd,
    ],
    myBubble: colors.myBubble,
    otherBubble: colors.otherBubble,
    composerBar: colors.brand.withValues(alpha: isDark ? 0.18 : 0.10),
    inputFill: colors.otherBubble,
    statusConnected: isDark
        ? blendColors(colors.backgroundStart, colors.brand, 0.34)
        : blendColors(colors.brand, Colors.white, 0.82),
    statusDisconnected:
        isDark ? const Color(0xFF3A2A10) : const Color(0xFFFFF3CD),
    senderName:
        isDark ? blendColors(colors.brand, Colors.white, 0.32) : colors.brand,
  );
}

BoyzChatPalette paletteFor(
  BoyzChatThemeChoice choice, {
  CustomThemeColors? customColors,
}) {
  switch (choice) {
    case BoyzChatThemeChoice.ocean:
      return const BoyzChatPalette(
        choice: BoyzChatThemeChoice.ocean,
        name: 'Ocean',
        description: 'Cool blues with bright aqua accents.',
        brightness: Brightness.light,
        seed: Color(0xFF0288D1),
        appBar: Color(0xFF01579B),
        brand: Color(0xFF0288D1),
        authTop: Color(0xFF01579B),
        authMiddle: Color(0xFF0288D1),
        authBottom: Color(0xFFE1F5FE),
        chatStart: Color(0xFFF3FBFF),
        chatEnd: Color(0xFFC9E8FF),
        chatGradientColors: [
          Color(0xFFF3FBFF),
          Color(0xFFDDF2FF),
          Color(0xFFD9FBF2),
          Color(0xFFC9E8FF),
        ],
        myBubble: Color(0xFFC8F7FF),
        otherBubble: Colors.white,
        composerBar: Color(0x1A01579B),
        inputFill: Colors.white,
        statusConnected: Color(0xFFD6F5FF),
        statusDisconnected: Color(0xFFFFF4CC),
        senderName: Color(0xFF0277BD),
      );
    case BoyzChatThemeChoice.midnight:
      return const BoyzChatPalette(
        choice: BoyzChatThemeChoice.midnight,
        name: 'Midnight',
        description: 'Dark mode with purple-blue highlights.',
        brightness: Brightness.dark,
        seed: Color(0xFF7C4DFF),
        appBar: Color(0xFF111827),
        brand: Color(0xFF9D7CFF),
        authTop: Color(0xFF0F172A),
        authMiddle: Color(0xFF312E81),
        authBottom: Color(0xFF111827),
        chatStart: Color(0xFF0B1020),
        chatEnd: Color(0xFF2A1B4A),
        chatGradientColors: [
          Color(0xFF0B1020),
          Color(0xFF111A33),
          Color(0xFF1B2448),
          Color(0xFF2A1B4A),
        ],
        myBubble: Color(0xFF4C1D95),
        otherBubble: Color(0xFF1F2937),
        composerBar: Color(0x66111827),
        inputFill: Color(0xFF1F2937),
        statusConnected: Color(0xFF123528),
        statusDisconnected: Color(0xFF40321A),
        senderName: Color(0xFFA78BFA),
      );
    case BoyzChatThemeChoice.sunset:
      return const BoyzChatPalette(
        choice: BoyzChatThemeChoice.sunset,
        name: 'Sunset',
        description: 'Warm coral, orange, and soft cream.',
        brightness: Brightness.light,
        seed: Color(0xFFFF7043),
        appBar: Color(0xFFD84315),
        brand: Color(0xFFFF7043),
        authTop: Color(0xFFBF360C),
        authMiddle: Color(0xFFFF7043),
        authBottom: Color(0xFFFFF3E0),
        chatStart: Color(0xFFFFF7ED),
        chatEnd: Color(0xFFFFC9B8),
        chatGradientColors: [
          Color(0xFFFFF7ED),
          Color(0xFFFFE8D6),
          Color(0xFFFFD9C8),
          Color(0xFFFFC9B8),
        ],
        myBubble: Color(0xFFFFE0B2),
        otherBubble: Colors.white,
        composerBar: Color(0x1AD84315),
        inputFill: Colors.white,
        statusConnected: Color(0xFFFFE0B2),
        statusDisconnected: Color(0xFFFFF8D6),
        senderName: Color(0xFFE64A19),
      );
    case BoyzChatThemeChoice.blood:
      return const BoyzChatPalette(
        choice: BoyzChatThemeChoice.blood,
        name: 'Blood Moon',
        description: 'Blood red accents on deep black surfaces.',
        brightness: Brightness.dark,
        seed: Color(0xFF8A0303),
        appBar: Color(0xFF120000),
        brand: Color(0xFFB11212),
        authTop: Color(0xFF030303),
        authMiddle: Color(0xFF5A0000),
        authBottom: Color(0xFF120000),
        chatStart: Color(0xFF050505),
        chatEnd: Color(0xFF260000),
        chatGradientColors: [
          Color(0xFF050505),
          Color(0xFF100000),
          Color(0xFF1A0000),
          Color(0xFF260000),
        ],
        myBubble: Color(0xFF5A0000),
        otherBubble: Color(0xFF171717),
        composerBar: Color(0x66400000),
        inputFill: Color(0xFF171717),
        statusConnected: Color(0xFF3D0909),
        statusDisconnected: Color(0xFF3A2A10),
        senderName: Color(0xFFFF6B6B),
      );
    case BoyzChatThemeChoice.custom:
      return customPaletteFor(customColors ?? CustomThemeColors.defaults);
    case BoyzChatThemeChoice.classic:
      return const BoyzChatPalette(
        choice: BoyzChatThemeChoice.classic,
        name: 'Classic',
        description: 'The original BoyzChat green look.',
        brightness: Brightness.light,
        seed: Color(0xFF128C7E),
        appBar: Color(0xFF075E54),
        brand: Color(0xFF128C7E),
        authTop: Color(0xFF075E54),
        authMiddle: Color(0xFF128C7E),
        authBottom: Color(0xFFECE5DD),
        chatStart: Color(0xFFF7F3EC),
        chatEnd: Color(0xFFDDE8E3),
        chatGradientColors: [
          Color(0xFFF7F3EC),
          Color(0xFFECE5DD),
          Color(0xFFE8F1EA),
          Color(0xFFDDE8E3),
        ],
        myBubble: Color(0xFFDCF8C6),
        otherBubble: Colors.white,
        composerBar: Color(0x0A000000),
        inputFill: Colors.white,
        statusConnected: Color(0xFFE1F7E7),
        statusDisconnected: Color(0xFFFFF3CD),
        senderName: Color(0xFF128C7E),
      );
  }
}

final customThemeColors = ValueNotifier<CustomThemeColors>(
  CustomThemeColors.defaults,
);
final appThemePalette = ValueNotifier<BoyzChatPalette>(
  paletteFor(BoyzChatThemeChoice.classic),
);

class BoyzChatApp extends StatefulWidget {
  const BoyzChatApp({super.key});

  @override
  State<BoyzChatApp> createState() => _BoyzChatAppState();
}

class _BoyzChatAppState extends State<BoyzChatApp> {
  @override
  void initState() {
    super.initState();
    restoreThemeChoice();
  }

  Future<void> restoreThemeChoice() async {
    final prefs = await SharedPreferences.getInstance();
    final savedCustom = prefs.getString(_customThemeColorsKey);
    if (savedCustom != null) {
      try {
        final decoded = jsonDecode(savedCustom) as Map<String, dynamic>;
        customThemeColors.value = CustomThemeColors.fromJson(decoded);
      } catch (_) {
        customThemeColors.value = CustomThemeColors.defaults;
      }
    }

    final saved = prefs.getString(_themeKey);
    final choice = BoyzChatThemeChoice.values
            .cast<BoyzChatThemeChoice?>()
            .firstWhere((choice) => choice?.name == saved,
                orElse: () => null) ??
        BoyzChatThemeChoice.classic;
    appThemeChoice.value = choice;
    appThemePalette.value = paletteFor(
      choice,
      customColors: customThemeColors.value,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<BoyzChatPalette>(
      valueListenable: appThemePalette,
      builder: (context, palette, _) {
        return _BoyzChatTheme(
          palette: palette,
          child: MaterialApp(
            title: 'BoyzChat',
            debugShowCheckedModeBanner: false,
            theme: ThemeData(
              colorScheme: ColorScheme.fromSeed(
                seedColor: palette.seed,
                brightness: palette.brightness,
              ),
              useMaterial3: true,
              scaffoldBackgroundColor: palette.chatStart,
              cardColor: palette.isDark ? palette.otherBubble : null,
              appBarTheme: AppBarTheme(
                backgroundColor: palette.appBar,
                foregroundColor: Colors.white,
                elevation: 0,
                centerTitle: false,
              ),
              inputDecorationTheme: InputDecorationTheme(
                filled: true,
                fillColor: palette.inputFill,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 14,
                ),
              ),
            ),
            home: const ChatScreen(),
          ),
        );
      },
    );
  }
}

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key});

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with WidgetsBindingObserver {
  static const _serverKey = 'server_url';
  static const _handleKey = 'handle';
  static const _tokenKey = 'token';
  static const _realtimeChannel = MethodChannel('chat.boyz.boyzchat/realtime');

  final formKey = GlobalKey<FormState>();
  final serverController = TextEditingController(text: 'http://10.0.2.2:8000');
  final handleController = TextEditingController();
  final passwordController = TextEditingController();
  final inviteController = TextEditingController();
  final messageController = TextEditingController();
  final scrollController = ScrollController();
  final imagePicker = ImagePicker();
  final messages = <ChatMessage>[];

  String? token;
  int? roomId;
  String roomName = 'BoyzChat';
  String? roomProfilePictureUrl;
  bool isBusy = false;
  bool isRestoring = true;
  bool showEmojiPicker = false;
  String statusText = 'Loading saved setup...';
  Timer? statusClearTimer;
  WebSocketChannel? channel;
  StreamSubscription<dynamic>? channelSubscription;
  StreamSubscription<String>? fcmTokenSubscription;
  StreamSubscription<RemoteMessage>? fcmMessageOpenedSubscription;
  String? registeredFcmToken;

  String get currentHandle => handleController.text.trim();
  String get serverBaseUrl =>
      serverController.text.trim().replaceAll(RegExp(r'/+$'), '');
  bool get authenticated => token != null;
  bool get connected => channel != null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    configureFcmListeners();
    setBackgroundRealtimeVisible(true);
    restoreSavedSession();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    setBackgroundRealtimeVisible(state == AppLifecycleState.resumed);
    if (state == AppLifecycleState.resumed && authenticated) {
      loadRoomAndConnect(showErrors: false);
    }
  }

  Future<void> setBackgroundRealtimeVisible(bool visible) async {
    try {
      await _realtimeChannel.invokeMethod<void>('setAppVisible', visible);
    } catch (_) {
      // Android-only enhancement; ignore on unsupported platforms.
    }
  }

  Future<void> startBackgroundRealtime() async {
    if (token == null || roomId == null) return;
    try {
      await _realtimeChannel.invokeMethod<void>('start', {
        'serverUrl': serverBaseUrl,
        'token': token,
        'roomId': roomId,
        'roomName': roomName,
        'handle': currentHandle,
      });
    } catch (_) {
      // Foreground chat still works if the Android service is unavailable.
    }
  }

  Future<void> stopBackgroundRealtime() async {
    try {
      await _realtimeChannel.invokeMethod<void>('stop');
    } catch (_) {
      // Android-only enhancement; ignore on unsupported platforms.
    }
  }

  void configureFcmListeners() {
    if (!fcmAvailable) return;
    fcmTokenSubscription ??= FirebaseMessaging.instance.onTokenRefresh.listen(
      (nextToken) {
        if (authenticated) registerFcmToken(nextToken);
      },
    );
    fcmMessageOpenedSubscription ??=
        FirebaseMessaging.onMessageOpenedApp.listen(
      (_) {
        if (authenticated) loadRoomAndConnect(showErrors: false);
      },
    );
    FirebaseMessaging.instance.getInitialMessage().then((message) {
      if (message != null && mounted && authenticated) {
        loadRoomAndConnect(showErrors: false);
      }
    });
  }

  Future<bool> syncFcmToken() async {
    if (!fcmAvailable || token == null) return false;
    try {
      await FirebaseMessaging.instance
          .requestPermission(alert: true, badge: true, sound: true);
      await FirebaseMessaging.instance.setAutoInitEnabled(true);
      final fcmToken = await FirebaseMessaging.instance.getToken();
      if (fcmToken == null || fcmToken.isEmpty) return false;
      return registerFcmToken(fcmToken);
    } catch (error) {
      debugPrint('FCM token sync failed: $error');
      return false;
    }
  }

  Future<bool> registerFcmToken(String fcmToken) async {
    if (token == null) return false;
    try {
      final response = await http
          .post(
            apiUri('/devices/fcm'),
            headers: {
              'authorization': 'Bearer $token',
              'content-type': 'application/json',
            },
            body: jsonEncode({'token': fcmToken, 'platform': 'android'}),
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode >= 300) return false;
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      registeredFcmToken = fcmToken;
      return decoded['push_enabled'] == true;
    } catch (error) {
      debugPrint('FCM registration failed: $error');
      return false;
    }
  }

  Future<void> unregisterFcmToken() async {
    if (token == null || registeredFcmToken == null) return;
    try {
      await http
          .post(
            apiUri('/devices/fcm/unregister'),
            headers: {
              'authorization': 'Bearer $token',
              'content-type': 'application/json',
            },
            body: jsonEncode(
                {'token': registeredFcmToken, 'platform': 'android'}),
          )
          .timeout(const Duration(seconds: 10));
    } catch (error) {
      debugPrint('FCM unregister failed: $error');
    } finally {
      registeredFcmToken = null;
    }
  }

  Future<void> restoreSavedSession() async {
    final prefs = await SharedPreferences.getInstance();
    serverController.text =
        prefs.getString(_serverKey) ?? serverController.text;
    handleController.text = prefs.getString(_handleKey) ?? '';
    final savedToken = prefs.getString(_tokenKey);
    if (!mounted) return;

    if (savedToken == null || savedToken.isEmpty) {
      setState(() {
        isRestoring = false;
        statusText = 'Enter your details, then Register or Login.';
      });
      return;
    }

    setState(() {
      token = savedToken;
      statusText = 'Reconnecting with saved login...';
    });

    final connected = await loadRoomAndConnect(showErrors: false);
    if (!connected) {
      await prefs.remove(_tokenKey);
      if (!mounted) return;
      setState(() {
        token = null;
        messages.clear();
        statusText = 'Saved login expired. Please login again.';
      });
    }
    if (mounted) {
      setState(() => isRestoring = false);
    }
  }

  String? validateServer(String? value) {
    final text = value?.trim() ?? '';
    final uri = Uri.tryParse(text);
    if (uri == null || !uri.hasScheme || !uri.hasAuthority) {
      return 'Enter a full server URL, e.g. http://192.168.10.63:8000';
    }
    if (uri.scheme != 'http' && uri.scheme != 'https') {
      return 'Server URL must start with http:// or https://';
    }
    return null;
  }

  String? validateHandle(String? value) {
    final text = value?.trim() ?? '';
    if (text.length < 2 || text.length > 32) {
      return 'Handle must be 2–32 characters';
    }
    if (!RegExp(r'^[a-zA-Z0-9_.-]+$').hasMatch(text)) {
      return 'Use only letters, numbers, _, -, or .';
    }
    return null;
  }

  String? validatePassword(String? value) {
    if ((value ?? '').length < 8) {
      return 'Password must be at least 8 characters';
    }
    return null;
  }

  String? validateInvite(String? value) {
    if ((value ?? '').trim().isEmpty) {
      return 'Invite code is required for registration';
    }
    return null;
  }

  Uri apiUri(String path) {
    final base = serverController.text.trim().replaceAll(RegExp(r'/+$'), '');
    return Uri.parse('$base$path');
  }

  String friendlyError(Object error) {
    if (error is TimeoutException) {
      return 'Connection timed out. Check the server URL and network.';
    }
    if (error is FormatException) {
      return 'Bad server response. Is this the BoyzChat server URL?';
    }
    return 'Network error: $error';
  }

  String responseError(http.Response response) {
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map && decoded['detail'] != null) {
        return decoded['detail'].toString();
      }
    } catch (_) {
      // Fall through to status message.
    }
    return 'Request failed with HTTP ${response.statusCode}';
  }

  void showStatus(String message, {bool snack = false}) {
    if (!mounted) return;
    statusClearTimer?.cancel();
    setState(() => statusText = message);
    statusClearTimer = Timer(const Duration(seconds: 5), () {
      if (!mounted || statusText != message) return;
      setState(() {
        if (connected) {
          statusText = 'Connected. Send a message below.';
        } else if (authenticated) {
          statusText = 'Realtime connection closed. Tap reconnect.';
        } else {
          statusText = 'Enter your details, then Register or Login.';
        }
      });
    });
  }

  Future<void> saveConnection({required String authToken}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_serverKey, serverController.text.trim());
    await prefs.setString(_handleKey, currentHandle);
    await prefs.setString(_tokenKey, authToken);
  }

  void applyRoomMetadata(dynamic raw) {
    final room = raw is Map<String, dynamic>
        ? raw
        : raw is Map
            ? Map<String, dynamic>.from(raw)
            : <String, dynamic>{};
    final name = room['name']?.toString().trim();
    roomName = name == null || name.isEmpty ? 'BoyzChat' : name;
    final profilePicture = room['profile_picture_url']?.toString().trim();
    roomProfilePictureUrl = profilePicture == null || profilePicture.isEmpty
        ? null
        : profilePicture;
  }

  Future<void> registerOrLogin({required bool register}) async {
    if (isBusy || !(formKey.currentState?.validate() ?? false)) return;

    setState(() {
      isBusy = true;
      statusText = register ? 'Registering...' : 'Logging in...';
    });

    try {
      final uri = apiUri('/auth/${register ? 'register' : 'login'}');
      final body = register
          ? {
              'handle': currentHandle,
              'password': passwordController.text,
              'invite_code': inviteController.text.trim(),
            }
          : {'handle': currentHandle, 'password': passwordController.text};
      final response = await http
          .post(
            uri,
            headers: {'content-type': 'application/json'},
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode >= 300) {
        showStatus(responseError(response), snack: true);
        return;
      }
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      token = decoded['token'] as String;
      await saveConnection(authToken: token!);
      passwordController.clear();
      inviteController.clear();
      final connected = await loadRoomAndConnect();
      if (connected) {
        showStatus('Connected as $currentHandle.', snack: true);
      }
    } catch (error) {
      showStatus(friendlyError(error), snack: true);
    } finally {
      if (mounted) setState(() => isBusy = false);
    }
  }

  Future<bool> loadRoomAndConnect({bool showErrors = true}) async {
    if (token == null) return false;
    try {
      await channelSubscription?.cancel();
      await channel?.sink.close();
      channelSubscription = null;
      channel = null;

      final roomsResponse = await http.get(apiUri('/rooms'), headers: {
        'authorization': 'Bearer $token'
      }).timeout(const Duration(seconds: 10));
      if (roomsResponse.statusCode >= 300) {
        if (showErrors) showStatus(responseError(roomsResponse), snack: true);
        return false;
      }
      final rooms = jsonDecode(roomsResponse.body) as List<dynamic>;
      if (rooms.isEmpty) {
        if (showErrors) {
          showStatus('You are not in any rooms yet.', snack: true);
        }
        return false;
      }
      final selectedRoom = rooms.first as Map<String, dynamic>;
      roomId = selectedRoom['id'] as int;
      applyRoomMetadata(selectedRoom);

      final history = await http.get(
        apiUri('/rooms/$roomId/messages'),
        headers: {'authorization': 'Bearer $token'},
      ).timeout(const Duration(seconds: 10));
      if (history.statusCode >= 300) {
        if (showErrors) showStatus(responseError(history), snack: true);
        return false;
      }

      final loaded = <ChatMessage>[];
      for (final item in jsonDecode(history.body) as List<dynamic>) {
        loaded.add(ChatMessage.fromJson(item, currentHandle: currentHandle));
      }

      final base = serverController.text.trim().replaceAll(RegExp(r'/+$'), '');
      final wsBase = base
          .replaceFirst('http://', 'ws://')
          .replaceFirst('https://', 'wss://');
      channel = WebSocketChannel.connect(
        Uri.parse('$wsBase/ws/rooms/$roomId?token=$token'),
      );
      channelSubscription = channel!.stream.listen(
        (event) {
          final decoded = jsonDecode(event as String);
          if (decoded['type'] == 'message') {
            final msg = decoded['message'];
            if (mounted) {
              setState(
                () => messages.add(
                  ChatMessage.fromJson(msg, currentHandle: currentHandle),
                ),
              );
              scrollToBottom();
            }
          } else if (decoded['type'] == 'room.updated') {
            final room = decoded['room'];
            if (mounted) {
              setState(() {
                applyRoomMetadata(room);
                statusText = 'Group info updated.';
              });
            }
          }
        },
        onError: (error) {
          if (mounted) {
            setState(() {
              channelSubscription = null;
              channel = null;
            });
          }
          showStatus('Realtime connection error: $error', snack: true);
        },
        onDone: () {
          if (!mounted) return;
          setState(() {
            channelSubscription = null;
            channel = null;
            statusText = 'Realtime connection closed. Tap reconnect.';
          });
        },
      );

      if (mounted) {
        setState(() {
          messages
            ..clear()
            ..addAll(loaded);
          statusText = 'Connected. Send a message below.';
        });
        final pushRegistered = await syncFcmToken();
        if (pushRegistered) {
          await stopBackgroundRealtime();
        } else {
          await startBackgroundRealtime();
        }
        scrollToBottom(jump: true);
      }
      return true;
    } catch (error) {
      if (showErrors) showStatus(friendlyError(error), snack: true);
      return false;
    }
  }

  void toggleEmojiPicker() {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => showEmojiPicker = !showEmojiPicker);
  }

  void insertEmoji(String emoji) {
    final text = messageController.text;
    final selection = messageController.selection;
    final start = selection.start < 0 ? text.length : selection.start;
    final end = selection.end < 0 ? text.length : selection.end;
    final next = text.replaceRange(start, end, emoji);
    messageController.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: start + emoji.length),
    );
  }

  Future<void> sendRichMessage({
    required String kind,
    required String mediaUrl,
    String? mimeType,
    String? caption,
  }) async {
    if (channel == null) {
      showStatus('Not connected yet. Login first.', snack: true);
      return;
    }
    final payload = {
      'kind': kind,
      'media_url': mediaUrl,
      if (mimeType != null) 'mime_type': mimeType,
      if ((caption ?? '').trim().isNotEmpty) 'caption': caption!.trim(),
    };
    channel!.sink.add(jsonEncode({'content': jsonEncode(payload)}));
  }

  Future<Map<String, dynamic>?> uploadPickedFile(
    XFile file,
    String kind,
  ) async {
    if (token == null) return null;
    setState(() {
      isBusy = true;
      statusText = 'Uploading $kind...';
    });
    try {
      final request = http.MultipartRequest(
        'POST',
        apiUri('/uploads?kind=$kind'),
      );
      request.headers['authorization'] = 'Bearer $token';
      request.files.add(await http.MultipartFile.fromPath('file', file.path));
      final streamed = await request.send().timeout(
            const Duration(seconds: 60),
          );
      final response = await http.Response.fromStream(streamed);
      if (response.statusCode >= 300) {
        showStatus(responseError(response), snack: true);
        return null;
      }
      return jsonDecode(response.body) as Map<String, dynamic>;
    } catch (error) {
      showStatus(friendlyError(error), snack: true);
      return null;
    } finally {
      if (mounted) setState(() => isBusy = false);
    }
  }

  Future<void> pickGalleryImage() async {
    final file = await imagePicker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 88,
    );
    if (file == null) return;
    final upload = await uploadPickedFile(file, 'image');
    if (upload == null) return;
    await sendRichMessage(
      kind: 'image',
      mediaUrl: upload['media_url'] as String,
      mimeType: upload['mime_type'] as String?,
    );
    showStatus('Image sent.', snack: true);
  }

  Future<void> pickGalleryVideo() async {
    final file = await imagePicker.pickVideo(source: ImageSource.gallery);
    if (file == null) return;
    final upload = await uploadPickedFile(file, 'video');
    if (upload == null) return;
    await sendRichMessage(
      kind: 'video',
      mediaUrl: upload['media_url'] as String,
      mimeType: upload['mime_type'] as String?,
    );
    showStatus('Video sent.', snack: true);
  }

  Future<void> takePhoto() async {
    final file = await imagePicker.pickImage(
      source: ImageSource.camera,
      imageQuality: 88,
    );
    if (file == null) return;
    final upload = await uploadPickedFile(file, 'image');
    if (upload == null) return;
    await sendRichMessage(
      kind: 'image',
      mediaUrl: upload['media_url'] as String,
      mimeType: upload['mime_type'] as String?,
    );
    showStatus('Photo sent.', snack: true);
  }

  Future<void> showAttachmentSheet() async {
    if (!connected) {
      showStatus('Connect before sending attachments.', snack: true);
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
          child: Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              _AttachmentAction(
                icon: Icons.photo_library_outlined,
                label: 'Photo',
                color: const Color(0xFF43A047),
                onTap: () {
                  Navigator.of(context).pop();
                  pickGalleryImage();
                },
              ),
              _AttachmentAction(
                icon: Icons.video_library_outlined,
                label: 'Video',
                color: const Color(0xFFE53935),
                onTap: () {
                  Navigator.of(context).pop();
                  pickGalleryVideo();
                },
              ),
              _AttachmentAction(
                icon: Icons.gif_box_outlined,
                label: 'GIPHY GIF',
                color: const Color(0xFF7E57C2),
                onTap: () {
                  Navigator.of(context).pop();
                  showGifPicker();
                },
              ),
              _AttachmentAction(
                icon: Icons.sticky_note_2_outlined,
                label: 'Stickers',
                color: const Color(0xFFFF9800),
                onTap: () {
                  Navigator.of(context).pop();
                  showWhatsAppStickerNotice();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> showGifPicker() async {
    if (token == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _GifPickerSheet(
        serverBaseUrl: serverBaseUrl,
        token: token!,
        onSelected: (gif) async {
          Navigator.of(context).pop();
          await sendRichMessage(kind: 'gif', mediaUrl: gif.mediaUrl);
          showStatus('GIF sent.', snack: true);
        },
      ),
    );
  }

  void showWhatsAppStickerNotice() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('WhatsApp stickers'),
        content: const Text(
          'Android and iOS sandbox WhatsApp\'s private sticker database, so '
          'BoyzChat cannot directly read your existing WhatsApp sticker '
          'library without WhatsApp exporting or sharing those stickers. The '
          'safe path is adding a BoyzChat sticker picker/import flow, but no '
          'manual export is possible through a supported WhatsApp API today.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  Future<void> applyThemeChoice(
    BoyzChatThemeChoice choice, {
    CustomThemeColors? customColors,
  }) async {
    if (customColors != null) customThemeColors.value = customColors;
    appThemeChoice.value = choice;
    appThemePalette.value = paletteFor(
      choice,
      customColors: customThemeColors.value,
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeKey, choice.name);
    if (customColors != null) {
      await prefs.setString(
        _customThemeColorsKey,
        jsonEncode(customColors.toJson()),
      );
    }
  }

  Future<Color?> showColorChoiceDialog(Color selected) {
    return showDialog<Color>(
      context: context,
      builder: (context) => _ColorChoiceDialog(selected: selected),
    );
  }

  Future<void> showCustomThemeEditor() async {
    var draft = customThemeColors.value;
    final saved = await showDialog<CustomThemeColors>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final preview = paletteFor(
            BoyzChatThemeChoice.custom,
            customColors: draft,
          );

          Future<void> pickColor(
            Color current,
            ValueChanged<Color> update,
          ) async {
            final picked = await showColorChoiceDialog(current);
            if (picked == null || !dialogContext.mounted) return;
            setDialogState(() => update(picked));
          }

          return AlertDialog(
            title: const Text('Customize theme'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Pick the core colors; BoyzChat derives the rest of the app from them.',
                  ),
                  const SizedBox(height: 12),
                  _CustomColorRow(
                    label: 'Accent / buttons',
                    color: draft.brand,
                    onTap: () => pickColor(
                      draft.brand,
                      (color) => draft = draft.copyWith(brand: color),
                    ),
                  ),
                  _CustomColorRow(
                    label: 'Background start',
                    color: draft.backgroundStart,
                    onTap: () => pickColor(
                      draft.backgroundStart,
                      (color) => draft = draft.copyWith(backgroundStart: color),
                    ),
                  ),
                  _CustomColorRow(
                    label: 'Background end',
                    color: draft.backgroundEnd,
                    onTap: () => pickColor(
                      draft.backgroundEnd,
                      (color) => draft = draft.copyWith(backgroundEnd: color),
                    ),
                  ),
                  _CustomColorRow(
                    label: 'My message bubble',
                    color: draft.myBubble,
                    onTap: () => pickColor(
                      draft.myBubble,
                      (color) => draft = draft.copyWith(myBubble: color),
                    ),
                  ),
                  _CustomColorRow(
                    label: 'Other message bubble',
                    color: draft.otherBubble,
                    onTap: () => pickColor(
                      draft.otherBubble,
                      (color) => draft = draft.copyWith(otherBubble: color),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: preview.chatGradientColors,
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Preview',
                          style: TextStyle(
                            color: preview.senderName,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerRight,
                          child: _ThemePreviewBubble(
                            text: 'My message',
                            color: preview.myBubble,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _ThemePreviewBubble(
                          text: 'Friend message',
                          color: preview.otherBubble,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => setDialogState(
                  () => draft = CustomThemeColors.defaults,
                ),
                child: const Text('Reset'),
              ),
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(draft),
                child: const Text('Save'),
              ),
            ],
          );
        },
      ),
    );

    if (saved == null) return;
    await applyThemeChoice(BoyzChatThemeChoice.custom, customColors: saved);
    if (!mounted) return;
    showStatus('Custom theme applied.', snack: true);
  }

  Future<void> showThemePicker() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
          child: ValueListenableBuilder<BoyzChatThemeChoice>(
            valueListenable: appThemeChoice,
            builder: (context, selected, _) => SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Choose theme',
                    style: Theme.of(context)
                        .textTheme
                        .titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 10),
                  ...BoyzChatThemeChoice.values.map((choice) {
                    final palette = paletteFor(
                      choice,
                      customColors: customThemeColors.value,
                    );
                    return _ThemeOptionTile(
                      palette: palette,
                      selected: choice == selected,
                      onTap: () async {
                        Navigator.of(context).pop();
                        if (choice == BoyzChatThemeChoice.custom) {
                          await showCustomThemeEditor();
                          return;
                        }
                        await applyThemeChoice(choice);
                        if (!mounted) return;
                        showStatus('${palette.name} theme applied.',
                            snack: true);
                      },
                    );
                  }),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> showEditGroupDialog() async {
    if (roomId == null || token == null) {
      showStatus('Connect to a room before editing group info.', snack: true);
      return;
    }

    final dialogFormKey = GlobalKey<FormState>();
    final nameController = TextEditingController(text: roomName);
    String selectedProfilePictureUrl = roomProfilePictureUrl ?? '';
    String? nextName;
    String? nextProfilePictureUrl;

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        var uploadingAvatar = false;
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            title: const Text('Edit group info'),
            content: Form(
              key: dialogFormKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Stack(
                      alignment: Alignment.bottomRight,
                      children: [
                        _RoomAvatar(
                          name: roomName,
                          profilePictureUrl: selectedProfilePictureUrl,
                          serverBaseUrl: serverBaseUrl,
                          size: 82,
                        ),
                        CircleAvatar(
                          radius: 17,
                          backgroundColor: Theme.of(
                            context,
                          ).colorScheme.primary,
                          foregroundColor: Colors.white,
                          child: const Icon(Icons.photo_camera, size: 18),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Choose a local photo for the group image. It will upload to your BoyzChat server.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.grey.shade700,
                        fontSize: 12.5,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: uploadingAvatar
                              ? null
                              : () async {
                                  final file = await imagePicker.pickImage(
                                    source: ImageSource.gallery,
                                    imageQuality: 88,
                                  );
                                  if (file == null) return;
                                  setDialogState(() => uploadingAvatar = true);
                                  final upload = await uploadPickedFile(
                                    file,
                                    'image',
                                  );
                                  if (!dialogContext.mounted) return;
                                  setDialogState(() => uploadingAvatar = false);
                                  if (upload == null) return;
                                  setDialogState(() {
                                    selectedProfilePictureUrl =
                                        upload['media_url'] as String;
                                  });
                                },
                          icon: uploadingAvatar
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.photo_library_outlined),
                          label: Text(
                            uploadingAvatar ? 'Uploading...' : 'Choose photo',
                          ),
                        ),
                        TextButton.icon(
                          onPressed: uploadingAvatar
                              ? null
                              : () => setDialogState(
                                    () => selectedProfilePictureUrl = '',
                                  ),
                          icon: const Icon(Icons.delete_outline),
                          label: const Text('Remove'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    TextFormField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        labelText: 'Group name',
                        prefixIcon: Icon(Icons.drive_file_rename_outline),
                      ),
                      maxLength: 80,
                      textInputAction: TextInputAction.done,
                      validator: (value) {
                        if ((value ?? '').trim().isEmpty) {
                          return 'Group name is required';
                        }
                        return null;
                      },
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: uploadingAvatar
                    ? null
                    : () => Navigator.of(dialogContext).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: uploadingAvatar
                    ? null
                    : () {
                        if (!(dialogFormKey.currentState?.validate() ??
                            false)) {
                          return;
                        }
                        nextName = nameController.text.trim();
                        nextProfilePictureUrl =
                            selectedProfilePictureUrl.trim();
                        Navigator.of(dialogContext).pop(true);
                      },
                child: const Text('Save'),
              ),
            ],
          ),
        );
      },
    );

    nameController.dispose();
    if (saved == true && mounted && nextName != null) {
      await updateGroupInfo(
        name: nextName!,
        profilePictureUrl: nextProfilePictureUrl ?? '',
      );
    }
  }

  Future<void> updateGroupInfo({
    required String name,
    required String profilePictureUrl,
  }) async {
    if (roomId == null || token == null) return;
    setState(() {
      isBusy = true;
      statusText = 'Updating group info...';
    });

    try {
      final response = await http
          .patch(
            apiUri('/rooms/$roomId'),
            headers: {
              'authorization': 'Bearer $token',
              'content-type': 'application/json',
            },
            body: jsonEncode({
              'name': name,
              'profile_picture_url':
                  profilePictureUrl.isEmpty ? null : profilePictureUrl,
            }),
          )
          .timeout(const Duration(seconds: 10));
      if (response.statusCode >= 300) {
        showStatus(responseError(response), snack: true);
        return;
      }
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        applyRoomMetadata(decoded);
        statusText = 'Group info updated.';
      });
      showStatus('Group info updated.', snack: true);
    } catch (error) {
      showStatus(friendlyError(error), snack: true);
    } finally {
      if (mounted) setState(() => isBusy = false);
    }
  }

  void send() {
    final content = messageController.text.trim();
    if (content.isEmpty) {
      showStatus('Type a message before sending.', snack: true);
      return;
    }
    if (channel == null) {
      showStatus('Not connected yet. Login first.', snack: true);
      return;
    }
    channel!.sink.add(jsonEncode({'content': content}));
    messageController.clear();
  }

  Future<void> logout() async {
    await unregisterFcmToken();
    await stopBackgroundRealtime();
    await channelSubscription?.cancel();
    await channel?.sink.close();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    if (!mounted) return;
    setState(() {
      token = null;
      roomId = null;
      roomName = 'BoyzChat';
      roomProfilePictureUrl = null;
      channelSubscription = null;
      channel = null;
      messages.clear();
      statusText = 'Logged out. Saved server and handle are still filled in.';
    });
  }

  void scrollToBottom({bool jump = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !scrollController.hasClients) return;
      final target = scrollController.position.maxScrollExtent;
      if (jump) {
        scrollController.jumpTo(target);
      } else {
        scrollController.animateTo(
          target,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    setBackgroundRealtimeVisible(false);
    fcmTokenSubscription?.cancel();
    fcmMessageOpenedSubscription?.cancel();
    statusClearTimer?.cancel();
    channelSubscription?.cancel();
    channel?.sink.close();
    serverController.dispose();
    handleController.dispose();
    passwordController.dispose();
    inviteController.dispose();
    messageController.dispose();
    scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (isRestoring) return buildLoadingScreen();
    return authenticated ? buildChatScreen() : buildAuthScreen();
  }

  Widget buildLoadingScreen() {
    final palette = BoyzChatPalette.of(context);
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [palette.authTop, palette.authMiddle],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 34,
                backgroundColor: Colors.white,
                child: Icon(Icons.chat_bubble, color: palette.brand, size: 36),
              ),
              const SizedBox(height: 24),
              const CircularProgressIndicator(color: Colors.white),
              const SizedBox(height: 18),
              const Text(
                'Opening BoyzChat...',
                style: TextStyle(color: Colors.white),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget buildAuthScreen() {
    final palette = BoyzChatPalette.of(context);
    return Scaffold(
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [palette.authTop, palette.authMiddle, palette.authBottom],
            stops: const [0, 0.42, 0.42],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 28),
              child: Form(
                key: formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _BrandHeader(),
                    const SizedBox(height: 28),
                    Card(
                      elevation: 12,
                      shadowColor: Colors.black26,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(28),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Welcome back',
                              style: Theme.of(context)
                                  .textTheme
                                  .headlineSmall
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Login or register to join the default room.',
                              style: TextStyle(color: Colors.grey.shade700),
                            ),
                            const SizedBox(height: 18),
                            TextFormField(
                              controller: serverController,
                              decoration: const InputDecoration(
                                labelText: 'Server URL',
                                prefixIcon: Icon(Icons.dns_outlined),
                              ),
                              keyboardType: TextInputType.url,
                              textInputAction: TextInputAction.next,
                              enabled: !isBusy,
                              validator: validateServer,
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: handleController,
                              decoration: const InputDecoration(
                                labelText: 'Handle',
                                prefixIcon: Icon(Icons.alternate_email),
                              ),
                              textInputAction: TextInputAction.next,
                              enabled: !isBusy,
                              validator: validateHandle,
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: passwordController,
                              decoration: const InputDecoration(
                                labelText: 'Password',
                                prefixIcon: Icon(Icons.lock_outline),
                              ),
                              obscureText: true,
                              textInputAction: TextInputAction.next,
                              enabled: !isBusy,
                              validator: validatePassword,
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: inviteController,
                              decoration: const InputDecoration(
                                labelText: 'Invite code for registration',
                                prefixIcon: Icon(Icons.vpn_key_outlined),
                              ),
                              textInputAction: TextInputAction.done,
                              enabled: !isBusy,
                            ),
                            const SizedBox(height: 18),
                            FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: palette.brand,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                              ),
                              onPressed: isBusy
                                  ? null
                                  : () => registerOrLogin(register: false),
                              icon: isBusy
                                  ? const SizedBox(
                                      height: 18,
                                      width: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(Icons.login),
                              label: Text(isBusy ? 'Please wait...' : 'Login'),
                            ),
                            const SizedBox(height: 10),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: palette.appBar,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 14,
                                ),
                              ),
                              onPressed: isBusy
                                  ? null
                                  : () {
                                      final inviteError = validateInvite(
                                        inviteController.text,
                                      );
                                      if (inviteError != null) {
                                        showStatus(inviteError, snack: true);
                                        return;
                                      }
                                      registerOrLogin(register: true);
                                    },
                              icon: const Icon(Icons.person_add_alt_1),
                              label: const Text('Create account'),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _StatusBanner(
                      text: statusText,
                      icon: Icons.info_outline,
                      color: Colors.white,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget buildChatScreen() {
    final palette = BoyzChatPalette.of(context);
    return Scaffold(
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        toolbarHeight: 66,
        leadingWidth: 48,
        leading: Padding(
          padding: const EdgeInsets.only(left: 10),
          child: GestureDetector(
            onTap: showEditGroupDialog,
            child: _RoomAvatar(
              name: roomName,
              profilePictureUrl: roomProfilePictureUrl,
              serverBaseUrl: serverBaseUrl,
              size: 42,
            ),
          ),
        ),
        titleSpacing: 12,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              roomName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 2),
            Text(
              connected ? 'online • @$currentHandle' : 'connecting paused',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.78),
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Reconnect',
            onPressed: isBusy ? null : () => loadRoomAndConnect(),
            icon: const Icon(Icons.sync),
          ),
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'theme') showThemePicker();
              if (value == 'edit') showEditGroupDialog();
              if (value == 'logout') logout();
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: 'theme',
                child: ListTile(
                  leading: Icon(Icons.palette_outlined),
                  title: Text('Theme'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: 'edit',
                child: ListTile(
                  leading: Icon(Icons.edit_outlined),
                  title: Text('Edit group info'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: 'logout',
                child: ListTile(
                  leading: Icon(Icons.logout),
                  title: Text('Logout'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
        ],
      ),
      body: Container(
        decoration: BoxDecoration(
          color: palette.chatStart,
          gradient: LinearGradient(
            colors: palette.chatGradientColors,
            stops: const [0, 0.42, 0.74, 1],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              if (!connected || !statusText.startsWith('Connected'))
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                  child: _StatusBanner(
                    text: statusText,
                    icon: connected ? Icons.check_circle : Icons.wifi_off,
                    color: connected
                        ? palette.statusConnected
                        : palette.statusDisconnected,
                    actionLabel: connected ? null : 'Reconnect',
                    onAction: connected ? null : () => loadRoomAndConnect(),
                  ),
                ),
              Expanded(
                child: messages.isEmpty
                    ? const _EmptyChatState()
                    : ListView.builder(
                        controller: scrollController,
                        padding: const EdgeInsets.fromLTRB(12, 14, 12, 18),
                        itemCount: messages.length,
                        itemBuilder: (context, index) {
                          final previous =
                              index == 0 ? null : messages[index - 1];
                          final message = messages[index];
                          final showSender = !message.isMine &&
                              (previous == null ||
                                  previous.handle != message.handle);
                          return _MessageBubble(
                            message: message,
                            showSender: showSender,
                            serverBaseUrl: serverBaseUrl,
                          );
                        },
                      ),
              ),
              buildComposer(),
              if (showEmojiPicker) buildEmojiPicker(),
            ],
          ),
        ),
      ),
    );
  }

  Widget buildEmojiPicker() {
    return SizedBox(
      height: 280,
      child: EmojiPicker(
        onEmojiSelected: (category, emoji) => insertEmoji(emoji.emoji),
      ),
    );
  }

  Widget buildComposer() {
    final enabled = authenticated && connected;
    final palette = BoyzChatPalette.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.composerBar,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 12,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: palette.inputFill,
                  borderRadius: BorderRadius.circular(28),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    IconButton(
                      tooltip: 'Emoji',
                      onPressed: enabled ? toggleEmojiPicker : null,
                      icon: Icon(
                        showEmojiPicker
                            ? Icons.keyboard_alt_outlined
                            : Icons.emoji_emotions_outlined,
                      ),
                      color: Colors.grey.shade600,
                    ),
                    Expanded(
                      child: TextField(
                        controller: messageController,
                        minLines: 1,
                        maxLines: 5,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          hintText: 'Message',
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: EdgeInsets.symmetric(vertical: 12),
                        ),
                        enabled: enabled,
                        onSubmitted: (_) => send(),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Attach',
                      onPressed: enabled ? showAttachmentSheet : null,
                      icon: const Icon(Icons.attach_file),
                      color: Colors.grey.shade600,
                    ),
                    IconButton(
                      tooltip: 'Camera',
                      onPressed: enabled ? takePhoto : null,
                      icon: const Icon(Icons.photo_camera_outlined),
                      color: Colors.grey.shade600,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 8),
            FloatingActionButton.small(
              heroTag: 'send-message',
              elevation: 2,
              backgroundColor: palette.brand,
              foregroundColor: Colors.white,
              onPressed: enabled ? send : null,
              child: const Icon(Icons.send_rounded),
            ),
          ],
        ),
      ),
    );
  }
}

class _ThemeOptionTile extends StatelessWidget {
  const _ThemeOptionTile({
    required this.palette,
    required this.selected,
    required this.onTap,
  });

  final BoyzChatPalette palette;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: selected ? 3 : 0,
      margin: const EdgeInsets.symmetric(vertical: 5),
      child: ListTile(
        onTap: onTap,
        leading: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            themeDot(palette.appBar),
            Transform.translate(
              offset: const Offset(-8, 0),
              child: themeDot(palette.myBubble),
            ),
            Transform.translate(
              offset: const Offset(-16, 0),
              child: themeDot(palette.chatEnd),
            ),
          ],
        ),
        title: Text(
          palette.name,
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        subtitle: Text(palette.description),
        trailing: selected
            ? Icon(Icons.check_circle, color: palette.brand)
            : const Icon(Icons.circle_outlined),
      ),
    );
  }

  Widget themeDot(Color color) {
    return Container(
      width: 26,
      height: 26,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
      ),
    );
  }
}

class _CustomColorRow extends StatelessWidget {
  const _CustomColorRow({
    required this.label,
    required this.color,
    required this.onTap,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: Text(colorToHex(color)),
      trailing: _ColorDot(color: color, size: 34),
      onTap: onTap,
    );
  }
}

class _ThemePreviewBubble extends StatelessWidget {
  const _ThemePreviewBubble({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final foreground =
        color.computeLuminance() > 0.45 ? Colors.black87 : Colors.white;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        text,
        style: TextStyle(color: foreground, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _ColorChoiceDialog extends StatefulWidget {
  const _ColorChoiceDialog({required this.selected});

  final Color selected;

  @override
  State<_ColorChoiceDialog> createState() => _ColorChoiceDialogState();
}

class _ColorChoiceDialogState extends State<_ColorChoiceDialog> {
  static const swatches = [
    Color(0xFF050505),
    Color(0xFF171717),
    Color(0xFF2B2B2B),
    Color(0xFF5A0000),
    Color(0xFF8A0303),
    Color(0xFFB11212),
    Color(0xFFE53935),
    Color(0xFFFF6B6B),
    Color(0xFF7B1FA2),
    Color(0xFF7C4DFF),
    Color(0xFF0288D1),
    Color(0xFF00ACC1),
    Color(0xFF128C7E),
    Color(0xFF43A047),
    Color(0xFFFF9800),
    Color(0xFFFFE0B2),
    Color(0xFFF7F3EC),
    Color(0xFFFFFFFF),
  ];

  late final TextEditingController controller;
  Color? parsed;

  @override
  void initState() {
    super.initState();
    parsed = widget.selected;
    controller = TextEditingController(text: colorToHex(widget.selected));
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void updateFromText(String value) {
    setState(() => parsed = parseColor(value));
  }

  void selectSwatch(Color color) {
    controller.text = colorToHex(color);
    setState(() => parsed = color);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Pick color'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: controller,
              decoration: const InputDecoration(
                labelText: 'Hex color',
                hintText: '#FF8A0303 or #8A0303',
              ),
              textCapitalization: TextCapitalization.characters,
              onChanged: updateFromText,
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final color in swatches)
                  InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => selectSwatch(color),
                    child: _ColorDot(
                      color: color,
                      selected: parsed == color,
                      size: 34,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed:
              parsed == null ? null : () => Navigator.of(context).pop(parsed),
          child: const Text('Use color'),
        ),
      ],
    );
  }
}

class _ColorDot extends StatelessWidget {
  const _ColorDot({
    required this.color,
    this.selected = false,
    this.size = 26,
  });

  final Color color;
  final bool selected;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(
          color:
              selected ? Theme.of(context).colorScheme.primary : Colors.white,
          width: selected ? 3 : 2,
        ),
        boxShadow: const [
          BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 1)),
        ],
      ),
      child: selected
          ? Icon(
              Icons.check,
              color: color.computeLuminance() > 0.45
                  ? Colors.black87
                  : Colors.white,
              size: size * 0.55,
            )
          : null,
    );
  }
}

class _AttachmentAction extends StatelessWidget {
  const _AttachmentAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 82,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(
                radius: 28,
                backgroundColor: color,
                foregroundColor: Colors.white,
                child: Icon(icon),
              ),
              const SizedBox(height: 8),
              Text(label, textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}

class _GifPickerSheet extends StatefulWidget {
  const _GifPickerSheet({
    required this.serverBaseUrl,
    required this.token,
    required this.onSelected,
  });

  final String serverBaseUrl;
  final String token;
  final ValueChanged<GifResult> onSelected;

  @override
  State<_GifPickerSheet> createState() => _GifPickerSheetState();
}

class _GifPickerSheetState extends State<_GifPickerSheet> {
  final searchController = TextEditingController();
  final gifs = <GifResult>[];
  bool loading = true;
  String? error;
  Timer? debounce;

  @override
  void initState() {
    super.initState();
    fetchGifs();
  }

  @override
  void dispose() {
    debounce?.cancel();
    searchController.dispose();
    super.dispose();
  }

  Future<void> fetchGifs([String query = '']) async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final path = query.trim().isEmpty
          ? '/gifs/trending?limit=30'
          : '/gifs/search?q=${Uri.encodeQueryComponent(query.trim())}&limit=30';
      final response = await http.get(
        Uri.parse('${widget.serverBaseUrl}$path'),
        headers: {'authorization': 'Bearer ${widget.token}'},
      ).timeout(const Duration(seconds: 12));
      if (response.statusCode >= 300) {
        final decoded = jsonDecode(response.body);
        throw decoded is Map && decoded['detail'] != null
            ? decoded['detail'].toString()
            : 'GIF search failed';
      }
      final decoded = jsonDecode(response.body) as List<dynamic>;
      if (!mounted) return;
      setState(() {
        gifs
          ..clear()
          ..addAll(
            decoded.map(
              (item) =>
                  GifResult.fromJson(Map<String, dynamic>.from(item as Map)),
            ),
          );
      });
    } catch (err) {
      if (!mounted) return;
      setState(() => error = err.toString());
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void onSearchChanged(String value) {
    debounce?.cancel();
    debounce = Timer(const Duration(milliseconds: 350), () => fetchGifs(value));
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.72,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          child: Column(
            children: [
              TextField(
                controller: searchController,
                decoration: const InputDecoration(
                  hintText: 'Search GIPHY GIFs',
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: onSearchChanged,
              ),
              const SizedBox(height: 12),
              Expanded(child: buildResults()),
            ],
          ),
        ),
      ),
    );
  }

  Widget buildResults() {
    if (loading) return const Center(child: CircularProgressIndicator());
    if (error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Text(
            error!,
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      );
    }
    if (gifs.isEmpty) return const Center(child: Text('No GIFs found.'));
    return GridView.builder(
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 3,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
      ),
      itemCount: gifs.length,
      itemBuilder: (context, index) {
        final gif = gifs[index];
        return InkWell(
          onTap: () => widget.onSelected(gif),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.network(
              gif.previewUrl,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => const ColoredBox(
                color: Color(0xFFECE5DD),
                child: Icon(Icons.gif_box_outlined),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _RoomAvatar extends StatelessWidget {
  const _RoomAvatar({
    required this.name,
    required this.profilePictureUrl,
    required this.serverBaseUrl,
    required this.size,
  });

  final String name;
  final String? profilePictureUrl;
  final String serverBaseUrl;
  final double size;

  @override
  Widget build(BuildContext context) {
    final palette = BoyzChatPalette.of(context);
    final url = resolvedProfilePictureUrl();
    if (url != null && url.isNotEmpty) {
      return ClipOval(
        child: Image.network(
          url,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) => fallbackAvatar(palette),
        ),
      );
    }
    return fallbackAvatar(palette);
  }

  String? resolvedProfilePictureUrl() {
    final url = profilePictureUrl;
    if (url == null || url.isEmpty) return null;
    final uri = Uri.tryParse(url);
    if (uri != null && uri.hasScheme) return url;
    return '$serverBaseUrl$url';
  }

  Widget fallbackAvatar(BoyzChatPalette palette) {
    final initial = name.trim().isEmpty ? 'B' : name.trim().substring(0, 1);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: palette.brand,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      child: Text(
        initial.toUpperCase(),
        style: TextStyle(
          color: Colors.white,
          fontSize: size * 0.42,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }
}

class _BrandHeader extends StatelessWidget {
  const _BrandHeader();

  @override
  Widget build(BuildContext context) {
    final palette = BoyzChatPalette.of(context);
    return Column(
      children: [
        CircleAvatar(
          radius: 40,
          backgroundColor: Colors.white,
          child: Icon(Icons.forum_rounded, color: palette.brand, size: 42),
        ),
        const SizedBox(height: 16),
        const Text(
          'BoyzChat',
          style: TextStyle(
            color: Colors.white,
            fontSize: 34,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.7,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Private, fast, familiar chat.',
          style: TextStyle(color: Colors.white70, fontSize: 15),
        ),
      ],
    );
  }
}

class _StatusBanner extends StatelessWidget {
  const _StatusBanner({
    required this.text,
    required this.icon,
    required this.color,
    this.actionLabel,
    this.onAction,
  });

  final String text;
  final IconData icon;
  final Color color;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final foreground =
        color.computeLuminance() > 0.45 ? Colors.black87 : Colors.white;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Icon(icon, color: foreground, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: foreground,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          if (actionLabel != null)
            TextButton(
              onPressed: onAction,
              child: Text(actionLabel!),
            ),
        ],
      ),
    );
  }
}

class _EmptyChatState extends StatelessWidget {
  const _EmptyChatState();

  @override
  Widget build(BuildContext context) {
    final palette = BoyzChatPalette.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: palette.otherBubble.withValues(alpha: 0.82),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.chat_bubble_outline_rounded,
                size: 44,
                color: palette.brand,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'No messages yet',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'Start the conversation with a quick hello.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.grey.shade700),
            ),
          ],
        ),
      ),
    );
  }
}

class _InlineVideoPlayer extends StatefulWidget {
  const _InlineVideoPlayer({required this.videoUrl});

  final String videoUrl;

  @override
  State<_InlineVideoPlayer> createState() => _InlineVideoPlayerState();
}

class _InlineVideoPlayerState extends State<_InlineVideoPlayer> {
  late VideoPlayerController controller;
  late Future<void> initializeFuture;

  @override
  void initState() {
    super.initState();
    createController();
  }

  @override
  void didUpdateWidget(covariant _InlineVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoUrl != widget.videoUrl) {
      controller.dispose();
      createController();
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void createController() {
    final nextController = VideoPlayerController.networkUrl(
      Uri.parse(widget.videoUrl),
    );
    controller = nextController;
    initializeFuture = nextController.initialize().then((_) async {
      if (!mounted || !identical(controller, nextController)) return;
      await nextController.setLooping(false);
      if (mounted && identical(controller, nextController)) setState(() {});
    });
  }

  Future<void> togglePlayback() async {
    if (!controller.value.isInitialized) return;
    if (controller.value.isPlaying) {
      await controller.pause();
      return;
    }
    if (controller.value.position >= controller.value.duration) {
      await controller.seekTo(Duration.zero);
    }
    await controller.play();
  }

  Future<void> openFullscreenVideo() async {
    if (controller.value.isInitialized && controller.value.isPlaying) {
      await controller.pause();
    }
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => _FullscreenVideoPage(videoUrl: widget.videoUrl),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<void>(
      future: initializeFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return videoPlaceholder(
            child: const Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError || !controller.value.isInitialized) {
          return videoPlaceholder(
            child: const Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.error_outline, color: Colors.white70, size: 34),
                SizedBox(height: 8),
                Text(
                  'Could not play video',
                  style: TextStyle(color: Colors.white70),
                ),
              ],
            ),
          );
        }

        final aspectRatio = controller.value.aspectRatio <= 0
            ? 16 / 9
            : controller.value.aspectRatio;
        return ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Container(
            width: 230,
            color: Colors.black,
            child: AspectRatio(
              aspectRatio: aspectRatio,
              child: ValueListenableBuilder<VideoPlayerValue>(
                valueListenable: controller,
                builder: (context, value, child) {
                  return Stack(
                    alignment: Alignment.center,
                    children: [
                      child!,
                      Positioned.fill(
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(onTap: togglePlayback),
                        ),
                      ),
                      AnimatedOpacity(
                        opacity: value.isPlaying ? 0 : 1,
                        duration: const Duration(milliseconds: 160),
                        child: IgnorePointer(
                          child: CircleAvatar(
                            radius: 28,
                            backgroundColor: Colors.black.withValues(
                              alpha: 0.55,
                            ),
                            foregroundColor: Colors.white,
                            child: const Icon(
                              Icons.play_arrow_rounded,
                              size: 38,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        top: 6,
                        right: 6,
                        child: Material(
                          color: Colors.black.withValues(alpha: 0.48),
                          shape: const CircleBorder(),
                          child: IconButton(
                            tooltip: 'Maximise video',
                            onPressed: openFullscreenVideo,
                            icon: const Icon(Icons.fullscreen),
                            color: Colors.white,
                            iconSize: 22,
                            constraints: const BoxConstraints.tightFor(
                              width: 38,
                              height: 38,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: VideoProgressIndicator(
                          controller,
                          allowScrubbing: true,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 7,
                          ),
                          colors: const VideoProgressColors(
                            playedColor: Color(0xFF128C7E),
                            bufferedColor: Colors.white38,
                            backgroundColor: Colors.white24,
                          ),
                        ),
                      ),
                    ],
                  );
                },
                child: VideoPlayer(controller),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget videoPlaceholder({required Widget child}) {
    return Container(
      width: 230,
      height: 150,
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.82),
        borderRadius: BorderRadius.circular(14),
      ),
      child: child,
    );
  }
}

class _ImageMessageEmbed extends StatelessWidget {
  const _ImageMessageEmbed({required this.imageUrl, required this.kind});

  final String imageUrl;
  final String kind;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (context) => _FullscreenImagePage(
            imageUrl: imageUrl,
            title: kind == 'gif' ? 'GIF' : 'Photo',
          ),
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Stack(
          alignment: Alignment.topRight,
          children: [
            Image.network(
              imageUrl,
              width: 230,
              fit: BoxFit.cover,
              loadingBuilder: (context, child, progress) => progress == null
                  ? child
                  : const SizedBox(
                      width: 230,
                      height: 160,
                      child: Center(child: CircularProgressIndicator()),
                    ),
              errorBuilder: (context, error, stackTrace) => const SizedBox(
                width: 230,
                height: 140,
                child: Center(
                  child: Icon(Icons.broken_image_outlined, size: 40),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(6),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.48),
                  shape: BoxShape.circle,
                ),
                child: const Padding(
                  padding: EdgeInsets.all(6),
                  child: Icon(Icons.fullscreen, color: Colors.white, size: 20),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FullscreenImagePage extends StatelessWidget {
  const _FullscreenImagePage({required this.imageUrl, required this.title});

  final String imageUrl;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(title),
      ),
      body: SafeArea(
        child: Center(
          child: InteractiveViewer(
            minScale: 0.7,
            maxScale: 4,
            child: Image.network(
              imageUrl,
              fit: BoxFit.contain,
              loadingBuilder: (context, child, progress) => progress == null
                  ? child
                  : const Center(child: CircularProgressIndicator()),
              errorBuilder: (context, error, stackTrace) => const Icon(
                Icons.broken_image_outlined,
                color: Colors.white70,
                size: 54,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FullscreenVideoPage extends StatefulWidget {
  const _FullscreenVideoPage({required this.videoUrl});

  final String videoUrl;

  @override
  State<_FullscreenVideoPage> createState() => _FullscreenVideoPageState();
}

class _FullscreenVideoPageState extends State<_FullscreenVideoPage> {
  late final VideoPlayerController controller;
  late final Future<void> initializeFuture;

  @override
  void initState() {
    super.initState();
    controller = VideoPlayerController.networkUrl(Uri.parse(widget.videoUrl));
    initializeFuture = controller.initialize().then((_) async {
      await controller.setLooping(false);
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> togglePlayback() async {
    if (!controller.value.isInitialized) return;
    if (controller.value.isPlaying) {
      await controller.pause();
      return;
    }
    if (controller.value.position >= controller.value.duration) {
      await controller.seekTo(Duration.zero);
    }
    await controller.play();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: const Text('Video'),
      ),
      body: SafeArea(
        child: FutureBuilder<void>(
          future: initializeFuture,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snapshot.hasError || !controller.value.isInitialized) {
              return const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.error_outline, color: Colors.white70, size: 46),
                    SizedBox(height: 10),
                    Text(
                      'Could not play video',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
              );
            }
            final aspectRatio = controller.value.aspectRatio <= 0
                ? 16 / 9
                : controller.value.aspectRatio;
            return ValueListenableBuilder<VideoPlayerValue>(
              valueListenable: controller,
              builder: (context, value, child) => Stack(
                alignment: Alignment.center,
                children: [
                  Center(
                    child: AspectRatio(aspectRatio: aspectRatio, child: child),
                  ),
                  Positioned.fill(
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(onTap: togglePlayback),
                    ),
                  ),
                  AnimatedOpacity(
                    opacity: value.isPlaying ? 0 : 1,
                    duration: const Duration(milliseconds: 160),
                    child: IgnorePointer(
                      child: CircleAvatar(
                        radius: 34,
                        backgroundColor: Colors.black.withValues(alpha: 0.55),
                        foregroundColor: Colors.white,
                        child: const Icon(Icons.play_arrow_rounded, size: 46),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 16,
                    right: 16,
                    bottom: 18,
                    child: VideoProgressIndicator(
                      controller,
                      allowScrubbing: true,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      colors: const VideoProgressColors(
                        playedColor: Color(0xFF128C7E),
                        bufferedColor: Colors.white38,
                        backgroundColor: Colors.white24,
                      ),
                    ),
                  ),
                ],
              ),
              child: VideoPlayer(controller),
            );
          },
        ),
      ),
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({
    required this.message,
    required this.showSender,
    required this.serverBaseUrl,
  });

  final ChatMessage message;
  final bool showSender;
  final String serverBaseUrl;

  @override
  Widget build(BuildContext context) {
    final isMine = message.isMine;
    final palette = BoyzChatPalette.of(context);
    final bubbleColor = isMine ? palette.myBubble : palette.otherBubble;
    final radius = BorderRadius.only(
      topLeft: const Radius.circular(18),
      topRight: const Radius.circular(18),
      bottomLeft: Radius.circular(isMine ? 18 : 5),
      bottomRight: Radius.circular(isMine ? 5 : 18),
    );

    return Align(
      alignment: isMine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.78,
        ),
        margin: EdgeInsets.only(
          left: isMine ? 44 : 0,
          right: isMine ? 0 : 44,
          top: showSender ? 10 : 4,
          bottom: 4,
        ),
        padding: const EdgeInsets.fromLTRB(12, 8, 10, 6),
        decoration: BoxDecoration(
          color: bubbleColor,
          borderRadius: radius,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 5,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment:
              isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showSender) ...[
              Text(
                message.handle,
                style: TextStyle(
                  color: palette.senderName,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 3),
            ],
            buildMessageContent(context),
            const SizedBox(height: 4),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _formatMessageTime(message.createdAt),
                  style: TextStyle(color: Colors.grey.shade600, fontSize: 11),
                ),
                if (isMine) ...[
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.done_all,
                    size: 15,
                    color: Color(0xFF34B7F1),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget buildMessageContent(BuildContext context) {
    final mediaUrl = resolvedMediaUrl();
    if ((message.kind == 'image' || message.kind == 'gif') &&
        mediaUrl != null) {
      return _ImageMessageEmbed(imageUrl: mediaUrl, kind: message.kind);
    }
    if (message.kind == 'video' && mediaUrl != null) {
      return _InlineVideoPlayer(videoUrl: mediaUrl);
    }
    return Text(
      message.content,
      style: const TextStyle(fontSize: 15.5, height: 1.28),
    );
  }

  String? resolvedMediaUrl() {
    final mediaUrl = message.mediaUrl;
    if (mediaUrl == null || mediaUrl.isEmpty) return null;
    final uri = Uri.tryParse(mediaUrl);
    if (uri != null && uri.hasScheme) return mediaUrl;
    return '$serverBaseUrl$mediaUrl';
  }

  static String _formatMessageTime(DateTime? value) {
    final local = (value ?? DateTime.now()).toLocal();
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '$hour:$minute';
  }
}
