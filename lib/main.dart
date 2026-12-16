import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'utils/app_notifier.dart';
import 'screens/landing_screen.dart';
import 'screens/auth_screen.dart';
import 'screens/main_navigation.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();

  final uid = (prefs.get('user_uid') ?? '').toString().trim();
  final flag = prefs.getBool('is_logged_in') ?? false;
  final isLoggedIn = flag || (uid.isNotEmpty && uid != 'usr_dummy_01');
  final hasSeenLanding = prefs.getBool('has_seen_landing') ?? false;

  runApp(
    ToneMatchApp(
      isLoggedIn: isLoggedIn,
      hasSeenLanding: hasSeenLanding,
    ),
  );
}

class ToneMatchApp extends StatelessWidget {
  final bool isLoggedIn;
  final bool hasSeenLanding;

  const ToneMatchApp({
    super.key,
    required this.isLoggedIn,
    required this.hasSeenLanding,
  });

  @override
  Widget build(BuildContext context) {
    final poppinsFontFamily = GoogleFonts.poppins().fontFamily;

    Widget initialHome;
    if (isLoggedIn) {
      initialHome = const MainNavigation();
    } else if (!hasSeenLanding) {
      initialHome = const LandingScreen();
    } else {
      initialHome = const AuthScreen();
    }

    return MaterialApp(
      title: 'ToneMatch',
      debugShowCheckedModeBanner: false,
      navigatorKey: AppNotifier.navigatorKey,
      theme: ThemeData(
        useMaterial3: true,
        fontFamily: poppinsFontFamily,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFE91E63),
          primary: const Color(0xFFE91E63),
          secondary: const Color(0xFF4A2333),
        ),
        scaffoldBackgroundColor: const Color(0xFFFFF0F5),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.transparent,
          elevation: 0,
          iconTheme: IconThemeData(color: Color(0xFF4A2333)),
          titleTextStyle: TextStyle(
            color: Color(0xFF4A2333),
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      home: initialHome,
    );
  }
}