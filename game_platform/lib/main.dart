import 'package:flutter/material.dart';

import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'services/auth_service.dart';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Game Platform',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFFA95136),
          primary: const Color(0xFFA95136),
          secondaryContainer: const Color(0xFFFFD5BE),
          onSecondaryContainer: const Color(0xFF422C29),
          surface: const Color(0xFFFFF5E8),
          onSurface: const Color(0xFF422C29),
        ),
        scaffoldBackgroundColor: const Color(0xFFFFF0DF),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFFFF0DF),
          foregroundColor: Color(0xFF422C29),
          surfaceTintColor: Colors.transparent,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFFFFF5E8),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
      home: StreamBuilder<User?>(
        stream: AuthService.auth.userChanges(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          if (snapshot.hasError) {
            return const Scaffold(
              body: Center(child: Text('로그인 상태를 불러오지 못했습니다. 앱을 다시 열어 주세요.')),
            );
          }
          final user = snapshot.data;
          return user == null
              ? const LoginScreen()
              : HomeScreen(key: ValueKey('${user.uid}:${user.displayName}'));
        },
      ),
    );
  }
}
