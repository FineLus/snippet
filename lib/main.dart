import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:html/parser.dart' as html_parser;
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:xml/xml.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const NewsReaderApp());
}

// 앱 전역 알림 상태 및 테스트 알림 발송 관리
class NotificationStore {
  static final ValueNotifier<bool> hasUnread = ValueNotifier<bool>(true);
  static final ValueNotifier<List> items = ValueNotifier<List>([
    {
      'title': '9개 주요 언론사 피드 확대 적용 완료',
      'body':
      '연합뉴스, SBS, 한국경제, 매일경제, 동아일보, 조선일보, 한겨레, 경향신문, 전자신문 뉴스를 한곳에서 받아볼 수 있습니다.',
      'time': '오늘',
      'isUnread': true,
    },
    {
      'title': '언론사별 관점 대조기 및 활동 기록 기능 안내',
      'body':
      '기사 상세 화면에서 타 언론사와 논조를 비교하고, 좋아요·댓글 남긴 기사를 북마크 탭에서 모아보세요.',
      'time': '오늘',
      'isUnread': false,
    },
  ]);

  static void addTestNotification({String? sampleHeadline}) {
    final now = DateTime.now();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    final ss = now.second.toString().padLeft(2, '0');

    final String bodyText =
    (sampleHeadline != null && sampleHeadline.isNotEmpty)
        ? '주요 헤드라인: "$sampleHeadline"'
        : '매일 아침 8시 주요 뉴스 브리핑 알림이 정상적으로 동작합니다.';

    final updated = List.from(items.value);
    updated.insert(0, {
      'title': '🔔 [테스트] 스니펫 주요 뉴스 알림',
      'body': bodyText,
      'time': '$hh:$mm:$ss',
      'isUnread': true,
    });
    items.value = updated;
    hasUnread.value = true;
  }

  static void markAllAsRead() {
    final updated = items.value.map((e) {
      final copy = Map.from(e as Map);
      copy['isUnread'] = false;
      return copy;
    }).toList();
    items.value = updated;
    hasUnread.value = false;
  }

  static void markSingleAsRead(int index) {
    final updated = List.from(items.value);
    if (index >= 0 && index < updated.length) {
      final copy = Map.from(updated[index] as Map);
      copy['isUnread'] = false;
      updated[index] = copy;
      items.value = updated;
      hasUnread.value = updated.any((e) => (e as Map)['isUnread'] == true);
    }
  }
}

// 기기 로컬 저장소(SharedPreferences) 관리 클래스
class LocalStorageService {
  static const String _keyDarkMode = 'snippet_dark_mode';
  static const String _keyApiKey = 'snippet_gemini_api_key';
  static const String _keyMorningNoti = 'snippet_morning_noti';
  static const String _keyNickname = 'snippet_user_nickname';
  static const String _keyShowAiSettings = 'snippet_show_ai_settings';
  static const String _keyShowNotiTest = 'snippet_show_noti_test';
  static const String _keyBookmarks = 'snippet_bookmarks';
  static const String _keyLikedArticles = 'snippet_liked_articles';
  static const String _keyCommentedArticles = 'snippet_commented_articles';
  static const String _keyReactionsMap = 'snippet_reactions_map';
  static const String _keyComments = 'snippet_comments_map';

  static Future<bool> loadDarkMode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyDarkMode) ?? false;
  }

  static Future<void> saveDarkMode(bool isDark) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyDarkMode, isDark);
  }

  static Future<String> loadApiKey() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyApiKey) ?? '';
  }

  static Future<void> saveApiKey(String apiKey) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyApiKey, apiKey);
  }

  static Future<bool> loadMorningNotification() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyMorningNoti) ?? true;
  }

  static Future<void> saveMorningNotification(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyMorningNoti, enabled);
  }

  static Future<String> loadNickname() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_keyNickname) ?? '';
  }

  static Future<void> saveNickname(String nickname) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyNickname, nickname);
  }

  static Future<bool> loadShowAiSettings() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyShowAiSettings) ?? true;
  }

  static Future<void> saveShowAiSettings(bool show) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyShowAiSettings, show);
  }

  static Future<bool> loadShowNotificationTest() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_keyShowNotiTest) ?? true;
  }

  static Future<void> saveShowNotificationTest(bool show) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyShowNotiTest, show);
  }

  static Map<String, dynamic> _serializeArticle(Map news) {
    return {
      'category': news['category'] ?? '',
      'author': news['author'] ?? '',
      'topic': news['topic'] ?? '',
      'title': news['title'] ?? '',
      'link': news['link'] ?? '',
      'timeAgo': news['timeAgo'] ?? '',
      'date': news['date'] ?? '',
      'rssLead': news['rssLead'] ?? '',
      'imageUrl': news['imageUrl'],
      'articleImages': news['articleImages'],
      'fullBody': news['fullBody'],
      'aiSummary': news['aiSummary'],
      'perspectiveComparison': news['perspectiveComparison'],
      'userCommentPreview': news['userCommentPreview'],
      'userCommentTime': news['userCommentTime'],
      'userCommentCount': news['userCommentCount'],
    };
  }

  static Future<List> _loadArticleList(
      String storageKey,
      Color fallbackColor,
      IconData fallbackIcon,
      ) async {
    final prefs = await SharedPreferences.getInstance();
    final rawJson = prefs.getString(storageKey);
    if (rawJson == null || rawJson.isEmpty) return [];

    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is List) {
        final List loaded = [];
        for (final item in decoded) {
          if (item is Map) {
            final map = Map.from(item);
            map['color'] = fallbackColor;
            map['icon'] = fallbackIcon;
            loaded.add(map);
          }
        }
        return loaded;
      }
    } catch (_) {}
    return [];
  }

  static Future<void> _saveArticleList(String storageKey, List articles) async {
    final prefs = await SharedPreferences.getInstance();
    final List serializableList = [];

    for (final item in articles) {
      if (item is Map) {
        serializableList.add(_serializeArticle(item));
      }
    }

    await prefs.setString(storageKey, jsonEncode(serializableList));
  }

  static Future<List> loadBookmarks() async {
    return _loadArticleList(
      _keyBookmarks,
      CupertinoColors.systemBlue,
      CupertinoIcons.news_solid,
    );
  }

  static Future<void> saveBookmarks(List bookmarks) async {
    await _saveArticleList(_keyBookmarks, bookmarks);
  }

  static Future<List> loadLikedArticles() async {
    return _loadArticleList(
      _keyLikedArticles,
      CupertinoColors.systemIndigo,
      CupertinoIcons.hand_thumbsup_fill,
    );
  }

  static Future<void> saveLikedArticles(List likedArticles) async {
    await _saveArticleList(_keyLikedArticles, likedArticles);
  }

  static Future<List> loadCommentedArticles() async {
    return _loadArticleList(
      _keyCommentedArticles,
      CupertinoColors.systemTeal,
      CupertinoIcons.chat_bubble_2_fill,
    );
  }

  static Future<void> saveCommentedArticles(List commentedArticles) async {
    await _saveArticleList(_keyCommentedArticles, commentedArticles);
  }

  static String articleKey(Map news) {
    final link = (news['link'] ?? '').toString().trim();
    if (link.isNotEmpty) return link;
    return (news['title'] ?? '').toString().trim();
  }

  // 기사별 좋아요('like') / 싫어요('dislike') 상태 조회 및 저장
  static Future<String?> loadReactionForArticle(Map news) async {
    final key = articleKey(news);
    if (key.isEmpty) return null;

    final prefs = await SharedPreferences.getInstance();
    final rawJson = prefs.getString(_keyReactionsMap);
    if (rawJson == null || rawJson.isEmpty) return null;

    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is Map && decoded[key] is String) {
        return decoded[key] as String;
      }
    } catch (_) {}
    return null;
  }

  static Future<void> saveReactionForArticle(Map news, String? reaction) async {
    final key = articleKey(news);
    if (key.isEmpty) return;

    final prefs = await SharedPreferences.getInstance();
    Map reactionsMap = {};

    final rawJson = prefs.getString(_keyReactionsMap);
    if (rawJson != null && rawJson.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawJson);
        if (decoded is Map) {
          reactionsMap = Map.from(decoded);
        }
      } catch (_) {}
    }

    if (reaction == null || reaction.isEmpty) {
      reactionsMap.remove(key);
    } else {
      reactionsMap[key] = reaction;
    }

    await prefs.setString(_keyReactionsMap, jsonEncode(reactionsMap));
  }

  static Future<List> loadCommentsForArticle(Map news) async {
    final key = articleKey(news);
    if (key.isEmpty) return [];

    final prefs = await SharedPreferences.getInstance();
    final rawJson = prefs.getString(_keyComments);
    if (rawJson == null || rawJson.isEmpty) return [];

    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is Map && decoded[key] is List) {
        final List result = [];
        for (final c in decoded[key]) {
          if (c is Map) {
            result.add(Map.from(c));
          }
        }
        return result;
      }
    } catch (_) {}
    return [];
  }

  static Future<void> saveCommentsForArticle(Map news, List comments) async {
    final key = articleKey(news);
    if (key.isEmpty) return;

    final prefs = await SharedPreferences.getInstance();
    Map allComments = {};

    final rawJson = prefs.getString(_keyComments);
    if (rawJson != null && rawJson.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawJson);
        if (decoded is Map) {
          allComments = Map.from(decoded);
        }
      } catch (_) {}
    }

    final List cleanComments = [];
    for (final c in comments) {
      if (c is Map) {
        cleanComments.add({
          'id': (c['id'] ?? '').toString(),
          'email': (c['email'] ?? '').toString(),
          'nickname': (c['nickname'] ?? '').toString(),
          'content': (c['content'] ?? '').toString(),
          'time': (c['time'] ?? '').toString(),
        });
      }
    }

    if (cleanComments.isEmpty) {
      allComments.remove(key);
    } else {
      allComments[key] = cleanComments;
    }
    await prefs.setString(_keyComments, jsonEncode(allComments));
  }
}

// 앱 전체의 테마(라이트/다크), 구글 로그인 상태, 별명, AI API 키, UI 표시 설정 관리
class NewsReaderApp extends StatefulWidget {
  const NewsReaderApp({super.key});

  @override
  State<NewsReaderApp> createState() => _NewsReaderAppState();
}

class _NewsReaderAppState extends State<NewsReaderApp> {
  bool _isDarkMode = false;
  bool _isGuestMode = false;
  bool _isSigningIn = false;
  bool _showAiSettings = true;
  bool _showNotificationTest = true;
  String? _authErrorMessage;

  String _geminiApiKey = '';
  String _nickname = '';

  final GoogleSignIn _googleSignIn = GoogleSignIn(
    scopes: ['email', 'profile'],
  );
  GoogleSignInAccount? _currentUser;

  @override
  void initState() {
    super.initState();
    _loadSavedPreferences();
    _googleSignIn.onCurrentUserChanged.listen((GoogleSignInAccount? account) {
      if (mounted) {
        setState(() {
          _currentUser = account;
          if (account != null) {
            _isGuestMode = false;
          }
        });
      }
    });
    _googleSignIn.signInSilently();
  }

  Future<void> _loadSavedPreferences() async {
    final savedDark = await LocalStorageService.loadDarkMode();
    final savedKey = await LocalStorageService.loadApiKey();
    final savedNickname = await LocalStorageService.loadNickname();
    final savedShowAi = await LocalStorageService.loadShowAiSettings();
    final savedShowNotiTest =
    await LocalStorageService.loadShowNotificationTest();
    if (mounted) {
      setState(() {
        _isDarkMode = savedDark;
        _geminiApiKey = savedKey;
        _nickname = savedNickname;
        _showAiSettings = savedShowAi;
        _showNotificationTest = savedShowNotiTest;
      });
    }
  }

  void _changeTheme(bool isDark) {
    setState(() {
      _isDarkMode = isDark;
    });
    LocalStorageService.saveDarkMode(isDark);
  }

  void _updateApiKey(String newKey) {
    final trimmed = newKey.trim();
    setState(() {
      _geminiApiKey = trimmed;
    });
    LocalStorageService.saveApiKey(trimmed);
  }

  void _updateNickname(String newNickname) {
    final trimmed = newNickname.trim();
    setState(() {
      _nickname = trimmed;
    });
    LocalStorageService.saveNickname(trimmed);
  }

  void _updateShowAiSettings(bool show) {
    setState(() {
      _showAiSettings = show;
    });
    LocalStorageService.saveShowAiSettings(show);
  }

  void _updateShowNotificationTest(bool show) {
    setState(() {
      _showNotificationTest = show;
    });
    LocalStorageService.saveShowNotificationTest(show);
  }

  Future<void> _handleGoogleSignIn() async {
    setState(() {
      _isSigningIn = true;
      _authErrorMessage = null;
    });

    try {
      final account = await _googleSignIn.signIn();
      if (mounted) {
        setState(() {
          _currentUser = account;
          _isSigningIn = false;
          if (account != null) {
            _isGuestMode = false;
          }
        });
      }
    } on PlatformException catch (e) {
      if (mounted) {
        setState(() {
          _isSigningIn = false;
          if (e.code == 'sign_in_canceled') {
            _authErrorMessage = null;
          } else {
            _authErrorMessage =
            '구글 로그인 실패 (${e.code}): Google Cloud 콘솔에 패키지명과 SHA-1 인증서가 등록되어 있는지 확인해 주세요.';
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSigningIn = false;
          _authErrorMessage = '로그인 중 오류가 발생했습니다: $e';
        });
      }
    }
  }

  Future<void> _handleGoogleSignOut() async {
    try {
      await _googleSignIn.signOut();
    } catch (_) {}
    if (mounted) {
      setState(() {
        _currentUser = null;
        _isGuestMode = false;
        _authErrorMessage = null;
      });
    }
  }

  void _enterGuestMode() {
    setState(() {
      _isGuestMode = true;
      _authErrorMessage = null;
    });
  }

  void _exitGuestModeToLogin() {
    setState(() {
      _isGuestMode = false;
      _authErrorMessage = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final bool isAuthenticated = _currentUser != null || _isGuestMode;

    return CupertinoApp(
      title: '스니펫',
      theme: CupertinoThemeData(
        brightness: _isDarkMode ? Brightness.dark : Brightness.light,
        primaryColor: CupertinoColors.systemBlue,
        scaffoldBackgroundColor: CupertinoColors.systemGroupedBackground,
      ),
      home: isAuthenticated
          ? MainTabScreen(
        isDarkMode: _isDarkMode,
        onThemeChanged: _changeTheme,
        currentUser: _currentUser,
        nickname: _nickname,
        onNicknameChanged: _updateNickname,
        showAiSettings: _showAiSettings,
        onShowAiSettingsChanged: _updateShowAiSettings,
        showNotificationTest: _showNotificationTest,
        onShowNotificationTestChanged: _updateShowNotificationTest,
        onSignIn: _handleGoogleSignIn,
        onSignOut: _handleGoogleSignOut,
        onGoToLoginScreen: _exitGuestModeToLogin,
        apiKey: _geminiApiKey,
        onApiKeyChanged: _updateApiKey,
      )
          : LoginPage(
        isSigningIn: _isSigningIn,
        errorMessage: _authErrorMessage,
        onGoogleSignIn: _handleGoogleSignIn,
        onContinueAsGuest: _enterGuestMode,
      ),
    );
  }
}

// 0. [로그인 화면] 구글 로그인 전용 첫 화면
class LoginPage extends StatelessWidget {
  final bool isSigningIn;
  final String? errorMessage;
  final VoidCallback onGoogleSignIn;
  final VoidCallback onContinueAsGuest;

  const LoginPage({
    super.key,
    required this.isSigningIn,
    required this.errorMessage,
    required this.onGoogleSignIn,
    required this.onContinueAsGuest,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = CupertinoColors.systemBackground.resolveFrom(context);
    final labelColor = CupertinoColors.label.resolveFrom(context);
    final secondaryLabelColor =
    CupertinoColors.secondaryLabel.resolveFrom(context);
    final borderColor = CupertinoColors.systemGrey4.resolveFrom(context);

    return CupertinoPageScaffold(
      backgroundColor: bgColor,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28.0, vertical: 24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(flex: 2),
              Center(
                child: Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    color: CupertinoColors.systemBlue.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Icon(
                    CupertinoIcons.news_solid,
                    size: 38,
                    color: CupertinoColors.systemBlue,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                '스니펫',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.8,
                  color: labelColor,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '주요 언론사 실시간 뉴스와 AI 논조 대조를\n한곳에서 깔끔하게 모아보세요.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15.5,
                  height: 1.5,
                  color: secondaryLabelColor,
                ),
              ),
              const Spacer(flex: 3),
              if (errorMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: CupertinoColors.systemRed.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    errorMessage!,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      color: CupertinoColors.systemRed,
                    ),
                  ),
                ),
              ],
              GestureDetector(
                onTap: isSigningIn ? null : onGoogleSignIn,
                child: Container(
                  height: 54,
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: borderColor, width: 1.2),
                    boxShadow: [
                      BoxShadow(
                        color: CupertinoColors.black.withOpacity(0.04),
                        blurRadius: 10,
                        offset: const Offset(0, 3),
                      ),
                    ],
                  ),
                  child: isSigningIn
                      ? const Center(child: CupertinoActivityIndicator())
                      : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 24,
                        height: 24,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color:
                          CupertinoColors.systemBlue.withOpacity(0.12),
                          shape: BoxShape.circle,
                        ),
                        child: const Text(
                          'G',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            color: CupertinoColors.systemBlue,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        'Google 계정으로 계속하기',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: labelColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              CupertinoButton(
                onPressed: isSigningIn ? null : onContinueAsGuest,
                child: Text(
                  '로그인 없이 둘러보기',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: secondaryLabelColor,
                  ),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}

// 1. 하단 탭바(홈, 북마크, 설정) 및 활동 기록(북마크/좋아요/댓글)을 관리하는 메인 화면
class MainTabScreen extends StatefulWidget {
  final bool isDarkMode;
  final Function(bool) onThemeChanged;
  final GoogleSignInAccount? currentUser;
  final String nickname;
  final Function(String) onNicknameChanged;
  final bool showAiSettings;
  final Function(bool) onShowAiSettingsChanged;
  final bool showNotificationTest;
  final Function(bool) onShowNotificationTestChanged;
  final Future<void> Function() onSignIn;
  final Future<void> Function() onSignOut;
  final VoidCallback onGoToLoginScreen;
  final String apiKey;
  final Function(String) onApiKeyChanged;

  const MainTabScreen({
    super.key,
    required this.isDarkMode,
    required this.onThemeChanged,
    required this.currentUser,
    required this.nickname,
    required this.onNicknameChanged,
    required this.showAiSettings,
    required this.onShowAiSettingsChanged,
    required this.showNotificationTest,
    required this.onShowNotificationTestChanged,
    required this.onSignIn,
    required this.onSignOut,
    required this.onGoToLoginScreen,
    required this.apiKey,
    required this.onApiKeyChanged,
  });

  @override
  State<MainTabScreen> createState() => _MainTabScreenState();
}

class _MainTabScreenState extends State<MainTabScreen> {
  final List _bookmarkedNews = [];
  final List _likedNews = [];
  final List _commentedNews = [];
  String? _latestTopHeadline;

  @override
  void initState() {
    super.initState();
    _loadAllSavedActivities();
  }

  Future<void> _loadAllSavedActivities() async {
    final savedBookmarks = await LocalStorageService.loadBookmarks();
    final savedLiked = await LocalStorageService.loadLikedArticles();
    final savedCommented = await LocalStorageService.loadCommentedArticles();
    if (mounted) {
      setState(() {
        _bookmarkedNews
          ..clear()
          ..addAll(savedBookmarks);
        _likedNews
          ..clear()
          ..addAll(savedLiked);
        _commentedNews
          ..clear()
          ..addAll(savedCommented);
      });
    }
  }

  void _toggleBookmark(Map news) {
    final key = LocalStorageService.articleKey(news);
    setState(() {
      final isExist = _bookmarkedNews
          .any((item) => LocalStorageService.articleKey(item as Map) == key);
      if (isExist) {
        _bookmarkedNews.removeWhere(
                (item) => LocalStorageService.articleKey(item as Map) == key);
      } else {
        _bookmarkedNews.insert(0, Map.from(news));
      }
    });
    LocalStorageService.saveBookmarks(_bookmarkedNews);
  }

  void _syncBookmarksToStorage() {
    LocalStorageService.saveBookmarks(_bookmarkedNews);
  }

  bool _isBookmarked(Map news) {
    final key = LocalStorageService.articleKey(news);
    return _bookmarkedNews
        .any((item) => LocalStorageService.articleKey(item as Map) == key);
  }

  // 좋아요 상태 변경 시 북마크 탭의 '좋아요' 목록과 실시간 동기화
  void _handleReactionChanged(Map news, String? reaction) {
    final key = LocalStorageService.articleKey(news);
    setState(() {
      _likedNews.removeWhere(
              (item) => LocalStorageService.articleKey(item as Map) == key);
      if (reaction == 'like') {
        final copy = Map.from(news);
        copy['color'] = CupertinoColors.systemIndigo;
        copy['icon'] = CupertinoIcons.hand_thumbsup_fill;
        _likedNews.insert(0, copy);
      }
    });
    LocalStorageService.saveLikedArticles(_likedNews);
  }

  // 댓글 작성/삭제 시 북마크 탭의 '댓글' 목록과 실시간 동기화
  void _handleCommentsActivityChanged(Map news, List comments) {
    final key = LocalStorageService.articleKey(news);
    setState(() {
      _commentedNews.removeWhere(
              (item) => LocalStorageService.articleKey(item as Map) == key);
      if (comments.isNotEmpty) {
        final latest = comments.first as Map;
        final copy = Map.from(news);
        copy['userCommentPreview'] = (latest['content'] ?? '').toString();
        copy['userCommentTime'] = (latest['time'] ?? '').toString();
        copy['userCommentCount'] = comments.length;
        copy['color'] = CupertinoColors.systemTeal;
        copy['icon'] = CupertinoIcons.chat_bubble_2_fill;
        _commentedNews.insert(0, copy);
      }
    });
    LocalStorageService.saveCommentedArticles(_commentedNews);
  }

  @override
  Widget build(BuildContext context) {
    return CupertinoTabScaffold(
      tabBar: CupertinoTabBar(
        items: const [
          BottomNavigationBarItem(
            icon: Icon(CupertinoIcons.news),
            activeIcon: Icon(CupertinoIcons.news_solid),
            label: '홈',
          ),
          BottomNavigationBarItem(
            icon: Icon(CupertinoIcons.bookmark),
            activeIcon: Icon(CupertinoIcons.bookmark_fill),
            label: '북마크',
          ),
          BottomNavigationBarItem(
            icon: Icon(CupertinoIcons.settings),
            activeIcon: Icon(CupertinoIcons.settings_solid),
            label: '설정',
          ),
        ],
      ),
      tabBuilder: (context, index) {
        switch (index) {
          case 0:
            return CupertinoTabView(
              builder: (context) => NewsHomePage(
                onToggleBookmark: _toggleBookmark,
                onBookmarksChanged: _syncBookmarksToStorage,
                isBookmarked: _isBookmarked,
                onReactionChanged: _handleReactionChanged,
                onCommentsActivityChanged: _handleCommentsActivityChanged,
                onTopHeadlineLoaded: (headline) {
                  _latestTopHeadline = headline;
                },
                currentUser: widget.currentUser,
                nickname: widget.nickname,
                onGoToLoginScreen: widget.onGoToLoginScreen,
                apiKey: widget.apiKey,
                onApiKeyChanged: widget.onApiKeyChanged,
              ),
            );
          case 1:
            return CupertinoTabView(
              builder: (context) => BookmarkPage(
                bookmarkedNews: _bookmarkedNews,
                likedNews: _likedNews,
                commentedNews: _commentedNews,
                onToggleBookmark: _toggleBookmark,
                onBookmarksChanged: _syncBookmarksToStorage,
                onReactionChanged: _handleReactionChanged,
                onCommentsActivityChanged: _handleCommentsActivityChanged,
                currentUser: widget.currentUser,
                nickname: widget.nickname,
                onGoToLoginScreen: widget.onGoToLoginScreen,
                apiKey: widget.apiKey,
                onApiKeyChanged: widget.onApiKeyChanged,
              ),
            );
          case 2:
          default:
            return CupertinoTabView(
              builder: (context) => SettingsPage(
                isDarkMode: widget.isDarkMode,
                onThemeChanged: widget.onThemeChanged,
                currentUser: widget.currentUser,
                nickname: widget.nickname,
                onNicknameChanged: widget.onNicknameChanged,
                showAiSettings: widget.showAiSettings,
                onShowAiSettingsChanged: widget.onShowAiSettingsChanged,
                showNotificationTest: widget.showNotificationTest,
                onShowNotificationTestChanged:
                widget.onShowNotificationTestChanged,
                sampleHeadline: _latestTopHeadline,
                onSignIn: widget.onSignIn,
                onSignOut: widget.onSignOut,
                onGoToLoginScreen: widget.onGoToLoginScreen,
                apiKey: widget.apiKey,
                onApiKeyChanged: widget.onApiKeyChanged,
              ),
            );
        }
      },
    );
  }
}

// 공통 뉴스 유틸리티 (별명 처리, 키워드 추출, 날짜 포맷 파싱, 이미지 URL 정규화)
class NewsHelper {
  static String resolveDisplayNickname({
    required String customNickname,
    required String email,
  }) {
    if (customNickname.trim().isNotEmpty) {
      return customNickname.trim();
    }
    if (email.contains('@')) {
      final prefix = email.split('@').first.trim();
      if (prefix.isNotEmpty) return prefix;
    }
    return '익명 독자';
  }

  // 기사 제목에서 타 언론사 검색용 핵심 키워드 추출
  static String extractSearchKeywordsFromTitle(String title,
      {int maxWords = 4}) {
    final cleaned = title
        .replaceAll(RegExp(r'\[[^\]]*\]'), ' ')
        .replaceAll(RegExp(r'\([^\)]*\)'), ' ')
        .replaceAll(RegExp(r'''["'‘’“”·…?!,~:;]+'''), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();

    final tokens = cleaned
        .split(' ')
        .map((t) => t.trim())
        .where((t) => t.length >= 2)
        .toList();

    if (tokens.isEmpty) return title.trim();
    return tokens.take(maxWords).join(' ');
  }

  static String cleanHtmlText(String htmlStr) {
    if (htmlStr.isEmpty) return '';
    final fragment = html_parser.parseFragment(htmlStr);
    final text = fragment.text ?? '';
    return text.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static DateTime? parsePubDate(String pubDate) {
    final trimmed = pubDate.trim();
    if (trimmed.isEmpty) return null;

    try {
      return HttpDate.parse(trimmed).toLocal();
    } catch (_) {}

    try {
      final iso = DateTime.tryParse(trimmed);
      if (iso != null) return iso.toLocal();
    } catch (_) {}

    return null;
  }

  static String formatRelativeTime(String pubDate) {
    final parsed = parsePubDate(pubDate);
    if (parsed == null) return '최신';

    final diff = DateTime.now().difference(parsed);
    if (diff.isNegative || diff.inMinutes < 1) return '방금 전';
    if (diff.inMinutes < 60) return '${diff.inMinutes}분 전';
    if (diff.inHours < 24) return '${diff.inHours}시간 전';
    return '${diff.inDays}일 전';
  }

  static String formatDateString(String pubDate) {
    final parsed = parsePubDate(pubDate);
    if (parsed == null) return '오늘';

    final m = parsed.month.toString().padLeft(2, '0');
    final d = parsed.day.toString().padLeft(2, '0');
    final hh = parsed.hour.toString().padLeft(2, '0');
    final mm = parsed.minute.toString().padLeft(2, '0');
    return '${parsed.year}.$m.$d $hh:$mm';
  }

  static String? normalizeImageUrl(String? rawUrl, String baseUrl) {
    if (rawUrl == null || rawUrl.trim().isEmpty) return null;
    String cleaned = rawUrl.trim();
    if (cleaned.startsWith('data:')) return null;

    try {
      if (cleaned.startsWith('//')) {
        cleaned = 'https:$cleaned';
      } else if (!cleaned.startsWith('http://') &&
          !cleaned.startsWith('https://')) {
        if (baseUrl.isNotEmpty) {
          cleaned = Uri.parse(baseUrl).resolve(cleaned).toString();
        } else {
          return null;
        }
      }

      final lower = cleaned.toLowerCase();
      if (lower.contains('logo') ||
          lower.contains('default') ||
          lower.contains('blank') ||
          lower.contains('icon') ||
          lower.contains('banner') ||
          lower.contains('btn') ||
          lower.contains('1x1')) {
        return null;
      }

      return cleaned;
    } catch (_) {
      return null;
    }
  }

  static String extractDirectPublisherUrl(String rawLink) {
    if (rawLink.isEmpty) return '';
    try {
      if (rawLink.contains('bing.com/news/apiclick')) {
        final uri = Uri.parse(rawLink);
        final target = uri.queryParameters['url'];
        if (target != null && target.startsWith('http')) {
          return target;
        }
      }
    } catch (_) {}
    return rawLink;
  }
}

// 2. [홈 탭] 9개 주요 언론사 공식 RSS 병렬 연동 + 실제 취재 사진 썸네일
class NewsHomePage extends StatefulWidget {
  final Function(Map) onToggleBookmark;
  final VoidCallback onBookmarksChanged;
  final bool Function(Map) isBookmarked;
  final Function(Map, String?) onReactionChanged;
  final Function(Map, List) onCommentsActivityChanged;
  final Function(String) onTopHeadlineLoaded;
  final GoogleSignInAccount? currentUser;
  final String nickname;
  final VoidCallback onGoToLoginScreen;
  final String apiKey;
  final Function(String) onApiKeyChanged;

  const NewsHomePage({
    super.key,
    required this.onToggleBookmark,
    required this.onBookmarksChanged,
    required this.isBookmarked,
    required this.onReactionChanged,
    required this.onCommentsActivityChanged,
    required this.onTopHeadlineLoaded,
    required this.currentUser,
    required this.nickname,
    required this.onGoToLoginScreen,
    required this.apiKey,
    required this.onApiKeyChanged,
  });

  @override
  State<NewsHomePage> createState() => _NewsHomePageState();
}

class _NewsHomePageState extends State<NewsHomePage> {
  final List<String> _topics = [
    '전체',
    '산업/테크',
    '경제/증시',
    '게임/콘텐츠',
    '우주/과학',
    '건강/라이프',
    '국제/세계',
  ];

  // 카테고리별 다중 언론사 공식 RSS 목록 (병렬 조회)
  final Map _topicRssFeeds = {
    '전체': [
      {'url': 'https://www.yna.co.kr/rss/news.xml', 'source': '연합뉴스'},
      {
        'url': 'https://news.sbs.co.kr/news/TopicRssFeed.do?plink=RSSREADER',
        'source': 'SBS'
      },
      {'url': 'https://www.hankyung.com/feed/all-news', 'source': '한국경제'},
      {'url': 'https://www.mk.co.kr/rss/30000001/', 'source': '매일경제'},
      {'url': 'https://rss.donga.com/total.xml', 'source': '동아일보'},
      {
        'url': 'https://www.chosun.com/arc/outboundfeeds/rss/?outputType=xml',
        'source': '조선일보'
      },
      {'url': 'https://www.hani.co.kr/rss/', 'source': '한겨레'},
      {
        'url': 'https://www.khan.co.kr/rss/rssdata/total_news.xml',
        'source': '경향신문'
      },
    ],
    '산업/테크': [
      {'url': 'https://rss.etnews.com/Section901.xml', 'source': '전자신문'},
      {'url': 'https://www.hankyung.com/feed/it', 'source': '한국경제'},
      {'url': 'https://www.yna.co.kr/rss/industry.xml', 'source': '연합뉴스'},
      {'url': 'https://www.mk.co.kr/rss/50100032/', 'source': '매일경제'},
      {
        'url':
        'https://news.sbs.co.kr/news/SectionRssFeed.do?sectionId=09&plink=RSSREADER',
        'source': 'SBS'
      },
      {
        'url': 'https://www.khan.co.kr/rss/rssdata/it_news.xml',
        'source': '경향신문'
      },
    ],
    '경제/증시': [
      {'url': 'https://www.hankyung.com/feed/economy', 'source': '한국경제'},
      {'url': 'https://www.mk.co.kr/rss/30100041/', 'source': '매일경제'},
      {'url': 'https://www.mk.co.kr/rss/50200011/', 'source': '매일경제 증권'},
      {'url': 'https://www.yna.co.kr/rss/economy.xml', 'source': '연합뉴스'},
      {
        'url':
        'https://news.sbs.co.kr/news/SectionRssFeed.do?sectionId=02&plink=RSSREADER',
        'source': 'SBS'
      },
      {'url': 'https://rss.donga.com/economy.xml', 'source': '동아일보'},
      {
        'url':
        'https://www.chosun.com/arc/outboundfeeds/rss/category/economy/?outputType=xml',
        'source': '조선일보'
      },
    ],
    '게임/콘텐츠': [
      {'url': 'https://www.mk.co.kr/rss/50700001/', 'source': '매일경제'},
      {'url': 'https://rss.etnews.com/Section902.xml', 'source': '전자신문'},
      {'url': 'https://www.yna.co.kr/rss/culture.xml', 'source': '연합뉴스'},
      {'url': 'https://www.hani.co.kr/rss/culture/', 'source': '한겨레'},
      {
        'url': 'https://www.khan.co.kr/rss/rssdata/culture_news.xml',
        'source': '경향신문'
      },
      {'url': 'https://rss.donga.com/culture.xml', 'source': '동아일보'},
    ],
    '우주/과학': [
      {'url': 'https://rss.donga.com/science.xml', 'source': '동아일보'},
      {'url': 'https://www.hani.co.kr/rss/science/', 'source': '한겨레'},
      {
        'url':
        'https://news.sbs.co.kr/news/SectionRssFeed.do?sectionId=09&plink=RSSREADER',
        'source': 'SBS'
      },
      {'url': 'https://www.hankyung.com/feed/it', 'source': '한국경제'},
      {
        'url': 'https://www.khan.co.kr/rss/rssdata/it_news.xml',
        'source': '경향신문'
      },
    ],
    '건강/라이프': [
      {'url': 'https://rss.donga.com/health.xml', 'source': '동아일보'},
      {'url': 'https://www.yna.co.kr/rss/health.xml', 'source': '연합뉴스'},
      {'url': 'https://www.hankyung.com/feed/life', 'source': '한국경제'},
      {
        'url':
        'https://news.sbs.co.kr/news/SectionRssFeed.do?sectionId=08&plink=RSSREADER',
        'source': 'SBS'
      },
      {
        'url':
        'https://www.chosun.com/arc/outboundfeeds/rss/category/culture-life/?outputType=xml',
        'source': '조선일보'
      },
    ],
    '국제/세계': [
      {'url': 'https://www.yna.co.kr/rss/international.xml', 'source': '연합뉴스'},
      {
        'url':
        'https://news.sbs.co.kr/news/SectionRssFeed.do?sectionId=07&plink=RSSREADER',
        'source': 'SBS'
      },
      {'url': 'https://www.hankyung.com/feed/international', 'source': '한국경제'},
      {'url': 'https://www.mk.co.kr/rss/30300018/', 'source': '매일경제'},
      {
        'url':
        'https://www.chosun.com/arc/outboundfeeds/rss/category/international/?outputType=xml',
        'source': '조선일보'
      },
      {'url': 'https://rss.donga.com/international.xml', 'source': '동아일보'},
      {'url': 'https://www.hani.co.kr/rss/international/', 'source': '한겨레'},
    ],
  };

  String _selectedTopic = '전체';
  bool _isTrendingExpanded = false;

  bool _isLoading = true;
  String? _errorMessage;
  List _fetchedArticles = [];
  String _lastUpdatedText = '';
  int _requestToken = 0;

  @override
  void initState() {
    super.initState();
    _fetchMultiSourceRssNews(_selectedTopic);
  }

  Future<void> _fetchMultiSourceRssNews(String topic) async {
    final int currentToken = ++_requestToken;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _isTrendingExpanded = false;
    });

    try {
      final feeds = (_topicRssFeeds[topic] ?? _topicRssFeeds['전체']) as List;

      final results = await Future.wait(feeds.map((item) async {
        final feed = item as Map;
        final String url = (feed['url'] ?? '').toString();
        final String sourceName = (feed['source'] ?? '').toString();

        try {
          final response = await http.get(
            Uri.parse(url),
            headers: {
              'User-Agent':
              'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/126.0.0.0 Mobile Safari/537.36',
            },
          ).timeout(const Duration(seconds: 6));

          if (response.statusCode == 200) {
            final xmlString =
            utf8.decode(response.bodyBytes, allowMalformed: true);
            final document = XmlDocument.parse(xmlString);
            final items = document.findAllElements('item').take(8).toList();

            final List outletItems = [];
            for (final rssItem in items) {
              final rawTitle =
                  rssItem.findElements('title').firstOrNull?.innerText ?? '';
              final cleanTitle = NewsHelper.cleanHtmlText(rawTitle);
              if (cleanTitle.isEmpty) continue;

              final link =
                  rssItem.findElements('link').firstOrNull?.innerText.trim() ??
                      '';
              final pubDate =
                  rssItem.findElements('pubDate').firstOrNull?.innerText ?? '';
              final rawDescription = rssItem
                  .findElements('description')
                  .firstOrNull
                  ?.innerText ??
                  '';
              final author = rssItem
                  .findElements('author')
                  .firstOrNull
                  ?.innerText
                  .trim() ??
                  '';

              final String? rssImageUrl =
              _extractRssImage(rssItem, rawDescription, link);
              final cleanLead = NewsHelper.cleanHtmlText(rawDescription);
              final parsedDate = NewsHelper.parsePubDate(pubDate);

              outletItems.add({
                'category': sourceName,
                'author': author,
                'topic': topic == '전체' ? '주요 뉴스' : topic,
                'title': cleanTitle,
                'link': link,
                'pubDateObj': parsedDate,
                'timeAgo': NewsHelper.formatRelativeTime(pubDate),
                'date': NewsHelper.formatDateString(pubDate),
                'rssLead': cleanLead,
                'imageUrl': rssImageUrl,
                'articleImages': null,
                'fullBody': null,
                'aiSummary': null,
                'perspectiveComparison': null,
                'relatedOutlets': null,
                'comments': [],
              });
            }
            return outletItems;
          }
        } catch (_) {}
        return [];
      }));

      if (currentToken != _requestToken || !mounted) return;

      final List allMerged = [];
      final Set<String> seenTitles = {};

      for (final outletList in results) {
        for (final item in outletList) {
          final article = item as Map;
          final String titleKey = article['title'].toString();
          if (!seenTitles.contains(titleKey)) {
            seenTitles.add(titleKey);
            allMerged.add(article);
          }
        }
      }

      if (allMerged.isEmpty) {
        setState(() {
          _errorMessage = '언론사 뉴스 피드를 불러오지 못했습니다. 네트워크 연결을 확인해 주세요.';
          _isLoading = false;
        });
        return;
      }

      allMerged.sort((a, b) {
        final mapA = a as Map;
        final mapB = b as Map;
        final DateTime? da = mapA['pubDateObj'] as DateTime?;
        final DateTime? db = mapB['pubDateObj'] as DateTime?;
        if (da == null && db == null) return 0;
        if (da == null) return 1;
        if (db == null) return -1;
        return db.compareTo(da);
      });

      final List balancedTop = [];
      final Set<String> usedSourcesInTop = {};

      for (final item in allMerged) {
        if (balancedTop.length >= 5) break;
        final article = item as Map;
        final src = article['category'].toString();
        if (!usedSourcesInTop.contains(src)) {
          usedSourcesInTop.add(src);
          balancedTop.add(article);
        }
      }
      for (final item in allMerged) {
        if (balancedTop.length >= 5) break;
        if (!balancedTop.contains(item)) {
          balancedTop.add(item);
        }
      }

      final List remainingArticles =
      allMerged.where((a) => !balancedTop.contains(a)).take(23).toList();

      final List finalArticles = [
        ...balancedTop,
        ...remainingArticles,
      ];

      final List<Color> palette = [
        CupertinoColors.systemBlue,
        CupertinoColors.systemIndigo,
        CupertinoColors.systemPurple,
        CupertinoColors.systemTeal,
        CupertinoColors.systemOrange,
        CupertinoColors.systemGreen,
      ];

      final List<IconData> icons = [
        CupertinoIcons.news_solid,
        CupertinoIcons.doc_text_fill,
        CupertinoIcons.chart_bar_fill,
        CupertinoIcons.globe,
        CupertinoIcons.device_phone_portrait,
        CupertinoIcons.bolt_fill,
      ];

      for (int i = 0; i < finalArticles.length; i++) {
        final article = finalArticles[i] as Map;
        article['rank'] = '${i + 1}';
        article['color'] = palette[i % palette.length];
        article['icon'] = icons[i % icons.length];
      }

      if (finalArticles.isNotEmpty) {
        final firstArticle = finalArticles.first as Map;
        widget.onTopHeadlineLoaded((firstArticle['title'] ?? '').toString());
      }

      final now = DateTime.now();
      final hourStr = now.hour.toString().padLeft(2, '0');
      final minStr = now.minute.toString().padLeft(2, '0');

      setState(() {
        _fetchedArticles = finalArticles;
        _lastUpdatedText = '${now.month}월 ${now.day}일 $hourStr:$minStr 기준';
        _isLoading = false;
      });

      _hydrateArticleThumbnails(finalArticles.take(24).toList(), currentToken);
    } catch (e) {
      if (currentToken != _requestToken || !mounted) return;
      setState(() {
        _errorMessage = '인터넷 연결을 확인하거나 잠시 후 다시 시도해 주세요.\n($e)';
        _isLoading = false;
      });
    }
  }

  String? _extractRssImage(
      XmlElement item, String rawDescription, String baseLink) {
    final enclosure = item.findElements('enclosure').firstOrNull;
    final encUrl = enclosure?.getAttribute('url');
    if (encUrl != null && encUrl.isNotEmpty) {
      return NewsHelper.normalizeImageUrl(encUrl, baseLink);
    }

    for (final el in item.findAllElements('*')) {
      if (el.name.local == 'content' ||
          el.name.local == 'thumbnail' ||
          el.name.local == 'Image') {
        final mediaUrl = el.getAttribute('url') ?? el.innerText.trim();
        if (mediaUrl.isNotEmpty) {
          return NewsHelper.normalizeImageUrl(mediaUrl, baseLink);
        }
      }
    }

    if (rawDescription.isNotEmpty) {
      final frag = html_parser.parseFragment(rawDescription);
      final img = frag.querySelector('img');
      final src = img?.attributes['src'];
      if (src != null && src.isNotEmpty) {
        return NewsHelper.normalizeImageUrl(src, baseLink);
      }
    }

    return null;
  }

  Future<void> _hydrateArticleThumbnails(List articles, int token) async {
    for (int i = 0; i < articles.length; i += 5) {
      if (token != _requestToken || !mounted) return;

      final end = (i + 5 < articles.length) ? i + 5 : articles.length;
      final batch = articles.sublist(i, end);

      await Future.wait(batch.map((item) async {
        final article = item as Map;
        if (article['imageUrl'] != null) return;

        final String link = (article['link'] ?? '').toString();
        if (link.isEmpty) return;

        try {
          final res = await http.get(
            Uri.parse(link),
            headers: {
              'User-Agent':
              'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/126.0.0.0 Mobile Safari/537.36',
            },
          ).timeout(const Duration(seconds: 5));

          if (res.statusCode == 200) {
            final htmlStr = utf8.decode(res.bodyBytes, allowMalformed: true);
            final doc = html_parser.parse(htmlStr);

            final ogImg = doc
                .querySelector('meta[property="og:image"]')
                ?.attributes['content'] ??
                doc
                    .querySelector('meta[name="twitter:image"]')
                    ?.attributes['content'];

            final validUrl = NewsHelper.normalizeImageUrl(ogImg, link);
            if (validUrl != null && token == _requestToken && mounted) {
              setState(() {
                article['imageUrl'] = validUrl;
              });
            }
          }
        } catch (_) {}
      }));
    }
  }

  void _openDetail(Map news) {
    Navigator.of(context)
        .push(
      CupertinoPageRoute(
        builder: (context) => NewsDetailPage(
          news: news,
          isBookmarked: widget.isBookmarked(news),
          onToggleBookmark: () {
            widget.onToggleBookmark(news);
            setState(() {});
          },
          onBookmarksChanged: widget.onBookmarksChanged,
          onReactionChanged: widget.onReactionChanged,
          onCommentsActivityChanged: widget.onCommentsActivityChanged,
          isArticleBookmarked: widget.isBookmarked,
          onToggleAnyBookmark: widget.onToggleBookmark,
          currentUser: widget.currentUser,
          nickname: widget.nickname,
          onGoToLoginScreen: widget.onGoToLoginScreen,
          apiKey: widget.apiKey,
          onApiKeyChanged: widget.onApiKeyChanged,
        ),
      ),
    )
        .then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final bgColor = CupertinoColors.systemBackground.resolveFrom(context);
    final groupedBgColor =
    CupertinoColors.systemGroupedBackground.resolveFrom(context);
    final labelColor = CupertinoColors.label.resolveFrom(context);
    final secondaryLabelColor =
    CupertinoColors.secondaryLabel.resolveFrom(context);
    final borderColor = CupertinoColors.systemGrey4.resolveFrom(context);

    final List trendingAll = _fetchedArticles.take(5).toList();
    final List trendingVisible =
    _isTrendingExpanded ? trendingAll : trendingAll.take(3).toList();
    final List latestList = _fetchedArticles.skip(5).take(12).toList();
    final List recommendedList = _fetchedArticles.skip(17).take(11).toList();

    return CupertinoPageScaffold(
      backgroundColor: bgColor,
      navigationBar: CupertinoNavigationBar(
        backgroundColor: bgColor,
        border: null,
        leading: Align(
          alignment: Alignment.centerLeft,
          widthFactor: 1.0,
          child: Text(
            '스니펫',
            style: TextStyle(
              fontSize: 23,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.6,
              color: labelColor,
            ),
          ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              onPressed: () {
                Navigator.of(context).push(
                  CupertinoPageRoute(
                    builder: (context) => SearchPage(
                      initialNews: _fetchedArticles,
                      isBookmarked: widget.isBookmarked,
                      onToggleBookmark: widget.onToggleBookmark,
                      onBookmarksChanged: widget.onBookmarksChanged,
                      onReactionChanged: widget.onReactionChanged,
                      onCommentsActivityChanged:
                      widget.onCommentsActivityChanged,
                      currentUser: widget.currentUser,
                      nickname: widget.nickname,
                      onGoToLoginScreen: widget.onGoToLoginScreen,
                      apiKey: widget.apiKey,
                      onApiKeyChanged: widget.onApiKeyChanged,
                    ),
                  ),
                );
              },
              child: Icon(
                CupertinoIcons.search,
                size: 22,
                color: labelColor,
              ),
            ),
            CupertinoButton(
              padding: const EdgeInsets.only(left: 6, right: 2),
              onPressed: () {
                Navigator.of(context).push(
                  CupertinoPageRoute(
                    builder: (context) => const NotificationPage(),
                  ),
                );
              },
              child: ValueListenableBuilder<bool>(
                valueListenable: NotificationStore.hasUnread,
                builder: (context, hasUnread, _) {
                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Icon(
                        CupertinoIcons.bell,
                        size: 22,
                        color: labelColor,
                      ),
                      if (hasUnread)
                        Positioned(
                          right: 0,
                          top: 0,
                          child: Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(
                              color: CupertinoColors.systemRed,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
      child: SafeArea(
        child: Column(
          children: [
            Container(
              height: 46,
              decoration: BoxDecoration(
                color: bgColor,
                border: Border(
                  bottom: BorderSide(
                    color: CupertinoColors.systemGrey5.resolveFrom(context),
                    width: 0.8,
                  ),
                ),
              ),
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: _topics.length,
                separatorBuilder: (context, index) => const SizedBox(width: 18),
                itemBuilder: (context, index) {
                  final topic = _topics[index];
                  final isSelected = _selectedTopic == topic;

                  return GestureDetector(
                    onTap: () {
                      if (_selectedTopic != topic) {
                        setState(() {
                          _selectedTopic = topic;
                        });
                        _fetchMultiSourceRssNews(topic);
                      }
                    },
                    child: Container(
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: isSelected
                                ? labelColor
                                : CupertinoColors.transparent,
                            width: 2.5,
                          ),
                        ),
                      ),
                      child: Text(
                        topic,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight:
                          isSelected ? FontWeight.w800 : FontWeight.w500,
                          color: isSelected ? labelColor : secondaryLabelColor,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            Expanded(
              child: _isLoading
                  ? Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const CupertinoActivityIndicator(radius: 14),
                    const SizedBox(height: 12),
                    Text(
                      '9개 주요 언론사 뉴스를 모아오는 중...',
                      style: TextStyle(
                        fontSize: 14,
                        color: secondaryLabelColor,
                      ),
                    ),
                  ],
                ),
              )
                  : _errorMessage != null
                  ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        CupertinoIcons.wifi_exclamationmark,
                        size: 42,
                        color: CupertinoColors.systemGrey,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _errorMessage!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 14,
                          color: secondaryLabelColor,
                        ),
                      ),
                      const SizedBox(height: 16),
                      CupertinoButton.filled(
                        onPressed: () =>
                            _fetchMultiSourceRssNews(_selectedTopic),
                        child: const Text('다시 시도'),
                      ),
                    ],
                  ),
                ),
              )
                  : SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding:
                      const EdgeInsets.fromLTRB(16, 20, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Text(
                                '인기 급상승',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: CupertinoColors.systemOrange,
                                ),
                              ),
                              SizedBox(width: 4),
                              Icon(
                                CupertinoIcons.flame_fill,
                                size: 14,
                                color: CupertinoColors.systemOrange,
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisAlignment:
                            MainAxisAlignment.spaceBetween,
                            crossAxisAlignment:
                            CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(
                                _selectedTopic == '전체'
                                    ? '지금 많이 보는'
                                    : '$_selectedTopic 인기 뉴스',
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.4,
                                  color: labelColor,
                                ),
                              ),
                              Text(
                                _lastUpdatedText,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: secondaryLabelColor,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          ...trendingVisible.map((item) {
                            return _buildTrendingItem(
                              news: item as Map,
                              labelColor: labelColor,
                              secondaryLabelColor:
                              secondaryLabelColor,
                            );
                          }),
                          if (trendingAll.length > 3) ...[
                            const SizedBox(height: 6),
                            GestureDetector(
                              onTap: () {
                                setState(() {
                                  _isTrendingExpanded =
                                  !_isTrendingExpanded;
                                });
                              },
                              child: Container(
                                height: 44,
                                decoration: BoxDecoration(
                                  color: bgColor,
                                  borderRadius:
                                  BorderRadius.circular(10),
                                  border: Border.all(
                                      color: borderColor, width: 0.9),
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                  MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      _isTrendingExpanded
                                          ? '접기'
                                          : '펼쳐서 더 보기',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                        color: labelColor,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Icon(
                                      _isTrendingExpanded
                                          ? CupertinoIcons.chevron_up
                                          : CupertinoIcons
                                          .chevron_down,
                                      size: 15,
                                      color: secondaryLabelColor,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    Container(height: 8, color: groupedBgColor),
                    if (latestList.isNotEmpty) ...[
                      Padding(
                        padding:
                        const EdgeInsets.fromLTRB(16, 20, 16, 16),
                        child: Column(
                          crossAxisAlignment:
                          CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 4,
                                  height: 18,
                                  decoration: BoxDecoration(
                                    color: CupertinoColors.systemBlue,
                                    borderRadius:
                                    BorderRadius.circular(2),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  _selectedTopic == '전체'
                                      ? '최신 뉴스'
                                      : '$_selectedTopic 최신 뉴스',
                                  style: TextStyle(
                                    fontSize: 19,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.3,
                                    color: labelColor,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            ...latestList.map((item) {
                              return _buildStandardNewsCard(
                                context: context,
                                news: item as Map,
                                labelColor: labelColor,
                                secondaryLabelColor:
                                secondaryLabelColor,
                              );
                            }),
                          ],
                        ),
                      ),
                      Container(height: 8, color: groupedBgColor),
                    ],
                    if (recommendedList.isNotEmpty)
                      Padding(
                        padding:
                        const EdgeInsets.fromLTRB(16, 20, 16, 28),
                        child: Column(
                          crossAxisAlignment:
                          CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  width: 4,
                                  height: 18,
                                  decoration: BoxDecoration(
                                    color:
                                    CupertinoColors.systemIndigo,
                                    borderRadius:
                                    BorderRadius.circular(2),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  _selectedTopic == '전체'
                                      ? '추천 뉴스'
                                      : '$_selectedTopic 추천 뉴스',
                                  style: TextStyle(
                                    fontSize: 19,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.3,
                                    color: labelColor,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            ...recommendedList.map((item) {
                              return _buildRecommendedCard(
                                news: item as Map,
                                groupedBgColor: groupedBgColor,
                                labelColor: labelColor,
                                secondaryLabelColor:
                                secondaryLabelColor,
                              );
                            }),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTrendingItem({
    required Map news,
    required Color labelColor,
    required Color secondaryLabelColor,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _openDetail(news),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 24,
              child: Text(
                news['rank'] ?? '',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w900,
                  fontStyle: FontStyle.italic,
                  color: labelColor,
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    news['title'] ?? '',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      height: 1.35,
                      color: labelColor,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${news['category']} · ${news['timeAgo']}',
                    style: TextStyle(
                      fontSize: 12,
                      color: secondaryLabelColor,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            NewsThumbnailBox(news: news, size: 68),
          ],
        ),
      ),
    );
  }

  Widget _buildStandardNewsCard({
    required BuildContext context,
    required Map news,
    required Color labelColor,
    required Color secondaryLabelColor,
  }) {
    final bookmarked = widget.isBookmarked(news);
    final String lead = news['rssLead'] ?? '';

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => _openDetail(news),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: CupertinoColors.systemGrey5.resolveFrom(context),
              width: 0.7,
            ),
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    news['title'] ?? '',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      height: 1.35,
                      color: labelColor,
                    ),
                  ),
                  if (lead.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text(
                      lead,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.4,
                        color: secondaryLabelColor,
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Text(
                        '${news['category']} · ${news['timeAgo']}',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: secondaryLabelColor,
                        ),
                      ),
                      const Spacer(),
                      GestureDetector(
                        onTap: () => widget.onToggleBookmark(news),
                        child: Icon(
                          bookmarked
                              ? CupertinoIcons.bookmark_fill
                              : CupertinoIcons.bookmark,
                          size: 18,
                          color: bookmarked
                              ? CupertinoColors.systemBlue
                              : secondaryLabelColor,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            NewsThumbnailBox(news: news, size: 76),
          ],
        ),
      ),
    );
  }

  Widget _buildRecommendedCard({
    required Map news,
    required Color groupedBgColor,
    required Color labelColor,
    required Color secondaryLabelColor,
  }) {
    final bookmarked = widget.isBookmarked(news);
    final String lead = news['rssLead'] ?? '';
    final String? imageUrl = news['imageUrl'];

    return GestureDetector(
      onTap: () => _openDetail(news),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: groupedBgColor,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (imageUrl != null && imageUrl.isNotEmpty)
              SizedBox(
                width: double.infinity,
                height: 165,
                child: Image.network(
                  imageUrl,
                  fit: BoxFit.cover,
                  headers: const {'User-Agent': 'Mozilla/5.0'},
                  errorBuilder: (context, error, stackTrace) =>
                  const SizedBox.shrink(),
                ),
              ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: CupertinoColors.systemBlue.withOpacity(0.14),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '${news['category']} · ${news['timeAgo']}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: CupertinoColors.systemBlue,
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: () => widget.onToggleBookmark(news),
                        child: Icon(
                          bookmarked
                              ? CupertinoIcons.bookmark_fill
                              : CupertinoIcons.bookmark,
                          size: 20,
                          color: bookmarked
                              ? CupertinoColors.systemBlue
                              : secondaryLabelColor,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    news['title'] ?? '',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      height: 1.35,
                      color: labelColor,
                    ),
                  ),
                  if (lead.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      lead,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.45,
                        color: secondaryLabelColor,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// [공통 위젯] 실제 취재 사진 썸네일
class NewsThumbnailBox extends StatelessWidget {
  final Map news;
  final double size;

  const NewsThumbnailBox({
    super.key,
    required this.news,
    this.size = 68,
  });

  @override
  Widget build(BuildContext context) {
    final String? imageUrl = news['imageUrl'];
    final Color thumbColor = news['color'] ?? CupertinoColors.systemBlue;
    final IconData thumbIcon = news['icon'] ?? CupertinoIcons.news_solid;

    Widget fallbackBox = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: thumbColor.withOpacity(0.14),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(
        thumbIcon,
        color: thumbColor,
        size: size * 0.4,
      ),
    );

    if (imageUrl == null || imageUrl.isEmpty) {
      return fallbackBox;
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: size,
        height: size,
        child: Image.network(
          imageUrl,
          fit: BoxFit.cover,
          headers: const {'User-Agent': 'Mozilla/5.0'},
          loadingBuilder: (context, child, loadingProgress) {
            if (loadingProgress == null) return child;
            return Container(
              width: size,
              height: size,
              color: CupertinoColors.systemGrey6.resolveFrom(context),
              child: const Center(
                child: CupertinoActivityIndicator(radius: 8),
              ),
            );
          },
          errorBuilder: (context, error, stackTrace) => fallbackBox,
        ),
      ),
    );
  }
}

// [검색 화면] 실시간 웹 뉴스 검색
class SearchPage extends StatefulWidget {
  final List initialNews;
  final bool Function(Map) isBookmarked;
  final Function(Map) onToggleBookmark;
  final VoidCallback onBookmarksChanged;
  final Function(Map, String?) onReactionChanged;
  final Function(Map, List) onCommentsActivityChanged;
  final GoogleSignInAccount? currentUser;
  final String nickname;
  final VoidCallback onGoToLoginScreen;
  final String apiKey;
  final Function(String) onApiKeyChanged;

  const SearchPage({
    super.key,
    required this.initialNews,
    required this.isBookmarked,
    required this.onToggleBookmark,
    required this.onBookmarksChanged,
    required this.onReactionChanged,
    required this.onCommentsActivityChanged,
    required this.currentUser,
    required this.nickname,
    required this.onGoToLoginScreen,
    required this.apiKey,
    required this.onApiKeyChanged,
  });

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  final TextEditingController _searchController = TextEditingController();
  Timer? _debounceTimer;

  String _query = '';
  bool _isSearching = false;
  String? _searchError;
  List _searchResults = [];
  int _searchToken = 0;

  final List<String> _suggestedKeywords = [
    'AI',
    '삼성전자',
    '반도체',
    '환율',
    '손흥민',
    '우주',
    '게임',
    '부동산',
  ];

  @override
  void dispose() {
    _debounceTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    setState(() {
      _query = value;
    });

    _debounceTimer?.cancel();

    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      _searchToken++;
      setState(() {
        _isSearching = false;
        _searchResults = [];
        _searchError = null;
      });
      return;
    }

    _debounceTimer = Timer(const Duration(milliseconds: 400), () {
      _performLiveNewsSearch(trimmed);
    });
  }

  void _selectKeywordChip(String keyword) {
    _searchController.text = keyword;
    _searchController.selection = TextSelection.fromPosition(
      TextPosition(offset: keyword.length),
    );
    setState(() {
      _query = keyword;
    });
    _debounceTimer?.cancel();
    _performLiveNewsSearch(keyword);
  }

  Future<void> _performLiveNewsSearch(String keyword) async {
    final int currentToken = ++_searchToken;

    setState(() {
      _isSearching = true;
      _searchError = null;
    });

    try {
      final encoded = Uri.encodeComponent(keyword);
      final bingUrl = Uri.parse(
        'https://www.bing.com/news/search?q=$encoded&format=rss&mkt=ko-KR',
      );
      final googleUrl = Uri.parse(
        'https://news.google.com/rss/search?q=$encoded&hl=ko&gl=KR&ceid=KR:ko',
      );

      final responses = await Future.wait([
        http
            .get(bingUrl, headers: {'User-Agent': 'Mozilla/5.0'})
            .catchError((_) => http.Response('', 500)),
        http
            .get(googleUrl, headers: {'User-Agent': 'Mozilla/5.0'})
            .catchError((_) => http.Response('', 500)),
      ]);

      if (currentToken != _searchToken || !mounted) return;

      final List combined = [];
      final Set<String> seenTitles = {};

      final List<Color> palette = [
        CupertinoColors.systemBlue,
        CupertinoColors.systemIndigo,
        CupertinoColors.systemPurple,
        CupertinoColors.systemTeal,
        CupertinoColors.systemOrange,
        CupertinoColors.systemGreen,
      ];

      final List<IconData> icons = [
        CupertinoIcons.news_solid,
        CupertinoIcons.doc_text_fill,
        CupertinoIcons.chart_bar_fill,
        CupertinoIcons.globe,
        CupertinoIcons.device_phone_portrait,
        CupertinoIcons.bolt_fill,
      ];

      if (responses[0].statusCode == 200) {
        try {
          final xmlStr =
          utf8.decode(responses[0].bodyBytes, allowMalformed: true);
          final doc = XmlDocument.parse(xmlStr);
          final items = doc.findAllElements('item').toList();

          for (final item in items) {
            final rawTitle =
                item.findElements('title').firstOrNull?.innerText.trim() ?? '';
            final cleanTitle = NewsHelper.cleanHtmlText(rawTitle);
            if (cleanTitle.isEmpty || seenTitles.contains(cleanTitle)) continue;

            final rawLink =
                item.findElements('link').firstOrNull?.innerText.trim() ?? '';
            final directLink = NewsHelper.extractDirectPublisherUrl(rawLink);
            final pubDate =
                item.findElements('pubDate').firstOrNull?.innerText ?? '';
            final rawDesc =
                item.findElements('description').firstOrNull?.innerText ?? '';

            String source = '주요 언론';
            String? imageUrl;
            for (final el in item.findAllElements('*')) {
              if (el.name.local == 'Source' && el.innerText.trim().isNotEmpty) {
                source = el.innerText.trim();
              } else if ((el.name.local == 'Image' ||
                  el.name.local == 'thumbnail') &&
                  el.innerText.trim().isNotEmpty) {
                imageUrl = NewsHelper.normalizeImageUrl(
                    el.innerText.trim(), directLink);
              }
            }

            final idx = combined.length;
            seenTitles.add(cleanTitle);
            combined.add({
              'category': source,
              'author': '',
              'topic': keyword,
              'title': cleanTitle,
              'link': directLink,
              'timeAgo': NewsHelper.formatRelativeTime(pubDate),
              'date': NewsHelper.formatDateString(pubDate),
              'rssLead': NewsHelper.cleanHtmlText(rawDesc),
              'imageUrl': imageUrl,
              'articleImages': null,
              'fullBody': null,
              'aiSummary': null,
              'perspectiveComparison': null,
              'relatedOutlets': null,
              'comments': [],
              'color': palette[idx % palette.length],
              'icon': icons[idx % icons.length],
            });
          }
        } catch (_) {}
      }

      if (responses[1].statusCode == 200) {
        try {
          final xmlStr =
          utf8.decode(responses[1].bodyBytes, allowMalformed: true);
          final doc = XmlDocument.parse(xmlStr);
          final items = doc.findAllElements('item').toList();

          for (int i = 0; i < items.length && combined.length < 45; i++) {
            final item = items[i];
            final rawTitle =
                item.findElements('title').firstOrNull?.innerText.trim() ?? '';
            final sourceName =
                item.findElements('source').firstOrNull?.innerText.trim() ??
                    '주요 언론';

            String cleanTitle = NewsHelper.cleanHtmlText(rawTitle);
            if (sourceName.isNotEmpty &&
                cleanTitle.endsWith(' - $sourceName')) {
              cleanTitle = cleanTitle.substring(
                  0, cleanTitle.length - (' - $sourceName'.length));
            } else if (cleanTitle.contains(' - ')) {
              cleanTitle =
                  cleanTitle.substring(0, cleanTitle.lastIndexOf(' - '));
            }

            if (cleanTitle.isEmpty || seenTitles.contains(cleanTitle)) continue;

            final link =
                item.findElements('link').firstOrNull?.innerText.trim() ?? '';
            final pubDate =
                item.findElements('pubDate').firstOrNull?.innerText ?? '';
            final rawDesc =
                item.findElements('description').firstOrNull?.innerText ?? '';

            final idx = combined.length;
            seenTitles.add(cleanTitle);
            combined.add({
              'category': sourceName,
              'author': '',
              'topic': keyword,
              'title': cleanTitle,
              'link': link,
              'timeAgo': NewsHelper.formatRelativeTime(pubDate),
              'date': NewsHelper.formatDateString(pubDate),
              'rssLead': NewsHelper.cleanHtmlText(rawDesc),
              'imageUrl': null,
              'articleImages': null,
              'fullBody': null,
              'aiSummary': null,
              'perspectiveComparison': null,
              'relatedOutlets': null,
              'comments': [],
              'color': palette[idx % palette.length],
              'icon': icons[idx % icons.length],
            });
          }
        } catch (_) {}
      }

      setState(() {
        _searchResults = combined;
        _isSearching = false;
      });

      _hydrateSearchThumbnails(combined.take(15).toList(), currentToken);
    } catch (e) {
      if (currentToken != _searchToken || !mounted) return;
      setState(() {
        _searchError = '검색 중 오류가 발생했습니다. 네트워크 상태를 확인해 주세요.';
        _isSearching = false;
      });
    }
  }

  Future<void> _hydrateSearchThumbnails(List articles, int token) async {
    for (int i = 0; i < articles.length; i += 4) {
      if (token != _searchToken || !mounted) return;

      final end = (i + 4 < articles.length) ? i + 4 : articles.length;
      final batch = articles.sublist(i, end);

      await Future.wait(batch.map((item) async {
        final article = item as Map;
        if (article['imageUrl'] != null) return;

        final String link = (article['link'] ?? '').toString();
        if (link.isEmpty || link.contains('news.google.com')) return;

        try {
          final res = await http
              .get(Uri.parse(link), headers: {'User-Agent': 'Mozilla/5.0'})
              .timeout(const Duration(seconds: 4));

          if (res.statusCode == 200) {
            final htmlStr = utf8.decode(res.bodyBytes, allowMalformed: true);
            final doc = html_parser.parse(htmlStr);
            final ogImg = doc
                .querySelector('meta[property="og:image"]')
                ?.attributes['content'] ??
                doc
                    .querySelector('meta[name="twitter:image"]')
                    ?.attributes['content'];

            final validUrl = NewsHelper.normalizeImageUrl(ogImg, link);
            if (validUrl != null && token == _searchToken && mounted) {
              setState(() {
                article['imageUrl'] = validUrl;
              });
            }
          }
        } catch (_) {}
      }));
    }
  }

  void _openDetail(Map news) {
    Navigator.of(context)
        .push(
      CupertinoPageRoute(
        builder: (context) => NewsDetailPage(
          news: news,
          isBookmarked: widget.isBookmarked(news),
          onToggleBookmark: () {
            widget.onToggleBookmark(news);
            setState(() {});
          },
          onBookmarksChanged: widget.onBookmarksChanged,
          onReactionChanged: widget.onReactionChanged,
          onCommentsActivityChanged: widget.onCommentsActivityChanged,
          isArticleBookmarked: widget.isBookmarked,
          onToggleAnyBookmark: widget.onToggleBookmark,
          currentUser: widget.currentUser,
          nickname: widget.nickname,
          onGoToLoginScreen: widget.onGoToLoginScreen,
          apiKey: widget.apiKey,
          onApiKeyChanged: widget.onApiKeyChanged,
        ),
      ),
    )
        .then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final bgColor = CupertinoColors.systemBackground.resolveFrom(context);
    final cardBackgroundColor =
    CupertinoColors.systemBackground.resolveFrom(context);
    final labelColor = CupertinoColors.label.resolveFrom(context);
    final secondaryLabelColor =
    CupertinoColors.secondaryLabel.resolveFrom(context);

    final bool isEmptyQuery = _query.trim().isEmpty;

    return CupertinoPageScaffold(
      navigationBar: const CupertinoNavigationBar(
        middle: Text('뉴스 통합 검색'),
        previousPageTitle: '스니펫',
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: CupertinoSearchTextField(
                controller: _searchController,
                placeholder: '관심 키워드, 기업, 인물 검색 (예: 삼성전자, AI)',
                autofocus: true,
                onChanged: _onQueryChanged,
                onSubmitted: (val) {
                  _debounceTimer?.cancel();
                  if (val.trim().isNotEmpty) {
                    _performLiveNewsSearch(val.trim());
                  }
                },
              ),
            ),
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: _suggestedKeywords.length,
                separatorBuilder: (_, __) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final kw = _suggestedKeywords[index];
                  final isSelected = _query.trim() == kw;
                  return GestureDetector(
                    onTap: () => _selectKeywordChip(kw),
                    child: Container(
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? CupertinoColors.systemBlue
                            : cardBackgroundColor,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: isSelected
                              ? CupertinoColors.systemBlue
                              : CupertinoColors.systemGrey4.resolveFrom(context),
                          width: 0.8,
                        ),
                      ),
                      child: Text(
                        '#$kw',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color:
                          isSelected ? CupertinoColors.white : labelColor,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: isEmptyQuery
                  ? ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                children: [
                  Text(
                    '오늘의 주요 뉴스 바로 보기',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: secondaryLabelColor,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ...widget.initialNews.take(10).map((item) {
                    return _buildSearchResultCard(
                      news: item as Map,
                      cardBackgroundColor: cardBackgroundColor,
                      labelColor: labelColor,
                      secondaryLabelColor: secondaryLabelColor,
                    );
                  }),
                ],
              )
                  : _isSearching
                  ? Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const CupertinoActivityIndicator(radius: 14),
                    const SizedBox(height: 12),
                    Text(
                      '"${_query.trim()}" 관련 뉴스를 검색하는 중...',
                      style: TextStyle(
                        fontSize: 14,
                        color: secondaryLabelColor,
                      ),
                    ),
                  ],
                ),
              )
                  : _searchError != null
                  ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    _searchError!,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: secondaryLabelColor),
                  ),
                ),
              )
                  : _searchResults.isEmpty
                  ? Center(
                child: Text(
                  '"${_query.trim()}"에 대한 검색 결과가 없습니다.',
                  style: TextStyle(
                    color: secondaryLabelColor,
                    fontSize: 15,
                  ),
                ),
              )
                  : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 8),
                    color: bgColor,
                    child: Text(
                      '"${_query.trim()}" 검색 결과 총 ${_searchResults.length}건',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: secondaryLabelColor,
                      ),
                    ),
                  ),
                  Expanded(
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(
                          16, 8, 16, 20),
                      itemCount: _searchResults.length,
                      itemBuilder: (context, index) {
                        final news =
                        _searchResults[index] as Map;
                        return _buildSearchResultCard(
                          news: news,
                          cardBackgroundColor:
                          cardBackgroundColor,
                          labelColor: labelColor,
                          secondaryLabelColor:
                          secondaryLabelColor,
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSearchResultCard({
    required Map news,
    required Color cardBackgroundColor,
    required Color labelColor,
    required Color secondaryLabelColor,
  }) {
    final String lead = (news['rssLead'] ?? '').toString();
    final bool bookmarked = widget.isBookmarked(news);

    return GestureDetector(
      onTap: () => _openDetail(news),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cardBackgroundColor,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          '${news['category']} · ${news['timeAgo']}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: CupertinoColors.systemBlue,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    news['title'] ?? '',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.bold,
                      height: 1.35,
                      color: labelColor,
                    ),
                  ),
                  if (lead.isNotEmpty) ...[
                    const SizedBox(height: 5),
                    Text(
                      lead,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.35,
                        color: secondaryLabelColor,
                      ),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerRight,
                    child: GestureDetector(
                      onTap: () {
                        widget.onToggleBookmark(news);
                        setState(() {});
                      },
                      child: Icon(
                        bookmarked
                            ? CupertinoIcons.bookmark_fill
                            : CupertinoIcons.bookmark,
                        size: 17,
                        color: bookmarked
                            ? CupertinoColors.systemBlue
                            : secondaryLabelColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            NewsThumbnailBox(news: news, size: 68),
          ],
        ),
      ),
    );
  }
}

// [알림 센터 화면]
class NotificationPage extends StatelessWidget {
  const NotificationPage({super.key});

  @override
  Widget build(BuildContext context) {
    final cardBackgroundColor =
    CupertinoColors.systemBackground.resolveFrom(context);
    final labelColor = CupertinoColors.label.resolveFrom(context);
    final secondaryLabelColor =
    CupertinoColors.secondaryLabel.resolveFrom(context);

    return CupertinoPageScaffold(
      navigationBar: CupertinoNavigationBar(
        middle: const Text('알림'),
        previousPageTitle: '스니펫',
        trailing: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: NotificationStore.markAllAsRead,
          child: const Text(
            '모두 읽음',
            style: TextStyle(fontSize: 14),
          ),
        ),
      ),
      child: SafeArea(
        child: ValueListenableBuilder<List>(
          valueListenable: NotificationStore.items,
          builder: (context, notifications, _) {
            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: notifications.length,
              separatorBuilder: (context, index) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final item = notifications[index] as Map;
                final isUnread = item['isUnread'] == true;

                return GestureDetector(
                  onTap: () => NotificationStore.markSingleAsRead(index),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: isUnread
                          ? CupertinoColors.systemBlue.withOpacity(0.08)
                          : cardBackgroundColor,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          CupertinoIcons.news_solid,
                          color: isUnread
                              ? CupertinoColors.systemBlue
                              : CupertinoColors.systemGrey,
                          size: 20,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      item['title'] ?? '',
                                      style: TextStyle(
                                        fontSize: 15,
                                        fontWeight: isUnread
                                            ? FontWeight.bold
                                            : FontWeight.w600,
                                        color: labelColor,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    item['time'] ?? '',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: secondaryLabelColor,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                item['body'] ?? '',
                                style: TextStyle(
                                  fontSize: 14,
                                  height: 1.4,
                                  color: secondaryLabelColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

// 3. 뉴스 상세 페이지 (기사 원문 + AI 요약 + 언론사별 관점 대조기 + 좋아요/싫어요 + 댓글)
class NewsDetailPage extends StatefulWidget {
  final Map news;
  final bool isBookmarked;
  final VoidCallback onToggleBookmark;
  final VoidCallback onBookmarksChanged;
  final Function(Map, String?) onReactionChanged;
  final Function(Map, List) onCommentsActivityChanged;
  final bool Function(Map) isArticleBookmarked;
  final Function(Map) onToggleAnyBookmark;
  final GoogleSignInAccount? currentUser;
  final String nickname;
  final VoidCallback onGoToLoginScreen;
  final String apiKey;
  final Function(String) onApiKeyChanged;

  const NewsDetailPage({
    super.key,
    required this.news,
    required this.isBookmarked,
    required this.onToggleBookmark,
    required this.onBookmarksChanged,
    required this.onReactionChanged,
    required this.onCommentsActivityChanged,
    required this.isArticleBookmarked,
    required this.onToggleAnyBookmark,
    required this.currentUser,
    required this.nickname,
    required this.onGoToLoginScreen,
    required this.apiKey,
    required this.onApiKeyChanged,
  });

  @override
  State<NewsDetailPage> createState() => _NewsDetailPageState();
}

class _NewsDetailPageState extends State<NewsDetailPage> {
  late bool _currentBookmarkState;
  late String _currentApiKey;
  bool _isLoadingArticle = false;
  bool _isSummarizing = false;
  bool _isSummaryExpanded = true;
  String? _summaryError;

  // 언론사별 관점 대조 상태
  bool _isComparingPerspectives = false;
  bool _isPerspectiveExpanded = true;
  String? _perspectiveError;

  // 좋아요 / 싫어요 상태 ('like', 'dislike', 또는 null)
  String? _userReaction;

  bool _copiedLink = false;
  double _fontSize = 16.5;

  List _commentsList = [];
  final TextEditingController _commentController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _currentBookmarkState = widget.isBookmarked;
    _currentApiKey = widget.apiKey;

    if (widget.news['comments'] is List) {
      _commentsList = List.from(widget.news['comments'] as List);
    }
    _loadSavedCommentsAndReaction();

    if (widget.news['fullBody'] == null ||
        widget.news['articleImages'] == null) {
      _fetchOriginalArticleWithPhotos();
    }
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _loadSavedCommentsAndReaction() async {
    final savedComments =
    await LocalStorageService.loadCommentsForArticle(widget.news);
    final savedReaction =
    await LocalStorageService.loadReactionForArticle(widget.news);
    if (mounted) {
      setState(() {
        _commentsList = savedComments;
        widget.news['comments'] = savedComments;
        _userReaction = savedReaction;
      });
    }
  }

  void _toggleReaction(String targetReaction) {
    HapticFeedback.lightImpact();
    final String? nextReaction =
    (_userReaction == targetReaction) ? null : targetReaction;

    setState(() {
      _userReaction = nextReaction;
    });

    LocalStorageService.saveReactionForArticle(widget.news, nextReaction);
    widget.onReactionChanged(widget.news, nextReaction);
  }

  void _addComment() {
    final user = widget.currentUser;
    if (user == null) return;

    final content = _commentController.text.trim();
    if (content.isEmpty) return;

    final now = DateTime.now();
    final hh = now.hour.toString().padLeft(2, '0');
    final mm = now.minute.toString().padLeft(2, '0');
    final displayNickname = NewsHelper.resolveDisplayNickname(
      customNickname: widget.nickname,
      email: user.email,
    );

    setState(() {
      _commentsList.insert(0, {
        'id': '${now.microsecondsSinceEpoch}',
        'email': user.email,
        'nickname': displayNickname,
        'content': content,
        'time': '${now.month}월 ${now.day}일 $hh:$mm',
      });
      widget.news['comments'] = _commentsList;
      _commentController.clear();
    });
    LocalStorageService.saveCommentsForArticle(widget.news, _commentsList);
    widget.onCommentsActivityChanged(widget.news, _commentsList);
    FocusScope.of(context).unfocus();
  }

  void _deleteComment(String commentId) {
    setState(() {
      _commentsList.removeWhere((item) => (item as Map)['id'] == commentId);
      widget.news['comments'] = _commentsList;
    });
    LocalStorageService.saveCommentsForArticle(widget.news, _commentsList);
    widget.onCommentsActivityChanged(widget.news, _commentsList);
  }

  Future<String> _resolvePublisherLink(String currentLink, String title) async {
    if (!currentLink.contains('news.google.com')) {
      return currentLink;
    }

    try {
      final encoded = Uri.encodeComponent(title);
      final bingUrl = Uri.parse(
        'https://www.bing.com/news/search?q=$encoded&format=rss&mkt=ko-KR',
      );
      final res = await http
          .get(bingUrl, headers: {'User-Agent': 'Mozilla/5.0'})
          .timeout(const Duration(seconds: 4));

      if (res.statusCode == 200) {
        final xmlStr = utf8.decode(res.bodyBytes, allowMalformed: true);
        final doc = XmlDocument.parse(xmlStr);
        final firstItem = doc.findAllElements('item').firstOrNull;
        final rawBingLink =
            firstItem?.findElements('link').firstOrNull?.innerText.trim() ?? '';
        final direct = NewsHelper.extractDirectPublisherUrl(rawBingLink);
        if (direct.isNotEmpty && !direct.contains('bing.com')) {
          widget.news['link'] = direct;
          return direct;
        }
      }
    } catch (_) {}

    return currentLink;
  }

  Future<void> _fetchOriginalArticleWithPhotos() async {
    String link = (widget.news['link'] ?? '').toString();
    final String title = (widget.news['title'] ?? '').toString();
    final String fallbackLead = (widget.news['rssLead'] ?? '').toString();

    if (link.isEmpty) {
      setState(() {
        widget.news['fullBody'] = fallbackLead.isNotEmpty
            ? fallbackLead
            : '기사 원문 링크를 찾을 수 없습니다.';
        widget.news['articleImages'] = [];
      });
      return;
    }

    setState(() {
      _isLoadingArticle = true;
    });

    link = await _resolvePublisherLink(link, title);

    try {
      final response = await http.get(
        Uri.parse(link),
        headers: {
          'User-Agent':
          'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/126.0.0.0 Mobile Safari/537.36',
        },
      ).timeout(const Duration(seconds: 7));

      if (response.statusCode == 200) {
        final htmlStr = utf8.decode(response.bodyBytes, allowMalformed: true);
        final doc = html_parser.parse(htmlStr);

        final ogImgRaw = doc
            .querySelector('meta[property="og:image"]')
            ?.attributes['content'] ??
            doc
                .querySelector('meta[name="twitter:image"]')
                ?.attributes['content'];
        final String? ogImgUrl = NewsHelper.normalizeImageUrl(ogImgRaw, link);

        doc
            .querySelectorAll(
            'script, style, iframe, footer, nav, aside, .ad, .advertisement, .share, .sns')
            .forEach((el) => el.remove());

        final List<String> selectors = [
          'article.story-news',
          '.story-news',
          '.news_cnt_detail_wrap',
          '#articletxt',
          '.arti-txt',
          '.article_txt',
          '#article_txt',
          '.text_area',
          '.article_cont_area',
          '.art_body',
          '#articleBody',
          '#dic_area',
          '#articleBodyContents',
          '#article-view-content-div',
          '.article_body',
          '.article-body',
          '.news_view',
          '.view_con',
          'article',
        ];

        var articleContainer;
        for (final sel in selectors) {
          final found = doc.querySelector(sel);
          if (found != null && found.text.trim().length > 120) {
            articleContainer = found;
            break;
          }
        }

        final targetNode = articleContainer ?? doc.body;
        final List extractedImages = [];
        final Set<String> seenUrls = {};

        if (targetNode != null) {
          final imgElements = targetNode.querySelectorAll('img');
          for (final img in imgElements) {
            final rawSrc = img.attributes['data-src'] ??
                img.attributes['data-original'] ??
                img.attributes['src'];
            final validUrl = NewsHelper.normalizeImageUrl(rawSrc, link);

            if (validUrl != null && !seenUrls.contains(validUrl)) {
              String caption = '';
              var parent = img.parent;
              for (int depth = 0; depth < 3 && parent != null; depth++) {
                final figcap =
                parent.querySelector('figcaption, .caption, .img_desc, em');
                if (figcap != null && figcap.text.trim().isNotEmpty) {
                  caption = figcap.text.replaceAll(RegExp(r'\s+'), ' ').trim();
                  break;
                }
                parent = parent.parent;
              }

              if (caption.isEmpty) {
                final altText = (img.attributes['alt'] ?? '').trim();
                if (altText.length >= 5 && altText != title) {
                  caption = altText;
                }
              }

              seenUrls.add(validUrl);
              extractedImages.add({
                'url': validUrl,
                'caption': caption,
              });
            }
          }
        }

        if (extractedImages.isEmpty && ogImgUrl != null) {
          extractedImages.add({
            'url': ogImgUrl,
            'caption': '',
          });
        }

        if (widget.news['imageUrl'] == null && extractedImages.isNotEmpty) {
          widget.news['imageUrl'] = (extractedImages[0] as Map)['url'];
        }

        final List<String> paragraphs = [];
        if (targetNode != null) {
          final pElements = targetNode.querySelectorAll('p');
          for (final p in pElements) {
            final text = p.text.replaceAll(RegExp(r'\s+'), ' ').trim();
            if (text.length >= 20 &&
                !text.contains('무단 전재') &&
                !text.contains('재배포 금지') &&
                !text.contains('Copyright') &&
                !text.contains('ⓒ')) {
              paragraphs.add(text);
            }
          }
        }

        String extractedBody = paragraphs.join('\n\n');
        if (extractedBody.length < 100 && articleContainer != null) {
          extractedBody = articleContainer.text
              .replaceAll(RegExp(r'\n\s*\n+'), '\n\n')
              .trim();
        }

        if (mounted) {
          setState(() {
            widget.news['articleImages'] = extractedImages;
            widget.news['fullBody'] = extractedBody.length >= 80
                ? extractedBody
                : (fallbackLead.isNotEmpty
                ? fallbackLead
                : '이 언론사 페이지 구조상 자동 본문 추출이 제한되어 있습니다. 아래 원문 링크를 복사해 브라우저에서 확인해 주세요.');
            _isLoadingArticle = false;
          });
          if (_currentBookmarkState) {
            widget.onBookmarksChanged();
          }
        }
      } else {
        if (mounted) {
          setState(() {
            widget.news['articleImages'] = _ogImgUrlFallback();
            widget.news['fullBody'] = fallbackLead.isNotEmpty
                ? fallbackLead
                : '원문 페이지를 불러오지 못했습니다 (상태 코드: ${response.statusCode}).';
            _isLoadingArticle = false;
          });
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          widget.news['articleImages'] = _ogImgUrlFallback();
          widget.news['fullBody'] = fallbackLead.isNotEmpty
              ? fallbackLead
              : '네트워크 오류로 원문을 불러오지 못했습니다.';
          _isLoadingArticle = false;
        });
      }
    }
  }

  List _ogImgUrlFallback() {
    final String? existing = widget.news['imageUrl'];
    if (existing != null && existing.isNotEmpty) {
      return [
        {'url': existing, 'caption': ''}
      ];
    }
    return [];
  }

  void _onAiSummarizeButtonPressed() {
    if (_isLoadingArticle || _isSummarizing) return;

    if (_currentApiKey.trim().isEmpty) {
      _showApiKeyDialog(onKeySaved: _summarizeCurrentArticle);
      return;
    }

    _summarizeCurrentArticle();
  }

  void _onComparePerspectiveButtonPressed() {
    if (_isLoadingArticle || _isComparingPerspectives) return;

    if (_currentApiKey.trim().isEmpty) {
      _showApiKeyDialog(onKeySaved: _compareMediaPerspectives);
      return;
    }

    _compareMediaPerspectives();
  }

  void _showApiKeyDialog({VoidCallback? onKeySaved}) {
    final controller = TextEditingController(text: _currentApiKey);

    showCupertinoDialog(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: const Text('Gemini API 키 입력'),
        content: Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Column(
            children: [
              const Text(
                'Google AI Studio(aistudio.google.com)에서 무료로 발급받은 API 키를 입력하면 AI 요약 및 언론사별 관점 대조 기능을 바로 이용할 수 있습니다.',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              CupertinoTextField(
                controller: controller,
                placeholder: 'AIzaSy...',
                autocorrect: false,
              ),
            ],
          ),
        ),
        actions: [
          CupertinoDialogAction(
            child: const Text('취소'),
            onPressed: () => Navigator.of(ctx).pop(),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            child: const Text('저장 후 실행'),
            onPressed: () {
              final input = controller.text.trim();
              Navigator.of(ctx).pop();
              if (input.isNotEmpty) {
                setState(() {
                  _currentApiKey = input;
                });
                widget.onApiKeyChanged(input);
                if (onKeySaved != null) {
                  onKeySaved();
                }
              }
            },
          ),
        ],
      ),
    );
  }

  Future<void> _summarizeCurrentArticle() async {
    setState(() {
      _isSummarizing = true;
      _summaryError = null;
      _isSummaryExpanded = true;
    });

    final String title = (widget.news['title'] ?? '').toString();
    final String bodyText =
    (widget.news['fullBody'] ?? widget.news['rssLead'] ?? '').toString();
    final String trimmedBody =
    bodyText.length > 4500 ? bodyText.substring(0, 4500) : bodyText;

    final prompt = '''
다음 뉴스 기사의 핵심 내용을 독자가 빠르게 파악할 수 있도록 한국어로 요약해 주세요.

[기사 제목]
$title

[기사 본문]
$trimmedBody

작성 규칙:
1. 기사의 가장 중요한 사실 3가지를 각각 '• '로 시작하는 한 문장씩 3줄로 정리하세요.
2. 마지막에 한 줄 띄우고 '💡 핵심 포인트: '로 시작하는 1문장 인사이트를 덧붙이세요.
3. 별표(**)나 샵(#) 같은 마크다운 특수기호는 사용하지 말고 깔끔한 일반 텍스트로 작성하세요.
''';

    try {
      final url = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=$_currentApiKey',
      );

      final response = await http
          .post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'contents': [
            {
              'parts': [
                {'text': prompt}
              ]
            }
          ],
        }),
      )
          .timeout(const Duration(seconds: 15));

      if (!mounted) return;

      if (response.statusCode == 200) {
        final data = jsonDecode(utf8.decode(response.bodyBytes));
        final String rawSummary =
            data['candidates']?[0]?['content']?['parts']?[0]?['text'] ?? '';
        final String cleanedSummary = rawSummary.replaceAll('**', '').trim();

        setState(() {
          widget.news['aiSummary'] = cleanedSummary.isNotEmpty
              ? cleanedSummary
              : '요약 결과를 생성하지 못했습니다.';
          _isSummarizing = false;
        });
        if (_currentBookmarkState) {
          widget.onBookmarksChanged();
        }
      } else {
        final errData = jsonDecode(utf8.decode(response.bodyBytes));
        final msg =
            errData['error']?['message'] ?? '응답 코드 ${response.statusCode}';
        setState(() {
          _summaryError = '요약 실패: $msg';
          _isSummarizing = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _summaryError = '네트워크 오류로 요약을 완료하지 못했습니다. 다시 시도해 주세요.';
        _isSummarizing = false;
      });
    }
  }

  // 타 언론사의 동일 이슈 기사를 검색해 수집하는 헬퍼
  Future<List> _fetchRelatedOutletArticles(
      String keywordQuery,
      String currentTitle,
      String currentSource,
      ) async {
    final encoded = Uri.encodeComponent(keywordQuery);
    final googleUrl = Uri.parse(
      'https://news.google.com/rss/search?q=$encoded&hl=ko&gl=KR&ceid=KR:ko',
    );
    final bingUrl = Uri.parse(
      'https://www.bing.com/news/search?q=$encoded&format=rss&mkt=ko-KR',
    );

    final responses = await Future.wait([
      http
          .get(googleUrl, headers: {'User-Agent': 'Mozilla/5.0'})
          .catchError((_) => http.Response('', 500)),
      http
          .get(bingUrl, headers: {'User-Agent': 'Mozilla/5.0'})
          .catchError((_) => http.Response('', 500)),
    ]);

    final List candidates = [];
    final Set<String> seenTitles = {currentTitle};

    if (responses[0].statusCode == 200) {
      try {
        final xmlStr = utf8.decode(responses[0].bodyBytes, allowMalformed: true);
        final doc = XmlDocument.parse(xmlStr);
        for (final item in doc.findAllElements('item').take(12)) {
          final rawTitle =
              item.findElements('title').firstOrNull?.innerText.trim() ?? '';
          final sourceName =
              item.findElements('source').firstOrNull?.innerText.trim() ??
                  '주요 언론';
          String cleanTitle = NewsHelper.cleanHtmlText(rawTitle);
          if (sourceName.isNotEmpty && cleanTitle.endsWith(' - $sourceName')) {
            cleanTitle = cleanTitle.substring(
                0, cleanTitle.length - (' - $sourceName'.length));
          } else if (cleanTitle.contains(' - ')) {
            cleanTitle = cleanTitle.substring(0, cleanTitle.lastIndexOf(' - '));
          }
          if (cleanTitle.isEmpty || seenTitles.contains(cleanTitle)) continue;

          final link =
              item.findElements('link').firstOrNull?.innerText.trim() ?? '';
          final pubDate =
              item.findElements('pubDate').firstOrNull?.innerText ?? '';
          final rawDesc =
              item.findElements('description').firstOrNull?.innerText ?? '';

          seenTitles.add(cleanTitle);
          candidates.add({
            'category': sourceName,
            'author': '',
            'topic': '관점 비교',
            'title': cleanTitle,
            'link': link,
            'timeAgo': NewsHelper.formatRelativeTime(pubDate),
            'date': NewsHelper.formatDateString(pubDate),
            'rssLead': NewsHelper.cleanHtmlText(rawDesc),
            'imageUrl': null,
            'articleImages': null,
            'fullBody': null,
            'aiSummary': null,
            'perspectiveComparison': null,
            'relatedOutlets': null,
            'comments': [],
            'color': CupertinoColors.systemIndigo,
            'icon': CupertinoIcons.news_solid,
          });
        }
      } catch (_) {}
    }

    if (responses[1].statusCode == 200) {
      try {
        final xmlStr = utf8.decode(responses[1].bodyBytes, allowMalformed: true);
        final doc = XmlDocument.parse(xmlStr);
        for (final item in doc.findAllElements('item').take(10)) {
          final rawTitle =
              item.findElements('title').firstOrNull?.innerText.trim() ?? '';
          final cleanTitle = NewsHelper.cleanHtmlText(rawTitle);
          if (cleanTitle.isEmpty || seenTitles.contains(cleanTitle)) continue;

          final rawLink =
              item.findElements('link').firstOrNull?.innerText.trim() ?? '';
          final directLink = NewsHelper.extractDirectPublisherUrl(rawLink);
          final pubDate =
              item.findElements('pubDate').firstOrNull?.innerText ?? '';
          final rawDesc =
              item.findElements('description').firstOrNull?.innerText ?? '';

          String source = '주요 언론';
          for (final el in item.findAllElements('*')) {
            if (el.name.local == 'Source' && el.innerText.trim().isNotEmpty) {
              source = el.innerText.trim();
            }
          }

          seenTitles.add(cleanTitle);
          candidates.add({
            'category': source,
            'author': '',
            'topic': '관점 비교',
            'title': cleanTitle,
            'link': directLink,
            'timeAgo': NewsHelper.formatRelativeTime(pubDate),
            'date': NewsHelper.formatDateString(pubDate),
            'rssLead': NewsHelper.cleanHtmlText(rawDesc),
            'imageUrl': null,
            'articleImages': null,
            'fullBody': null,
            'aiSummary': null,
            'perspectiveComparison': null,
            'relatedOutlets': null,
            'comments': [],
            'color': CupertinoColors.systemIndigo,
            'icon': CupertinoIcons.news_solid,
          });
        }
      } catch (_) {}
    }

    // 현재 보고 있는 언론사와 다른 매체들을 우선 선별
    final List distinctOutlets = [];
    final Set<String> usedSources = {currentSource};

    for (final item in candidates) {
      if (distinctOutlets.length >= 6) break;
      final article = item as Map;
      final src = (article['category'] ?? '').toString();
      if (!usedSources.contains(src)) {
        usedSources.add(src);
        distinctOutlets.add(article);
      }
    }

    for (final item in candidates) {
      if (distinctOutlets.length >= 6) break;
      if (!distinctOutlets.contains(item)) {
        distinctOutlets.add(item);
      }
    }

    return distinctOutlets;
  }

  // [언론사별 관점 대조기] 실행 함수
  Future<void> _compareMediaPerspectives() async {
    setState(() {
      _isComparingPerspectives = true;
      _perspectiveError = null;
      _isPerspectiveExpanded = true;
    });

    final String title = (widget.news['title'] ?? '').toString();
    final String currentSource =
    (widget.news['category'] ?? '기준 언론사').toString();
    final String bodyText =
    (widget.news['fullBody'] ?? widget.news['rssLead'] ?? '').toString();
    final String trimmedBody =
    bodyText.length > 3000 ? bodyText.substring(0, 3000) : bodyText;

    try {
      String query4 =
      NewsHelper.extractSearchKeywordsFromTitle(title, maxWords: 4);
      List relatedArticles =
      await _fetchRelatedOutletArticles(query4, title, currentSource);

      // 결과가 적으면 핵심 키워드 2개로 범위를 넓혀 재검색
      if (relatedArticles.length < 2) {
        final query2 =
        NewsHelper.extractSearchKeywordsFromTitle(title, maxWords: 2);
        if (query2.isNotEmpty && query2 != query4) {
          relatedArticles =
          await _fetchRelatedOutletArticles(query2, title, currentSource);
        }
      }

      if (!mounted) return;

      final StringBuffer otherOutletsBuffer = StringBuffer();
      if (relatedArticles.isEmpty) {
        otherOutletsBuffer.writeln(
            '(동일 이슈의 타 언론사 보도가 실시간 검색에서 발견되지 않았습니다. 기준 기사의 논조와 반대 측 시각을 분석해 주세요.)');
      } else {
        for (int i = 0; i < relatedArticles.length; i++) {
          final art = relatedArticles[i] as Map;
          final src = art['category'] ?? '언론사';
          final t = art['title'] ?? '';
          final lead = (art['rssLead'] ?? '').toString();
          otherOutletsBuffer.writeln(
              '${i + 1}. [$src] $t${lead.isNotEmpty ? " - $lead" : ""}');
        }
      }

      final prompt = '''
당신은 한국 언론의 보도 논조와 프레임을 객관적으로 비교 분석하는 미디어 비평 AI입니다.
아래 [기준 기사]와 [타 언론사 관련 보도]를 대조하여, 언론사별로 어떤 관점과 강조점의 차이가 있는지 독자가 한눈에 이해할 수 있도록 분석해 주세요.

[기준 기사]
언론사: $currentSource
제목: $title
본문: $trimmedBody

[타 언론사 관련 보도]
$otherOutletsBuffer

작성 규칙 (아래 3개 항목으로 깔끔하게 작성):
📌 공통 핵심 팩트
• 모든 언론사가 공통으로 다루는 핵심 사실을 2줄로 요약하세요.

⚖️ 언론사별 논조·관점 차이
• 각 언론사(또는 매체 성격: 경제지, 종합지, 방송사 등)가 어디에 초점(예: 기업·시장 기회 vs 노동·규제·소비자 부담, 정책 기대 vs 비판 우려 등)을 맞추고 제목·프레임을 어떻게 다르게 잡았는지 구체적인 매체명을 언급하며 3~4줄로 대조하세요.

🧭 균형 잡힌 읽기 포인트
• 이 이슈를 한쪽에 치우치지 않고 입체적으로 이해하기 위해 독자가 추가로 확인해야 할 포인트를 1~2문장으로 정리하세요.

주의사항: 별표(**)나 샵(#) 같은 마크다운 기호는 절대 사용하지 말고 깔끔한 일반 텍스트로 작성하세요.
''';

      final url = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=$_currentApiKey',
      );

      final response = await http
          .post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'contents': [
            {
              'parts': [
                {'text': prompt}
              ]
            }
          ],
        }),
      )
          .timeout(const Duration(seconds: 18));

      if (!mounted) return;

      if (response.statusCode == 200) {
        final data = jsonDecode(utf8.decode(response.bodyBytes));
        final String rawResult =
            data['candidates']?[0]?['content']?['parts']?[0]?['text'] ?? '';
        final String cleanedResult = rawResult.replaceAll('**', '').trim();

        setState(() {
          widget.news['perspectiveComparison'] = cleanedResult.isNotEmpty
              ? cleanedResult
              : '관점 대조 결과를 생성하지 못했습니다.';
          widget.news['relatedOutlets'] = relatedArticles;
          _isComparingPerspectives = false;
        });
        if (_currentBookmarkState) {
          widget.onBookmarksChanged();
        }
      } else {
        final errData = jsonDecode(utf8.decode(response.bodyBytes));
        final msg =
            errData['error']?['message'] ?? '응답 코드 ${response.statusCode}';
        setState(() {
          _perspectiveError = '관점 대조 실패: $msg';
          _isComparingPerspectives = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _perspectiveError = '네트워크 오류로 관점 대조를 완료하지 못했습니다. 다시 시도해 주세요.';
        _isComparingPerspectives = false;
      });
    }
  }

  void _copyOriginalUrl() {
    final String link = (widget.news['link'] ?? '').toString();
    if (link.isEmpty) return;
    Clipboard.setData(ClipboardData(text: link));
    setState(() {
      _copiedLink = true;
    });
    Future.delayed(const Duration(seconds: 2), () {
      if (mounted) {
        setState(() {
          _copiedLink = false;
        });
      }
    });
  }

  Widget _buildPressPhotoWidget(Map photoInfo, Color secondaryLabelColor) {
    final String url = (photoInfo['url'] ?? '').toString();
    final String caption = (photoInfo['caption'] ?? '').toString();

    if (url.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Image.network(
              url,
              width: double.infinity,
              fit: BoxFit.fitWidth,
              headers: const {'User-Agent': 'Mozilla/5.0'},
              loadingBuilder: (context, child, loadingProgress) {
                if (loadingProgress == null) return child;
                return Container(
                  height: 200,
                  width: double.infinity,
                  color: CupertinoColors.systemGrey6.resolveFrom(context),
                  child: const Center(
                    child: CupertinoActivityIndicator(),
                  ),
                );
              },
              errorBuilder: (context, error, stackTrace) =>
              const SizedBox.shrink(),
            ),
          ),
          if (caption.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              caption,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.4,
                color: secondaryLabelColor,
              ),
            ),
          ],
        ],
      ),
    );
  }

  // [AI 요약] + [언론사별 관점 대조기] 통합 섹션
  Widget _buildAiToolsSection(Color labelColor, Color secondaryLabelColor) {
    final String? aiSummary = widget.news['aiSummary'];
    final String? perspectiveComparison = widget.news['perspectiveComparison'];
    final List relatedOutlets = (widget.news['relatedOutlets'] is List)
        ? widget.news['relatedOutlets']
        : [];

    return Padding(
      padding: const EdgeInsets.only(bottom: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if ((aiSummary == null && !_isSummarizing) ||
              (perspectiveComparison == null && !_isComparingPerspectives))
            Row(
              children: [
                if (aiSummary == null && !_isSummarizing)
                  Expanded(
                    child: GestureDetector(
                      onTap: _isLoadingArticle
                          ? null
                          : _onAiSummarizeButtonPressed,
                      child: Container(
                        height: 46,
                        decoration: BoxDecoration(
                          color: _isLoadingArticle
                              ? CupertinoColors.systemGrey5.resolveFrom(context)
                              : CupertinoColors.systemBlue.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _isLoadingArticle
                                ? CupertinoColors.transparent
                                : CupertinoColors.systemBlue.withOpacity(0.35),
                            width: 1.0,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              CupertinoIcons.sparkles,
                              size: 17,
                              color: _isLoadingArticle
                                  ? secondaryLabelColor
                                  : CupertinoColors.systemBlue,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _isLoadingArticle ? '로딩 중...' : 'AI 요약',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: _isLoadingArticle
                                    ? secondaryLabelColor
                                    : CupertinoColors.systemBlue,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                if ((aiSummary == null && !_isSummarizing) &&
                    (perspectiveComparison == null &&
                        !_isComparingPerspectives))
                  const SizedBox(width: 10),
                if (perspectiveComparison == null && !_isComparingPerspectives)
                  Expanded(
                    child: GestureDetector(
                      onTap: _isLoadingArticle
                          ? null
                          : _onComparePerspectiveButtonPressed,
                      child: Container(
                        height: 46,
                        decoration: BoxDecoration(
                          color: _isLoadingArticle
                              ? CupertinoColors.systemGrey5.resolveFrom(context)
                              : CupertinoColors.systemIndigo.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _isLoadingArticle
                                ? CupertinoColors.transparent
                                : CupertinoColors.systemIndigo
                                .withOpacity(0.35),
                            width: 1.0,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              CupertinoIcons.arrow_left_right_square_fill,
                              size: 17,
                              color: _isLoadingArticle
                                  ? secondaryLabelColor
                                  : CupertinoColors.systemIndigo,
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _isLoadingArticle ? '로딩 중...' : '언론사별 관점 대조',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: _isLoadingArticle
                                    ? secondaryLabelColor
                                    : CupertinoColors.systemIndigo,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),

          // AI 요약 진행 표시 / 결과 카드
          if (_isSummarizing) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: CupertinoColors.systemBlue.withOpacity(0.08),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CupertinoActivityIndicator(),
                  SizedBox(width: 10),
                  Text(
                    'AI가 기사 핵심 내용을 요약하는 중...',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: CupertinoColors.systemBlue,
                    ),
                  ),
                ],
              ),
            ),
          ] else if (aiSummary != null) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: CupertinoColors.systemBlue.withOpacity(0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: CupertinoColors.systemBlue.withOpacity(0.25),
                  width: 1.0,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        CupertinoIcons.sparkles,
                        size: 18,
                        color: CupertinoColors.systemBlue,
                      ),
                      const SizedBox(width: 6),
                      const Text(
                        'AI 핵심 요약',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: CupertinoColors.systemBlue,
                        ),
                      ),
                      const Spacer(),
                      CupertinoButton(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        minSize: 24,
                        onPressed: _summarizeCurrentArticle,
                        child: const Icon(
                          CupertinoIcons.refresh,
                          size: 16,
                          color: CupertinoColors.systemBlue,
                        ),
                      ),
                      CupertinoButton(
                        padding: const EdgeInsets.only(left: 4),
                        minSize: 24,
                        onPressed: () {
                          setState(() {
                            _isSummaryExpanded = !_isSummaryExpanded;
                          });
                        },
                        child: Icon(
                          _isSummaryExpanded
                              ? CupertinoIcons.chevron_up
                              : CupertinoIcons.chevron_down,
                          size: 16,
                          color: CupertinoColors.systemBlue,
                        ),
                      ),
                    ],
                  ),
                  if (_isSummaryExpanded) ...[
                    const SizedBox(height: 12),
                    Text(
                      aiSummary,
                      style: TextStyle(
                        fontSize: 14.8,
                        height: 1.65,
                        color: labelColor,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],

          // 언론사별 관점 대조 진행 표시 / 결과 카드
          if (_isComparingPerspectives) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: CupertinoColors.systemIndigo.withOpacity(0.08),
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CupertinoActivityIndicator(),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '타 언론사 보도를 수집해 논조 차이를 분석하는 중...',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: CupertinoColors.systemIndigo,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ] else if (perspectiveComparison != null) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: CupertinoColors.systemIndigo.withOpacity(0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: CupertinoColors.systemIndigo.withOpacity(0.28),
                  width: 1.0,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        CupertinoIcons.arrow_left_right_square_fill,
                        size: 18,
                        color: CupertinoColors.systemIndigo,
                      ),
                      const SizedBox(width: 6),
                      const Text(
                        '언론사별 관점 대조',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: CupertinoColors.systemIndigo,
                        ),
                      ),
                      const Spacer(),
                      CupertinoButton(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        minSize: 24,
                        onPressed: _compareMediaPerspectives,
                        child: const Icon(
                          CupertinoIcons.refresh,
                          size: 16,
                          color: CupertinoColors.systemIndigo,
                        ),
                      ),
                      CupertinoButton(
                        padding: const EdgeInsets.only(left: 4),
                        minSize: 24,
                        onPressed: () {
                          setState(() {
                            _isPerspectiveExpanded = !_isPerspectiveExpanded;
                          });
                        },
                        child: Icon(
                          _isPerspectiveExpanded
                              ? CupertinoIcons.chevron_up
                              : CupertinoIcons.chevron_down,
                          size: 16,
                          color: CupertinoColors.systemIndigo,
                        ),
                      ),
                    ],
                  ),
                  if (_isPerspectiveExpanded) ...[
                    const SizedBox(height: 12),
                    Text(
                      perspectiveComparison,
                      style: TextStyle(
                        fontSize: 14.5,
                        height: 1.65,
                        color: labelColor,
                      ),
                    ),
                    if (relatedOutlets.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Container(
                        height: 1,
                        color: CupertinoColors.systemIndigo.withOpacity(0.18),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        '대조에 반영된 타 언론사 기사 (${relatedOutlets.length}건)',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: CupertinoColors.systemIndigo,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ...relatedOutlets.map((item) {
                        final related = item as Map;
                        return GestureDetector(
                          onTap: () {
                            Navigator.of(context).push(
                              CupertinoPageRoute(
                                builder: (context) => NewsDetailPage(
                                  news: related,
                                  isBookmarked:
                                  widget.isArticleBookmarked(related),
                                  onToggleBookmark: () {
                                    widget.onToggleAnyBookmark(related);
                                    setState(() {});
                                  },
                                  onBookmarksChanged: widget.onBookmarksChanged,
                                  onReactionChanged: widget.onReactionChanged,
                                  onCommentsActivityChanged:
                                  widget.onCommentsActivityChanged,
                                  isArticleBookmarked:
                                  widget.isArticleBookmarked,
                                  onToggleAnyBookmark:
                                  widget.onToggleAnyBookmark,
                                  currentUser: widget.currentUser,
                                  nickname: widget.nickname,
                                  onGoToLoginScreen: widget.onGoToLoginScreen,
                                  apiKey: widget.apiKey,
                                  onApiKeyChanged: widget.onApiKeyChanged,
                                ),
                              ),
                            );
                          },
                          child: Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(bottom: 6),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              color: CupertinoColors.systemBackground
                                  .resolveFrom(context)
                                  .withOpacity(0.8),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: CupertinoColors.systemIndigo
                                        .withOpacity(0.14),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    (related['category'] ?? '언론').toString(),
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: CupertinoColors.systemIndigo,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    (related['title'] ?? '').toString(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: labelColor,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(
                                  CupertinoIcons.chevron_right,
                                  size: 13,
                                  color: secondaryLabelColor,
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                    ],
                  ],
                ],
              ),
            ),
          ],

          if (_summaryError != null || _perspectiveError != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _perspectiveError ?? _summaryError ?? '',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: CupertinoColors.systemRed,
                    ),
                  ),
                ),
                CupertinoButton(
                  padding: const EdgeInsets.only(left: 8),
                  minSize: 24,
                  onPressed: () => _showApiKeyDialog(),
                  child: const Text(
                    '키 재설정',
                    style: TextStyle(fontSize: 12.5),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // 기사 좋아요 / 싫어요 반응 위젯
  Widget _buildReactionBar({
    required Color groupedBgColor,
    required Color labelColor,
    required Color secondaryLabelColor,
  }) {
    final bool isLiked = _userReaction == 'like';
    final bool isDisliked = _userReaction == 'dislike';

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
      decoration: BoxDecoration(
        color: groupedBgColor,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Text(
            '이 기사에 대한 의견을 남겨주세요',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: secondaryLabelColor,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: () => _toggleReaction('like'),
                  child: Container(
                    height: 44,
                    decoration: BoxDecoration(
                      color: isLiked
                          ? CupertinoColors.systemBlue
                          : CupertinoColors.systemBackground
                          .resolveFrom(context),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: isLiked
                            ? CupertinoColors.systemBlue
                            : CupertinoColors.systemGrey4.resolveFrom(context),
                        width: 1.0,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          isLiked
                              ? CupertinoIcons.hand_thumbsup_fill
                              : CupertinoIcons.hand_thumbsup,
                          size: 18,
                          color: isLiked
                              ? CupertinoColors.white
                              : CupertinoColors.systemBlue,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          isLiked ? '좋아요 1' : '좋아요',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: isLiked ? CupertinoColors.white : labelColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: GestureDetector(
                  onTap: () => _toggleReaction('dislike'),
                  child: Container(
                    height: 44,
                    decoration: BoxDecoration(
                      color: isDisliked
                          ? CupertinoColors.systemRed
                          : CupertinoColors.systemBackground
                          .resolveFrom(context),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(
                        color: isDisliked
                            ? CupertinoColors.systemRed
                            : CupertinoColors.systemGrey4.resolveFrom(context),
                        width: 1.0,
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          isDisliked
                              ? CupertinoIcons.hand_thumbsdown_fill
                              : CupertinoIcons.hand_thumbsdown,
                          size: 18,
                          color: isDisliked
                              ? CupertinoColors.white
                              : CupertinoColors.systemRed,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          isDisliked ? '싫어요 1' : '싫어요',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color:
                            isDisliked ? CupertinoColors.white : labelColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // 댓글 섹션 (누구나 댓글 열람 가능, 로그인한 사용자만 별명으로 작성 및 본인 댓글 삭제 가능)
  Widget _buildCommentsSection({
    required Color groupedBgColor,
    required Color labelColor,
    required Color secondaryLabelColor,
  }) {
    final user = widget.currentUser;
    final bool isLoggedIn = user != null;
    final String currentDisplayNickname = isLoggedIn
        ? NewsHelper.resolveDisplayNickname(
      customNickname: widget.nickname,
      email: user.email,
    )
        : '';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(
              CupertinoIcons.chat_bubble_2_fill,
              size: 20,
              color: CupertinoColors.systemBlue,
            ),
            const SizedBox(width: 8),
            Text(
              '댓글 ${_commentsList.length}',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: labelColor,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (isLoggedIn) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: groupedBgColor,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(
                      CupertinoIcons.person_crop_circle_fill,
                      size: 16,
                      color: CupertinoColors.systemBlue,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      currentDisplayNickname,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: labelColor,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                CupertinoTextField(
                  controller: _commentController,
                  placeholder: '기사에 대한 의견을 남겨보세요...',
                  minLines: 2,
                  maxLines: 4,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color:
                    CupertinoColors.systemBackground.resolveFrom(context),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: CupertinoColors.systemGrey4.resolveFrom(context),
                      width: 0.8,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: CupertinoButton(
                    padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                    color: CupertinoColors.systemBlue,
                    borderRadius: BorderRadius.circular(10),
                    minSize: 34,
                    onPressed: _addComment,
                    child: const Text(
                      '등록',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: CupertinoColors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ] else ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: groupedBgColor,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      CupertinoIcons.lock_fill,
                      size: 16,
                      color: secondaryLabelColor,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '댓글 작성은 로그인 후 이용할 수 있습니다.',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: secondaryLabelColor,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                CupertinoButton(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  color: CupertinoColors.systemBlue.withOpacity(0.14),
                  borderRadius: BorderRadius.circular(10),
                  minSize: 34,
                  onPressed: widget.onGoToLoginScreen,
                  child: const Text(
                    'Google 계정으로 로그인하기',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: CupertinoColors.systemBlue,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        if (_commentsList.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Center(
              child: Text(
                '아직 작성된 댓글이 없습니다.',
                style: TextStyle(
                  fontSize: 14,
                  color: secondaryLabelColor,
                ),
              ),
            ),
          )
        else
          ..._commentsList.map((item) {
            final comment = item as Map;
            final String commentId = (comment['id'] ?? '').toString();
            final String writerEmail = (comment['email'] ?? '').toString();
            final String savedNickname = (comment['nickname'] ?? '').toString();
            final String content = (comment['content'] ?? '').toString();
            final String time = (comment['time'] ?? '').toString();
            final bool isMine = user != null && user.email == writerEmail;

            final String shownName = isMine
                ? currentDisplayNickname
                : NewsHelper.resolveDisplayNickname(
              customNickname: savedNickname,
              email: writerEmail,
            );

            return Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: groupedBgColor,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        CupertinoIcons.person_crop_circle,
                        size: 16,
                        color: CupertinoColors.systemGrey,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          shownName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: labelColor,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        time,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: secondaryLabelColor,
                        ),
                      ),
                      if (isMine) ...[
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: () => _deleteComment(commentId),
                          child: const Text(
                            '삭제',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: CupertinoColors.systemRed,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    content,
                    style: TextStyle(
                      fontSize: 14.5,
                      height: 1.45,
                      color: labelColor,
                    ),
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final bgColor = CupertinoColors.systemBackground.resolveFrom(context);
    final groupedBgColor =
    CupertinoColors.systemGroupedBackground.resolveFrom(context);
    final labelColor = CupertinoColors.label.resolveFrom(context);
    final secondaryLabelColor =
    CupertinoColors.secondaryLabel.resolveFrom(context);

    final String fullBody =
    (widget.news['fullBody'] ?? widget.news['rssLead'] ?? '').toString();
    final String author = (widget.news['author'] ?? '').toString();
    final String link = (widget.news['link'] ?? '').toString();
    final List articleImages =
        widget.news['articleImages'] ?? _ogImgUrlFallback();

    final List<String> paragraphs = fullBody
        .split('\n\n')
        .where((p) => p.trim().isNotEmpty)
        .toList();

    return CupertinoPageScaffold(
      backgroundColor: bgColor,
      navigationBar: CupertinoNavigationBar(
        backgroundColor: bgColor,
        middle: const Text('기사 원문'),
        previousPageTitle: '뒤로',
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              onPressed: () {
                setState(() {
                  _fontSize = _fontSize >= 19.0 ? 15.0 : _fontSize + 1.5;
                });
              },
              child: Text(
                '가가',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: labelColor,
                ),
              ),
            ),
            GestureDetector(
              onTap: () {
                widget.onToggleBookmark();
                setState(() {
                  _currentBookmarkState = !_currentBookmarkState;
                });
              },
              child: Icon(
                _currentBookmarkState
                    ? CupertinoIcons.bookmark_fill
                    : CupertinoIcons.bookmark,
                size: 22,
              ),
            ),
          ],
        ),
      ),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: CupertinoColors.systemBlue.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      widget.news['category'] ?? '언론사',
                      style: const TextStyle(
                        color: CupertinoColors.systemBlue,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '${widget.news['date'] ?? ''} · ${widget.news['timeAgo'] ?? ''}',
                    style: TextStyle(
                      color: secondaryLabelColor,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                widget.news['title'] ?? '',
                style: TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.w800,
                  height: 1.35,
                  letterSpacing: -0.4,
                  color: labelColor,
                ),
              ),
              if (author.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  '작성: $author',
                  style: TextStyle(
                    fontSize: 13,
                    color: secondaryLabelColor,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Container(
                height: 1,
                color: CupertinoColors.systemGrey5.resolveFrom(context),
              ),
              const SizedBox(height: 16),
              _buildAiToolsSection(labelColor, secondaryLabelColor),
              if (_isLoadingArticle)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 40),
                  child: Center(
                    child: Column(
                      children: [
                        const CupertinoActivityIndicator(radius: 13),
                        const SizedBox(height: 12),
                        Text(
                          '기사 원문과 취재 사진을 불러오는 중...',
                          style: TextStyle(
                            fontSize: 14,
                            color: secondaryLabelColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else ...[
                if (articleImages.isNotEmpty)
                  _buildPressPhotoWidget(
                      articleImages[0] as Map, secondaryLabelColor),
                for (int i = 0; i < paragraphs.length; i++) ...[
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Text(
                      paragraphs[i],
                      style: TextStyle(
                        fontSize: _fontSize,
                        height: 1.8,
                        letterSpacing: -0.2,
                        color: labelColor,
                      ),
                    ),
                  ),
                  if (i == 1 && articleImages.length > 1)
                    for (int j = 1; j < articleImages.length && j < 4; j++)
                      _buildPressPhotoWidget(
                          articleImages[j] as Map, secondaryLabelColor),
                ],
              ],
              const SizedBox(height: 12),
              _buildReactionBar(
                groupedBgColor: groupedBgColor,
                labelColor: labelColor,
                secondaryLabelColor: secondaryLabelColor,
              ),
              const SizedBox(height: 16),
              if (link.isNotEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: groupedBgColor,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '원문 출처 (${widget.news['category']})',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: secondaryLabelColor,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              link,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: secondaryLabelColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      CupertinoButton(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        color: CupertinoColors.systemBlue,
                        borderRadius: BorderRadius.circular(8),
                        onPressed: _copyOriginalUrl,
                        child: Text(
                          _copiedLink ? '복사됨 ✓' : '링크 복사',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: CupertinoColors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 24),
              Container(
                height: 1,
                color: CupertinoColors.systemGrey5.resolveFrom(context),
              ),
              const SizedBox(height: 22),
              _buildCommentsSection(
                groupedBgColor: groupedBgColor,
                labelColor: labelColor,
                secondaryLabelColor: secondaryLabelColor,
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

// 4. [북마크 탭] 북마크 / 좋아요한 기사 / 댓글 남긴 기사 통합 관리
class BookmarkPage extends StatefulWidget {
  final List bookmarkedNews;
  final List likedNews;
  final List commentedNews;
  final Function(Map) onToggleBookmark;
  final VoidCallback onBookmarksChanged;
  final Function(Map, String?) onReactionChanged;
  final Function(Map, List) onCommentsActivityChanged;
  final GoogleSignInAccount? currentUser;
  final String nickname;
  final VoidCallback onGoToLoginScreen;
  final String apiKey;
  final Function(String) onApiKeyChanged;

  const BookmarkPage({
    super.key,
    required this.bookmarkedNews,
    required this.likedNews,
    required this.commentedNews,
    required this.onToggleBookmark,
    required this.onBookmarksChanged,
    required this.onReactionChanged,
    required this.onCommentsActivityChanged,
    required this.currentUser,
    required this.nickname,
    required this.onGoToLoginScreen,
    required this.apiKey,
    required this.onApiKeyChanged,
  });

  @override
  State<BookmarkPage> createState() => _BookmarkPageState();
}

class _BookmarkPageState extends State<BookmarkPage> {
  int _selectedSegment = 0; // 0: 북마크, 1: 좋아요, 2: 댓글

  bool _isArticleBookmarked(Map news) {
    final key = LocalStorageService.articleKey(news);
    return widget.bookmarkedNews
        .any((item) => LocalStorageService.articleKey(item as Map) == key);
  }

  void _openDetail(Map news) {
    Navigator.of(context)
        .push(
      CupertinoPageRoute(
        builder: (context) => NewsDetailPage(
          news: news,
          isBookmarked: _isArticleBookmarked(news),
          onToggleBookmark: () {
            widget.onToggleBookmark(news);
            setState(() {});
          },
          onBookmarksChanged: widget.onBookmarksChanged,
          onReactionChanged: widget.onReactionChanged,
          onCommentsActivityChanged: widget.onCommentsActivityChanged,
          isArticleBookmarked: _isArticleBookmarked,
          onToggleAnyBookmark: widget.onToggleBookmark,
          currentUser: widget.currentUser,
          nickname: widget.nickname,
          onGoToLoginScreen: widget.onGoToLoginScreen,
          apiKey: widget.apiKey,
          onApiKeyChanged: widget.onApiKeyChanged,
        ),
      ),
    )
        .then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    final bgColor = CupertinoColors.systemBackground.resolveFrom(context);
    final cardBackgroundColor =
    CupertinoColors.systemBackground.resolveFrom(context);
    final groupedBgColor =
    CupertinoColors.systemGroupedBackground.resolveFrom(context);
    final labelColor = CupertinoColors.label.resolveFrom(context);
    final secondaryLabelColor =
    CupertinoColors.secondaryLabel.resolveFrom(context);

    return CupertinoPageScaffold(
      navigationBar: const CupertinoNavigationBar(
        middle: Text('북마크 및 활동'),
      ),
      child: SafeArea(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              color: bgColor,
              child: CupertinoSlidingSegmentedControl<int>(
                groupValue: _selectedSegment,
                children: {
                  0: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      '북마크 (${widget.bookmarkedNews.length})',
                      style: const TextStyle(
                          fontSize: 13.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                  1: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      '좋아요 (${widget.likedNews.length})',
                      style: const TextStyle(
                          fontSize: 13.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                  2: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Text(
                      '댓글 (${widget.commentedNews.length})',
                      style: const TextStyle(
                          fontSize: 13.5, fontWeight: FontWeight.w600),
                    ),
                  ),
                },
                onValueChanged: (value) {
                  if (value != null) {
                    setState(() {
                      _selectedSegment = value;
                    });
                  }
                },
              ),
            ),
            Expanded(
              child: _buildSelectedTabContent(
                cardBackgroundColor: cardBackgroundColor,
                groupedBgColor: groupedBgColor,
                labelColor: labelColor,
                secondaryLabelColor: secondaryLabelColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSelectedTabContent({
    required Color cardBackgroundColor,
    required Color groupedBgColor,
    required Color labelColor,
    required Color secondaryLabelColor,
  }) {
    if (_selectedSegment == 0) {
      if (widget.bookmarkedNews.isEmpty) {
        return _buildEmptyState(
          icon: CupertinoIcons.bookmark,
          message: '아직 저장된 뉴스가 없습니다.\n홈에서 관심 있는 기사를 북마크해 보세요!',
          secondaryLabelColor: secondaryLabelColor,
        );
      }

      return ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: widget.bookmarkedNews.length,
        separatorBuilder: (context, index) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final news = widget.bookmarkedNews[index] as Map;
          return GestureDetector(
            onTap: () => _openDetail(news),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cardBackgroundColor,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  NewsThumbnailBox(news: news, size: 60),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${news['category']} · ${news['timeAgo']}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: CupertinoColors.systemBlue,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          news['title'] ?? '',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.bold,
                            color: labelColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  GestureDetector(
                    onTap: () => widget.onToggleBookmark(news),
                    child: const Icon(
                      CupertinoIcons.bookmark_fill,
                      color: CupertinoColors.systemBlue,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    }

    if (_selectedSegment == 1) {
      if (widget.likedNews.isEmpty) {
        return _buildEmptyState(
          icon: CupertinoIcons.hand_thumbsup,
          message: '좋아요를 누른 기사가 아직 없습니다.\n기사 하단에서 좋아요를 눌러 모아보세요!',
          secondaryLabelColor: secondaryLabelColor,
        );
      }

      return ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: widget.likedNews.length,
        separatorBuilder: (context, index) => const SizedBox(height: 12),
        itemBuilder: (context, index) {
          final news = widget.likedNews[index] as Map;
          return GestureDetector(
            onTap: () => _openDetail(news),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: cardBackgroundColor,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  NewsThumbnailBox(news: news, size: 60),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${news['category']} · ${news['timeAgo']}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: CupertinoColors.systemIndigo,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          news['title'] ?? '',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.bold,
                            color: labelColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  GestureDetector(
                    onTap: () {
                      LocalStorageService.saveReactionForArticle(news, null);
                      widget.onReactionChanged(news, null);
                    },
                    child: const Icon(
                      CupertinoIcons.hand_thumbsup_fill,
                      color: CupertinoColors.systemBlue,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    }

    // _selectedSegment == 2 (댓글 남긴 기사)
    if (widget.commentedNews.isEmpty) {
      return _buildEmptyState(
        icon: CupertinoIcons.chat_bubble_2,
        message: '댓글을 작성한 기사가 아직 없습니다.\n기사 아래에 첫 댓글을 남겨보세요!',
        secondaryLabelColor: secondaryLabelColor,
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: widget.commentedNews.length,
      separatorBuilder: (context, index) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final news = widget.commentedNews[index] as Map;
        final String commentPreview =
        (news['userCommentPreview'] ?? '').toString();
        final String commentTime = (news['userCommentTime'] ?? '').toString();
        final int commentCount = (news['userCommentCount'] is int)
            ? news['userCommentCount'] as int
            : 1;

        return GestureDetector(
          onTap: () => _openDetail(news),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cardBackgroundColor,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    NewsThumbnailBox(news: news, size: 54),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${news['category']} · 댓글 $commentCount개',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: CupertinoColors.systemTeal,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            news['title'] ?? '',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: labelColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (commentPreview.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: groupedBgColor,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              '내가 남긴 댓글',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: CupertinoColors.systemBlue,
                              ),
                            ),
                            Text(
                              commentTime,
                              style: TextStyle(
                                fontSize: 11,
                                color: secondaryLabelColor,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          commentPreview,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            height: 1.4,
                            color: labelColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildEmptyState({
    required IconData icon,
    required String message,
    required Color secondaryLabelColor,
  }) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 48, color: CupertinoColors.systemGrey3),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: secondaryLabelColor,
              fontSize: 15,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

// 5. [설정 탭] 계정 정보 + AI 요약 설정(숨기기/나타나기) + 알림 테스트(숨기기/나타나기)
class SettingsPage extends StatefulWidget {
  final bool isDarkMode;
  final Function(bool) onThemeChanged;
  final GoogleSignInAccount? currentUser;
  final String nickname;
  final Function(String) onNicknameChanged;
  final bool showAiSettings;
  final Function(bool) onShowAiSettingsChanged;
  final bool showNotificationTest;
  final Function(bool) onShowNotificationTestChanged;
  final String? sampleHeadline;
  final Future<void> Function() onSignIn;
  final Future<void> Function() onSignOut;
  final VoidCallback onGoToLoginScreen;
  final String apiKey;
  final Function(String) onApiKeyChanged;

  const SettingsPage({
    super.key,
    required this.isDarkMode,
    required this.onThemeChanged,
    required this.currentUser,
    required this.nickname,
    required this.onNicknameChanged,
    required this.showAiSettings,
    required this.onShowAiSettingsChanged,
    required this.showNotificationTest,
    required this.onShowNotificationTestChanged,
    required this.sampleHeadline,
    required this.onSignIn,
    required this.onSignOut,
    required this.onGoToLoginScreen,
    required this.apiKey,
    required this.onApiKeyChanged,
  });

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _morningNotification = true;

  @override
  void initState() {
    super.initState();
    _loadNotificationSetting();
  }

  Future<void> _loadNotificationSetting() async {
    final saved = await LocalStorageService.loadMorningNotification();
    if (mounted) {
      setState(() {
        _morningNotification = saved;
      });
    }
  }

  // 알림 테스트 실행 (상단 iOS 푸시 배너 표시 + 알림함 기록)
  void _triggerTestNotification() {
    HapticFeedback.mediumImpact();
    NotificationStore.addTestNotification(
        sampleHeadline: widget.sampleHeadline);

    final overlay = Overlay.of(context, rootOverlay: true);
    late OverlayEntry entry;
    bool isRemoved = false;

    void removeBanner() {
      if (!isRemoved && entry.mounted) {
        isRemoved = true;
        entry.remove();
      }
    }

    final String previewBody =
    (widget.sampleHeadline != null && widget.sampleHeadline!.isNotEmpty)
        ? widget.sampleHeadline!
        : '매일 아침 8시 주요 뉴스 브리핑 알림이 정상 작동합니다.';

    entry = OverlayEntry(
      builder: (ctx) {
        final bgColor = CupertinoColors.systemBackground.resolveFrom(ctx);
        final labelColor = CupertinoColors.label.resolveFrom(ctx);
        final secondaryColor = CupertinoColors.secondaryLabel.resolveFrom(ctx);

        return Positioned(
          top: MediaQuery.of(ctx).padding.top + 8,
          left: 14,
          right: 14,
          child: GestureDetector(
            onTap: removeBanner,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: CupertinoColors.systemBlue.withOpacity(0.35),
                  width: 1.0,
                ),
                boxShadow: [
                  BoxShadow(
                    color: CupertinoColors.black.withOpacity(0.16),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: CupertinoColors.systemBlue.withOpacity(0.14),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      CupertinoIcons.bell_fill,
                      color: CupertinoColors.systemBlue,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              '스니펫 · 테스트 알림',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: CupertinoColors.systemBlue,
                              ),
                            ),
                            Text(
                              '지금',
                              style: TextStyle(
                                fontSize: 11.5,
                                color: secondaryColor,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          previewBody,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: labelColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    overlay.insert(entry);
    Future.delayed(const Duration(seconds: 3), removeBanner);
  }

  void _confirmLogout() {
    showCupertinoDialog(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: const Text('로그아웃'),
        content: const Text('Google 계정에서 로그아웃하시겠습니까?'),
        actions: [
          CupertinoDialogAction(
            child: const Text('취소'),
            onPressed: () => Navigator.of(ctx).pop(),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            child: const Text('로그아웃'),
            onPressed: () {
              Navigator.of(ctx).pop();
              widget.onSignOut();
            },
          ),
        ],
      ),
    );
  }

  void _openNicknameEditor() {
    final user = widget.currentUser;
    if (user == null) return;

    final defaultName = NewsHelper.resolveDisplayNickname(
      customNickname: '',
      email: user.email,
    );
    final controller = TextEditingController(text: widget.nickname);

    showCupertinoDialog(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: const Text('댓글 별명 설정'),
        content: Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Column(
            children: [
              Text(
                '댓글에 표시할 별명을 입력하세요.\n비워두면 기본 별명($defaultName)이 사용됩니다.',
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              CupertinoTextField(
                controller: controller,
                placeholder: defaultName,
                maxLength: 15,
                autocorrect: false,
              ),
            ],
          ),
        ),
        actions: [
          CupertinoDialogAction(
            child: const Text('취소'),
            onPressed: () => Navigator.of(ctx).pop(),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            child: const Text('저장'),
            onPressed: () {
              widget.onNicknameChanged(controller.text);
              Navigator.of(ctx).pop();
            },
          ),
        ],
      ),
    );
  }

  void _openApiKeyEditor() {
    final controller = TextEditingController(text: widget.apiKey);

    showCupertinoDialog(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: const Text('Gemini API 키 설정'),
        content: Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Column(
            children: [
              const Text(
                'Google AI Studio에서 발급받은 API 키를 입력하세요.',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              CupertinoTextField(
                controller: controller,
                placeholder: 'AIzaSy...',
                autocorrect: false,
              ),
            ],
          ),
        ),
        actions: [
          CupertinoDialogAction(
            child: const Text('취소'),
            onPressed: () => Navigator.of(ctx).pop(),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            child: const Text('저장'),
            onPressed: () {
              widget.onApiKeyChanged(controller.text);
              Navigator.of(ctx).pop();
            },
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.currentUser;
    final bool hasApiKey = widget.apiKey.trim().isNotEmpty;
    final String displayNickname = user != null
        ? NewsHelper.resolveDisplayNickname(
      customNickname: widget.nickname,
      email: user.email,
    )
        : '';

    return CupertinoPageScaffold(
      navigationBar: const CupertinoNavigationBar(
        middle: Text('설정'),
      ),
      child: SafeArea(
        child: ListView(
          children: [
            CupertinoListSection.insetGrouped(
              header: const Text('계정 정보'),
              children: [
                if (user != null) ...[
                  CupertinoListTile(
                    leading: const Icon(
                      CupertinoIcons.checkmark_seal_fill,
                      size: 26,
                      color: CupertinoColors.systemGreen,
                    ),
                    title: Text(
                      user.email,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    additionalInfo: const Text(
                      '로그인됨',
                      style: TextStyle(
                        color: CupertinoColors.systemGreen,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  CupertinoListTile(
                    leading: const Icon(
                      CupertinoIcons.tag_fill,
                      color: CupertinoColors.systemBlue,
                    ),
                    title: const Text('댓글 별명'),
                    additionalInfo: Text(
                      widget.nickname.trim().isNotEmpty
                          ? displayNickname
                          : '$displayNickname (기본)',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    trailing: const CupertinoListTileChevron(),
                    onTap: _openNicknameEditor,
                  ),
                  CupertinoListTile(
                    title: const Text(
                      '로그아웃',
                      style: TextStyle(color: CupertinoColors.systemRed),
                    ),
                    onTap: _confirmLogout,
                  ),
                ] else ...[
                  CupertinoListTile(
                    leading: const Icon(
                      CupertinoIcons.person_crop_circle,
                      size: 32,
                      color: CupertinoColors.systemGrey,
                    ),
                    title: const Text('비로그인 (둘러보기 모드)'),
                    subtitle: const Text('Google 계정으로 로그인해 계정을 연동하세요'),
                    trailing: const CupertinoListTileChevron(),
                    onTap: widget.onGoToLoginScreen,
                  ),
                ],
              ],
            ),
            if (widget.showAiSettings)
              CupertinoListSection.insetGrouped(
                header: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('AI 요약 설정'),
                    GestureDetector(
                      onTap: () => widget.onShowAiSettingsChanged(false),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            CupertinoIcons.eye_slash,
                            size: 14,
                            color: CupertinoColors.systemBlue,
                          ),
                          SizedBox(width: 4),
                          Text(
                            '숨기기',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: CupertinoColors.systemBlue,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                children: [
                  CupertinoListTile(
                    leading: const Icon(
                      CupertinoIcons.sparkles,
                      color: CupertinoColors.systemBlue,
                    ),
                    title: const Text('Gemini API 키'),
                    additionalInfo: Text(
                      hasApiKey ? '등록됨' : '미설정',
                      style: TextStyle(
                        color: hasApiKey
                            ? CupertinoColors.systemGreen
                            : CupertinoColors.systemRed,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    trailing: const CupertinoListTileChevron(),
                    onTap: _openApiKeyEditor,
                  ),
                ],
              ),
            CupertinoListSection.insetGrouped(
              header: const Text('화면 및 표시'),
              children: [
                CupertinoListTile(
                  leading: Icon(
                    widget.isDarkMode
                        ? CupertinoIcons.moon_stars_fill
                        : CupertinoIcons.sun_max_fill,
                    color: widget.isDarkMode
                        ? CupertinoColors.systemIndigo
                        : CupertinoColors.systemOrange,
                  ),
                  title: const Text('테마 모드'),
                  trailing: CupertinoSlidingSegmentedControl<bool>(
                    groupValue: widget.isDarkMode,
                    children: const {
                      false: Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10),
                        child: Text('라이트', style: TextStyle(fontSize: 13)),
                      ),
                      true: Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10),
                        child: Text('다크', style: TextStyle(fontSize: 13)),
                      ),
                    },
                    onValueChanged: (value) {
                      if (value != null) {
                        widget.onThemeChanged(value);
                      }
                    },
                  ),
                ),
                CupertinoListTile(
                  leading: Icon(
                    widget.showAiSettings
                        ? CupertinoIcons.eye_fill
                        : CupertinoIcons.eye_slash_fill,
                    color: CupertinoColors.systemBlue,
                  ),
                  title: const Text('AI 요약 설정 표시'),
                  trailing: CupertinoSwitch(
                    value: widget.showAiSettings,
                    onChanged: (value) {
                      widget.onShowAiSettingsChanged(value);
                    },
                  ),
                ),
                CupertinoListTile(
                  leading: Icon(
                    widget.showNotificationTest
                        ? CupertinoIcons.bell_circle_fill
                        : CupertinoIcons.bell_slash_fill,
                    color: CupertinoColors.systemOrange,
                  ),
                  title: const Text('알림 테스트 기능 표시'),
                  trailing: CupertinoSwitch(
                    value: widget.showNotificationTest,
                    onChanged: (value) {
                      widget.onShowNotificationTestChanged(value);
                    },
                  ),
                ),
              ],
            ),
            CupertinoListSection.insetGrouped(
              header: const Text('알림 설정'),
              children: [
                CupertinoListTile(
                  title: const Text('매일 아침 8시 주요 뉴스 알림'),
                  trailing: CupertinoSwitch(
                    value: _morningNotification,
                    onChanged: (value) {
                      setState(() {
                        _morningNotification = value;
                      });
                      LocalStorageService.saveMorningNotification(value);
                    },
                  ),
                ),
              ],
            ),
            if (widget.showNotificationTest)
              CupertinoListSection.insetGrouped(
                header: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('알림 테스트'),
                    GestureDetector(
                      onTap: () => widget.onShowNotificationTestChanged(false),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            CupertinoIcons.eye_slash,
                            size: 14,
                            color: CupertinoColors.systemBlue,
                          ),
                          SizedBox(width: 4),
                          Text(
                            '숨기기',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: CupertinoColors.systemBlue,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                children: [
                  CupertinoListTile(
                    leading: const Icon(
                      CupertinoIcons.paperplane_fill,
                      color: CupertinoColors.systemOrange,
                    ),
                    title: const Text('주요 뉴스 알림 테스트'),
                    subtitle: const Text('상단 배너 및 홈 알림 센터 수신 확인'),
                    trailing: CupertinoButton(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      color: CupertinoColors.systemBlue,
                      borderRadius: BorderRadius.circular(8),
                      minSize: 30,
                      onPressed: _triggerTestNotification,
                      child: const Text(
                        '테스트 보내기',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: CupertinoColors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            CupertinoListSection.insetGrouped(
              header: const Text('앱 정보'),
              children: const [
                CupertinoListTile(
                  title: Text('버전 정보'),
                  additionalInfo: Text('1.0.0'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}